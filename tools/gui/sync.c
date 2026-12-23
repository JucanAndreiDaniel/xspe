/* SPDX-License-Identifier: GPL-3.0-or-later
   sync.c: source-tree clone of one branch and its update via libgit2 (sync.h). */
#include "port.h"
#include "sync.h"
#include "../state/state.h"

#include <dirent.h>
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#ifdef XSPE_HAVE_LIBGIT2
#include <git2.h>
#endif

static int dir_is_xspe_tree(const char *dir)
{
	char p[PATH_MAX];
	struct stat st;
	if (!dir || !dir[0])
		return 0;
	snprintf(p, sizeof p, "%s/src/sys", dir);
	if (stat(p, &st) || !S_ISDIR(st.st_mode))
		return 0;
	snprintf(p, sizeof p, "%s/CMakeLists.txt", dir);
	return !access(p, R_OK);
}

static int dir_missing_or_empty(const char *dir)
{
	struct stat st;
	if (!dir || !dir[0])
		return 1;
	if (stat(dir, &st) != 0)
		return errno == ENOENT;
	if (!S_ISDIR(st.st_mode))
		return 0;
	DIR *d = opendir(dir);
	if (!d)
		return 0;
	int empty = 1;
	struct dirent *e;
	while ((e = readdir(d)) != NULL) {
		if (strcmp(e->d_name, ".") && strcmp(e->d_name, "..")) {
			empty = 0;
			break;
		}
	}
	closedir(d);
	return empty;
}

static void status_clear(SyncStatus *st)
{
	if (st)
		memset(st, 0, sizeof *st);
}

#ifdef XSPE_HAVE_LIBGIT2

/* a tree is never written into an app bundle: one write breaks its seal */
static int bundle_refused(const char *what, const char *dir, SyncStatus *st)
{
	if (!state_in_bundle(dir))
		return 0;
	if (st) {
		st->code = SYNC_ERR;
		snprintf(st->msg, sizeof st->msg, "%s: %.300s is inside an app bundle, which is never written to", what,
			 dir);
	}
	return 1;
}

typedef struct {
	SyncProgressFn cb;
	void *ctx;
	int cancelled;
} ProgressBridge;

static int sync_lib_init(void)
{
	if (git_libgit2_init() < 0)
		return -1;
#if !defined(_WIN32) && !defined(__APPLE__)
	/* Static mbedTLS builds may run on a different distro than the build host: locate a usable CA bundle/dir. */
	static const char *const ca_files[] = {
		"/etc/ssl/certs/ca-certificates.crt", /* Debian, Ubuntu, Arch, Alpine, Gentoo */
		"/etc/pki/tls/certs/ca-bundle.crt",   /* Fedora, RHEL, CentOS */
		"/etc/ssl/ca-bundle.pem",             /* openSUSE */
		"/etc/ssl/cert.pem",                  /* FreeBSD, macOS, Alpine */
		"/usr/local/share/certs/ca-root-nss.crt",
	};
	static const char *const ca_dirs[] = {
		"/etc/ssl/certs",
		"/apex/com.android.conscrypt/cacerts", /* Android 14+ (APEX Conscrypt) */
		"/system/etc/security/cacerts",        /* Android (legacy / pre-14) */
	};
	const char *file = NULL, *dir = NULL;
	struct stat st;
	for (size_t i = 0; i < sizeof ca_files / sizeof *ca_files; i++) {
		if (!stat(ca_files[i], &st) && S_ISREG(st.st_mode)) {
			file = ca_files[i];
			break;
		}
	}
	for (size_t i = 0; i < sizeof ca_dirs / sizeof *ca_dirs; i++) {
		if (!stat(ca_dirs[i], &st) && S_ISDIR(st.st_mode) && !dir_missing_or_empty(ca_dirs[i])) {
			dir = ca_dirs[i];
			break;
		}
	}
	if (file || dir)
		(void)git_libgit2_opts(GIT_OPT_SET_SSL_CERT_LOCATIONS, file, dir);
#endif
	return 0;
}

static void sync_lib_done(void)
{
	git_libgit2_shutdown();
}

static void set_git_err(SyncStatus *st, const char *what, int err)
{
	const git_error *e = git_error_last();
	if (st) {
		st->code = SYNC_ERR;
		if (e && e->message && e->message[0])
			snprintf(st->msg, sizeof st->msg, "%s: %s", what, e->message);
		else
			snprintf(st->msg, sizeof st->msg, "%s (libgit2 error %d)", what, err);
	}
}

static int format_short_oid(const git_oid *oid, char *out, size_t size)
{
	char full[GIT_OID_SHA1_HEXSIZE + 1];
	if (!oid || !out || size < 2)
		return 0;
	git_oid_tostr(full, sizeof full, oid);
	size_t n = size - 1 < 12 ? size - 1 : 12;
	memcpy(out, full, n);
	out[n] = 0;
	return 1;
}

static int repo_head_oid(git_repository *repo, git_oid *out)
{
	git_reference *head = NULL;
	int err = git_repository_head(&head, repo);
	if (err != 0)
		return 0;
	const git_oid *oid = git_reference_target(head);
	int ok = 0;
	if (oid) {
		git_oid_cpy(out, oid);
		ok = 1;
	}
	git_reference_free(head);
	return ok;
}

static int fetch_progress_cb(const git_indexer_progress *stats, void *payload)
{
	ProgressBridge *b = payload;
	if (!b || !b->cb)
		return 0;
	SyncProgress p;
	if (stats->received_objects < stats->total_objects) {
		p.stage = "Fetching objects";
		p.done = stats->received_objects;
		p.total = stats->total_objects;
	} else if (stats->total_deltas > 0) {
		p.stage = "Resolving deltas";
		p.done = stats->indexed_deltas;
		p.total = stats->total_deltas;
	} else {
		p.stage = "Receiving";
		p.done = stats->received_objects;
		p.total = stats->total_objects;
	}
	p.bytes = stats->received_bytes;
	if (b->cb(b->ctx, &p) != 0) {
		b->cancelled = 1;
		return GIT_EUSER;
	}
	return 0;
}

static void checkout_progress_cb(const char *path, size_t cur, size_t total, void *payload)
{
	ProgressBridge *b = payload;
	(void)path;
	if (!b || !b->cb)
		return;
	SyncProgress p = {"Checking out", (unsigned int)cur, (unsigned int)total, 0};
	if (b->cb(b->ctx, &p) != 0)
		b->cancelled = 1;
}

static int worktree_has_tracked_changes(git_repository *repo)
{
	git_status_options opts;
	git_status_options_init(&opts, GIT_STATUS_OPTIONS_VERSION);
	/* Untracked files (such as build-kit/ outputs) and ignored files do not block pulling upstream updates. */
	opts.show = GIT_STATUS_SHOW_INDEX_AND_WORKDIR;
	opts.flags = GIT_STATUS_OPT_RENAMES_HEAD_TO_INDEX;
	git_status_list *list = NULL;
	if (git_status_list_new(&list, repo, &opts) != 0)
		return -1;
	size_t n = git_status_list_entrycount(list);
	int dirty = 0;
	for (size_t i = 0; i < n; i++) {
		const git_status_entry *e = git_status_byindex(list, i);
		if (!e)
			continue;
		unsigned int s = e->status;
		if (s & ~(GIT_STATUS_CURRENT | GIT_STATUS_IGNORED | GIT_STATUS_WT_NEW)) {
			dirty = 1;
			break;
		}
	}
	git_status_list_free(list);
	return dirty;
}

int xspe_sync_supported(void) { return 1; }

int xspe_sync_branch_ok(const char *name)
{
	char ref[300];
	int ok = 0;
	if (!name || !name[0] || strlen(name) > 200)
		return 0;
	snprintf(ref, sizeof ref, "refs/heads/%s", name);
	if (git_reference_name_is_valid(&ok, ref) < 0)
		return 0;
	return ok;
}

static int branch_refused(const char *branch, SyncStatus *st)
{
	if (xspe_sync_branch_ok(branch))
		return 0;
	if (st) {
		st->code = SYNC_ERR;
		snprintf(st->msg, sizeof st->msg, "'%.200s' is not a branch's name", branch);
	}
	return 1;
}

/* the clone's origin fetches BRANCH alone (git_clone_options.remote_cb) */
static int one_branch_remote(git_remote **out, git_repository *repo, const char *name, const char *url, void *payload)
{
	const char *branch = payload;
	char spec[512];
	snprintf(spec, sizeof spec, "+refs/heads/%s:refs/remotes/%s/%s", branch, name, branch);
	return git_remote_create_with_fetchspec(out, repo, name, url, spec);
}

/* a path or a file:// URL, which libgit2's local transport takes (it refuses a shallow fetch); a path from a root
   (port.h's path_root: "/", or on Windows "C:\", "C:/" and "\") or from "." */
static int url_local(const char *url)
{
	return !strncmp(url, "file://", 7) || path_root(url, GUI_PATH_DOS) > 0 || url[0] == '.';
}

int xspe_sync_is_repo(const char *dir)
{
	if (!dir || !dir[0])
		return 0;
	if (sync_lib_init() < 0)
		return 0;
	git_repository *repo = NULL;
	int ok = git_repository_open_ext(&repo, dir, GIT_REPOSITORY_OPEN_NO_SEARCH, NULL) == 0;
	if (repo)
		git_repository_free(repo);
	sync_lib_done();
	return ok;
}

int xspe_sync_head(const char *dir, char *out, size_t size)
{
	if (out && size)
		out[0] = 0;
	if (!dir || !dir[0] || !out || size < 2)
		return 0;
	if (sync_lib_init() < 0)
		return 0;
	git_repository *repo = NULL;
	int ok = 0;
	if (git_repository_open_ext(&repo, dir, GIT_REPOSITORY_OPEN_NO_SEARCH, NULL) == 0) {
		git_oid oid;
		if (repo_head_oid(repo, &oid))
			ok = format_short_oid(&oid, out, size);
		git_repository_free(repo);
	}
	sync_lib_done();
	return ok;
}

SyncResult xspe_sync_clone(const char *url, const char *dir, const char *branch, int depth, SyncProgressFn cb,
			   void *ctx, SyncStatus *st)
{
	status_clear(st);
	if (!url || !url[0])
		url = XSPE_SYNC_DEFAULT_URL;
	if (!branch || !branch[0])
		branch = XSPE_SYNC_DEFAULT_BRANCH;
	if (branch_refused(branch, st))
		return SYNC_ERR;
	if (depth < 0) {
		if (st) {
			st->code = SYNC_ERR;
			snprintf(st->msg, sizeof st->msg, "clone: depth %d: 0 (the whole history) or more", depth);
		}
		return SYNC_ERR;
	}
	if (!dir || !dir[0]) {
		if (st) {
			st->code = SYNC_ERR;
			snprintf(st->msg, sizeof st->msg, "clone: destination folder is empty");
		}
		return SYNC_ERR;
	}
	if (bundle_refused("clone", dir, st))
		return SYNC_ERR;
	if (sync_lib_init() < 0) {
		set_git_err(st, "libgit2 init failed", -1);
		return SYNC_ERR;
	}

	ProgressBridge bridge = {cb, ctx, 0};
	git_clone_options opts;
	git_clone_options_init(&opts, GIT_CLONE_OPTIONS_VERSION);
	opts.checkout_branch = branch;
	opts.remote_cb = one_branch_remote;
	opts.remote_cb_payload = (void *)branch;
	opts.fetch_opts.callbacks.transfer_progress = fetch_progress_cb;
	opts.fetch_opts.callbacks.payload = &bridge;
	if (depth > 0) {
		opts.fetch_opts.depth = depth;
		opts.fetch_opts.download_tags = GIT_REMOTE_DOWNLOAD_TAGS_NONE;
	}
	opts.checkout_opts.checkout_strategy = GIT_CHECKOUT_SAFE;
	opts.checkout_opts.progress_cb = checkout_progress_cb;
	opts.checkout_opts.progress_payload = &bridge;

	if (cb) {
		SyncProgress p = {"Connecting", 0, 0, 0};
		if (cb(ctx, &p) != 0) {
			sync_lib_done();
			if (st) {
				st->code = SYNC_ERR;
				snprintf(st->msg, sizeof st->msg, "Clone cancelled");
			}
			return SYNC_ERR;
		}
	}

	git_repository *repo = NULL;
	int err = git_clone(&repo, url, dir, &opts);
	if (err != 0) {
		if (bridge.cancelled) {
			if (st) {
				st->code = SYNC_ERR;
				snprintf(st->msg, sizeof st->msg, "Clone cancelled");
			}
		} else {
			set_git_err(st, "Clone failed", err);
			if (st && depth > 0 && url_local(url))
				snprintf(st->msg + strlen(st->msg), sizeof st->msg - strlen(st->msg),
					 " (a local URL takes depth 0, the whole history)");
		}
		sync_lib_done();
		return SYNC_ERR;
	}

	git_oid oid;
	if (repo_head_oid(repo, &oid) && st)
		format_short_oid(&oid, st->head, sizeof st->head);
	git_repository_free(repo);
	sync_lib_done();

	if (st) {
		st->code = SYNC_OK;
		st->updated = 1;
		snprintf(st->msg, sizeof st->msg, "Cloned %.200s (%s)%s", branch, st->head[0] ? st->head : "HEAD",
			 depth == 1 ? ", its last commit" : depth > 1 ? ", its last commits" : "");
	}
	return SYNC_OK;
}

/* the fetch of origin's BRANCH into refs/remotes/origin/BRANCH; DEPTH 0: the history the repository lacks */
static int fetch_branch(git_repository *repo, const char *branch, int depth, ProgressBridge *bridge,
			SyncProgressFn cb, void *ctx, SyncStatus *st)
{
	git_remote *remote = NULL;
	int err = git_remote_lookup(&remote, repo, "origin");
	if (err != 0) {
		set_git_err(st, "Remote 'origin' not found", err);
		return -1;
	}
	git_fetch_options fopts;
	git_fetch_options_init(&fopts, GIT_FETCH_OPTIONS_VERSION);
	fopts.callbacks.transfer_progress = fetch_progress_cb;
	fopts.callbacks.payload = bridge;
	if (depth > 0) {
		fopts.depth = depth;
		fopts.download_tags = GIT_REMOTE_DOWNLOAD_TAGS_NONE;
	}
	if (cb) {
		SyncProgress p = {"Fetching origin", 0, 0, 0};
		if (cb(ctx, &p) != 0) {
			git_remote_free(remote);
			if (st) {
				st->code = SYNC_ERR;
				snprintf(st->msg, sizeof st->msg, "Update cancelled");
			}
			return -1;
		}
	}
	char spec[512];
	snprintf(spec, sizeof spec, "+refs/heads/%s:refs/remotes/origin/%s", branch, branch);
	char *specs[1] = {spec};
	git_strarray refspecs = {specs, 1};
	err = git_remote_fetch(remote, &refspecs, &fopts, "xspe sync");
	git_remote_free(remote);
	if (err != 0) {
		if (bridge->cancelled) {
			if (st) {
				st->code = SYNC_ERR;
				snprintf(st->msg, sizeof st->msg, "Update cancelled");
			}
		} else {
			set_git_err(st, "Fetch from origin failed", err);
		}
		return -1;
	}
	return 0;
}

static SyncResult refuse(SyncStatus *st, SyncResult code, const char *msg)
{
	if (st) {
		st->code = code;
		snprintf(st->msg, sizeof st->msg, "%s", msg);
	}
	return code;
}

/* a shallow clone's update: HEAD, on a branch at its origin's commit, goes to origin's BRANCH's last commit (the
   same branch or another). The history is too short for a merge analysis: the clone's commits of its own are
   found by HEAD against the origin's commit that it was cloned or last updated at */
static SyncResult update_shallow(git_repository *repo, const char *branch, ProgressBridge *bridge, SyncProgressFn cb,
				 void *ctx, SyncStatus *st)
{
	SyncResult rc = SYNC_ERR;
	git_reference *head = NULL, *moved = NULL;
	git_object *target_obj = NULL;
	char msg[512], name[512], cur[256];
	git_oid track, target, head_oid;
	if (git_repository_head(&head, repo) != 0 || !git_reference_is_branch(head) || !git_reference_target(head)) {
		rc = refuse(st, SYNC_DIVERGED, "src/'s HEAD is not on a branch; update it with git");
		goto done;
	}
	snprintf(cur, sizeof cur, "%s", git_reference_shorthand(head));
	git_oid_cpy(&head_oid, git_reference_target(head));
	snprintf(name, sizeof name, "refs/remotes/origin/%s", cur);
	if (git_reference_name_to_id(&track, repo, name) != 0 || !git_oid_equal(&track, &head_oid)) {
		snprintf(msg, sizeof msg, "src/ has commits of its own on %.200s (not on origin/%.200s); update it with git",
			 cur, cur);
		rc = refuse(st, SYNC_DIVERGED, msg);
		goto done;
	}
	if (fetch_branch(repo, branch, 1, bridge, cb, ctx, st) != 0)
		goto done;
	snprintf(name, sizeof name, "refs/remotes/origin/%s", branch);
	int err = git_reference_name_to_id(&target, repo, name);
	if (err != 0) {
		set_git_err(st, "Remote branch not found after fetch", err);
		goto done;
	}
	if (!strcmp(cur, branch) && git_oid_equal(&target, &head_oid)) {
		snprintf(msg, sizeof msg, "Already up to date (%s)", st && st->head[0] ? st->head : branch);
		rc = refuse(st, SYNC_UP_TO_DATE, msg);
		goto done;
	}
	err = git_object_lookup(&target_obj, repo, &target, GIT_OBJECT_COMMIT);
	if (err != 0) {
		set_git_err(st, "Cannot load target commit", err);
		goto done;
	}
	git_checkout_options copts;
	git_checkout_options_init(&copts, GIT_CHECKOUT_OPTIONS_VERSION);
	copts.checkout_strategy = GIT_CHECKOUT_SAFE;
	copts.progress_cb = checkout_progress_cb;
	copts.progress_payload = bridge;
	err = git_checkout_tree(repo, target_obj, &copts);
	if (err != 0) {
		set_git_err(st, "Checkout failed", err);
		goto done;
	}
	snprintf(name, sizeof name, "refs/heads/%s", branch);
	err = git_reference_create(&moved, repo, name, &target, 1, "xspe sync");
	if (err == 0)
		err = git_repository_set_head(repo, name);
	if (err != 0) {
		set_git_err(st, "Updating HEAD failed", err);
		goto done;
	}
	rc = SYNC_OK;
	if (st) {
		st->code = SYNC_OK;
		st->updated = 1;
		format_short_oid(&target, st->head, sizeof st->head);
		if (strcmp(cur, branch))
			snprintf(st->msg, sizeof st->msg, "Switched from %.100s (%s) to %.100s (%s)", cur, st->prev_head,
				 branch, st->head);
		else
			snprintf(st->msg, sizeof st->msg, "Updated %s -> %s", st->prev_head, st->head);
	}
done:
	git_reference_free(moved);
	git_object_free(target_obj);
	git_reference_free(head);
	return rc;
}

/* a full clone's update: fast-forward its own branch, BRANCH, to origin's */
static SyncResult update_full(git_repository *repo, const char *branch, ProgressBridge *bridge, SyncProgressFn cb,
			      void *ctx, SyncStatus *st)
{
	SyncResult rc = SYNC_ERR;
	git_reference *remote_ref = NULL, *head_ref = NULL, *updated_ref = NULL;
	git_annotated_commit *target = NULL;
	git_object *target_obj = NULL;
	char msg[512];

	if (git_repository_head(&head_ref, repo) == 0 && git_reference_is_branch(head_ref) &&
	    strcmp(git_reference_shorthand(head_ref), branch)) {
		snprintf(msg, sizeof msg,
			 "src/ is a full clone on %.150s, not %.150s: switch it with git, or remove src/ and download it "
			 "again",
			 git_reference_shorthand(head_ref), branch);
		rc = refuse(st, SYNC_DIVERGED, msg);
		goto done;
	}
	git_reference_free(head_ref);
	head_ref = NULL;
	if (fetch_branch(repo, branch, 0, bridge, cb, ctx, st) != 0)
		goto done;

	char remote_refname[256];
	snprintf(remote_refname, sizeof remote_refname, "refs/remotes/origin/%s", branch);
	int err = git_reference_lookup(&remote_ref, repo, remote_refname);
	if (err != 0) {
		set_git_err(st, "Remote branch not found after fetch", err);
		goto done;
	}

	err = git_annotated_commit_from_ref(&target, repo, remote_ref);
	if (err != 0) {
		set_git_err(st, "Cannot resolve fetched commit", err);
		goto done;
	}

	const git_annotated_commit *heads[1] = {target};
	git_merge_analysis_t analysis = GIT_MERGE_ANALYSIS_NONE;
	git_merge_preference_t pref = GIT_MERGE_PREFERENCE_NONE;
	err = git_merge_analysis(&analysis, &pref, repo, heads, 1);
	if (err != 0) {
		set_git_err(st, "Merge analysis failed", err);
		goto done;
	}

	if (analysis & GIT_MERGE_ANALYSIS_UP_TO_DATE) {
		snprintf(msg, sizeof msg, "Already up to date (%s)", st && st->head[0] ? st->head : branch);
		rc = refuse(st, SYNC_UP_TO_DATE, msg);
		goto done;
	}

	if (!(analysis & (GIT_MERGE_ANALYSIS_FASTFORWARD | GIT_MERGE_ANALYSIS_UNBORN))) {
		snprintf(msg, sizeof msg, "Local branch diverged from origin/%.200s; update manually with git", branch);
		rc = refuse(st, SYNC_DIVERGED, msg);
		goto done;
	}

	const git_oid *target_oid = git_annotated_commit_id(target);
	err = git_object_lookup(&target_obj, repo, target_oid, GIT_OBJECT_COMMIT);
	if (err != 0) {
		set_git_err(st, "Cannot load target commit", err);
		goto done;
	}

	git_checkout_options copts;
	git_checkout_options_init(&copts, GIT_CHECKOUT_OPTIONS_VERSION);
	copts.checkout_strategy = GIT_CHECKOUT_SAFE;
	copts.progress_cb = checkout_progress_cb;
	copts.progress_payload = bridge;

	err = git_checkout_tree(repo, target_obj, &copts);
	if (err != 0) {
		set_git_err(st, "Checkout failed", err);
		goto done;
	}

	char local_refname[256];
	snprintf(local_refname, sizeof local_refname, "refs/heads/%s", branch);
	if (analysis & GIT_MERGE_ANALYSIS_UNBORN) {
		err = git_reference_create(&updated_ref, repo, local_refname, target_oid, 1, "xspe sync");
		if (err == 0)
			err = git_repository_set_head(repo, local_refname);
	} else {
		err = git_repository_head(&head_ref, repo);
		if (err == 0 && git_reference_is_branch(head_ref))
			err = git_reference_set_target(&updated_ref, head_ref, target_oid, "xspe sync fast-forward");
		else
			err = git_repository_set_head_detached(repo, target_oid);
	}
	if (err != 0) {
		set_git_err(st, "Updating HEAD failed", err);
		goto done;
	}

	rc = SYNC_OK;
	if (st) {
		st->code = SYNC_OK;
		st->updated = 1;
		format_short_oid(target_oid, st->head, sizeof st->head);
		if (st->prev_head[0])
			snprintf(st->msg, sizeof st->msg, "Updated %s -> %s", st->prev_head, st->head);
		else
			snprintf(st->msg, sizeof st->msg, "Updated to %s", st->head);
	}

done:
	git_reference_free(updated_ref);
	git_reference_free(head_ref);
	git_object_free(target_obj);
	git_annotated_commit_free(target);
	git_reference_free(remote_ref);
	return rc;
}

SyncResult xspe_sync_update(const char *dir, const char *branch, SyncProgressFn cb, void *ctx, SyncStatus *st)
{
	status_clear(st);
	if (!branch || !branch[0])
		branch = XSPE_SYNC_DEFAULT_BRANCH;
	if (branch_refused(branch, st))
		return SYNC_ERR;
	if (!dir || !dir[0]) {
		if (st) {
			st->code = SYNC_ERR;
			snprintf(st->msg, sizeof st->msg, "update: source folder is empty");
		}
		return SYNC_ERR;
	}
	if (bundle_refused("update", dir, st))
		return SYNC_ERR;
	if (sync_lib_init() < 0) {
		set_git_err(st, "libgit2 init failed", -1);
		return SYNC_ERR;
	}

	SyncResult rc = SYNC_ERR;
	git_repository *repo = NULL;
	int err = git_repository_open_ext(&repo, dir, GIT_REPOSITORY_OPEN_NO_SEARCH, NULL);
	if (err != 0) {
		set_git_err(st, "Cannot open git repository", err);
		goto done;
	}

	git_oid prev_oid;
	if (repo_head_oid(repo, &prev_oid) && st) {
		format_short_oid(&prev_oid, st->prev_head, sizeof st->prev_head);
		snprintf(st->head, sizeof st->head, "%s", st->prev_head);
	}

	int dirty = worktree_has_tracked_changes(repo);
	if (dirty < 0) {
		set_git_err(st, "Cannot inspect working tree status", -1);
		goto done;
	}
	if (dirty) {
		rc = refuse(st, SYNC_DIRTY, "Local changes in tracked files; commit or stash them before updating");
		goto done;
	}

	ProgressBridge bridge = {cb, ctx, 0};
	if (git_repository_is_shallow(repo) == 1)
		rc = update_shallow(repo, branch, &bridge, cb, ctx, st);
	else
		rc = update_full(repo, branch, &bridge, cb, ctx, st);

done:
	git_repository_free(repo);
	sync_lib_done();
	return rc;
}

SyncResult xspe_sync_ensure(const char *url, const char *dir, const char *branch, int depth, SyncProgressFn cb,
			    void *ctx, SyncStatus *st)
{
	if (dir_missing_or_empty(dir))
		return xspe_sync_clone(url, dir, branch, depth, cb, ctx, st);
	if (xspe_sync_is_repo(dir))
		return xspe_sync_update(dir, branch, cb, ctx, st);
	status_clear(st);
	if (dir_is_xspe_tree(dir)) {
		if (st) {
			st->code = SYNC_UP_TO_DATE;
			snprintf(st->msg, sizeof st->msg, "Source tree is present (not a git repository)");
		}
		return SYNC_UP_TO_DATE;
	}
	if (st) {
		st->code = SYNC_ERR;
		snprintf(st->msg, sizeof st->msg, "%s is not empty and not a git repository", dir);
	}
	return SYNC_ERR;
}

SyncResult xspe_sync_branches(const char *url, const char *dir, SyncBranchFn each, void *ctx, SyncStatus *st)
{
	status_clear(st);
	if (sync_lib_init() < 0) {
		set_git_err(st, "libgit2 init failed", -1);
		return SYNC_ERR;
	}
	char own[1024] = "";
	if ((!url || !url[0]) && dir && dir[0]) {
		git_repository *repo = NULL;
		git_remote *origin = NULL;
		if (git_repository_open_ext(&repo, dir, GIT_REPOSITORY_OPEN_NO_SEARCH, NULL) == 0 &&
		    git_remote_lookup(&origin, repo, "origin") == 0 && git_remote_url(origin))
			snprintf(own, sizeof own, "%s", git_remote_url(origin));
		git_remote_free(origin);
		git_repository_free(repo);
	}
	if (!url || !url[0])
		url = own[0] ? own : XSPE_SYNC_DEFAULT_URL;
	SyncResult rc = SYNC_ERR;
	git_remote *remote = NULL;
	int err = git_remote_create_detached(&remote, url);
	if (err != 0) {
		set_git_err(st, "Branches", err);
		goto done;
	}
	git_remote_callbacks cbs;
	git_remote_init_callbacks(&cbs, GIT_REMOTE_CALLBACKS_VERSION);
	err = git_remote_connect(remote, GIT_DIRECTION_FETCH, &cbs, NULL, NULL);
	if (err != 0) {
		set_git_err(st, "Cannot reach the remote", err);
		goto done;
	}
	const git_remote_head **heads = NULL;
	size_t n = 0, nb = 0;
	err = git_remote_ls(&heads, &n, remote);
	if (err != 0) {
		set_git_err(st, "Cannot list the remote's branches", err);
		goto done;
	}
	for (size_t i = 0; i < n; i++)
		if (!strncmp(heads[i]->name, "refs/heads/", 11)) {
			if (each)
				each(ctx, heads[i]->name + 11);
			nb++;
		}
	rc = SYNC_OK;
	if (st) {
		st->code = SYNC_OK;
		snprintf(st->msg, sizeof st->msg, "%zu branch%s in %.400s", nb, nb == 1 ? "" : "es", url);
	}
done:
	git_remote_free(remote);
	sync_lib_done();
	return rc;
}

#else /* !XSPE_HAVE_LIBGIT2 */

int xspe_sync_supported(void) { return 0; }

int xspe_sync_branch_ok(const char *name)
{
	/* without libgit2 no branch is taken: the name's form alone (git-check-ref-format's plainest rules) */
	if (!name || !name[0] || strlen(name) > 200 || name[0] == '-' || name[0] == '/' || strstr(name, ".."))
		return 0;
	for (const char *p = name; *p; p++)
		if ((unsigned char)*p <= ' ' || strchr("~^:?*[\\", *p))
			return 0;
	return 1;
}

int xspe_sync_is_repo(const char *dir)
{
	char p[PATH_MAX];
	struct stat st;
	if (!dir || !dir[0])
		return 0;
	snprintf(p, sizeof p, "%s/.git", dir);
	return stat(p, &st) == 0;
}

int xspe_sync_head(const char *dir, char *out, size_t size)
{
	(void)dir;
	if (out && size)
		out[0] = 0;
	return 0;
}

SyncResult xspe_sync_clone(const char *url, const char *dir, const char *branch, int depth, SyncProgressFn cb,
			   void *ctx, SyncStatus *st)
{
	(void)url, (void)dir, (void)branch, (void)depth, (void)cb, (void)ctx;
	status_clear(st);
	if (st) {
		st->code = SYNC_UNAVAILABLE;
		snprintf(st->msg, sizeof st->msg,
			 "Built without libgit2; clone %s into src/ manually", XSPE_SYNC_DEFAULT_URL);
	}
	return SYNC_UNAVAILABLE;
}

SyncResult xspe_sync_update(const char *dir, const char *branch, SyncProgressFn cb, void *ctx, SyncStatus *st)
{
	(void)branch, (void)cb, (void)ctx;
	status_clear(st);
	if (dir_is_xspe_tree(dir)) {
		if (st) {
			st->code = SYNC_UP_TO_DATE;
			snprintf(st->msg, sizeof st->msg, "Built without libgit2; using existing source tree");
		}
		return SYNC_UP_TO_DATE;
	}
	if (st) {
		st->code = SYNC_UNAVAILABLE;
		snprintf(st->msg, sizeof st->msg, "Built without libgit2; update the source tree with git");
	}
	return SYNC_UNAVAILABLE;
}

SyncResult xspe_sync_ensure(const char *url, const char *dir, const char *branch, int depth, SyncProgressFn cb,
			    void *ctx, SyncStatus *st)
{
	(void)url, (void)branch, (void)depth, (void)cb, (void)ctx;
	status_clear(st);
	if (dir_is_xspe_tree(dir)) {
		if (st) {
			st->code = SYNC_UP_TO_DATE;
			snprintf(st->msg, sizeof st->msg, "Built without libgit2; using existing source tree");
		}
		return SYNC_UP_TO_DATE;
	}
	if (dir_missing_or_empty(dir)) {
		if (st) {
			st->code = SYNC_UNAVAILABLE;
			snprintf(st->msg, sizeof st->msg,
				 "Built without libgit2; clone %s into src/ manually", XSPE_SYNC_DEFAULT_URL);
		}
		return SYNC_UNAVAILABLE;
	}
	if (st) {
		st->code = SYNC_ERR;
		snprintf(st->msg, sizeof st->msg, "%s is not an xspe source tree", dir);
	}
	return SYNC_ERR;
}

SyncResult xspe_sync_branches(const char *url, const char *dir, SyncBranchFn each, void *ctx, SyncStatus *st)
{
	(void)url, (void)dir, (void)each, (void)ctx;
	status_clear(st);
	if (st) {
		st->code = SYNC_UNAVAILABLE;
		snprintf(st->msg, sizeof st->msg, "Built without libgit2; list the branches with git");
	}
	return SYNC_UNAVAILABLE;
}

#endif
