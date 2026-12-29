/* Opens one of the dialogs of the server app over a window and prints the answer, for scripts/windows-server-dialogs.sh. */

#include "../../Sources/CDialogs/shim.h"

#include <stdio.h>

int wmain(int argc, wchar_t **argv) {
	const char	*texts[] = { "Möchten Sie „a & b“ wirklich löschen?", "Das kann nicht rückgängig gemacht werden." };
	char		*first = NULL, *second = NULL, *path;
	int			result;
	MSG			message;

	SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
	CreateWindowExW(0, L"STATIC", L"Window", WS_OVERLAPPEDWINDOW | WS_VISIBLE, 200, 150, 900, 600, NULL, NULL, NULL, NULL);

	while(PeekMessageW(&message, NULL, 0, 0, PM_REMOVE))
		DispatchMessageW(&message);

	switch(argc > 1 ? argv[1][0] : 0) {
	case 'd': result = wired_dialog_ask(texts[0], texts[1], "Löschen", "Abbrechen", true, false); break;
	case 'r': result = wired_dialog_ask(texts[0], texts[1], "Neu starten", "Später", false, false); break;
	case 'n': result = wired_dialog_ask(texts[0], texts[1], "Importieren", "Neu beginnen", false, true); break;
	case 't': result = wired_dialog_ask(texts[0], texts[1], "OK", NULL, false, false); break;
	case 'p':
		result = wired_dialog_ask_passwords("Wählen Sie ein Administratorpasswort",
			"Der Account „admin & co“ kann den Server verwalten und hat kein Passwort. Der Server startet erst, wenn Sie eins setzen.",
			"Passwort", "Passwort wiederholen", "Passwort setzen", "Abbrechen", &first, &second);
		printf("%d %s %s\n", result, first ? first : "-", second ? second : "-");
		return 0;
	case 's': case 'f': case 'i':
		path = wired_dialog_choose_path(argv[1][0] == 's' ? WIRED_DIALOG_SAVE : argv[1][0] == 'f' ? WIRED_DIALOG_FOLDER : WIRED_DIALOG_PICTURE,
			"C:/b/agent", "wired.log");
		printf("%s\n", path ? path : "-");
		free(path);
		return 0;
	default: return 1;
	}

	printf("%d\n", result);

	return 0;
}
