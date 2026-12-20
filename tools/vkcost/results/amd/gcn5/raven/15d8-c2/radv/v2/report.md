# Vulkan command prices on the Radeon Vega 8 of a Ryzen 5 3550H (RADV RAVEN, case set 2, 2026-12-20)

Measured with `tools/vkcost` (version 4, case set 2, fingerprint `6ff8ed89c8539916`) on
the AMD Radeon Vega 8 Graphics (`RADV RAVEN`, gfx902, GCN5, 8 CUs), five shuffled runs
(`--seed 1` to `--seed 5`) joined by `aggregate.py` into `reference/`. This is the first
`tools/vkcost` reference for `raven`, wired into `src/isa/spirv/cost/amd/gcn5/raven.lisp`
through `tools/costgen/costgen.c`.

## Machine

| | |
|---|---|
| GPU | AMD Radeon Vega 8 Graphics (RADV RAVEN, gfx902, GCN5, 8 CUs, integrated, PCI `0000:05:00.0`, `1002:15d8:c2`), Vulkan 1.4.363 |
| Driver | radv Mesa 26.3.2-arch3.2 (`driverVersion 0x06803002`, `VkDriverId 3`) |
| OS, CPU | Linux 7.3.9-1-cachyos x86_64, AMD Ryzen 5 3550H with Radeon Vega Mobile Gfx |
| Measured (UTC) | `2026-12-20T08:51:31Z` to `2026-12-20T09:54:25Z` (first and fifth run start; durations 943, 940, 953, 937, 943 s; final sample `10:10:08Z`) |
| Clocks during the runs (sysfs sampler, 250 ms, 17235 samples with GPU >= 50% busy of 17785 total) | SCLK median 1200 MHz (p5 928, mean 1152, max 1200; per-run means 1137 to 1139 MHz), MCLK 1367 MHz |
| Temperature, power (GPU >= 50% busy) | edge median 54 C (49 to 72 C, max 73 C overall); power sensor empty (integrated GPU) |
| Timestamps | `timestampPeriod` 40 ns, `timestampComputeAndGraphics` 1 |
| Extensions | `synchronization2`, `dynamicRendering`, `extendedDynamicState` 1 and 2 (core 1.3), `VK_EXT_extended_dynamic_state3`, `VK_EXT_descriptor_buffer` (UBO 16 B, alignment 4), `VK_KHR_push_descriptor`. `device.txt` lists all 214. |

## What stands out

* **Case set 2 (`pair dispatch+barrier`, medium compute shader + compute-to-compute barrier, N=4096):**
  * 1 group of 64: 1614.3 ns GPU (236.4 ns CPU record)
  * 16 groups of 64: 1770.8 ns GPU (236.5 ns CPU record)
  * 64 groups of 64: 1982.4 ns GPU (235.1 ns CPU record)
  * 1024 groups of 64: 12159.0 ns GPU (344.4 ns CPU record)
* **Submit and round-trip waits (CPU):**
  * `vkQueueSubmit` empty: 22731.8 ns (1 command buffer), 30872.2 ns (8), 132725.3 ns (64).
  * Submit+wait round trips: 109.8 us (`vkWaitForFences`, 109766.8 ns), 119.3 us (`vkWaitSemaphores`, 119299.0 ns), 111.2 us (`vkQueueWaitIdle`, 111186.9 ns).
* **Draws and dispatches:**
  * `vkCmdDraw` 3 vertices, 1 px (trivial, blend off, depth off, N=4096): 40.7 ns GPU (48.6 ns CPU record).
  * `vkCmdDraw` 1048575 vertices, half the 1024x1024 target: 879.3 us GPU (879261.6 ns, trivial, N=256) and 6.72 ms GPU (6719515.0 ns, heavy, N=16).
  * `vkCmdDispatch` trivial (N=4096): 36.5 ns GPU (43.0 ns CPU record) for 1 group of 64, 3429.4 ns GPU (126.1 ns CPU record) for 1024 groups of 64.
* **Copies and barriers (integrated unified memory):**
  * `vkCmdCopyBuffer` 64 MiB (N=64): 3.93 ms GPU (3925078.8 ns, `src device-local`) and 3.97 ms GPU (3967572.5 ns, `src host-visible`); 4 MiB (N=1024): 245.2 us (245178.8 ns) device-local vs 247.9 us (247867.0 ns) host-visible.
  * Memory and buffer barriers merge under RADV at N=4096 (0.1 to 2.5 ns); `image 1024 rgba8 undefined->color-attachment (discard)` costs 1787.9 ns (sync1) / 1715.4 ns (sync2), and `image 1024 rgba8 color-attachment<->shader-read` costs 3146.6 ns (sync1) / 3053.6 ns (sync2).
* `reference/` holds `device.txt`, `vkcost.csv` (6774 rows), `fits.csv` (508
  coefficients in 384 groups), `fits.md`, `prices.csv` (403 cases), `summary.md`, and
  `clocks-seed1.csv` through `clocks-seed5.csv`.
