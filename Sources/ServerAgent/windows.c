/* Runs the server for the application, which can be closed meanwhile: wired-server-agent <data folder> <path of wired> [argument]...
   When the user signs in, only with the data folder: the rest is in the file "autostart" there, as such a command should not have
   more than 260 characters.

   The counterpart of linux.c with the same letters and answers, but over a named pipe. It shows the server beside the clock too. A
   program without a console can't return to the one that started it: it has started once it closes its standard error, and has
   written the reason there if it could not. */

#define _WIN32_WINNT 0x0A00

#include "../CServer/windows.h"

#include <sddl.h>
#include <shellapi.h>

#define LOCK_FILE			L"agent.lock"
#define RESULT_FILE			L"agent.result"
/* the path of wired and its arguments, a line for each */
#define ARGUMENTS_FILE		L"autostart"
/* the computer stays awake while this file exists */
#define AWAKE_FILE			L"keep-awake"
#define AWAKE_INTERVAL		2000
/* nobody may keep the agent from its work */
#define PIPE_TIMEOUT		1000
#define SIGNAL_ATTEMPTS		40
#define SESSION_END_TIMEOUT	4000

#define APPLICATION			L"Wired Classic Server"
#define ICON_MESSAGE		(WM_APP + 1)
#define ICON_ID				1

enum { MENU_OPEN = 1, MENU_STOP };

/* the numbers of libwired */
enum { SIGNAL_HUP = 1, SIGNAL_TERM = 15, SIGNAL_USR1 = 30, SIGNAL_USR2 = 31 };

typedef struct {
	LANGID			language;
	const wchar_t	*runs, *starts, *open, *stop;
} menu_texts;

static const menu_texts	texts[] = {
	{ LANG_ENGLISH, L"Wired Classic is running on port %d", L"Wired Classic is starting…", L"Open " APPLICATION, L"Stop Server" },
	{ LANG_GERMAN, L"Wired Classic läuft auf Port %d", L"Wired Classic startet …", APPLICATION L" öffnen", L"Server stoppen" },
	{ LANG_FRENCH, L"Wired Classic fonctionne sur le port %d", L"Wired Classic démarre…", L"Ouvrir " APPLICATION, L"Arrêter le serveur" },
	{ LANG_ITALIAN, L"Wired Classic è attivo sulla porta %d", L"Wired Classic si sta avviando…", L"Apri " APPLICATION, L"Arresta il server" },
	{ LANG_JAPANESE, L"Wired Classic はポート %d で実行中です", L"Wired Classic を起動しています…", APPLICATION L" を開く", L"サーバを停止" },
};

static PROCESS_INFORMATION	server;
static char					program[WIRED_IDENTITY_SIZE] = "-";
static UINT					taskbar_message;
static HICON				icon_image;
static bool					is_icon_shown;
/* held while a command is answered */
static SRWLOCK				answer_lock = SRWLOCK_INIT;

static void add_port(DWORD process, int port, void *context) {
	int		*ports = context;

	if(process == server.dwProcessId) {
		ports[0] = ports[0] == 0 || port < ports[0] ? port : ports[0];
		ports[1] = port > ports[1] ? port : ports[1];
	}
}

/* The lowest port at which the server listens, or 0 if there are fewer than two. */
static int listening_port(void) {
	int		ports[2] = { 0, 0 };

	wired_each_listener(add_port, ports);

	return ports[1] > ports[0] ? ports[0] : 0;
}

/* Signals are events that the server creates when it starts. */
static bool send_signal(int number) {
	wchar_t	name[64];
	HANDLE	event;
	bool	is_sent;

	swprintf(name, sizeof(name) / sizeof(*name), L"Global\\libwired-%lu-%d", server.dwProcessId, number);

	for(int i = 0; !(event = OpenEventW(EVENT_MODIFY_STATE, FALSE, name)); i++) {
		if(i == SIGNAL_ATTEMPTS || WaitForSingleObject(server.hProcess, 50) != WAIT_TIMEOUT)
			return false;
	}

	is_sent = SetEvent(event);
	CloseHandle(event);

	return is_sent;
}

__attribute__((noreturn)) static DWORD WINAPI answer_all(void *pipe) {
	static const struct { char letter; int number; } commands[] =
		{ { 't', SIGNAL_TERM }, { 'h', SIGNAL_HUP }, { 'r', SIGNAL_USR1 }, { 'i', SIGNAL_USR2 } };

	while(true) {
		OVERLAPPED	overlapped = { .hEvent = CreateEventW(NULL, TRUE, FALSE, NULL) };
		char		letter, line[256] = "unknown\n";
		DWORD		count;

		if(!ConnectNamedPipe(pipe, &overlapped) && GetLastError() == ERROR_IO_PENDING)
			GetOverlappedResult(pipe, &overlapped, &count, TRUE);

		CloseHandle(overlapped.hEvent);

		AcquireSRWLockExclusive(&answer_lock);

		if(wired_pipe_transfer(pipe, true, &letter, 1, PIPE_TIMEOUT) == 1) {
			if(letter == '?')
				snprintf(line, sizeof(line), "%lu %d %s\n", server.dwProcessId, listening_port(), program);

			for(size_t i = 0; i < sizeof(commands) / sizeof(*commands); i++) {
				if(commands[i].letter == letter)
					strcpy(line, send_signal(commands[i].number) ? "ok\n" : "no answer\n");
			}

			/* the other side closes it after the answer, which would be lost otherwise */
			if(wired_pipe_transfer(pipe, false, line, (DWORD) strlen(line), PIPE_TIMEOUT) > 0)
				wired_pipe_transfer(pipe, true, &letter, 1, PIPE_TIMEOUT);
		}

		DisconnectNamedPipe(pipe);
		ReleaseSRWLockExclusive(&answer_lock);
	}
}

/* Only for the user, also if the agent has the rights of an administrator. */
static HANDLE create_pipe(const wchar_t *folder) {
	SECURITY_ATTRIBUTES	security = { .nLength = sizeof(security) };
	union { TOKEN_USER user; BYTE bytes[sizeof(TOKEN_USER) + SECURITY_MAX_SID_SIZE]; } token_user;
	HANDLE				token, pipe = INVALID_HANDLE_VALUE;
	wchar_t				name[128], rights[256], *user;
	DWORD				length;

	if(!wired_pipe_name(folder, name, sizeof(name) / sizeof(*name)) || !OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token))
		return pipe;

	if(GetTokenInformation(token, TokenUser, &token_user, sizeof(token_user), &length) && ConvertSidToStringSidW(token_user.user.User.Sid, &user)) {
		swprintf(rights, sizeof(rights) / sizeof(*rights), L"D:P(A;;FA;;;%ls)", user);
		LocalFree(user);

		if(ConvertStringSecurityDescriptorToSecurityDescriptorW(rights, SDDL_REVISION_1, &security.lpSecurityDescriptor, NULL)) {
			pipe = CreateNamedPipeW(name, PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED | FILE_FLAG_FIRST_PIPE_INSTANCE,
				PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT | PIPE_REJECT_REMOTE_CLIENTS, 1, 256, 256, 0, &security);
			length = GetLastError();
			LocalFree(security.lpSecurityDescriptor);
			SetLastError(length);
		}
	}

	CloseHandle(token);

	return pipe;
}

static void write_result(const char *text, DWORD number) {
	FILE	*file = _wfopen(RESULT_FILE, L"wb");

	if(file) {
		fprintf(file, "%s %lu\n", text, number);
		fclose(file);
	}
}

static wchar_t ** read_arguments(void) {
	static char		text[32768];
	static wchar_t	wide[32768], *arguments[64];
	FILE			*file = _wfopen(ARGUMENTS_FILE, L"rb");
	size_t			count = 0;
	wchar_t			*line, *next;

	if(!file)
		return NULL;

	text[fread(text, 1, sizeof(text) - 1, file)] = '\0';
	fclose(file);

	if(MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, -1, wide, sizeof(wide) / sizeof(*wide)) == 0)
		return NULL;

	for(line = wide; count < sizeof(arguments) / sizeof(*arguments) - 1 && (next = wcschr(line, L'\n')); line = next + 1) {
		*next = L'\0';
		arguments[count++] = line;
	}

	SetLastError(ERROR_INVALID_DATA);

	return count > 0 ? arguments : NULL;
}

/* As programs take the line apart: backslashes only count before a quote. */
static wchar_t * append_argument(wchar_t *line, const wchar_t *argument) {
	size_t	backslashes = 0;

	*line++ = L'"';

	for(; *argument; argument++) {
		if(*argument == L'"') {
			for(backslashes++; backslashes > 0; backslashes--)
				*line++ = L'\\';
		} else {
			backslashes = *argument == L'\\' ? backslashes + 1 : 0;
		}

		*line++ = *argument;
	}

	for(; backslashes > 0; backslashes--)
		*line++ = L'\\';

	*line++ = L'"';

	return line;
}

/* It gets no files of this program except for an empty one, and ends with it: nobody could reach it any more. */
static bool start_server(wchar_t **arguments) {
	JOBOBJECT_EXTENDED_LIMIT_INFORMATION	limits = { .BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE };
	SECURITY_ATTRIBUTES						inherited = { sizeof(inherited), NULL, TRUE };
	STARTUPINFOEXW							startup = { .StartupInfo = { .cb = sizeof(startup), .dwFlags = STARTF_USESTDHANDLES } };
	HANDLE									job = CreateJobObjectW(NULL, NULL), null;
	SIZE_T									size = 0;
	size_t									length = 1;
	wchar_t									*line, *end;
	DWORD									error;
	bool									is_started = false;

	for(wchar_t **argument = arguments; *argument; argument++)
		length += 2 * wcslen(*argument) + 3;

	null = CreateFileW(L"NUL", GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, &inherited, OPEN_EXISTING, 0, NULL);
	InitializeProcThreadAttributeList(NULL, 1, 0, &size);
	line = end = malloc(length * sizeof(wchar_t));
	startup.lpAttributeList = malloc(size);

	if(!line || !startup.lpAttributeList || !job || null == INVALID_HANDLE_VALUE)
		return false;

	for(wchar_t **argument = arguments; *argument; argument++) {
		end = append_argument(end, *argument);
		*end++ = argument[1] ? L' ' : L'\0';
	}

	startup.StartupInfo.hStdInput = startup.StartupInfo.hStdOutput = startup.StartupInfo.hStdError = null;

	if(SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits, sizeof(limits)) &&
	   InitializeProcThreadAttributeList(startup.lpAttributeList, 1, 0, &size)) {
		if(UpdateProcThreadAttribute(startup.lpAttributeList, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST, &null, sizeof(null), NULL, NULL) &&
		   CreateProcessW(arguments[0], line, NULL, NULL, TRUE, CREATE_NO_WINDOW | CREATE_SUSPENDED | EXTENDED_STARTUPINFO_PRESENT, NULL, NULL,
			   &startup.StartupInfo, &server)) {
			is_started = AssignProcessToJobObject(job, server.hProcess) && ResumeThread(server.hThread) != (DWORD) -1;
		}

		error = GetLastError();

		if(server.hProcess && !is_started)
			TerminateProcess(server.hProcess, 1);

		DeleteProcThreadAttributeList(startup.lpAttributeList);
		SetLastError(error);
	}

	error = GetLastError();
	free(startup.lpAttributeList);
	free(line);
	CloseHandle(null);
	SetLastError(error);

	return is_started;
}

/* The application is beside this program. */
static void application_path(wchar_t *path, DWORD size) {
	DWORD	length = GetModuleFileNameW(NULL, path, size);
	wchar_t	*name = length > 0 && length < size ? wcsrchr(path, L'\\') : NULL;

	if(name && (size_t) (name - path) + wcslen(APPLICATION L".exe") + 2 < size)
		wcscpy(name + 1, APPLICATION L".exe");
	else
		*path = L'\0';
}

static void show_icon(HWND window) {
	NOTIFYICONDATAW	icon = { .cbSize = sizeof(icon), .hWnd = window, .uID = ICON_ID, .uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP,
		.uCallbackMessage = ICON_MESSAGE, .szTip = APPLICATION };
	wchar_t			path[1024];

	if(!icon_image) {
		application_path(path, sizeof(path) / sizeof(*path));
		ExtractIconExW(path, 0, NULL, &icon_image, 1);
	}

	icon.hIcon = icon_image ? icon_image : LoadIconW(NULL, IDI_APPLICATION);
	is_icon_shown = Shell_NotifyIconW(NIM_ADD, &icon);
}

static void open_application(void) {
	wchar_t	path[1024];

	application_path(path, sizeof(path) / sizeof(*path));
	ShellExecuteW(NULL, NULL, path, NULL, NULL, SW_SHOWNORMAL);
}

static void show_menu(HWND window) {
	const menu_texts	*text = texts;
	HMENU				menu = CreatePopupMenu();
	int					port = listening_port();
	wchar_t				state[128];
	POINT				position;

	for(size_t i = 0; i < sizeof(texts) / sizeof(*texts); i++) {
		if(texts[i].language == PRIMARYLANGID(GetUserDefaultUILanguage()))
			text = &texts[i];
	}

	if(port > 0)
		swprintf(state, sizeof(state) / sizeof(*state), text->runs, port);
	else
		wcscpy(state, text->starts);

	AppendMenuW(menu, MF_STRING | MF_GRAYED, 0, state);
	AppendMenuW(menu, MF_SEPARATOR, 0, NULL);
	AppendMenuW(menu, MF_STRING, MENU_OPEN, text->open);
	AppendMenuW(menu, MF_STRING, MENU_STOP, text->stop);
	SetMenuDefaultItem(menu, MENU_OPEN, FALSE);
	GetCursorPos(&position);
	/* without this, a click elsewhere would not close it */
	SetForegroundWindow(window);

	switch(TrackPopupMenu(menu, TPM_RIGHTBUTTON | TPM_RETURNCMD | TPM_NONOTIFY, position.x, position.y, 0, window, NULL)) {
		case MENU_OPEN:		open_application();			break;
		case MENU_STOP:		send_signal(SIGNAL_TERM);	break;
	}

	PostMessageW(window, WM_NULL, 0, 0);
	DestroyMenu(menu);
}

static LRESULT CALLBACK handle_message(HWND window, UINT message, WPARAM first, LPARAM second) {
	switch(message) {
		case ICON_MESSAGE:
			if(second == WM_LBUTTONUP)
				open_application();
			else if(second == WM_RBUTTONUP)
				show_menu(window);

			return 0;

		case WM_CLOSE:
			send_signal(SIGNAL_TERM);

			return 0;

		/* the end of the session is that of the server too */
		case WM_ENDSESSION:
			if(first && send_signal(SIGNAL_TERM))
				WaitForSingleObject(server.hProcess, SESSION_END_TIMEOUT);

			return 0;
	}

	/* the taskbar was started again and has lost its icons */
	if(message == taskbar_message && message != 0)
		show_icon(window);

	return DefWindowProcW(window, message, first, second);
}

static int fail(const wchar_t *what) {
	DWORD	error = GetLastError();
	wchar_t	*reason = NULL;

	FormatMessageW(FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS, NULL, error, 0, (wchar_t *) &reason, 0, NULL);

	char	line[4096];
	wchar_t	wide[1024];
	int		length;
	DWORD	count;

	_snwprintf(wide, sizeof(wide) / sizeof(*wide), L"%ls: %ls", what, reason ? reason : L"");
	wide[sizeof(wide) / sizeof(*wide) - 1] = L'\0';
	length = WideCharToMultiByte(CP_UTF8, 0, wide, -1, line, sizeof(line), NULL, NULL);

	if(length > 1)
		WriteFile(GetStdHandle(STD_ERROR_HANDLE), line, (DWORD) length - 1, &count, NULL);

	return 1;
}

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE previous, wchar_t *command_line, int show) {
	WNDCLASSW		class = { .lpfnWndProc = handle_message, .hInstance = instance, .lpszClassName = L"WiredServerAgent" };
	NOTIFYICONDATAW	icon = { .cbSize = sizeof(icon), .uID = ICON_ID };
	int				count;
	wchar_t			**arguments = CommandLineToArgvW(GetCommandLineW(), &count), **server_arguments;
	HANDLE			lock, pipe, thread;
	DWORD			result;
	MSG				message;

	if(!arguments || count < 2) {
		SetLastError(ERROR_INVALID_PARAMETER);

		return fail(L"wired-server-agent <data folder> <path of wired> [argument]...");
	}

	if(!SetCurrentDirectoryW(arguments[1]))
		return fail(arguments[1]);

	/* two servers would use the same files */
	lock = CreateFileW(LOCK_FILE, GENERIC_READ | GENERIC_WRITE, 0, NULL, OPEN_ALWAYS, 0, NULL);

	if(lock == INVALID_HANDLE_VALUE)
		return fail(LOCK_FILE);

	pipe = create_pipe(arguments[1]);

	if(pipe == INVALID_HANDLE_VALUE)
		return fail(L"pipe");

	DeleteFileW(RESULT_FILE);
	server_arguments = count > 2 ? arguments + 2 : read_arguments();

	if(!server_arguments) {
		write_result("start", GetLastError());

		return fail(ARGUMENTS_FILE);
	}

	wired_file_identity(server_arguments[0], program);

	/* the application goes on once the agent can be reached */
	CloseHandle(GetStdHandle(STD_ERROR_HANDLE));
	SetStdHandle(STD_ERROR_HANDLE, NULL);

	if(!start_server(server_arguments)) {
		write_result("start", GetLastError());

		return 1;
	}

	thread = CreateThread(NULL, 0, answer_all, pipe, 0, NULL);

	if(!thread) {
		write_result("start", GetLastError());

		return 1;
	}

	/* at the end of the session before the server, which Windows would simply end otherwise */
	SetProcessShutdownParameters(0x3FF, 0);
	SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
	taskbar_message = RegisterWindowMessageW(L"TaskbarCreated");
	RegisterClassW(&class);
	/* it is never shown, but gets what is sent to all windows */
	icon.hWnd = CreateWindowExW(WS_EX_TOOLWINDOW, class.lpszClassName, APPLICATION, WS_POPUP, 0, 0, 0, 0, NULL, NULL, instance, NULL);

	do {
		/* the taskbar can be busy when the user has just signed in */
		if(!is_icon_shown)
			show_icon(icon.hWnd);

		SetThreadExecutionState(ES_CONTINUOUS | (GetFileAttributesW(AWAKE_FILE) != INVALID_FILE_ATTRIBUTES ? ES_SYSTEM_REQUIRED : 0));

		while(PeekMessageW(&message, NULL, 0, 0, PM_REMOVE)) {
			TranslateMessage(&message);
			DispatchMessageW(&message);
		}
	} while(MsgWaitForMultipleObjects(1, &server.hProcess, FALSE, AWAKE_INTERVAL, QS_ALLINPUT) != WAIT_OBJECT_0);

	Shell_NotifyIconW(NIM_DELETE, &icon);
	GetExitCodeProcess(server.hProcess, &result);
	/* a program that crashed ends with a number such as 0xC0000005 */
	write_result(result >= 0xC0000000 ? "crash" : "exit", result);
	/* the answer to the command that ended it */
	AcquireSRWLockExclusive(&answer_lock);

	return 0;
}
