/* What the application and its helper both need to know of the pipe between them. */

#ifndef WIRED_SERVER_WINDOWS_H
#define WIRED_SERVER_WINDOWS_H

#include <winsock2.h>
#include <ws2tcpip.h>

#include <iphlpapi.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>

#define WIRED_IDENTITY_SIZE		64

/* The device and number of a file or folder, which no path or link to it changes. */
static inline bool wired_handle_identity(HANDLE file, char *identity) {
	BY_HANDLE_FILE_INFORMATION	information;

	if(!GetFileInformationByHandle(file, &information))
		return false;

	snprintf(identity, WIRED_IDENTITY_SIZE, "%lu:%llu", information.dwVolumeSerialNumber,
		(unsigned long long) information.nFileIndexHigh << 32 | information.nFileIndexLow);

	return true;
}

static inline bool wired_file_identity(const wchar_t *path, char *identity) {
	HANDLE	file = CreateFileW(path, FILE_READ_ATTRIBUTES, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL,
		OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, NULL);
	bool	is_found;

	if(file == INVALID_HANDLE_VALUE)
		return false;

	is_found = wired_handle_identity(file, identity);
	CloseHandle(file);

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

/* Reads what is there or writes everything. Returns the number of bytes, or -1 if the other side is gone or takes too long. */
static inline int wired_pipe_transfer(HANDLE pipe, bool is_reading, char *data, DWORD size, DWORD timeout) {
	OVERLAPPED	overlapped;
	DWORD		count = 0;
	bool		is_done;

	ZeroMemory(&overlapped, sizeof(overlapped));
	overlapped.hEvent = CreateEventW(NULL, TRUE, FALSE, NULL);
	is_done = is_reading ? ReadFile(pipe, data, size, NULL, &overlapped) : WriteFile(pipe, data, size, NULL, &overlapped);

	if(is_done || GetLastError() == ERROR_IO_PENDING) {
		if(WaitForSingleObject(overlapped.hEvent, timeout) != WAIT_OBJECT_0)
			CancelIoEx(pipe, &overlapped);

		is_done = GetOverlappedResult(pipe, &overlapped, &count, TRUE);
	}

	CloseHandle(overlapped.hEvent);

	return is_done ? (int) count : -1;
}

/* Calls the function for each port at which a process listens. */
static inline void wired_each_listener(void (*use)(DWORD process, int port, void *context), void *context) {
	static const ULONG	families[] = { AF_INET, AF_INET6 };

	for(size_t i = 0; i < 2; i++) {
		void	*table = NULL;
		ULONG	size = 0;
		DWORD	error;

		/* it can grow in between */
		while((error = GetExtendedTcpTable(table, &size, FALSE, families[i], TCP_TABLE_OWNER_PID_LISTENER, 0)) == ERROR_INSUFFICIENT_BUFFER) {
			free(table);
			table = malloc(size);

			if(!table)
				return;
		}

		for(DWORD j = 0; error == NO_ERROR && table && j < *(DWORD *) table; j++) {
			const MIB_TCPTABLE_OWNER_PID	*rows = (const MIB_TCPTABLE_OWNER_PID *) table;
			const MIB_TCP6TABLE_OWNER_PID	*rows6 = (const MIB_TCP6TABLE_OWNER_PID *) table;

			if(i == 0)
				use(rows->table[j].dwOwningPid, ntohs((u_short) rows->table[j].dwLocalPort), context);
			else
				use(rows6->table[j].dwOwningPid, ntohs((u_short) rows6->table[j].dwLocalPort), context);
		}

		free(table);
	}
}

#endif
