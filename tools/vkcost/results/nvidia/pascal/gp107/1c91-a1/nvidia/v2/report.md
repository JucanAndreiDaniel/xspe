# Vulkan command prices on the GTX 1050 of a Ryzen 5 3550H laptop (case set 2, 2026-12-20)

Measured with `tools/vkcost` (version 4, case set 2, fingerprint `6ff8ed89c8539916`) on
the NVIDIA GeForce GTX 1050 (`GP107`, Pascal, PCI `10de:1c91:a1`), five shuffled runs
(`--seed 1` to `--seed 5`) joined by `aggregate.py` into `reference/`. This is the first
`tools/vkcost` reference for `gp107`, wired into `src/isa/spirv/cost/nvidia/pascal/gp107.lisp`
through `tools/costgen/costgen.c`.

## Machine

| | |
|---|---|
| GPU | NVIDIA GeForce GTX 1050 (GP107, Pascal, discrete, PCI `0000:01:00.0`, `10de:1c91:a1`), Vulkan 1.4.312 |
| Driver | NVIDIA 580.196.11 (`driverVersion 0x913102c0`, `VkDriverId 4`) |
| OS, CPU | Linux 7.3.9-1-cachyos x86_64, AMD Ryzen 5 3550H with Radeon Vega Mobile Gfx |
| Measured (UTC) | `2026-12-20T10:16:02Z` to `2026-12-20T11:18:00Z` (first and fifth run start; durations 929, 930, 929, 929, 930 s; final sample `11:33:30Z`) |
| Clocks during the runs (`nvidia-smi`, 250 ms, 18306 samples with GPU >= 50% busy of 18520 total) | SM median 1936 MHz (p5 1784, mean 1911, max 1949), memory 4254 MHz |
| Temperature, power (GPU >= 50% busy) | median 55 C (49 to 63 C max); power sensor reports `[N/A]` (mobile GTX 1050) |
| Timestamps | `timestampPeriod` 1 ns, `timestampComputeAndGraphics` 1 |
| Extensions | `synchronization2`, `dynamicRendering`, `extendedDynamicState` 1 and 2 (core 1.3), `VK_EXT_extended_dynamic_state3`, `VK_EXT_descriptor_buffer` (UBO 8 B, alignment 256), `VK_KHR_push_descriptor`. `device.txt` lists all 207. |

## What stands out

* **Case set 2 (`pair dispatch+barrier`, medium compute shader + compute-to-compute barrier, N=4096):**
  * 1 group of 64: 1017.0 ns GPU (784.3 ns CPU record)
  * 16 groups of 64: 1090.5 ns GPU (782.5 ns CPU record)
  * 64 groups of 64: 1216.5 ns GPU (793.2 ns CPU record)
  * 1024 groups of 64: 3674.5 ns GPU (1042.8 ns CPU record)
* **Submit and round-trip waits (CPU):**
  * `vkQueueSubmit` empty: 17327.1 ns (1 command buffer), 19918.0 ns (8), 23789.5 ns (64).
  * Submit+wait round trips: 29.8 us (`vkWaitForFences`, 29785.2 ns), 21.0 us (`vkWaitSemaphores`, 20969.8 ns), 53.8 us (`vkQueueWaitIdle`, 53795.1 ns).
* **Draws and dispatches:**
  * `vkCmdDraw` 3 vertices, 1 px (trivial, blend off, depth off, N=4096): 6.0 ns GPU (35.0 ns CPU record).
  * `vkCmdDraw` 1048575 vertices, half the 1024x1024 target: 331.6 us GPU (331576.0 ns, trivial, N=256) and 2.81 ms GPU (2806688.0 ns, heavy, N=64).
  * `vkCmdDispatch` trivial (N=4096): 177.4 ns GPU (245.2 ns CPU record) for 1 group of 64, 2865.0 ns GPU (329.3 ns CPU record) for 1024 groups of 64.
* **Copies:**
  * `vkCmdCopyBuffer` 64 MiB: 1.57 ms GPU (1566223.0 ns, `src device-local`, N=64) vs 10.09 ms GPU (10092142.0 ns, `src host-visible`, N=16).
  * `vkCmdCopyBuffer` 4 MiB: 98.0 us GPU (97968.5 ns, `src device-local`, N=1024) vs 630.8 us GPU (630792.6 ns, `src host-visible`, N=256).
* `reference/` holds `device.txt`, `vkcost.csv` (6652 rows), `fits.csv` (508
  coefficients in 384 groups), `fits.md`, `prices.csv` (403 cases), `summary.md`, and
  `clocks-seed1.csv` through `clocks-seed5.csv`.
