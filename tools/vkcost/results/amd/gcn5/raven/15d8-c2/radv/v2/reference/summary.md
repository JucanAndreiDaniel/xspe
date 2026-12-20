
## Sync

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdPipelineBarrier2 | image 1024 rgba8 color-attachment<->shader-read, sync2 |  | 3054 ns (N=4096) | 2211 ns..3250 ns | 4000 ns | 3490 ns | 1555 ns |
| vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->transfer-src, sync1 |  | 0.9 ns (N=4096) | 0.7 ns..1.1 ns | 2080 ns | 0.0 ns | 152 ns |
| vkCmdPipelineBarrier | image 1024 rgba8 undefined->color-attachment (discard), sync1 |  | 1788 ns (N=4096) | 1422 ns..2487 ns | 4960 ns | 1515 ns | 752 ns |
| vkCmdPipelineBarrier2 | memory transfer->fragment, sync2 |  | 1.3 ns (N=4096) | 1.1 ns..1.5 ns | 2400 ns | 0.1 ns | 101 ns |
| vkCmdSetEvent2/vkCmdWaitEvents2 | reset, transfer->transfer, sync2 |  | 408 ns (N=4096) | 365 ns..477 ns | 480 ns | 299 ns | 41 ns |
| vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait, transfer->transfer, sync2 |  | 2433 ns (N=4096) | 2428 ns..2531 ns | 3840 ns | 2233 ns | 238 ns |
| vkCmdPipelineBarrier2 | 8 buffer barriers 256B transfer->transfer in one call, sync2 |  | 2.3 ns (N=4096) | 1.5 ns..2.4 ns | 2720 ns | 1.1 ns | 241 ns |
| vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->general, sync1 |  | 1.0 ns (N=4096) | 0.8 ns..1.4 ns | 2240 ns | 0.3 ns | 152 ns |
| vkCmdPipelineBarrier2 | 1 buffer barriers 256B transfer->transfer in one call, sync2 |  | 0.9 ns (N=4096) | 0.8 ns..1.1 ns | 2400 ns | 0.2 ns | 93 ns |
| vkCmdPipelineBarrier | image 1024 d32 depth-attachment<->shader-read, sync1 |  | 0.7 ns (N=4096) | 0.6 ns..1.0 ns | 2080 ns | 0.2 ns | 171 ns |
| vkCmdPipelineBarrier2 | image 1024 rgba8 undefined->color-attachment (discard), sync2 |  | 1715 ns (N=4096) | 1497 ns..1967 ns | 2400 ns | 1594 ns | 740 ns |
| vkCmdSetEvent/vkCmdWaitEvents | set, transfer->transfer, sync1 |  | 274 ns (N=4096) | 268 ns..301 ns | 320 ns | 263 ns | 49 ns |
| vkCmdPipelineBarrier2 | 1 image barriers 1024 rgba8 color-attachment<->shader-read in one call, sync2 |  | 2960 ns (N=4096) | 1895 ns..3261 ns | 5280 ns | 3347 ns | 1527 ns |
| vkCmdSetEvent/vkCmdWaitEvents | reset, transfer->transfer, sync1 |  | 432 ns (N=4096) | 379 ns..522 ns | 640 ns | 309 ns | 41 ns |
| vkCmdPipelineBarrier | memory color-attachment->fragment, sync1 |  | 0.8 ns (N=4096) | 0.7 ns..0.9 ns | 1760 ns | -0.0 ns | 120 ns |
| vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->general, sync2 |  | 1.1 ns (N=4096) | 1.0 ns..1.2 ns | 1760 ns | 0.5 ns | 127 ns |
| vkCmdPipelineBarrier2 | 2 image barriers 1024 rgba8 color-attachment<->shader-read in one call, sync2 |  | 5434 ns (N=4096) | 4952 ns..5707 ns | 6880 ns | 6065 ns | 2540 ns |
| vkCmdPipelineBarrier | buffer 256B transfer->transfer, sync1 |  | 1.3 ns (N=4096) | 0.8 ns..1.6 ns | 3040 ns | 0.0 ns | 123 ns |
| vkCmdPipelineBarrier2 | 4 image barriers 1024 rgba8 color-attachment<->shader-read in one call, sync2 |  | 9644 ns (N=4096) | 9433 ns..10.4 us | 8800 ns | 10.3 us | 4279 ns |
| vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait+reset, transfer->transfer, sync2 |  | 2582 ns (N=4096) | 2578 ns..2662 ns | 5280 ns | 2461 ns | 277 ns |
| vkCmdPipelineBarrier | buffer 64MiB transfer->transfer, sync1 |  | 0.8 ns (N=4096) | 0.6 ns..0.9 ns | 1760 ns | -0.1 ns | 123 ns |
| vkCmdPipelineBarrier2 | 4 buffer barriers 256B transfer->transfer in one call, sync2 |  | 1.8 ns (N=4096) | 1.2 ns..2.4 ns | 3040 ns | 0.5 ns | 158 ns |
| vkCmdPipelineBarrier | memory all->all, sync1 |  | 0.8 ns (N=4096) | 0.6 ns..1.0 ns | 1920 ns | 0.0 ns | 146 ns |
| vkCmdPipelineBarrier2 | image 1024 d32 depth-attachment<->shader-read, sync2 |  | 1.1 ns (N=4096) | 0.7 ns..1.7 ns | 2080 ns | 0.7 ns | 145 ns |
| vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->transfer-src, sync2 |  | 0.8 ns (N=4096) | 0.6 ns..0.9 ns | 1760 ns | -0.0 ns | 126 ns |
| vkCmdPipelineBarrier2 | buffer 64MiB transfer->transfer, sync2 |  | 0.9 ns (N=4096) | 0.8 ns..1.1 ns | 2720 ns | 0.3 ns | 98 ns |
| vkCmdPipelineBarrier | execution only all->all, sync1 |  | 0.2 ns (N=4096) | 0.2 ns..0.3 ns | 480 ns | 0.1 ns | 119 ns |
| vkCmdPipelineBarrier | memory compute->compute (same stage), sync1 |  | 0.3 ns (N=4096) | 0.3 ns..0.5 ns | 960 ns | 0.0 ns | 120 ns |
| vkCmdPipelineBarrier2 | 16 buffer barriers 256B transfer->transfer in one call, sync2 |  | 2.0 ns (N=4096) | 1.0 ns..2.5 ns | 2400 ns | 0.9 ns | 408 ns |
| vkCmdPipelineBarrier2 | execution only all->all, sync2 |  | 0.1 ns (N=4096) | 0.0 ns..0.1 ns | 160 ns | 0.0 ns | 103 ns |
| vkCmdPipelineBarrier2 | memory compute->indirect+vertex-input, sync2 |  | 0.4 ns (N=4096) | 0.3 ns..0.5 ns | 1120 ns | 0.1 ns | 99 ns |
| vkCmdPipelineBarrier2 | memory color-attachment->fragment, sync2 |  | 0.9 ns (N=4096) | 0.6 ns..1.1 ns | 1920 ns | 0.0 ns | 93 ns |
| vkCmdPipelineBarrier2 | 2 buffer barriers 256B transfer->transfer in one call, sync2 |  | 0.9 ns (N=4096) | 0.6 ns..1.0 ns | 1760 ns | 0.1 ns | 113 ns |
| vkCmdPipelineBarrier | buffer 64MiB transfer->compute, sync1 |  | 1.0 ns (N=4096) | 0.7 ns..1.2 ns | 2240 ns | 0.1 ns | 126 ns |
| vkCmdPipelineBarrier2 | memory transfer->transfer (same stage), sync2 |  | 0.8 ns (N=4096) | 0.6 ns..1.0 ns | 1920 ns | 0.1 ns | 101 ns |
| vkCmdPipelineBarrier | memory transfer->fragment, sync1 |  | 1.0 ns (N=4096) | 0.8 ns..1.2 ns | 1760 ns | 0.0 ns | 136 ns |
| vkCmdSetEvent/vkCmdWaitEvents | set+wait+reset, transfer->transfer, sync1 |  | 2589 ns (N=4096) | 2579 ns..2950 ns | 4000 ns | 2548 ns | 443 ns |
| vkCmdPipelineBarrier2 | buffer 256B transfer->transfer, sync2 |  | 1.4 ns (N=4096) | 1.1 ns..1.6 ns | 2480 ns | 0.3 ns | 98 ns |
| vkCmdPipelineBarrier2 | memory compute->compute (same stage), sync2 |  | 0.4 ns (N=4096) | 0.3 ns..0.5 ns | 960 ns | 0.1 ns | 93 ns |
| vkCmdSetEvent/vkCmdWaitEvents | set+wait, transfer->transfer, sync1 |  | 2439 ns (N=4096) | 2430 ns..2674 ns | 3200 ns | 2434 ns | 405 ns |
| vkCmdPipelineBarrier | memory transfer->transfer (same stage), sync1 |  | 0.8 ns (N=4096) | 0.7 ns..1.0 ns | 3040 ns | 0.2 ns | 117 ns |
| vkCmdPipelineBarrier2 | buffer 64MiB transfer->compute, sync2 |  | 2.5 ns (N=4096) | 2.5 ns..2.5 ns | 7120 ns | 0.0 ns | 99 ns |
| vkCmdPipelineBarrier | image 1024 rgba8 color-attachment<->shader-read, sync1 |  | 3147 ns (N=4096) | 2462 ns..3367 ns | 4720 ns | 3467 ns | 1575 ns |
| vkCmdSetEvent2/vkCmdWaitEvents2 | set, transfer->transfer, sync2 |  | 370 ns (N=4096) | 341 ns..417 ns | 480 ns | 349 ns | 47 ns |
| vkCmdPipelineBarrier2 | memory all->all, sync2 |  | 0.8 ns (N=4096) | 0.7 ns..1.0 ns | 1920 ns | 0.0 ns | 128 ns |
| vkCmdPipelineBarrier | memory compute->indirect+vertex-input, sync1 |  | 0.3 ns (N=4096) | 0.3 ns..0.5 ns | 960 ns | -0.1 ns | 120 ns |

## Copies

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdCopyBufferToImage | buffer->image rgba8 1024x1024 (4MiB), src host-visible |  | 261.1 us (N=1024) | 260.3 us..266.2 us | 260.4 us | 261.4 us | 3443 ns |
| vkCmdCopyBuffer | buffer->buffer 16KiB, src host-visible |  | 840 ns (N=4096) | 711 ns..1115 ns | 2240 ns | 643 ns | 103 ns |
| vkCmdCopyBuffer | buffer->buffer 4MiB, src host-visible |  | 247.9 us (N=1024) | 247.5 us..250.5 us | 240.3 us | 248.1 us | 228 ns |
| vkCmdCopyBuffer | buffer->buffer 64B, src device-local |  | 245 ns (N=4096) | 228 ns..259 ns | 480 ns | 244 ns | 98 ns |
| vkCmdCopyBuffer | buffer->buffer 64B, src host-visible |  | 252 ns (N=4096) | 248 ns..269 ns | 480 ns | 253 ns | 83 ns |
| vkCmdCopyBuffer | buffer->buffer 4MiB, src device-local |  | 245.2 us (N=1024) | 244.8 us..249.8 us | 228.0 us | 245.4 us | 779 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 256x256 (256KiB), src host-visible |  | 7054 ns (N=4096) | 6896 ns..7453 ns | 14.4 us | 7034 ns | 2606 ns |
| vkCmdCopyBuffer | buffer->buffer 256KiB, src host-visible |  | 8140 ns (N=4096) | 8139 ns..8507 ns | 13.0 us | 8140 ns | 197 ns |
| vkCmdCopyBuffer | buffer->buffer 16KiB, src device-local |  | 297 ns (N=4096) | 264 ns..354 ns | 960 ns | 323 ns | 293 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 4096x4096 (64MiB), src device-local |  | 4.00 ms (N=64) | 3.99 ms..4.06 ms | 3.99 ms | 4.00 ms | 7115 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 16x16 (1KiB), src device-local |  | 2162 ns (N=4096) | 2162 ns..2163 ns | 2560 ns | 2162 ns | 2384 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 16x16 (1KiB), src host-visible |  | 2162 ns (N=4096) | 2162 ns..2163 ns | 3200 ns | 2162 ns | 2388 ns |
| vkCmdCopyBuffer | buffer->buffer 256KiB, src device-local |  | 3872 ns (N=4096) | 3855 ns..4107 ns | 7040 ns | 3873 ns | 383 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 1024x1024 (4MiB), src device-local |  | 261.0 us (N=1024) | 260.4 us..265.9 us | 259.1 us | 261.3 us | 3431 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 4096x4096 (64MiB), src host-visible |  | 4.00 ms (N=64) | 4.00 ms..4.08 ms | 3.99 ms | 4.01 ms | 7172 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 64x64 (16KiB), src device-local |  | 2165 ns (N=4096) | 2163 ns..2174 ns | 4000 ns | 2483 ns | 2401 ns |
| vkCmdCopyBuffer | buffer->buffer 64MiB, src host-visible |  | 3.97 ms (N=64) | 3.96 ms..4.00 ms | 3.94 ms | 3.97 ms | 310 ns |
| vkCmdCopyBuffer | buffer->buffer 1KiB, src host-visible |  | 356 ns (N=4096) | 345 ns..374 ns | 640 ns | 350 ns | 101 ns |
| vkCmdCopyBuffer | buffer->buffer 1KiB, src device-local |  | 288 ns (N=4096) | 274 ns..322 ns | 480 ns | 290 ns | 98 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 4x4 (64B), src host-visible |  | 2162 ns (N=4096) | 2162 ns..2162 ns | 3040 ns | 2162 ns | 2395 ns |
| vkCmdCopyBuffer | buffer->buffer 64MiB, src device-local |  | 3.93 ms (N=64) | 3.92 ms..3.98 ms | 3.90 ms | 3.93 ms | 1006 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 256x256 (256KiB), src device-local |  | 7081 ns (N=4096) | 6918 ns..7739 ns | 12.5 us | 7150 ns | 2607 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 64x64 (16KiB), src host-visible |  | 2165 ns (N=4096) | 2163 ns..2176 ns | 3200 ns | 2167 ns | 2394 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 4x4 (64B), src device-local |  | 2162 ns (N=4096) | 2162 ns..2162 ns | 1760 ns | 2510 ns | 2379 ns |

## Clears and blits

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdClearColorImage | color rgba16f 1024x1024 |  | 207.2 us (N=1024) | 204.6 us..215.5 us | 197.7 us | 208.2 us | 3478 ns |
| vkCmdClearColorImage | color rgba8 256x256 |  | 7008 ns (N=4096) | 6826 ns..7815 ns | 4960 ns | 7079 ns | 2648 ns |
| vkCmdBlitImage | rgba8 1024->512 (scaled), nearest |  | 139.1 us (N=1024) | 138.3 us..140.4 us | 135.5 us | 139.5 us | 3743 ns |
| vkCmdBlitImage | rgba32f 1024->512 (scaled), linear |  | 556.4 us (N=256) | 554.4 us..562.3 us | 552.2 us | 557.0 us | 5228 ns |
| vkCmdBlitImage | rgba8 1024->512 (scaled), linear |  | 139.1 us (N=1024) | 138.1 us..140.9 us | 135.6 us | 139.5 us | 3714 ns |
| vkCmdClearColorImage | color rgba8 4096x4096 |  | 1.72 ms (N=64) | 1.70 ms..1.84 ms | 1.70 ms | 1.73 ms | 7338 ns |
| vkCmdBlitImage | rgba8->rgba16f 1024->1024 (format conversion), linear |  | 392.5 us (N=256) | 391.1 us..408.2 us | 406.8 us | 392.7 us | 5042 ns |
| vkCmdClearColorImage | color rgba8 1024x1024 |  | 97.2 us (N=1024) | 95.9 us..100.9 us | 94.9 us | 97.8 us | 3436 ns |
| vkCmdClearAttachments | depth d32, full 1024x1024, in pass |  | 9989 ns (N=4096) | 9841 ns..10.6 us | 23.8 us | 10.1 us | 1224 ns |
| vkCmdClearDepthStencilImage | depth d32 1024x1024 |  | 1481 ns (N=4096) | 1020 ns..1602 ns | 480 ns | 1736 ns | 903 ns |
| vkCmdClearAttachments | color rgba8, full 1024x1024, in pass |  | 1979 ns (N=4096) | 1638 ns..2450 ns | 3520 ns | 1798 ns | 869 ns |
| vkCmdClearColorImage | color rgba32f 1024x1024 |  | 424.3 us (N=256) | 418.0 us..456.9 us | 412.5 us | 426.2 us | 4995 ns |
| vkCmdBlitImage | rgba32f 1024->1024 (unscaled), linear |  | 986.7 us (N=256) | 985.2 us..1.00 ms | 976.2 us | 987.0 us | 5392 ns |
| vkCmdBlitImage | rgba16f 1024->1024 (unscaled), linear |  | 489.7 us (N=256) | 487.5 us..501.5 us | 482.9 us | 490.4 us | 5163 ns |
| vkCmdBlitImage | rgba16f 1024->512 (scaled), linear |  | 279.7 us (N=1024) | 278.9 us..284.2 us | 275.4 us | 280.0 us | 3632 ns |
| vkCmdClearAttachments | color rgba8, 64x64 rect, in pass |  | 1490 ns (N=4096) | 1000 ns..1490 ns | 1600 ns | 1838 ns | 1106 ns |
| vkCmdBlitImage | rgba8 1024->1024 (unscaled), linear |  | 244.6 us (N=1024) | 243.9 us..247.2 us | 239.0 us | 245.0 us | 3672 ns |

## Binds and dynamic state (alone, and with a 3-vertex draw in one pixel)

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdBindDescriptorSets | 3 set(s), alternate two groups | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 47 ns |
| vkCmdBindDescriptorSets | compute, 1 set, alternate, +dispatch(1) | trivial | 35 ns (N=4096) | 30 ns..40 ns | 480 ns | 34 ns | 92 ns |
| vkCmdBindDescriptorSets | 4 set(s), alternate two groups, +draw(3, 1px) | trivial | 47 ns (N=4096) | 40 ns..55 ns | 960 ns | 47 ns | 119 ns |
| vkCmdSetDepthCompareOp | alternate values, +draw(3, 1px) | trivial dynamic | 262 ns (N=4096) | 254 ns..275 ns | 1440 ns | 269 ns | 118 ns |
| vkCmdSetColorWriteMaskEXT | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 12 ns |
| vkCmdBindDescriptorSets | 2 set(s), alternate two groups, +draw(3, 1px) | trivial | 44 ns (N=4096) | 40 ns..47 ns | 960 ns | 44 ns | 108 ns |
| vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) | trivial | 39 ns (N=4096) | 36 ns..42 ns | 960 ns | 39 ns | 49 ns |
| vkCmdPushConstants | 16 B | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 17 ns |
| vkCmdSetDepthBias | alternate values, +draw(3, 1px) | trivial dynamic | 187 ns (N=4096) | 165 ns..224 ns | 1120 ns | 194 ns | 98 ns |
| vkCmdBindDescriptorSets | 3 set(s), alternate two groups, +draw(3, 1px) | trivial | 45 ns (N=4096) | 39 ns..50 ns | 960 ns | 43 ns | 120 ns |
| vkCmdBindVertexBuffers | 1 binding, alternate buffers, +draw(3, 1px) | trivial | 47 ns (N=4096) | 43 ns..53 ns | 1200 ns | 49 ns | 90 ns |
| vkCmdSetDepthTestEnable | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 10 ns |
| vkCmdSetDepthWriteEnable | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 9.7 ns |
| vkCmdPushConstants | 4 B | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 17 ns |
| vkCmdSetScissor | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 15 ns |
| vkCmdSetColorBlendEnableEXT | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 11 ns |
| vkCmdBindVertexBuffers | 1 binding, alternate buffers | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 21 ns |
| vkCmdBindDescriptorSets | 4 set(s), alternate two groups | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 50 ns |
| vkCmdBindPipeline | graphics, switch state depth off<->on, +draw(3, 1px) | trivial | 633 ns (N=4096) | 547 ns..840 ns | 1280 ns | 690 ns | 588 ns |
| vkCmdSetFrontFace | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 9.0 ns |
| vkCmdSetDepthCompareOp | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 10 ns |
| vkCmdPushConstants | 64 B | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 19 ns |
| vkCmdPushConstants | 128 B | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 21 ns |
| vkCmdBindPipeline | compute, switch trivial<->medium, +dispatch(1) | trivial|medium | 224 ns (N=4096) | 208 ns..238 ns | 480 ns | 226 ns | 106 ns |
| vkCmdSetDepthTestEnable | alternate values, +draw(3, 1px) | trivial dynamic | 294 ns (N=4096) | 293 ns..298 ns | 1600 ns | 298 ns | 118 ns |
| vkCmdBindPipeline | graphics, switch state blend off<->on | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 158 ns |
| vkCmdBindDescriptorSets | 1 set(s), alternate two groups | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 24 ns |
| vkCmdBindPipeline | graphics, switch state depth off<->on | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 158 ns |
| vkCmdSetBlendConstants | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 14 ns |
| vkCmdBindPipeline | graphics, same pipeline again, +draw(3, 1px) | trivial | 402 ns (N=4096) | 376 ns..427 ns | 1600 ns | 424 ns | 174 ns |
| vkCmdBindPipeline | compute, same pipeline again, +dispatch(1) | trivial | 60 ns (N=4096) | 53 ns..68 ns | 480 ns | 63 ns | 67 ns |
| vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate, +draw(3, 1px) | trivial | 54 ns (N=4096) | 48 ns..60 ns | 1280 ns | 57 ns | 86 ns |
| vkCmdPushConstants | 128 B, +draw(3, 1px) | trivial | 44 ns (N=4096) | 39 ns..50 ns | 960 ns | 45 ns | 121 ns |
| vkCmdSetViewport | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 27 ns |
| vkCmdBindPipeline | graphics, same pipeline again | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 74 ns |
| vkCmdSetCullMode | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 9.2 ns |
| vkCmdDispatch | 1 group, alone (the +dispatch baseline) | trivial | 30 ns (N=4096) | 29 ns..31 ns | 320 ns | 29 ns | 45 ns |
| vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 17 ns |
| vkCmdBindIndexBuffer | uint32, alternate offsets, +draw(3, 1px) | trivial | 43 ns (N=4096) | 41 ns..46 ns | 960 ns | 43 ns | 65 ns |
| vkCmdSetStencilReference | alternate values, +draw(3, 1px) | trivial dynamic | 60 ns (N=4096) | 55 ns..64 ns | 1120 ns | 66 ns | 57 ns |
| vkCmdBindPipeline | compute, switch trivial<->medium | trivial|medium | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 23 ns |
| vkCmdSetColorBlendEnableEXT | alternate values, +draw(3, 1px) | trivial dynamic | 333 ns (N=4096) | 277 ns..388 ns | 1600 ns | 367 ns | 310 ns |
| vkCmdSetColorWriteMaskEXT | alternate values, +draw(3, 1px) | trivial dynamic | 489 ns (N=4096) | 393 ns..539 ns | 1520 ns | 550 ns | 382 ns |
| vkCmdBindPipeline | graphics, switch state blend off<->on, +draw(3, 1px) | trivial | 1106 ns (N=4096) | 1060 ns..1234 ns | 1600 ns | 1186 ns | 687 ns |
| vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets, +draw(3, 1px) | trivial | 68 ns (N=4096) | 57 ns..84 ns | 1280 ns | 73 ns | 112 ns |
| vkCmdSetDepthWriteEnable | alternate values, +draw(3, 1px) | trivial dynamic | 170 ns (N=4096) | 164 ns..178 ns | 1040 ns | 172 ns | 108 ns |
| vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 41 ns |
| vkCmdBindIndexBuffer | uint32, alternate offsets | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 9.9 ns |
| vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 15 ns |
| vkCmdPushConstants | 64 B, +draw(3, 1px) | trivial | 160 ns (N=4096) | 160 ns..160 ns | 3360 ns | 160 ns | 114 ns |
| vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) | trivial dynamic | 38 ns (N=4096) | 36 ns..41 ns | 960 ns | 36 ns | 48 ns |
| vkCmdBindDescriptorSets | 1 set(s), alternate two groups, +draw(3, 1px) | trivial | 50 ns (N=4096) | 43 ns..58 ns | 960 ns | 52 ns | 104 ns |
| vkCmdSetBlendConstants | alternate values, +draw(3, 1px) | trivial dynamic | 402 ns (N=4096) | 374 ns..452 ns | 2480 ns | 358 ns | 113 ns |
| vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets, +draw(3, 1px) | trivial | 56 ns (N=4096) | 47 ns..63 ns | 1280 ns | 59 ns | 87 ns |
| vkCmdSetDepthBias | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 12 ns |
| vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets, +draw(3, 1px) | trivial | 54 ns (N=4096) | 40 ns..66 ns | 960 ns | 57 ns | 108 ns |
| vkCmdSetStencilReference | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.1 ns..0.0 ns | 0.0 ns | 0.0 ns | 9.0 ns |
| vkCmdPushConstants | 16 B, +draw(3, 1px) | trivial | 74 ns (N=4096) | 61 ns..91 ns | 1440 ns | 81 ns | 113 ns |
| vkCmdSetScissor | alternate values, +draw(3, 1px) | trivial dynamic | 286 ns (N=4096) | 281 ns..295 ns | 1760 ns | 285 ns | 91 ns |
| vkCmdBindDescriptorSets | compute, 1 set, alternate | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 24 ns |
| vkCmdSetViewport | alternate values, +draw(3, 1px) | trivial dynamic | 350 ns (N=4096) | 335 ns..353 ns | 1760 ns | 366 ns | 156 ns |
| vkCmdBindPipeline | compute, same pipeline again | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 14 ns |
| vkCmdBindPipeline | graphics, switch shaders trivial<->medium, +draw(3, 1px) | trivial|medium | 620 ns (N=4096) | 523 ns..764 ns | 960 ns | 693 ns | 545 ns |
| vkCmdBindPipeline | graphics, switch shaders trivial<->medium | trivial|medium | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 160 ns |
| vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 30 ns |
| vkCmdSetCullMode | alternate values, +draw(3, 1px) | trivial dynamic | 177 ns (N=4096) | 169 ns..181 ns | 1120 ns | 178 ns | 111 ns |
| vkCmdSetFrontFace | alternate values, +draw(3, 1px) | trivial dynamic | 181 ns (N=4096) | 171 ns..192 ns | 1040 ns | 182 ns | 109 ns |
| vkCmdBindDescriptorSets | 2 set(s), alternate two groups | trivial | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 31 ns |

## Rendering begin and end

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, dontcare/store, render pass object |  | 2583 ns (N=4096) | 2488 ns..2775 ns | 2240 ns | 2523 ns | 1257 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, clear/dontcare |  | 7168 ns (N=4096) | 6533 ns..7324 ns | 5600 ns | 7261 ns | 3190 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, clear/dontcare |  | 5620 ns (N=4096) | 4912 ns..5969 ns | 4640 ns | 5760 ns | 2602 ns |
| vkCmdBeginRendering+End | only depth d32 1024, load/store |  | 275 ns (N=4096) | 247 ns..327 ns | 0.0 ns | 287 ns | 264 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, clear/dontcare, render pass object |  | 8374 ns (N=4096) | 7999 ns..8737 ns | 5600 ns | 8652 ns | 3644 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, dontcare/store, render pass object |  | 564 ns (N=4096) | 490 ns..658 ns | 160 ns | 615 ns | 451 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, load/store |  | 482 ns (N=4096) | 460 ns..609 ns | 80 ns | 488 ns | 299 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, dontcare/dontcare |  | 937 ns (N=4096) | 805 ns..1072 ns | 640 ns | 924 ns | 453 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, clear/dontcare |  | 2566 ns (N=4096) | 2481 ns..2629 ns | 2720 ns | 2637 ns | 1290 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, load/store, render pass object |  | 686 ns (N=4096) | 674 ns..701 ns | 0.0 ns | 691 ns | 453 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, load/dontcare |  | 1729 ns (N=4096) | 1572 ns..1890 ns | 1120 ns | 1760 ns | 740 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, clear/store, render pass object |  | 8268 ns (N=4096) | 8112 ns..8591 ns | 6880 ns | 8228 ns | 3624 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, load/store |  | 1702 ns (N=4096) | 1442 ns..1974 ns | 1120 ns | 1710 ns | 728 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, dontcare/store |  | 567 ns (N=4096) | 453 ns..601 ns | 0.0 ns | 579 ns | 304 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, load/dontcare, render pass object |  | 2325 ns (N=4096) | 2268 ns..2552 ns | 1360 ns | 2416 ns | 1246 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, load/store |  | 1302 ns (N=4096) | 1153 ns..1503 ns | 800 ns | 1300 ns | 633 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, clear/store |  | 7159 ns (N=4096) | 6600 ns..7388 ns | 5600 ns | 7239 ns | 3177 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, load/store, render pass object |  | 2294 ns (N=4096) | 2070 ns..2590 ns | 1120 ns | 2399 ns | 1250 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, load/dontcare, render pass object |  | 653 ns (N=4096) | 634 ns..675 ns | 0.0 ns | 699 ns | 441 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, dontcare/dontcare, render pass object |  | 2260 ns (N=4096) | 2042 ns..2330 ns | 1120 ns | 2400 ns | 1227 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, dontcare/store |  | 1372 ns (N=4096) | 1218 ns..1550 ns | 960 ns | 1310 ns | 640 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, load/store |  | 993 ns (N=4096) | 914 ns..1204 ns | 800 ns | 926 ns | 440 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, load/dontcare |  | 930 ns (N=4096) | 856 ns..1067 ns | 480 ns | 924 ns | 485 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, load/store |  | 611 ns (N=4096) | 596 ns..744 ns | 480 ns | 622 ns | 388 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, load/dontcare |  | 783 ns (N=4096) | 686 ns..1021 ns | 0.0 ns | 511 ns | 316 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, clear/store |  | 5641 ns (N=4096) | 4964 ns..5945 ns | 7680 ns | 5769 ns | 2604 ns |
| vkCmdBeginRendering+End | only depth d32 1024, clear/store |  | 2633 ns (N=4096) | 2513 ns..2927 ns | 3840 ns | 2525 ns | 1216 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, clear/store |  | 2543 ns (N=4096) | 2319 ns..2602 ns | 2560 ns | 2589 ns | 1292 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, dontcare/store |  | 1864 ns (N=4096) | 1564 ns..2360 ns | 3360 ns | 1661 ns | 766 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, load/dontcare |  | 1292 ns (N=4096) | 1118 ns..1488 ns | 800 ns | 1246 ns | 596 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, clear/dontcare, render pass object |  | 3308 ns (N=4096) | 3065 ns..3407 ns | 4160 ns | 3268 ns | 1563 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, clear/dontcare |  | 4358 ns (N=4096) | 4021 ns..4440 ns | 9120 ns | 4349 ns | 2035 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth, clear/store, +draw(3, half the target) | trivial | 35.0 us (N=4096) | 34.6 us..35.7 us | 44.0 us | 35.0 us | 2647 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, dontcare/dontcare |  | 1892 ns (N=4096) | 1579 ns..2295 ns | 2240 ns | 1707 ns | 780 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, dontcare/store |  | 995 ns (N=4096) | 839 ns..1174 ns | 640 ns | 947 ns | 461 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, dontcare/dontcare, render pass object |  | 525 ns (N=4096) | 478 ns..634 ns | 80 ns | 554 ns | 438 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, dontcare/dontcare |  | 1359 ns (N=4096) | 1135 ns..1916 ns | 1680 ns | 1149 ns | 570 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, clear/store |  | 4326 ns (N=4096) | 4003 ns..4551 ns | 5920 ns | 4317 ns | 2033 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, dontcare/dontcare |  | 467 ns (N=4096) | 446 ns..486 ns | 80 ns | 472 ns | 300 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, clear/store |  | 4442 ns (N=4096) | 3785 ns..4705 ns | 6560 ns | 4640 ns | 2089 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth, dontcare/store, +draw(3, half the target) | trivial | 29.6 us (N=4096) | 29.3 us..31.0 us | 32.2 us | 29.8 us | 1096 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, clear/store, render pass object |  | 3088 ns (N=4096) | 2638 ns..3396 ns | 2960 ns | 3268 ns | 1578 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth, load/store, +draw(3, half the target) | trivial | 29.7 us (N=4096) | 29.3 us..30.3 us | 32.0 us | 29.8 us | 1166 ns |

## Other draws and dispatches

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdDrawIndirect | drawCount 16, 3 vertices each, 1px | trivial, blend off, depth off | 1153 ns (N=4096) | 1152 ns..1237 ns | 1920 ns | 1147 ns | 72 ns |
| vkCmdDrawIndirect | drawCount 16, 3 vertices each, half the target | trivial, blend off, depth off | 470.8 us (N=256) | 467.4 us..477.6 us | 647.7 us | 471.4 us | 255 ns |
| vkCmdDrawIndirect | drawCount 64, 3 vertices each, half the target | trivial, blend off, depth off | 1.88 ms (N=64) | 1.87 ms..1.91 ms | 1.88 ms | 1.88 ms | 579 ns |
| vkCmdDrawIndexed | 3 vertices, 1px | trivial, blend off, depth off | 77 ns (N=4096) | 71 ns..82 ns | 1680 ns | 80 ns | 46 ns |
| vkCmdDrawIndexedIndirect | drawCount 16, 3 vertices each, 1px | trivial, blend off, depth off | 1193 ns (N=4096) | 1192 ns..1307 ns | 2880 ns | 1079 ns | 86 ns |
| vkCmdDrawIndexedIndirect | drawCount 4, 3 vertices each, 1px | trivial, blend off, depth off | 343 ns (N=4096) | 333 ns..356 ns | 1440 ns | 329 ns | 84 ns |
| vkCmdDrawIndirect | drawCount 4, 3 vertices each, 1px | trivial, blend off, depth off | 409 ns (N=4096) | 370 ns..429 ns | 1280 ns | 393 ns | 69 ns |
| vkCmdDrawIndexedIndirect | drawCount 16, 3 vertices each, half the target | trivial, blend off, depth off | 471.9 us (N=256) | 467.4 us..495.7 us | 1.07 ms | 473.1 us | 288 ns |
| vkCmdDispatchIndirect | 64 groups of 64 | trivial | 338 ns (N=4096) | 316 ns..367 ns | 640 ns | 326 ns | 61 ns |
| vkCmdDrawIndirect | drawCount 1, 3 vertices each, 1px | trivial, blend off, depth off | 115 ns (N=4096) | 106 ns..137 ns | 960 ns | 122 ns | 68 ns |
| vkCmdDrawIndexedIndirect | drawCount 64, 3 vertices each, half the target | trivial, blend off, depth off | 1.88 ms (N=64) | 1.87 ms..1.97 ms | 2.10 ms | 1.88 ms | 597 ns |
| vkCmdDrawIndexed | 98304 vertices, half the target | trivial, blend off, depth off | 120.1 us (N=1024) | 118.5 us..123.0 us | 141.3 us | 120.5 us | 153 ns |
| vkCmdDrawIndirect | drawCount 1, 3 vertices each, half the target | trivial, blend off, depth off | 29.4 us (N=4096) | 29.2 us..30.0 us | 31.0 us | 29.3 us | 199 ns |
| vkCmdDrawIndexedIndirect | drawCount 1, 3 vertices each, half the target | trivial, blend off, depth off | 29.4 us (N=4096) | 29.2 us..30.9 us | 38.7 us | 29.4 us | 166 ns |
| vkCmdDrawIndexedIndirect | drawCount 64, 3 vertices each, 1px | trivial, blend off, depth off | 4744 ns (N=4096) | 4744 ns..4952 ns | 7040 ns | 4744 ns | 192 ns |
| vkCmdDrawIndexedIndirect | drawCount 4, 3 vertices each, half the target | trivial, blend off, depth off | 117.6 us (N=1024) | 116.8 us..122.9 us | 206.7 us | 117.9 us | 210 ns |
| vkCmdDrawIndirect | drawCount 64, 3 vertices each, 1px | trivial, blend off, depth off | 4584 ns (N=4096) | 4579 ns..4900 ns | 9920 ns | 4584 ns | 120 ns |
| vkCmdDrawIndexedIndirect | drawCount 1, 3 vertices each, 1px | trivial, blend off, depth off | 105 ns (N=4096) | 101 ns..108 ns | 1280 ns | 104 ns | 61 ns |
| vkCmdDrawIndirect | drawCount 4, 3 vertices each, half the target | trivial, blend off, depth off | 118.0 us (N=1024) | 116.8 us..126.1 us | 119.5 us | 118.3 us | 175 ns |

## Compound: a draw with the pipeline it runs (GPU ns per draw, at the largest N)

| pipeline | 3 vertices, 1px (vertex-bound) | 3 vertices, half the 1024x1024 target | 3072 vertices, 1px (vertex-bound) | 3072 vertices, half the 1024x1024 target | 98304 vertices, 1px (vertex-bound) | 98304 vertices, half the 1024x1024 target | 1048575 vertices, 1px (vertex-bound) | 1048575 vertices, half the 1024x1024 target |
|---|---|---|---|---|---|---|---|---|
| trivial, blend off, depth off | 41 ns | 29.4 us | 2560 ns | 46.3 us | 81.9 us | 107.9 us | 878.3 us | 879.3 us |
| trivial, blend off, depth on | 39 ns | 29.5 us | 2560 ns | 69.4 us | 81.9 us | 221.3 us | 879.1 us | 879.2 us |
| trivial, blend on, depth off | 36 ns | 55.7 us | 2560 ns | 76.0 us | 81.9 us | 102.9 us | 879.1 us | 879.1 us |
| trivial, blend on, depth on | 45 ns | 55.7 us | 2560 ns | 82.1 us | 81.9 us | 196.4 us | 878.7 us | 879.4 us |
| medium, blend off, depth off | 39 ns | 60.9 us | 2560 ns | 162.0 us | 81.9 us | 263.9 us | 878.8 us | 879.8 us |
| medium, blend off, depth on | 48 ns | 60.8 us | 2560 ns | 181.8 us | 81.9 us | 359.1 us | 879.0 us | 879.6 us |
| medium, blend on, depth off | 81 ns | 61.2 us | 2560 ns | 151.8 us | 81.9 us | 217.3 us | 878.8 us | 878.8 us |
| medium, blend on, depth on | 54 ns | 61.1 us | 2560 ns | 173.0 us | 81.9 us | 318.7 us | 878.8 us | 878.6 us |
| heavy, blend off, depth off | 47 ns | 1.62 ms | 2562 ns | 1.72 ms | 81.9 us | 2.82 ms | 878.6 us | 6.72 ms |
| heavy, blend off, depth on | 39 ns | 1.62 ms | 2562 ns | 1.72 ms | 81.9 us | 2.82 ms | 878.9 us | 6.71 ms |
| heavy, blend on, depth off | 39 ns | 1.62 ms | 2562 ns | 1.72 ms | 81.9 us | 2.82 ms | 878.8 us | 6.71 ms |
| heavy, blend on, depth on | 58 ns | 1.62 ms | 2562 ns | 1.72 ms | 81.9 us | 2.82 ms | 879.0 us | 6.71 ms |
| **median** | 43 ns | 61.0 us | 2560 ns | 167.5 us | 81.9 us | 291.3 us | 878.8 us | 879.5 us |

Median over every draw case: 92.5 us.

## Compound: a dispatch with its pipeline (GPU ns per dispatch)

| pipeline | 1 groups of 64 | 64 groups of 64 | 1024 groups of 64 | 16384 groups of 64 |
|---|---|---|---|---|
| trivial | 36 ns | 348 ns | 3429 ns | 108.7 us |
| medium | 29 ns | 311 ns | 4532 ns | 109.4 us |
| heavy | 377 ns | 11.9 us | 192.2 us | 3.07 ms |
| **median** | 36 ns | 348 ns | 4532 ns | 109.4 us |

Median over every dispatch case: 3981 ns.

## Pairs, merges and reorders

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| pair copy+copy | copy 64B; copy 64B (one call, two regions) |  | 456 ns (N=4096) | 443 ns..463 ns | 640 ns | 371 ns | 147 ns |
| pair barrier+copy | copy 256KiB; barrier transfer->transfer |  | 14.9 us (N=4096) | 14.6 us..15.3 us | 17.0 us | 14.9 us | 760 ns |
| pair clear+draw | pass(load) + draw | trivial | 29.6 us (N=4096) | 29.2 us..30.5 us | 31.8 us | 29.7 us | 1154 ns |
| pair barrier+copy | copy 4KiB; barrier transfer->transfer |  | 2332 ns (N=4096) | 2235 ns..2682 ns | 2400 ns | 2331 ns | 643 ns |
| pair barrier+barrier | copy 256KiB; one barrier with both (merged) |  | 15.0 us (N=4096) | 14.7 us..15.4 us | 14.8 us | 15.1 us | 761 ns |
| pair copy+copy | copy 4MiB; copy 4MiB (two calls, disjoint) |  | 490.7 us (N=256) | 488.6 us..495.7 us | 472.5 us | 491.4 us | 1671 ns |
| reorder copies | copy A 4KiB; barrier; copy B 4KiB; barrier |  | 4771 ns (N=4096) | 4622 ns..5155 ns | 8000 ns | 4844 ns | 1349 ns |
| pair dispatch+barrier | dispatch 1 groups of 64; barrier compute->compute | medium | 1614 ns (N=4096) | 1613 ns..1732 ns | 2240 ns | 1497 ns | 236 ns |
| pair clear+draw | pass(load op clear), no draw | trivial | 2805 ns (N=4096) | 2748 ns..3096 ns | 4320 ns | 2897 ns | 1442 ns |
| pair copy+copy | copy 256KiB; copy 256KiB (one call, two regions) |  | 23.7 us (N=4096) | 23.4 us..24.6 us | 25.6 us | 23.8 us | 860 ns |
| pair copy+copy | copy 4KiB; copy 4KiB (two calls, disjoint) |  | 411 ns (N=4096) | 223 ns..617 ns | 640 ns | 488 ns | 569 ns |
| reorder copies | copy A 4MiB; copy B 4MiB; barrier |  | 487.5 us (N=256) | 485.4 us..500.0 us | 484.2 us | 488.0 us | 2331 ns |
| reorder copies | copy A 256KiB; copy B 256KiB; barrier |  | 21.7 us (N=4096) | 21.4 us..22.0 us | 21.9 us | 21.8 us | 1213 ns |
| pair copy+copy | copy 256KiB; copy 256KiB (two calls, disjoint) |  | 23.7 us (N=4096) | 23.5 us..24.0 us | 17.8 us | 23.8 us | 926 ns |
| pair dispatch+barrier | dispatch 16 groups of 64; barrier compute->compute | medium | 1771 ns (N=4096) | 1768 ns..1820 ns | 2240 ns | 1676 ns | 237 ns |
| pair barrier+barrier | copy 64B; barrier t->t; barrier color->fragment (two calls) |  | 2462 ns (N=4096) | 2454 ns..2808 ns | 4000 ns | 2308 ns | 614 ns |
| pair barrier+barrier | copy 64B; one barrier with both (merged) |  | 2475 ns (N=4096) | 2464 ns..2898 ns | 4800 ns | 2223 ns | 534 ns |
| reorder copies | copy A 4KiB; copy B 4KiB; barrier |  | 2738 ns (N=4096) | 2580 ns..2927 ns | 2800 ns | 2702 ns | 1108 ns |
| reorder copies | copy A 4MiB; barrier; copy B 4MiB; barrier |  | 484.6 us (N=256) | 482.2 us..499.9 us | 489.6 us | 485.2 us | 2827 ns |
| pair barrier+barrier | copy 256KiB; barrier t->t; barrier color->fragment (two calls) |  | 15.0 us (N=4096) | 14.7 us..16.4 us | 15.0 us | 15.1 us | 779 ns |
| pair clear+draw | pass(dontcare) + draw | trivial | 29.6 us (N=4096) | 29.2 us..31.7 us | 63.5 us | 29.7 us | 1138 ns |
| pair barrier+barrier | copy 4KiB; one barrier with both (merged) |  | 2464 ns (N=4096) | 2335 ns..2880 ns | 5440 ns | 2232 ns | 674 ns |
| pair clear+draw | pass(load op clear) + draw | trivial | 33.3 us (N=4096) | 33.0 us..34.8 us | 33.8 us | 33.5 us | 2080 ns |
| reorder copies | copy A 64B; copy B 64B; barrier |  | 2609 ns (N=4096) | 2527 ns..3242 ns | 3680 ns | 2536 ns | 632 ns |
| pair clear+draw | clear-image + barriers + pass(load) + draw | trivial | 97.5 us (N=1024) | 96.4 us..107.6 us | 246.8 us | 98.4 us | 9332 ns |
| pair copy+copy | copy 4MiB; copy 4MiB (one call, two regions) |  | 490.7 us (N=256) | 488.5 us..499.6 us | 472.5 us | 491.4 us | 1612 ns |
| pair dispatch+barrier | dispatch 64 groups of 64; barrier compute->compute | medium | 1982 ns (N=4096) | 1980 ns..2109 ns | 3520 ns | 1856 ns | 235 ns |
| pair clear+draw | pass(load) + vkCmdClearAttachments + draw | trivial | 33.3 us (N=4096) | 33.0 us..34.8 us | 57.0 us | 33.5 us | 2080 ns |
| pair barrier+barrier | copy 4MiB; barrier t->t; barrier color->fragment (two calls) |  | 242.2 us (N=1024) | 241.7 us..246.2 us | 239.5 us | 242.4 us | 1407 ns |
| pair copy+copy | copy 64B; copy 64B (two calls, disjoint) |  | 402 ns (N=4096) | 383 ns..422 ns | 480 ns | 393 ns | 169 ns |
| pair dispatch+barrier | dispatch 1024 groups of 64; barrier compute->compute | medium | 12.2 us (N=4096) | 12.1 us..14.0 us | 13.3 us | 12.2 us | 344 ns |
| pair barrier+barrier | idle: barrier t->t; barrier color->fragment (two calls) |  | 0.9 ns (N=4096) | 0.7 ns..1.1 ns | 2400 ns | 0.0 ns | 188 ns |
| pair barrier+copy | copy 64B; barrier transfer->transfer |  | 2381 ns (N=4096) | 2374 ns..2647 ns | 6880 ns | 2077 ns | 503 ns |
| reorder copies | copy A 256KiB; barrier; copy B 256KiB; barrier |  | 29.8 us (N=4096) | 29.5 us..31.0 us | 30.5 us | 30.0 us | 1457 ns |
| pair barrier+copy | copy 4MiB; barrier transfer->transfer |  | 242.1 us (N=1024) | 241.7 us..247.6 us | 255.4 us | 242.2 us | 1084 ns |
| pair barrier+barrier | copy 4MiB; one barrier with both (merged) |  | 242.2 us (N=1024) | 241.8 us..247.2 us | 239.7 us | 242.4 us | 1223 ns |
| pair barrier+barrier | idle: one barrier with both (merged) |  | 1.0 ns (N=4096) | 0.8 ns..1.3 ns | 3040 ns | -0.1 ns | 127 ns |
| reorder copies | copy A 64B; barrier; copy B 64B; barrier |  | 4989 ns (N=4096) | 4902 ns..5220 ns | 6880 ns | 5046 ns | 1069 ns |
| pair barrier+barrier | copy 4KiB; barrier t->t; barrier color->fragment (two calls) |  | 2529 ns (N=4096) | 2338 ns..2840 ns | 3520 ns | 2330 ns | 760 ns |
| pair copy+copy | copy 4KiB; copy 4KiB (one call, two regions) |  | 640 ns (N=4096) | 365 ns..640 ns | 640 ns | 642 ns | 543 ns |

## CPU time (no GPU timestamps)

| call | variant | n | median | p5..p95 |
|---|---|---|---|---|
| vkQueueSubmit | 1 command buffers empty | 1 | 22.7 us | 19.3 us..29.7 us |
| vkQueueSubmit | 2 command buffers empty | 2 | 22.8 us | 21.0 us..29.9 us |
| vkQueueSubmit | 4 command buffers empty | 4 | 25.0 us | 23.5 us..26.4 us |
| vkQueueSubmit | 8 command buffers empty | 8 | 30.9 us | 29.8 us..38.1 us |
| vkQueueSubmit | 16 command buffers empty | 16 | 44.3 us | 43.2 us..61.3 us |
| vkQueueSubmit | 32 command buffers empty | 32 | 70.8 us | 68.6 us..100.0 us |
| vkQueueSubmit | 64 command buffers empty | 64 | 132.7 us | 130.4 us..175.7 us |
| vkQueueSubmit | 1 command buffers fill64 | 1 | 23.0 us | 20.1 us..24.9 us |
| vkQueueSubmit | 2 command buffers fill64 | 2 | 23.7 us | 22.1 us..26.5 us |
| vkQueueSubmit | 4 command buffers fill64 | 4 | 25.9 us | 24.6 us..33.3 us |
| vkQueueSubmit | 8 command buffers fill64 | 8 | 33.2 us | 30.6 us..37.6 us |
| vkQueueSubmit | 16 command buffers fill64 | 16 | 46.9 us | 44.6 us..57.6 us |
| vkQueueSubmit | 32 command buffers fill64 | 32 | 77.1 us | 74.2 us..79.9 us |
| vkQueueSubmit | 64 command buffers fill64 | 64 | 134.0 us | 132.3 us..183.2 us |
| vkQueueSubmit2 | 1 command buffers empty | 1 | 21.4 us | 19.3 us..24.5 us |
| vkQueueSubmit2 | 2 command buffers empty | 2 | 22.8 us | 20.9 us..24.8 us |
| vkQueueSubmit2 | 4 command buffers empty | 4 | 25.8 us | 24.1 us..29.1 us |
| vkQueueSubmit2 | 8 command buffers empty | 8 | 31.2 us | 29.7 us..40.8 us |
| vkQueueSubmit2 | 16 command buffers empty | 16 | 44.4 us | 43.3 us..57.9 us |
| vkQueueSubmit2 | 32 command buffers empty | 32 | 78.3 us | 68.8 us..104.4 us |
| vkQueueSubmit2 | 64 command buffers empty | 64 | 134.0 us | 130.0 us..184.0 us |
| vkQueueSubmit2 | 1 command buffers fill64 | 1 | 21.4 us | 20.0 us..27.0 us |
| vkQueueSubmit2 | 2 command buffers fill64 | 2 | 22.9 us | 22.0 us..27.4 us |
| vkQueueSubmit2 | 4 command buffers fill64 | 4 | 26.9 us | 24.6 us..35.0 us |
| vkQueueSubmit2 | 8 command buffers fill64 | 8 | 32.2 us | 30.7 us..40.4 us |
| vkQueueSubmit2 | 16 command buffers fill64 | 16 | 45.2 us | 44.3 us..48.6 us |
| vkQueueSubmit2 | 32 command buffers fill64 | 32 | 82.2 us | 75.9 us..104.8 us |
| vkQueueSubmit2 | 64 command buffers fill64 | 64 | 133.6 us | 132.0 us..175.5 us |
| vkQueueSubmit2 | 1 command buffer empty, timeline signal | 1 | 22.1 us | 19.4 us..26.4 us |
| vkWaitForFences | signaled fence | 1 | 4483 ns | 4458 ns..4757 ns |
| vkGetFenceStatus | signaled fence | 1 | 3396 ns | 3345 ns..3421 ns |
| vkResetFences | unsignaled fence | 1 | 3188 ns | 3183 ns..3223 ns |
| vkGetSemaphoreCounterValue | timeline | 1 | 3230 ns | 3185 ns..3290 ns |
| vkWaitSemaphores | value reached | 1 | 4631 ns | 4465 ns..4835 ns |
| vkSignalSemaphore | host signal | 1 | 3753 ns | 3609 ns..5410 ns |
| vkWaitForFences | submit+wait round trip | 1 | 109.8 us | 105.9 us..116.6 us |
| vkWaitSemaphores | submit+wait round trip | 1 | 119.3 us | 114.5 us..127.5 us |
| vkQueueWaitIdle | submit+wait round trip | 1 | 111.2 us | 106.3 us..118.7 us |
