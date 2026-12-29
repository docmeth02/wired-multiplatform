/* Dialogs of the system that return when they were answered. The model of the server app goes on with the answer, as on the Mac.
   The folder windows has the same functions for Windows. */

#ifndef WIRED_DIALOGS_H
#define WIRED_DIALOGS_H

#include <adwaita.h>
#include <stdbool.h>

typedef enum {
	WIRED_DIALOG_PICTURE,
	WIRED_DIALOG_FOLDER,
	WIRED_DIALOG_SAVE
} wired_dialog_kind;

typedef struct {
	bool	is_answered;
	char	*answer;
} wired_dialog_result;

static inline GtkWindow *wired_dialog_window(void) {
	GApplication *application = g_application_get_default();

	return application ? gtk_application_get_active_window(GTK_APPLICATION(application)) : NULL;
}

/* The window goes on drawing meanwhile. */
static inline char *wired_dialog_wait(wired_dialog_result *result) {
	while(!result->is_answered)
		g_main_context_iteration(NULL, TRUE);

	return result->answer;
}

static inline void wired_dialog_answered(GObject *dialog, GAsyncResult *answer, gpointer data) {
	wired_dialog_result *result = (wired_dialog_result *) data;

	result->answer = g_strdup(adw_alert_dialog_choose_finish(ADW_ALERT_DIALOG(dialog), answer));
	result->is_answered = true;
}

/* What is waited for has ended when something is asked, but the views only notice after the answer. Another question stays open. */
static inline void wired_dialog_close_others(GtkWindow *window) {
	AdwDialog *dialog = ADW_IS_APPLICATION_WINDOW(window) ? adw_application_window_get_visible_dialog(ADW_APPLICATION_WINDOW(window)) :
		ADW_IS_WINDOW(window) ? adw_window_get_visible_dialog(ADW_WINDOW(window)) : NULL;

	if(dialog && !ADW_IS_ALERT_DIALOG(dialog))
		adw_dialog_force_close(dialog);
}

/* The action is on the right. The Escape key is the alternative or the only button, or nothing if both answers change something. */
static inline bool wired_dialog_run(AdwAlertDialog *dialog, const char *action, const char *alternative, bool is_dangerous, bool needs_answer) {
	wired_dialog_result	result = { false, NULL };
	char				*answer;
	bool				is_action;

	if(alternative)
		adw_alert_dialog_add_response(dialog, "alternative", alternative);

	adw_alert_dialog_add_response(dialog, "action", action);
	adw_alert_dialog_set_close_response(dialog, alternative ? "alternative" : "action");
	adw_dialog_set_can_close(ADW_DIALOG(dialog), !needs_answer);
	adw_alert_dialog_set_default_response(dialog, is_dangerous ? "alternative" : "action");

	if(alternative)
		adw_alert_dialog_set_response_appearance(dialog, "action", is_dangerous ? ADW_RESPONSE_DESTRUCTIVE : ADW_RESPONSE_SUGGESTED);

	wired_dialog_close_others(wired_dialog_window());
	adw_alert_dialog_choose(dialog, GTK_WIDGET(wired_dialog_window()), NULL, wired_dialog_answered, &result);
	answer = wired_dialog_wait(&result);
	is_action = g_strcmp0(answer, "action") == 0;
	g_free(answer);

	return is_action;
}

/* Whether the user chooses the action. Without an alternative it only tells something. */
static inline bool wired_dialog_ask(const char *title, const char *text, const char *action, const char *alternative, bool is_dangerous,
	bool needs_answer) {
	return wired_dialog_run(ADW_ALERT_DIALOG(adw_alert_dialog_new(title, text)), action, alternative, is_dangerous, needs_answer);
}

/* Whether the user chooses the action. The passwords have to be freed then. */
static inline bool wired_dialog_ask_passwords(const char *title, const char *text, const char *label, const char *repeat_label, const char *action,
	const char *alternative, char **password, char **repeated) {
	AdwAlertDialog	*dialog = ADW_ALERT_DIALOG(adw_alert_dialog_new(title, text));
	GtkWidget		*list = gtk_list_box_new();
	GtkWidget		*first = g_object_ref_sink(adw_password_entry_row_new());
	GtkWidget		*second = g_object_ref_sink(adw_password_entry_row_new());
	bool			is_action;

	adw_preferences_row_set_title(ADW_PREFERENCES_ROW(first), label);
	adw_preferences_row_set_title(ADW_PREFERENCES_ROW(second), repeat_label);
	gtk_list_box_set_selection_mode(GTK_LIST_BOX(list), GTK_SELECTION_NONE);
	gtk_widget_add_css_class(list, "boxed-list");
	gtk_list_box_append(GTK_LIST_BOX(list), first);
	gtk_list_box_append(GTK_LIST_BOX(list), second);
	adw_entry_row_set_activates_default(ADW_ENTRY_ROW(first), TRUE);
	adw_entry_row_set_activates_default(ADW_ENTRY_ROW(second), TRUE);
	adw_alert_dialog_set_extra_child(dialog, list);
	adw_dialog_set_focus(ADW_DIALOG(dialog), first);

	is_action = wired_dialog_run(dialog, action, alternative, false, false);

	if(is_action) {
		*password = g_strdup(gtk_editable_get_text(GTK_EDITABLE(first)));
		*repeated = g_strdup(gtk_editable_get_text(GTK_EDITABLE(second)));
	}

	g_object_unref(first);
	g_object_unref(second);

	return is_action;
}

static inline void wired_dialog_take_file(wired_dialog_result *result, GFile *file) {
	result->answer = file ? g_file_get_path(file) : NULL;
	result->is_answered = true;
	g_clear_object(&file);
}

static inline void wired_dialog_opened(GObject *dialog, GAsyncResult *answer, gpointer data) {
	wired_dialog_take_file((wired_dialog_result *) data, gtk_file_dialog_open_finish(GTK_FILE_DIALOG(dialog), answer, NULL));
}

static inline void wired_dialog_selected(GObject *dialog, GAsyncResult *answer, gpointer data) {
	wired_dialog_take_file((wired_dialog_result *) data, gtk_file_dialog_select_folder_finish(GTK_FILE_DIALOG(dialog), answer, NULL));
}

static inline void wired_dialog_saved(GObject *dialog, GAsyncResult *answer, gpointer data) {
	wired_dialog_take_file((wired_dialog_result *) data, gtk_file_dialog_save_finish(GTK_FILE_DIALOG(dialog), answer, NULL));
}

/* The path that the user chooses, to be freed, or NULL. It begins in the folder, if there is one. */
static inline char *wired_dialog_choose_path(wired_dialog_kind kind, const char *folder, const char *name) {
	wired_dialog_result	result = { false, NULL };
	GtkFileDialog		*dialog = gtk_file_dialog_new();
	GtkFileFilter		*filter;
	GFile				*file;
	char				*path;

	if(folder && *folder) {
		file = g_file_new_for_path(folder);
		gtk_file_dialog_set_initial_folder(dialog, file);
		g_object_unref(file);
	}

	switch(kind) {
	case WIRED_DIALOG_PICTURE:
		filter = gtk_file_filter_new();
		gtk_file_filter_add_mime_type(filter, "image/*");
		gtk_file_dialog_set_default_filter(dialog, filter);
		g_object_unref(filter);
		gtk_file_dialog_open(dialog, wired_dialog_window(), NULL, wired_dialog_opened, &result);
		break;

	case WIRED_DIALOG_FOLDER:
		gtk_file_dialog_select_folder(dialog, wired_dialog_window(), NULL, wired_dialog_selected, &result);
		break;

	case WIRED_DIALOG_SAVE:
		if(name)
			gtk_file_dialog_set_initial_name(dialog, name);

		gtk_file_dialog_save(dialog, wired_dialog_window(), NULL, wired_dialog_saved, &result);
		break;
	}

	path = wired_dialog_wait(&result);
	g_object_unref(dialog);

	return path;
}

/* What the user has just done, for lists that a click opens something in, but not a key. */

typedef struct {
	bool	is_key;
	bool	has_control;
} wired_input;

static inline wired_input *wired_input_state(void) {
	static wired_input	state;

	return &state;
}

static inline gboolean wired_input_received(GtkEventControllerLegacy *controller, GdkEvent *event, gpointer data) {
	wired_input	*input = wired_input_state();

	(void) controller;
	(void) data;

	switch(gdk_event_get_event_type(event)) {
	case GDK_KEY_PRESS:
	case GDK_BUTTON_PRESS:
	case GDK_TOUCH_BEGIN:
		input->is_key = gdk_event_get_event_type(event) == GDK_KEY_PRESS;
		input->has_control = (gdk_event_get_modifier_state(event) & GDK_CONTROL_MASK) != 0;
		break;

	default:
		break;
	}

	return FALSE;
}

/* It listens from the first call on. */
static inline wired_input wired_last_input(void) {
	GtkWindow			*window = wired_dialog_window();
	GtkEventController	*controller;

	if(window && !g_object_get_data(G_OBJECT(window), "wired-input")) {
		controller = gtk_event_controller_legacy_new();
		gtk_event_controller_set_propagation_phase(controller, GTK_PHASE_CAPTURE);
		g_signal_connect(controller, "event", G_CALLBACK(wired_input_received), NULL);
		gtk_widget_add_controller(GTK_WIDGET(window), controller);
		g_object_set_data(G_OBJECT(window), "wired-input", controller);
	}

	return *wired_input_state();
}

#endif
