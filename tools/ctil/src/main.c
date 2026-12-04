/* ctil driver.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 *   ctil --read FILE...            print every form read (reader tests)
 *   ctil --eval [-P PRELUDE] FILE...  load the CL prelude, then evaluate the
 *                                    files (evaluator tests: golden output)
 *   ctil --emit OUT.c [-P PRELUDE] [-R RESOLUTES] [--prefix NAME] FILE...
 *                                    evaluate the files, then lower every
 *                                    function reachable from the entries
 *                                    (define-entry) to C99; RESOLUTES is a
 *                                    comma-separated list (default unix);
 *                                    NAME_ starts every C name the code
 *                                    shares with the resolutes (default kit)
 */
#include "lisp.h"
#include "lower.h"

#include <ctype.h>
#include <stdlib.h>
#include <string.h>

void lisp_init_symbols(void);
extern const char *ctil_prefix;
void eval_prims_init(void);

static void usage(void)
{
	fputs("usage: ctil --read FILE...\n"
	      "       ctil --eval [-P PRELUDE] FILE...\n"
	      "       ctil --emit OUT.c [-P PRELUDE] [-R RESOLUTES] [--prefix NAME] FILE...\n", stderr);
	exit(2);
}

int main(int argc, char **argv)
{
	int i;
	jmp_buf top;
	if (argc < 2)
		usage();
	gc_init(&top);
	lisp_init_symbols();
	add_feature(":CTIL");
	ctil_err_jmp = &top;
	if (setjmp(top)) {
		worker_fail(ctil_err_msg); /* in a worker: the message to ctil, and the worker ends */
		fprintf(stderr, "ctil: %s\n", ctil_err_msg);
		return 1;
	}
	if (!strcmp(argv[1], "--read")) {
		SYM_VALUE(intern("*PACKAGE*")) = pkg_user->obj;
		for (i = 2; i < argc; i++) {
			L forms = read_file(argv[i]);
			for (; CONSP(forms); forms = CDR(forms)) {
				prin1(stdout, CAR(forms));
				putchar('\n');
			}
		}
		return 0;
	}
	if (!strcmp(argv[1], "--eval")) {
		const char *prelude = CTIL_PRELUDE;
		i = 2;
		if (i + 1 < argc && !strcmp(argv[i], "-P")) {
			prelude = argv[i + 1];
			i += 2;
		}
		eval_init();
		builtins_init();
		sat_init();
		mca_init();
		feg_init();
		fuse_init();
		rules_init();
		poly_init();
		holes_init();
		stoke_init();
		worker_init();
		eval_prims_init();
		lower_init();
		load_file(prelude);
		load_file(CTIL_CLSYMS);
		SYM_VALUE(intern("*PACKAGE*")) = pkg_user->obj;
		for (; i < argc; i++)
			load_file(argv[i]);
		fflush(stdout);
		return 0;
	}
	if (!strcmp(argv[1], "--emit") && argc >= 3) {
		const char *prelude = CTIL_PRELUDE, *res = "unix", *outp = argv[2];
		FILE *out;
		i = 3;
		for (;;) {
			if (i + 1 < argc && !strcmp(argv[i], "-P")) {
				prelude = argv[i + 1];
				i += 2;
			} else if (i + 1 < argc && !strcmp(argv[i], "-R")) {
				res = argv[i + 1];
				i += 2;
			} else if (i + 1 < argc && !strcmp(argv[i], "--prefix")) {
				const char *p = argv[i + 1];
				if (!*p || isdigit((unsigned char)*p))
					usage();
				for (; *p; p++)
					if (!isalnum((unsigned char)*p) && *p != '_')
						usage();
				ctil_prefix = argv[i + 1];
				i += 2;
			} else
				break;
		}
		eval_init();
		builtins_init();
		sat_init();
		mca_init();
		feg_init();
		fuse_init();
		rules_init();
		poly_init();
		holes_init();
		stoke_init();
		worker_init();
		eval_prims_init();
		lower_init();
		load_file(prelude);
		load_file(CTIL_CLSYMS);
		SYM_VALUE(intern("*PACKAGE*")) = pkg_user->obj;
		for (; i < argc; i++)
			load_file(argv[i]);
		fflush(stdout);
		out = fopen(outp, "w");
		if (!out) {
			fprintf(stderr, "ctil: cannot write %s\n", outp);
			return 1;
		}
		lower_program(out, res);
		if (fclose(out) != 0) {
			fprintf(stderr, "ctil: cannot write %s\n", outp);
			return 1;
		}
		return 0;
	}
	usage();
	return 2;
}
