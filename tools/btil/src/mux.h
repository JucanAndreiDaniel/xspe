/* ctil multiplexer: shared helpers between main.c and mux.c.
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#ifndef CTIL_MUX_H
#define CTIL_MUX_H

#include "lisp.h"

enum load_step_kind {
	STEP_FILE,
	STEP_ALIAS_SET,
	STEP_ALIAS_CLEAR_ONE,
	STEP_ALIAS_CLEAR_ALL
};

struct load_step {
	enum load_step_kind kind;
	const char *path;
	char *from;
	char *to;
};

struct load_plan {
	struct load_step *steps;
	int nsteps;
	char **files;
	int nfiles;
	char *alias_key;
};

extern const char *ctil_prefix;

void lisp_init_symbols(void);
void eval_prims_init(void);

struct load_plan ctil_parse_load_plan(int nargv, char **args, int file_offset);
void ctil_exec_load_plan(const struct load_plan *plan);
void ctil_free_load_plan(struct load_plan *plan);
void ctil_load_started_with(const char *path);
long ctil_cache_max_arg(const char *a);
int ctil_valid_prefix(const char *p);
void ctil_append_keyed(struct ctil_opts *opt, const char *extra);
void ctil_take_options_into(int *argc, char **argv, struct ctil_opts *opt, int *time_on, int *workers_explicit);
void ctil_apply_gpu_opts(const struct ctil_opts *opt);
void ctil_init_runtime(void);
int ctil_mux_run(int argc, char **argv);

#endif
