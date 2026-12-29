/* Reaches the program that runs the server, see Sources/ServerAgent. */

#ifndef WIRED_SERVER_H
#define WIRED_SERVER_H

#ifdef __linux__

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/un.h>
#include <unistd.h>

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
