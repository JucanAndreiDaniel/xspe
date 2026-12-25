/* SPDX-License-Identifier: GPL-3.0-or-later */
/* Regression test for #4780: cbcaot's runtime (runtime.c and linux_rt.c) does not copy
 * untouched zero pages of initialized data into the image memfd, aligns the memfd offset
 * for 2 MiB huge pages, keeps host-callable function pointers working without copying code
 * pages, and preserves fork() isolation with the shifted memfd offset. */
#include <stdint.h>
#include <stdio.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>

static struct {
	uint64_t head;
	unsigned char hole[6u << 20];
	uint64_t tail;
} sparse = {0x1122334455667788ull, {0}, 0x99aabbccddeeff00ull};

static int
twice(int x)
{
	return 2 * x;
}

static int (*volatile fn)(int) = twice;

int
main(void)
{
	uintptr_t lo = ((uintptr_t)sparse.hole + (2u << 20) - 1u) & ~((uintptr_t)(2u << 20) - 1u);
	unsigned char vec[512];
	int res = 0, i, st = 0;
	pid_t pid;

	/* Before touching the interior 2 MiB-aligned zero hole, none of its pages may be resident. */
	if (mincore((void *)lo, 2u << 20, vec) != 0) {
		printf("mincore failed\n");
		return 1;
	}
	for (i = 0; i < 512; i++)
		res += (vec[i] & 1);
	if (res != 0) {
		printf("sparse zero hole populated: %d of 512 pages resident\n", res);
		return 1;
	}
	if (sparse.head != 0x1122334455667788ull || sparse.tail != 0x99aabbccddeeff00ull ||
	    sparse.hole[3u << 20] != 0) {
		printf("data mismatch\n");
		return 1;
	}
	if (fn(21) != 42) {
		printf("fn mismatch: %d\n", fn(21));
		return 1;
	}
	sparse.hole[3u << 20] = 0x5Au;
	fflush(stdout);
	pid = fork();
	if (pid < 0) {
		printf("fork failed\n");
		return 1;
	}
	if (pid == 0) {
		int ok = sparse.head == 0x1122334455667788ull && sparse.tail == 0x99aabbccddeeff00ull &&
			 sparse.hole[3u << 20] == 0x5Au && fn(21) == 42;
		sparse.hole[3u << 20] = 0xC3u;
		_exit(ok ? 0 : 2);
	}
	if (waitpid(pid, &st, 0) != pid || !WIFEXITED(st) || WEXITSTATUS(st) != 0) {
		printf("child failed: 0x%x\n", st);
		return 1;
	}
	if (sparse.hole[3u << 20] != 0x5Au) {
		printf("parent mutated by child: 0x%x\n", sparse.hole[3u << 20]);
		return 1;
	}
	printf("sparse_load: ok (resident 0, fn 42, fork ok)\n");
	return 0;
}
