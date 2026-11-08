#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  gboolean dev_windowed;
  gboolean kiosk_mode;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Reads a positive integer from an environment variable. Returns FALSE when
// the variable is missing or invalid.
static gboolean read_env_dimension(const char* name, int* value) {
  const gchar* raw = g_getenv(name);
  if (raw == nullptr || *raw == '\0') {
    return FALSE;
  }
  gchar* end = nullptr;
  const gint64 parsed = g_ascii_strtoll(raw, &end, 10);
  if (end == raw || *end != '\0' || parsed <= 0 || parsed > 10000) {
    return FALSE;
  }
  *value = static_cast<int>(parsed);
  return TRUE;
}

// Returns the geometry of the monitor where the app is being opened. Prefers
// the monitor under the pointer (so a small secondary display works), then the
// primary monitor and finally the first one. Returns FALSE if GDK cannot
// provide a size.
static gboolean get_monitor_size(GtkWindow* window, int* width, int* height) {
  GdkScreen* screen = gtk_window_get_screen(window);
  if (screen == nullptr) {
    return FALSE;
  }

  GdkDisplay* display = gdk_screen_get_display(screen);
  GdkMonitor* monitor = nullptr;
  if (display != nullptr) {
    GdkSeat* seat = gdk_display_get_default_seat(display);
    GdkDevice* pointer = seat != nullptr ? gdk_seat_get_pointer(seat) : nullptr;
    if (pointer != nullptr) {
      gint pointer_x = 0;
      gint pointer_y = 0;
      gdk_device_get_position(pointer, nullptr, &pointer_x, &pointer_y);
      monitor = gdk_display_get_monitor_at_point(display, pointer_x, pointer_y);
    }
    if (monitor == nullptr) {
      monitor = gdk_display_get_primary_monitor(display);
    }
    if (monitor == nullptr) {
      monitor = gdk_display_get_monitor(display, 0);
    }
  }

  if (monitor != nullptr) {
    GdkRectangle geometry;
    gdk_monitor_get_geometry(monitor, &geometry);
    if (geometry.width > 0 && geometry.height > 0) {
      *width = geometry.width;
      *height = geometry.height;
      return TRUE;
    }
  }

  return FALSE;
}

// A display is "small" when its longest side is at most 480 px. That covers
// the field LCD (480x320) and its portrait/rotated equivalents, while leaving
// normal laptop and desktop monitors as regular windows.
static gboolean is_small_display(int width, int height) {
  const int longest_side = width > height ? width : height;
  return longest_side > 0 && longest_side <= 480;
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  GtkWidget* toplevel = gtk_widget_get_toplevel(GTK_WIDGET(view));
  // Fullscreen before showing avoids a visible resize/flash. On a small
  // display the window is undecorated: no close/minimize/maximize buttons.
  if (self->kiosk_mode) {
    gtk_window_fullscreen(GTK_WINDOW(toplevel));
  }
  gtk_widget_show(toplevel);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  int window_width = 0;
  int window_height = 0;
  const gboolean dev_windowed =
      read_env_dimension("DRY_DEVIL_WINDOW_WIDTH", &window_width) &&
      read_env_dimension("DRY_DEVIL_WINDOW_HEIGHT", &window_height);

  int screen_width = 0;
  int screen_height = 0;
  const gboolean has_screen_size =
      get_monitor_size(window, &screen_width, &screen_height);
  // On a 480x320 (or smaller) display the app takes the whole screen with no
  // window decorations. On normal monitors it stays a regular desktop window.
  // The dev env vars force a windowed surface even on a small screen, so the
  // LCD can be emulated while developing on a laptop.
  const gboolean kiosk_mode = !dev_windowed && has_screen_size &&
                              is_small_display(screen_width, screen_height);

  self->dev_windowed = dev_windowed;
  self->kiosk_mode = kiosk_mode;

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  // In kiosk mode there is no header bar and no title bar: the Flutter surface
  // uses the whole display. In dev window mode the header bar is skipped so the
  // Flutter surface keeps exactly the requested size (e.g. 480x320).
  gboolean use_header_bar = !kiosk_mode && !dev_windowed;
#ifdef GDK_WINDOWING_X11
  if (use_header_bar) {
    GdkScreen* screen = gtk_window_get_screen(window);
    if (GDK_IS_X11_SCREEN(screen)) {
      const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
      if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
        use_header_bar = FALSE;
      }
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "dry_devil");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, dev_windowed ? "dry_devil (dev)" : "dry_devil");
  }

  if (kiosk_mode) {
    gtk_window_set_decorated(window, FALSE);
    gtk_window_set_skip_taskbar_hint(window, TRUE);
    gtk_window_set_skip_pager_hint(window, TRUE);
    gtk_window_set_default_size(window, screen_width, screen_height);
    gtk_window_set_position(window, GTK_WIN_POS_CENTER);
  } else if (dev_windowed) {
    gtk_window_set_decorated(window, TRUE);
    gtk_window_set_default_size(window, window_width, window_height);
    gtk_window_set_position(window, GTK_WIN_POS_CENTER);
  } else {
    gtk_window_set_decorated(window, TRUE);
    // A regular desktop window, but never larger than the monitor: on small
    // laptops or 1024x600 panels a 1280x720 window would not fit.
    int default_width = 1280;
    int default_height = 720;
    if (has_screen_size) {
      const int max_width = (screen_width * 9) / 10;
      const int max_height = (screen_height * 9) / 10;
      if (default_width > max_width) {
        default_width = max_width;
      }
      if (default_height > max_height) {
        default_height = max_height;
      }
    }
    gtk_window_set_default_size(window, default_width, default_height);
    gtk_window_set_position(window, GTK_WIN_POS_CENTER);
  }

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
