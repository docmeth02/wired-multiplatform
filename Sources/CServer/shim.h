/* Reaches the program that runs the server, see Sources/ServerAgent. */

#ifndef WIRED_SERVER_H
#define WIRED_SERVER_H

#ifdef __linux__

#include <errno.h>
#include <fcntl.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <sys/time.h>
#include <sys/un.h>
#include <sys/xattr.h>
#include <unistd.h>

/* Never replaces anything: it fails, or both get the name of the other. Not every volume can do this. */
static inline int wired_rename(const char *path, const char *new_path, bool exchanges) {
	/* RENAME_EXCHANGE and RENAME_NOREPLACE */
	return (int) syscall(SYS_renameat2, AT_FDCWD, path, AT_FDCWD, new_path, exchanges ? 2 : 1);
}

/* Those that programs of the user have given a file. The others belong to the system. */
static inline void wired_copy_user_attributes(int source, int target) {
	ssize_t	size = flistxattr(source, NULL, 0), length;
	char	*names = size > 0 ? (char *) malloc((size_t) size) : NULL, *value;

	if(names)
		size = flistxattr(source, names, (size_t) size);

	for(char *name = names; name && size > 0 && name < names + size; name += strlen(name) + 1) {
		if(strncmp(name, "user.", 5) != 0 || (length = fgetxattr(source, name, NULL, 0)) < 0)
			continue;

		value = (char *) malloc((size_t) length + 1);

		if(value && (length = fgetxattr(source, name, value, (size_t) length)) >= 0)
			fsetxattr(target, name, value, (size_t) length, 0);

		free(value);
	}

	free(names);
}

/* Gets the line that answers a letter. Returns -1 if the agent of the data folder doesn't run. */
static inline int wired_agent_ask(const char *folder, char letter, char *answer, size_t size) {
	struct sockaddr_un	address = { .sun_family = AF_UNIX };
	struct timeval		timeout = { 5, 0 };
	size_t				length = 0;
	ssize_t				count = -1;
	int					directory = open(folder, O_RDONLY | O_DIRECTORY | O_CLOEXEC), fd, error;

	if(directory < 0)
		return -1;

	/* the path of the folder can be longer than an address allows */
	snprintf(address.sun_path, sizeof(address.sun_path), "/proc/self/fd/%d/agent", directory);
	fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);

	if(fd >= 0) {
		setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
		setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));

		if(connect(fd, (struct sockaddr *) &address, sizeof(address)) == 0 && send(fd, &letter, 1, MSG_NOSIGNAL) == 1) {
			while(length < size - 1 && (count = recv(fd, answer + length, size - 1 - length, 0)) > 0)
				length += (size_t) count;
		}
	}

	error = errno;
	answer[length] = '\0';

	/* it ended while it answered */
	if(!strchr(answer, '\n'))
		length = 0;

	answer[strcspn(answer, "\n")] = '\0';

	if(fd >= 0)
		close(fd);

	close(directory);

	/* it ended before it answered */
	errno = (count == 0 && length == 0) ? ECONNRESET : error;

	return length > 0 ? 0 : -1;
}

#endif

#ifdef _WIN32
#include "windows-application.h"
#endif

#endif
