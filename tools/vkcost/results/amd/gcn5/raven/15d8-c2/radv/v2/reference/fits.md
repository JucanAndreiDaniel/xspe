| metric | command | group | A | per category | points | worst residual |
|---|---|---|---|---|---|---|
| gpu | vkCmdClearColorImage | color | 530.4 ± 379 | bytes: 0.0246 ± 0.000608 | 5 | 7% |
| cpu_record | vkCmdClearColorImage | color | 2909 ± 242 | bytes: 7.329e-05 ± 1.45e-05 | 5 | 17% |
| gpu | vkCmdBindDescriptorSets | alone | 0 ± 0 | sets: 0 ± 0 | 4 | 0% |
| cpu_record | vkCmdBindDescriptorSets | alone | 13.9 ± 3.08 | sets: 9.518 ± 1.46 | 4 | 11% |
| gpu | vkCmdDraw | trivial, blend on, depth on | 42.34 ± 7.2 | vertices: 0.8396 ± 0.0658; pixels: 0.1252 ± 0.0138 | 8 | 25% |
| cpu_record | vkCmdDraw | trivial, blend on, depth on | 65.24 ± 11.3 | vertices: 0.0001416 ± 4.79e-05; pixels: 0.0001514 ± 5.08e-05 | 8 | 51% |
| gpu | vkCmdDraw | medium, blend off, depth on | 45.52 ± 18.1 | vertices: 0.8421 ± 0.156; pixels: 0.1476 ± 0.0408 | 8 | 56% |
| cpu_record | vkCmdDraw | medium, blend off, depth on | 61.3 ± 12.4 | vertices: 0.0001364 ± 5.48e-05; pixels: 0.000177 ± 6.23e-05 | 8 | 54% |
| gpu | vkCmdBindDescriptorSets | compute, 1 set, alternate, +dispatch(1) [trivial] | 34.8 ± 5.14 | | 1 | |
| cpu_record | vkCmdBindDescriptorSets | compute, 1 set, alternate, +dispatch(1) [trivial] | 92.47 ± 8.44 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image 1024 rgba8 color-attachment<->shader-read, sync2 | 3054 ± 141 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 1024 rgba8 color-attachment<->shader-read, sync2 | 1555 ± 42.6 | | 1 | |
| gpu | vkCmdBeginRenderPass+End | dontcare/store | -109.1 | color attachments: 673 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | dontcare/store | 181.6 | color attachments: 268.9 | 2 | 0% |
| gpu | vkCmdCopyBufferToImage | rgba8, src host-visible | 1896 ± 528 | bytes: 0.03078 ± 0.00965 | 6 | 50% |
| cpu_record | vkCmdCopyBufferToImage | rgba8, src host-visible | 2509 ± 119 | bytes: 7.206e-05 ± 1.11e-05 | 6 | 18% |
| gpu | vkCmdDrawIndirect | 1px | 46.3 ± 17.2 | draws: 73.39 ± 6.62 | 4 | 17% |
| cpu_record | vkCmdDrawIndirect | 1px | 64.37 ± 3.01 | draws: 0.8166 ± 0.136 | 4 | 8% |
| gpu | vkCmdDraw | trivial, blend off, depth on | 36.27 ± 11.8 | vertices: 0.8627 ± 0.125; pixels: 0.06977 ± 0.0156 | 8 | 45% |
| cpu_record | vkCmdDraw | trivial, blend off, depth on | 60.08 ± 11.1 | vertices: 0.0001396 ± 4.99e-05; pixels: 0.0001616 ± 5.36e-05 | 8 | 54% |
| gpu | vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->transfer-src, sync1 | 0.86 ± 0.774 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->transfer-src, sync1 | 151.6 ± 1.2 | | 1 | |
| gpu | vkCmdDraw | heavy, blend off, depth on | 36.37 ± 12 | vertices: 0.8545 ± 0.149; pixels: 3.676 ± 0.633 | 8 | 58% |
| cpu_record | vkCmdDraw | heavy, blend off, depth on | 59.31 ± 13.1 | vertices: 0.0002051 ± 7.71e-05; pixels: 0.00104 ± 0.000211 | 8 | 51% |
| gpu | vkCmdBeginRendering+End | clear/dontcare | 1057 ± 149 | color attachments: 1550 ± 76.8 | 4 | 5% |
| cpu_record | vkCmdBeginRendering+End | clear/dontcare | 663.2 ± 62.9 | color attachments: 647 ± 31 | 4 | 4% |
| gpu | vkCmdDispatch | heavy | 190.6 ± 4.68 | groups of 64: 186.2 ± 1.29 | 4 | 1% |
| cpu_record | vkCmdDispatch | heavy | 75.44 ± 22.2 | groups of 64: 0.008896 ± 0.00608 | 4 | 40% |
| gpu | vkCmdBeginRendering+End | only depth d32 1024, load/store | 275.4 ± 114 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | only depth d32 1024, load/store | 263.9 ± 2.39 | | 1 | |
| gpu | vkCmdCopyBuffer | src host-visible | 265.9 ± 59.4 | bytes: 0.03953 ± 0.00664 | 6 | 33% |
| cpu_record | vkCmdCopyBuffer | src host-visible | 106.1 ± 18.4 | bytes: 3.236e-06 ± 1.68e-06 | 6 | 47% |
| gpu | vkCmdPipelineBarrier | image 1024 rgba8 undefined->color-attachment (discard), sync1 | 1788 ± 110 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 1024 rgba8 undefined->color-attachment (discard), sync1 | 751.6 ± 20.5 | | 1 | |
| gpu | vkCmdDraw | heavy, blend on, depth off | 36.36 ± 12 | vertices: 0.8544 ± 0.149; pixels: 3.676 ± 0.633 | 8 | 58% |
| cpu_record | vkCmdDraw | heavy, blend on, depth off | 64.75 ± 13.8 | vertices: 0.0001967 ± 7.48e-05; pixels: 0.001052 ± 0.000209 | 8 | 50% |
| gpu | vkCmdBeginRenderPass+End | clear/dontcare | 1619 | color attachments: 1689 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | clear/dontcare | 869.7 | color attachments: 693.6 | 2 | 0% |
| gpu | vkCmdPipelineBarrier2 | memory transfer->fragment, sync2 | 1.31 ± 0.782 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory transfer->fragment, sync2 | 100.8 ± 24.4 | | 1 | |
| gpu | vkCmdSetEvent2/vkCmdWaitEvents2 | reset, transfer->transfer, sync2 | 408.2 ± 113 | | 1 | |
| cpu_record | vkCmdSetEvent2/vkCmdWaitEvents2 | reset, transfer->transfer, sync2 | 40.8 ± 3.75 | | 1 | |
| gpu | vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait, transfer->transfer, sync2 | 2433 ± 54.4 | | 1 | |
| cpu_record | vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait, transfer->transfer, sync2 | 238.3 ± 2.75 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | buffer barriers | 0.8287 ± 0.213 | buffer barriers: 0.09797 ± 0.0418 | 5 | 34% |
| cpu_record | vkCmdPipelineBarrier2 | buffer barriers | 71.62 ± 0.554 | buffer barriers: 21.15 ± 0.146 | 5 | 1% |
| gpu | vkCmdDraw | trivial, blend off, depth off | 38.24 ± 4.91 | vertices: 0.8191 ± 0.0474; pixels: 0.06333 ± 0.0056 | 8 | 23% |
| cpu_record | vkCmdDraw | trivial, blend off, depth off | 61.33 ± 11.4 | vertices: 0.0001405 ± 4.96e-05; pixels: 0.0001485 ± 5.19e-05 | 8 | 54% |
| gpu | pair copy+copy | one call, two regions | 385.6 ± 87.1 | bytes: 0.04651 ± 0.00763 | 4 | 20% |
| cpu_record | pair copy+copy | one call, two regions | 187.9 ± 96.8 | bytes: 0.0001851 ± 0.000133 | 4 | 67% |
| gpu | vkCmdBindDescriptorSets | +draw | 48.61 ± 3.48 | sets: -0.9081 ± 1.26 | 4 | 5% |
| cpu_record | vkCmdBindDescriptorSets | +draw | 97.7 ± 4.45 | sets: 5.877 ± 1.7 | 4 | 4% |
| gpu | vkCmdBeginRendering+End | load/store | 75.58 ± 51.9 | color attachments: 418.3 ± 29.6 | 4 | 8% |
| cpu_record | vkCmdBeginRendering+End | load/store | 148.6 ± 20.6 | color attachments: 150.2 ± 10.2 | 4 | 5% |
| gpu | vkCmdBeginRendering+End | dontcare/dontcare | 3.908 ± 18.3 | color attachments: 463.3 ± 10.9 | 4 | 3% |
| cpu_record | vkCmdBeginRendering+End | dontcare/dontcare | 148.1 ± 20.9 | color attachments: 150.2 ± 10.4 | 4 | 5% |
| gpu | vkCmdCopyBuffer | src device-local | 201.7 ± 103 | bytes: 0.01424 ± 0.00717 | 6 | 76% |
| cpu_record | vkCmdCopyBuffer | src device-local | 120.7 ± 40.6 | bytes: 1.423e-05 ± 9.18e-06 | 6 | 77% |
| gpu | vkCmdSetDepthCompareOp | alternate values, +draw(3, 1px) [trivial dynamic] | 262.3 ± 144 | | 1 | |
| cpu_record | vkCmdSetDepthCompareOp | alternate values, +draw(3, 1px) [trivial dynamic] | 117.6 ± 14.2 | | 1 | |
| gpu | vkCmdDraw | medium, blend on, depth on | 50.94 ± 18.8 | vertices: 0.8414 ± 0.146; pixels: 0.1486 ± 0.0381 | 8 | 53% |
| cpu_record | vkCmdDraw | medium, blend on, depth on | 59.67 ± 12.5 | vertices: 0.0001423 ± 5.69e-05; pixels: 0.0001821 ± 6.42e-05 | 8 | 56% |
| gpu | pair barrier+copy | copy 256KiB; barrier transfer->transfer | 1.486e+04 ± 66.3 | | 1 | |
| cpu_record | pair barrier+copy | copy 256KiB; barrier transfer->transfer | 759.7 ± 46.6 | | 1 | |
| gpu | vkCmdSetColorWriteMaskEXT | alternate values [trivial dynamic] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdSetColorWriteMaskEXT | alternate values [trivial dynamic] | 12.23 ± 2.01 | | 1 | |
| gpu | vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->general, sync1 | 0.98 ± 0.774 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->general, sync1 | 151.8 ± 1.05 | | 1 | |
| gpu | vkCmdDraw | trivial, blend on, depth off | 33.41 ± 6.09 | vertices: 0.7742 ± 0.0672; pixels: 0.1077 ± 0.0136 | 8 | 28% |
| cpu_record | vkCmdDraw | trivial, blend on, depth off | 59.13 ± 11.2 | vertices: 0.0001416 ± 5.09e-05; pixels: 0.0001619 ± 5.41e-05 | 8 | 55% |
| gpu | vkCmdDraw | medium, blend on, depth off | 78.69 ± 22.3 | vertices: 0.8339 ± 0.113; pixels: 0.1471 ± 0.0287 | 8 | 47% |
| cpu_record | vkCmdDraw | medium, blend on, depth off | 63.92 ± 12.8 | vertices: 0.0001385 ± 5.37e-05; pixels: 0.0001545 ± 5.79e-05 | 8 | 53% |
| gpu | vkCmdDraw | heavy, blend off, depth off | 43.92 ± 14.4 | vertices: 0.8535 ± 0.149; pixels: 3.675 ± 0.634 | 8 | 58% |
| cpu_record | vkCmdDraw | heavy, blend off, depth off | 58.85 ± 13.4 | vertices: 0.0002046 ± 7.85e-05; pixels: 0.001041 ± 0.000216 | 8 | 53% |
| gpu | vkCmdBeginRenderPass+End | load/store | 149.9 | color attachments: 536.1 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | load/store | 187.3 | color attachments: 265.7 | 2 | 0% |
| gpu | vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) [trivial] | 39.49 ± 53.1 | | 1 | |
| cpu_record | vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) [trivial] | 48.61 ± 3.76 | | 1 | |
| gpu | vkCmdPushConstants | alone | 0 ± 0 | bytes: 0 ± 0 | 4 | 0% |
| cpu_record | vkCmdPushConstants | alone | 16.78 ± 0.0769 | bytes: 0.03622 ± 0.00121 | 4 | 1% |
| gpu | vkCmdSetDepthBias | alternate values, +draw(3, 1px) [trivial dynamic] | 186.9 ± 28.1 | | 1 | |
| cpu_record | vkCmdSetDepthBias | alternate values, +draw(3, 1px) [trivial dynamic] | 97.7 ± 7.16 | | 1 | |
| gpu | vkCmdBlitImage | rgba8, nearest | 1.391e+05 ± 24.3 | | 1 | |
| cpu_record | vkCmdBlitImage | rgba8, nearest | 3743 ± 42 | | 1 | |
| gpu | vkCmdBeginRendering+End | load/dontcare | 448.6 ± 112 | color attachments: 287.4 ± 52.6 | 4 | 10% |
| cpu_record | vkCmdBeginRendering+End | load/dontcare | 179.8 ± 16.7 | color attachments: 141.9 ± 8.05 | 4 | 4% |
| gpu | vkCmdBindVertexBuffers | 1 binding, alternate buffers, +draw(3, 1px) [trivial] | 46.95 ± 14 | | 1 | |
| cpu_record | vkCmdBindVertexBuffers | 1 binding, alternate buffers, +draw(3, 1px) [trivial] | 90.11 ± 3.77 | | 1 | |
| gpu | vkCmdBeginRenderPass+End | clear/store | 1362 | color attachments: 1727 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | clear/store | 895.8 | color attachments: 681.9 | 2 | 0% |
| gpu | pair clear+draw | pass(load) + draw [trivial] | 2.959e+04 ± 22.9 | | 1 | |
| cpu_record | pair clear+draw | pass(load) + draw [trivial] | 1154 ± 35.9 | | 1 | |
| gpu | vkCmdPipelineBarrier | image 1024 d32 depth-attachment<->shader-read, sync1 | 0.7 ± 0.503 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 1024 d32 depth-attachment<->shader-read, sync1 | 170.6 ± 2.65 | | 1 | |
| gpu | vkCmdSetDepthTestEnable | alternate values [trivial dynamic] | 0 ± 0.0172 | | 1 | |
| cpu_record | vkCmdSetDepthTestEnable | alternate values [trivial dynamic] | 10.25 ± 0.653 | | 1 | |
| gpu | pair barrier+copy | copy 4KiB; barrier transfer->transfer | 2332 ± 120 | | 1 | |
| cpu_record | pair barrier+copy | copy 4KiB; barrier transfer->transfer | 643 ± 4.9 | | 1 | |
| gpu | pair barrier+barrier | copy 256KiB; one barrier with both (merged) | 1.498e+04 ± 32 | | 1 | |
| cpu_record | pair barrier+barrier | copy 256KiB; one barrier with both (merged) | 760.7 ± 80.3 | | 1 | |
| gpu | vkCmdDraw | heavy, blend on, depth on | 55.31 ± 17.9 | vertices: 0.8524 ± 0.149; pixels: 3.673 ± 0.633 | 8 | 58% |
| cpu_record | vkCmdDraw | heavy, blend on, depth on | 67.3 ± 14.7 | vertices: 0.0002001 ± 7.75e-05; pixels: 0.001037 ± 0.000211 | 8 | 47% |
| gpu | pair copy+copy | two calls, disjoint | 244.1 ± 143 | bytes: 0.04006 ± 0.0145 | 4 | 39% |
| cpu_record | pair copy+copy | two calls, disjoint | 219 ± 107 | bytes: 0.0001883 ± 0.000134 | 4 | 66% |
| gpu | vkCmdPipelineBarrier2 | image 1024 rgba8 undefined->color-attachment (discard), sync2 | 1715 ± 112 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 1024 rgba8 undefined->color-attachment (discard), sync2 | 739.7 ± 63.1 | | 1 | |
| gpu | vkCmdSetEvent/vkCmdWaitEvents | set, transfer->transfer, sync1 | 274.3 ± 120 | | 1 | |
| cpu_record | vkCmdSetEvent/vkCmdWaitEvents | set, transfer->transfer, sync1 | 49.3 ± 6.47 | | 1 | |
| gpu | vkCmdSetDepthWriteEnable | alternate values [trivial dynamic] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdSetDepthWriteEnable | alternate values [trivial dynamic] | 9.69 ± 1.24 | | 1 | |
| gpu | vkCmdDrawIndirect | half the target | -41.11 ± 115 | draws: 2.941e+04 ± 59.3 | 4 | 0% |
| cpu_record | vkCmdDrawIndirect | half the target | 167.1 ± 16.1 | draws: 6.113 ± 1.09 | 4 | 13% |
| gpu | vkCmdDispatch | trivial | 32.68 ± 12.2 | groups of 64: 4.207 ± 0.879 | 4 | 37% |
| cpu_record | vkCmdDispatch | trivial | 52.65 ± 13.9 | groups of 64: 0.005256 ± 0.00352 | 4 | 54% |
| gpu | vkCmdSetScissor | alternate values [trivial dynamic] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdSetScissor | alternate values [trivial dynamic] | 15.21 ± 1.81 | | 1 | |
| gpu | reorder copies | copy A 4KiB; barrier; copy B 4KiB; barrier | 4771 ± 127 | | 1 | |
| cpu_record | reorder copies | copy A 4KiB; barrier; copy B 4KiB; barrier | 1349 ± 10.4 | | 1 | |
| gpu | vkCmdSetColorBlendEnableEXT | alternate values [trivial dynamic] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdSetColorBlendEnableEXT | alternate values [trivial dynamic] | 10.86 ± 0.193 | | 1 | |
| gpu | vkCmdBlitImage | rgba32f, linear | 4.13e+05 | dst pixels: 0.5471 | 2 | 0% |
| cpu_record | vkCmdBlitImage | rgba32f, linear | 5174 | dst pixels: 0.0002086 | 2 | 0% |
| gpu | vkCmdDraw | medium, blend off, depth off | 36.39 ± 12.3 | vertices: 0.842 ± 0.13; pixels: 0.148 ± 0.0335 | 8 | 50% |
| cpu_record | vkCmdDraw | medium, blend off, depth off | 62.39 ± 11.5 | vertices: 0.0001382 ± 4.96e-05; pixels: 0.0001578 ± 5.36e-05 | 8 | 53% |
| gpu | vkCmdBindVertexBuffers | 1 binding, alternate buffers [trivial] | 0 ± 0.0086 | | 1 | |
| cpu_record | vkCmdBindVertexBuffers | 1 binding, alternate buffers [trivial] | 21.05 ± 1.4 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image barriers | 717.1 ± 189 | image barriers: 2275 ± 116 | 3 | 3% |
| cpu_record | vkCmdPipelineBarrier2 | image barriers | 609.6 ± 77.4 | image barriers: 932.8 ± 44.6 | 3 | 3% |
| gpu | pair dispatch+barrier | dispatch 1 groups of 64; barrier compute->compute [medium] | 1614 ± 6.51 | | 1 | |
| cpu_record | pair dispatch+barrier | dispatch 1 groups of 64; barrier compute->compute [medium] | 236.4 ± 5.71 | | 1 | |
| gpu | pair clear+draw | pass(load op clear), no draw [trivial] | 2805 ± 169 | | 1 | |
| cpu_record | pair clear+draw | pass(load op clear), no draw [trivial] | 1442 ± 18.5 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch state depth off<->on, +draw(3, 1px) [trivial] | 633.3 ± 106 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch state depth off<->on, +draw(3, 1px) [trivial] | 587.9 ± 6.84 | | 1 | |
| gpu | vkCmdSetEvent/vkCmdWaitEvents | reset, transfer->transfer, sync1 | 432 ± 114 | | 1 | |
| cpu_record | vkCmdSetEvent/vkCmdWaitEvents | reset, transfer->transfer, sync1 | 41.25 ± 1.83 | | 1 | |
| gpu | vkCmdBlitImage | rgba8, linear | 1.04e+05 | dst pixels: 0.1341 | 2 | 0% |
| cpu_record | vkCmdBlitImage | rgba8, linear | 3728 | dst pixels: -5.272e-05 | 2 | 0% |
| gpu | vkCmdBeginRendering+End | dontcare/store | 146.6 ± 21.8 | color attachments: 420.4 ± 11.9 | 4 | 3% |
| cpu_record | vkCmdBeginRendering+End | dontcare/store | 146.6 ± 11.2 | color attachments: 158.6 ± 5.57 | 4 | 3% |
| gpu | vkCmdBeginRenderPass+End | load/dontcare | 96.13 | color attachments: 557.3 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | load/dontcare | 172.1 | color attachments: 268.6 | 2 | 0% |
| gpu | vkCmdPipelineBarrier | memory color-attachment->fragment, sync1 | 0.78 ± 0.421 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory color-attachment->fragment, sync1 | 119.5 ± 5.44 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->general, sync2 | 1.15 ± 0.361 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->general, sync2 | 127 ± 5.79 | | 1 | |
| gpu | vkCmdDispatch | medium | 24.19 ± 6.3 | groups of 64: 4.871 ± 0.631 | 4 | 27% |
| cpu_record | vkCmdDispatch | medium | 54.49 ± 14 | groups of 64: 0.005154 ± 0.00346 | 4 | 53% |
| gpu | vkCmdCopyBufferToImage | rgba8, src device-local | 1896 ± 526 | bytes: 0.03091 ± 0.00964 | 6 | 50% |
| cpu_record | vkCmdCopyBufferToImage | rgba8, src device-local | 2506 ± 119 | bytes: 7.123e-05 ± 1.1e-05 | 6 | 18% |
| gpu | reorder copies | copy A 4MiB; copy B 4MiB; barrier | 4.875e+05 ± 233 | | 1 | |
| cpu_record | reorder copies | copy A 4MiB; copy B 4MiB; barrier | 2331 ± 379 | | 1 | |
| gpu | reorder copies | copy A 256KiB; copy B 256KiB; barrier | 2.165e+04 ± 115 | | 1 | |
| cpu_record | reorder copies | copy A 256KiB; copy B 256KiB; barrier | 1213 ± 29.4 | | 1 | |
| gpu | vkCmdSetFrontFace | alternate values [trivial dynamic] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdSetFrontFace | alternate values [trivial dynamic] | 8.99 ± 0.559 | | 1 | |
| gpu | vkCmdBeginRendering+End | clear/store | 1021 ± 136 | color attachments: 1561 ± 70.8 | 4 | 4% |
| cpu_record | vkCmdBeginRendering+End | clear/store | 669.8 ± 63.3 | color attachments: 643.4 ± 31.2 | 4 | 4% |
| gpu | vkCmdSetDepthCompareOp | alternate values [trivial dynamic] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdSetDepthCompareOp | alternate values [trivial dynamic] | 10.23 ± 1.43 | | 1 | |
| gpu | vkCmdDrawIndexed | 3 vertices, 1px [trivial, blend off, depth off] | 77.05 ± 52.5 | | 1 | |
| cpu_record | vkCmdDrawIndexed | 3 vertices, 1px [trivial, blend off, depth off] | 46.23 ± 7.51 | | 1 | |
| gpu | pair dispatch+barrier | dispatch 16 groups of 64; barrier compute->compute [medium] | 1771 ± 16.1 | | 1 | |
| cpu_record | pair dispatch+barrier | dispatch 16 groups of 64; barrier compute->compute [medium] | 236.5 ± 4.95 | | 1 | |
| gpu | pair barrier+barrier | copy 64B; barrier t->t; barrier color->fragment (two calls) | 2462 ± 7.32 | | 1 | |
| cpu_record | pair barrier+barrier | copy 64B; barrier t->t; barrier color->fragment (two calls) | 614.4 ± 3.37 | | 1 | |
| gpu | vkCmdDrawIndexedIndirect | 1px | 31.64 ± 4.33 | draws: 74.21 ± 1.79 | 4 | 4% |
| cpu_record | vkCmdDrawIndexedIndirect | 1px | 62.81 ± 6.74 | draws: 1.926 ± 0.419 | 4 | 16% |
| gpu | pair barrier+barrier | copy 64B; one barrier with both (merged) | 2475 ± 22 | | 1 | |
| cpu_record | pair barrier+barrier | copy 64B; one barrier with both (merged) | 533.5 ± 3.67 | | 1 | |
| gpu | vkCmdPipelineBarrier | buffer 256B transfer->transfer, sync1 | 1.33 ± 0.774 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | buffer 256B transfer->transfer, sync1 | 123.1 ± 5.95 | | 1 | |
| gpu | vkCmdBeginRenderPass+End | dontcare/dontcare | -53.94 | color attachments: 578.5 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | dontcare/dontcare | 174.8 | color attachments: 263.1 | 2 | 0% |
| gpu | vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait+reset, transfer->transfer, sync2 | 2582 ± 6.04 | | 1 | |
| cpu_record | vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait+reset, transfer->transfer, sync2 | 276.9 ± 2.57 | | 1 | |
| gpu | reorder copies | copy A 4KiB; copy B 4KiB; barrier | 2738 ± 67.4 | | 1 | |
| cpu_record | reorder copies | copy A 4KiB; copy B 4KiB; barrier | 1108 ± 6.81 | | 1 | |
| gpu | vkCmdPipelineBarrier | buffer 64MiB transfer->transfer, sync1 | 0.78 ± 0.0774 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | buffer 64MiB transfer->transfer, sync1 | 122.6 ± 3.32 | | 1 | |
| gpu | vkCmdBindPipeline | compute, switch trivial<->medium, +dispatch(1) [trivial|medium] | 224.1 ± 61.3 | | 1 | |
| cpu_record | vkCmdBindPipeline | compute, switch trivial<->medium, +dispatch(1) [trivial|medium] | 105.6 ± 17.8 | | 1 | |
| gpu | vkCmdBlitImage | rgba8->rgba16f, linear | 3.925e+05 ± 344 | | 1 | |
| cpu_record | vkCmdBlitImage | rgba8->rgba16f, linear | 5042 ± 234 | | 1 | |
| gpu | vkCmdSetDepthTestEnable | alternate values, +draw(3, 1px) [trivial dynamic] | 294.4 ± 212 | | 1 | |
| cpu_record | vkCmdSetDepthTestEnable | alternate values, +draw(3, 1px) [trivial dynamic] | 118.2 ± 15.7 | | 1 | |
| gpu | vkCmdDrawIndexedIndirect | half the target | -26.63 ± 99.1 | draws: 2.941e+04 ± 51.2 | 4 | 0% |
| cpu_record | vkCmdDrawIndexedIndirect | half the target | 168.6 ± 8.89 | draws: 6.914 ± 0.626 | 4 | 6% |
| gpu | vkCmdBindPipeline | graphics, switch state blend off<->on [trivial] | 0 ± 0.0086 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch state blend off<->on [trivial] | 158.5 ± 2.73 | | 1 | |
| gpu | reorder copies | copy A 4MiB; barrier; copy B 4MiB; barrier | 4.846e+05 ± 448 | | 1 | |
| cpu_record | reorder copies | copy A 4MiB; barrier; copy B 4MiB; barrier | 2827 ± 74.1 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory all->all, sync1 | 0.76 ± 0.825 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory all->all, sync1 | 145.6 ± 8.16 | | 1 | |
| gpu | vkCmdDispatchIndirect | 64 groups of 64 [trivial] | 337.6 ± 80 | | 1 | |
| cpu_record | vkCmdDispatchIndirect | 64 groups of 64 [trivial] | 61.15 ± 8.92 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch state depth off<->on [trivial] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch state depth off<->on [trivial] | 157.8 ± 1.8 | | 1 | |
| gpu | vkCmdSetBlendConstants | alternate values [trivial dynamic] | 0 ± 0.0172 | | 1 | |
| cpu_record | vkCmdSetBlendConstants | alternate values [trivial dynamic] | 14.31 ± 1.45 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image 1024 d32 depth-attachment<->shader-read, sync2 | 1.09 ± 0.486 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 1024 d32 depth-attachment<->shader-read, sync2 | 144.6 ± 2.68 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, same pipeline again, +draw(3, 1px) [trivial] | 402.2 ± 241 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, same pipeline again, +draw(3, 1px) [trivial] | 174.5 ± 26.5 | | 1 | |
| gpu | vkCmdClearAttachments | depth, in pass | 9989 ± 62.4 | | 1 | |
| cpu_record | vkCmdClearAttachments | depth, in pass | 1224 ± 3.32 | | 1 | |
| gpu | vkCmdBindPipeline | compute, same pipeline again, +dispatch(1) [trivial] | 60 ± 36.8 | | 1 | |
| cpu_record | vkCmdBindPipeline | compute, same pipeline again, +dispatch(1) [trivial] | 66.79 ± 5.63 | | 1 | |
| gpu | pair barrier+barrier | copy 256KiB; barrier t->t; barrier color->fragment (two calls) | 1.502e+04 ± 54.9 | | 1 | |
| cpu_record | pair barrier+barrier | copy 256KiB; barrier t->t; barrier color->fragment (two calls) | 778.7 ± 36.1 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->transfer-src, sync2 | 0.78 ± 0.271 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->transfer-src, sync2 | 126.4 ± 1.09 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | buffer 64MiB transfer->transfer, sync2 | 0.94 ± 0.279 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | buffer 64MiB transfer->transfer, sync2 | 97.82 ± 1.25 | | 1 | |
| gpu | vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate, +draw(3, 1px) [trivial] | 53.69 ± 50.4 | | 1 | |
| cpu_record | vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate, +draw(3, 1px) [trivial] | 86.05 ± 0.916 | | 1 | |
| gpu | vkCmdPipelineBarrier | execution only all->all, sync1 | 0.23 ± 0.0817 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | execution only all->all, sync1 | 118.8 ± 5.15 | | 1 | |
| gpu | vkCmdPushConstants | +draw | 91.14 ± 48.9 | bytes: -0.342 ± 0.452 | 3 | 57% |
| cpu_record | vkCmdPushConstants | +draw | 110.8 ± 2.1 | bytes: 0.07072 ± 0.026 | 3 | 1% |
| gpu | vkCmdClearDepthStencilImage | depth d32 1024x1024 | 1481 ± 282 | | 1 | |
| cpu_record | vkCmdClearDepthStencilImage | depth d32 1024x1024 | 902.7 ± 54.1 | | 1 | |
| gpu | vkCmdSetViewport | alternate values [trivial dynamic] | 0 ± 0.0172 | | 1 | |
| cpu_record | vkCmdSetViewport | alternate values [trivial dynamic] | 26.88 ± 3.32 | | 1 | |
| gpu | pair clear+draw | pass(dontcare) + draw [trivial] | 2.96e+04 ± 87.7 | | 1 | |
| cpu_record | pair clear+draw | pass(dontcare) + draw [trivial] | 1138 ± 39.7 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, load/store | 610.5 ± 92.4 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, load/store | 388.5 ± 12 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory compute->compute (same stage), sync1 | 0.35 ± 0.0688 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory compute->compute (same stage), sync1 | 119.9 ± 1.6 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, same pipeline again [trivial] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, same pipeline again [trivial] | 74.45 ± 6.76 | | 1 | |
| gpu | vkCmdSetCullMode | alternate values [trivial dynamic] | 0 ± 0.0172 | | 1 | |
| cpu_record | vkCmdSetCullMode | alternate values [trivial dynamic] | 9.19 ± 0.241 | | 1 | |
| gpu | pair barrier+barrier | copy 4KiB; one barrier with both (merged) | 2464 ± 128 | | 1 | |
| cpu_record | pair barrier+barrier | copy 4KiB; one barrier with both (merged) | 673.8 ± 9.01 | | 1 | |
| gpu | vkCmdDispatch | 1 group, alone (the +dispatch baseline) [trivial] | 29.65 ± 12.8 | | 1 | |
| cpu_record | vkCmdDispatch | 1 group, alone (the +dispatch baseline) [trivial] | 44.76 ± 3.5 | | 1 | |
| gpu | vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets [trivial] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets [trivial] | 16.56 ± 3.31 | | 1 | |
| gpu | vkCmdClearAttachments | color, in pass | 1488 | pixels: 0.0004675 | 2 | 0% |
| cpu_record | vkCmdClearAttachments | color, in pass | 1107 | pixels: -0.0002272 | 2 | 0% |
| gpu | pair clear+draw | pass(load op clear) + draw [trivial] | 3.327e+04 ± 85.5 | | 1 | |
| cpu_record | pair clear+draw | pass(load op clear) + draw [trivial] | 2080 ± 25.7 | | 1 | |
| gpu | reorder copies | copy A 64B; copy B 64B; barrier | 2609 ± 126 | | 1 | |
| cpu_record | reorder copies | copy A 64B; copy B 64B; barrier | 631.6 ± 22.1 | | 1 | |
| gpu | vkCmdBindIndexBuffer | uint32, alternate offsets, +draw(3, 1px) [trivial] | 43.09 ± 53.3 | | 1 | |
| cpu_record | vkCmdBindIndexBuffer | uint32, alternate offsets, +draw(3, 1px) [trivial] | 65.45 ± 7.74 | | 1 | |
| gpu | vkCmdDrawIndexed | 98304 vertices, half the target [trivial, blend off, depth off] | 1.201e+05 ± 4.14e+03 | | 1 | |
| cpu_record | vkCmdDrawIndexed | 98304 vertices, half the target [trivial, blend off, depth off] | 153.2 ± 3.44 | | 1 | |
| gpu | pair clear+draw | clear-image + barriers + pass(load) + draw [trivial] | 9.746e+04 ± 42.4 | | 1 | |
| cpu_record | pair clear+draw | clear-image + barriers + pass(load) + draw [trivial] | 9332 ± 60 | | 1 | |
| gpu | vkCmdSetStencilReference | alternate values, +draw(3, 1px) [trivial dynamic] | 60.2 ± 26.2 | | 1 | |
| cpu_record | vkCmdSetStencilReference | alternate values, +draw(3, 1px) [trivial dynamic] | 56.87 ± 11.2 | | 1 | |
| gpu | vkCmdBeginRendering+End | only depth d32 1024, clear/store | 2633 ± 62.5 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | only depth d32 1024, clear/store | 1216 ± 16.7 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | execution only all->all, sync2 | 0.08 ± 0.0817 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | execution only all->all, sync2 | 102.9 ± 12.4 | | 1 | |
| gpu | pair dispatch+barrier | dispatch 64 groups of 64; barrier compute->compute [medium] | 1982 ± 28.9 | | 1 | |
| cpu_record | pair dispatch+barrier | dispatch 64 groups of 64; barrier compute->compute [medium] | 235.1 ± 6.33 | | 1 | |
| gpu | vkCmdBindPipeline | compute, switch trivial<->medium [trivial|medium] | 0 ± 0.0172 | | 1 | |
| cpu_record | vkCmdBindPipeline | compute, switch trivial<->medium [trivial|medium] | 23.09 ± 2.15 | | 1 | |
| gpu | vkCmdSetColorBlendEnableEXT | alternate values, +draw(3, 1px) [trivial dynamic] | 332.9 ± 234 | | 1 | |
| cpu_record | vkCmdSetColorBlendEnableEXT | alternate values, +draw(3, 1px) [trivial dynamic] | 310.4 ± 5.74 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory compute->indirect+vertex-input, sync2 | 0.43 ± 0.378 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory compute->indirect+vertex-input, sync2 | 98.74 ± 1.81 | | 1 | |
| gpu | vkCmdSetColorWriteMaskEXT | alternate values, +draw(3, 1px) [trivial dynamic] | 488.6 ± 222 | | 1 | |
| cpu_record | vkCmdSetColorWriteMaskEXT | alternate values, +draw(3, 1px) [trivial dynamic] | 381.8 ± 7.06 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory color-attachment->fragment, sync2 | 0.94 ± 0.808 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory color-attachment->fragment, sync2 | 92.79 ± 3.19 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch state blend off<->on, +draw(3, 1px) [trivial] | 1106 ± 176 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch state blend off<->on, +draw(3, 1px) [trivial] | 687 ± 19.2 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth, clear/store, +draw(3, half the target) | 3.5e+04 ± 46.7 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth, clear/store, +draw(3, half the target) | 2647 ± 22.9 | | 1 | |
| gpu | vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets, +draw(3, 1px) [trivial] | 67.83 ± 50.9 | | 1 | |
| cpu_record | vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets, +draw(3, 1px) [trivial] | 111.6 ± 3.46 | | 1 | |
| gpu | pair clear+draw | pass(load) + vkCmdClearAttachments + draw [trivial] | 3.328e+04 ± 48 | | 1 | |
| cpu_record | pair clear+draw | pass(load) + vkCmdClearAttachments + draw [trivial] | 2080 ± 20.8 | | 1 | |
| gpu | vkCmdSetDepthWriteEnable | alternate values, +draw(3, 1px) [trivial dynamic] | 169.6 ± 68.1 | | 1 | |
| cpu_record | vkCmdSetDepthWriteEnable | alternate values, +draw(3, 1px) [trivial dynamic] | 107.8 ± 1.29 | | 1 | |
| gpu | vkCmdPipelineBarrier | buffer 64MiB transfer->compute, sync1 | 1.02 ± 0.757 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | buffer 64MiB transfer->compute, sync1 | 125.5 ± 9.93 | | 1 | |
| gpu | vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets [trivial] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets [trivial] | 40.65 ± 4.79 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory transfer->transfer (same stage), sync2 | 0.8 ± 0.284 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory transfer->transfer (same stage), sync2 | 100.9 ± 1.42 | | 1 | |
| gpu | vkCmdBlitImage | rgba16f, linear | 2.097e+05 | dst pixels: 0.267 | 2 | 0% |
| cpu_record | vkCmdBlitImage | rgba16f, linear | 3122 | dst pixels: 0.001947 | 2 | 0% |
| gpu | pair barrier+barrier | copy 4MiB; barrier t->t; barrier color->fragment (two calls) | 2.422e+05 ± 19.3 | | 1 | |
| cpu_record | pair barrier+barrier | copy 4MiB; barrier t->t; barrier color->fragment (two calls) | 1407 ± 98.3 | | 1 | |
| gpu | vkCmdBindIndexBuffer | uint32, alternate offsets [trivial] | 0 ± 0.0086 | | 1 | |
| cpu_record | vkCmdBindIndexBuffer | uint32, alternate offsets [trivial] | 9.91 ± 1.6 | | 1 | |
| gpu | vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate [trivial] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate [trivial] | 15.01 ± 4.95 | | 1 | |
| gpu | pair dispatch+barrier | dispatch 1024 groups of 64; barrier compute->compute [medium] | 1.216e+04 ± 47.6 | | 1 | |
| cpu_record | pair dispatch+barrier | dispatch 1024 groups of 64; barrier compute->compute [medium] | 344.4 ± 65.9 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory transfer->fragment, sync1 | 0.98 ± 0.245 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory transfer->fragment, sync1 | 136 ± 12.5 | | 1 | |
| gpu | vkCmdSetEvent/vkCmdWaitEvents | set+wait+reset, transfer->transfer, sync1 | 2589 ± 47.5 | | 1 | |
| cpu_record | vkCmdSetEvent/vkCmdWaitEvents | set+wait+reset, transfer->transfer, sync1 | 442.7 ± 29.6 | | 1 | |
| gpu | vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) [trivial dynamic] | 37.66 ± 16.7 | | 1 | |
| cpu_record | vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) [trivial dynamic] | 48.17 ± 1.58 | | 1 | |
| gpu | pair barrier+barrier | idle: barrier t->t; barrier color->fragment (two calls) | 0.86 ± 0.765 | | 1 | |
| cpu_record | pair barrier+barrier | idle: barrier t->t; barrier color->fragment (two calls) | 187.9 ± 1.2 | | 1 | |
| gpu | vkCmdSetBlendConstants | alternate values, +draw(3, 1px) [trivial dynamic] | 402.1 ± 148 | | 1 | |
| cpu_record | vkCmdSetBlendConstants | alternate values, +draw(3, 1px) [trivial dynamic] | 113.3 ± 13.1 | | 1 | |
| gpu | pair barrier+copy | copy 64B; barrier transfer->transfer | 2381 ± 8.26 | | 1 | |
| cpu_record | pair barrier+copy | copy 64B; barrier transfer->transfer | 502.6 ± 3.54 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | buffer 256B transfer->transfer, sync2 | 1.37 ± 0.739 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | buffer 256B transfer->transfer, sync2 | 97.8 ± 33.7 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory compute->compute (same stage), sync2 | 0.39 ± 0.305 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory compute->compute (same stage), sync2 | 93.08 ± 1.31 | | 1 | |
| gpu | reorder copies | copy A 256KiB; barrier; copy B 256KiB; barrier | 2.983e+04 ± 64 | | 1 | |
| cpu_record | reorder copies | copy A 256KiB; barrier; copy B 256KiB; barrier | 1457 ± 17.5 | | 1 | |
| gpu | vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets, +draw(3, 1px) [trivial] | 55.61 ± 9.94 | | 1 | |
| cpu_record | vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets, +draw(3, 1px) [trivial] | 86.69 ± 2.92 | | 1 | |
| gpu | vkCmdSetEvent/vkCmdWaitEvents | set+wait, transfer->transfer, sync1 | 2439 ± 5.08 | | 1 | |
| cpu_record | vkCmdSetEvent/vkCmdWaitEvents | set+wait, transfer->transfer, sync1 | 405.5 ± 3.68 | | 1 | |
| gpu | vkCmdSetDepthBias | alternate values [trivial dynamic] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdSetDepthBias | alternate values [trivial dynamic] | 12.33 ± 0.262 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory transfer->transfer (same stage), sync1 | 0.82 ± 0.791 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory transfer->transfer (same stage), sync1 | 117.3 ± 2.27 | | 1 | |
| gpu | vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets, +draw(3, 1px) [trivial] | 54.28 ± 50.7 | | 1 | |
| cpu_record | vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets, +draw(3, 1px) [trivial] | 107.8 ± 5.12 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | buffer 64MiB transfer->compute, sync2 | 2.5 ± 0.791 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | buffer 64MiB transfer->compute, sync2 | 98.82 ± 1.44 | | 1 | |
| gpu | pair barrier+copy | copy 4MiB; barrier transfer->transfer | 2.421e+05 ± 19.2 | | 1 | |
| cpu_record | pair barrier+copy | copy 4MiB; barrier transfer->transfer | 1084 ± 103 | | 1 | |
| gpu | pair barrier+barrier | copy 4MiB; one barrier with both (merged) | 2.422e+05 ± 58.3 | | 1 | |
| cpu_record | pair barrier+barrier | copy 4MiB; one barrier with both (merged) | 1223 ± 94.1 | | 1 | |
| gpu | vkCmdSetStencilReference | alternate values [trivial dynamic] | 0 ± 0.0172 | | 1 | |
| cpu_record | vkCmdSetStencilReference | alternate values [trivial dynamic] | 8.98 ± 1.47 | | 1 | |
| gpu | pair barrier+barrier | idle: one barrier with both (merged) | 1 ± 0.817 | | 1 | |
| cpu_record | pair barrier+barrier | idle: one barrier with both (merged) | 127 ± 2.81 | | 1 | |
| gpu | reorder copies | copy A 64B; barrier; copy B 64B; barrier | 4989 ± 13.4 | | 1 | |
| cpu_record | reorder copies | copy A 64B; barrier; copy B 64B; barrier | 1069 ± 6.5 | | 1 | |
| gpu | pair barrier+barrier | copy 4KiB; barrier t->t; barrier color->fragment (two calls) | 2529 ± 196 | | 1 | |
| cpu_record | pair barrier+barrier | copy 4KiB; barrier t->t; barrier color->fragment (two calls) | 760.5 ± 8.15 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, clear/store | 4442 ± 125 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, clear/store | 2089 ± 32.6 | | 1 | |
| gpu | vkCmdSetScissor | alternate values, +draw(3, 1px) [trivial dynamic] | 286.5 ± 74.1 | | 1 | |
| cpu_record | vkCmdSetScissor | alternate values, +draw(3, 1px) [trivial dynamic] | 90.76 ± 12.3 | | 1 | |
| gpu | vkCmdBindDescriptorSets | compute, 1 set, alternate [trivial] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdBindDescriptorSets | compute, 1 set, alternate [trivial] | 23.64 ± 4.28 | | 1 | |
| gpu | vkCmdSetViewport | alternate values, +draw(3, 1px) [trivial dynamic] | 350 ± 242 | | 1 | |
| cpu_record | vkCmdSetViewport | alternate values, +draw(3, 1px) [trivial dynamic] | 156.4 ± 18 | | 1 | |
| gpu | vkCmdBindPipeline | compute, same pipeline again [trivial] | 0 ± 0.0172 | | 1 | |
| cpu_record | vkCmdBindPipeline | compute, same pipeline again [trivial] | 14.13 ± 0.567 | | 1 | |
| gpu | vkCmdPipelineBarrier | image 1024 rgba8 color-attachment<->shader-read, sync1 | 3147 ± 179 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 1024 rgba8 color-attachment<->shader-read, sync1 | 1575 ± 36.6 | | 1 | |
| gpu | vkCmdSetEvent2/vkCmdWaitEvents2 | set, transfer->transfer, sync2 | 370.3 ± 83 | | 1 | |
| cpu_record | vkCmdSetEvent2/vkCmdWaitEvents2 | set, transfer->transfer, sync2 | 46.6 ± 1.5 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth, dontcare/store, +draw(3, half the target) | 2.964e+04 ± 144 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth, dontcare/store, +draw(3, half the target) | 1096 ± 45.5 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch shaders trivial<->medium, +draw(3, 1px) [trivial|medium] | 620.2 ± 138 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch shaders trivial<->medium, +draw(3, 1px) [trivial|medium] | 545 ± 10.9 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch shaders trivial<->medium [trivial|medium] | 0 ± 0.0086 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch shaders trivial<->medium [trivial|medium] | 160.3 ± 9.02 | | 1 | |
| gpu | vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets [trivial] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets [trivial] | 29.93 ± 0.739 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory all->all, sync2 | 0.82 ± 0.202 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory all->all, sync2 | 128.2 ± 6.81 | | 1 | |
| gpu | vkCmdSetCullMode | alternate values, +draw(3, 1px) [trivial dynamic] | 176.7 ± 106 | | 1 | |
| cpu_record | vkCmdSetCullMode | alternate values, +draw(3, 1px) [trivial dynamic] | 110.9 ± 13.1 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory compute->indirect+vertex-input, sync1 | 0.35 ± 0.387 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory compute->indirect+vertex-input, sync1 | 120 ± 0.946 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth, load/store, +draw(3, half the target) | 2.966e+04 ± 72.2 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth, load/store, +draw(3, half the target) | 1166 ± 23.1 | | 1 | |
| gpu | vkCmdSetFrontFace | alternate values, +draw(3, 1px) [trivial dynamic] | 181.3 ± 93.2 | | 1 | |
| cpu_record | vkCmdSetFrontFace | alternate values, +draw(3, 1px) [trivial dynamic] | 109.5 ± 5.4 | | 1 | |
| cpu | vkQueueSubmit | empty | 1.94e+04 ± 777 | command buffers: 1633 ± 80.9 | 7 | 7% |
| cpu | vkQueueSubmit | fill64 | 2.007e+04 ± 522 | command buffers: 1738 ± 55 | 7 | 5% |
| cpu | vkQueueSubmit2 | empty | 1.895e+04 ± 626 | command buffers: 1743 ± 67.9 | 7 | 5% |
| cpu | vkQueueSubmit2 | fill64 | 1.924e+04 ± 644 | command buffers: 1789 ± 70.2 | 7 | 7% |
| cpu | vkQueueSubmit2 | 1 command buffer empty, timeline signal | 2.205e+04 ± 1.25e+03 | | 1 | |
| cpu | vkWaitForFences | signaled fence | 4483 ± 51.7 | | 1 | |
| cpu | vkGetFenceStatus | signaled fence | 3396 ± 42.6 | | 1 | |
| cpu | vkResetFences | unsignaled fence | 3188 ± 2.71 | | 1 | |
| cpu | vkGetSemaphoreCounterValue | timeline | 3230 ± 46 | | 1 | |
| cpu | vkWaitSemaphores | value reached | 4631 ± 89.7 | | 1 | |
| cpu | vkSignalSemaphore | host signal | 3753 ± 118 | | 1 | |
| cpu | vkWaitForFences | submit+wait round trip | 1.098e+05 ± 2.18e+03 | | 1 | |
| cpu | vkWaitSemaphores | submit+wait round trip | 1.193e+05 ± 4.31e+03 | | 1 | |
| cpu | vkQueueWaitIdle | submit+wait round trip | 1.112e+05 ± 2.5e+03 | | 1 | |
