/* What the application needs of Windows and of the DLL that it shares with the server. All text is UTF-8. */

#ifndef WIRED_SERVER_WINDOWS_APPLICATION_H
#define WIRED_SERVER_WINDOWS_APPLICATION_H

#include "windows.h"

#include <errno.h>
#include <fcntl.h>
#include <io.h>
#include <string.h>
#include <time.h>

/* that of libwired */
#define WIRED_PATH_SIZE		4096

/* Of libwired, see wi-windows.h there. It can't be included, as it takes the place of functions of the C library. These treat files
   as the server does: with its locks and rights, and replacing those that are open. Paths begin with a slash, as in "/C:/Folder". */
int			wi_windows_open(const char *, int, ...);
int			wi_windows_mkstemp(char *);
int			wi_windows_flock(int, int);
int			wi_windows_mkdir(const char *, int);
int			wi_windows_unlink(const char *);
int			wi_windows_rename(const char *, const char *);
int			wi_windows_symlink(const char *, const char *);
ptrdiff_t	wi_windows_readlink(const char *, char *, size_t);
char *		wi_windows_realpath(const char *, char *);
int			wi_windows_link(const char *, const char *);
int			wi_windows_access(const char *, int);
int			wi_windows_rmdir(const char *);
int			wi_windows_rename_exclusive(const char *, const char *);

struct wi_windows_stat {
	unsigned int		st_dev;
	unsigned long long	st_ino;
	unsigned int		st_mode, st_nlink, st_uid, st_gid, st_rdev;
	long long			st_size, st_blocks;
	unsigned int		st_blksize;
	time_t				st_atime, st_mtime, st_ctime, st_birthtime;
	struct timespec		st_mtim;
};

struct wi_windows_dirent {
	unsigned char		d_type;
	char				d_name[1024];
};

struct wi_windows_dir;

int			wi_windows_stat(const char *, struct wi_windows_stat *);
int			wi_windows_lstat(const char *, struct wi_windows_stat *);
int			wi_windows_fstat(int, struct wi_windows_stat *);
struct wi_windows_dir *		wi_windows_opendir(const char *);
struct wi_windows_dirent *	wi_windows_readdir(struct wi_windows_dir *);
int			wi_windows_closedir(struct wi_windows_dir *);

/* O_NOFOLLOW there */
#define WIRED_NO_LINKS		0x10000000

static inline int wired_status(const char *path, bool follows_links, struct wi_windows_stat *status) {
	return follows_links ? wi_windows_stat(path, status) : wi_windows_lstat(path, status);
}

/* NULL at the end, or if it fails. */
static inline const char *wired_next_name(struct wi_windows_dir *directory) {
	struct wi_windows_dirent	*entry = wi_windows_readdir(directory);

	return entry ? entry->d_name : NULL;
}

static inline int wired_open_without_links(const char *path) {
	return wi_windows_open(path, _O_RDONLY | _O_BINARY | _O_NOINHERIT | WIRED_NO_LINKS);
}

/* Fails if something is there. With 0600, only the user can read it. */
static inline int wired_create(const char *path, int mode) {
	return wi_windows_open(path, _O_WRONLY | _O_CREAT | _O_EXCL | _O_BINARY | _O_NOINHERIT | WIRED_NO_LINKS, mode);
}

static inline bool wired_copy_handle_times(HANDLE source, HANDLE target) {
	FILETIME	created, accessed, written;

	return GetFileTime(source, &created, &accessed, &written) && SetFileTime(target, &created, &accessed, &written);
}

static inline bool wired_copy_times(int source, int target) {
	return wired_copy_handle_times((HANDLE) _get_osfhandle(source), (HANDLE) _get_osfhandle(target));
}

static inline DWORD wired_drives(void) {
	return GetLogicalDrives();
}

static inline wchar_t *wired_wide(const char *text) {
	int		length = MultiByteToWideChar(CP_UTF8, 0, text, -1, NULL, 0);
	wchar_t	*wide = (wchar_t *) malloc((size_t) length * sizeof(wchar_t));

	if(wide)
		MultiByteToWideChar(CP_UTF8, 0, text, -1, wide, length);

	return wide;
}

static inline char *wired_narrow(const wchar_t *wide) {
	int		length = WideCharToMultiByte(CP_UTF8, 0, wide, -1, NULL, 0, NULL, NULL);
	char	*text = (char *) malloc((size_t) length);

	if(text)
		WideCharToMultiByte(CP_UTF8, 0, wide, -1, text, length, NULL, NULL);

	return text;
}

static inline int wired_open_for_reading(const char *path) {
	return wi_windows_open(path, _O_RDONLY | _O_BINARY | _O_NOINHERIT);
}

/* The path has a slash before the drive. Only libwired knows what a name such as "a:b" is on the disk, but it can't open a folder to
   change it. */
static inline HANDLE wired_open_handle(const char *path, DWORD access) {
	int		fd = wired_open_without_links(path);
	DWORD	length = fd >= 0 ? GetFinalPathNameByHandleW((HANDLE) _get_osfhandle(fd), NULL, 0, 0) : 0;
	wchar_t	*wide = length > 0 ? (wchar_t *) malloc((length + 1) * sizeof(wchar_t)) : NULL;
	HANDLE	file = INVALID_HANDLE_VALUE;

	if(wide) {
		DWORD	size = length + 1;

		length = GetFinalPathNameByHandleW((HANDLE) _get_osfhandle(fd), wide, size, 0);

		/* It is longer if somebody has renamed a folder meanwhile. */
		if(length > 0 && length < size)
			file = CreateFileW(wide, access, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL, OPEN_EXISTING,
				FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OPEN_REPARSE_POINT, NULL);
	}

	free(wide);

	if(fd >= 0)
		_close(fd);

	return file;
}

static inline bool wired_copy_folder_times(const char *source_path, const char *target_path) {
	HANDLE	source = wired_open_handle(source_path, FILE_READ_ATTRIBUTES);
	HANDLE	target = wired_open_handle(target_path, FILE_WRITE_ATTRIBUTES);
	bool	is_copied = source != INVALID_HANDLE_VALUE && target != INVALID_HANDLE_VALUE && wired_copy_handle_times(source, target);

	if(source != INVALID_HANDLE_VALUE)
		CloseHandle(source);

	if(target != INVALID_HANDLE_VALUE)
		CloseHandle(target);

	return is_copied;
}

/* Writes what the system still has of a file to the disk. */
static inline bool wired_flush(const char *path) {
	char	*name = (char *) malloc(strlen(path) + 2);
	int		fd = -1;
	bool	is_flushed;

	if(name) {
		sprintf(name, "/%s", path);
		fd = wi_windows_open(name, _O_RDWR | _O_BINARY | _O_NOINHERIT);
	}

	free(name);
	is_flushed = fd >= 0 && _commit(fd) == 0;

	if(fd >= 0)
		_close(fd);

	return is_flushed;
}

static inline bool wired_free_space(const char *folder, unsigned long long *size) {
	wchar_t			*wide = wired_wide(folder);
	ULARGE_INTEGER	available;
	bool			is_known = wide && GetDiskFreeSpaceExW(wide, &available, NULL, NULL);

	free(wide);

	if(is_known)
		*size = available.QuadPart;

	return is_known;
}

/* A text that is another one after each login, to be freed, or NULL. */
static inline char *wired_login_session(void) {
	TOKEN_STATISTICS	statistics;
	HANDLE				token;
	DWORD				size = sizeof(DWORD), boot = 0;
	char				*text = NULL;

	/* the numbers of logins begin anew with the computer */
	RegGetValueW(HKEY_LOCAL_MACHINE, L"SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Memory Management\\PrefetchParameters", L"BootId",
		RRF_RT_REG_DWORD, NULL, &boot, &size);

	if(!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token))
		return NULL;

	if(GetTokenInformation(token, TokenStatistics, &statistics, sizeof(statistics), &size) && (text = (char *) malloc(64)))
		snprintf(text, 64, "%lu:%lx:%lx", boot, statistics.AuthenticationId.HighPart, statistics.AuthenticationId.LowPart);

	CloseHandle(token);

	return text;
}

/* Only files can be locked, so there is one for that in the folder. Returns -1 with EWOULDBLOCK if somebody else has it. */
static inline int wired_lock_folder(const char *path) {
	size_t	size = strlen(path) + sizeof("/.lock");
	char	*name = (char *) malloc(size);
	int		fd, error;

	if(!name)
		return -1;

	snprintf(name, size, "%s/.lock", path);
	fd = wi_windows_open(name, _O_RDWR | _O_CREAT | _O_BINARY | _O_NOINHERIT, 0600);
	free(name);

	/* LOCK_EX | LOCK_NB */
	if(fd >= 0 && wi_windows_flock(fd, 2 | 4) < 0) {
		error = errno;
		_close(fd);
		errno = error;

		return -1;
	}

	return fd;
}

/* The folder of the program that this code is in: for tests, that is not the one of the process. */
static inline char *wired_program_folder(void) {
	static const char	anchor = 0;
	wchar_t				path[4096], *name;
	HMODULE				module;
	DWORD				length;

	if(!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT, (const wchar_t *) &anchor, &module))
		return NULL;

	length = GetModuleFileNameW(module, path, sizeof(path) / sizeof(*path));
	name = length > 0 && length < sizeof(path) / sizeof(*path) ? wcsrchr(path, L'\\') : NULL;

	if(!name)
		return NULL;

	*name = L'\0';

	return wired_narrow(path);
}

/* With the whole names in place of short ones such as "DOCUME~1", which libwired refuses, or NULL if nothing is there. */
static inline char *wired_long_path(const char *path) {
	wchar_t	*wide = wired_wide(path), *whole;
	DWORD	length = wide ? GetLongPathNameW(wide, NULL, 0) : 0;
	char	*result = NULL;

	whole = length > 0 ? (wchar_t *) calloc(length, sizeof(wchar_t)) : NULL;

	if(whole && GetLongPathNameW(wide, whole, length) > 0)
		result = wired_narrow(whole);

	free(whole);
	free(wide);

	return result;
}

/* The device and number of a file, or false. */
static inline bool wired_identity(const char *path, char *identity) {
	wchar_t	*wide = wired_wide(path);
	bool	is_found = wide && wired_file_identity(wide, identity);

	free(wide);

	return is_found;
}

static inline bool wired_descriptor_identity(int fd, char *identity) {
	return wired_handle_identity((HANDLE) _get_osfhandle(fd), identity);
}

/* Also true for a link that leads nowhere. */
static inline bool wired_exists(const char *path) {
	wchar_t	*wide = wired_wide(path);
	bool	exists = wide && GetFileAttributesW(wide) != INVALID_FILE_ATTRIBUTES;

	free(wide);

	return exists;
}

/* The line that answers a letter. Returns -1 if the agent of the data folder doesn't run. */
static inline int wired_agent_ask(const char *folder, char letter, char *answer, size_t size) {
	wchar_t		*wide = wired_wide(folder), name[128];
	HANDLE		pipe = INVALID_HANDLE_VALUE;
	size_t		length = 0;
	int			count = 0;
	ULONGLONG	deadline = GetTickCount64() + 5000;
	bool		is_named = wide && wired_pipe_name(wide, name, sizeof(name) / sizeof(*name));

	free(wide);
	*answer = '\0';

	/* another program at the pipe could otherwise act as the user */
	while(is_named && (pipe = CreateFileW(name, GENERIC_READ | GENERIC_WRITE, 0, NULL, OPEN_EXISTING,
		FILE_FLAG_OVERLAPPED | SECURITY_SQOS_PRESENT | SECURITY_IDENTIFICATION, NULL)) == INVALID_HANDLE_VALUE) {
		if(GetLastError() != ERROR_PIPE_BUSY || GetTickCount64() > deadline)
			break;

		WaitNamedPipeW(name, 1000);
	}

	if(pipe == INVALID_HANDLE_VALUE) {
		errno = is_named && GetLastError() == ERROR_PIPE_BUSY ? ETIMEDOUT : ENOENT;

		return -1;
	}

	if(wired_pipe_transfer(pipe, false, &letter, 1, 5000) == 1) {
		while(length < size - 1 && !strchr(answer, '\n') &&
			  (count = wired_pipe_transfer(pipe, true, answer + length, (DWORD) (size - 1 - length), 5000)) > 0) {
			length += (size_t) count;
			answer[length] = '\0';
		}
	}

	CloseHandle(pipe);

	/* it ended before it answered */
	if(!strchr(answer, '\n')) {
		errno = ECONNRESET;

		return -1;
	}

	answer[strcspn(answer, "\n")] = '\0';

	return 0;
}

static inline void wired_find_port(DWORD process, int port, void *context) {
	int		*wanted = (int *) context;

	(void) process;

	if(port == *wanted)
		*wanted = 0;
}

static inline bool wired_is_port_in_use(int port) {
	wired_each_listener(wired_find_port, &port);

	return port == 0;
}

/* What an error of Windows means, to be freed. */
static inline char *wired_error_text(unsigned long error) {
	wchar_t	*wide = NULL;
	char	*text;

	FormatMessageW(FORMAT_MESSAGE_ALLOCATE_BUFFER | FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS | FORMAT_MESSAGE_MAX_WIDTH_MASK,
		NULL, error, 0, (wchar_t *) &wide, 0, NULL);
	text = wide ? wired_narrow(wide) : NULL;
	LocalFree(wide);

	return text;
}

/* A text in the registry of the user, to be freed, or NULL. */
static inline char *wired_registry_text(const char *key, const char *name) {
	wchar_t	*wide_key = wired_wide(key), *wide_name = wired_wide(name), *value = NULL;
	char	*text = NULL;
	DWORD	size = 0;

	if(RegGetValueW(HKEY_CURRENT_USER, wide_key, wide_name, RRF_RT_REG_SZ, NULL, NULL, &size) == ERROR_SUCCESS)
		value = (wchar_t *) malloc(size);

	if(value && RegGetValueW(HKEY_CURRENT_USER, wide_key, wide_name, RRF_RT_REG_SZ, NULL, value, &size) == ERROR_SUCCESS)
		text = wired_narrow(value);

	free(value);
	free(wide_name);
	free(wide_key);

	return text;
}

/* Without a text it is removed. Returns an error of Windows. */
static inline long wired_registry_set(const char *key, const char *name, const char *text) {
	wchar_t	*wide_key = wired_wide(key), *wide_name = wired_wide(name), *value = text ? wired_wide(text) : NULL;
	long	error;

	if(!wide_key || !wide_name || (text && !value)) {
		error = ERROR_NOT_ENOUGH_MEMORY;
	} else if(value) {
		error = RegSetKeyValueW(HKEY_CURRENT_USER, wide_key, wide_name, REG_SZ, value, (DWORD) ((wcslen(value) + 1) * sizeof(wchar_t)));
	} else {
		error = RegDeleteKeyValueW(HKEY_CURRENT_USER, wide_key, wide_name);

		if(error == ERROR_FILE_NOT_FOUND)
			error = ERROR_SUCCESS;
	}

	free(value);
	free(wide_name);
	free(wide_key);

	return error;
}

#endif
