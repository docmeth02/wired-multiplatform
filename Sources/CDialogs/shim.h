/* Dialogs of the system that return when they were answered. The model of the server app goes on with the answer, as on the Mac.
   Each system has the same functions. All text is UTF-8. */

#ifndef WIRED_DIALOGS_H
#define WIRED_DIALOGS_H

typedef enum {
	WIRED_DIALOG_PICTURE,
	WIRED_DIALOG_FOLDER,
	WIRED_DIALOG_SAVE
} wired_dialog_kind;

#ifdef _WIN32
#include "dialogs-windows.h"
#else
#include "dialogs-linux.h"
#endif

#endif
