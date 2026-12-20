
## Sync

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdPipelineBarrier2 | image 1024 rgba8 color-attachment<->shader-read, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 175 ns |
| vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->transfer-src, sync1 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 214 ns |
| vkCmdPipelineBarrier | image 1024 rgba8 undefined->color-attachment (discard), sync1 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 211 ns |
| vkCmdPipelineBarrier2 | memory transfer->fragment, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 174 ns |
| vkCmdSetEvent2/vkCmdWaitEvents2 | reset, transfer->transfer, sync2 |  | 819 ns (N=4096) | 815 ns..820 ns | 800 ns | 820 ns | 63 ns |
| vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait, transfer->transfer, sync2 |  | 818 ns (N=4096) | 814 ns..822 ns | 800 ns | 818 ns | 283 ns |
| vkCmdPipelineBarrier2 | 8 buffer barriers 256B transfer->transfer in one call, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 503 ns |
| vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->general, sync1 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 215 ns |
| vkCmdPipelineBarrier2 | 1 buffer barriers 256B transfer->transfer in one call, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 150 ns |
| vkCmdPipelineBarrier | image 1024 d32 depth-attachment<->shader-read, sync1 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 214 ns |
| vkCmdPipelineBarrier2 | image 1024 rgba8 undefined->color-attachment (discard), sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 172 ns |
| vkCmdSetEvent/vkCmdWaitEvents | set, transfer->transfer, sync1 |  | 818 ns (N=4096) | 813 ns..821 ns | 800 ns | 820 ns | 48 ns |
| vkCmdPipelineBarrier2 | 1 image barriers 1024 rgba8 color-attachment<->shader-read in one call, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 158 ns |
| vkCmdSetEvent/vkCmdWaitEvents | reset, transfer->transfer, sync1 |  | 817 ns (N=4096) | 813 ns..819 ns | 800 ns | 818 ns | 49 ns |
| vkCmdPipelineBarrier | memory color-attachment->fragment, sync1 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 219 ns |
| vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->general, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 178 ns |
| vkCmdPipelineBarrier2 | 2 image barriers 1024 rgba8 color-attachment<->shader-read in one call, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 220 ns |
| vkCmdPipelineBarrier | buffer 256B transfer->transfer, sync1 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 209 ns |
| vkCmdPipelineBarrier2 | 4 image barriers 1024 rgba8 color-attachment<->shader-read in one call, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 355 ns |
| vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait+reset, transfer->transfer, sync2 |  | 2157 ns (N=4096) | 2050 ns..2245 ns | 3104 ns | 2151 ns | 350 ns |
| vkCmdPipelineBarrier | buffer 64MiB transfer->transfer, sync1 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 210 ns |
| vkCmdPipelineBarrier2 | 4 buffer barriers 256B transfer->transfer in one call, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 314 ns |
| vkCmdPipelineBarrier | memory all->all, sync1 |  | 1540 ns (N=4096) | 1538 ns..1541 ns | 1760 ns | 1563 ns | 328 ns |
| vkCmdPipelineBarrier2 | image 1024 d32 depth-attachment<->shader-read, sync2 |  | 0.0 ns (N=4096) | 0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 176 ns |
| vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->transfer-src, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 176 ns |
| vkCmdPipelineBarrier2 | buffer 64MiB transfer->transfer, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 176 ns |
| vkCmdPipelineBarrier | execution only all->all, sync1 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 149 ns |
| vkCmdPipelineBarrier | memory compute->compute (same stage), sync1 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 218 ns |
| vkCmdPipelineBarrier2 | 16 buffer barriers 256B transfer->transfer in one call, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 882 ns |
| vkCmdPipelineBarrier2 | execution only all->all, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 118 ns |
| vkCmdPipelineBarrier2 | memory compute->indirect+vertex-input, sync2 |  | 1540 ns (N=4096) | 1538 ns..1540 ns | 1760 ns | 1563 ns | 289 ns |
| vkCmdPipelineBarrier2 | memory color-attachment->fragment, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 176 ns |
| vkCmdPipelineBarrier2 | 2 buffer barriers 256B transfer->transfer in one call, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 205 ns |
| vkCmdPipelineBarrier | buffer 64MiB transfer->compute, sync1 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 214 ns |
| vkCmdPipelineBarrier2 | memory transfer->transfer (same stage), sync2 |  | 0.0 ns (N=4096) | 0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 173 ns |
| vkCmdPipelineBarrier | memory transfer->fragment, sync1 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 219 ns |
| vkCmdSetEvent/vkCmdWaitEvents | set+wait+reset, transfer->transfer, sync1 |  | 2216 ns (N=4096) | 2094 ns..2332 ns | 3104 ns | 2174 ns | 338 ns |
| vkCmdPipelineBarrier2 | buffer 256B transfer->transfer, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 176 ns |
| vkCmdPipelineBarrier2 | memory compute->compute (same stage), sync2 |  | 0.0 ns (N=4096) | 0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 177 ns |
| vkCmdSetEvent/vkCmdWaitEvents | set+wait, transfer->transfer, sync1 |  | 813 ns (N=4096) | 806 ns..814 ns | 800 ns | 815 ns | 286 ns |
| vkCmdPipelineBarrier | memory transfer->transfer (same stage), sync1 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 221 ns |
| vkCmdPipelineBarrier2 | buffer 64MiB transfer->compute, sync2 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 176 ns |
| vkCmdPipelineBarrier | image 1024 rgba8 color-attachment<->shader-read, sync1 |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 211 ns |
| vkCmdSetEvent2/vkCmdWaitEvents2 | set, transfer->transfer, sync2 |  | 818 ns (N=4096) | 812 ns..819 ns | 800 ns | 819 ns | 70 ns |
| vkCmdPipelineBarrier2 | memory all->all, sync2 |  | 1540 ns (N=4096) | 1538 ns..1540 ns | 1760 ns | 1563 ns | 293 ns |
| vkCmdPipelineBarrier | memory compute->indirect+vertex-input, sync1 |  | 1539 ns (N=4096) | 1537 ns..1540 ns | 1760 ns | 1563 ns | 334 ns |

## Copies

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdCopyBufferToImage | buffer->image rgba8 1024x1024 (4MiB), src host-visible |  | 320.7 us (N=256) | 320.7 us..321.4 us | 321.5 us | 320.7 us | 245 ns |
| vkCmdCopyBuffer | buffer->buffer 16KiB, src host-visible |  | 346 ns (N=4096) | 346 ns..347 ns | 1984 ns | 346 ns | 52 ns |
| vkCmdCopyBuffer | buffer->buffer 4MiB, src host-visible |  | 319.4 us (N=256) | 319.4 us..321.1 us | 323.8 us | 319.3 us | 247 ns |
| vkCmdCopyBuffer | buffer->buffer 64B, src device-local |  | 11 ns (N=4096) | 11 ns..11 ns | 128 ns | 11 ns | 53 ns |
| vkCmdCopyBuffer | buffer->buffer 64B, src host-visible |  | 12 ns (N=4096) | 12 ns..12 ns | 768 ns | 12 ns | 53 ns |
| vkCmdCopyBuffer | buffer->buffer 4MiB, src device-local |  | 19.9 us (N=4096) | 19.9 us..20.0 us | 22.6 us | 19.9 us | 236 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 256x256 (256KiB), src host-visible |  | 10.1 us (N=4096) | 5560 ns..11.2 us | 20.7 us | 10.2 us | 232 ns |
| vkCmdCopyBuffer | buffer->buffer 256KiB, src host-visible |  | 1021 ns (N=4096) | 1020 ns..1022 ns | 22.9 us | 1013 ns | 230 ns |
| vkCmdCopyBuffer | buffer->buffer 16KiB, src device-local |  | 346 ns (N=4096) | 346 ns..346 ns | 544 ns | 346 ns | 52 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 4096x4096 (64MiB), src device-local |  | 1.42 ms (N=64) | 1.42 ms..1.43 ms | 1.42 ms | 1.42 ms | 266 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 16x16 (1KiB), src device-local |  | 30 ns (N=4096) | 30 ns..30 ns | 160 ns | 30 ns | 214 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 16x16 (1KiB), src host-visible |  | 32 ns (N=4096) | 32 ns..32 ns | 832 ns | 32 ns | 213 ns |
| vkCmdCopyBuffer | buffer->buffer 256KiB, src device-local |  | 1016 ns (N=4096) | 1014 ns..1021 ns | 3088 ns | 1015 ns | 233 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 1024x1024 (4MiB), src device-local |  | 89.0 us (N=1024) | 88.9 us..89.2 us | 89.7 us | 89.0 us | 239 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 4096x4096 (64MiB), src host-visible |  | 5.13 ms (N=16) | 5.13 ms..5.14 ms | 5.13 ms | 5.13 ms | 339 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 64x64 (16KiB), src device-local |  | 346 ns (N=4096) | 346 ns..346 ns | 544 ns | 346 ns | 213 ns |
| vkCmdCopyBuffer | buffer->buffer 64MiB, src host-visible |  | 5.13 ms (N=16) | 5.13 ms..5.15 ms | 5.13 ms | 5.13 ms | 352 ns |
| vkCmdCopyBuffer | buffer->buffer 1KiB, src host-visible |  | 27 ns (N=4096) | 27 ns..27 ns | 864 ns | 27 ns | 53 ns |
| vkCmdCopyBuffer | buffer->buffer 1KiB, src device-local |  | 27 ns (N=4096) | 27 ns..27 ns | 160 ns | 27 ns | 52 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 4x4 (64B), src host-visible |  | 25 ns (N=4096) | 25 ns..25 ns | 800 ns | 25 ns | 212 ns |
| vkCmdCopyBuffer | buffer->buffer 64MiB, src device-local |  | 315.0 us (N=256) | 314.9 us..316.7 us | 316.9 us | 314.9 us | 247 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 256x256 (256KiB), src device-local |  | 5538 ns (N=4096) | 5538 ns..5571 ns | 6048 ns | 5538 ns | 213 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 64x64 (16KiB), src host-visible |  | 347 ns (N=4096) | 347 ns..347 ns | 2016 ns | 346 ns | 209 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 4x4 (64B), src device-local |  | 25 ns (N=4096) | 25 ns..25 ns | 128 ns | 25 ns | 214 ns |

## Clears and blits

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdClearColorImage | color rgba16f 1024x1024 |  | 18.2 us (N=4096) | 18.1 us..18.2 us | 6928 ns | 18.2 us | 369 ns |
| vkCmdClearColorImage | color rgba8 256x256 |  | 188 ns (N=4096) | 188 ns..188 ns | 1328 ns | 188 ns | 348 ns |
| vkCmdBlitImage | rgba8 1024->512 (scaled), nearest |  | 13.3 us (N=4096) | 13.3 us..13.4 us | 15.0 us | 13.3 us | 529 ns |
| vkCmdBlitImage | rgba32f 1024->512 (scaled), linear |  | 48.4 us (N=4096) | 48.4 us..48.5 us | 50.1 us | 48.4 us | 548 ns |
| vkCmdBlitImage | rgba8 1024->512 (scaled), linear |  | 13.4 us (N=4096) | 13.4 us..13.4 us | 15.0 us | 13.4 us | 541 ns |
| vkCmdClearColorImage | color rgba8 4096x4096 |  | 145.5 us (N=1024) | 145.5 us..145.6 us | 137.2 us | 145.5 us | 394 ns |
| vkCmdBlitImage | rgba8->rgba16f 1024->1024 (format conversion), linear |  | 30.4 us (N=4096) | 30.4 us..30.6 us | 32.1 us | 30.4 us | 554 ns |
| vkCmdClearColorImage | color rgba8 1024x1024 |  | 9026 ns (N=4096) | 8979 ns..9061 ns | 1888 ns | 9023 ns | 366 ns |
| vkCmdClearAttachments | depth d32, full 1024x1024, in pass |  | 833 ns (N=4096) | 832 ns..833 ns | 1024 ns | 832 ns | 176 ns |
| vkCmdClearDepthStencilImage | depth d32 1024x1024 |  | 836 ns (N=4096) | 836 ns..865 ns | 2736 ns | 835 ns | 367 ns |
| vkCmdClearAttachments | color rgba8, full 1024x1024, in pass |  | 461 ns (N=4096) | 460 ns..461 ns | 0.0 ns | 460 ns | 149 ns |
| vkCmdClearColorImage | color rgba32f 1024x1024 |  | 36.3 us (N=4096) | 36.3 us..36.4 us | 26.0 us | 36.3 us | 365 ns |
| vkCmdBlitImage | rgba32f 1024->1024 (unscaled), linear |  | 76.9 us (N=1024) | 76.8 us..77.3 us | 78.3 us | 76.9 us | 596 ns |
| vkCmdBlitImage | rgba16f 1024->1024 (unscaled), linear |  | 39.4 us (N=4096) | 39.4 us..39.5 us | 41.0 us | 39.4 us | 557 ns |
| vkCmdBlitImage | rgba16f 1024->512 (scaled), linear |  | 25.3 us (N=4096) | 25.3 us..25.4 us | 27.0 us | 25.3 us | 542 ns |
| vkCmdClearAttachments | color rgba8, 64x64 rect, in pass |  | 16 ns (N=4096) | 16 ns..17 ns | 0.0 ns | 16 ns | 153 ns |
| vkCmdBlitImage | rgba8 1024->1024 (unscaled), linear |  | 20.8 us (N=4096) | 20.8 us..21.0 us | 22.4 us | 20.8 us | 549 ns |

## Binds and dynamic state (alone, and with a 3-vertex draw in one pixel)

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdBindDescriptorSets | 3 set(s), alternate two groups | trivial | 10 ns (N=4096) | 9.8 ns..10 ns | 0.0 ns | 10 ns | 51 ns |
| vkCmdBindDescriptorSets | compute, 1 set, alternate, +dispatch(1) | trivial | 146 ns (N=4096) | 146 ns..147 ns | 2048 ns | 145 ns | 402 ns |
| vkCmdBindDescriptorSets | 4 set(s), alternate two groups, +draw(3, 1px) | trivial | 16 ns (N=4096) | 16 ns..17 ns | 0.0 ns | 16 ns | 107 ns |
| vkCmdSetDepthCompareOp | alternate values, +draw(3, 1px) | trivial dynamic | 4.2 ns (N=4096) | 4.2 ns..4.5 ns | 0.0 ns | 4.0 ns | 54 ns |
| vkCmdSetColorWriteMaskEXT | alternate values | trivial dynamic | 0.5 ns (N=4096) | 0.2 ns..0.5 ns | 0.0 ns | 0.7 ns | 16 ns |
| vkCmdBindDescriptorSets | 2 set(s), alternate two groups, +draw(3, 1px) | trivial | 10 ns (N=4096) | 10 ns..10 ns | 0.0 ns | 9.7 ns | 71 ns |
| vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) | trivial | 3.5 ns (N=4096) | 3.5 ns..3.5 ns | 0.0 ns | 3.7 ns | 32 ns |
| vkCmdPushConstants | 16 B | trivial | 2.0 ns (N=4096) | 1.8 ns..2.0 ns | 0.0 ns | 2.0 ns | 39 ns |
| vkCmdSetDepthBias | alternate values, +draw(3, 1px) | trivial dynamic | 5.5 ns (N=4096) | 5.2 ns..5.5 ns | 0.0 ns | 5.5 ns | 47 ns |
| vkCmdBindDescriptorSets | 3 set(s), alternate two groups, +draw(3, 1px) | trivial | 13 ns (N=4096) | 13 ns..14 ns | 0.0 ns | 13 ns | 96 ns |
| vkCmdBindVertexBuffers | 1 binding, alternate buffers, +draw(3, 1px) | trivial | 9.0 ns (N=4096) | 9.0 ns..9.0 ns | 0.0 ns | 9.0 ns | 47 ns |
| vkCmdSetDepthTestEnable | alternate values | trivial dynamic | 1.0 ns (N=4096) | 1.0 ns..1.2 ns | 0.0 ns | 1.0 ns | 32 ns |
| vkCmdSetDepthWriteEnable | alternate values | trivial dynamic | 0.5 ns (N=4096) | 0.2 ns..0.5 ns | 0.0 ns | 0.7 ns | 11 ns |
| vkCmdPushConstants | 4 B | trivial | 1.8 ns (N=4096) | 1.5 ns..1.8 ns | 0.0 ns | 2.0 ns | 43 ns |
| vkCmdSetScissor | alternate values | trivial dynamic | 0.8 ns (N=4096) | 0.5 ns..0.8 ns | 0.0 ns | 1.0 ns | 18 ns |
| vkCmdSetColorBlendEnableEXT | alternate values | trivial dynamic | 1.0 ns (N=4096) | 1.0 ns..1.2 ns | 0.0 ns | 1.0 ns | 16 ns |
| vkCmdBindVertexBuffers | 1 binding, alternate buffers | trivial | 7.0 ns (N=4096) | 7.0 ns..7.0 ns | 0.0 ns | 7.0 ns | 17 ns |
| vkCmdBindDescriptorSets | 4 set(s), alternate two groups | trivial | 13 ns (N=4096) | 13 ns..13 ns | 0.0 ns | 13 ns | 62 ns |
| vkCmdBindPipeline | graphics, switch state depth off<->on, +draw(3, 1px) | trivial | 139 ns (N=4096) | 139 ns..139 ns | 0.0 ns | 139 ns | 283 ns |
| vkCmdSetFrontFace | alternate values | trivial dynamic | 0.5 ns (N=4096) | 0.5 ns..0.5 ns | 0.0 ns | 0.7 ns | 12 ns |
| vkCmdSetDepthCompareOp | alternate values | trivial dynamic | 1.0 ns (N=4096) | 1.0 ns..1.0 ns | 0.0 ns | 1.0 ns | 23 ns |
| vkCmdPushConstants | 64 B | trivial | 5.5 ns (N=4096) | 5.5 ns..5.8 ns | 0.0 ns | 5.7 ns | 43 ns |
| vkCmdPushConstants | 128 B | trivial | 10 ns (N=4096) | 10 ns..10 ns | 0.0 ns | 11 ns | 40 ns |
| vkCmdBindPipeline | compute, switch trivial<->medium, +dispatch(1) | trivial|medium | 194 ns (N=4096) | 193 ns..194 ns | 2048 ns | 192 ns | 435 ns |
| vkCmdSetDepthTestEnable | alternate values, +draw(3, 1px) | trivial dynamic | 8.5 ns (N=4096) | 8.5 ns..8.8 ns | 0.0 ns | 8.3 ns | 62 ns |
| vkCmdBindPipeline | graphics, switch state blend off<->on | trivial | 123 ns (N=4096) | 123 ns..123 ns | 0.0 ns | 124 ns | 252 ns |
| vkCmdBindDescriptorSets | 1 set(s), alternate two groups | trivial | 3.2 ns (N=4096) | 3.0 ns..3.2 ns | 0.0 ns | 3.3 ns | 33 ns |
| vkCmdBindPipeline | graphics, switch state depth off<->on | trivial | 123 ns (N=4096) | 123 ns..123 ns | 0.0 ns | 123 ns | 250 ns |
| vkCmdSetBlendConstants | alternate values | trivial dynamic | 1.2 ns (N=4096) | 1.2 ns..1.5 ns | 0.0 ns | 1.3 ns | 14 ns |
| vkCmdBindPipeline | graphics, same pipeline again, +draw(3, 1px) | trivial | 3.5 ns (N=4096) | 3.5 ns..3.6 ns | 0.0 ns | 3.7 ns | 55 ns |
| vkCmdBindPipeline | compute, same pipeline again, +dispatch(1) | trivial | 146 ns (N=4096) | 146 ns..147 ns | 2048 ns | 146 ns | 411 ns |
| vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate, +draw(3, 1px) | trivial | 6.0 ns (N=4096) | 6.0 ns..6.2 ns | 0.0 ns | 6.0 ns | 52 ns |
| vkCmdPushConstants | 128 B, +draw(3, 1px) | trivial | 14 ns (N=4096) | 14 ns..14 ns | 0.0 ns | 14 ns | 80 ns |
| vkCmdSetViewport | alternate values | trivial dynamic | 3.5 ns (N=4096) | 3.2 ns..3.5 ns | 0.0 ns | 3.7 ns | 98 ns |
| vkCmdBindPipeline | graphics, same pipeline again | trivial | 0.0 ns (N=4096) | 0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 24 ns |
| vkCmdSetCullMode | alternate values | trivial dynamic | 1.0 ns (N=4096) | 1.0 ns..1.1 ns | 0.0 ns | 1.0 ns | 14 ns |
| vkCmdDispatch | 1 group, alone (the +dispatch baseline) | trivial | 146 ns (N=4096) | 145 ns..146 ns | 2048 ns | 145 ns | 358 ns |
| vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets | trivial | 5.2 ns (N=4096) | 5.2 ns..5.2 ns | 0.0 ns | 5.3 ns | 23 ns |
| vkCmdBindIndexBuffer | uint32, alternate offsets, +draw(3, 1px) | trivial | 6.2 ns (N=4096) | 6.2 ns..6.5 ns | 0.0 ns | 6.3 ns | 43 ns |
| vkCmdSetStencilReference | alternate values, +draw(3, 1px) | trivial dynamic | 4.5 ns (N=4096) | 4.5 ns..4.8 ns | 0.0 ns | 4.3 ns | 54 ns |
| vkCmdBindPipeline | compute, switch trivial<->medium | trivial|medium | 0.0 ns (N=4096) | 0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 43 ns |
| vkCmdSetColorBlendEnableEXT | alternate values, +draw(3, 1px) | trivial dynamic | 5.0 ns (N=4096) | 4.9 ns..5.0 ns | 0.0 ns | 4.8 ns | 45 ns |
| vkCmdSetColorWriteMaskEXT | alternate values, +draw(3, 1px) | trivial dynamic | 7.8 ns (N=4096) | 7.5 ns..7.8 ns | 0.0 ns | 7.3 ns | 47 ns |
| vkCmdBindPipeline | graphics, switch state blend off<->on, +draw(3, 1px) | trivial | 140 ns (N=4096) | 140 ns..140 ns | 0.0 ns | 140 ns | 286 ns |
| vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets, +draw(3, 1px) | trivial | 6.0 ns (N=4096) | 6.0 ns..6.2 ns | 0.0 ns | 6.0 ns | 60 ns |
| vkCmdSetDepthWriteEnable | alternate values, +draw(3, 1px) | trivial dynamic | 4.8 ns (N=4096) | 4.8 ns..5.0 ns | 0.0 ns | 4.7 ns | 42 ns |
| vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets | trivial | 1.2 ns (N=4096) | 1.2 ns..1.5 ns | 0.0 ns | 1.3 ns | 24 ns |
| vkCmdBindIndexBuffer | uint32, alternate offsets | trivial | 2.8 ns (N=4096) | 2.8 ns..3.0 ns | 0.0 ns | 3.0 ns | 15 ns |
| vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate | trivial | 5.2 ns (N=4096) | 5.2 ns..5.2 ns | 0.0 ns | 5.3 ns | 21 ns |
| vkCmdPushConstants | 64 B, +draw(3, 1px) | trivial | 9.2 ns (N=4096) | 9.0 ns..9.2 ns | 0.0 ns | 9.0 ns | 74 ns |
| vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) | trivial dynamic | 3.5 ns (N=4096) | 3.5 ns..3.5 ns | 0.0 ns | 3.7 ns | 32 ns |
| vkCmdBindDescriptorSets | 1 set(s), alternate two groups, +draw(3, 1px) | trivial | 6.8 ns (N=4096) | 6.8 ns..7.0 ns | 0.0 ns | 6.7 ns | 62 ns |
| vkCmdSetBlendConstants | alternate values, +draw(3, 1px) | trivial dynamic | 4.8 ns (N=4096) | 4.8 ns..5.0 ns | 0.0 ns | 4.7 ns | 43 ns |
| vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets, +draw(3, 1px) | trivial | 6.0 ns (N=4096) | 6.0 ns..6.2 ns | 0.0 ns | 6.0 ns | 55 ns |
| vkCmdSetDepthBias | alternate values | trivial dynamic | 2.0 ns (N=4096) | 1.8 ns..2.0 ns | 0.0 ns | 2.3 ns | 16 ns |
| vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets, +draw(3, 1px) | trivial | 6.0 ns (N=4096) | 6.0 ns..6.2 ns | 0.0 ns | 6.0 ns | 61 ns |
| vkCmdSetStencilReference | alternate values | trivial dynamic | 2.0 ns (N=4096) | 2.0 ns..2.0 ns | 0.0 ns | 2.0 ns | 23 ns |
| vkCmdPushConstants | 16 B, +draw(3, 1px) | trivial | 5.5 ns (N=4096) | 5.5 ns..5.8 ns | 0.0 ns | 5.3 ns | 76 ns |
| vkCmdSetScissor | alternate values, +draw(3, 1px) | trivial dynamic | 4.2 ns (N=4096) | 4.0 ns..4.2 ns | 0.0 ns | 4.3 ns | 48 ns |
| vkCmdBindDescriptorSets | compute, 1 set, alternate | trivial | 0.0 ns (N=4096) | 0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 29 ns |
| vkCmdSetViewport | alternate values, +draw(3, 1px) | trivial dynamic | 7.0 ns (N=4096) | 6.8 ns..7.0 ns | 0.0 ns | 7.0 ns | 126 ns |
| vkCmdBindPipeline | compute, same pipeline again | trivial | 0.0 ns (N=4096) | 0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 41 ns |
| vkCmdBindPipeline | graphics, switch shaders trivial<->medium, +draw(3, 1px) | trivial|medium | 147 ns (N=4096) | 147 ns..148 ns | 0.0 ns | 147 ns | 285 ns |
| vkCmdBindPipeline | graphics, switch shaders trivial<->medium | trivial|medium | 131 ns (N=4096) | 131 ns..131 ns | 0.0 ns | 131 ns | 251 ns |
| vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets | trivial | 5.2 ns (N=4096) | 5.2 ns..5.2 ns | 0.0 ns | 5.3 ns | 31 ns |
| vkCmdSetCullMode | alternate values, +draw(3, 1px) | trivial dynamic | 4.2 ns (N=4096) | 4.2 ns..4.5 ns | 0.0 ns | 4.3 ns | 44 ns |
| vkCmdSetFrontFace | alternate values, +draw(3, 1px) | trivial dynamic | 3.8 ns (N=4096) | 3.5 ns..3.8 ns | 0.0 ns | 4.0 ns | 41 ns |
| vkCmdBindDescriptorSets | 2 set(s), alternate two groups | trivial | 6.5 ns (N=4096) | 6.5 ns..6.8 ns | 0.0 ns | 6.7 ns | 42 ns |

## Rendering begin and end

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, dontcare/store, render pass object |  | 44 ns (N=4096) | 44 ns..44 ns | 1344 ns | 43 ns | 948 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, clear/dontcare |  | 6663 ns (N=4096) | 6422 ns..6912 ns | 7712 ns | 6652 ns | 1618 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, clear/dontcare |  | 4674 ns (N=4096) | 4652 ns..4734 ns | 5792 ns | 4672 ns | 1381 ns |
| vkCmdBeginRendering+End | only depth d32 1024, load/store |  | 38 ns (N=4096) | 38 ns..38 ns | 2336 ns | 38 ns | 766 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, clear/dontcare, render pass object |  | 6703 ns (N=4096) | 6674 ns..6748 ns | 7648 ns | 6683 ns | 1325 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, dontcare/store, render pass object |  | 37 ns (N=4096) | 37 ns..38 ns | 1424 ns | 37 ns | 614 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, load/store |  | 38 ns (N=4096) | 38 ns..41 ns | 1424 ns | 37 ns | 779 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, dontcare/dontcare |  | 1625 ns (N=4096) | 1591 ns..1675 ns | 2496 ns | 1598 ns | 959 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, clear/dontcare |  | 1211 ns (N=4096) | 1202 ns..1250 ns | 2512 ns | 1208 ns | 908 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, load/store, render pass object |  | 37 ns (N=4096) | 37 ns..38 ns | 1344 ns | 37 ns | 620 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, load/dontcare |  | 3326 ns (N=4096) | 3317 ns..3338 ns | 4192 ns | 3319 ns | 1186 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, clear/store, render pass object |  | 6702 ns (N=4096) | 6688 ns..6720 ns | 4192 ns | 6679 ns | 1294 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, load/store |  | 44 ns (N=4096) | 44 ns..44 ns | 1360 ns | 43 ns | 1186 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, dontcare/store |  | 37 ns (N=4096) | 37 ns..38 ns | 1392 ns | 37 ns | 762 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, load/dontcare, render pass object |  | 3327 ns (N=4096) | 3312 ns..3343 ns | 4064 ns | 3324 ns | 948 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, load/store |  | 42 ns (N=4096) | 42 ns..42 ns | 1376 ns | 41 ns | 1056 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, clear/store |  | 6699 ns (N=4096) | 6634 ns..6730 ns | 4160 ns | 6687 ns | 1558 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, load/store, render pass object |  | 44 ns (N=4096) | 44 ns..44 ns | 1424 ns | 44 ns | 947 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, load/dontcare, render pass object |  | 834 ns (N=4096) | 826 ns..846 ns | 1904 ns | 853 ns | 627 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, dontcare/dontcare, render pass object |  | 3304 ns (N=4096) | 3298 ns..3324 ns | 4000 ns | 3314 ns | 979 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, dontcare/store |  | 41 ns (N=4096) | 41 ns..41 ns | 1264 ns | 41 ns | 1036 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, load/store |  | 40 ns (N=4096) | 40 ns..41 ns | 1520 ns | 39 ns | 908 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, load/dontcare |  | 1665 ns (N=4096) | 1660 ns..1677 ns | 2384 ns | 1663 ns | 913 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, load/store |  | 41 ns (N=4096) | 40 ns..41 ns | 2304 ns | 40 ns | 915 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, load/dontcare |  | 832 ns (N=4096) | 829 ns..837 ns | 2000 ns | 830 ns | 771 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, clear/store |  | 4594 ns (N=4096) | 4521 ns..4659 ns | 2960 ns | 4613 ns | 1372 ns |
| vkCmdBeginRendering+End | only depth d32 1024, clear/store |  | 818 ns (N=4096) | 817 ns..822 ns | 2944 ns | 820 ns | 955 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, clear/store |  | 459 ns (N=4096) | 459 ns..459 ns | 1952 ns | 458 ns | 895 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, dontcare/store |  | 44 ns (N=4096) | 44 ns..44 ns | 1424 ns | 44 ns | 1154 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, load/dontcare |  | 2512 ns (N=4096) | 2478 ns..2522 ns | 3168 ns | 2517 ns | 1075 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, clear/dontcare, render pass object |  | 1211 ns (N=4096) | 1203 ns..1219 ns | 2384 ns | 1213 ns | 740 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, clear/dontcare |  | 2708 ns (N=4096) | 2681 ns..2728 ns | 3536 ns | 2710 ns | 1151 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth, clear/store, +draw(3, half the target) | trivial | 4651 ns (N=4096) | 4651 ns..4694 ns | 6144 ns | 4650 ns | 1307 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, dontcare/dontcare |  | 3250 ns (N=4096) | 3210 ns..3315 ns | 4096 ns | 3236 ns | 1178 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, dontcare/store |  | 40 ns (N=4096) | 40 ns..40 ns | 1424 ns | 39 ns | 912 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, dontcare/dontcare, render pass object |  | 839 ns (N=4096) | 833 ns..845 ns | 1856 ns | 839 ns | 614 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, dontcare/dontcare |  | 2493 ns (N=4096) | 2393 ns..2520 ns | 3152 ns | 2514 ns | 1077 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, clear/store |  | 2679 ns (N=4096) | 2645 ns..2689 ns | 2384 ns | 2683 ns | 1146 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, dontcare/dontcare |  | 825 ns (N=4096) | 823 ns..840 ns | 1872 ns | 825 ns | 765 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, clear/store |  | 1261 ns (N=4096) | 1260 ns..1261 ns | 3248 ns | 1260 ns | 1225 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth, dontcare/store, +draw(3, half the target) | trivial | 3510 ns (N=4096) | 3510 ns..3512 ns | 5120 ns | 3509 ns | 986 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, clear/store, render pass object |  | 458 ns (N=4096) | 458 ns..459 ns | 1840 ns | 458 ns | 733 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth, load/store, +draw(3, half the target) | trivial | 3532 ns (N=4096) | 3532 ns..3541 ns | 5120 ns | 3532 ns | 976 ns |

## Other draws and dispatches

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdDrawIndirect | drawCount 16, 3 vertices each, 1px | trivial, blend off, depth off | 37 ns (N=4096) | 37 ns..37 ns | 0.0 ns | 37 ns | 51 ns |
| vkCmdDrawIndirect | drawCount 16, 3 vertices each, half the target | trivial, blend off, depth off | 57.7 us (N=4096) | 57.5 us..57.8 us | 58.4 us | 57.7 us | 59 ns |
| vkCmdDrawIndirect | drawCount 64, 3 vertices each, half the target | trivial, blend off, depth off | 229.9 us (N=1024) | 229.5 us..230.0 us | 230.4 us | 230.0 us | 59 ns |
| vkCmdDrawIndexed | 3 vertices, 1px | trivial, blend off, depth off | 3.8 ns (N=4096) | 3.8 ns..4.0 ns | 0.0 ns | 3.7 ns | 33 ns |
| vkCmdDrawIndexedIndirect | drawCount 16, 3 vertices each, 1px | trivial, blend off, depth off | 56 ns (N=4096) | 56 ns..56 ns | 0.0 ns | 56 ns | 53 ns |
| vkCmdDrawIndexedIndirect | drawCount 4, 3 vertices each, 1px | trivial, blend off, depth off | 21 ns (N=4096) | 20 ns..21 ns | 0.0 ns | 21 ns | 53 ns |
| vkCmdDrawIndirect | drawCount 4, 3 vertices each, 1px | trivial, blend off, depth off | 19 ns (N=4096) | 19 ns..20 ns | 0.0 ns | 20 ns | 52 ns |
| vkCmdDrawIndexedIndirect | drawCount 16, 3 vertices each, half the target | trivial, blend off, depth off | 57.4 us (N=4096) | 57.4 us..57.5 us | 58.4 us | 57.4 us | 62 ns |
| vkCmdDispatchIndirect | 64 groups of 64 | trivial | 1522 ns (N=4096) | 246 ns..4448 ns | 2048 ns | 1948 ns | 395 ns |
| vkCmdDrawIndirect | drawCount 1, 3 vertices each, 1px | trivial, blend off, depth off | 18 ns (N=4096) | 14 ns..18 ns | 0.0 ns | 20 ns | 51 ns |
| vkCmdDrawIndexedIndirect | drawCount 64, 3 vertices each, half the target | trivial, blend off, depth off | 230.3 us (N=1024) | 229.8 us..230.5 us | 230.4 us | 230.5 us | 62 ns |
| vkCmdDrawIndexed | 98304 vertices, half the target | trivial, blend off, depth off | 12.5 us (N=4096) | 12.1 us..12.7 us | 14.3 us | 12.6 us | 37 ns |
| vkCmdDrawIndirect | drawCount 1, 3 vertices each, half the target | trivial, blend off, depth off | 3617 ns (N=4096) | 3617 ns..3624 ns | 4096 ns | 3615 ns | 56 ns |
| vkCmdDrawIndexedIndirect | drawCount 1, 3 vertices each, half the target | trivial, blend off, depth off | 3616 ns (N=4096) | 3615 ns..3616 ns | 4096 ns | 3615 ns | 59 ns |
| vkCmdDrawIndexedIndirect | drawCount 64, 3 vertices each, 1px | trivial, blend off, depth off | 201 ns (N=4096) | 200 ns..201 ns | 0.0 ns | 201 ns | 53 ns |
| vkCmdDrawIndexedIndirect | drawCount 4, 3 vertices each, half the target | trivial, blend off, depth off | 14.4 us (N=4096) | 14.4 us..14.5 us | 15.4 us | 14.4 us | 59 ns |
| vkCmdDrawIndirect | drawCount 64, 3 vertices each, 1px | trivial, blend off, depth off | 124 ns (N=4096) | 124 ns..124 ns | 0.0 ns | 124 ns | 51 ns |
| vkCmdDrawIndexedIndirect | drawCount 1, 3 vertices each, 1px | trivial, blend off, depth off | 18 ns (N=4096) | 18 ns..18 ns | 0.0 ns | 20 ns | 53 ns |
| vkCmdDrawIndirect | drawCount 4, 3 vertices each, half the target | trivial, blend off, depth off | 14.4 us (N=4096) | 14.4 us..14.4 us | 15.4 us | 14.4 us | 56 ns |

## Compound: a draw with the pipeline it runs (GPU ns per draw, at the largest N)

| pipeline | 3 vertices, 1px (vertex-bound) | 3 vertices, half the 1024x1024 target | 3072 vertices, 1px (vertex-bound) | 3072 vertices, half the 1024x1024 target | 98304 vertices, 1px (vertex-bound) | 98304 vertices, half the 1024x1024 target | 1048575 vertices, 1px (vertex-bound) | 1048575 vertices, half the 1024x1024 target |
|---|---|---|---|---|---|---|---|---|
| trivial, blend off, depth off | 3.5 ns | 3619 ns | 211 ns | 4052 ns | 6801 ns | 12.0 us | 69.1 us | 92.4 us |
| trivial, blend off, depth on | 3.5 ns | 3607 ns | 212 ns | 4494 ns | 6801 ns | 20.7 us | 69.0 us | 113.7 us |
| trivial, blend on, depth off | 3.5 ns | 3616 ns | 212 ns | 4080 ns | 6763 ns | 12.2 us | 69.1 us | 92.9 us |
| trivial, blend on, depth on | 3.5 ns | 3616 ns | 211 ns | 4272 ns | 6761 ns | 19.9 us | 69.0 us | 128.4 us |
| medium, blend off, depth off | 3.5 ns | 8695 ns | 211 ns | 12.7 us | 6762 ns | 23.0 us | 69.1 us | 95.8 us |
| medium, blend off, depth on | 3.5 ns | 8704 ns | 212 ns | 14.5 us | 6751 ns | 29.8 us | 69.0 us | 136.9 us |
| medium, blend on, depth off | 3.5 ns | 9109 ns | 210 ns | 12.2 us | 6766 ns | 26.0 us | 69.1 us | 97.1 us |
| medium, blend on, depth on | 3.5 ns | 9159 ns | 210 ns | 12.7 us | 6751 ns | 30.6 us | 69.1 us | 135.5 us |
| heavy, blend off, depth off | 3.5 ns | 171.3 us | 211 ns | 193.2 us | 6752 ns | 320.0 us | 69.1 us | 641.4 us |
| heavy, blend off, depth on | 3.5 ns | 171.3 us | 212 ns | 193.1 us | 6752 ns | 320.1 us | 69.1 us | 642.8 us |
| heavy, blend on, depth off | 3.5 ns | 171.2 us | 213 ns | 193.1 us | 6801 ns | 320.0 us | 69.0 us | 641.4 us |
| heavy, blend on, depth on | 3.5 ns | 170.8 us | 212 ns | 193.2 us | 6752 ns | 321.3 us | 69.1 us | 641.7 us |
| **median** | 3.5 ns | 8906 ns | 211 ns | 12.7 us | 6762 ns | 27.9 us | 69.1 us | 132.0 us |

Median over every draw case: 10.6 us.

## Compound: a dispatch with its pipeline (GPU ns per dispatch)

| pipeline | 1 groups of 64 | 64 groups of 64 | 1024 groups of 64 | 16384 groups of 64 |
|---|---|---|---|---|
| trivial | 188 ns | 224 ns | 1065 ns | 10.7 us |
| medium | 147 ns | 238 ns | 1022 ns | 11.2 us |
| heavy | 229 ns | 1391 ns | 20.8 us | 331.1 us |
| **median** | 188 ns | 238 ns | 1065 ns | 11.2 us |

Median over every dispatch case: 1044 ns.

## Pairs, merges and reorders

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| pair copy+copy | copy 64B; copy 64B (one call, two regions) |  | 23 ns (N=4096) | 23 ns..23 ns | 128 ns | 23 ns | 84 ns |
| pair barrier+copy | copy 256KiB; barrier transfer->transfer |  | 2293 ns (N=4096) | 2273 ns..2320 ns | 3104 ns | 2283 ns | 525 ns |
| pair clear+draw | pass(load) + draw | trivial | 3532 ns (N=4096) | 3532 ns..3614 ns | 5120 ns | 3532 ns | 966 ns |
| pair barrier+copy | copy 4KiB; barrier transfer->transfer |  | 1083 ns (N=4096) | 1079 ns..1086 ns | 224 ns | 1091 ns | 351 ns |
| pair barrier+barrier | copy 256KiB; one barrier with both (merged) |  | 2281 ns (N=4096) | 2269 ns..2320 ns | 3056 ns | 2268 ns | 603 ns |
| pair copy+copy | copy 4MiB; copy 4MiB (two calls, disjoint) |  | 39.9 us (N=4096) | 39.9 us..40.1 us | 42.5 us | 39.9 us | 451 ns |
| reorder copies | copy A 4KiB; barrier; copy B 4KiB; barrier |  | 1169 ns (N=4096) | 1169 ns..1172 ns | 352 ns | 1170 ns | 618 ns |
| pair dispatch+barrier | dispatch 1 groups of 64; barrier compute->compute | medium | 864 ns (N=4096) | 862 ns..867 ns | 2048 ns | 861 ns | 808 ns |
| pair clear+draw | pass(load op clear), no draw | trivial | 460 ns (N=4096) | 460 ns..509 ns | 1024 ns | 459 ns | 1059 ns |
| pair copy+copy | copy 256KiB; copy 256KiB (one call, two regions) |  | 2102 ns (N=4096) | 2099 ns..2111 ns | 4080 ns | 2101 ns | 441 ns |
| pair copy+copy | copy 4KiB; copy 4KiB (two calls, disjoint) |  | 173 ns (N=4096) | 173 ns..173 ns | 352 ns | 173 ns | 97 ns |
| reorder copies | copy A 4MiB; copy B 4MiB; barrier |  | 41.3 us (N=4096) | 41.3 us..41.4 us | 42.5 us | 41.3 us | 768 ns |
| reorder copies | copy A 256KiB; copy B 256KiB; barrier |  | 3301 ns (N=4096) | 3287 ns..3321 ns | 4576 ns | 3255 ns | 767 ns |
| pair copy+copy | copy 256KiB; copy 256KiB (two calls, disjoint) |  | 2101 ns (N=4096) | 2098 ns..2104 ns | 4544 ns | 2100 ns | 448 ns |
| pair dispatch+barrier | dispatch 16 groups of 64; barrier compute->compute | medium | 868 ns (N=4096) | 867 ns..873 ns | 2048 ns | 865 ns | 773 ns |
| pair barrier+barrier | copy 64B; barrier t->t; barrier color->fragment (two calls) |  | 948 ns (N=4096) | 947 ns..948 ns | 128 ns | 955 ns | 527 ns |
| pair barrier+barrier | copy 64B; one barrier with both (merged) |  | 948 ns (N=4096) | 947 ns..948 ns | 128 ns | 955 ns | 411 ns |
| reorder copies | copy A 4KiB; copy B 4KiB; barrier |  | 1172 ns (N=4096) | 1164 ns..1179 ns | 320 ns | 1177 ns | 428 ns |
| reorder copies | copy A 4MiB; barrier; copy B 4MiB; barrier |  | 41.3 us (N=4096) | 41.3 us..41.4 us | 42.6 us | 41.3 us | 979 ns |
| pair barrier+barrier | copy 256KiB; barrier t->t; barrier color->fragment (two calls) |  | 2295 ns (N=4096) | 2284 ns..2328 ns | 3328 ns | 2284 ns | 717 ns |
| pair clear+draw | pass(dontcare) + draw | trivial | 3532 ns (N=4096) | 3532 ns..3537 ns | 5120 ns | 3532 ns | 972 ns |
| pair barrier+barrier | copy 4KiB; one barrier with both (merged) |  | 1078 ns (N=4096) | 1073 ns..1084 ns | 224 ns | 1087 ns | 409 ns |
| pair clear+draw | pass(load op clear) + draw | trivial | 4017 ns (N=4096) | 4016 ns..4022 ns | 5120 ns | 4016 ns | 1155 ns |
| reorder copies | copy A 64B; copy B 64B; barrier |  | 954 ns (N=4096) | 954 ns..956 ns | 128 ns | 960 ns | 428 ns |
| pair clear+draw | clear-image + barriers + pass(load) + draw | trivial | 6246 ns (N=4096) | 6234 ns..6250 ns | 7168 ns | 6246 ns | 2090 ns |
| pair copy+copy | copy 4MiB; copy 4MiB (one call, two regions) |  | 39.9 us (N=4096) | 39.9 us..40.0 us | 42.4 us | 39.9 us | 443 ns |
| pair dispatch+barrier | dispatch 64 groups of 64; barrier compute->compute | medium | 927 ns (N=4096) | 926 ns..929 ns | 2048 ns | 926 ns | 770 ns |
| pair clear+draw | pass(load) + vkCmdClearAttachments + draw | trivial | 4041 ns (N=4096) | 4041 ns..4046 ns | 5120 ns | 4041 ns | 1238 ns |
| pair barrier+barrier | copy 4MiB; barrier t->t; barrier color->fragment (two calls) |  | 21.4 us (N=4096) | 21.4 us..21.5 us | 22.7 us | 21.4 us | 719 ns |
| pair copy+copy | copy 64B; copy 64B (two calls, disjoint) |  | 23 ns (N=4096) | 23 ns..23 ns | 128 ns | 23 ns | 98 ns |
| pair dispatch+barrier | dispatch 1024 groups of 64; barrier compute->compute | medium | 1658 ns (N=4096) | 1657 ns..1659 ns | 3008 ns | 1657 ns | 770 ns |
| pair barrier+barrier | idle: barrier t->t; barrier color->fragment (two calls) |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 355 ns |
| pair barrier+copy | copy 64B; barrier transfer->transfer |  | 948 ns (N=4096) | 947 ns..948 ns | 128 ns | 955 ns | 347 ns |
| reorder copies | copy A 256KiB; barrier; copy B 256KiB; barrier |  | 3285 ns (N=4096) | 3278 ns..3293 ns | 4208 ns | 3241 ns | 951 ns |
| pair barrier+copy | copy 4MiB; barrier transfer->transfer |  | 21.4 us (N=4096) | 21.4 us..21.4 us | 22.6 us | 21.4 us | 529 ns |
| pair barrier+barrier | copy 4MiB; one barrier with both (merged) |  | 21.4 us (N=4096) | 21.3 us..21.5 us | 22.6 us | 21.4 us | 600 ns |
| pair barrier+barrier | idle: one barrier with both (merged) |  | 0.0 ns (N=4096) | -0.0 ns..0.0 ns | 0.0 ns | 0.0 ns | 232 ns |
| reorder copies | copy A 64B; barrier; copy B 64B; barrier |  | 947 ns (N=4096) | 946 ns..949 ns | 128 ns | 948 ns | 620 ns |
| pair barrier+barrier | copy 4KiB; barrier t->t; barrier color->fragment (two calls) |  | 1078 ns (N=4096) | 1072 ns..1083 ns | 224 ns | 1085 ns | 533 ns |
| pair copy+copy | copy 4KiB; copy 4KiB (one call, two regions) |  | 173 ns (N=4096) | 173 ns..173 ns | 352 ns | 173 ns | 84 ns |

## CPU time (no GPU timestamps)

| call | variant | n | median | p5..p95 |
|---|---|---|---|---|
| vkQueueSubmit | 1 command buffers empty | 1 | 2054 ns | 2017 ns..2195 ns |
| vkQueueSubmit | 2 command buffers empty | 2 | 2103 ns | 2067 ns..2201 ns |
| vkQueueSubmit | 4 command buffers empty | 4 | 2206 ns | 2185 ns..2392 ns |
| vkQueueSubmit | 8 command buffers empty | 8 | 2434 ns | 2385 ns..2665 ns |
| vkQueueSubmit | 16 command buffers empty | 16 | 2872 ns | 2844 ns..3429 ns |
| vkQueueSubmit | 32 command buffers empty | 32 | 3713 ns | 3661 ns..4751 ns |
| vkQueueSubmit | 64 command buffers empty | 64 | 5518 ns | 5384 ns..5861 ns |
| vkQueueSubmit | 1 command buffers fill64 | 1 | 2053 ns | 2024 ns..2384 ns |
| vkQueueSubmit | 2 command buffers fill64 | 2 | 2103 ns | 2074 ns..2315 ns |
| vkQueueSubmit | 4 command buffers fill64 | 4 | 2231 ns | 2201 ns..2534 ns |
| vkQueueSubmit | 8 command buffers fill64 | 8 | 2413 ns | 2394 ns..2599 ns |
| vkQueueSubmit | 16 command buffers fill64 | 16 | 2901 ns | 2826 ns..3719 ns |
| vkQueueSubmit | 32 command buffers fill64 | 32 | 3719 ns | 3640 ns..4008 ns |
| vkQueueSubmit | 64 command buffers fill64 | 64 | 5474 ns | 5357 ns..5933 ns |
| vkQueueSubmit2 | 1 command buffers empty | 1 | 2104 ns | 2007 ns..2358 ns |
| vkQueueSubmit2 | 2 command buffers empty | 2 | 2150 ns | 2064 ns..2413 ns |
| vkQueueSubmit2 | 4 command buffers empty | 4 | 2206 ns | 2179 ns..2329 ns |
| vkQueueSubmit2 | 8 command buffers empty | 8 | 2414 ns | 2384 ns..2601 ns |
| vkQueueSubmit2 | 16 command buffers empty | 16 | 2812 ns | 2787 ns..2998 ns |
| vkQueueSubmit2 | 32 command buffers empty | 32 | 3653 ns | 3587 ns..4261 ns |
| vkQueueSubmit2 | 64 command buffers empty | 64 | 5480 ns | 5165 ns..5701 ns |
| vkQueueSubmit2 | 1 command buffers fill64 | 1 | 2073 ns | 1999 ns..2475 ns |
| vkQueueSubmit2 | 2 command buffers fill64 | 2 | 2121 ns | 2057 ns..2273 ns |
| vkQueueSubmit2 | 4 command buffers fill64 | 4 | 2202 ns | 2175 ns..2462 ns |
| vkQueueSubmit2 | 8 command buffers fill64 | 8 | 2414 ns | 2384 ns..2548 ns |
| vkQueueSubmit2 | 16 command buffers fill64 | 16 | 2817 ns | 2765 ns..2980 ns |
| vkQueueSubmit2 | 32 command buffers fill64 | 32 | 3691 ns | 3600 ns..3854 ns |
| vkQueueSubmit2 | 64 command buffers fill64 | 64 | 5235 ns | 5189 ns..5656 ns |
| vkQueueSubmit2 | 1 command buffer empty, timeline signal | 1 | 2016 ns | 1990 ns..2157 ns |
| vkWaitForFences | signaled fence | 1 | 78 ns | 76 ns..80 ns |
| vkGetFenceStatus | signaled fence | 1 | 29 ns | 29 ns..29 ns |
| vkResetFences | unsignaled fence | 1 | 6.7 ns | 6.7 ns..6.7 ns |
| vkGetSemaphoreCounterValue | timeline | 1 | 31 ns | 30 ns..33 ns |
| vkWaitSemaphores | value reached | 1 | 42 ns | 42 ns..43 ns |
| vkSignalSemaphore | host signal | 1 | 5032 ns | 5007 ns..5121 ns |
| vkWaitForFences | submit+wait round trip | 1 | 28.0 us | 27.4 us..29.3 us |
| vkWaitSemaphores | submit+wait round trip | 1 | 27.8 us | 27.7 us..28.1 us |
| vkQueueWaitIdle | submit+wait round trip | 1 | 28.1 us | 27.6 us..32.7 us |
