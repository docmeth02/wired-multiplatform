/* Runs the server for the application, which can be closed meanwhile: wired-server-agent <data folder> <path of wired> [argument]...

   It listens at the socket "agent" in the data folder. A connection sends one letter and gets one line:

     ?   "<process> <port> <file>": of the server; the port is 0 until it listens for connections and transfers, the file is the
         device and number of its program, which an update replaces
     t   ends the server, h reloads its settings, r registers with trackers, i indexes the files: "ok" or an error

   In the sandbox of a Flatpak the application can't see the processes of the time before it was closed, so it has no other
   way to reach the server. The agent ends with the server; its result is in the file "agent.result". */

#define _GNU_SOURCE

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <gio/gio.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/prctl.h>
#include <sys/signalfd.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>

#define LOCK_FILE		"agent.lock"
#define SOCKET_FILE		"agent"
#define RESULT_FILE		"agent.result"
/* the computer stays awake while this file exists */
#define AWAKE_FILE		"keep-awake"
#define AWAKE_INTERVAL	2000

static GDBusConnection	*bus;
static char				*inhibition;
static char				program[64];

/* Asks the desktop through its portal, which works in a sandbox too. */
static void keep_awake(bool awake) {
	GVariantBuilder	options;
	GVariant		*reply;

	if(awake == (inhibition != NULL))
		return;

	if(!bus)
		bus = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, NULL);

	if(!bus)
		return;

	if(!awake) {
		reply = g_dbus_connection_call_sync(bus, "org.freedesktop.portal.Desktop", inhibition, "org.freedesktop.portal.Request", "Close",
			NULL, NULL, G_DBUS_CALL_FLAGS_NONE, 1000, NULL, NULL);
		g_clear_pointer(&inhibition, g_free);
	} else {
		g_variant_builder_init(&options, G_VARIANT_TYPE_VARDICT);
		g_variant_builder_add(&options, "{sv}", "reason", g_variant_new_string("Wired Classic Server"));
		/* 4 is going to sleep */
		reply = g_dbus_connection_call_sync(bus, "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
			"org.freedesktop.portal.Inhibit", "Inhibit", g_variant_new("(sua{sv})", "", 4u, &options), G_VARIANT_TYPE("(o)"),
			G_DBUS_CALL_FLAGS_NONE, 1000, NULL, NULL);

		if(reply)
			g_variant_get(reply, "(o)", &inhibition);
	}

	g_clear_pointer(&reply, g_variant_unref);
}

/* The lowest port at which a process listens, or 0 if there are fewer than two. */
static int listening_port(pid_t process) {
	static const char	*const tables[] = { "tcp", "tcp6" };
	unsigned long		sockets[256], inode;
	char				path[64], target[64], line[512];
	struct dirent		*entry;
	ssize_t				length;
	unsigned int		port, state;
	size_t				i, count = 0;
	FILE				*file;
	DIR					*folder;
	int					lowest = 0, highest = 0;

	snprintf(path, sizeof(path), "/proc/%d/fd", process);
	folder = opendir(path);

	if(!folder)
		return 0;

	while((entry = readdir(folder)) && count < sizeof(sockets) / sizeof(*sockets)) {
		length = readlinkat(dirfd(folder), entry->d_name, target, sizeof(target) - 1);

		if(length > 0) {
			target[length] = '\0';

			if(sscanf(target, "socket:[%lu]", &inode) == 1)
				sockets[count++] = inode;
		}
	}

	closedir(folder);

	for(i = 0; i < 2; i++) {
		snprintf(path, sizeof(path), "/proc/%d/net/%s", process, tables[i]);
		file = fopen(path, "re");

		while(file && fgets(line, sizeof(line), file)) {
			/* 10 is listening */
			if(sscanf(line, " %*d: %*[0-9A-Fa-f]:%x %*[0-9A-Fa-f]:%*x %x %*s %*s %*s %*s %*s %lu", &port, &state, &inode) != 3 || state != 10)
				continue;

			for(size_t j = 0; j < count; j++) {
				if(sockets[j] == inode) {
					lowest = lowest == 0 || (int) port < lowest ? (int) port : lowest;
					highest = (int) port > highest ? (int) port : highest;
				}
			}
		}

		if(file)
			fclose(file);
	}

	return highest > lowest ? lowest : 0;
}

static void answer(int listener, pid_t server) {
	static const struct { char letter; int number; } commands[] = { { 't', SIGTERM }, { 'h', SIGHUP }, { 'r', SIGUSR1 }, { 'i', SIGUSR2 } };
	struct timeval	timeout = { 1, 0 };
	char			letter, line[256] = "unknown\n";
	size_t			i;
	int				fd = accept4(listener, NULL, NULL, SOCK_CLOEXEC);

	if(fd < 0)
		return;

	/* nobody may keep the agent from its work */
	setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));
	setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, sizeof(timeout));

	if(recv(fd, &letter, 1, 0) == 1) {
		if(letter == '?')
			snprintf(line, sizeof(line), "%d %d %s\n", server, listening_port(server), program);

		for(i = 0; i < sizeof(commands) / sizeof(*commands); i++) {
			/* it was not waited for yet, so the number can't belong to another process */
			if(commands[i].letter == letter)
				snprintf(line, sizeof(line), "%s\n", kill(server, commands[i].number) == 0 ? "ok" : strerror(errno));
		}

		send(fd, line, strlen(line), MSG_NOSIGNAL);
	}

	close(fd);
}

static int listen_at_socket(void) {
	struct sockaddr_un	address = { .sun_family = AF_UNIX, .sun_path = SOCKET_FILE };
	int					fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);

	/* a former one is left after a crash, and the lock says that nobody uses it */
	unlink(SOCKET_FILE);

	if(fd < 0 || bind(fd, (struct sockaddr *) &address, sizeof(address)) < 0 || chmod(SOCKET_FILE, 0600) < 0 || listen(fd, 8) < 0)
		return -1;

	return fd;
}

static void write_result(const char *text, int number) {
	FILE	*file = fopen(RESULT_FILE, "we");

	if(file) {
		fprintf(file, "%s %d\n", text, number);
		fclose(file);
	}
}

static pid_t start_server(char **arguments) {
	pid_t	agent = getpid(), server = fork();
	int		null;

	if(server != 0)
		return server;

	/* a server that nobody can reach must not stay */
	prctl(PR_SET_PDEATHSIG, SIGTERM);

	if(getppid() != agent)
		_exit(1);

	null = open("/dev/null", O_RDWR | O_CLOEXEC);
	dup2(null, 0);
	dup2(null, 1);
	dup2(null, 2);
	execv(arguments[0], arguments);
	write_result("start", errno);
	_exit(127);
}

int main(int argc, char **argv) {
	struct signalfd_siginfo	info;
	struct pollfd			fds[2];
	struct stat				status;
	sigset_t				signals;
	pid_t					server;
	int						lock, result;

	if(argc < 3) {
		fprintf(stderr, "usage: %s <data folder> <path of wired> [argument]...\n", argv[0]);

		return 2;
	}

	/* what the application has open; it waits for the end of this program until one of them is closed */
	close_range(3, ~0u, 0);

	if(chdir(argv[1]) < 0) {
		perror(argv[1]);

		return 1;
	}

	/* two servers would use the same files */
	lock = open(LOCK_FILE, O_RDWR | O_CREAT | O_CLOEXEC, 0600);

	if(lock < 0 || flock(lock, LOCK_EX | LOCK_NB) < 0) {
		perror(LOCK_FILE);

		return 1;
	}

	unlink(RESULT_FILE);

	if(stat(argv[2], &status) == 0)
		snprintf(program, sizeof(program), "%lu:%lu", (unsigned long) status.st_dev, (unsigned long) status.st_ino);
	else
		strcpy(program, "-");

	sigemptyset(&signals);
	sigaddset(&signals, SIGCHLD);
	sigaddset(&signals, SIGTERM);
	sigaddset(&signals, SIGINT);
	sigaddset(&signals, SIGHUP);

	fds[1].fd = signalfd(-1, &signals, SFD_CLOEXEC | SFD_NONBLOCK);
	fds[1].events = POLLIN;

	if(fds[1].fd < 0) {
		perror("signalfd");

		return 1;
	}

	/* the application goes on once the agent can be reached, and the agent stays when it ends */
	fds[0].fd = listen_at_socket();
	fds[0].events = POLLIN;

	if(fds[0].fd < 0) {
		perror(SOCKET_FILE);

		return 1;
	}

	if(daemon(1, 0) < 0) {
		perror("daemon");

		return 1;
	}

	server = start_server(argv + 2);

	if(server < 0) {
		write_result("start", errno);
		unlink(SOCKET_FILE);

		return 1;
	}

	/* only now, as the server would inherit it */
	sigprocmask(SIG_BLOCK, &signals, NULL);

	while(waitpid(server, &result, WNOHANG) != server) {
		keep_awake(stat(AWAKE_FILE, &status) == 0);

		if(poll(fds, 2, AWAKE_INTERVAL) <= 0)
			continue;

		/* the end of the session is that of the server too */
		while(read(fds[1].fd, &info, sizeof(info)) == sizeof(info)) {
			if(info.ssi_signo != SIGCHLD)
				kill(server, SIGTERM);
		}

		/* a server that has ended is waited for first, instead of answering for it */
		if(fds[0].revents && !fds[1].revents)
			answer(fds[0].fd, server);
	}

	if(access(RESULT_FILE, F_OK) < 0)
		write_result(WIFSIGNALED(result) ? "signal" : "exit", WIFSIGNALED(result) ? WTERMSIG(result) : WEXITSTATUS(result));

	unlink(SOCKET_FILE);

	return 0;
}
