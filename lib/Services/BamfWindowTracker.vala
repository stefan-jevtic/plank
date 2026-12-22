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
	 * Wrapper for Bamf.Window
	 */
	class BamfRunningWindow : RunningWindow
	{
		public Bamf.Window window { get; construct; }
		
		public BamfRunningWindow (Bamf.Window window)
		{
			GLib.Object (window: window);
		}
		
		public override string get_name ()
		{
			return window.get_name ();
		}
		
		public override bool is_active ()
		{
			return window.is_active ();
		}
		
		public override bool is_transient ()
		{
			return window.get_transient () != null;
		}
		
		public override Gdk.Pixbuf? get_icon ()
		{
			return WindowControl.get_window_icon (window);
		}
		
		public override void focus (uint32 event_time)
		{
			WindowControl.focus_window (window, event_time);
		}
	}
	
	/**
	 * Wrapper for Bamf.Application
	 */
	class BamfRunningApp : RunningApp
	{
		const string DATA_KEY = "plank-running-app";
		
		public Bamf.Application app { get; construct; }
		
		/**
		 * Gets the wrapper for the given application. As long as it is in use
		 * there won't be another one for the same application.
		 */
		public static BamfRunningApp get_for_application (Bamf.Application app)
		{
			BamfRunningApp? running_app = app.get_data<unowned BamfRunningApp?> (DATA_KEY);
			if (running_app == null) {
				running_app = new BamfRunningApp (app);
				app.set_data<unowned BamfRunningApp?> (DATA_KEY, running_app);
			}
			
			return running_app;
		}
		
		BamfRunningApp (Bamf.Application app)
		{
			GLib.Object (app: app);
		}
		
		construct
		{
			app.active_changed.connect_after (handle_active_changed);
			app.name_changed.connect_after (handle_name_changed);
			app.running_changed.connect_after (handle_running_changed);
			app.urgent_changed.connect_after (handle_urgent_changed);
			app.user_visible_changed.connect_after (handle_user_visible_changed);
			app.child_added.connect_after (handle_child_added);
			app.child_removed.connect_after (handle_child_removed);
			app.closed.connect_after (handle_closed);
		}
		
		~BamfRunningApp ()
		{
			if (!is_valid ())
				return;
			
			app.set_data<unowned BamfRunningApp?> (DATA_KEY, null);
			
			app.active_changed.disconnect (handle_active_changed);
			app.name_changed.disconnect (handle_name_changed);
			app.running_changed.disconnect (handle_running_changed);
			app.urgent_changed.disconnect (handle_urgent_changed);
			app.user_visible_changed.disconnect (handle_user_visible_changed);
			app.child_added.disconnect (handle_child_added);
			app.child_removed.disconnect (handle_child_removed);
			app.closed.disconnect (handle_closed);
		}
		
		void handle_active_changed (bool is_active)
		{
			active_changed (is_active);
		}
		
		void handle_name_changed (string old_name, string new_name)
		{
			name_changed (old_name, new_name);
		}
		
		void handle_running_changed (bool is_running)
		{
			running_changed (is_running);
		}
		
		void handle_urgent_changed (bool is_urgent)
		{
			urgent_changed (is_urgent);
		}
		
		void handle_user_visible_changed (bool user_visible)
		{
			user_visible_changed (user_visible);
		}
		
		void handle_child_added (Bamf.View? child)
		{
			if (child is Bamf.Window)
				window_added ();
		}
		
		void handle_child_removed (Bamf.View? child)
		{
			if (child is Bamf.Window)
				window_removed ();
		}
		
		void handle_closed ()
		{
			closed ();
		}
		
		public override bool is_valid ()
		{
			return (app is Bamf.Application);
		}
		
		public override bool is_active ()
		{
			return app.is_active ();
		}
		
		public override bool is_running ()
		{
			return app.is_running ();
		}
		
		public override bool is_urgent ()
		{
			return app.is_urgent ();
		}
		
		public override bool is_user_visible ()
		{
			return app.is_user_visible ();
		}
		
		public override string get_name ()
		{
			return app.get_name ();
		}
		
		public override unowned string? get_desktop_file ()
		{
			return app.get_desktop_file ();
		}
		
		public override Gdk.Pixbuf? get_icon ()
		{
			return WindowControl.get_app_icon (app);
		}
		
		public override uint get_window_count ()
		{
			return app.get_windows ().length ();
		}
		
		public override Gee.ArrayList<RunningWindow> get_windows ()
		{
			var windows = new Gee.ArrayList<RunningWindow> ();
			
			foreach (unowned Bamf.View view in app.get_windows ()) {
				unowned Bamf.Window? window = (view as Bamf.Window);
				if (window != null)
					windows.add (new BamfRunningWindow (window));
			}
			
			return windows;
		}
		
		public override bool has_window_on_active_workspace ()
		{
			unowned Wnck.Workspace? active_workspace = Wnck.Screen.get_default ().get_active_workspace ();
			
			return (active_workspace == null || WindowControl.has_window_on_workspace (app, active_workspace));
		}
		
		public override void smart_focus (uint32 event_time)
		{
			WindowControl.smart_focus (app, event_time);
		}
		
		public override void focus_previous (uint32 event_time)
		{
			WindowControl.focus_previous (app, event_time);
		}
		
		public override void focus_next (uint32 event_time)
		{
			WindowControl.focus_next (app, event_time);
		}
		
		public override void close_all (uint32 event_time)
		{
			WindowControl.close_all (app, event_time);
		}
		
		public override void update_icon_region (Gdk.Rectangle rect)
		{
			WindowControl.update_icon_regions (app, rect);
		}
	}
	
	/**
	 * Tracks windows on X11 with the help of Bamf and Wnck.
	 */
	class BamfWindowTracker : WindowTracker
	{
		static int plank_pid;
		
		static construct
		{
			plank_pid = Posix.getpid ();
		}
		
		Gdk.Rectangle last_window_rect;
		
		construct
		{
			Matcher.get_default ().application_opened.connect (handle_application_opened);
		}
		
		public override void initialize ()
		{
			WindowControl.initialize ();
			
			unowned Wnck.Screen screen = Wnck.Screen.get_default ();
			
			screen.window_opened.connect_after (handle_window_opened_or_closed);
			screen.window_closed.connect_after (handle_window_opened_or_closed);
			screen.active_window_changed.connect_after (handle_active_window_changed);
			screen.active_workspace_changed.connect_after (handle_active_workspace_changed);
			screen.viewports_changed.connect_after (handle_viewports_changed);
			
			setup_active_window (screen);
		}
		
		public override void refresh ()
		{
			// Make sure internal window-list of Wnck is most up to date
			Wnck.Screen.get_default ().force_update ();
		}
		
		public override Gee.ArrayList<RunningApp> get_running_apps ()
		{
			var apps = new Gee.ArrayList<RunningApp> ();
			
			foreach (var app in Matcher.get_default ().active_launchers ())
				apps.add (BamfRunningApp.get_for_application (app));
			
			return apps;
		}
		
		public override void set_favorites (Gee.ArrayList<string> favs)
		{
			Matcher.get_default ().set_favorites (favs);
		}
		
		public override void toggle_show_desktop ()
		{
			unowned Wnck.Screen screen = Wnck.Screen.get_default ();
			screen.toggle_showing_desktop (!screen.get_showing_desktop ());
		}
		
		public override WindowOverlap get_overlap (Gdk.Rectangle rect, int scale_factor)
		{
			// Wnck isn't aware of scaling
			Gdk.Rectangle dock_rect = { rect.x * scale_factor, rect.y * scale_factor,
				rect.width * scale_factor, rect.height * scale_factor };
			
			WindowOverlap overlap = 0;
			unowned Wnck.Screen screen = Wnck.Screen.get_default ();
			unowned Wnck.Window? active_window = screen.get_active_window ();
			unowned Wnck.Workspace? active_workspace = screen.get_active_workspace ();
			
			if (active_window == null || active_workspace == null)
				return overlap;
			
			var active_pid = active_window.get_pid ();
			foreach (var w in screen.get_windows ()) {
				if (w.is_minimized ())
					continue;
				var type = w.get_window_type ();
				if (type == Wnck.WindowType.DESKTOP || type == Wnck.WindowType.DOCK
					|| type == Wnck.WindowType.MENU || type == Wnck.WindowType.SPLASHSCREEN)
					continue;
				if (!w.is_visible_on_workspace (active_workspace))
					continue;
				var pid = w.get_pid ();
				if (pid == plank_pid)
					continue;
				
				if (!WindowControl.get_easy_geometry (w).intersect (dock_rect, null))
					continue;
				
				overlap |= WindowOverlap.ANY;
				
				if (pid != active_pid)
					continue;
				
				overlap |= WindowOverlap.ACTIVE_APPLICATION;
				
				if (active_window == w) {
					overlap |= WindowOverlap.ACTIVE_WINDOW;
					if (w.is_maximized () || w.is_maximized_vertically () || w.is_maximized_horizontally ())
						overlap |= WindowOverlap.ACTIVE_MAXIMIZED;
				}
				
				if (type == Wnck.WindowType.DIALOG)
					overlap |= WindowOverlap.ACTIVE_DIALOG;
			}
			
			return overlap;
		}
		
		void handle_application_opened (Bamf.Application app)
		{
			// Keep a reference while it gets assigned to an item
			var running_app = BamfRunningApp.get_for_application (app);
			application_opened (running_app);
		}
		
		[CCode (instance_pos = -1)]
		void handle_window_opened_or_closed (Wnck.Screen screen, Wnck.Window window)
		{
			windows_changed ();
		}
		
		[CCode (instance_pos = -1)]
		void handle_active_window_changed (Wnck.Screen screen, Wnck.Window? previous)
		{
			if (previous != null) {
				previous.geometry_changed.disconnect (handle_geometry_changed);
				previous.state_changed.disconnect (handle_state_changed);
			}
			
			setup_active_window (screen);
			
			unowned Wnck.Workspace? active_workspace = screen.get_active_workspace ();
			if (previous != null && active_workspace != null
				&& previous.get_workspace () != active_workspace)
				active_workspace_changed ();
		}
		
		[CCode (instance_pos = -1)]
		void handle_active_workspace_changed (Wnck.Screen screen, Wnck.Workspace? previous)
		{
			windows_changed ();
			
			unowned Wnck.Workspace? active_workspace = screen.get_active_workspace ();
			if (active_workspace == null || !active_workspace.is_virtual ())
				active_workspace_changed ();
		}
		
		[CCode (instance_pos = -1)]
		void handle_viewports_changed (Wnck.Screen screen)
		{
			unowned Wnck.Workspace? active_workspace = screen.get_active_workspace ();
			if (active_workspace == null || active_workspace.is_virtual ())
				active_workspace_changed ();
		}
		
		void setup_active_window (Wnck.Screen screen)
		{
			unowned Wnck.Window? active_window = screen.get_active_window ();
			
			if (active_window != null) {
				last_window_rect = WindowControl.get_easy_geometry (active_window);
				active_window.geometry_changed.connect_after (handle_geometry_changed);
				active_window.state_changed.connect_after (handle_state_changed);
			}
			
			windows_changed ();
		}
		
		[CCode (instance_pos = -1)]
		void handle_state_changed (Wnck.Window window, Wnck.WindowState changed_mask, Wnck.WindowState new_state)
		{
			if ((changed_mask & Wnck.WindowState.MINIMIZED) == 0)
				return;
			
			windows_changed ();
		}
		
		[CCode (instance_pos = -1)]
		void handle_geometry_changed (Wnck.Window window)
		{
			var geo = WindowControl.get_easy_geometry (window);
			if (geo == last_window_rect)
				return;
			
			last_window_rect = geo;
			windows_changed ();
		}
	}
}
