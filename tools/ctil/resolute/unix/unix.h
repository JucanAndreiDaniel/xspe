/* unix.h - the unix resolute: host interfaces on POSIX (FreeBSD, Linux).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Every defhost of the description that this resolute provides is defined
 * here, inline where it is on a hot path (guest memory).
 */
#ifndef CTIL_UNIX_H
#define CTIL_UNIX_H

#include <stdint.h>
#include <string.h>

#include "ctilrt.h"

/* console (src/core/console.lisp) */
void CTIL_N(host_write_string)(const char *s);
void CTIL_N(host_write_dec)(int64_t x);
void CTIL_N(host_write_udec)(uint64_t x);
void CTIL_N(host_write_hex)(uint64_t x, uint8_t digits);
void CTIL_N(host_newline)(void);

/* the guest timebase (src/isa/ppc/branch.lisp): monotonic, at the
 * frequency of the build's PPC model (the Cell's 79.8 MHz) */
uint64_t CTIL_N(host_timebase)(void);

/* the A64 counter, CNTVCT_EL0 (src/isa/a64/sys.lisp): monotonic, at the
 * Switch's 19.2 MHz */
uint64_t CTIL_N(host_a64_counter)(void);

/* the AArch32 counter, CNTVCT and CNTPCT of the a57 model (src/isa/a32/sync.lisp): the
 * A64 counter's */
uint64_t CTIL_N(host_a32_counter)(void);

/* file loading (src/lib/hosts.lisp): host files read into guest memory, the
 * command line; the PS3 loader's (src/sys/ps3/loader/hosts.lisp): the
 * user's disc key and NPDRM licenses */
int32_t CTIL_N(host_file_open)(uint32_t path, uint32_t len);
int64_t CTIL_N(host_file_size)(uint32_t h);
int64_t CTIL_N(host_file_read)(uint32_t h, uint64_t off, uint32_t ea, uint32_t n);
int32_t CTIL_N(host_file_close)(uint32_t h);
void CTIL_N(host_write_bytes)(uint32_t ea, uint32_t len);
int32_t CTIL_N(host_arg)(uint32_t i, uint32_t ea, uint32_t max);
int32_t CTIL_N(host_disc_key)(uint32_t ea);
int32_t CTIL_N(host_npdrm_license)(uint32_t cid, uint32_t ea);

/* the host interfaces of src/sys/ps3/lv2 (hosts.lisp, fsdir.lisp,
 * audio.lisp), the PS3's HLE firmware: the log, the console, clocks, pads,
 * the guest file system below a sandbox root ($KIT_FS_ROOT, default
 * ./kit-fs; /dev_bdvd from $KIT_BDVD and /app_home from $KIT_APP_HOME when
 * set) and the audio sink ($KIT_AUDIO_OUT: raw 48 kHz stereo s16le, else the
 * samples are dropped). KIT_ is CTIL_ENV_PREFIX. */
void CTIL_N(host_hle_log)(uint32_t what, const char *module, const char *name, uint32_t id);
uint32_t CTIL_N(host_tty_write)(uint32_t ch, uint32_t ea, uint32_t len);
uint64_t CTIL_N(host_time_usec)(uint32_t clock);
void CTIL_N(host_process_exit)(int32_t status);
uint64_t CTIL_N(host_pad_state)(uint32_t port);
uint32_t CTIL_N(host_pad_axes)(uint32_t port);
uint64_t CTIL_N(host_pointer)(uint32_t panel);
int32_t CTIL_N(host_file_dirent)(uint32_t path, uint32_t len, uint32_t index, uint32_t name, uint32_t max);
void CTIL_N(host_pad_script_step)(uint64_t frame);
uint32_t CTIL_N(host_control_read)(uint64_t frame);
uint64_t CTIL_N(host_control_arg)(void);
int32_t CTIL_N(host_state_save)(void);
int32_t CTIL_N(host_state_load)(void);
void CTIL_N(host_fs_guest_time)(int64_t seconds);
uint8_t CTIL_N(host_state_given)(void);
int32_t CTIL_N(host_fs_open)(uint32_t path, uint32_t len, uint32_t flags);
int32_t CTIL_N(host_fs_close)(uint32_t h);
int64_t CTIL_N(host_fs_read)(uint32_t h, uint32_t ea, uint64_t n);
int64_t CTIL_N(host_fs_write)(uint32_t h, uint32_t ea, uint64_t n);
int64_t CTIL_N(host_fs_seek)(uint32_t h, int64_t off, uint32_t whence);
int64_t CTIL_N(host_fs_size)(uint32_t h);
int64_t CTIL_N(host_fs_stat)(uint32_t path, uint32_t len);
int32_t CTIL_N(host_fs_mkdir)(uint32_t path, uint32_t len);
int32_t CTIL_N(host_fs_unlink)(uint32_t path, uint32_t len);
int32_t CTIL_N(host_fs_rmdir)(uint32_t path, uint32_t len);
int32_t CTIL_N(host_fs_rename)(uint32_t from, uint32_t flen, uint32_t to, uint32_t tlen);
int32_t CTIL_N(host_fs_dirent)(uint32_t path, uint32_t len, uint32_t index, uint32_t name, uint32_t max);
int64_t CTIL_N(host_fs_mtime)(uint32_t path, uint32_t len);
uint32_t CTIL_N(host_fs_name_max)(void);
int32_t CTIL_N(host_fs_ftruncate)(uint32_t h, uint64_t size);
void CTIL_N(host_audio_block)(uint32_t port, uint32_t ea, uint32_t channels, uint32_t level);
void CTIL_N(host_audio_period)(uint64_t counter);

/* the media layer (src/lib/media.lisp; media.c): audio packets to 16-bit
 * PCM and pictures to pixels, through FFmpeg's libavcodec and libswscale
 * when the build has it (CTIL_HAVE_FFMPEG) */
int32_t CTIL_N(host_media_open)(uint32_t codec);
int32_t CTIL_N(host_media_open_config)(uint32_t codec, uint32_t ea, uint32_t n, uint32_t align);
void CTIL_N(host_media_close)(uint32_t h);
void CTIL_N(host_media_put)(uint32_t h, uint32_t i, uint32_t b);
int32_t CTIL_N(host_media_decode)(uint32_t h, uint32_t n);
uint32_t CTIL_N(host_media_channels)(uint32_t h);
int32_t CTIL_N(host_media_sample)(uint32_t h, uint32_t ch, uint32_t i);
int32_t CTIL_N(host_media_input)(uint32_t h, uint32_t ea, uint32_t n);
uint32_t CTIL_N(host_media_width)(uint32_t h);
uint32_t CTIL_N(host_media_height)(uint32_t h);
uint32_t CTIL_N(host_media_components)(uint32_t h);
uint32_t CTIL_N(host_media_color)(uint32_t h);
int32_t CTIL_N(host_media_image)(uint32_t h, uint32_t ea, uint32_t pitch, uint32_t format);

/* the recompiler's code cache (src/rec/hosts.lisp): an executable region,
 * written through a read-write view, run from a read-execute one */
void CTIL_N(host_code_reset)(void);
uint32_t CTIL_N(host_code_commit)(const uint8_t *buf, uint32_t len);
uint32_t CTIL_N(host_code_used)(void);
uint32_t CTIL_N(host_code_run)(uint32_t entry, void *cpu);
/* the host address of guest memory, 32 bits (an IA-32 host's blocks) */
uint32_t CTIL_N(host_mem_base)(void);
uint32_t CTIL_N(host_code_run_spu)(uint32_t entry, void *cpu);
uint64_t CTIL_N(host_code_link_at)(uint32_t cell);
void CTIL_N(host_code_link)(uint32_t cell, uint32_t entry, uint64_t pc, uint32_t len);
uint32_t CTIL_N(host_code_run_chain)(uint32_t entry, void *cpu, uint32_t left);
uint32_t CTIL_N(host_code_chain_native)(void);
void CTIL_N(host_rec_pending_set)(uint32_t cell, uint64_t pc, uint32_t gen);
uint32_t CTIL_N(host_rec_pending_cell)(void);
uint64_t CTIL_N(host_rec_pending_pc)(void);
uint32_t CTIL_N(host_rec_pending_gen)(void);
uint32_t CTIL_N(host_code_last_cell)(void);

/* blocks run by several host threads (src/rec/hosts.lisp): one translation at a
 * time, a block's tag stored after its fields and read before them, and the run
 * counters kept per thread, summed when read */
uint8_t CTIL_N(host_rec_lock)(void);
void CTIL_N(host_rec_unlock)(void);
#if UINTPTR_MAX > 0xFFFFFFFFu
static inline uint64_t CTIL_N(host_rec_tag)(const uint64_t *tags, uint32_t i)
{
	return __atomic_load_n(&tags[i], __ATOMIC_ACQUIRE);
}
static inline void CTIL_N(host_rec_tag_set)(uint64_t *tags, uint32_t i, uint64_t v)
{
	__atomic_store_n(&tags[i], v, __ATOMIC_RELEASE);
}
#else
/* a 32-bit host (IA-32) runs its blocks on one host thread, and its uint64_t is 4-aligned */
static inline uint64_t CTIL_N(host_rec_tag)(const uint64_t *tags, uint32_t i) { return tags[i]; }
static inline void CTIL_N(host_rec_tag_set)(uint64_t *tags, uint32_t i, uint64_t v) { tags[i] = v; }
#endif
#define REC_COUNTS 16 /* +rec-counts+ */
struct CTIL_N(rec_counts) {
	uint64_t n[REC_COUNTS];
	struct CTIL_N(rec_counts) *next; /* the next thread's, in rec_counts_all */
	int joined;                      /* in rec_counts_all */
};
extern __thread struct CTIL_N(rec_counts) CTIL_N(rec_counts_mine);
void CTIL_N(rec_counts_join)(void);
uint64_t CTIL_N(host_rec_count)(uint32_t k);
/* a local code table (src/rec/lcode.lisp): its tags as the block table's, and
 * this host thread's armed instance (stored + 1, so 0 is none: +lcode-none+)
 * and its mark to leave the block */
static inline uint32_t CTIL_N(host_lcode_tag)(const uint32_t *tags, uint32_t i)
{
	return __atomic_load_n(&tags[i], __ATOMIC_ACQUIRE);
}
static inline void CTIL_N(host_lcode_tag_set)(uint32_t *tags, uint32_t i, uint32_t v)
{
	__atomic_store_n(&tags[i], v, __ATOMIC_RELEASE);
}
struct CTIL_N(lcode_thread) {
	uint32_t unit_1; /* the armed instance + 1, 0: none */
	uint8_t leave;
};
extern __thread struct CTIL_N(lcode_thread) CTIL_N(lcode_mine);
static inline uint32_t CTIL_N(host_lcode_unit)(void) { return CTIL_N(lcode_mine).unit_1 - 1u; }
static inline void CTIL_N(host_lcode_arm)(uint32_t inst)
{
	CTIL_N(lcode_mine).unit_1 = inst + 1u;
	CTIL_N(lcode_mine).leave = 0;
}
static inline uint8_t CTIL_N(host_lcode_leave)(void) { return CTIL_N(lcode_mine).leave; }
static inline void CTIL_N(host_lcode_leave_set)(uint8_t v) { CTIL_N(lcode_mine).leave = v; }

/* only this thread writes its counters: a plain add, stored whole for the summing reader */
static inline void CTIL_N(host_rec_count_add)(uint32_t k, uint64_t n)
{
	struct CTIL_N(rec_counts) *c = &CTIL_N(rec_counts_mine);
	CTIL_CHECK(k < REC_COUNTS, "rec counter out of range", "CTIL_N(host_rec_count_add)");
	if (!c->joined)
		CTIL_N(rec_counts_join)();
#if UINTPTR_MAX > 0xFFFFFFFFu
	__atomic_store_n(&c->n[k], c->n[k] + n, __ATOMIC_RELAXED);
#else
	c->n[k] += n; /* one host thread on a 32-bit host */
#endif
}

/* an emulator binary (src/run/hosts.lisp): the command line byte by byte,
 * options that are settings (environment variables <PREFIX>_<NAME>), real
 * time, sleeping, the exit status main returns */
int32_t CTIL_N(host_arg_byte)(uint32_t i, uint32_t k);
int32_t CTIL_N(host_arg_setting)(const char *name, uint32_t i);
void CTIL_N(host_write_char)(uint32_t c);
void CTIL_N(host_console_error)(uint8_t on);
uint8_t CTIL_N(host_setting_given)(const char *name);
uint64_t CTIL_N(host_real_usec)(void);
void CTIL_N(host_sleep_usec)(uint64_t us);
void CTIL_N(host_exit_status)(int32_t status);
int32_t CTIL_N(host_stop_requested)(void);

/* RSX programs dumped (src/sys/ps3/present.lisp; $KIT_RSX_DUMP) */
int32_t CTIL_N(host_rsx_dump_open)(uint32_t kind, uint64_t id);
void CTIL_N(host_rsx_dump_word)(uint32_t w);
void CTIL_N(host_rsx_dump_close)(void);
/* the PS1 GPU's port words, recorded (src/sys/ps1/bus.lisp) */
void CTIL_N(host_ps1_gpu_record)(uint32_t port, uint32_t w);
uint32_t CTIL_N(host_n64_rdp_recorded)(uint32_t frame);
void CTIL_N(host_n64_rdp_record)(uint32_t kind, uint32_t a, uint32_t b);

/* guest main memory (src/core/mem.lisp): the offsets core's host-ea gives. A
 * 64-bit host reserves all 4 GiB at start-up. A 32-bit host (XSPE_HOST=i386)
 * cannot: its program, libraries and stack share its 4 GiB. Its build chooses
 * one of two layouts (XSPE_HOST_MEM, cmake/i386host.cmake):
 *   window   CTIL_MEM_WINDOW bytes (default 1 GiB) reserved at CTIL_N(mem);
 *            an access past them stops the program (host_mem_outside)
 *   regions  CTIL_MEM_REGIONS, a mask of the 16 regions of 256 MiB: each one
 *            mapped at its own host address (MAP_FIXED, refused when the
 *            host has something there), CTIL_N(mem) is 0, so an offset is a
 *            host address; an access outside them faults
 * CTIL_MEM_TOP is the last offset there is. */
extern uint8_t *CTIL_N(mem);
#if defined(CTIL_MEM_REGIONS)
#define CTIL_MEM_TOP 0xFFFFFFFFu
#elif UINTPTR_MAX > 0xFFFFFFFFu
#define CTIL_MEM_TOP 0xFFFFFFFFu
#else
#ifndef CTIL_MEM_WINDOW
#define CTIL_MEM_WINDOW (UINT32_C(1) << 30)
#endif
#define CTIL_MEM_TOP ((uint32_t)(CTIL_MEM_WINDOW - 1u))
#define CTIL_MEM_CHECKED 1
#endif
#define CTIL_MEM_SIZE ((uint64_t)CTIL_MEM_TOP + 1)
/* an access at offset EA past the window: reports it and stops */
void CTIL_N(host_mem_outside)(uint32_t ea);
/* the host address of offset EA (one byte) */
static inline uint8_t *CTIL_N(mem_at)(uint32_t ea)
{
#ifdef CTIL_MEM_CHECKED
	if (ea > CTIL_MEM_TOP)
		CTIL_N(host_mem_outside)(ea);
#endif
	return CTIL_N(mem) + ea;
}
/* the bytes from offset EA to the top of the memory (0 past it) */
static inline uint64_t CTIL_N(mem_room)(uint32_t ea) { return ea > CTIL_MEM_TOP ? 0 : CTIL_MEM_SIZE - ea; }

/* a 64-bit FNV-1a hash of guest memory (src/core/mem.lisp) */
uint64_t CTIL_N(host_mem_hash)(uint32_t ea, uint32_t bytes);
/* BYTES of guest memory at EA become zero (src/core/mem.lisp) */
void CTIL_N(host_mem_zero)(uint32_t ea, uint32_t bytes);

static inline uint8_t CTIL_N(host_mem_read8)(uint32_t ea) { return *CTIL_N(mem_at)(ea); }
static inline void CTIL_N(host_mem_write8)(uint32_t ea, uint8_t v) { *CTIL_N(mem_at)(ea) = v; }

/* Big-endian guest words: one host load or store and a byte swap, except
 * for an access that wraps past the top of the memory (a byte at a time,
 * as the reference does; past a window's top a byte stops the program) */
#define CTIL_MEM_FITS(ea, n) ((ea) <= CTIL_MEM_TOP - ((n) - 1))

static inline uint16_t CTIL_N(host_mem_read16)(uint32_t ea)
{
	uint16_t v;
	if (CTIL_MEM_FITS(ea, 2)) {
		memcpy(&v, CTIL_N(mem) + ea, 2);
		return __builtin_bswap16(v);
	}
	return (uint16_t)((unsigned)CTIL_N(host_mem_read8)(ea) << 8 | CTIL_N(host_mem_read8)((uint32_t)(ea + 1)));
}

static inline uint32_t CTIL_N(host_mem_read32)(uint32_t ea)
{
	uint32_t v;
	if (CTIL_MEM_FITS(ea, 4)) {
		memcpy(&v, CTIL_N(mem) + ea, 4);
		return __builtin_bswap32(v);
	}
	return (uint32_t)CTIL_N(host_mem_read16)(ea) << 16 | CTIL_N(host_mem_read16)((uint32_t)(ea + 2));
}

static inline uint64_t CTIL_N(host_mem_read64)(uint32_t ea)
{
	uint64_t v;
	if (CTIL_MEM_FITS(ea, 8)) {
		memcpy(&v, CTIL_N(mem) + ea, 8);
		return __builtin_bswap64(v);
	}
	return (uint64_t)CTIL_N(host_mem_read32)(ea) << 32 | CTIL_N(host_mem_read32)((uint32_t)(ea + 4));
}

static inline void CTIL_N(host_mem_write16)(uint32_t ea, uint16_t v)
{
	if (CTIL_MEM_FITS(ea, 2)) {
		v = __builtin_bswap16(v);
		memcpy(CTIL_N(mem) + ea, &v, 2);
		return;
	}
	CTIL_N(host_mem_write8)(ea, (uint8_t)(v >> 8));
	CTIL_N(host_mem_write8)((uint32_t)(ea + 1), (uint8_t)v);
}

static inline void CTIL_N(host_mem_write32)(uint32_t ea, uint32_t v)
{
	if (CTIL_MEM_FITS(ea, 4)) {
		v = __builtin_bswap32(v);
		memcpy(CTIL_N(mem) + ea, &v, 4);
		return;
	}
	CTIL_N(host_mem_write16)(ea, (uint16_t)(v >> 16));
	CTIL_N(host_mem_write16)((uint32_t)(ea + 2), (uint16_t)v);
}

static inline void CTIL_N(host_mem_write64)(uint32_t ea, uint64_t v)
{
	if (CTIL_MEM_FITS(ea, 8)) {
		v = __builtin_bswap64(v);
		memcpy(CTIL_N(mem) + ea, &v, 8);
		return;
	}
	CTIL_N(host_mem_write32)(ea, (uint32_t)(v >> 32));
	CTIL_N(host_mem_write32)((uint32_t)(ea + 4), (uint32_t)v);
}

static inline CTIL_N(u128) CTIL_N(host_mem_read128)(uint32_t ea)
{
	return CTIL_N(mk128)(CTIL_N(host_mem_read64)(ea), CTIL_N(host_mem_read64)((uint32_t)(ea + 8)));
}

static inline void CTIL_N(host_mem_write128)(uint32_t ea, CTIL_N(u128) v)
{
	CTIL_N(host_mem_write64)(ea, v.hi);
	CTIL_N(host_mem_write64)((uint32_t)(ea + 8), v.lo);
}

/* the thread machinery's host mode (src/sched/hosts.lisp, host.lisp): a
 * host thread for each guest thread, one machine lock, a condition
 * variable for each slot and one (WHO = 64) for the run loop. unix.c's
 * host_sched_start runs the entry the description defines with
 * (define-entry ... "sched_thread" ...). */
int32_t CTIL_N(host_sched_start)(uint32_t slot);
void CTIL_N(host_sched_lock)(void);
void CTIL_N(host_sched_unlock)(void);
void CTIL_N(host_sched_wait)(uint32_t who, uint64_t usec);
void CTIL_N(host_sched_signal)(uint32_t who);
void CTIL_N(host_sched_broadcast)(void);
uint32_t CTIL_N(host_sched_self)(void);
uint64_t CTIL_N(host_sched_usec)(void);

/* the wide space (src/core/mem.lisp): 2^bits bytes reserved by
 * host_wmem_reserve, sparse (the system gives a page memory when it is first
 * touched), with a page past its end so that an access at its top end stays
 * in the reservation. The description masks each address to the space's
 * bits before the access. Its accesses are little-endian. */
extern uint8_t *CTIL_N(wmem);
void CTIL_N(host_wmem_reserve)(uint8_t bits);
/* two views of the same pages (src/sys/horizon/alias.lisp, HOST-WMEM-ALIAS): the size bytes at to are
 * the pages at from until host_wmem_unalias, which gives to pages of its own again, zeroed. Each argument is on
 * a page. The pages at from become one memory with no file behind it, mapped at both places; at most
 * CTIL_WMEM_ALIASES ranges are from of an alias in a run */
#define CTIL_WMEM_ALIASES 16
void CTIL_N(host_wmem_alias)(uint64_t to, uint64_t from, uint64_t size);
void CTIL_N(host_wmem_unalias)(uint64_t to, uint64_t size);

#if defined(__BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_BIG_ENDIAN__
#define CTIL_WMEM_LE16(v) __builtin_bswap16(v)
#define CTIL_WMEM_LE32(v) __builtin_bswap32(v)
#define CTIL_WMEM_LE64(v) __builtin_bswap64(v)
#else
#define CTIL_WMEM_LE16(v) (v)
#define CTIL_WMEM_LE32(v) (v)
#define CTIL_WMEM_LE64(v) (v)
#endif

static inline uint8_t CTIL_N(host_wmem_read8)(uint64_t ea) { return CTIL_N(wmem)[ea]; }
static inline void CTIL_N(host_wmem_write8)(uint64_t ea, uint8_t v) { CTIL_N(wmem)[ea] = v; }
static inline uint16_t CTIL_N(host_wmem_read16)(uint64_t ea)
{
	uint16_t v;
	memcpy(&v, CTIL_N(wmem) + ea, 2);
	return CTIL_WMEM_LE16(v);
}
static inline uint32_t CTIL_N(host_wmem_read32)(uint64_t ea)
{
	uint32_t v;
	memcpy(&v, CTIL_N(wmem) + ea, 4);
	return CTIL_WMEM_LE32(v);
}
static inline uint64_t CTIL_N(host_wmem_read64)(uint64_t ea)
{
	uint64_t v;
	memcpy(&v, CTIL_N(wmem) + ea, 8);
	return CTIL_WMEM_LE64(v);
}
static inline void CTIL_N(host_wmem_write16)(uint64_t ea, uint16_t v)
{
	v = CTIL_WMEM_LE16(v);
	memcpy(CTIL_N(wmem) + ea, &v, 2);
}
static inline void CTIL_N(host_wmem_write32)(uint64_t ea, uint32_t v)
{
	v = CTIL_WMEM_LE32(v);
	memcpy(CTIL_N(wmem) + ea, &v, 4);
}
static inline void CTIL_N(host_wmem_write64)(uint64_t ea, uint64_t v)
{
	v = CTIL_WMEM_LE64(v);
	memcpy(CTIL_N(wmem) + ea, &v, 8);
}
static inline CTIL_N(u128) CTIL_N(host_wmem_read128)(uint64_t ea)
{
	return CTIL_N(mk128)(CTIL_N(host_wmem_read64)(ea + 8), CTIL_N(host_wmem_read64)(ea));
}
static inline void CTIL_N(host_wmem_write128)(uint64_t ea, CTIL_N(u128) v)
{
	CTIL_N(host_wmem_write64)(ea, v.lo);
	CTIL_N(host_wmem_write64)(ea + 8, v.hi);
}

/* compare-and-swap (src/core/mem.lisp, MEM-CAS and WMEM-CAS): 1 when the
 * word held OLD and now holds NEW, else 0. The guest's exclusives and
 * reservations in a build whose guest threads are host threads
 * (XSPE_THREADS_HOST). Values come in the description's order (the flat
 * space big-endian, the wide space little-endian) and are stored as its
 * other accesses store them. A word that wraps at the end of the flat
 * space, and anything the host cannot swap in one instruction, goes under
 * one lock (unix.c), atomic against the others that take it. */
void CTIL_N(host_cas_lock)(void);
/* the stripe of the 128-byte line that holds EA (src/core/mem.lisp,
 * LINE-LOCKED): the reservation stores of a line take it, so that they are
 * atomic with each other (the SPU's putllc compares and copies 128 bytes) */
/* core's HOST-MEM-ALIAS (src/core/mem.lisp): a guest address whose bits 59:28 the {4:28} host map
 * drops, in a build with the switch mem-alias-check; reports it and aborts */
void CTIL_N(host_mem_alias)(uint64_t ea);
void CTIL_N(host_line_lock)(uint64_t ea);
void CTIL_N(host_line_unlock)(uint64_t ea);
void CTIL_N(host_cas_unlock)(void);
uint8_t CTIL_N(host_wmem_cas128)(uint64_t ea, uint64_t oldlo, uint64_t oldhi, uint64_t newlo, uint64_t newhi);

#define CTIL_CAS(p, o, n) ((uint8_t)__atomic_compare_exchange_n((p), &(o), (n), 0, __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST))

static inline uint8_t CTIL_N(host_mem_cas32)(uint32_t ea, uint32_t old, uint32_t new_)
{
	uint8_t r;
	if (CTIL_MEM_FITS(ea, 4) && !(ea & 3)) {
		uint32_t o = __builtin_bswap32(old);
		return CTIL_CAS((uint32_t *)(void *)(CTIL_N(mem) + ea), o, __builtin_bswap32(new_));
	}
	CTIL_N(host_cas_lock)();
	r = CTIL_N(host_mem_read32)(ea) == old;
	if (r)
		CTIL_N(host_mem_write32)(ea, new_);
	CTIL_N(host_cas_unlock)();
	return r;
}
static inline uint8_t CTIL_N(host_mem_cas64)(uint32_t ea, uint64_t old, uint64_t new_)
{
	uint8_t r;
	if (CTIL_MEM_FITS(ea, 8) && !(ea & 7)) {
		uint64_t o = __builtin_bswap64(old);
		return CTIL_CAS((uint64_t *)(void *)(CTIL_N(mem) + ea), o, __builtin_bswap64(new_));
	}
	CTIL_N(host_cas_lock)();
	r = CTIL_N(host_mem_read64)(ea) == old;
	if (r)
		CTIL_N(host_mem_write64)(ea, new_);
	CTIL_N(host_cas_unlock)();
	return r;
}
static inline uint8_t CTIL_N(host_wmem_cas8)(uint64_t ea, uint8_t old, uint8_t new_)
{
	return CTIL_CAS(CTIL_N(wmem) + ea, old, new_);
}
/* an unaligned word: x86-64's locked compare-exchange takes it (a split lock) */
static inline uint8_t CTIL_N(host_wmem_cas16)(uint64_t ea, uint16_t old, uint16_t new_)
{
	uint16_t o = CTIL_WMEM_LE16(old);
	return CTIL_CAS((uint16_t *)(void *)(CTIL_N(wmem) + ea), o, CTIL_WMEM_LE16(new_));
}
static inline uint8_t CTIL_N(host_wmem_cas32)(uint64_t ea, uint32_t old, uint32_t new_)
{
	uint32_t o = CTIL_WMEM_LE32(old);
	return CTIL_CAS((uint32_t *)(void *)(CTIL_N(wmem) + ea), o, CTIL_WMEM_LE32(new_));
}
static inline uint8_t CTIL_N(host_wmem_cas64)(uint64_t ea, uint64_t old, uint64_t new_)
{
	uint64_t o = CTIL_WMEM_LE64(old);
	return CTIL_CAS((uint64_t *)(void *)(CTIL_N(wmem) + ea), o, CTIL_WMEM_LE64(new_));
}

#endif
