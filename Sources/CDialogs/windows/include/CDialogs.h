/* Dialogs of the system that return when they were answered. The model of the server app goes on with the answer, as on the Mac.
   shim.h has the same functions for Linux. All text is UTF-8. */

#ifndef WIRED_DIALOGS_H
#define WIRED_DIALOGS_H

#include <stdbool.h>

typedef enum {
	WIRED_DIALOG_PICTURE,
	WIRED_DIALOG_FOLDER,
	WIRED_DIALOG_SAVE
} wired_dialog_kind;

/* Whether the user chooses the action. Without an alternative it only tells something. The Escape key is the alternative or the
   only button, or nothing if both answers change something. */
bool	wired_dialog_ask(const char *title, const char *text, const char *action, const char *alternative, bool is_dangerous, bool needs_answer);

/* Whether the user chooses the action. The passwords have to be freed then. */
bool	wired_dialog_ask_passwords(const char *title, const char *text, const char *label, const char *repeat_label, const char *action,
			const char *alternative, char **password, char **repeated);

/* The path that the user chooses, to be freed, or NULL. It begins in the folder, if there is one. */
char *	wired_dialog_choose_path(wired_dialog_kind kind, const char *folder, const char *name);

/* What the user is doing, for lists that a click opens something in, but not a key. */
typedef struct {
	bool	is_key;
	bool	has_control;
} wired_input;

wired_input	wired_last_input(void);

#endif
