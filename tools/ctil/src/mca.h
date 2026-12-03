/* mca.h - microarchitectural block and DAG cost model (port of ucas src/x86mca.c).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Pure C99, independent of ctil's Lisp objects so standalone differential tests
 * can link it directly against ucas's src/x86mca.c in one process.
 */
#ifndef CTIL_MCA_H
#define CTIL_MCA_H

#include <stdint.h>

#define CTIL_MCA_MAXPORT 12
#define CTIL_MCA_MAXDEP  3

enum {
	CTIL_MCA_LIM_LAT = 0,
	CTIL_MCA_LIM_PORT = 1,
	CTIL_MCA_LIM_FE = 2
};

struct ctil_mca_uarch {
	int width;  /* fused-domain uops dispatched per cycle */
	int rob;    /* reorder buffer entries */
	int sched;  /* scheduler issue window entries */
	int nport;  /* execution ports (1..CTIL_MCA_MAXPORT) */
};

struct ctil_mca_insn {
	float lat;                        /* latency in cycles */
	float rtp;                        /* reciprocal throughput in cycles */
	uint8_t uops;                     /* fused-domain uops */
	uint8_t nop;                      /* 1: zero-uop / XC_NONE placeholder */
	uint16_t ports;                   /* execution port bitmask */
	int32_t dep[CTIL_MCA_MAXDEP];     /* producer index, -1 none */
	uint8_t carried[CTIL_MCA_MAXDEP]; /* 1: dep is from previous iteration */
};

struct ctil_mca_res {
	double cycles;                      /* block: completion; loop: cycles/iter; dag: steady-state */
	double lat_bound;                   /* critical path or loop-carried recurrence */
	double port_bound;                  /* peak water-filled port pressure */
	double fe_bound;                    /* uops / dispatch width */
	double uops;                        /* total fused-domain uops */
	double pressure[CTIL_MCA_MAXPORT];  /* per-port pressure */
	int busiest;                        /* index of busiest port (0..CTIL_MCA_MAXPORT-1) */
	int limit;                          /* CTIL_MCA_LIM_* */
};

/* Cycle-level OOO simulation of a block (loop=0) or loop body (loop=1). */
void ctil_mca_run(const struct ctil_mca_uarch *u,
                  const struct ctil_mca_insn *insns, uint32_t n,
                  int loop, struct ctil_mca_res *r);

/* Analytic steady-state DAG cost: max(port_bound, fe_bound, lat_bound / overlap). */
double ctil_mca_dag_cost(const struct ctil_mca_uarch *u,
                         const struct ctil_mca_insn *insns, uint32_t n,
                         struct ctil_mca_res *r);

#endif
