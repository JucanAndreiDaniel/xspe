/* SPDX-License-Identifier: GPL-3.0-or-later */
/* state.c - tools/state's answers in a HOME, a TMPDIR and XDG folders made for the run: state DIR (a folder that is
 * empty). tests.cmake compiles it once for each row: macOS portable, macOS spec, the Unix row, and MS-DOS's paths */
#if defined(__linux__)
#define _GNU_SOURCE
#endif
#include "../../tools/state/state.h"

#include <dirent.h>
#include <limits.h>
#include <unistd.h>

#if defined(__APPLE__)
#define MAC 1
#else
#define MAC 0
#endif
#define SPEC XSPE_FILE_SPEC_COMPLIANT

static int fails, checks;
static char top[PATH_MAX]; /* the case's folder */

static void ok(int c, const char *what, int line)
{
	checks++;
	if (!c)
		fails++, printf("FAIL line %d: %s\n", line, what);
}
#define OK(c) ok((c), #c, __LINE__)

/* TOP/NAME, in one of eight buffers */
static const char *at(const char *name)
{
	static char b[8][2 * PATH_MAX];
	static int k;
	k = (k + 1) % 8;
	snprintf(b[k], sizeof b[k], "%s/%s", top, name);
	return b[k];
}

/* the answer R with the path GOT is TOP/WANT */
static void is(int r, const char *got, const char *want, int line)
{
	checks++;
	if (r != 0 || strcmp(got, at(want)))
		fails++, printf("FAIL line %d: %d \"%s\", not \"%s\"\n", line, r, r ? "" : got, at(want));
}
#define IS(call, want)                                                                                                 \
	do {                                                                                                           \
		int r_ = (call);                                                                                       \
		is(r_, p, want, __LINE__);                                                                             \
	} while (0)

static void dir(const char *name)
{
	char d[2 * PATH_MAX];
	snprintf(d, sizeof d, "%s", at(name));
	for (char *s = d + strlen(top) + 1;; s++)
		if (*s == '/' || !*s) {
			char c = *s;
			*s = 0;
			mkdir(d, 0755);
			if (!(*s = c))
				break;
		}
}

static void file(const char *name, const char *text)
{
	FILE *f = fopen(at(name), "w");
	if (!f) {
		perror(at(name));
		exit(2);
	}
	fputs(text, f);
	fclose(f);
}

static int holds(const char *name, const char *text)
{
	char b[64] = "";
	FILE *f = fopen(at(name), "r");
	if (!f)
		return 0;
	b[fread(b, 1, sizeof b - 1, f)] = 0;
	fclose(f);
	return !strcmp(b, text);
}

static int there(const char *name)
{
	struct stat st;
	return lstat(at(name), &st) == 0;
}

static int mode(const char *name)
{
	struct stat st;
	return stat(at(name), &st) == 0 ? (int)(st.st_mode & 0777) : -1;
}

static int entries(const char *name)
{
	DIR *d = opendir(at(name));
	int n = 0;
	if (!d)
		return -1;
	while (readdir(d))
		n++;
	closedir(d);
	return n - 2;
}

static void tree(const char *name)
{
	char s[512];
	snprintf(s, sizeof s, "%s/src/sys", name);
	dir(s);
	snprintf(s, sizeof s, "%s/CMakeLists.txt", name);
	file(s, "\n");
}

static void env(const char *name, const char *value)
{
	if (value)
		setenv(name, value, 1);
	else
		unsetenv(name);
}

/* a new folder for the case NAME, with home and tmp in it and no XDG variable */
static void begin(const char *root, const char *name)
{
	static const char *const xdg[] = {"XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME",
					  "XDG_RUNTIME_DIR"};
	int n = snprintf(top, sizeof top, "%s/%s", root, name);
	if (n < 0 || (size_t)n >= sizeof top || mkdir(top, 0755) != 0) {
		printf("state: %s/%s cannot be made\n", root, name);
		exit(2);
	}
	dir("home");
	dir("tmp");
	env("HOME", at("home"));
	env("TMPDIR", at("tmp"));
	for (int i = 0; i < 5; i++)
		env(xdg[i], NULL);
}

#define LIB "home/Library/"
#define APPSUP LIB "Application Support/"
#define DATA (MAC ? APPSUP "dev.xspe.gui" : "home/.local/share/xspe")
#define CONF (SPEC ? APPSUP "dev.xspe.gui" : "home/.config/xspe")

static void roots(void)
{
	char p[PATH_MAX];
	IS(state_app(ST_DATA, p, sizeof p), DATA);
	IS(state_app(ST_CONFIG, p, sizeof p), CONF);
	IS(state_app(ST_CACHE, p, sizeof p), MAC ? LIB "Caches/dev.xspe.gui" : "home/.cache/xspe");
	IS(state_app(ST_LOG, p, sizeof p), MAC ? LIB "Logs/dev.xspe.gui" : "home/.local/state/xspe/log");
	IS(state_base(ST_RUNTIME, p, sizeof p), "tmp");
	/* ScarletNX's folder is on this base (unix.c) */
	IS(state_base(ST_DATA, p, sizeof p), MAC ? LIB "Application Support" : "home/.local/share");
	/* nothing is made by asking */
	OK(entries("home") == 0 && entries("tmp") == 0);
	/* cut short: refused, at the exact length too */
	size_t n = strlen(at(DATA));
	OK(state_app(ST_DATA, p, n) == -1);
	OK(state_app(ST_DATA, p, n + 1) == 0);
}

static void variables(void)
{
	static const struct {
		enum state_kind k;
		const char *name, *tail;
	} v[] = {{ST_CONFIG, "XDG_CONFIG_HOME", "home/.config"},
		 {ST_DATA, "XDG_DATA_HOME", "home/.local/share"},
		 {ST_CACHE, "XDG_CACHE_HOME", "home/.cache"},
		 {ST_LOG, "XDG_STATE_HOME", "home/.local/state"}};
	char p[PATH_MAX], was[PATH_MAX];
	dir("xdg");
	file("file", "");
	for (int i = 0; i < 4; i++) {
		if (MAC && (SPEC || v[i].k != ST_CONFIG)) {
			/* macOS has its own folders: the variable says nothing */
			OK(state_base(v[i].k, was, sizeof was) == 0);
			env(v[i].name, at("xdg"));
			OK(state_base(v[i].k, p, sizeof p) == 0 && !strcmp(p, was));
			env(v[i].name, NULL);
			continue;
		}
		env(v[i].name, at("xdg"));
		IS(state_base(v[i].k, p, sizeof p), "xdg");
		env("HOME", NULL); /* the variable alone is enough */
		IS(state_base(v[i].k, p, sizeof p), "xdg");
		env("HOME", at("home"));
		env(v[i].name, at("not/yet")); /* made when it is written to */
		IS(state_base(v[i].k, p, sizeof p), "not/yet");
		env(v[i].name, "relative");
		IS(state_base(v[i].k, p, sizeof p), v[i].tail);
		env(v[i].name, "");
		IS(state_base(v[i].k, p, sizeof p), v[i].tail);
		env(v[i].name, at("file"));
		OK(state_base(v[i].k, p, sizeof p) == -1);
		env(v[i].name, NULL);
	}
	char afile[2 * PATH_MAX], nowhere[2 * PATH_MAX];
	snprintf(afile, sizeof afile, "%s", at("file"));
	snprintf(nowhere, sizeof nowhere, "%s", at("nowhere"));
	const char *bad[] = {NULL, "", "relative", afile, nowhere};
	for (int i = 0; i < 5; i++) {
		env("HOME", bad[i]);
		OK(state_base(ST_DATA, p, sizeof p) == -1);
		OK(state_src(p, sizeof p) == -1);
		OK(state_conf("xmb", 1, p, sizeof p) == -1);
		env("HOME", at("home"));
		env("TMPDIR", bad[i]);
		int r = state_base(ST_RUNTIME, p, sizeof p);
		if (i == 4)
			OK(r == 0 && !strcmp(p, nowhere));
		else
			OK(SPEC ? r == -1 : r == 0 && !strcmp(p, "/tmp"));
		env("TMPDIR", at("tmp"));
	}
}

static void folders(void)
{
	OK(state_mkdir(at("home/a/b/c")) == 0);
	OK(mode("home/a") == 0700 && mode("home/a/b/c") == 0700);
	chmod(at("home/a/b"), 0755);
	OK(state_mkdir(at("home/a/b")) == 0 && state_mkdir(at("home/a/b/d/")) == 0);
	OK(mode("home/a/b") == 0755 && mode("home/a/b/d") == 0700);
	OK(state_mkapp(ST_DATA) == 0);
	OK(mode(MAC ? LIB "Application Support" : "home/.local/share") == 0755 && mode(DATA) == 0700);
	chmod(at(DATA), 0750);
	OK(state_mkapp(ST_DATA) == 0 && mode(DATA) == 0750);
	file("home/f", "");
	OK(state_mkdir(at("home/f")) == -1 && state_mkdir(at("home/f/g")) == -1);
	OK(state_mkdir("") == -1);
	OK(state_mkdir("/") == 0); /* there, though mkdir does not answer EEXIST for it on every system */
	OK(state_holds(at("home")) == 1);
	OK(state_holds(at("home/f")) == 0 && state_holds(at("nowhere")) == 0);
	if (geteuid() != 0) { /* the mode says nothing to root */
		chmod(at("home/a"), 0555);
		OK(state_holds(at("home/a")) == 0);
		OK(state_mkdir(at("home/a/new")) == -1);
		OK(state_mkdir(at("home/a/b/e")) == 0); /* a parent that is read-only is no reason */
		chmod(at("home/a"), 0755);
	}
}

static void bundle(void)
{
	dir("X.app/Contents/MacOS");
	file("X.app/Contents/Info.plist", "");
	dir("flat.app/sub");
	file("flat.app/Info.plist", "");
	dir("plain");
	OK(symlink(at("X.app/Contents/MacOS"), at("link")) == 0);
	static const char *const in[] = {"X.app/Contents", "X.app/Contents/MacOS", "X.app/Contents/MacOS/src",
					 "X.app/Contents/not/yet", "link", "link/src", "link/not/yet/there",
					 "flat.app/src", "flat.app/src/build-kit/ps3.hle", "flat.app/sub/x"};
	for (size_t i = 0; i < sizeof in / sizeof *in; i++) {
		if (state_in_bundle(at(in[i])) != MAC)
			printf("  %s:\n", in[i]);
		OK(state_in_bundle(at(in[i])) == MAC);
	}
	OK(!state_in_bundle(at("plain")) && !state_in_bundle(at("plain/not/yet")) && !state_in_bundle(at("X.app")));
	OK(!state_in_bundle(NULL) && !state_in_bundle(""));
	char cwd[PATH_MAX];
	OK(getcwd(cwd, sizeof cwd) != NULL && chdir(at("X.app/Contents/MacOS")) == 0);
	OK(state_in_bundle("src") == MAC && state_in_bundle("a/b") == MAC);
	OK(chdir(cwd) == 0);
	if (MAC) {
		OK(state_holds(at("X.app/Contents/MacOS")) == 0 && state_holds(at("flat.app")) == 0);
		OK(state_mkdir(at("link/a/b")) == -1);
		OK(entries("X.app/Contents/MacOS") == 0);
	}
	OK(state_holds(at("plain")) == 1);
}

static void source(void)
{
	char p[PATH_MAX], want[256];
	snprintf(want, sizeof want, "%s/src", DATA);
	IS(state_src(p, sizeof p), want);
	OK(entries("home") == 0);
	/* the clone of the builds before the bundle identifier, where it is: not copied, not moved */
	tree(APPSUP "xspe/src");
	IS(state_src(p, sizeof p), MAC ? APPSUP "xspe/src" : want);
	OK(!there(want) && state_is_tree(at(APPSUP "xspe/src")));
	/* until there is one in the new folder */
	tree(want);
	IS(state_src(p, sizeof p), want);
	OK(state_is_tree(at(APPSUP "xspe/src")));
}

static void config(void)
{
	char p[PATH_MAX], want[256], one[256];
	snprintf(want, sizeof want, "%s/xmb.cfg", CONF);
	snprintf(one, sizeof one, "%s/one.cfg", CONF);
	IS(state_conf("xmb", 0, p, sizeof p), want);
	OK(entries("home") == 0); /* a read makes nothing */
	IS(state_conf("one", 1, p, sizeof p), one);
	OK(mode(SPEC ? LIB "Application Support" : "home/.config") == 0755 && mode(CONF) == 0700 && !there(one));
	dir("home/.config/xspe");
	file("home/.config/xspe/xmb.cfg", "old");
	chmod(at("home/.config/xspe/xmb.cfg"), 0600);
	IS(state_conf("xmb", 0, p, sizeof p), want);
	OK(holds(want, "old") && holds("home/.config/xspe/xmb.cfg", "old"));
	if (SPEC)
		OK(mode(want) == 0600);
	file(want, "new");
	IS(state_conf("xmb", 1, p, sizeof p), want);
	OK(holds(want, "new")); /* copied once */
	if (!SPEC) {
		/* no path: errno says whether one was named (a file) or there is no home folder, where nothing can be lost */
		file("afile", "");
		env("XDG_CONFIG_HOME", at("afile"));
		errno = 0;
		OK(state_conf("xmb", 1, p, sizeof p) == -1 && errno == ENOTDIR);
		env("XDG_CONFIG_HOME", NULL);
		env("HOME", NULL);
		errno = EIO;
		OK(state_conf("xmb", 1, p, sizeof p) == -1 && errno == 0);
		env("HOME", at("home"));
	}
	if (SPEC) {
		OK(holds("home/.config/xspe/xmb.cfg", "old"));
		/* the portable build's own variable says where the old one is */
		dir("xdg/xspe");
		file("xdg/xspe/two.cfg", "two");
		env("XDG_CONFIG_HOME", at("xdg"));
		OK(state_conf("two", 0, p, sizeof p) == 0 && holds(APPSUP "dev.xspe.gui/two.cfg", "two"));
		/* a copy that fails is no empty config: the next run tries again */
		file("xdg/xspe/three.cfg", "three");
		if (geteuid() != 0) {
			chmod(at("xdg/xspe/three.cfg"), 0);
			OK(state_conf("three", 1, p, sizeof p) == -1);
			OK(!there(APPSUP "dev.xspe.gui/three.cfg"));
			chmod(at("xdg/xspe/three.cfg"), 0644);
		}
		OK(state_conf("three", 1, p, sizeof p) == 0 && holds(APPSUP "dev.xspe.gui/three.cfg", "three"));
		OK(entries(APPSUP "dev.xspe.gui") == 3); /* xmb, two and three: no temporary file stays */
	}
}

static void builds(void)
{
	char p[PATH_MAX], q[PATH_MAX];
	/* FNV-1a 64's published values [FNV] */
	OK(state_hash_path("") == UINT64_C(0xcbf29ce484222325));
	OK(state_hash_path("a") == UINT64_C(0xaf63dc4c8601ec8c));
	OK(state_hash_path("b") == UINT64_C(0xaf63df4c8601f1a5));
	OK(state_hash_path("foobar") == UINT64_C(0x85944171f73967e8));
	OK(state_out("/s/foobar", "ps3", "hle", p, sizeof p) == 0);
	OK(state_out("/s/foobar//", "ps3", "hle", q, sizeof q) == 0 && !strcmp(p, q));
	OK(state_out("/s/other", "ps3", "hle", q, sizeof q) == 0 && strcmp(p, q));
	if (SPEC)
		IS(state_out("foobar", "ps3", "hle", p, sizeof p),
		   LIB "Caches/dev.xspe.gui/build/85944171f73967e8/ps3.hle");
	else
		OK(!strcmp(p, "/s/foobar/build-kit/ps3.hle"));
	OK(state_build_root("", p, sizeof p) == -1);
	IS(state_log(at("b"), p, sizeof p), SPEC ? LIB "Logs/dev.xspe.gui/log.txt" : "b/gui/log.txt");
	OK(mode(SPEC ? LIB "Logs/dev.xspe.gui" : "b/gui") == 0700);
	if (SPEC)
		OK(mode(LIB "Logs") == 0755);
	OK(there("b") == !SPEC);
}

static void absolute(void)
{
	OK(state_absolute("/") && state_absolute("/a") && !state_absolute("") && !state_absolute("a/b"));
#if defined(__DJGPP__)
	char p[PATH_MAX];
	OK(state_absolute("C:/a") && state_absolute("c:\\a") && state_absolute("\\a"));
	OK(!state_absolute("C:a") && !state_absolute("C:") && !state_absolute("1:/a"));
	env("TMPDIR", "C:/TMP");
	OK(state_base(ST_RUNTIME, p, sizeof p) == 0 && !strcmp(p, "C:/TMP"));
#else
	OK(!state_absolute("C:/a") && !state_absolute("\\a"));
#endif
}

int main(int argc, char **argv)
{
	static const struct {
		const char *name;
		void (*run)(void);
	} c[] = {{"roots", roots},   {"variables", variables}, {"folders", folders}, {"bundle", bundle},
		 {"source", source}, {"config", config},       {"builds", builds},   {"absolute", absolute}};
	umask(022);
	if (argc != 2)
		return 2;
	for (size_t i = 0; i < sizeof c / sizeof *c; i++) {
		begin(argv[1], c[i].name);
		c[i].run();
	}
	printf("state: %d checks, %d failed\n", checks, fails);
	return fails != 0;
}
