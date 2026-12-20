# Vulkan command prices on the RTX 3060 Ti (case set 2, 2026-12-20)

Measured with `tools/vkcost` (version 4, case set 2, fingerprint `6ff8ed89c8539916`) on
the RTX 3060 Ti, five shuffled runs (`--seed 1` to `--seed 5`) joined by `aggregate.py`
into `reference/`. This is the first `tools/vkcost` reference for `ga104`, wired into
`src/isa/spirv/cost/nvidia/ampere/ga104.lisp` through `tools/costgen/costgen.c`.

## Machine

| | |
|---|---|
| GPU | NVIDIA GeForce RTX 3060 Ti (GA104, PCI `0000:26:00.0`, `10de:2489:a1`), Vulkan 1.4.357 |
| Driver | NVIDIA 620.85.02 (`driverVersion 0x9b154080`, `VkDriverId 4`) |
| OS, CPU | Linux 7.3.9-1-cachyos x86_64, AMD Ryzen 5 3600 6-Core Processor |
| Measured (UTC) | `2026-12-20T08:58:43Z` to `2026-12-20T09:37:00Z` (581, 578, 579, 559, 578 s) |
| Clocks during the runs (`nvidia-smi`, 250 ms, 11257 samples with GPU >= 50% busy) | SM median 2040 MHz (p5 1830, max 2055), memory 7401 MHz |
| Temperature, power (GPU >= 50% busy) | median 67.8 C (max 80.0 C); median 136.4 W (max 219.3 W) |
| Timestamps | `timestampPeriod` 1 ns, `timestampComputeAndGraphics` 1 |
| Extensions | `synchronization2`, `dynamicRendering`, `extendedDynamicState` 1 and 2 (core 1.3), `VK_EXT_extended_dynamic_state3`, `VK_EXT_descriptor_buffer` (UBO 8 B, alignment 64), `VK_KHR_push_descriptor`. `device.txt` lists all 290. |

No other GPU workload or build ran during the five runs on this idle machine.

## What stands out

* **Case set 2 (`pair dispatch+barrier`, medium compute shader + compute-to-compute barrier, N=4096):**
  * 1 group of 64: 863.5 ns GPU (807.9 ns CPU record)
  * 16 groups of 64: 867.6 ns GPU (772.9 ns CPU record)
  * 64 groups of 64: 926.8 ns GPU (769.6 ns CPU record)
  * 1024 groups of 64: 1658.0 ns GPU (770.0 ns CPU record)
* **Submit and round-trip waits (CPU):**
  * `vkQueueSubmit` empty: 2054.4 ns (1 command buffer), 2434.4 ns (8), 5517.7 ns (64).
  * Submit+wait round trips: 28.0 us (`vkWaitForFences`, 27954.6 ns), 27.8 us (`vkWaitSemaphores`, 27826.1 ns), 28.1 us (`vkQueueWaitIdle`, 28060.2 ns).
* **Draws and dispatches:**
  * `vkCmdDraw` 3 vertices, 1 px (trivial, blend off, depth off, N=4096): 3.5 ns GPU (31.9 ns CPU record).
  * `vkCmdDraw` 1048575 vertices, half the 1024x1024 target: 92.4 us GPU (92418.0 ns, trivial, N=1024) and 641.4 us GPU (641422.0 ns, heavy, N=256).
  * `vkCmdDispatch` trivial (N=4096): 188.5 ns GPU (361.1 ns CPU record) for 1 group of 64, 1064.8 ns GPU (362.1 ns CPU record) for 1024 groups of 64.
* `reference/` holds `device.txt`, `vkcost.csv` (7170 rows), `fits.csv` (508
  coefficients in 384 groups), `fits.md`, `prices.csv` (403 cases), `summary.md`, and
  `clocks-seed1.csv` through `clocks-seed5.csv`.
