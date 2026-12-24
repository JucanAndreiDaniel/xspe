// SPDX-License-Identifier: GPL-3.0-or-later
// os_unix_kit: the header tools/osgen/osnums.lisp makes for Linux on x86-64 against this host's own headers, and a
// call made through it.
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stddef.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

#include "linux_x86_64.h"

#define SAME(x) _Static_assert(XSPE_##x == x, #x)
#define CALL(x) _Static_assert(XSPE_NR_##x == SYS_##x, #x)
#define AT(f) _Static_assert(XSPE_OFFSETOF_stat_##f == offsetof(struct stat, f), #f)

CALL(read); CALL(write); CALL(open); CALL(openat); CALL(close); CALL(lseek); CALL(getpid); CALL(exit_group);
CALL(mmap); CALL(fstat); CALL(clock_gettime); CALL(pipe2); CALL(mkdirat); CALL(kill);
SAME(EPERM); SAME(ENOENT); SAME(EBADF); SAME(ENOSYS); SAME(ENOTEMPTY); SAME(ECONNREFUSED);
SAME(O_CREAT); SAME(O_EXCL); SAME(O_TRUNC); SAME(O_APPEND); SAME(O_NONBLOCK); SAME(O_CLOEXEC); SAME(O_DIRECTORY);
SAME(PROT_WRITE); SAME(MAP_PRIVATE); SAME(MAP_ANONYMOUS); SAME(SIGSEGV); SAME(SIGBUS); SAME(AT_FDCWD);
_Static_assert(XSPE_SIZEOF_stat == sizeof(struct stat), "stat");
AT(st_dev); AT(st_ino); AT(st_nlink); AT(st_mode); AT(st_rdev); AT(st_size); AT(st_blocks);

int main(void)
{
	if (xspe_getpid() != getpid())
		return 1;
	if (xspe_write(-1, 0, 0) != -EBADF)
		return 2;
	return xspe_write(1, (long)"kit: ok\n", 8) != 8;
}
