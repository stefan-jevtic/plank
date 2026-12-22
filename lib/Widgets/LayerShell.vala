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
	 * Wayland clients aren't able to position their windows. These helpers do it
	 * by turning them into layer-surfaces, which are attached to a monitor.
	 *
	 * They must only be used if {@link environment_is_wayland_display} is true.
	 */
	
	/**
	 * Prepares a not yet realized window to be placed anywhere on top of others
	 * without reacting to any input.
	 */
	static void layer_shell_init_overlay (Gtk.Window window)
	{
		GtkLayerShell.init_for_window (window);
		GtkLayerShell.set_namespace (window, "plank-overlay");
		GtkLayerShell.set_layer (window, GtkLayerShell.Layer.OVERLAY);
		GtkLayerShell.set_anchor (window, GtkLayerShell.Edge.LEFT, true);
		GtkLayerShell.set_anchor (window, GtkLayerShell.Edge.TOP, true);
		// Use the whole monitor, regardless of space being reserved by panels
		GtkLayerShell.set_exclusive_zone (window, -1);
		
		window.realize.connect_after (() => {
			window.get_window ().input_shape_combine_region (new Cairo.Region (), 0, 0);
		});
	}
	
	/**
	 * Moves a window set up by {@link layer_shell_init_overlay}.
	 */
	static void layer_shell_move (Gtk.Window window, int x, int y)
	{
		var monitor = window.get_display ().get_monitor_at_point (x, y);
		var geo = monitor.get_geometry ();
		
		layer_shell_set_monitor (window, monitor);
		GtkLayerShell.set_margin (window, GtkLayerShell.Edge.LEFT, x - geo.x);
		GtkLayerShell.set_margin (window, GtkLayerShell.Edge.TOP, y - geo.y);
	}
	
	/**
	 * Assigns a window to a monitor. This remaps the window, so do it only if needed.
	 */
	static void layer_shell_set_monitor (Gtk.Window window, Gdk.Monitor monitor)
	{
		if (GtkLayerShell.get_monitor (window) != monitor)
			GtkLayerShell.set_monitor (window, monitor);
	}
}
