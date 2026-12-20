
## Sync

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdPipelineBarrier2 | image 1024 rgba8 color-attachment<->shader-read, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 196 ns |
| vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->transfer-src, sync1 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 237 ns |
| vkCmdPipelineBarrier | image 1024 rgba8 undefined->color-attachment (discard), sync1 |  | 44.9 us (N=4096) | 44.9 us..44.9 us | 41.2 us | 44.9 us | 1373 ns |
| vkCmdPipelineBarrier2 | memory transfer->fragment, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 257 ns |
| vkCmdSetEvent2/vkCmdWaitEvents2 | reset, transfer->transfer, sync2 |  | 825 ns (N=4096) | 823 ns..828 ns | 688 ns | 828 ns | 111 ns |
| vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait, transfer->transfer, sync2 |  | 1079 ns (N=4096) | 1077 ns..1081 ns | 736 ns | 1079 ns | 581 ns |
| vkCmdPipelineBarrier2 | 8 buffer barriers 256B transfer->transfer in one call, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 496 ns |
| vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->general, sync1 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 238 ns |
| vkCmdPipelineBarrier2 | 1 buffer barriers 256B transfer->transfer in one call, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 254 ns |
| vkCmdPipelineBarrier | image 1024 d32 depth-attachment<->shader-read, sync1 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 239 ns |
| vkCmdPipelineBarrier2 | image 1024 rgba8 undefined->color-attachment (discard), sync2 |  | 44.9 us (N=4096) | 44.9 us..44.9 us | 41.3 us | 44.9 us | 1270 ns |
| vkCmdSetEvent/vkCmdWaitEvents | set, transfer->transfer, sync1 |  | 825 ns (N=4096) | 823 ns..828 ns | 688 ns | 827 ns | 92 ns |
| vkCmdPipelineBarrier2 | 1 image barriers 1024 rgba8 color-attachment<->shader-read in one call, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 188 ns |
| vkCmdSetEvent/vkCmdWaitEvents | reset, transfer->transfer, sync1 |  | 825 ns (N=4096) | 823 ns..827 ns | 672 ns | 828 ns | 93 ns |
| vkCmdPipelineBarrier | memory color-attachment->fragment, sync1 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 294 ns |
| vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->general, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 196 ns |
| vkCmdPipelineBarrier2 | 2 image barriers 1024 rgba8 color-attachment<->shader-read in one call, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 253 ns |
| vkCmdPipelineBarrier | buffer 256B transfer->transfer, sync1 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 296 ns |
| vkCmdPipelineBarrier2 | 4 image barriers 1024 rgba8 color-attachment<->shader-read in one call, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 384 ns |
| vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait+reset, transfer->transfer, sync2 |  | 1930 ns (N=4096) | 1928 ns..1933 ns | 3040 ns | 1934 ns | 773 ns |
| vkCmdPipelineBarrier | buffer 64MiB transfer->transfer, sync1 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 296 ns |
| vkCmdPipelineBarrier2 | 4 buffer barriers 256B transfer->transfer in one call, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 366 ns |
| vkCmdPipelineBarrier | memory all->all, sync1 |  | 1794 ns (N=4096) | 1793 ns..1796 ns | 1952 ns | 1798 ns | 491 ns |
| vkCmdPipelineBarrier2 | image 1024 d32 depth-attachment<->shader-read, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 196 ns |
| vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->transfer-src, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 197 ns |
| vkCmdPipelineBarrier2 | buffer 64MiB transfer->transfer, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 259 ns |
| vkCmdPipelineBarrier | execution only all->all, sync1 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 296 ns |
| vkCmdPipelineBarrier | memory compute->compute (same stage), sync1 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 293 ns |
| vkCmdPipelineBarrier2 | 16 buffer barriers 256B transfer->transfer in one call, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 755 ns |
| vkCmdPipelineBarrier2 | execution only all->all, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 260 ns |
| vkCmdPipelineBarrier2 | memory compute->indirect+vertex-input, sync2 |  | 1679 ns (N=4096) | 1678 ns..1680 ns | 1824 ns | 1678 ns | 365 ns |
| vkCmdPipelineBarrier2 | memory color-attachment->fragment, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 258 ns |
| vkCmdPipelineBarrier2 | 2 buffer barriers 256B transfer->transfer in one call, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 291 ns |
| vkCmdPipelineBarrier | buffer 64MiB transfer->compute, sync1 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 293 ns |
| vkCmdPipelineBarrier2 | memory transfer->transfer (same stage), sync2 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 259 ns |
| vkCmdPipelineBarrier | memory transfer->fragment, sync1 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 293 ns |
| vkCmdSetEvent/vkCmdWaitEvents | set+wait+reset, transfer->transfer, sync1 |  | 1869 ns (N=4096) | 1868 ns..1873 ns | 3072 ns | 1869 ns | 748 ns |
| vkCmdPipelineBarrier2 | buffer 256B transfer->transfer, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 259 ns |
| vkCmdPipelineBarrier2 | memory compute->compute (same stage), sync2 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 257 ns |
| vkCmdSetEvent/vkCmdWaitEvents | set+wait, transfer->transfer, sync1 |  | 1328 ns (N=4096) | 1325 ns..1330 ns | 736 ns | 1341 ns | 597 ns |
| vkCmdPipelineBarrier | memory transfer->transfer (same stage), sync1 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 295 ns |
| vkCmdPipelineBarrier2 | buffer 64MiB transfer->compute, sync2 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 257 ns |
| vkCmdPipelineBarrier | image 1024 rgba8 color-attachment<->shader-read, sync1 |  | -0.0 ns (N=4096) | -0.0 ns..0.0 ns | -64 ns | - | 241 ns |
| vkCmdSetEvent2/vkCmdWaitEvents2 | set, transfer->transfer, sync2 |  | 825 ns (N=4096) | 823 ns..828 ns | 672 ns | 828 ns | 114 ns |
| vkCmdPipelineBarrier2 | memory all->all, sync2 |  | 1794 ns (N=4096) | 1793 ns..1796 ns | 1952 ns | 1796 ns | 448 ns |
| vkCmdPipelineBarrier | memory compute->indirect+vertex-input, sync1 |  | 1679 ns (N=4096) | 1678 ns..1680 ns | 1824 ns | 1679 ns | 414 ns |

## Copies

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdCopyBufferToImage | buffer->image rgba8 1024x1024 (4MiB), src host-visible |  | 630.8 us (N=256) | 630.7 us..630.8 us | 686.5 us | 630.8 us | 822 ns |
| vkCmdCopyBuffer | buffer->buffer 16KiB, src host-visible |  | 372 ns (N=4096) | 372 ns..372 ns | 2560 ns | 372 ns | 125 ns |
| vkCmdCopyBuffer | buffer->buffer 4MiB, src host-visible |  | 630.8 us (N=256) | 630.8 us..630.8 us | 682.8 us | 630.8 us | 1020 ns |
| vkCmdCopyBuffer | buffer->buffer 64B, src device-local |  | 10 ns (N=4096) | 10 ns..10 ns | -96 ns | 11 ns | 124 ns |
| vkCmdCopyBuffer | buffer->buffer 64B, src host-visible |  | 11 ns (N=4096) | 11 ns..11 ns | -32 ns | 11 ns | 124 ns |
| vkCmdCopyBuffer | buffer->buffer 4MiB, src device-local |  | 98.0 us (N=1024) | 97.9 us..98.0 us | 99.4 us | 98.0 us | 917 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 256x256 (256KiB), src host-visible |  | 5955 ns (N=4096) | 5954 ns..5956 ns | 41.2 us | 5944 ns | 353 ns |
| vkCmdCopyBuffer | buffer->buffer 256KiB, src host-visible |  | 3528 ns (N=4096) | 3527 ns..3529 ns | 44.3 us | 3509 ns | 446 ns |
| vkCmdCopyBuffer | buffer->buffer 16KiB, src device-local |  | 371 ns (N=4096) | 371 ns..371 ns | 256 ns | 372 ns | 123 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 4096x4096 (64MiB), src device-local |  | 1.67 ms (N=64) | 1.67 ms..1.67 ms | 1.67 ms | 1.67 ms | 1009 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 16x16 (1KiB), src device-local |  | 29 ns (N=4096) | 29 ns..29 ns | -96 ns | 29 ns | 264 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 16x16 (1KiB), src host-visible |  | 29 ns (N=4096) | 29 ns..29 ns | 160 ns | 29 ns | 265 ns |
| vkCmdCopyBuffer | buffer->buffer 256KiB, src device-local |  | 3521 ns (N=4096) | 3520 ns..3522 ns | 4736 ns | 3519 ns | 446 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 1024x1024 (4MiB), src device-local |  | 108.1 us (N=1024) | 108.0 us..108.1 us | 107.7 us | 108.1 us | 718 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 4096x4096 (64MiB), src host-visible |  | 10.09 ms (N=16) | 10.09 ms..10.09 ms | 10.09 ms | 10.09 ms | 1482 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 64x64 (16KiB), src device-local |  | 371 ns (N=4096) | 371 ns..371 ns | 256 ns | 372 ns | 263 ns |
| vkCmdCopyBuffer | buffer->buffer 64MiB, src host-visible |  | 10.09 ms (N=16) | 10.09 ms..10.09 ms | 10.10 ms | 10.09 ms | 1744 ns |
| vkCmdCopyBuffer | buffer->buffer 1KiB, src host-visible |  | 26 ns (N=4096) | 26 ns..26 ns | 128 ns | 27 ns | 124 ns |
| vkCmdCopyBuffer | buffer->buffer 1KiB, src device-local |  | 26 ns (N=4096) | 26 ns..26 ns | -96 ns | 27 ns | 124 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 4x4 (64B), src host-visible |  | 23 ns (N=4096) | 23 ns..23 ns | -32 ns | 24 ns | 256 ns |
| vkCmdCopyBuffer | buffer->buffer 64MiB, src device-local |  | 1.57 ms (N=64) | 1.57 ms..1.57 ms | 1.57 ms | 1.57 ms | 1218 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 256x256 (256KiB), src device-local |  | 5944 ns (N=4096) | 5943 ns..5946 ns | 5856 ns | 5945 ns | 356 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 64x64 (16KiB), src host-visible |  | 372 ns (N=4096) | 372 ns..372 ns | 2560 ns | 372 ns | 263 ns |
| vkCmdCopyBufferToImage | buffer->image rgba8 4x4 (64B), src device-local |  | 23 ns (N=4096) | 23 ns..23 ns | -96 ns | 24 ns | 255 ns |

## Clears and blits

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdClearColorImage | color rgba16f 1024x1024 |  | 90.2 us (N=1024) | 90.1 us..90.2 us | 85.9 us | 90.1 us | 939 ns |
| vkCmdClearColorImage | color rgba8 256x256 |  | 797 ns (N=4096) | 796 ns..797 ns | 1744 ns | 796 ns | 504 ns |
| vkCmdBlitImage | rgba8 1024->512 (scaled), nearest |  | 61.5 us (N=4096) | 61.5 us..61.5 us | 62.7 us | 61.5 us | 1229 ns |
| vkCmdBlitImage | rgba32f 1024->512 (scaled), linear |  | 240.0 us (N=1024) | 240.0 us..240.0 us | 241.1 us | 240.0 us | 1618 ns |
| vkCmdBlitImage | rgba8 1024->512 (scaled), linear |  | 61.5 us (N=4096) | 61.5 us..61.5 us | 62.7 us | 61.5 us | 1286 ns |
| vkCmdClearColorImage | color rgba8 4096x4096 |  | 719.1 us (N=256) | 718.7 us..719.7 us | 714.3 us | 719.2 us | 1463 ns |
| vkCmdBlitImage | rgba8->rgba16f 1024->1024 (format conversion), linear |  | 151.7 us (N=1024) | 151.7 us..151.7 us | 152.9 us | 151.7 us | 1376 ns |
| vkCmdClearColorImage | color rgba8 1024x1024 |  | 45.0 us (N=4096) | 44.9 us..45.0 us | 40.6 us | 45.0 us | 763 ns |
| vkCmdClearAttachments | depth d32, full 1024x1024, in pass |  | 44.9 us (N=4096) | 44.9 us..45.0 us | 41.0 us | 45.0 us | 463 ns |
| vkCmdClearDepthStencilImage | depth d32 1024x1024 |  | 44.9 us (N=4096) | 44.9 us..44.9 us | 44.0 us | 44.9 us | 872 ns |
| vkCmdClearAttachments | color rgba8, full 1024x1024, in pass |  | 44.9 us (N=4096) | 44.9 us..44.9 us | 38.9 us | 44.9 us | 331 ns |
| vkCmdClearColorImage | color rgba32f 1024x1024 |  | 179.7 us (N=1024) | 179.6 us..179.7 us | 175.4 us | 179.7 us | 1029 ns |
| vkCmdBlitImage | rgba32f 1024->1024 (unscaled), linear |  | 397.5 us (N=256) | 397.4 us..397.6 us | 398.3 us | 397.4 us | 2126 ns |
| vkCmdBlitImage | rgba16f 1024->1024 (unscaled), linear |  | 196.8 us (N=1024) | 196.8 us..196.8 us | 197.8 us | 196.8 us | 1619 ns |
| vkCmdBlitImage | rgba16f 1024->512 (scaled), linear |  | 121.5 us (N=1024) | 121.5 us..121.5 us | 122.7 us | 121.5 us | 1432 ns |
| vkCmdClearAttachments | color rgba8, 64x64 rect, in pass |  | 51 ns (N=4096) | 50 ns..52 ns | 0.0 ns | 52 ns | 175 ns |
| vkCmdBlitImage | rgba8 1024->1024 (unscaled), linear |  | 102.8 us (N=1024) | 102.8 us..102.9 us | 104.0 us | 102.8 us | 1509 ns |

## Binds and dynamic state (alone, and with a 3-vertex draw in one pixel)

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdBindDescriptorSets | 3 set(s), alternate two groups | trivial | 90 ns (N=4096) | 90 ns..90 ns | 0.0 ns | 92 ns | 53 ns |
| vkCmdBindDescriptorSets | compute, 1 set, alternate, +dispatch(1) | trivial | 180 ns (N=4096) | 178 ns..182 ns | 1024 ns | 201 ns | 300 ns |
| vkCmdBindDescriptorSets | 4 set(s), alternate two groups, +draw(3, 1px) | trivial | 149 ns (N=4096) | 148 ns..149 ns | 0.0 ns | 148 ns | 104 ns |
| vkCmdSetDepthCompareOp | alternate values, +draw(3, 1px) | trivial dynamic | 6.5 ns (N=4096) | 6.0 ns..6.6 ns | 0.0 ns | 7.3 ns | 72 ns |
| vkCmdSetColorWriteMaskEXT | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.2 ns..0.2 ns | 0.0 ns | 0.0 ns | 20 ns |
| vkCmdBindDescriptorSets | 2 set(s), alternate two groups, +draw(3, 1px) | trivial | 90 ns (N=4096) | 89 ns..90 ns | 0.0 ns | 91 ns | 82 ns |
| vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) | trivial | 6.0 ns (N=4096) | 5.5 ns..6.0 ns | 0.0 ns | 6.7 ns | 35 ns |
| vkCmdPushConstants | 16 B | trivial | 25 ns (N=4096) | 25 ns..26 ns | 0.0 ns | 26 ns | 57 ns |
| vkCmdSetDepthBias | alternate values, +draw(3, 1px) | trivial dynamic | 9.5 ns (N=4096) | 9.0 ns..10 ns | 0.0 ns | 10 ns | 54 ns |
| vkCmdBindDescriptorSets | 3 set(s), alternate two groups, +draw(3, 1px) | trivial | 119 ns (N=4096) | 118 ns..119 ns | 0.0 ns | 119 ns | 88 ns |
| vkCmdBindVertexBuffers | 1 binding, alternate buffers, +draw(3, 1px) | trivial | 18 ns (N=4096) | 18 ns..19 ns | 0.0 ns | 19 ns | 59 ns |
| vkCmdSetDepthTestEnable | alternate values | trivial dynamic | 1.2 ns (N=4096) | 1.0 ns..1.5 ns | 0.0 ns | 1.7 ns | 40 ns |
| vkCmdSetDepthWriteEnable | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.2 ns..0.2 ns | 0.0 ns | 0.0 ns | 17 ns |
| vkCmdPushConstants | 4 B | trivial | 25 ns (N=4096) | 24 ns..25 ns | 0.0 ns | 26 ns | 59 ns |
| vkCmdSetScissor | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.5 ns..0.0 ns | 0.0 ns | 0.0 ns | 24 ns |
| vkCmdSetColorBlendEnableEXT | alternate values | trivial dynamic | 0.6 ns (N=4096) | -0.2 ns..0.8 ns | 0.0 ns | 0.8 ns | 36 ns |
| vkCmdBindVertexBuffers | 1 binding, alternate buffers | trivial | 11 ns (N=4096) | 11 ns..12 ns | 0.0 ns | 12 ns | 21 ns |
| vkCmdBindDescriptorSets | 4 set(s), alternate two groups | trivial | 120 ns (N=4096) | 119 ns..120 ns | 0.0 ns | 118 ns | 63 ns |
| vkCmdBindPipeline | graphics, switch state depth off<->on, +draw(3, 1px) | trivial | 215 ns (N=4096) | 215 ns..216 ns | 0.0 ns | 216 ns | 367 ns |
| vkCmdSetFrontFace | alternate values | trivial dynamic | 0.0 ns (N=4096) | 0.0 ns..0.2 ns | 0.0 ns | 0.0 ns | 17 ns |
| vkCmdSetDepthCompareOp | alternate values | trivial dynamic | 1.2 ns (N=4096) | 1.0 ns..1.5 ns | 0.0 ns | 1.7 ns | 39 ns |
| vkCmdPushConstants | 64 B | trivial | 36 ns (N=4096) | 36 ns..36 ns | 0.0 ns | 37 ns | 55 ns |
| vkCmdPushConstants | 128 B | trivial | 50 ns (N=4096) | 50 ns..50 ns | 0.0 ns | 51 ns | 57 ns |
| vkCmdBindPipeline | compute, switch trivial<->medium, +dispatch(1) | trivial|medium | 180 ns (N=4096) | 177 ns..181 ns | 1024 ns | 200 ns | 348 ns |
| vkCmdSetDepthTestEnable | alternate values, +draw(3, 1px) | trivial dynamic | 7.5 ns (N=4096) | 7.2 ns..7.8 ns | 0.0 ns | 8.3 ns | 76 ns |
| vkCmdBindPipeline | graphics, switch state blend off<->on | trivial | 188 ns (N=4096) | 187 ns..188 ns | 0.0 ns | 189 ns | 308 ns |
| vkCmdBindDescriptorSets | 1 set(s), alternate two groups | trivial | 31 ns (N=4096) | 30 ns..31 ns | 0.0 ns | 33 ns | 29 ns |
| vkCmdBindPipeline | graphics, switch state depth off<->on | trivial | 186 ns (N=4096) | 185 ns..186 ns | 0.0 ns | 187 ns | 312 ns |
| vkCmdSetBlendConstants | alternate values | trivial dynamic | -0.2 ns (N=4096) | -0.6 ns..0.0 ns | 0.0 ns | -0.3 ns | 19 ns |
| vkCmdBindPipeline | graphics, same pipeline again, +draw(3, 1px) | trivial | 6.0 ns (N=4096) | 5.5 ns..6.0 ns | 0.0 ns | 6.7 ns | 70 ns |
| vkCmdBindPipeline | compute, same pipeline again, +dispatch(1) | trivial | 178 ns (N=4096) | 174 ns..179 ns | 1024 ns | 198 ns | 340 ns |
| vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate, +draw(3, 1px) | trivial | 29 ns (N=4096) | 28 ns..29 ns | 0.0 ns | 31 ns | 66 ns |
| vkCmdPushConstants | 128 B, +draw(3, 1px) | trivial | 79 ns (N=4096) | 79 ns..80 ns | 0.0 ns | 80 ns | 85 ns |
| vkCmdSetViewport | alternate values | trivial dynamic | 5.0 ns (N=4096) | 4.4 ns..5.8 ns | 0.0 ns | - | 111 ns |
| vkCmdBindPipeline | graphics, same pipeline again | trivial | 0.0 ns (N=4096) | -0.2 ns..0.2 ns | 0.0 ns | 0.0 ns | 34 ns |
| vkCmdSetCullMode | alternate values | trivial dynamic | 0.0 ns (N=4096) | -0.2 ns..0.2 ns | 0.0 ns | 0.0 ns | 18 ns |
| vkCmdDispatch | 1 group, alone (the +dispatch baseline) | trivial | 176 ns (N=4096) | 173 ns..180 ns | 1024 ns | 197 ns | 245 ns |
| vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets | trivial | 26 ns (N=4096) | 26 ns..27 ns | 0.0 ns | 28 ns | 34 ns |
| vkCmdBindIndexBuffer | uint32, alternate offsets, +draw(3, 1px) | trivial | 8.2 ns (N=4096) | 7.9 ns..9.2 ns | 0.0 ns | 9.0 ns | 50 ns |
| vkCmdSetStencilReference | alternate values, +draw(3, 1px) | trivial dynamic | 7.2 ns (N=4096) | 6.5 ns..7.5 ns | 0.0 ns | 8.0 ns | 68 ns |
| vkCmdBindPipeline | compute, switch trivial<->medium | trivial|medium | 0.0 ns (N=4096) | -0.2 ns..0.2 ns | 0.0 ns | 0.0 ns | 61 ns |
| vkCmdSetColorBlendEnableEXT | alternate values, +draw(3, 1px) | trivial dynamic | 8.4 ns (N=4096) | 8.0 ns..8.5 ns | 0.0 ns | 9.2 ns | 75 ns |
| vkCmdSetColorWriteMaskEXT | alternate values, +draw(3, 1px) | trivial dynamic | 8.5 ns (N=4096) | 8.2 ns..8.9 ns | 0.0 ns | 9.3 ns | 65 ns |
| vkCmdBindPipeline | graphics, switch state blend off<->on, +draw(3, 1px) | trivial | 217 ns (N=4096) | 217 ns..218 ns | 0.0 ns | 218 ns | 358 ns |
| vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets, +draw(3, 1px) | trivial | 25 ns (N=4096) | 25 ns..27 ns | 0.0 ns | 27 ns | 127 ns |
| vkCmdSetDepthWriteEnable | alternate values, +draw(3, 1px) | trivial dynamic | 6.8 ns (N=4096) | 6.5 ns..7.2 ns | 0.0 ns | 7.7 ns | 49 ns |
| vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets | trivial | 25 ns (N=4096) | 23 ns..26 ns | 0.0 ns | 27 ns | 90 ns |
| vkCmdBindIndexBuffer | uint32, alternate offsets | trivial | 0.2 ns (N=4096) | -0.2 ns..0.6 ns | 0.0 ns | 0.3 ns | 19 ns |
| vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate | trivial | 26 ns (N=4096) | 26 ns..27 ns | 0.0 ns | 28 ns | 35 ns |
| vkCmdPushConstants | 64 B, +draw(3, 1px) | trivial | 68 ns (N=4096) | 67 ns..68 ns | 0.0 ns | 69 ns | 87 ns |
| vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) | trivial dynamic | 6.0 ns (N=4096) | 5.5 ns..6.0 ns | 0.0 ns | 6.8 ns | 35 ns |
| vkCmdBindDescriptorSets | 1 set(s), alternate two groups, +draw(3, 1px) | trivial | 60 ns (N=4096) | 59 ns..60 ns | 0.0 ns | 61 ns | 70 ns |
| vkCmdSetBlendConstants | alternate values, +draw(3, 1px) | trivial dynamic | 8.0 ns (N=4096) | 7.5 ns..8.5 ns | 0.0 ns | 8.7 ns | 49 ns |
| vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets, +draw(3, 1px) | trivial | 29 ns (N=4096) | 28 ns..29 ns | 0.0 ns | 31 ns | 69 ns |
| vkCmdSetDepthBias | alternate values | trivial dynamic | 0.8 ns (N=4096) | 0.5 ns..1.0 ns | 0.0 ns | 1.0 ns | 21 ns |
| vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets, +draw(3, 1px) | trivial | 26 ns (N=4096) | 26 ns..27 ns | 0.0 ns | 28 ns | 61 ns |
| vkCmdSetStencilReference | alternate values | trivial dynamic | 0.8 ns (N=4096) | -0.1 ns..1.0 ns | 0.0 ns | 0.3 ns | 34 ns |
| vkCmdPushConstants | 16 B, +draw(3, 1px) | trivial | 56 ns (N=4096) | 56 ns..56 ns | 0.0 ns | 57 ns | 87 ns |
| vkCmdSetScissor | alternate values, +draw(3, 1px) | trivial dynamic | 7.5 ns (N=4096) | 7.2 ns..7.8 ns | 0.0 ns | 8.3 ns | 58 ns |
| vkCmdBindDescriptorSets | compute, 1 set, alternate | trivial | 0.0 ns (N=4096) | -0.2 ns..0.2 ns | 0.0 ns | 0.0 ns | 49 ns |
| vkCmdSetViewport | alternate values, +draw(3, 1px) | trivial dynamic | 12 ns (N=4096) | 12 ns..13 ns | 0.0 ns | 16 ns | 143 ns |
| vkCmdBindPipeline | compute, same pipeline again | trivial | 0.0 ns (N=4096) | -0.2 ns..0.2 ns | 16 ns | 0.0 ns | 59 ns |
| vkCmdBindPipeline | graphics, switch shaders trivial<->medium, +draw(3, 1px) | trivial|medium | 227 ns (N=4096) | 227 ns..228 ns | 0.0 ns | 228 ns | 347 ns |
| vkCmdBindPipeline | graphics, switch shaders trivial<->medium | trivial|medium | 196 ns (N=4096) | 196 ns..197 ns | 0.0 ns | 197 ns | 302 ns |
| vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets | trivial | 24 ns (N=4096) | 24 ns..24 ns | 0.0 ns | 25 ns | 27 ns |
| vkCmdSetCullMode | alternate values, +draw(3, 1px) | trivial dynamic | 6.2 ns (N=4096) | 6.1 ns..6.8 ns | 0.0 ns | 7.0 ns | 53 ns |
| vkCmdSetFrontFace | alternate values, +draw(3, 1px) | trivial dynamic | 6.5 ns (N=4096) | 6.0 ns..6.5 ns | 0.0 ns | 7.3 ns | 47 ns |
| vkCmdBindDescriptorSets | 2 set(s), alternate two groups | trivial | 60 ns (N=4096) | 59 ns..61 ns | 0.0 ns | 62 ns | 44 ns |

## Rendering begin and end

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, dontcare/store, render pass object |  | 62 ns (N=4096) | 62 ns..63 ns | 992 ns | 62 ns | 1209 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, clear/dontcare |  | 183.1 us (N=1024) | 183.1 us..183.2 us | 188.3 us | 183.2 us | 2952 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, clear/dontcare |  | 136.5 us (N=1024) | 136.5 us..136.6 us | 140.0 us | 136.5 us | 2816 ns |
| vkCmdBeginRendering+End | only depth d32 1024, load/store |  | 50 ns (N=4096) | 50 ns..50 ns | 2400 ns | 50 ns | 977 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, clear/dontcare, render pass object |  | 183.1 us (N=1024) | 183.1 us..183.2 us | 188.4 us | 183.2 us | 2450 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, dontcare/store, render pass object |  | 48 ns (N=4096) | 48 ns..48 ns | 1072 ns | 48 ns | 780 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, load/store |  | 48 ns (N=4096) | 48 ns..48 ns | 928 ns | 48 ns | 993 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, dontcare/dontcare |  | 5878 ns (N=4096) | 5877 ns..5879 ns | 6928 ns | 5877 ns | 1586 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, clear/dontcare |  | 44.9 us (N=4096) | 44.9 us..44.9 us | 43.7 us | 44.9 us | 1655 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, load/store, render pass object |  | 52 ns (N=4096) | 51 ns..52 ns | 1072 ns | 51 ns | 781 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, load/dontcare |  | 12.8 us (N=4096) | 12.8 us..12.8 us | 13.7 us | 12.8 us | 1968 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, clear/store, render pass object |  | 179.8 us (N=1024) | 179.7 us..179.8 us | 175.5 us | 179.8 us | 2728 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, load/store |  | 63 ns (N=4096) | 63 ns..63 ns | 1088 ns | 63 ns | 1503 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, dontcare/store |  | 49 ns (N=4096) | 49 ns..49 ns | 1040 ns | 48 ns | 998 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, load/dontcare, render pass object |  | 12.4 us (N=4096) | 12.2 us..12.5 us | 13.1 us | 12.5 us | 1621 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, load/store |  | 58 ns (N=4096) | 58 ns..58 ns | 992 ns | 57 ns | 1345 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, clear/store |  | 179.8 us (N=1024) | 179.7 us..179.8 us | 175.5 us | 179.8 us | 3152 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, load/store, render pass object |  | 66 ns (N=4096) | 65 ns..67 ns | 1040 ns | 65 ns | 1209 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, load/dontcare, render pass object |  | 3127 ns (N=4096) | 3125 ns..3142 ns | 3984 ns | 3152 ns | 1051 ns |
| vkCmdBeginRenderPass+End | 4 color rgba8 1024, dontcare/dontcare, render pass object |  | 12.1 us (N=4096) | 12.1 us..12.1 us | 12.8 us | 12.2 us | 1620 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, dontcare/store |  | 58 ns (N=4096) | 58 ns..58 ns | 1056 ns | 58 ns | 1333 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, load/store |  | 53 ns (N=4096) | 53 ns..53 ns | 1168 ns | 53 ns | 1179 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, load/dontcare |  | 6135 ns (N=4096) | 6132 ns..6136 ns | 6912 ns | 6133 ns | 1586 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, load/store |  | 54 ns (N=4096) | 54 ns..54 ns | 2416 ns | 54 ns | 1193 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, load/dontcare |  | 2949 ns (N=4096) | 2948 ns..2949 ns | 3904 ns | 2948 ns | 1318 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, clear/store |  | 134.8 us (N=1024) | 134.7 us..134.9 us | 130.4 us | 134.8 us | 2897 ns |
| vkCmdBeginRendering+End | only depth d32 1024, clear/store |  | 44.9 us (N=4096) | 44.9 us..45.0 us | 44.2 us | 44.9 us | 1739 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, clear/store |  | 45.0 us (N=4096) | 45.0 us..45.0 us | 40.7 us | 45.0 us | 1684 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, dontcare/store |  | 63 ns (N=4096) | 63 ns..64 ns | 912 ns | 64 ns | 1501 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, load/dontcare |  | 9433 ns (N=4096) | 9406 ns..9434 ns | 10.2 us | 9445 ns | 1777 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, clear/dontcare, render pass object |  | 44.9 us (N=4096) | 44.9 us..44.9 us | 43.8 us | 44.9 us | 1433 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, clear/dontcare |  | 90.2 us (N=1024) | 90.2 us..90.3 us | 91.9 us | 90.2 us | 2294 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth, clear/store, +draw(3, half the target) | trivial | 112.6 us (N=1024) | 112.6 us..112.6 us | 112.6 us | 112.6 us | 2399 ns |
| vkCmdBeginRendering+End | 4 color rgba8 1024, dontcare/dontcare |  | 12.2 us (N=4096) | 12.1 us..12.2 us | 12.8 us | 12.2 us | 1963 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, dontcare/store |  | 54 ns (N=4096) | 53 ns..54 ns | 1040 ns | 54 ns | 1177 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, dontcare/dontcare, render pass object |  | 3199 ns (N=4096) | 3199 ns..3200 ns | 4128 ns | 3198 ns | 1051 ns |
| vkCmdBeginRendering+End | 3 color rgba8 1024, dontcare/dontcare |  | 9391 ns (N=4096) | 9235 ns..9392 ns | 9904 ns | 9479 ns | 1777 ns |
| vkCmdBeginRendering+End | 2 color rgba8 1024, clear/store |  | 89.9 us (N=1024) | 89.8 us..89.9 us | 85.5 us | 89.9 us | 2434 ns |
| vkCmdBeginRendering+End | 1 color rgba8 1024, dontcare/dontcare |  | 2940 ns (N=4096) | 2939 ns..2940 ns | 4032 ns | 2939 ns | 1318 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, clear/store |  | 90.0 us (N=1024) | 90.0 us..90.0 us | 88.1 us | 90.0 us | 2576 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth, dontcare/store, +draw(3, half the target) | trivial | 22.7 us (N=4096) | 22.7 us..22.7 us | 24.6 us | 22.7 us | 1702 ns |
| vkCmdBeginRenderPass+End | 1 color rgba8 1024, clear/store, render pass object |  | 45.0 us (N=4096) | 45.0 us..45.0 us | 40.6 us | 45.0 us | 1399 ns |
| vkCmdBeginRendering+End | 1 color rgba8 + depth, load/store, +draw(3, half the target) | trivial | 22.7 us (N=4096) | 22.7 us..22.7 us | 24.6 us | 22.7 us | 1692 ns |

## Other draws and dispatches

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| vkCmdDrawIndirect | drawCount 16, 3 vertices each, 1px | trivial, blend off, depth off | 150 ns (N=4096) | 150 ns..150 ns | 0.0 ns | 151 ns | 48 ns |
| vkCmdDrawIndirect | drawCount 16, 3 vertices each, half the target | trivial, blend off, depth off | 362.1 us (N=256) | 362.0 us..362.1 us | 361.5 us | 362.1 us | 164 ns |
| vkCmdDrawIndirect | drawCount 64, 3 vertices each, half the target | trivial, blend off, depth off | 1.45 ms (N=64) | 1.45 ms..1.45 ms | 1.45 ms | 1.45 ms | 205 ns |
| vkCmdDrawIndexed | 3 vertices, 1px | trivial, blend off, depth off | 7.0 ns (N=4096) | 6.8 ns..7.5 ns | 0.0 ns | 8.0 ns | 32 ns |
| vkCmdDrawIndexedIndirect | drawCount 16, 3 vertices each, 1px | trivial, blend off, depth off | 187 ns (N=4096) | 186 ns..188 ns | 0.0 ns | 188 ns | 50 ns |
| vkCmdDrawIndexedIndirect | drawCount 4, 3 vertices each, 1px | trivial, blend off, depth off | 55 ns (N=4096) | 54 ns..55 ns | 0.0 ns | 56 ns | 50 ns |
| vkCmdDrawIndirect | drawCount 4, 3 vertices each, 1px | trivial, blend off, depth off | 46 ns (N=4096) | 45 ns..46 ns | 0.0 ns | 47 ns | 48 ns |
| vkCmdDrawIndexedIndirect | drawCount 16, 3 vertices each, half the target | trivial, blend off, depth off | 362.1 us (N=256) | 362.0 us..362.1 us | 361.5 us | 362.1 us | 166 ns |
| vkCmdDispatchIndirect | 64 groups of 64 | trivial | 350 ns (N=4096) | 343 ns..357 ns | 1024 ns | 354 ns | 298 ns |
| vkCmdDrawIndirect | drawCount 1, 3 vertices each, 1px | trivial, blend off, depth off | 29 ns (N=4096) | 28 ns..31 ns | 0.0 ns | 33 ns | 48 ns |
| vkCmdDrawIndexedIndirect | drawCount 64, 3 vertices each, half the target | trivial, blend off, depth off | 1.45 ms (N=64) | 1.45 ms..1.45 ms | 1.45 ms | 1.45 ms | 217 ns |
| vkCmdDrawIndexed | 98304 vertices, half the target | trivial, blend off, depth off | 65.6 us (N=4096) | 65.3 us..65.8 us | 59.4 us | 65.6 us | 80 ns |
| vkCmdDrawIndirect | drawCount 1, 3 vertices each, half the target | trivial, blend off, depth off | 22.7 us (N=4096) | 22.6 us..22.7 us | 21.5 us | 22.7 us | 95 ns |
| vkCmdDrawIndexedIndirect | drawCount 1, 3 vertices each, half the target | trivial, blend off, depth off | 22.7 us (N=4096) | 22.6 us..22.7 us | 21.5 us | 22.7 us | 114 ns |
| vkCmdDrawIndexedIndirect | drawCount 64, 3 vertices each, 1px | trivial, blend off, depth off | 724 ns (N=4096) | 723 ns..724 ns | 0.0 ns | 724 ns | 67 ns |
| vkCmdDrawIndexedIndirect | drawCount 4, 3 vertices each, half the target | trivial, blend off, depth off | 90.5 us (N=1024) | 90.5 us..90.6 us | 90.1 us | 90.5 us | 106 ns |
| vkCmdDrawIndirect | drawCount 64, 3 vertices each, 1px | trivial, blend off, depth off | 568 ns (N=4096) | 568 ns..569 ns | 0.0 ns | 569 ns | 64 ns |
| vkCmdDrawIndexedIndirect | drawCount 1, 3 vertices each, 1px | trivial, blend off, depth off | 29 ns (N=4096) | 28 ns..30 ns | 0.0 ns | 32 ns | 50 ns |
| vkCmdDrawIndirect | drawCount 4, 3 vertices each, half the target | trivial, blend off, depth off | 90.5 us (N=1024) | 90.5 us..90.6 us | 89.1 us | 90.5 us | 132 ns |

## Compound: a draw with the pipeline it runs (GPU ns per draw, at the largest N)

| pipeline | 3 vertices, 1px (vertex-bound) | 3 vertices, half the 1024x1024 target | 3072 vertices, 1px (vertex-bound) | 3072 vertices, half the 1024x1024 target | 98304 vertices, 1px (vertex-bound) | 98304 vertices, half the 1024x1024 target | 1048575 vertices, 1px (vertex-bound) | 1048575 vertices, half the 1024x1024 target |
|---|---|---|---|---|---|---|---|---|
| trivial, blend off, depth off | 6.0 ns | 22.6 us | 1078 ns | 29.1 us | 34.9 us | 55.8 us | 331.5 us | 331.6 us |
| trivial, blend off, depth on | 6.0 ns | 50.2 us | 1077 ns | 57.5 us | 35.3 us | 108.0 us | 331.5 us | 331.6 us |
| trivial, blend on, depth off | 6.0 ns | 22.7 us | 1083 ns | 28.5 us | 34.9 us | 46.4 us | 331.6 us | 331.7 us |
| trivial, blend on, depth on | 6.0 ns | 45.4 us | 1077 ns | 53.9 us | 34.9 us | 106.0 us | 331.6 us | 331.7 us |
| medium, blend off, depth off | 6.0 ns | 53.2 us | 1077 ns | 124.2 us | 35.1 us | 143.8 us | 331.5 us | 372.6 us |
| medium, blend off, depth on | 6.0 ns | 76.9 us | 1083 ns | 158.5 us | 34.9 us | 206.0 us | 331.5 us | 392.1 us |
| medium, blend on, depth off | 6.0 ns | 48.6 us | 1082 ns | 87.2 us | 34.9 us | 136.1 us | 335.7 us | 378.2 us |
| medium, blend on, depth on | 6.0 ns | 70.6 us | 1090 ns | 146.9 us | 34.9 us | 183.7 us | 333.4 us | 392.7 us |
| heavy, blend off, depth off | 6.0 ns | 625.9 us | 1078 ns | 746.7 us | 34.9 us | 1.34 ms | 331.5 us | 2.81 ms |
| heavy, blend off, depth on | 6.0 ns | 629.5 us | 1085 ns | 747.6 us | 34.9 us | 1.34 ms | 331.5 us | 2.84 ms |
| heavy, blend on, depth off | 6.0 ns | 625.8 us | 1084 ns | 742.7 us | 35.1 us | 1.34 ms | 331.5 us | 2.81 ms |
| heavy, blend on, depth on | 6.0 ns | 626.0 us | 1078 ns | 744.8 us | 34.9 us | 1.34 ms | 331.5 us | 2.84 ms |
| **median** | 6.0 ns | 61.9 us | 1080 ns | 135.6 us | 34.9 us | 163.7 us | 331.5 us | 385.2 us |

Median over every draw case: 64.1 us.

## Compound: a dispatch with its pipeline (GPU ns per dispatch)

| pipeline | 1 groups of 64 | 64 groups of 64 | 1024 groups of 64 | 16384 groups of 64 |
|---|---|---|---|---|
| trivial | 177 ns | 307 ns | 2865 ns | 46.5 us |
| medium | 176 ns | 278 ns | 2827 ns | 46.5 us |
| heavy | 199 ns | 4312 ns | 68.9 us | 1.11 ms |
| **median** | 177 ns | 307 ns | 2865 ns | 46.5 us |

Median over every dispatch case: 2846 ns.

## Pairs, merges and reorders

| command | variant | pipeline | GPU/cmd (N max) | p5..p95 | GPU at N=1 | slope | CPU record |
|---|---|---|---|---|---|---|---|
| pair copy+copy | copy 64B; copy 64B (one call, two regions) |  | 21 ns (N=4096) | 21 ns..21 ns | -96 ns | 22 ns | 173 ns |
| pair barrier+copy | copy 256KiB; barrier transfer->transfer |  | 4373 ns (N=4096) | 4369 ns..4380 ns | 4784 ns | 4367 ns | 800 ns |
| pair clear+draw | pass(load) + draw | trivial | 22.7 us (N=4096) | 22.7 us..22.7 us | 24.6 us | 22.7 us | 1687 ns |
| pair barrier+copy | copy 4KiB; barrier transfer->transfer |  | 718 ns (N=4096) | 716 ns..720 ns | 32 ns | 741 ns | 310 ns |
| pair barrier+barrier | copy 256KiB; one barrier with both (merged) |  | 4365 ns (N=4096) | 4336 ns..4379 ns | 4848 ns | 4359 ns | 940 ns |
| pair copy+copy | copy 4MiB; copy 4MiB (two calls, disjoint) |  | 195.9 us (N=1024) | 195.9 us..195.9 us | 197.5 us | 195.9 us | 1414 ns |
| reorder copies | copy A 4KiB; barrier; copy B 4KiB; barrier |  | 865 ns (N=4096) | 864 ns..866 ns | 128 ns | 884 ns | 528 ns |
| pair dispatch+barrier | dispatch 1 groups of 64; barrier compute->compute | medium | 1017 ns (N=4096) | 1010 ns..1030 ns | 1024 ns | 1015 ns | 784 ns |
| pair clear+draw | pass(load op clear), no draw | trivial | 45.0 us (N=4096) | 45.0 us..45.0 us | 41.0 us | 45.1 us | 1884 ns |
| pair copy+copy | copy 256KiB; copy 256KiB (one call, two regions) |  | 12.1 us (N=4096) | 12.1 us..12.1 us | 13.6 us | 12.1 us | 890 ns |
| pair copy+copy | copy 4KiB; copy 4KiB (two calls, disjoint) |  | 186 ns (N=4096) | 186 ns..186 ns | 64 ns | 187 ns | 191 ns |
| reorder copies | copy A 4MiB; copy B 4MiB; barrier |  | 196.7 us (N=1024) | 196.7 us..196.8 us | 197.4 us | 196.7 us | 1908 ns |
| reorder copies | copy A 256KiB; copy B 256KiB; barrier |  | 7983 ns (N=4096) | 7977 ns..7988 ns | 8736 ns | 7975 ns | 1242 ns |
| pair copy+copy | copy 256KiB; copy 256KiB (two calls, disjoint) |  | 12.1 us (N=4096) | 12.1 us..12.1 us | 13.5 us | 12.1 us | 883 ns |
| pair dispatch+barrier | dispatch 16 groups of 64; barrier compute->compute | medium | 1090 ns (N=4096) | 1046 ns..1108 ns | 1024 ns | 1089 ns | 783 ns |
| pair barrier+barrier | copy 64B; barrier t->t; barrier color->fragment (two calls) |  | 688 ns (N=4096) | 686 ns..689 ns | -64 ns | 716 ns | 436 ns |
| pair barrier+barrier | copy 64B; one barrier with both (merged) |  | 688 ns (N=4096) | 687 ns..690 ns | -64 ns | 717 ns | 412 ns |
| reorder copies | copy A 4KiB; copy B 4KiB; barrier |  | 866 ns (N=4096) | 865 ns..868 ns | 128 ns | 885 ns | 413 ns |
| reorder copies | copy A 4MiB; barrier; copy B 4MiB; barrier |  | 196.8 us (N=1024) | 196.7 us..196.8 us | 197.6 us | 196.8 us | 2092 ns |
| pair barrier+barrier | copy 256KiB; barrier t->t; barrier color->fragment (two calls) |  | 4357 ns (N=4096) | 4333 ns..4371 ns | 4912 ns | 4354 ns | 963 ns |
| pair clear+draw | pass(dontcare) + draw | trivial | 22.7 us (N=4096) | 22.7 us..22.7 us | 24.6 us | 22.7 us | 1695 ns |
| pair barrier+barrier | copy 4KiB; one barrier with both (merged) |  | 718 ns (N=4096) | 717 ns..719 ns | 32 ns | 742 ns | 411 ns |
| pair clear+draw | pass(load op clear) + draw | trivial | 67.6 us (N=4096) | 67.6 us..67.6 us | 68.6 us | 67.6 us | 1987 ns |
| reorder copies | copy A 64B; copy B 64B; barrier |  | 848 ns (N=4096) | 846 ns..849 ns | -48 ns | 874 ns | 413 ns |
| pair clear+draw | clear-image + barriers + pass(load) + draw | trivial | 67.7 us (N=4096) | 67.7 us..67.7 us | 73.7 us | 67.7 us | 2999 ns |
| pair copy+copy | copy 4MiB; copy 4MiB (one call, two regions) |  | 195.9 us (N=1024) | 195.9 us..195.9 us | 197.3 us | 195.9 us | 1380 ns |
| pair dispatch+barrier | dispatch 64 groups of 64; barrier compute->compute | medium | 1216 ns (N=4096) | 1203 ns..1236 ns | 1056 ns | 1214 ns | 793 ns |
| pair clear+draw | pass(load) + vkCmdClearAttachments + draw | trivial | 67.6 us (N=4096) | 67.6 us..67.6 us | 68.6 us | 67.6 us | 2054 ns |
| pair barrier+barrier | copy 4MiB; barrier t->t; barrier color->fragment (two calls) |  | 98.8 us (N=1024) | 98.8 us..98.9 us | 99.6 us | 98.8 us | 1275 ns |
| pair copy+copy | copy 64B; copy 64B (two calls, disjoint) |  | 21 ns (N=4096) | 21 ns..21 ns | -96 ns | 22 ns | 191 ns |
| pair dispatch+barrier | dispatch 1024 groups of 64; barrier compute->compute | medium | 3674 ns (N=4096) | 3669 ns..3676 ns | 4096 ns | 3654 ns | 1043 ns |
| pair barrier+barrier | idle: barrier t->t; barrier color->fragment (two calls) |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 522 ns |
| pair barrier+copy | copy 64B; barrier transfer->transfer |  | 689 ns (N=4096) | 687 ns..690 ns | -64 ns | 717 ns | 310 ns |
| reorder copies | copy A 256KiB; barrier; copy B 256KiB; barrier |  | 7988 ns (N=4096) | 7984 ns..7993 ns | 8672 ns | 7987 ns | 1414 ns |
| pair barrier+copy | copy 4MiB; barrier transfer->transfer |  | 98.9 us (N=1024) | 98.8 us..98.9 us | 99.5 us | 98.8 us | 1275 ns |
| pair barrier+barrier | copy 4MiB; one barrier with both (merged) |  | 98.9 us (N=1024) | 98.8 us..98.9 us | 99.6 us | 98.9 us | 1280 ns |
| pair barrier+barrier | idle: one barrier with both (merged) |  | -0.0 ns (N=4096) | -0.0 ns..-0.0 ns | -64 ns | - | 359 ns |
| reorder copies | copy A 64B; barrier; copy B 64B; barrier |  | 848 ns (N=4096) | 847 ns..849 ns | -64 ns | 873 ns | 528 ns |
| pair barrier+barrier | copy 4KiB; barrier t->t; barrier color->fragment (two calls) |  | 717 ns (N=4096) | 716 ns..719 ns | 32 ns | 741 ns | 436 ns |
| pair copy+copy | copy 4KiB; copy 4KiB (one call, two regions) |  | 185 ns (N=4096) | 185 ns..185 ns | 64 ns | 186 ns | 173 ns |

## CPU time (no GPU timestamps)

| call | variant | n | median | p5..p95 |
|---|---|---|---|---|
| vkQueueSubmit | 1 command buffers empty | 1 | 17.3 us | 16.7 us..18.7 us |
| vkQueueSubmit | 2 command buffers empty | 2 | 17.9 us | 17.0 us..18.6 us |
| vkQueueSubmit | 4 command buffers empty | 4 | 21.3 us | 19.8 us..26.5 us |
| vkQueueSubmit | 8 command buffers empty | 8 | 19.9 us | 19.2 us..21.7 us |
| vkQueueSubmit | 16 command buffers empty | 16 | 20.1 us | 19.3 us..21.9 us |
| vkQueueSubmit | 32 command buffers empty | 32 | 20.2 us | 19.6 us..23.5 us |
| vkQueueSubmit | 64 command buffers empty | 64 | 23.8 us | 22.9 us..33.1 us |
| vkQueueSubmit | 1 command buffers fill64 | 1 | 19.8 us | 17.0 us..25.9 us |
| vkQueueSubmit | 2 command buffers fill64 | 2 | 18.7 us | 15.1 us..24.3 us |
| vkQueueSubmit | 4 command buffers fill64 | 4 | 19.3 us | 16.6 us..26.1 us |
| vkQueueSubmit | 8 command buffers fill64 | 8 | 19.8 us | 19.3 us..21.1 us |
| vkQueueSubmit | 16 command buffers fill64 | 16 | 19.7 us | 19.5 us..20.3 us |
| vkQueueSubmit | 32 command buffers fill64 | 32 | 20.0 us | 19.7 us..20.9 us |
| vkQueueSubmit | 64 command buffers fill64 | 64 | 23.6 us | 22.7 us..24.7 us |
| vkQueueSubmit2 | 1 command buffers empty | 1 | 18.1 us | 16.7 us..27.3 us |
| vkQueueSubmit2 | 2 command buffers empty | 2 | 21.2 us | 17.0 us..28.2 us |
| vkQueueSubmit2 | 4 command buffers empty | 4 | 18.9 us | 15.7 us..26.6 us |
| vkQueueSubmit2 | 8 command buffers empty | 8 | 19.5 us | 18.3 us..20.7 us |
| vkQueueSubmit2 | 16 command buffers empty | 16 | 19.6 us | 19.3 us..20.4 us |
| vkQueueSubmit2 | 32 command buffers empty | 32 | 20.1 us | 19.6 us..21.0 us |
| vkQueueSubmit2 | 64 command buffers empty | 64 | 23.1 us | 22.6 us..24.1 us |
| vkQueueSubmit2 | 1 command buffers fill64 | 1 | 20.5 us | 16.5 us..27.6 us |
| vkQueueSubmit2 | 2 command buffers fill64 | 2 | 18.1 us | 13.8 us..26.2 us |
| vkQueueSubmit2 | 4 command buffers fill64 | 4 | 20.7 us | 16.6 us..26.1 us |
| vkQueueSubmit2 | 8 command buffers fill64 | 8 | 19.9 us | 19.4 us..20.4 us |
| vkQueueSubmit2 | 16 command buffers fill64 | 16 | 19.5 us | 19.3 us..20.6 us |
| vkQueueSubmit2 | 32 command buffers fill64 | 32 | 19.8 us | 19.6 us..20.4 us |
| vkQueueSubmit2 | 64 command buffers fill64 | 64 | 23.1 us | 22.5 us..27.9 us |
| vkQueueSubmit2 | 1 command buffer empty, timeline signal | 1 | 16.8 us | 14.1 us..25.5 us |
| vkWaitForFences | signaled fence | 1 | 2872 ns | 2863 ns..2889 ns |
| vkGetFenceStatus | signaled fence | 1 | 1403 ns | 1399 ns..1414 ns |
| vkResetFences | unsignaled fence | 1 | 13 ns | 12 ns..13 ns |
| vkGetSemaphoreCounterValue | timeline | 1 | 8.6 ns | 8.2 ns..8.8 ns |
| vkWaitSemaphores | value reached | 1 | 1490 ns | 1484 ns..1497 ns |
| vkSignalSemaphore | host signal | 1 | 6013 ns | 5992 ns..6454 ns |
| vkWaitForFences | submit+wait round trip | 1 | 29.8 us | 23.4 us..39.7 us |
| vkWaitSemaphores | submit+wait round trip | 1 | 21.0 us | 20.0 us..30.6 us |
| vkQueueWaitIdle | submit+wait round trip | 1 | 53.8 us | 43.2 us..58.5 us |
