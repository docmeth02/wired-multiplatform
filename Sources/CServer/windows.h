/* What the application and its helper both need to know of the pipe between them. */

#ifndef WIRED_SERVER_WINDOWS_H
#define WIRED_SERVER_WINDOWS_H

#include <stdbool.h>
#include <stdio.h>
#include <windows.h>

#define WIRED_IDENTITY_SIZE		64

/* The device and number of a file or folder, which no path or link to it changes. */
static inline bool wired_file_identity(const wchar_t *path, char *identity) {
	BY_HANDLE_FILE_INFORMATION	information;
	HANDLE						file = CreateFileW(path, FILE_READ_ATTRIBUTES, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL,
		OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, NULL);
	bool						is_found;

	if(file == INVALID_HANDLE_VALUE)
		return false;

	is_found = GetFileInformationByHandle(file, &information);
	CloseHandle(file);

	if(is_found)
		snprintf(identity, WIRED_IDENTITY_SIZE, "%lu:%llu", information.dwVolumeSerialNumber,
			(unsigned long long) information.nFileIndexHigh << 32 | information.nFileIndexLow);

	return is_found;
}

/* That of the helper which uses the data folder. */
static inline bool wired_pipe_name(const wchar_t *folder, wchar_t *name, size_t size) {
	char	identity[WIRED_IDENTITY_SIZE];

	if(!wired_file_identity(folder, identity))
		return false;

	swprintf(name, size, L"\\\\.\\pipe\\wired-server-agent-%hs", identity);

	return true;
}

#endif
