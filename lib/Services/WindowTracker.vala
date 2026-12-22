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
	 * How the open windows and the area of a dock overlap.
	 */
	[Flags]
	public enum WindowOverlap
	{
		/**
		 * There is any window overlapping the dock.
		 */
		ANY,
		/**
		 * A window of the active application overlaps the dock.
		 */
		ACTIVE_APPLICATION,
		/**
		 * The active window overlaps the dock.
		 */
		ACTIVE_WINDOW,
		/**
		 * The active window overlaps the dock and is maximized.
		 */
		ACTIVE_MAXIMIZED,
		/**
		 * A dialog of the active application overlaps the dock.
		 */
		ACTIVE_DIALOG
	}
	
	/**
	 * An open window which belongs to a {@link RunningApp}.
	 */
	public abstract class RunningWindow : GLib.Object
	{
		public abstract string get_name ();
		
		public abstract bool is_active ();
		
		/**
		 * Whether this window is a child of another window, e.g. a dialog.
		 */
		public abstract bool is_transient ();
		
		public abstract Gdk.Pixbuf? get_icon ();
		
		public abstract void focus (uint32 event_time);
	}
	
	/**
	 * A running application and the actions which can be performed on its windows.
	 */
	public abstract class RunningApp : GLib.Object
	{
		public signal void active_changed (bool is_active);
		public signal void name_changed (string old_name, string new_name);
		public signal void running_changed (bool is_running);
		public signal void urgent_changed (bool is_urgent);
		public signal void user_visible_changed (bool user_visible);
		public signal void window_added ();
		public signal void window_removed ();
		public signal void closed ();
		
		/**
		 * Whether this object still refers to an application known to the window-system.
		 */
		public virtual bool is_valid ()
		{
			return true;
		}
		
		public abstract bool is_active ();
		public abstract bool is_running ();
		public abstract bool is_urgent ();
		public abstract bool is_user_visible ();
		
		public abstract string get_name ();
		
		/**
		 * The path of the desktop-file, or NULL if there is no launcher for this application.
		 */
		public abstract unowned string? get_desktop_file ();
		
		/**
		 * The icon of an application which has no launcher.
		 */
		public abstract Gdk.Pixbuf? get_icon ();
		
		public abstract uint get_window_count ();
		public abstract Gee.ArrayList<RunningWindow> get_windows ();
		public abstract bool has_window_on_active_workspace ();
		
		/**
		 * Shows, focuses or minimizes the windows, depending on their current state.
		 */
		public abstract void smart_focus (uint32 event_time);
		public abstract void focus_previous (uint32 event_time);
		public abstract void focus_next (uint32 event_time);
		public abstract void close_all (uint32 event_time);
		
		/**
		 * Sets the area windows are supposed to be minimized to.
		 */
		public abstract void update_icon_region (Gdk.Rectangle rect);
	}
	
	/**
	 * Keeps track of applications and windows. What provides this information
	 * depends on the windowing-system.
	 */
	public abstract class WindowTracker : GLib.Object
	{
		static WindowTracker? instance = null;
		
		public static unowned WindowTracker get_default ()
		{
			if (instance == null) {
				if (environment_is_wayland_display ())
					instance = new BridgeWindowTracker ();
				else
					instance = new BamfWindowTracker ();
			}
			
			return instance;
		}
		
		public signal void application_opened (RunningApp app);
		
		/**
		 * Fired when the result of {@link get_overlap} might have changed.
		 */
		public signal void windows_changed ();
		
		public signal void active_workspace_changed ();
		
		/**
		 * Fired when the result of {@link get_work_area} or {@link get_primary_monitor} might have changed.
		 */
		public signal void monitors_changed ();
		
		/**
		 * Starts tracking. Call this once before any dock is created.
		 */
		public abstract void initialize ();
		
		/**
		 * Makes sure the available information is most up to date.
		 */
		public virtual void refresh ()
		{
		}
		
		public abstract Gee.ArrayList<RunningApp> get_running_apps ();
		
		public abstract void set_favorites (Gee.ArrayList<string> favs);
		
		public abstract void toggle_show_desktop ();
		
		/**
		 * Checks which kind of windows on the active workspace overlap the given area.
		 *
		 * @param rect the area to check
		 * @param scale_factor the scale-factor of the monitor containing the area
		 */
		public abstract WindowOverlap get_overlap (Gdk.Rectangle rect, int scale_factor);
		
		/**
		 * Gets the part of a monitor which isn't reserved by panels of the desktop.
		 *
		 * @param monitor_geo the geometry of the monitor
		 */
		public virtual Gdk.Rectangle get_work_area (Gdk.Rectangle monitor_geo)
		{
			return monitor_geo;
		}
		
		/**
		 * Gets the number of the primary monitor, or -1 if it isn't known.
		 */
		public virtual int get_primary_monitor ()
		{
			return -1;
		}
	}
}
