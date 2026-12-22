//
//  This file is part of Plank.
//
//  Plank is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//
//  Plank is distributed in the hope that it will be useful,
//  but WITHOUT ANY WARRANTY; without even the implied warranty of
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
//  GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License
//  along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

// Wayland clients can't see each other's windows, and Muffin doesn't implement
// a foreign-toplevel protocol. This extension publishes the window list on the
// session bus for Plank, and performs the window actions Plank asks for.

const Cinnamon = imports.gi.Cinnamon;
const Gio = imports.gi.Gio;
const GLib = imports.gi.GLib;
const Meta = imports.gi.Meta;
const Main = imports.ui.main;
const Panel = imports.ui.panel;

const BUS_NAME = "net.launchpad.plank.Bridge";
const OBJECT_PATH = "/net/launchpad/plank/Bridge";
const IFACE = `
<node>
  <interface name="net.launchpad.plank.Bridge">
    <method name="GetState">
      <arg type="a{sv}" direction="out" name="state"/>
    </method>
    <method name="Activate">
      <arg type="au" direction="in" name="windows"/>
    </method>
    <method name="Minimize">
      <arg type="au" direction="in" name="windows"/>
    </method>
    <method name="Close">
      <arg type="au" direction="in" name="windows"/>
    </method>
    <method name="SetIconGeometry">
      <arg type="au" direction="in" name="windows"/>
      <arg type="(iiii)" direction="in" name="geometry"/>
    </method>
    <method name="ToggleShowDesktop"/>
    <signal name="StateChanged">
      <arg type="a{sv}" name="state"/>
    </signal>
  </interface>
</node>`;

// Collapses bursts of changes, e.g. while a window is being moved
const UPDATE_DELAY = 50;

const WINDOW_TYPES = [
    Meta.WindowType.NORMAL,
    Meta.WindowType.DIALOG,
    Meta.WindowType.MODAL_DIALOG,
    Meta.WindowType.UTILITY,
    Meta.WindowType.TOOLBAR,
];

const WINDOW_SIGNALS = [
    "notify::title",
    "notify::minimized",
    "notify::maximized-horizontally",
    "notify::maximized-vertically",
    "notify::fullscreen",
    "notify::demands-attention",
    "notify::urgent",
    "notify::wm-class",
    "notify::icon-name",
    "notify::skip-taskbar",
    "notify::on-all-workspaces",
    "position-changed",
    "size-changed",
    "workspace-changed",
];

class Bridge {
    constructor() {
        this._tracker = Cinnamon.WindowTracker.get_default();
        this._connections = [];
        this._windows = new Map();
        this._updateId = 0;
        this._lastState = null;

        this._dbus = Gio.DBusExportedObject.wrapJSObject(IFACE, this);
        this._dbus.export(Gio.DBus.session, OBJECT_PATH);

        this._connect(global.display, "window-created", (display, window) => {
            this._track(window);
            this._queueUpdate();
        });
        this._connect(global.display, "notify::focus-window", () => this._queueUpdate());
        this._connect(global.display, "restacked", () => this._queueUpdate());
        this._connect(global.display, "workareas-changed", () => this._queueUpdate());
        this._connect(global.workspace_manager, "active-workspace-changed", () => this._queueUpdate());
        this._connect(this._tracker, "window-app-changed", () => this._queueUpdate());
        this._connect(Main.layoutManager, "monitors-changed", () => this._queueUpdate());

        for (let actor of global.get_window_actors())
            this._track(actor.meta_window);

        // Own the name last, so that clients find a working object behind it
        this._nameId = Gio.bus_own_name_on_connection(Gio.DBus.session, BUS_NAME,
            Gio.BusNameOwnerFlags.NONE, null, null);
    }

    destroy() {
        Gio.bus_unown_name(this._nameId);

        if (this._updateId > 0) {
            GLib.source_remove(this._updateId);
            this._updateId = 0;
        }

        for (let [object, id] of this._connections)
            object.disconnect(id);
        this._connections = [];

        for (let [window, ids] of this._windows)
            ids.forEach(id => window.disconnect(id));
        this._windows.clear();

        this._dbus.unexport();
    }

    _connect(object, signal, callback) {
        this._connections.push([object, object.connect(signal, callback)]);
    }

    _track(window) {
        if (!window || this._windows.has(window))
            return;

        let ids = WINDOW_SIGNALS.map(signal => window.connect(signal, () => this._queueUpdate()));
        ids.push(window.connect("unmanaged", () => {
            ids.forEach(id => window.disconnect(id));
            this._windows.delete(window);
            this._queueUpdate();
        }));
        this._windows.set(window, ids);
    }

    _queueUpdate() {
        if (this._updateId > 0)
            return;

        this._updateId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, UPDATE_DELAY, () => {
            this._updateId = 0;
            try {
                let state = new GLib.Variant("a{sv}", this._buildState());
                if (this._lastState === null || !this._lastState.equal(state)) {
                    this._lastState = state;
                    this._dbus.emit_signal("StateChanged", GLib.Variant.new_tuple([state]));
                }
            } catch (e) {
                global.logError("plank-bridge: could not publish the window list", e);
            }
            return GLib.SOURCE_REMOVE;
        });
    }

    _buildState() {
        let windows = [...this._windows.keys()].filter(window =>
            !window.is_override_redirect() && WINDOW_TYPES.includes(window.get_window_type()));

        return {
            "active-workspace": new GLib.Variant("i", global.workspace_manager.get_active_workspace_index()),
            "monitors": new GLib.Variant("a(iiiiiiiib)", this._describeMonitors()),
            // bottom-most window first
            "windows": new GLib.Variant("aa{sv}", global.display.sort_windows_by_stacking(windows)
                .map(window => this._describeWindow(window))),
        };
    }

    // Geometry of each monitor, followed by the space which Cinnamon's own
    // panels reserve on its left, top, right and bottom edge
    _describeMonitors() {
        let monitors = [];
        let primary = global.display.get_primary_monitor();

        for (let i = 0; i < global.display.get_n_monitors(); i++) {
            let rect = global.display.get_monitor_geometry(i);
            let left = 0, top = 0, right = 0, bottom = 0;

            for (let panel of Main.panelManager.getPanelsInMonitor(i)) {
                // Panels which hide themselves don't reserve any space
                if (panel._autohideSettings !== "false")
                    continue;

                switch (panel.panelPosition) {
                case Panel.PanelLoc.left:
                    left += panel.get_width();
                    break;
                case Panel.PanelLoc.top:
                    top += panel.get_height();
                    break;
                case Panel.PanelLoc.right:
                    right += panel.get_width();
                    break;
                case Panel.PanelLoc.bottom:
                    bottom += panel.get_height();
                    break;
                }
            }

            monitors.push([rect.x, rect.y, rect.width, rect.height,
                left, top, right, bottom, i === primary]);
        }

        return monitors;
    }

    _describeWindow(window) {
        let app = this._tracker.get_window_app(window);
        let info = app && !app.is_window_backed() ? app.get_app_info() : null;
        let rect = window.get_frame_rect();
        let workspace = window.get_workspace();
        let transient = window.get_transient_for();
        let wmClass = window.get_wm_class() || "";
        let gicon = info ? info.get_icon() : null;

        return {
            "id": new GLib.Variant("u", window.get_stable_sequence()),
            "title": new GLib.Variant("s", window.get_title() || ""),
            "pid": new GLib.Variant("i", window.get_pid()),
            // Windows without a launcher are grouped by their class
            "app": new GLib.Variant("s", info ? app.get_id() : `class:${wmClass}`),
            "app-name": new GLib.Variant("s", (app ? app.get_name() : null) || wmClass),
            "desktop-file": new GLib.Variant("s", (info ? info.get_filename() : null) || ""),
            "icon": new GLib.Variant("s", (gicon ? gicon.to_string() : window.get_icon_name()) || ""),
            "listed": new GLib.Variant("b", Main.isInteresting(window)),
            "dialog": new GLib.Variant("b", [Meta.WindowType.DIALOG, Meta.WindowType.MODAL_DIALOG]
                .includes(window.get_window_type())),
            "transient": new GLib.Variant("b", transient !== null),
            "focused": new GLib.Variant("b", window.has_focus()),
            "minimized": new GLib.Variant("b", window.minimized),
            "maximized": new GLib.Variant("b", window.get_maximized() !== 0 || window.is_fullscreen()),
            "urgent": new GLib.Variant("b", window.demands_attention || window.urgent),
            // -1 when the window is on all workspaces
            "workspace": new GLib.Variant("i", window.is_on_all_workspaces() || workspace === null
                ? -1 : workspace.index()),
            "geometry": new GLib.Variant("(iiii)", [rect.x, rect.y, rect.width, rect.height]),
        };
    }

    _findWindows(ids) {
        let windows = [...this._windows.keys()];
        return ids.map(id => windows.find(window => window.get_stable_sequence() === id))
            .filter(window => window !== undefined);
    }

    GetState() {
        return this._buildState();
    }

    // Raises all given windows, the last one ends up on top and gets the focus
    Activate(ids) {
        let windows = this._findWindows(ids);
        let target = windows.pop();
        if (!target)
            return;

        for (let window of windows) {
            if (window.minimized)
                window.unminimize();
            window.raise();
        }

        Main.activateWindow(target, global.display.get_current_time_roundtrip());
    }

    Minimize(ids) {
        this._findWindows(ids).forEach(window => window.minimize());
    }

    Close(ids) {
        let time = global.display.get_current_time_roundtrip();
        this._findWindows(ids).forEach(window => window.delete(time));
    }

    // Where the minimize animation of the given windows should go to
    SetIconGeometry(ids, [x, y, width, height]) {
        let rect = new Meta.Rectangle({ x, y, width, height });
        this._findWindows(ids).forEach(window => window.set_icon_geometry(rect));
    }

    ToggleShowDesktop() {
        global.workspace_manager.toggle_desktop(global.display.get_current_time_roundtrip());
    }
}

let bridge = null;

function init(metadata) {
}

function enable() {
    // X11 sessions don't need any help
    if (Meta.is_wayland_compositor())
        bridge = new Bridge();
}

function disable() {
    if (bridge !== null) {
        bridge.destroy();
        bridge = null;
    }
}
