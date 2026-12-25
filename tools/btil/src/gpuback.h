/* gpuback.h - which back ends may open a GPU (tools/btil/src/gpudisp.c).
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Not in gpudisp.h: that header is part of what names the solver's kept answers (tools/ctil/CMakeLists.txt,
 * CTIL_ENGINE_BUILD), and no engine's C reads this. */
#ifndef CTIL_GPUBACK_H
#define CTIL_GPUBACK_H

#include <stddef.h>

/* The back ends ctil may open a device by (ctil --gpu-backends LIST, docs/ctil.md "GPU kernels"): LIST is "all", "none"
 * or names with commas between them, of "vk", "amdgpu", "amdgpu_gfx9" and "d3dkmt_nv". One that is left out opens no
 * device, loads no library and has no slot, for a discovery, a probe or a dispatch. Until it is called, the build's
 * list stands (CTIL_GPU_BACKENDS, CMake's XSPE_CTIL_GPU_BACKENDS; "all" with none). Call it before the first discovery.
 * Returns 1; or 0, nothing changed, with LIST's unknown name in BAD (NBAD bytes). */
#define CTIL_GPU_BACKENDS_KNOWN "all, none, or a list of vk,amdgpu,amdgpu_gfx9,d3dkmt_nv"
int ctil_gpu_backends_valid(const char *list, char *bad, size_t nbad);
int ctil_gpu_backends(const char *list, char *bad, size_t nbad);

#endif
