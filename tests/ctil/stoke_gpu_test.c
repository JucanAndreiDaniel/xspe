/* stoke_gpu_test.c - bit-exact CPU vs Vulkan GPU differential test for STOKE MCMC.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Registered only at configure time when -DXSPE_STOKE_GPU=ON and a Vulkan
 * compute device is present; fails loudly if the device cannot be opened.
 */
#include "stoke.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int fail_count = 0;

static void check(int cond, const char *msg)
{
	if (!cond) {
		fprintf(stderr, "FAIL: %s\n", msg);
		fail_count++;
	}
}

static void check_parity(int width, uint32_t nchains, uint32_t steps, uint64_t seed, const char *label)
{
	struct ctil_stoke_cfg cfg;
	struct ctil_stoke_result cpu_res, gpu_res;
	int t, i;
	uint64_t m = ctil_stoke_wmask(width);

	ctil_stoke_cfg_defaults(&cfg, width, 2);
	cfg.len = 6;
	cfg.steps = steps;
	cfg.nchains = nchains;
	cfg.seed = seed;
	cfg.bmi1 = 1;
	cfg.cmp_ops = 1;
	cfg.has_start = 1;
	/* Seed even chains with (a + b) ^ (a & b) to exercise both opt & synth paths */
	cfg.start_prog.in[0].op = ST_SO_ADD;
	cfg.start_prog.in[0].a.kind = 0; cfg.start_prog.in[0].a.ix = 0;
	cfg.start_prog.in[0].b.kind = 0; cfg.start_prog.in[0].b.ix = 1;
	cfg.start_prog.in[1].op = ST_SO_AND;
	cfg.start_prog.in[1].a.kind = 0; cfg.start_prog.in[1].a.ix = 0;
	cfg.start_prog.in[1].b.kind = 0; cfg.start_prog.in[1].b.ix = 1;
	cfg.start_prog.in[2].op = ST_SO_XOR;
	cfg.start_prog.in[2].a.kind = 1; cfg.start_prog.in[2].a.ix = 0;
	cfg.start_prog.in[2].b.kind = 1; cfg.start_prog.in[2].b.ix = 1;

	cfg.nt = 16;
	for (t = 0; t < 16; t++) {
		uint64_t a = ((uint64_t)t * 0x123456789ABCDEF1ULL + 7ULL) & m;
		uint64_t b = ((uint64_t)(t + 5) * 0xFEDCBA9876543217ULL + 13ULL) & m;
		cfg.tin[t][0] = a;
		cfg.tin[t][1] = b;
		cfg.tout[t] = ((~a) & b) & m;
	}

	ctil_stoke_search(&cfg, CTIL_STOKE_REQ_CPU, &cpu_res);
	ctil_stoke_search(&cfg, CTIL_STOKE_REQ_GPU, &gpu_res);

	check(cpu_res.backend_used == CTIL_STOKE_USED_CPU, label);
	check(gpu_res.backend_used == CTIL_STOKE_USED_VULKAN, label);
	if (gpu_res.proposals != cpu_res.proposals ||
	    gpu_res.accepted != cpu_res.accepted ||
	    gpu_res.zeros != cpu_res.zeros ||
	    gpu_res.nhits != cpu_res.nhits) {
		fprintf(stderr, "FAIL (%s): CPU(prop=%llu acc=%llu zero=%llu hits=%d) != "
		                "GPU(prop=%llu acc=%llu zero=%llu hits=%d)\n",
		        label,
		        (unsigned long long)cpu_res.proposals,
		        (unsigned long long)cpu_res.accepted,
		        (unsigned long long)cpu_res.zeros,
		        cpu_res.nhits,
		        (unsigned long long)gpu_res.proposals,
		        (unsigned long long)gpu_res.accepted,
		        (unsigned long long)gpu_res.zeros,
		        gpu_res.nhits);
		fail_count++;
		return;
	}
	for (i = 0; i < cpu_res.nhits; i++) {
		if (gpu_res.hits[i].perf != cpu_res.hits[i].perf ||
		    gpu_res.hits[i].live_n != cpu_res.hits[i].live_n ||
		    gpu_res.hits[i].hash != cpu_res.hits[i].hash) {
			fprintf(stderr, "FAIL (%s): hit[%d] mismatch CPU(%u,%d,%llx) != GPU(%u,%d,%llx)\n",
			        label, i,
			        cpu_res.hits[i].perf, cpu_res.hits[i].live_n,
			        (unsigned long long)cpu_res.hits[i].hash,
			        gpu_res.hits[i].perf, gpu_res.hits[i].live_n,
			        (unsigned long long)gpu_res.hits[i].hash);
			fail_count++;
		}
	}
	printf("parity %s: %u chains x %u steps exact match (prop=%llu acc=%llu zero=%llu hits=%d)\n",
	       label, nchains, steps,
	       (unsigned long long)gpu_res.proposals,
	       (unsigned long long)gpu_res.accepted,
	       (unsigned long long)gpu_res.zeros,
	       gpu_res.nhits);
}

static void test_gpu_parallel_synth(void)
{
	struct ctil_stoke_cfg cfg;
	struct ctil_stoke_result res;
	int t;

	/* 256 GPU-parallel chains synthesizing 3*x + 1 at 32 bits */
	ctil_stoke_cfg_defaults(&cfg, 32, 1);
	cfg.len = 4;
	cfg.steps = 3000u;
	cfg.nchains = 256u;
	cfg.seed = 0xA1B2C3D4E5F60718ULL;
	cfg.bmi1 = 1;
	cfg.nt = 16;
	for (t = 0; t < 16; t++) {
		uint64_t x = ((uint64_t)t * 0x01030507ULL + 11ULL) & 0xFFFFFFFFULL;
		cfg.tin[t][0] = x;
		cfg.tout[t] = (x * 3ULL + 1ULL) & 0xFFFFFFFFULL;
	}
	ctil_stoke_search(&cfg, CTIL_STOKE_REQ_GPU, &res);
	check(res.backend_used == CTIL_STOKE_USED_VULKAN, "256-chain GPU synth ran on Vulkan");
	check(res.nhits > 0 && res.hits[0].live_n <= 3, "256-chain GPU synthesized 3*x+1");
	if (res.nhits > 0) {
		int ok = 1;
		for (t = 0; t < 16; t++) {
			uint64_t in[1];
			int bad = 0;
			in[0] = ((uint64_t)(t + 100) * 0x13579BDFULL) & 0xFFFFFFFFULL;
			if (ctil_stoke_run(&res.hits[0].live_prog, res.hits[0].live_n, 32, in, &bad) !=
			    ((in[0] * 3ULL + 1ULL) & 0xFFFFFFFFULL) || bad)
				ok = 0;
		}
		check(ok, "GPU-synthesized 3*x+1 exact on 16 unseen inputs");
	}
	printf("gpu synth 3*x+1 (256 chains): hits=%d best_ops=%d best_perf=%u (%s)\n",
	       res.nhits, res.nhits > 0 ? res.hits[0].live_n : -1,
	       res.nhits > 0 ? res.hits[0].perf : 0u, res.backend_note);
}

int main(void)
{
	char info[128];
	info[0] = '\0';
	if (!ctil_stoke_vk_available(info, sizeof info)) {
		fprintf(stderr, "FAIL: ctil_stoke_gpu: %s\n", info[0] ? info : "no Vulkan compute device");
		return 1;
	}
	printf("ctil_stoke_gpu: Vulkan device: %s\n", info);

	check_parity(32, 64u, 1000u, 0x123456789ABCDEF0ULL, "w32-64ch");
	check_parity(64, 64u, 800u,  0x0FEDCBA987654321ULL, "w64-64ch");
	test_gpu_parallel_synth();

	if (fail_count != 0) {
		fprintf(stderr, "ctil_stoke_gpu: %d failures\n", fail_count);
		return 1;
	}
	printf("ctil_stoke_gpu: all GPU parity and parallel synth tests passed\n");
	return 0;
}
