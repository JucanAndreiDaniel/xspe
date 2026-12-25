/* SPDX-License-Identifier: GPL-3.0-or-later */
/* xcc's C library B6/B3 extensions (tools/xcc/libc/{stdio,sys,string,stdlib,pthread}.c):
 * strcasecmp, strncasecmp, strcasestr, strcoll, ffs, rand/srand, setenv/unsetenv,
 * setvbuf, fdopen, freopen, perror, pthread_key_*, pthread_condattr_*, sched_yield.
 * Lowered by xcc (interpreter and cbcaot) and built by the build's C compiler
 * (driver.c): one golden file for all three. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <sched.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <time.h>
#include <unistd.h>

#ifdef __xspe_cc__
/* declared in tools/xcc/libc/pthread.c until ppdata.lisp carries them */
int pthread_key_create(pthread_key_t *key, void (*dtor)(void *));
int pthread_key_delete(pthread_key_t key);
void *pthread_getspecific(pthread_key_t key);
int pthread_setspecific(pthread_key_t key, const void *val);
int pthread_condattr_init(pthread_condattr_t *a);
int pthread_condattr_destroy(pthread_condattr_t *a);
int pthread_condattr_setclock(pthread_condattr_t *a, clockid_t c);
int sched_yield(void);
#endif

static int
sign(int v)
{
	return v < 0 ? -1 : v > 0;
}

const int ncheck = 7;

uint64_t
check(int k)
{
	char path[64], buf[64];

	snprintf(path, sizeof path, "xcc_libc_ext_%ld.tmp", (long)getpid());
	switch (k) {
	case 0: {
		/* strcasecmp, strncasecmp, strcasestr, strcoll, ffs */
		uint64_t r = 0;
		const char *hay = "Hello, World!";
		r += (uint64_t)(sign(strcasecmp("AbCd", "aBcD")) + 2);
		r += (uint64_t)(sign(strcasecmp("abc", "ABD")) + 2) * 10;
		r += (uint64_t)(sign(strncasecmp("HelloX", "hELLOy", 5)) + 2) * 100;
		r += (uint64_t)(sign(strncasecmp("HelloX", "hELLOy", 6)) + 2) * 1000;
		r += (uint64_t)(strcasestr(hay, "wOrLd") - hay) * 10000;
		r += (uint64_t)(strcasestr(hay, "xyz") == NULL) * 1000000;
		r += (uint64_t)(sign(strcoll("alpha", "beta")) + 2) * 10000000;
		r += (uint64_t)(ffs(0) + ffs(1) * 10 + ffs(0x10) * 100) * 100000000;
		return r;
	}
	case 1: {
		/* rand / srand: deterministic sequence, within [0, RAND_MAX], non-constant */
		int a1, a2, a3, b1, b2, b3;
		srand(12345u);
		a1 = rand();
		a2 = rand();
		a3 = rand();
		srand(12345u);
		b1 = rand();
		b2 = rand();
		b3 = rand();
		return (uint64_t)(a1 == b1 && a2 == b2 && a3 == b3) +
		       (uint64_t)(a1 >= 0 && a1 <= RAND_MAX && a2 >= 0 && a2 <= RAND_MAX && a3 >= 0 && a3 <= RAND_MAX) * 10 +
		       (uint64_t)(a1 != a2 || a2 != a3) * 100;
	}
	case 2: {
		/* setenv / unsetenv / getenv */
		uint64_t r = 0;
		const char *v;
		r += (uint64_t)(setenv("XCC_TEST_ENV", "one", 1) == 0);
		v = getenv("XCC_TEST_ENV");
		r += (uint64_t)(v != NULL && strcmp(v, "one") == 0) * 10;
		/* over=0 keeps existing value */
		r += (uint64_t)(setenv("XCC_TEST_ENV", "two", 0) == 0) * 100;
		v = getenv("XCC_TEST_ENV");
		r += (uint64_t)(v != NULL && strcmp(v, "one") == 0) * 1000;
		/* over=1 replaces it */
		r += (uint64_t)(setenv("XCC_TEST_ENV", "two", 1) == 0) * 10000;
		v = getenv("XCC_TEST_ENV");
		r += (uint64_t)(v != NULL && strcmp(v, "two") == 0) * 100000;
		/* unsetenv removes it */
		r += (uint64_t)(unsetenv("XCC_TEST_ENV") == 0) * 1000000;
		r += (uint64_t)(getenv("XCC_TEST_ENV") == NULL) * 10000000;
		/* invalid names fail with EINVAL */
		errno = 0;
		r += (uint64_t)(setenv("BAD=NAME", "x", 1) == -1 && errno == EINVAL) * 100000000;
		errno = 0;
		r += (uint64_t)(unsetenv("") == -1 && errno == EINVAL) * 1000000000;
		return r;
	}
	case 3: {
		/* fdopen and setvbuf (_IONBF, _IOLBF, _IOFBF, invalid mode) */
		int fd = open(path, O_RDWR | O_CREAT | O_TRUNC, 0644);
		FILE *f;
		size_t n;
		uint64_t r = 0;
		if (fd < 0)
			return 0;
		f = fdopen(fd, "w+");
		r += (uint64_t)(f != NULL);
		r += (uint64_t)(setvbuf(f, NULL, _IOLBF, 0) == 0) * 10;
		fputs("line1\n", f);
		r += (uint64_t)(setvbuf(f, NULL, _IONBF, 0) == 0) * 100;
		fputs("raw", f);
		r += (uint64_t)(setvbuf(f, NULL, 99, 0) != 0) * 1000;
		r += (uint64_t)(setvbuf(f, NULL, _IOFBF, 0) == 0) * 10000;
		rewind(f);
		memset(buf, 0, sizeof buf);
		n = fread(buf, 1, sizeof buf - 1, f);
		r += (uint64_t)(n == 9 && strcmp(buf, "line1\nraw") == 0) * 100000;
#ifdef __xspe_cc__
		/* fflush(NULL) must not discard ungetc pushback on an input stream */
		if (ungetc('Z', f) != 'Z' || fflush(NULL) != 0 || fgetc(f) != 'Z') {
			fclose(f);
			return 0xDEAD1;
		}
		/* fread / fwrite reject s * n overflow with EOVERFLOW */
		errno = 0;
		if (fread(buf, ((size_t)-1) / 2 + 1, 2, f) != 0 || errno != EOVERFLOW) {
			fclose(f);
			return 0xDEAD2;
		}
		errno = 0;
		if (fwrite(buf, ((size_t)-1) / 2 + 1, 2, f) != 0 || errno != EOVERFLOW) {
			fclose(f);
			return 0xDEAD3;
		}
#endif
		fclose(f);
		return r;
	}
	case 4: {
		/* freopen switches a FILE to another mode on the file */
		FILE *f = fopen(path, "r");
		size_t n;
		uint64_t r = 0;
		if (!f)
			return 0;
		f = freopen(path, "w+", f);
		r += (uint64_t)(f != NULL);
		fputs("reopened", f);
		rewind(f);
		memset(buf, 0, sizeof buf);
		n = fread(buf, 1, sizeof buf - 1, f);
		r += (uint64_t)(n == 8 && strcmp(buf, "reopened") == 0) * 10;
		fclose(f);
		unlink(path);
		return r;
	}
	case 5: {
		/* perror writes "tag: <strerror(errno)>\n" or "<strerror(errno)>\n" to stderr */
		int saved = dup(STDERR_FILENO);
		FILE *tmp;
		size_t n;
		uint64_t r = 0;
		if (saved < 0)
			return 0;
		tmp = freopen(path, "w+", stderr);
		if (tmp) {
			errno = ENOENT;
			perror("probe");
			errno = EINVAL;
			perror(NULL);
			fflush(stderr);
			rewind(stderr);
			memset(buf, 0, sizeof buf);
			n = fread(buf, 1, sizeof buf - 1, stderr);
			r = (uint64_t)(n > 0 && strcmp(buf, "probe: No such file or directory\nInvalid argument\n") == 0);
			dup2(saved, fileno(stderr));
		}
		close(saved);
		unlink(path);
		return r;
	}
	case 6: {
		/* pthread_key_*, pthread_condattr_*, sched_yield */
		pthread_key_t k1 = 0, k2 = 0;
		pthread_condattr_t ca;
		int v1 = 11, v2 = 22;
		uint64_t r = 0;
		r += (uint64_t)(pthread_key_create(&k1, NULL) == 0);
		r += (uint64_t)(pthread_key_create(&k2, NULL) == 0 && k1 != k2) * 10;
		r += (uint64_t)(pthread_getspecific(k1) == NULL) * 100;
		r += (uint64_t)(pthread_setspecific(k1, &v1) == 0 && pthread_getspecific(k1) == &v1) * 1000;
		r += (uint64_t)(pthread_setspecific(k2, &v2) == 0 && pthread_getspecific(k2) == &v2) * 10000;
		r += (uint64_t)(pthread_key_delete(k1) == 0 && pthread_key_delete(k2) == 0) * 100000;
		r += (uint64_t)(pthread_condattr_init(&ca) == 0 &&
				pthread_condattr_setclock(&ca, CLOCK_MONOTONIC) == 0 &&
				pthread_condattr_destroy(&ca) == 0) * 1000000;
		r += (uint64_t)(sched_yield() == 0) * 10000000;
		return r;
	}
	}
	return 0;
}
