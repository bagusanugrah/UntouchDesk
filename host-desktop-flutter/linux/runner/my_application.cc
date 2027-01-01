#include "my_application.h"

#include <cstring>

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Sync native GNOME titlebar dark/light preference with the app's theme selector.
static void apply_gtk_theme_preference(const gchar* mode) {
  GtkSettings* settings = gtk_settings_get_default();
  if (strcmp(mode, "dark") == 0) {
    g_object_set(settings, "gtk-application-prefer-dark-theme", TRUE, nullptr);
  } else if (strcmp(mode, "light") == 0) {
    g_object_set(settings, "gtk-application-prefer-dark-theme", FALSE, nullptr);
  } else {
    // Follow system preference (GNOME color-scheme)
    gboolean prefer_dark = FALSE;
    g_autofree gchar* out = nullptr;
    if (g_spawn_command_line_sync(
            "gsettings get org.gnome.desktop.interface color-scheme", &out,
            nullptr, nullptr, nullptr) &&
        out != nullptr && strstr(out, "prefer-dark") != nullptr) {
      prefer_dark = TRUE;
    }
    g_object_set(settings, "gtk-application-prefer-dark-theme", prefer_dark,
                 nullptr);
  }
}

// Native window action handler (`minimize` / `toggleMaximize` / `setTheme`) for Flutter UI
static void window_channel_cb(FlMethodChannel* channel,
                              FlMethodCall* method_call,
                              gpointer user_data) {
  GtkWindow* window = GTK_WINDOW(user_data);
  const gchar* method = fl_method_call_get_name(method_call);

  g_autoptr(FlMethodResponse) response = nullptr;
  if (strcmp(method, "minimize") == 0) {
    gtk_window_iconify(window);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(method, "toggleMaximize") == 0) {
    if (gtk_window_is_maximized(window)) {
      gtk_window_unmaximize(window);
    } else {
      gtk_window_maximize(window);
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(method, "setTheme") == 0) {
    FlValue* args = fl_method_call_get_args(method_call);
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
      apply_gtk_theme_preference(fl_value_get_string(args));
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (strcmp(method, "isMaximized") == 0) {
    g_autoptr(FlValue) val =
        fl_value_new_bool(gtk_window_is_maximized(window));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(val));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }

  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond(method_call, response, &error)) {
    g_warning("Failed to respond to window channel call: %s", error->message);
  }
}

static gboolean window_state_event_cb(GtkWidget* widget,
                                      GdkEventWindowState* event,
                                      gpointer user_data) {
  if ((event->changed_mask &
       (GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_TILED |
        GDK_WINDOW_STATE_FULLSCREEN)) == 0) {
    return FALSE;
  }
  FlMethodChannel* channel = FL_METHOD_CHANNEL(user_data);
  const gboolean square =
      (event->new_window_state &
       (GDK_WINDOW_STATE_MAXIMIZED | GDK_WINDOW_STATE_TILED |
        GDK_WINDOW_STATE_FULLSCREEN)) != 0;
  g_autoptr(FlValue) val = fl_value_new_bool(square);
  fl_method_channel_invoke_method(channel, "windowEdgesSquare", val, nullptr,
                                  nullptr, nullptr);
  return FALSE;
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  // Follow system light/dark preference initially (updated via MethodChannel)
  apply_gtk_theme_preference("system");

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, 1180, 700);

  // Enable RGBA transparency so rounded bottom corners match GNOME Adwaita cleanly
  GdkScreen* screen = gtk_window_get_screen(window);
  GdkVisual* visual = gdk_screen_get_rgba_visual(screen);
  if (visual != nullptr) {
    gtk_widget_set_visual(GTK_WIDGET(window), visual);
  }
  gtk_widget_set_app_paintable(GTK_WIDGET(window), TRUE);

  g_autoptr(GtkCssProvider) css_provider = gtk_css_provider_new();
  const gchar* rounded_css =
      "decoration {"
      "  border-radius: 12px;"
      "}"
      "window.background,"
      "window.csd {"
      "  background-color: transparent;"
      "  border-radius: 12px;"
      "}"
      "window.maximized decoration,"
      "window.tiled decoration,"
      "window.fullscreen decoration,"
      "window.background.maximized,"
      "window.background.tiled,"
      "window.background.fullscreen {"
      "  border-radius: 0;"
      "}";
  gtk_css_provider_load_from_data(css_provider, rounded_css, -1, nullptr);
  gtk_style_context_add_provider_for_screen(
      screen, GTK_STYLE_PROVIDER(css_provider),
      GTK_STYLE_PROVIDER_PRIORITY_USER);

  // Header bar with explicit minimize, maximize, and close buttons on GNOME
  GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  gtk_widget_show(GTK_WIDGET(header_bar));
  gtk_header_bar_set_title(header_bar, "UntouchDesk Host");
  gtk_header_bar_set_show_close_button(header_bar, TRUE);
  gtk_header_bar_set_decoration_layout(header_bar, ":minimize,maximize,close");
  gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, "UntouchDesk Host");
  gtk_window_set_default_icon_name("untouchdesk");
  g_autoptr(GError) icon_err = nullptr;
  gtk_window_set_icon_from_file(
      window,
      "/home/bagusanugrah/Documents/remote-pc/assets/untouchdesk-icon-512.png",
      &icon_err);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Transparent background so bottom corners clip cleanly to GNOME window radius
  gdk_rgba_parse(&background_color, "#00000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* window_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "dev.remotepc/window", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(window_channel, window_channel_cb,
                                            window, nullptr);
  g_signal_connect_data(window, "window-state-event",
                        G_CALLBACK(window_state_event_cb), window_channel,
                        (GClosureNotify)g_object_unref, (GConnectFlags)0);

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
