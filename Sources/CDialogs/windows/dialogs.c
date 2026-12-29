/* The dialogs of Windows. All text is UTF-8. */

#include "CDialogs.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <windows.h>
#include <commctrl.h>
#include <shobjidl.h>

/* Buttons, so they must differ from those that Windows gives numbers, like IDCANCEL. */
#define WIRED_DIALOG_ACTION			100
#define WIRED_DIALOG_ALTERNATIVE	101

#define WIRED_DIALOG_CALL(object, method, ...) (object)->lpVtbl->method((object), ##__VA_ARGS__)

static const GUID wired_dialog_open_class = { 0xDC1C5A9C, 0xE88A, 0x4DDE, { 0xA5, 0xA1, 0x60, 0xF8, 0x2A, 0x20, 0xAE, 0xF7 } };
static const GUID wired_dialog_save_class = { 0xC0B4E2F3, 0xBA21, 0x4773, { 0x8D, 0xBA, 0x33, 0x5E, 0xC9, 0x46, 0xEB, 0x8B } };
static const GUID wired_dialog_interface = { 0x42F85136, 0xDB7E, 0x439C, { 0x85, 0xF1, 0xE4, 0x07, 0x5D, 0x13, 0x5F, 0xC8 } };
static const GUID wired_dialog_item_interface = { 0x43826D1E, 0xE718, 0x42EE, { 0xBC, 0x55, 0xA1, 0xE2, 0x61, 0xC3, 0x7B, 0xFE } };

static wchar_t *wired_dialog_wide(const char *text) {
	int		length = MultiByteToWideChar(CP_UTF8, 0, text ? text : "", -1, NULL, 0);
	wchar_t	*wide = (wchar_t *) calloc((size_t) length + 1, sizeof(wchar_t));

	if(wide)
		MultiByteToWideChar(CP_UTF8, 0, text ? text : "", -1, wide, length);

	return wide;
}

static char *wired_dialog_narrow(const wchar_t *wide) {
	int		length = WideCharToMultiByte(CP_UTF8, 0, wide, -1, NULL, 0, NULL, NULL);
	char	*text = (char *) calloc((size_t) length + 1, 1);

	if(text)
		WideCharToMultiByte(CP_UTF8, 0, wide, -1, text, length, NULL, NULL);

	return text;
}

static BOOL CALLBACK wired_dialog_find_window(HWND window, LPARAM result) {
	if(!IsWindowVisible(window) || GetWindow(window, GW_OWNER) || GetWindowTextLengthW(window) == 0)
		return TRUE;

	*(HWND *) result = window;

	return FALSE;
}

/* That of the application, also while another one is in front. */
static HWND wired_dialog_window(void) {
	HWND	window = NULL;

	EnumThreadWindows(GetCurrentThreadId(), wired_dialog_find_window, (LPARAM) &window);

	return window;
}

/* The program doesn't ask for the controls of this century in its manifest, but shell32.dll has one that does. */
static HANDLE wired_dialog_controls(void) {
	static HANDLE	context;
	ACTCTXW			request;
	wchar_t			folder[MAX_PATH];

	if(!context) {
		ZeroMemory(&request, sizeof(request));
		GetSystemDirectoryW(folder, MAX_PATH);
		request.cbSize = sizeof(request);
		request.dwFlags = ACTCTX_FLAG_RESOURCE_NAME_VALID | ACTCTX_FLAG_ASSEMBLY_DIRECTORY_VALID;
		request.lpSource = L"shell32.dll";
		request.lpAssemblyDirectory = folder;
		request.lpResourceName = MAKEINTRESOURCEW(124);
		context = CreateActCtxW(&request);
	}

	return context;
}

typedef HRESULT (WINAPI *wired_dialog_task_function)(const TASKDIALOGCONFIG *, int *, int *, BOOL *);

/* Whether the user chooses the action. Without an alternative it only tells something. The Escape key is the alternative or the
   only button, or nothing if both answers change something. */
bool wired_dialog_ask(const char *title, const char *text, const char *action, const char *alternative, bool is_dangerous,
	bool needs_answer) {
	TASKDIALOGCONFIG			config;
	TASKDIALOG_BUTTON			buttons[2];
	wchar_t						*wide_title = wired_dialog_wide(title), *wide_text = wired_dialog_wide(text);
	wchar_t						*wide_action = wired_dialog_wide(action), *wide_alternative = wired_dialog_wide(alternative);
	wired_dialog_task_function	run;
	HMODULE						library;
	HANDLE						controls = wired_dialog_controls();
	ULONG_PTR					cookie = 0;
	bool						is_active = controls != INVALID_HANDLE_VALUE && ActivateActCtx(controls, &cookie);
	int							button = 0;
	HRESULT						result = E_FAIL;

	ZeroMemory(&config, sizeof(config));
	buttons[0].nButtonID = WIRED_DIALOG_ACTION;
	buttons[0].pszButtonText = wide_action;
	buttons[1].nButtonID = WIRED_DIALOG_ALTERNATIVE;
	buttons[1].pszButtonText = wide_alternative;

	config.cbSize = sizeof(config);
	config.hwndParent = wired_dialog_window();
	config.dwFlags = TDF_POSITION_RELATIVE_TO_WINDOW | TDF_SIZE_TO_CONTENT | (needs_answer ? 0 : TDF_ALLOW_DIALOG_CANCELLATION);
	config.pszWindowTitle = L"Wired Classic Server";
	config.pszMainInstruction = wide_title;
	config.pszContent = wide_text;
	config.pszMainIcon = is_dangerous ? TD_WARNING_ICON : NULL;
	config.cButtons = alternative ? 2 : 1;
	config.pButtons = buttons;
	config.nDefaultButton = is_dangerous && alternative ? WIRED_DIALOG_ALTERNATIVE : WIRED_DIALOG_ACTION;

	/* only the version of the context above has it, so the program can't be linked with it */
	library = LoadLibraryW(L"comctl32.dll");
	run = library ? (wired_dialog_task_function) (void *) GetProcAddress(library, "TaskDialogIndirect") : NULL;

	if(run)
		result = run(&config, &button, NULL, NULL);

	if(library)
		FreeLibrary(library);

	if(is_active)
		DeactivateActCtx(0, cookie);

	/* An older dialog has other buttons, but nothing must be answered for the user. */
	if(FAILED(result)) {
		size_t	length = wcslen(wide_title) + wcslen(wide_text) + 3;
		wchar_t	*whole = (wchar_t *) malloc(length * sizeof(wchar_t));

		if(whole)
			swprintf(whole, length, L"%ls\n\n%ls", wide_title, wide_text);

		button = MessageBoxW(config.hwndParent, whole ? whole : wide_title, wide_action,
			(alternative ? MB_YESNO : MB_OK) | (is_dangerous ? MB_ICONWARNING | MB_DEFBUTTON2 : 0)) == IDYES ? WIRED_DIALOG_ACTION : WIRED_DIALOG_ALTERNATIVE;
		free(whole);
	}

	free(wide_title);
	free(wide_text);
	free(wide_action);
	free(wide_alternative);

	return button == WIRED_DIALOG_ACTION;
}

typedef struct {
	const wchar_t	*title, *text, *labels[2], *action, *alternative;
	HFONT			font, title_font;
	char			*answers[2];
} wired_dialog_passwords;

#define WIRED_DIALOG_WIDTH		260
#define WIRED_DIALOG_MARGIN		10
#define WIRED_DIALOG_FIELD		200

/* In the units of the dialog, which follow its font. */
static HWND wired_dialog_add(HWND dialog, const wchar_t *kind, const wchar_t *text, DWORD style, int id, int x, int y, int width, int height,
	HFONT font) {
	RECT	frame = { x, y, x + width, y + height };
	HWND	control;

	MapDialogRect(dialog, &frame);
	control = CreateWindowExW(lstrcmpW(kind, L"EDIT") == 0 ? WS_EX_CLIENTEDGE : 0, kind, text, WS_CHILD | WS_VISIBLE | style, frame.left, frame.top,
		frame.right - frame.left, frame.bottom - frame.top, dialog, (HMENU) (INT_PTR) id, NULL, NULL);
	SendMessageW(control, WM_SETFONT, (WPARAM) font, FALSE);

	return control;
}

/* The height of a text in those units. */
static int wired_dialog_height(HWND dialog, const wchar_t *text, HFONT font) {
	RECT	unit = { 0, 0, WIRED_DIALOG_WIDTH - 2 * WIRED_DIALOG_MARGIN, 100 }, frame;
	HDC		context = GetDC(dialog);
	HGDIOBJ	old = SelectObject(context, font);

	MapDialogRect(dialog, &unit);
	frame = unit;
	DrawTextW(context, text, -1, &frame, DT_CALCRECT | DT_WORDBREAK | DT_NOPREFIX);
	SelectObject(context, old);
	ReleaseDC(dialog, context);

	return ((frame.bottom - frame.top) * 100 + unit.bottom - 1) / unit.bottom + 1;
}

static INT_PTR CALLBACK wired_dialog_handle(HWND dialog, UINT message, WPARAM first, LPARAM second) {
	wired_dialog_passwords	*passwords = (wired_dialog_passwords *) GetWindowLongPtrW(dialog, DWLP_USER);

	if(message == WM_INITDIALOG) {
		LOGFONTW	description;
		RECT		frame, window, client, owner;
		HWND		parent = GetParent(dialog), field = NULL;
		int			y = WIRED_DIALOG_MARGIN, width, height;

		passwords = (wired_dialog_passwords *) second;
		SetWindowLongPtrW(dialog, DWLP_USER, second);
		SetWindowTextW(dialog, L"Wired Classic Server");
		passwords->font = (HFONT) SendMessageW(dialog, WM_GETFONT, 0, 0);
		GetObjectW(passwords->font, sizeof(description), &description);
		description.lfHeight = description.lfHeight * 4 / 3;
		passwords->title_font = CreateFontIndirectW(&description);

		height = wired_dialog_height(dialog, passwords->title, passwords->title_font);
		wired_dialog_add(dialog, L"STATIC", passwords->title, SS_NOPREFIX, -1, WIRED_DIALOG_MARGIN, y,
			WIRED_DIALOG_WIDTH - 2 * WIRED_DIALOG_MARGIN, height, passwords->title_font);
		y += height + 6;
		height = wired_dialog_height(dialog, passwords->text, passwords->font);
		wired_dialog_add(dialog, L"STATIC", passwords->text, SS_NOPREFIX, -1, WIRED_DIALOG_MARGIN, y,
			WIRED_DIALOG_WIDTH - 2 * WIRED_DIALOG_MARGIN, height, passwords->font);
		y += height + 8;

		/* a label before its field is also what a screen reader calls it */
		for(int i = 0; i < 2; i++) {
			wired_dialog_add(dialog, L"STATIC", passwords->labels[i], SS_NOPREFIX, -1, WIRED_DIALOG_MARGIN, y,
				WIRED_DIALOG_WIDTH - 2 * WIRED_DIALOG_MARGIN, 9, passwords->font);

			HWND	control = wired_dialog_add(dialog, L"EDIT", L"", WS_TABSTOP | ES_PASSWORD | ES_AUTOHSCROLL, WIRED_DIALOG_FIELD + i, WIRED_DIALOG_MARGIN,
				y + 10, WIRED_DIALOG_WIDTH - 2 * WIRED_DIALOG_MARGIN, 14, passwords->font);

			field = field ? field : control;
			y += 29;
		}

		y += 5;
		wired_dialog_add(dialog, L"BUTTON", passwords->action, WS_TABSTOP | BS_DEFPUSHBUTTON, IDOK, WIRED_DIALOG_WIDTH - WIRED_DIALOG_MARGIN - 164, y, 80, 15,
			passwords->font);
		wired_dialog_add(dialog, L"BUTTON", passwords->alternative, WS_TABSTOP, IDCANCEL, WIRED_DIALOG_WIDTH - WIRED_DIALOG_MARGIN - 80, y, 80, 15,
			passwords->font);
		y += 15 + WIRED_DIALOG_MARGIN;

		SetRect(&frame, 0, 0, WIRED_DIALOG_WIDTH, y);
		MapDialogRect(dialog, &frame);
		GetWindowRect(dialog, &window);
		GetClientRect(dialog, &client);
		width = frame.right + (window.right - window.left) - client.right;
		height = frame.bottom + (window.bottom - window.top) - client.bottom;

		if(!parent || !GetWindowRect(parent, &owner))
			SystemParametersInfoW(SPI_GETWORKAREA, 0, &owner, 0);

		SetWindowPos(dialog, NULL, (owner.left + owner.right - width) / 2, (owner.top + owner.bottom - height) / 2, width, height, SWP_NOZORDER);
		SetFocus(field);

		return FALSE;
	}

	if(message == WM_COMMAND && passwords && (LOWORD(first) == IDOK || LOWORD(first) == IDCANCEL)) {
		for(int i = 0; i < 2 && LOWORD(first) == IDOK; i++) {
			HWND	field = GetDlgItem(dialog, WIRED_DIALOG_FIELD + i);
			size_t	length = (size_t) GetWindowTextLengthW(field) + 1;
			wchar_t	*text = (wchar_t *) calloc(length, sizeof(wchar_t));

			if(text) {
				GetWindowTextW(field, text, (int) length);
				passwords->answers[i] = wired_dialog_narrow(text);
				SecureZeroMemory(text, length * sizeof(wchar_t));
				free(text);
			}
		}

		EndDialog(dialog, LOWORD(first));

		return TRUE;
	}

	if(message == WM_NCDESTROY && passwords)
		DeleteObject(passwords->title_font);

	return FALSE;
}

/* Whether the user chooses the action. The passwords have to be freed then. */
bool wired_dialog_ask_passwords(const char *title, const char *text, const char *label, const char *repeat_label, const char *action,
	const char *alternative, char **password, char **repeated) {
	/* everything in it is added later, when the size of the texts is known */
	static const struct {
		DLGTEMPLATE	dialog;
		WORD		menu, window_class, title, size;
		wchar_t		font[13];
	} template = {
		{ DS_SHELLFONT | DS_MODALFRAME | WS_POPUP | WS_CAPTION | WS_SYSMENU, WS_EX_CONTROLPARENT, 0, 0, 0, WIRED_DIALOG_WIDTH, 100 },
		0, 0, 0, 9, L"Segoe UI"
	};
	wchar_t					*texts[] = { wired_dialog_wide(title), wired_dialog_wide(text), wired_dialog_wide(label), wired_dialog_wide(repeat_label),
		wired_dialog_wide(action), wired_dialog_wide(alternative) };
	wired_dialog_passwords	passwords = { texts[0], texts[1], { texts[2], texts[3] }, texts[4], texts[5], NULL, NULL, { NULL, NULL } };
	HANDLE					controls = wired_dialog_controls();
	ULONG_PTR				cookie = 0;
	bool					is_active = controls != INVALID_HANDLE_VALUE && ActivateActCtx(controls, &cookie), is_action;

	is_action = DialogBoxIndirectParamW(GetModuleHandleW(NULL), &template.dialog, wired_dialog_window(), wired_dialog_handle, (LPARAM) &passwords) == IDOK;

	if(is_active)
		DeactivateActCtx(0, cookie);

	for(size_t i = 0; i < sizeof(texts) / sizeof(*texts); i++)
		free(texts[i]);

	*password = passwords.answers[0];
	*repeated = passwords.answers[1];

	return is_action;
}

/* The path that the user chooses, to be freed, or NULL. It begins in the folder, if there is one. */
char *wired_dialog_choose_path(wired_dialog_kind kind, const char *folder, const char *name) {
	static const COMDLG_FILTERSPEC	pictures = { L"*.png; *.jpg; *.jpeg; *.gif; *.tif; *.tiff; *.bmp", L"*.png;*.jpg;*.jpeg;*.gif;*.tif;*.tiff;*.bmp" };
	IFileDialog						*dialog = NULL;
	IShellItem						*item = NULL;
	FILEOPENDIALOGOPTIONS			options = 0;
	wchar_t							*wide, *path = NULL;
	char							*result = NULL;
	HRESULT							started = CoInitializeEx(NULL, COINIT_APARTMENTTHREADED);

	if(FAILED(CoCreateInstance(kind == WIRED_DIALOG_SAVE ? &wired_dialog_save_class : &wired_dialog_open_class, NULL, CLSCTX_INPROC_SERVER,
							   &wired_dialog_interface, (void **) &dialog)))
		goto end;

	WIRED_DIALOG_CALL(dialog, GetOptions, &options);
	options |= FOS_FORCEFILESYSTEM | FOS_NOCHANGEDIR | (kind == WIRED_DIALOG_FOLDER ? FOS_PICKFOLDERS : 0);

	/* what is saved there is added to a file that exists */
	WIRED_DIALOG_CALL(dialog, SetOptions, options & ~(FILEOPENDIALOGOPTIONS) FOS_OVERWRITEPROMPT);

	if(kind == WIRED_DIALOG_PICTURE)
		WIRED_DIALOG_CALL(dialog, SetFileTypes, 1, &pictures);

	if(folder && *folder && (wide = wired_dialog_wide(folder))) {
		for(wchar_t *character = wide; *character; character++)
			*character = *character == L'/' ? L'\\' : *character;

		if(SUCCEEDED(SHCreateItemFromParsingName(wide, NULL, &wired_dialog_item_interface, (void **) &item))) {
			WIRED_DIALOG_CALL(dialog, SetFolder, item);
			WIRED_DIALOG_CALL(item, Release);
			item = NULL;
		}

		free(wide);
	}

	if(kind == WIRED_DIALOG_SAVE && name && (wide = wired_dialog_wide(name))) {
		WIRED_DIALOG_CALL(dialog, SetFileName, wide);
		free(wide);
	}

	if(SUCCEEDED(WIRED_DIALOG_CALL(dialog, Show, wired_dialog_window())) && SUCCEEDED(WIRED_DIALOG_CALL(dialog, GetResult, &item)) &&
	   SUCCEEDED(WIRED_DIALOG_CALL(item, GetDisplayName, SIGDN_FILESYSPATH, &path)))
		result = wired_dialog_narrow(path);

	CoTaskMemFree(path);

	if(item)
		WIRED_DIALOG_CALL(item, Release);

	WIRED_DIALOG_CALL(dialog, Release);

end:
	if(SUCCEEDED(started))
		CoUninitialize();

	return result;
}


/* The list changes its selection while the key is still down. */
wired_input wired_last_input(void) {
	wired_input	input = { false, (GetAsyncKeyState(VK_CONTROL) & 0x8000) != 0 };

	for(int key = VK_PRIOR; key <= VK_DOWN && !input.is_key; key++)
		input.is_key = (GetAsyncKeyState(key) & 0x8000) != 0;

	for(int key = '0'; key <= 'Z' && !input.is_key; key++)
		input.is_key = (GetAsyncKeyState(key) & 0x8000) != 0;

	return input;
}
