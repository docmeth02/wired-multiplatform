#ifdef _WIN32
#include <wired-client.h>
#else
#include <errno.h>
#include <fcntl.h>
#include <sys/syscall.h>
#include <unistd.h>
#include <wired/wired.h>

/* The renameat2 of Linux, which the headers only show to GNU sources: it fails if there is something with the new name. */
static inline int wired_rename_to_new(const char *from, const char *to) {
	int result = (int) syscall(SYS_renameat2, AT_FDCWD, from, AT_FDCWD, to, 1u);

	/* Some volumes, such as those of a network, can't do this in one step. */
	if(result != 0 && (errno == EINVAL || errno == ENOSYS))
		errno = ENOTSUP;

	return result;
}
#endif
