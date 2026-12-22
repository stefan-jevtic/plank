//
//  Copyright (C) 2026 Plank Developers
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

namespace Plank
{
	/**
	 * A window as described by the Cinnamon extension.
	 */
	class BridgeRunningWindow : RunningWindow
	{
		unowned BridgeWindowTracker tracker;
		
		public uint32 id;
		public int pid;
		public string title = "";
		public string app_id = "";
		public string app_name = "";
		public string desktop_file = "";
		public string icon = "";
		public bool listed;
		public bool dialog;
		public bool transient_window;
		public bool focused;
		public bool minimized;
		public bool maximized;
		public bool urgent;
		public bool on_active_workspace;
		public int workspace;
		public Gdk.Rectangle geometry;
		
		public BridgeRunningWindow (BridgeWindowTracker tracker, Variant properties, int active_workspace)
		{
			this.tracker = tracker;
			
			var dict = new VariantDict (properties);
			dict.lookup ("id", "u", out id);
			dict.lookup ("pid", "i", out pid);
			dict.lookup ("title", "s", out title);
			dict.lookup ("app", "s", out app_id);
			dict.lookup ("app-name", "s", out app_name);
			dict.lookup ("desktop-file", "s", out desktop_file);
			dict.lookup ("icon", "s", out icon);
			dict.lookup ("listed", "b", out listed);
			dict.lookup ("dialog", "b", out dialog);
			dict.lookup ("transient", "b", out transient_window);
			dict.lookup ("focused", "b", out focused);
			dict.lookup ("minimized", "b", out minimized);
			dict.lookup ("maximized", "b", out maximized);
			dict.lookup ("urgent", "b", out urgent);
			dict.lookup ("workspace", "i", out workspace);
			dict.lookup ("geometry", "(iiii)", out geometry.x, out geometry.y,
				out geometry.width, out geometry.height);
			
			on_active_workspace = (workspace < 0 || workspace == active_workspace);
		}
		
		public override string get_name ()
		{
			return title;
		}
		
		public override bool is_active ()
		{
			return focused;
		}
		
		public override bool is_transient ()
		{
			return transient_window;
		}
		
		public override Gdk.Pixbuf? get_icon ()
		{
			if (icon == "")
				return null;
			
			int width, height;
			Gtk.icon_size_lookup (Gtk.IconSize.MENU, out width, out height);
			
			return DrawingService.load_icon (icon, width, height);
		}
		
		public override void focus (uint32 event_time)
		{
			tracker.activate ({ id });
		}
	}
	
	/**
	 * A group of windows which belong to the same application.
	 */
	class BridgeRunningApp : RunningApp
	{
		const int ICON_SIZE = 256;
		
		unowned BridgeWindowTracker tracker;
		
		// bottom-most window first
		Gee.ArrayList<BridgeRunningWindow> stack = new Gee.ArrayList<BridgeRunningWindow> ();
		
		string name = "";
		string desktop_file = "";
		bool active = false;
		bool urgent = false;
		
		public BridgeRunningApp (BridgeWindowTracker tracker, Gee.ArrayList<BridgeRunningWindow> windows)
		{
			this.tracker = tracker;
			update (windows);
		}
		
		/**
		 * Takes over the given windows, and announces what is different.
		 */
		public void update (Gee.ArrayList<BridgeRunningWindow> windows)
		{
			var old_stack = stack;
			var old_name = name;
			var was_active = active;
			var was_urgent = urgent;
			
			stack = windows;
			
			active = false;
			urgent = false;
			foreach (var window in stack) {
				active |= window.focused;
				urgent |= window.urgent;
			}
			
			if (stack.size > 0) {
				name = stack[0].app_name;
				desktop_file = stack[0].desktop_file;
			}
			
			if (has_other_windows_than (old_stack))
				window_added ();
			else if (stack.size < old_stack.size)
				window_removed ();
			
			if (name != old_name)
				name_changed (old_name, name);
			if (active != was_active)
				active_changed (active);
			if (urgent != was_urgent)
				urgent_changed (urgent);
		}
		
		public void close ()
		{
			update (new Gee.ArrayList<BridgeRunningWindow> ());
			running_changed (false);
			closed ();
		}
		
		bool has_other_windows_than (Gee.ArrayList<BridgeRunningWindow> windows)
		{
			foreach (var window in stack) {
				var found = false;
				foreach (var other in windows)
					if (other.id == window.id) {
						found = true;
						break;
					}
				
				if (!found)
					return true;
			}
			
			return false;
		}
		
		public override bool is_active ()
		{
			return active;
		}
		
		public override bool is_running ()
		{
			return stack.size > 0;
		}
		
		public override bool is_urgent ()
		{
			return urgent;
		}
		
		public override bool is_user_visible ()
		{
			return stack.size > 0;
		}
		
		public override string get_name ()
		{
			return name;
		}
		
		public override unowned string? get_desktop_file ()
		{
			return (desktop_file != "" ? desktop_file : null);
		}
		
		public override Gdk.Pixbuf? get_icon ()
		{
			foreach (var window in stack)
				if (window.icon != "")
					return DrawingService.load_icon (window.icon, ICON_SIZE, ICON_SIZE);
			
			return null;
		}
		
		public override uint get_window_count ()
		{
			return stack.size;
		}
		
		public override Gee.ArrayList<RunningWindow> get_windows ()
		{
			var windows = new Gee.ArrayList<RunningWindow> ();
			windows.add_all (get_windows_by_age ());
			return windows;
		}
		
		Gee.ArrayList<BridgeRunningWindow> get_windows_by_age ()
		{
			var windows = new Gee.ArrayList<BridgeRunningWindow> ();
			windows.add_all (stack);
			windows.sort ((a, b) => (a.id < b.id ? -1 : (a.id > b.id ? 1 : 0)));
			return windows;
		}
		
		public uint32 get_oldest_id ()
		{
			var id = uint32.MAX;
			foreach (var window in stack)
				id = uint32.min (id, window.id);
			return id;
		}
		
		public override bool has_window_on_active_workspace ()
		{
			foreach (var window in stack)
				if (window.on_active_workspace)
					return true;
			
			return false;
		}
		
		// This matches the behaviour of WindowControl.smart_focus ()
		public override void smart_focus (uint32 event_time)
		{
			BridgeRunningWindow? urgent_window = null;
			uint32[] here = {}, minimized = {}, visible = {};
			var active_here = false;
			
			foreach (var window in stack) {
				if (window.urgent && urgent_window == null)
					urgent_window = window;
				
				if (!window.on_active_workspace)
					continue;
				
				here += window.id;
				if (window.minimized)
					minimized += window.id;
				else
					visible += window.id;
				active_here |= window.focused;
			}
			
			if (urgent_window != null)
				focus_with_siblings (urgent_window);
			else if (here.length == 0 && stack.size > 0)
				focus_with_siblings (stack.last ());
			else if (minimized.length > 0)
				tracker.activate (minimized);
			else if (active_here)
				tracker.minimize (visible);
			else
				tracker.activate (here);
		}
		
		/**
		 * Focuses a window, and raises all others which are on the same workspace.
		 */
		void focus_with_siblings (BridgeRunningWindow target)
		{
			uint32[] ids = {};
			
			foreach (var window in stack)
				if (window != target && !window.minimized && window.workspace == target.workspace)
					ids += window.id;
			
			ids += target.id;
			tracker.activate (ids);
		}
		
		public override void focus_previous (uint32 event_time)
		{
			focus_relative (-1);
		}
		
		public override void focus_next (uint32 event_time)
		{
			focus_relative (1);
		}
		
		void focus_relative (int offset)
		{
			var windows = get_windows_by_age ();
			if (windows.size == 0)
				return;
			
			var index = 0;
			for (var i = 0; i < windows.size; i++)
				if (windows[i].focused) {
					index = (i + offset + windows.size) % windows.size;
					break;
				}
			
			tracker.activate ({ windows[index].id });
		}
		
		public override void close_all (uint32 event_time)
		{
			tracker.close (get_ids ());
		}
		
		public override void update_icon_region (Gdk.Rectangle rect)
		{
			tracker.set_icon_geometry (get_ids (), rect);
		}
		
		uint32[] get_ids ()
		{
			uint32[] ids = {};
			foreach (var window in stack)
				ids += window.id;
			return ids;
		}
	}
	
	/**
	 * Tracks windows on Wayland, where a client isn't able to see the windows of
	 * others. Gets them from an extension running inside of Cinnamon.
	 *
	 * Without this extension there are no running applications, and the dock is
	 * limited to launching them.
	 */
	class BridgeWindowTracker : WindowTracker
	{
		const string BRIDGE_NAME = "net.launchpad.plank.Bridge";
		const string BRIDGE_PATH = "/net/launchpad/plank/Bridge";
		const uint BRIDGE_TIMEOUT = 5U;
		
		/**
		 * A monitor in the coordinates of the compositor, which may differ from ours
		 */
		struct MonitorInfo
		{
			Gdk.Rectangle geometry;
			int left;
			int top;
			int right;
			int bottom;
			bool primary;
		}
		
		static int plank_pid;
		
		static construct
		{
			plank_pid = Posix.getpid ();
		}
		
		DBusConnection? connection = null;
		uint watch_id = 0U;
		uint state_changed_id = 0U;
		uint bridge_timeout_id = 0U;
		
		int active_workspace = -1;
		MonitorInfo[] monitors = {};
		Gee.ArrayList<BridgeRunningWindow> windows = new Gee.ArrayList<BridgeRunningWindow> ();
		Gee.HashMap<string, BridgeRunningApp> apps = new Gee.HashMap<string, BridgeRunningApp> ();
		
		public override void initialize ()
		{
			try {
				connection = Bus.get_sync (BusType.SESSION);
			} catch (Error e) {
				critical ("Unable to connect to the session bus: %s", e.message);
				return;
			}
			
			state_changed_id = connection.signal_subscribe (BRIDGE_NAME, BRIDGE_NAME, "StateChanged",
				BRIDGE_PATH, null, DBusSignalFlags.NONE, handle_state_changed);
			
			watch_id = Bus.watch_name_on_connection (connection, BRIDGE_NAME, BusNameWatcherFlags.NONE,
				handle_bridge_appeared, handle_bridge_vanished);
			
			bridge_timeout_id = Timeout.add_seconds (BRIDGE_TIMEOUT, () => {
				bridge_timeout_id = 0U;
				warning ("Running applications can't be shown. Enable the 'Plank Bridge' extension in the Cinnamon settings.");
				return false;
			});
		}
		
		~BridgeWindowTracker ()
		{
			if (watch_id > 0U)
				Bus.unwatch_name (watch_id);
			if (state_changed_id > 0U)
				connection.signal_unsubscribe (state_changed_id);
			if (bridge_timeout_id > 0U)
				Source.remove (bridge_timeout_id);
		}
		
		void handle_bridge_appeared (DBusConnection connection, string name, string owner)
		{
			if (bridge_timeout_id > 0U) {
				Source.remove (bridge_timeout_id);
				bridge_timeout_id = 0U;
			}
			
			request_state.begin ();
		}
		
		void handle_bridge_vanished (DBusConnection connection, string name)
		{
			// Keep the monitors, those are still the best guess
			update_windows (new Gee.ArrayList<BridgeRunningWindow> (), active_workspace);
		}
		
		async void request_state ()
		{
			try {
				var result = yield connection.call (BRIDGE_NAME, BRIDGE_PATH, BRIDGE_NAME, "GetState",
					null, new VariantType ("(a{sv})"), DBusCallFlags.NONE, -1);
				update_state (result.get_child_value (0));
			} catch (Error e) {
				warning ("Unable to get the open windows: %s", e.message);
			}
		}
		
		void handle_state_changed (DBusConnection connection, string? sender, string path,
			string iface, string signal_name, Variant parameters)
		{
			if (parameters.is_of_type (new VariantType ("(a{sv})")))
				update_state (parameters.get_child_value (0));
		}
		
		void update_state (Variant state)
		{
			var workspace = -1;
			state.lookup ("active-workspace", "i", out workspace);
			
			var monitors_variant = state.lookup_value ("monitors", new VariantType ("a(iiiiiiiib)"));
			if (monitors_variant != null)
				update_monitors (monitors_variant);
			
			var new_windows = new Gee.ArrayList<BridgeRunningWindow> ();
			var windows_variant = state.lookup_value ("windows", new VariantType ("aa{sv}"));
			if (windows_variant != null)
				for (var i = 0; i < windows_variant.n_children (); i++)
					new_windows.add (new BridgeRunningWindow (this, windows_variant.get_child_value (i), workspace));
			
			update_windows (new_windows, workspace);
		}
		
		void update_monitors (Variant variant)
		{
			MonitorInfo[] new_monitors = {};
			
			for (var i = 0; i < variant.n_children (); i++) {
				MonitorInfo monitor = {};
				variant.get_child (i, "(iiiiiiiib)", out monitor.geometry.x, out monitor.geometry.y,
					out monitor.geometry.width, out monitor.geometry.height,
					out monitor.left, out monitor.top, out monitor.right, out monitor.bottom,
					out monitor.primary);
				new_monitors += monitor;
			}
			
			var changed = (monitors.length != new_monitors.length);
			for (var i = 0; !changed && i < monitors.length; i++)
				changed = (monitors[i] != new_monitors[i]);
			
			if (!changed)
				return;
			
			monitors = new_monitors;
			monitors_changed ();
		}
		
		void update_windows (Gee.ArrayList<BridgeRunningWindow> new_windows, int new_workspace)
		{
			var workspace_changed = (active_workspace != new_workspace);
			
			windows = new_windows;
			active_workspace = new_workspace;
			
			var groups = new Gee.HashMap<string, Gee.ArrayList<BridgeRunningWindow>> ();
			foreach (var window in windows) {
				if (!window.listed)
					continue;
				
				var group = groups[window.app_id];
				if (group == null) {
					group = new Gee.ArrayList<BridgeRunningWindow> ();
					groups[window.app_id] = group;
				}
				group.add (window);
			}
			
			BridgeRunningApp[] closed_apps = {};
			foreach (var entry in apps.entries)
				if (!groups.has_key (entry.key))
					closed_apps += entry.value;
			
			string[] closed_ids = {};
			foreach (var id in apps.keys)
				if (!groups.has_key (id))
					closed_ids += id;
			foreach (unowned string id in closed_ids)
				apps.unset (id);
			
			var opened_apps = new Gee.ArrayList<BridgeRunningApp> ();
			foreach (var entry in groups.entries) {
				var app = apps[entry.key];
				if (app != null) {
					app.update (entry.value);
				} else {
					app = new BridgeRunningApp (this, entry.value);
					apps[entry.key] = app;
					opened_apps.add (app);
				}
			}
			
			// Add new items in the order their applications were started
			opened_apps.sort ((a, b) => {
				var first = a.get_oldest_id ();
				var second = b.get_oldest_id ();
				return (first < second ? -1 : (first > second ? 1 : 0));
			});
			
			foreach (var app in closed_apps)
				app.close ();
			foreach (var app in opened_apps)
				application_opened (app);
			
			if (workspace_changed)
				active_workspace_changed ();
			windows_changed ();
		}
		
		public override Gee.ArrayList<RunningApp> get_running_apps ()
		{
			var running_apps = new Gee.ArrayList<RunningApp> ();
			running_apps.add_all (apps.values);
			return running_apps;
		}
		
		public override void set_favorites (Gee.ArrayList<string> favs)
		{
			// Cinnamon matches windows and launchers on its own
		}
		
		public override WindowOverlap get_overlap (Gdk.Rectangle rect, int scale_factor)
		{
			WindowOverlap overlap = 0;
			BridgeRunningWindow? active_window = null;
			
			foreach (var window in windows)
				if (window.focused) {
					active_window = window;
					break;
				}
			
			if (active_window == null)
				return overlap;
			
			var dock_rect = to_compositor (rect);
			
			foreach (var window in windows) {
				if (window.minimized || !window.on_active_workspace || window.pid == plank_pid)
					continue;
				
				if (!window.geometry.intersect (dock_rect, null))
					continue;
				
				overlap |= WindowOverlap.ANY;
				
				if (window.pid != active_window.pid)
					continue;
				
				overlap |= WindowOverlap.ACTIVE_APPLICATION;
				
				if (window == active_window) {
					overlap |= WindowOverlap.ACTIVE_WINDOW;
					if (window.maximized)
						overlap |= WindowOverlap.ACTIVE_MAXIMIZED;
				}
				
				if (window.dialog)
					overlap |= WindowOverlap.ACTIVE_DIALOG;
			}
			
			return overlap;
		}
		
		public override Gdk.Rectangle get_work_area (Gdk.Rectangle monitor_geo)
		{
			var info = find_monitor_info (monitor_geo);
			if (info == null)
				return monitor_geo;
			
			var scale = (double) monitor_geo.width / info.geometry.width;
			var left = (int) Math.round (info.left * scale);
			var top = (int) Math.round (info.top * scale);
			var right = (int) Math.round (info.right * scale);
			var bottom = (int) Math.round (info.bottom * scale);
			
			return { monitor_geo.x + left, monitor_geo.y + top,
				monitor_geo.width - left - right, monitor_geo.height - top - bottom };
		}
		
		public override int get_primary_monitor ()
		{
			unowned Gdk.Display display = Gdk.Display.get_default ();
			
			for (var i = 0; i < display.get_n_monitors (); i++) {
				var info = find_monitor_info (display.get_monitor (i).get_geometry ());
				if (info != null && info.primary)
					return i;
			}
			
			return -1;
		}
		
		/**
		 * Finds the monitor of the compositor which matches the one with the given geometry.
		 */
		MonitorInfo? find_monitor_info (Gdk.Rectangle monitor_geo)
		{
			foreach (var info in monitors)
				if (info.geometry == monitor_geo)
					return info;
			
			// The geometries differ if the compositor isn't using logical pixels,
			// so rely on both sides listing the monitors in the same order
			unowned Gdk.Display display = Gdk.Display.get_default ();
			if (display.get_n_monitors () != monitors.length)
				return null;
			
			for (var i = 0; i < monitors.length; i++)
				if (display.get_monitor (i).get_geometry () == monitor_geo)
					return monitors[i];
			
			return null;
		}
		
		Gdk.Rectangle to_compositor (Gdk.Rectangle rect)
		{
			unowned Gdk.Display display = Gdk.Display.get_default ();
			var monitor_geo = display.get_monitor_at_point (rect.x + rect.width / 2, rect.y + rect.height / 2).get_geometry ();
			var info = find_monitor_info (monitor_geo);
			if (info == null || info.geometry == monitor_geo)
				return rect;
			
			var scale = (double) info.geometry.width / monitor_geo.width;
			
			return { info.geometry.x + (int) Math.round ((rect.x - monitor_geo.x) * scale),
				info.geometry.y + (int) Math.round ((rect.y - monitor_geo.y) * scale),
				(int) Math.round (rect.width * scale), (int) Math.round (rect.height * scale) };
		}
		
		public override void toggle_show_desktop ()
		{
			call_bridge ("ToggleShowDesktop", null);
		}
		
		public void activate (uint32[] ids)
		{
			call_bridge ("Activate", new Variant.tuple ({ ids_to_variant (ids) }));
		}
		
		public void minimize (uint32[] ids)
		{
			call_bridge ("Minimize", new Variant.tuple ({ ids_to_variant (ids) }));
		}
		
		public void close (uint32[] ids)
		{
			call_bridge ("Close", new Variant.tuple ({ ids_to_variant (ids) }));
		}
		
		public void set_icon_geometry (uint32[] ids, Gdk.Rectangle rect)
		{
			var geo = to_compositor (rect);
			call_bridge ("SetIconGeometry", new Variant.tuple ({ ids_to_variant (ids),
				new Variant ("(iiii)", geo.x, geo.y, geo.width, geo.height) }));
		}
		
		static Variant ids_to_variant (uint32[] ids)
		{
			var builder = new VariantBuilder (new VariantType ("au"));
			foreach (var id in ids)
				builder.add ("u", id);
			return builder.end ();
		}
		
		void call_bridge (string method, Variant? parameters)
		{
			if (connection == null)
				return;
			
			connection.call.begin (BRIDGE_NAME, BRIDGE_PATH, BRIDGE_NAME, method, parameters,
				null, DBusCallFlags.NO_AUTO_START, -1, null, (obj, res) => {
				try {
					connection.call.end (res);
				} catch (Error e) {
					warning ("%s failed: %s", method, e.message);
				}
			});
		}
	}
}
