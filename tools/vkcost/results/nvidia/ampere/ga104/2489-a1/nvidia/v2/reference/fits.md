| metric | command | group | A | per category | points | worst residual |
|---|---|---|---|---|---|---|
| gpu | vkCmdClearColorImage | color | -389.7 ± 4.98 | bytes: 0.002204 ± 1.58e-05 | 5 | 2% |
| cpu_record | vkCmdClearColorImage | color | 357.4 ± 4.51 | bytes: 5.623e-07 ± 1.54e-07 | 5 | 3% |
| gpu | vkCmdBindDescriptorSets | alone | -0.09533 ± 0.0595 | sets: 3.336 ± 0.0358 | 4 | 1% |
| cpu_record | vkCmdBindDescriptorSets | alone | 23.02 ± 0.306 | sets: 9.56 ± 0.136 | 4 | 1% |
| gpu | vkCmdDraw | trivial, blend on, depth on | 3.268 ± 0.943 | vertices: 0.0751 ± 0.00988; pixels: 0.007581 ± 0.00141 | 8 | 43% |
| cpu_record | vkCmdDraw | trivial, blend on, depth on | 33.18 ± 0.784 | vertices: 1.819e-06 ± 1.22e-06; pixels: 3.909e-06 ± 2.01e-06 | 8 | 6% |
| gpu | vkCmdDraw | medium, blend off, depth on | 3.274 ± 1.02 | vertices: 0.07362 ± 0.0109; pixels: 0.02106 ± 0.00404 | 8 | 39% |
| cpu_record | vkCmdDraw | medium, blend off, depth on | 33.3 ± 0.746 | vertices: 1.574e-06 ± 1.15e-06; pixels: 3.819e-06 ± 1.91e-06 | 8 | 6% |
| gpu | vkCmdBindDescriptorSets | compute, 1 set, alternate, +dispatch(1) [trivial] | 146.2 ± 0.86 | | 1 | |
| cpu_record | vkCmdBindDescriptorSets | compute, 1 set, alternate, +dispatch(1) [trivial] | 402.2 ± 11.5 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image 1024 rgba8 color-attachment<->shader-read, sync2 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 1024 rgba8 color-attachment<->shader-read, sync2 | 174.7 ± 1.64 | | 1 | |
| gpu | vkCmdBeginRenderPass+End | dontcare/store | 35.27 | color attachments: 2.123 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | dontcare/store | 502.5 | color attachments: 111.3 | 2 | 0% |
| gpu | vkCmdCopyBufferToImage | rgba8, src host-visible | 15.77 ± 11.7 | bytes: 0.02667 ± 0.00916 | 6 | 65% |
| cpu_record | vkCmdCopyBufferToImage | rgba8, src host-visible | 219.1 ± 5.59 | bytes: 1.816e-06 ± 2.96e-07 | 6 | 7% |
| gpu | vkCmdDrawIndirect | 1px | 14.28 ± 1.6 | draws: 1.568 ± 0.186 | 4 | 9% |
| cpu_record | vkCmdDrawIndirect | 1px | 51.15 ± 0.289 | draws: -0.001776 ± 0.00874 | 4 | 1% |
| gpu | vkCmdDraw | trivial, blend off, depth on | 3.27 ± 0.903 | vertices: 0.07478 ± 0.00937; pixels: 0.007727 ± 0.00137 | 8 | 45% |
| cpu_record | vkCmdDraw | trivial, blend off, depth on | 33.23 ± 0.769 | vertices: 1.731e-06 ± 1.19e-06; pixels: 3.92e-06 ± 1.97e-06 | 8 | 6% |
| gpu | vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->transfer-src, sync1 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->transfer-src, sync1 | 214.4 ± 3.33 | | 1 | |
| gpu | vkCmdDraw | heavy, blend off, depth on | 3.292 ± 1.09 | vertices: 0.06895 ± 0.0122; pixels: 0.4035 ± 0.0696 | 8 | 56% |
| cpu_record | vkCmdDraw | heavy, blend off, depth on | 32.89 ± 0.713 | vertices: 3.134e-06 ± 1.14e-06; pixels: 7.07e-06 ± 1.86e-06 | 8 | 7% |
| gpu | vkCmdBeginRendering+End | clear/dontcare | -532.2 ± 147 | color attachments: 1718 ± 97.9 | 4 | 7% |
| cpu_record | vkCmdBeginRendering+End | clear/dontcare | 673 ± 4.47 | color attachments: 236.6 ± 1.95 | 4 | 0% |
| gpu | vkCmdDispatch | heavy | 207.4 ± 10.4 | groups of 64: 19.65 ± 0.547 | 4 | 5% |
| cpu_record | vkCmdDispatch | heavy | 348.5 ± 17.4 | groups of 64: 0.00857 ± 0.00273 | 4 | 10% |
| gpu | vkCmdBeginRendering+End | only depth d32 1024, load/store | 38.34 ± 42.8 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | only depth d32 1024, load/store | 766 ± 26.8 | | 1 | |
| gpu | vkCmdCopyBuffer | src host-visible | 13.12 ± 8.43 | bytes: 0.004917 ± 0.003 | 6 | 94% |
| cpu_record | vkCmdCopyBuffer | src host-visible | 57.95 ± 15.4 | bytes: 4.716e-06 ± 2.69e-06 | 6 | 74% |
| gpu | vkCmdPipelineBarrier | image 1024 rgba8 undefined->color-attachment (discard), sync1 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 1024 rgba8 undefined->color-attachment (discard), sync1 | 210.8 ± 2.44 | | 1 | |
| gpu | vkCmdDraw | heavy, blend on, depth off | 3.292 ± 1.09 | vertices: 0.06919 ± 0.0122; pixels: 0.4034 ± 0.0696 | 8 | 56% |
| cpu_record | vkCmdDraw | heavy, blend on, depth off | 33.12 ± 0.742 | vertices: 2.374e-06 ± 1.17e-06; pixels: 6.184e-06 ± 1.93e-06 | 8 | 6% |
| gpu | vkCmdBeginRenderPass+End | clear/dontcare | -619.4 | color attachments: 1831 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | clear/dontcare | 545.3 | color attachments: 194.8 | 2 | 0% |
| gpu | vkCmdPipelineBarrier2 | memory transfer->fragment, sync2 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory transfer->fragment, sync2 | 174 ± 1.24 | | 1 | |
| gpu | vkCmdSetEvent2/vkCmdWaitEvents2 | reset, transfer->transfer, sync2 | 818.7 ± 0.899 | | 1 | |
| cpu_record | vkCmdSetEvent2/vkCmdWaitEvents2 | reset, transfer->transfer, sync2 | 63.15 ± 2.12 | | 1 | |
| gpu | vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait, transfer->transfer, sync2 | 818 ± 2.95 | | 1 | |
| cpu_record | vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait, transfer->transfer, sync2 | 283.1 ± 1.04 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | buffer barriers | 0 ± 0 | buffer barriers: 0 ± 0 | 5 | 0% |
| cpu_record | vkCmdPipelineBarrier2 | buffer barriers | 102.8 ± 4.08 | buffer barriers: 49.96 ± 1.25 | 5 | 4% |
| gpu | vkCmdDraw | trivial, blend off, depth off | 3.282 ± 0.338 | vertices: 0.07146 ± 0.00333; pixels: 0.007219 ± 0.000487 | 8 | 15% |
| cpu_record | vkCmdDraw | trivial, blend off, depth off | 33.18 ± 0.808 | vertices: 1.788e-06 ± 1.26e-06; pixels: 4.027e-06 ± 2.08e-06 | 8 | 6% |
| gpu | pair copy+copy | one call, two regions | 24.16 ± 10.7 | bytes: 0.004573 ± 0.00143 | 4 | 64% |
| cpu_record | pair copy+copy | one call, two regions | 89.83 ± 31.4 | bytes: 4.45e-05 ± 2.83e-05 | 4 | 74% |
| gpu | vkCmdBindDescriptorSets | +draw | 3.5 ± 0 | sets: 3.25 ± 0 | 4 | 0% |
| cpu_record | vkCmdBindDescriptorSets | +draw | 44.84 ± 5.25 | sets: 15.48 ± 2.29 | 4 | 7% |
| gpu | vkCmdBeginRendering+End | load/store | 35.81 ± 0.0871 | color attachments: 1.979 ± 0.0332 | 4 | 0% |
| cpu_record | vkCmdBeginRendering+End | load/store | 640.7 ± 6.82 | color attachments: 136.7 ± 2.83 | 4 | 1% |
| gpu | vkCmdBeginRendering+End | dontcare/dontcare | 8.202 ± 19 | color attachments: 815.9 ± 11.3 | 4 | 1% |
| cpu_record | vkCmdBeginRendering+End | dontcare/dontcare | 640.7 ± 36.9 | color attachments: 141.2 ± 15.3 | 4 | 4% |
| gpu | vkCmdCopyBuffer | src device-local | 13.03 ± 4.54 | bytes: 0.004641 ± 0.00108 | 6 | 74% |
| cpu_record | vkCmdCopyBuffer | src device-local | 57.83 ± 15.5 | bytes: 2.998e-06 ± 1.93e-06 | 6 | 75% |
| gpu | vkCmdSetDepthCompareOp | alternate values, +draw(3, 1px) [trivial dynamic] | 4.25 ± 0 | | 1 | |
| cpu_record | vkCmdSetDepthCompareOp | alternate values, +draw(3, 1px) [trivial dynamic] | 53.95 ± 1.27 | | 1 | |
| gpu | vkCmdDraw | medium, blend on, depth on | 3.274 ± 0.951 | vertices: 0.07342 ± 0.0101; pixels: 0.02126 ± 0.00374 | 8 | 40% |
| cpu_record | vkCmdDraw | medium, blend on, depth on | 33.29 ± 0.784 | vertices: 1.682e-06 ± 1.21e-06; pixels: 3.792e-06 ± 2.01e-06 | 8 | 6% |
| gpu | pair barrier+copy | copy 256KiB; barrier transfer->transfer | 2293 ± 77.6 | | 1 | |
| cpu_record | pair barrier+copy | copy 256KiB; barrier transfer->transfer | 524.8 ± 6.58 | | 1 | |
| gpu | vkCmdSetColorWriteMaskEXT | alternate values [trivial dynamic] | 0.5 ± 0 | | 1 | |
| cpu_record | vkCmdSetColorWriteMaskEXT | alternate values [trivial dynamic] | 15.83 ± 0.236 | | 1 | |
| gpu | vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->general, sync1 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->general, sync1 | 214.5 ± 2.1 | | 1 | |
| gpu | vkCmdDraw | trivial, blend on, depth off | 3.282 ± 0.355 | vertices: 0.07155 ± 0.00351; pixels: 0.007251 ± 0.000513 | 8 | 15% |
| cpu_record | vkCmdDraw | trivial, blend on, depth off | 33.27 ± 0.796 | vertices: 1.66e-06 ± 1.23e-06; pixels: 3.7e-06 ± 2.04e-06 | 8 | 6% |
| gpu | vkCmdDraw | medium, blend on, depth off | 3.283 ± 0.648 | vertices: 0.07116 ± 0.00662; pixels: 0.0207 ± 0.00248 | 8 | 32% |
| cpu_record | vkCmdDraw | medium, blend on, depth off | 33.49 ± 0.715 | vertices: 1.469e-06 ± 1.1e-06; pixels: 3.476e-06 ± 1.83e-06 | 8 | 6% |
| gpu | vkCmdDraw | heavy, blend off, depth off | 3.292 ± 1.09 | vertices: 0.06889 ± 0.0121; pixels: 0.4036 ± 0.0696 | 8 | 56% |
| cpu_record | vkCmdDraw | heavy, blend off, depth off | 33 ± 0.761 | vertices: 2.457e-06 ± 1.2e-06; pixels: 6.286e-06 ± 1.98e-06 | 8 | 7% |
| gpu | vkCmdBeginRenderPass+End | load/store | 35.13 | color attachments: 2.247 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | load/store | 511.1 | color attachments: 108.9 | 2 | 0% |
| gpu | vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) [trivial] | 3.5 ± 0 | | 1 | |
| cpu_record | vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) [trivial] | 32.22 ± 0.322 | | 1 | |
| gpu | vkCmdPushConstants | alone | 1.267 ± 0.24 | bytes: 0.06579 ± 0.0101 | 4 | 16% |
| cpu_record | vkCmdPushConstants | alone | 41.48 ± 1.68 | bytes: -0.005649 ± 0.0231 | 4 | 6% |
| gpu | vkCmdSetDepthBias | alternate values, +draw(3, 1px) [trivial dynamic] | 5.5 ± 0 | | 1 | |
| cpu_record | vkCmdSetDepthBias | alternate values, +draw(3, 1px) [trivial dynamic] | 46.76 ± 1.38 | | 1 | |
| gpu | vkCmdBlitImage | rgba8, nearest | 1.334e+04 ± 77.1 | | 1 | |
| cpu_record | vkCmdBlitImage | rgba8, nearest | 528.8 ± 6.79 | | 1 | |
| gpu | vkCmdBeginRendering+End | load/dontcare | -2.017 ± 5.2 | color attachments: 834.5 ± 3.11 | 4 | 0% |
| cpu_record | vkCmdBeginRendering+End | load/dontcare | 631.4 ± 14.8 | color attachments: 142 ± 6.17 | 4 | 2% |
| gpu | vkCmdBindVertexBuffers | 1 binding, alternate buffers, +draw(3, 1px) [trivial] | 9 ± 0.752 | | 1 | |
| cpu_record | vkCmdBindVertexBuffers | 1 binding, alternate buffers, +draw(3, 1px) [trivial] | 47.18 ± 1.25 | | 1 | |
| gpu | vkCmdBeginRenderPass+End | clear/store | -1623 | color attachments: 2081 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | clear/store | 546.4 | color attachments: 186.9 | 2 | 0% |
| gpu | pair clear+draw | pass(load) + draw [trivial] | 3532 ± 65.1 | | 1 | |
| cpu_record | pair clear+draw | pass(load) + draw [trivial] | 965.8 ± 36.1 | | 1 | |
| gpu | vkCmdPipelineBarrier | image 1024 d32 depth-attachment<->shader-read, sync1 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 1024 d32 depth-attachment<->shader-read, sync1 | 214 ± 2.36 | | 1 | |
| gpu | vkCmdSetDepthTestEnable | alternate values [trivial dynamic] | 1 ± 0 | | 1 | |
| cpu_record | vkCmdSetDepthTestEnable | alternate values [trivial dynamic] | 31.62 ± 2.39 | | 1 | |
| gpu | pair barrier+copy | copy 4KiB; barrier transfer->transfer | 1083 ± 3.08 | | 1 | |
| cpu_record | pair barrier+copy | copy 4KiB; barrier transfer->transfer | 351.3 ± 7.61 | | 1 | |
| gpu | pair barrier+barrier | copy 256KiB; one barrier with both (merged) | 2281 ± 82.3 | | 1 | |
| cpu_record | pair barrier+barrier | copy 256KiB; one barrier with both (merged) | 603.2 ± 4.23 | | 1 | |
| gpu | vkCmdDraw | heavy, blend on, depth on | 3.292 ± 1.09 | vertices: 0.06895 ± 0.0122; pixels: 0.403 ± 0.0698 | 8 | 56% |
| cpu_record | vkCmdDraw | heavy, blend on, depth on | 33.11 ± 0.708 | vertices: 2.337e-06 ± 1.12e-06; pixels: 6.371e-06 ± 1.84e-06 | 8 | 6% |
| gpu | pair copy+copy | two calls, disjoint | 24.16 ± 10.7 | bytes: 0.004572 ± 0.00143 | 4 | 64% |
| cpu_record | pair copy+copy | two calls, disjoint | 104.2 ± 35 | bytes: 4.372e-05 ± 2.79e-05 | 4 | 72% |
| gpu | vkCmdPipelineBarrier2 | image 1024 rgba8 undefined->color-attachment (discard), sync2 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 1024 rgba8 undefined->color-attachment (discard), sync2 | 172.4 ± 0.993 | | 1 | |
| gpu | vkCmdSetEvent/vkCmdWaitEvents | set, transfer->transfer, sync1 | 818.5 ± 3.7 | | 1 | |
| cpu_record | vkCmdSetEvent/vkCmdWaitEvents | set, transfer->transfer, sync1 | 48.34 ± 3.71 | | 1 | |
| gpu | vkCmdSetDepthWriteEnable | alternate values [trivial dynamic] | 0.5 ± 0 | | 1 | |
| cpu_record | vkCmdSetDepthWriteEnable | alternate values [trivial dynamic] | 11.47 ± 0.0473 | | 1 | |
| gpu | vkCmdDrawIndirect | half the target | 20.04 ± 15.1 | draws: 3595 ± 7.75 | 4 | 0% |
| cpu_record | vkCmdDrawIndirect | half the target | 56.5 ± 0.936 | draws: 0.0511 ± 0.0292 | 4 | 3% |
| gpu | vkCmdDispatch | trivial | 187.2 ± 18.3 | groups of 64: 0.7 ± 0.0701 | 4 | 15% |
| cpu_record | vkCmdDispatch | trivial | 359.8 ± 1.46 | groups of 64: 0.005056 ± 0.000209 | 4 | 1% |
| gpu | vkCmdSetScissor | alternate values [trivial dynamic] | 0.75 ± 0 | | 1 | |
| cpu_record | vkCmdSetScissor | alternate values [trivial dynamic] | 18.19 ± 4.82 | | 1 | |
| gpu | reorder copies | copy A 4KiB; barrier; copy B 4KiB; barrier | 1169 ± 11.5 | | 1 | |
| cpu_record | reorder copies | copy A 4KiB; barrier; copy B 4KiB; barrier | 618.3 ± 7.19 | | 1 | |
| gpu | vkCmdSetColorBlendEnableEXT | alternate values [trivial dynamic] | 1 ± 0.107 | | 1 | |
| cpu_record | vkCmdSetColorBlendEnableEXT | alternate values [trivial dynamic] | 15.87 ± 0.0774 | | 1 | |
| gpu | vkCmdBlitImage | rgba32f, linear | 3.887e+04 | dst pixels: 0.03624 | 2 | 0% |
| cpu_record | vkCmdBlitImage | rgba32f, linear | 532.7 | dst pixels: 6.018e-05 | 2 | 0% |
| gpu | vkCmdDraw | medium, blend off, depth off | 3.284 ± 0.607 | vertices: 0.07093 ± 0.00618; pixels: 0.02004 ± 0.00227 | 8 | 25% |
| cpu_record | vkCmdDraw | medium, blend off, depth off | 33.36 ± 0.799 | vertices: 1.541e-06 ± 1.23e-06; pixels: 3.77e-06 ± 2.05e-06 | 8 | 7% |
| gpu | vkCmdBindVertexBuffers | 1 binding, alternate buffers [trivial] | 7 ± 0 | | 1 | |
| cpu_record | vkCmdBindVertexBuffers | 1 binding, alternate buffers [trivial] | 17.31 ± 0.34 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image barriers | 0 ± 0 | image barriers: 0 ± 0 | 3 | 0% |
| cpu_record | vkCmdPipelineBarrier2 | image barriers | 91.87 ± 3.23 | image barriers: 65.34 ± 1.7 | 3 | 1% |
| gpu | pair dispatch+barrier | dispatch 1 groups of 64; barrier compute->compute [medium] | 863.5 ± 5.27 | | 1 | |
| cpu_record | pair dispatch+barrier | dispatch 1 groups of 64; barrier compute->compute [medium] | 807.9 ± 46.2 | | 1 | |
| gpu | pair clear+draw | pass(load op clear), no draw [trivial] | 460.1 ± 102 | | 1 | |
| cpu_record | pair clear+draw | pass(load op clear), no draw [trivial] | 1059 ± 28.4 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch state depth off<->on, +draw(3, 1px) [trivial] | 139.2 ± 1.07 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch state depth off<->on, +draw(3, 1px) [trivial] | 283.3 ± 1.96 | | 1 | |
| gpu | vkCmdSetEvent/vkCmdWaitEvents | reset, transfer->transfer, sync1 | 817.1 ± 1.89 | | 1 | |
| cpu_record | vkCmdSetEvent/vkCmdWaitEvents | reset, transfer->transfer, sync1 | 48.64 ± 1.74 | | 1 | |
| gpu | vkCmdBlitImage | rgba8, linear | 1.086e+04 | dst pixels: 0.009526 | 2 | 0% |
| cpu_record | vkCmdBlitImage | rgba8, linear | 538.3 | dst pixels: 1.038e-05 | 2 | 0% |
| gpu | vkCmdBeginRendering+End | dontcare/store | 35.29 ± 0.505 | color attachments: 2.158 ± 0.193 | 4 | 1% |
| cpu_record | vkCmdBeginRendering+End | dontcare/store | 636.3 ± 12.8 | color attachments: 131.8 ± 5.29 | 4 | 1% |
| gpu | vkCmdBeginRenderPass+End | load/dontcare | 2.753 | color attachments: 831.1 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | load/dontcare | 520.2 | color attachments: 107 | 2 | 0% |
| gpu | vkCmdPipelineBarrier | memory color-attachment->fragment, sync1 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory color-attachment->fragment, sync1 | 218.7 ± 4.19 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->general, sync2 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->general, sync2 | 177.8 ± 2.42 | | 1 | |
| gpu | vkCmdDispatch | medium | 159.7 ± 18.9 | groups of 64: 0.7372 ± 0.085 | 4 | 13% |
| cpu_record | vkCmdDispatch | medium | 334.2 ± 6.06 | groups of 64: 0.004625 ± 0.000865 | 4 | 4% |
| gpu | vkCmdCopyBufferToImage | rgba8, src device-local | 17.71 ± 3.7 | bytes: 0.01988 ± 0.00194 | 6 | 28% |
| cpu_record | vkCmdCopyBufferToImage | rgba8, src device-local | 216.8 ± 4.35 | bytes: 7.515e-07 ± 1.88e-07 | 6 | 8% |
| gpu | reorder copies | copy A 4MiB; copy B 4MiB; barrier | 4.13e+04 ± 51.4 | | 1 | |
| cpu_record | reorder copies | copy A 4MiB; copy B 4MiB; barrier | 767.5 ± 8.47 | | 1 | |
| gpu | reorder copies | copy A 256KiB; copy B 256KiB; barrier | 3301 ± 9.93 | | 1 | |
| cpu_record | reorder copies | copy A 256KiB; copy B 256KiB; barrier | 767.3 ± 7.81 | | 1 | |
| gpu | vkCmdSetFrontFace | alternate values [trivial dynamic] | 0.5 ± 0 | | 1 | |
| cpu_record | vkCmdSetFrontFace | alternate values [trivial dynamic] | 12.02 ± 0.0602 | | 1 | |
| gpu | vkCmdBeginRendering+End | clear/store | -1651 ± 51.3 | color attachments: 2111 ± 46.3 | 4 | 4% |
| cpu_record | vkCmdBeginRendering+End | clear/store | 677.8 ± 22.9 | color attachments: 226 ± 9.94 | 4 | 2% |
| gpu | vkCmdSetDepthCompareOp | alternate values [trivial dynamic] | 1 ± 0.107 | | 1 | |
| cpu_record | vkCmdSetDepthCompareOp | alternate values [trivial dynamic] | 22.53 ± 0.202 | | 1 | |
| gpu | vkCmdDrawIndexed | 3 vertices, 1px [trivial, blend off, depth off] | 3.75 ± 0 | | 1 | |
| cpu_record | vkCmdDrawIndexed | 3 vertices, 1px [trivial, blend off, depth off] | 32.63 ± 0.189 | | 1 | |
| gpu | pair dispatch+barrier | dispatch 16 groups of 64; barrier compute->compute [medium] | 867.6 ± 5.1 | | 1 | |
| cpu_record | pair dispatch+barrier | dispatch 16 groups of 64; barrier compute->compute [medium] | 772.9 ± 51.8 | | 1 | |
| gpu | pair barrier+barrier | copy 64B; barrier t->t; barrier color->fragment (two calls) | 947.6 ± 0.133 | | 1 | |
| cpu_record | pair barrier+barrier | copy 64B; barrier t->t; barrier color->fragment (two calls) | 527 ± 2.87 | | 1 | |
| gpu | vkCmdDrawIndexedIndirect | 1px | 12.78 ± 2.1 | draws: 2.72 ± 0.341 | 4 | 14% |
| cpu_record | vkCmdDrawIndexedIndirect | 1px | 53.22 ± 0.0163 | draws: -0.003829 ± 0.000492 | 4 | 0% |
| gpu | pair barrier+barrier | copy 64B; one barrier with both (merged) | 947.6 ± 0.181 | | 1 | |
| cpu_record | pair barrier+barrier | copy 64B; one barrier with both (merged) | 410.9 ± 2.02 | | 1 | |
| gpu | vkCmdPipelineBarrier | buffer 256B transfer->transfer, sync1 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | buffer 256B transfer->transfer, sync1 | 208.9 ± 1.6 | | 1 | |
| gpu | vkCmdBeginRenderPass+End | dontcare/dontcare | 17.64 | color attachments: 821.6 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | dontcare/dontcare | 492.7 | color attachments: 121.6 | 2 | 0% |
| gpu | vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait+reset, transfer->transfer, sync2 | 2157 ± 24.1 | | 1 | |
| cpu_record | vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait+reset, transfer->transfer, sync2 | 350.2 ± 8.85 | | 1 | |
| gpu | reorder copies | copy A 4KiB; copy B 4KiB; barrier | 1172 ± 13 | | 1 | |
| cpu_record | reorder copies | copy A 4KiB; copy B 4KiB; barrier | 428 ± 5.78 | | 1 | |
| gpu | vkCmdPipelineBarrier | buffer 64MiB transfer->transfer, sync1 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | buffer 64MiB transfer->transfer, sync1 | 209.6 ± 1.88 | | 1 | |
| gpu | vkCmdBindPipeline | compute, switch trivial<->medium, +dispatch(1) [trivial|medium] | 193.5 ± 19.7 | | 1 | |
| cpu_record | vkCmdBindPipeline | compute, switch trivial<->medium, +dispatch(1) [trivial|medium] | 435.1 ± 51.1 | | 1 | |
| gpu | vkCmdBlitImage | rgba8->rgba16f, linear | 3.042e+04 ± 43.6 | | 1 | |
| cpu_record | vkCmdBlitImage | rgba8->rgba16f, linear | 554.1 ± 6.59 | | 1 | |
| gpu | vkCmdSetDepthTestEnable | alternate values, +draw(3, 1px) [trivial dynamic] | 8.5 ± 0.0516 | | 1 | |
| cpu_record | vkCmdSetDepthTestEnable | alternate values, +draw(3, 1px) [trivial dynamic] | 61.53 ± 2.82 | | 1 | |
| gpu | vkCmdDrawIndexedIndirect | half the target | 21.84 ± 11.6 | draws: 3595 ± 5.99 | 4 | 0% |
| cpu_record | vkCmdDrawIndexedIndirect | half the target | 59.72 ± 0.667 | draws: 0.04652 ± 0.0208 | 4 | 2% |
| gpu | vkCmdBindPipeline | graphics, switch state blend off<->on [trivial] | 123.1 ± 0.107 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch state blend off<->on [trivial] | 251.8 ± 1.07 | | 1 | |
| gpu | reorder copies | copy A 4MiB; barrier; copy B 4MiB; barrier | 4.132e+04 ± 213 | | 1 | |
| cpu_record | reorder copies | copy A 4MiB; barrier; copy B 4MiB; barrier | 978.9 ± 13.1 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory all->all, sync1 | 1540 ± 0.176 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory all->all, sync1 | 327.9 ± 6.84 | | 1 | |
| gpu | vkCmdDispatchIndirect | 64 groups of 64 [trivial] | 1522 ± 1.81e+03 | | 1 | |
| cpu_record | vkCmdDispatchIndirect | 64 groups of 64 [trivial] | 395 ± 81.5 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch state depth off<->on [trivial] | 123 ± 3.01 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch state depth off<->on [trivial] | 249.8 ± 2.06 | | 1 | |
| gpu | vkCmdSetBlendConstants | alternate values [trivial dynamic] | 1.25 ± 0 | | 1 | |
| cpu_record | vkCmdSetBlendConstants | alternate values [trivial dynamic] | 14.42 ± 0.0817 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image 1024 d32 depth-attachment<->shader-read, sync2 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 1024 d32 depth-attachment<->shader-read, sync2 | 176 ± 2.36 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, same pipeline again, +draw(3, 1px) [trivial] | 3.5 ± 0 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, same pipeline again, +draw(3, 1px) [trivial] | 55.08 ± 2.63 | | 1 | |
| gpu | vkCmdClearAttachments | depth, in pass | 832.8 ± 57.7 | | 1 | |
| cpu_record | vkCmdClearAttachments | depth, in pass | 175.6 ± 2.42 | | 1 | |
| gpu | vkCmdBindPipeline | compute, same pipeline again, +dispatch(1) [trivial] | 146.5 ± 19.7 | | 1 | |
| cpu_record | vkCmdBindPipeline | compute, same pipeline again, +dispatch(1) [trivial] | 411.4 ± 55.1 | | 1 | |
| gpu | pair barrier+barrier | copy 256KiB; barrier t->t; barrier color->fragment (two calls) | 2295 ± 73.1 | | 1 | |
| cpu_record | pair barrier+barrier | copy 256KiB; barrier t->t; barrier color->fragment (two calls) | 717.3 ± 2.61 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->transfer-src, sync2 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->transfer-src, sync2 | 175.7 ± 1.12 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | buffer 64MiB transfer->transfer, sync2 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | buffer 64MiB transfer->transfer, sync2 | 176.1 ± 1.96 | | 1 | |
| gpu | vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate, +draw(3, 1px) [trivial] | 6 ± 0.107 | | 1 | |
| cpu_record | vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate, +draw(3, 1px) [trivial] | 51.96 ± 1.26 | | 1 | |
| gpu | vkCmdPipelineBarrier | execution only all->all, sync1 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | execution only all->all, sync1 | 149.3 ± 1.82 | | 1 | |
| gpu | vkCmdPushConstants | +draw | 4.292 ± 0.0613 | bytes: 0.07638 ± 0.00116 | 3 | 1% |
| cpu_record | vkCmdPushConstants | +draw | 73.35 ± 3.43 | bytes: 0.04459 ± 0.0425 | 3 | 3% |
| gpu | vkCmdClearDepthStencilImage | depth d32 1024x1024 | 836 ± 59 | | 1 | |
| cpu_record | vkCmdClearDepthStencilImage | depth d32 1024x1024 | 367.3 ± 3.55 | | 1 | |
| gpu | vkCmdSetViewport | alternate values [trivial dynamic] | 3.5 ± 0 | | 1 | |
| cpu_record | vkCmdSetViewport | alternate values [trivial dynamic] | 97.81 ± 1.02 | | 1 | |
| gpu | pair clear+draw | pass(dontcare) + draw [trivial] | 3532 ± 49.7 | | 1 | |
| cpu_record | pair clear+draw | pass(dontcare) + draw [trivial] | 971.8 ± 29 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, load/store | 40.53 ± 0.262 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, load/store | 915.2 ± 28.4 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory compute->compute (same stage), sync1 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory compute->compute (same stage), sync1 | 218.3 ± 2.02 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, same pipeline again [trivial] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, same pipeline again [trivial] | 24.15 ± 1.11 | | 1 | |
| gpu | vkCmdSetCullMode | alternate values [trivial dynamic] | 1 ± 0 | | 1 | |
| cpu_record | vkCmdSetCullMode | alternate values [trivial dynamic] | 14.03 ± 0.0989 | | 1 | |
| gpu | pair barrier+barrier | copy 4KiB; one barrier with both (merged) | 1078 ± 5 | | 1 | |
| cpu_record | pair barrier+barrier | copy 4KiB; one barrier with both (merged) | 409.1 ± 3.93 | | 1 | |
| gpu | vkCmdDispatch | 1 group, alone (the +dispatch baseline) [trivial] | 145.8 ± 19.7 | | 1 | |
| cpu_record | vkCmdDispatch | 1 group, alone (the +dispatch baseline) [trivial] | 358 ± 27.1 | | 1 | |
| gpu | vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets [trivial] | 5.25 ± 0 | | 1 | |
| cpu_record | vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets [trivial] | 22.9 ± 0.168 | | 1 | |
| gpu | vkCmdClearAttachments | color, in pass | 14.76 | pixels: 0.0004253 | 2 | 0% |
| cpu_record | vkCmdClearAttachments | color, in pass | 152.9 | pixels: -3.466e-06 | 2 | 0% |
| gpu | pair clear+draw | pass(load op clear) + draw [trivial] | 4017 ± 587 | | 1 | |
| cpu_record | pair clear+draw | pass(load op clear) + draw [trivial] | 1155 ± 19.2 | | 1 | |
| gpu | reorder copies | copy A 64B; copy B 64B; barrier | 954.4 ± 1.33 | | 1 | |
| cpu_record | reorder copies | copy A 64B; copy B 64B; barrier | 427.6 ± 5.25 | | 1 | |
| gpu | vkCmdBindIndexBuffer | uint32, alternate offsets, +draw(3, 1px) [trivial] | 6.25 ± 0 | | 1 | |
| cpu_record | vkCmdBindIndexBuffer | uint32, alternate offsets, +draw(3, 1px) [trivial] | 43.37 ± 0.344 | | 1 | |
| gpu | vkCmdDrawIndexed | 98304 vertices, half the target [trivial, blend off, depth off] | 1.251e+04 ± 471 | | 1 | |
| cpu_record | vkCmdDrawIndexed | 98304 vertices, half the target [trivial, blend off, depth off] | 36.6 ± 0.0344 | | 1 | |
| gpu | pair clear+draw | clear-image + barriers + pass(load) + draw [trivial] | 6246 ± 49.9 | | 1 | |
| cpu_record | pair clear+draw | clear-image + barriers + pass(load) + draw [trivial] | 2090 ± 31.1 | | 1 | |
| gpu | vkCmdSetStencilReference | alternate values, +draw(3, 1px) [trivial dynamic] | 4.5 ± 0 | | 1 | |
| cpu_record | vkCmdSetStencilReference | alternate values, +draw(3, 1px) [trivial dynamic] | 54.42 ± 1.59 | | 1 | |
| gpu | vkCmdBeginRendering+End | only depth d32 1024, clear/store | 818.5 ± 15.3 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | only depth d32 1024, clear/store | 955.4 ± 60 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | execution only all->all, sync2 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | execution only all->all, sync2 | 118.1 ± 1.45 | | 1 | |
| gpu | pair dispatch+barrier | dispatch 64 groups of 64; barrier compute->compute [medium] | 926.8 ± 45.1 | | 1 | |
| cpu_record | pair dispatch+barrier | dispatch 64 groups of 64; barrier compute->compute [medium] | 769.6 ± 35.2 | | 1 | |
| gpu | vkCmdBindPipeline | compute, switch trivial<->medium [trivial|medium] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdBindPipeline | compute, switch trivial<->medium [trivial|medium] | 42.53 ± 0.916 | | 1 | |
| gpu | vkCmdSetColorBlendEnableEXT | alternate values, +draw(3, 1px) [trivial dynamic] | 5 ± 0 | | 1 | |
| cpu_record | vkCmdSetColorBlendEnableEXT | alternate values, +draw(3, 1px) [trivial dynamic] | 45.01 ± 0.464 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory compute->indirect+vertex-input, sync2 | 1540 ± 0.284 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory compute->indirect+vertex-input, sync2 | 289.3 ± 4.68 | | 1 | |
| gpu | vkCmdSetColorWriteMaskEXT | alternate values, +draw(3, 1px) [trivial dynamic] | 7.75 ± 0.107 | | 1 | |
| cpu_record | vkCmdSetColorWriteMaskEXT | alternate values, +draw(3, 1px) [trivial dynamic] | 46.86 ± 1.48 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory color-attachment->fragment, sync2 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory color-attachment->fragment, sync2 | 175.9 ± 2.61 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch state blend off<->on, +draw(3, 1px) [trivial] | 139.5 ± 0 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch state blend off<->on, +draw(3, 1px) [trivial] | 286.1 ± 2.36 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth, clear/store, +draw(3, half the target) | 4651 ± 84.6 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth, clear/store, +draw(3, half the target) | 1307 ± 25.8 | | 1 | |
| gpu | vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets, +draw(3, 1px) [trivial] | 6 ± 0 | | 1 | |
| cpu_record | vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets, +draw(3, 1px) [trivial] | 59.92 ± 0.288 | | 1 | |
| gpu | pair clear+draw | pass(load) + vkCmdClearAttachments + draw [trivial] | 4041 ± 583 | | 1 | |
| cpu_record | pair clear+draw | pass(load) + vkCmdClearAttachments + draw [trivial] | 1238 ± 19.9 | | 1 | |
| gpu | vkCmdSetDepthWriteEnable | alternate values, +draw(3, 1px) [trivial dynamic] | 4.75 ± 0 | | 1 | |
| cpu_record | vkCmdSetDepthWriteEnable | alternate values, +draw(3, 1px) [trivial dynamic] | 41.86 ± 0.946 | | 1 | |
| gpu | vkCmdPipelineBarrier | buffer 64MiB transfer->compute, sync1 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | buffer 64MiB transfer->compute, sync1 | 213.9 ± 1.34 | | 1 | |
| gpu | vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets [trivial] | 1.25 ± 0 | | 1 | |
| cpu_record | vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets [trivial] | 23.84 ± 0.825 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory transfer->transfer (same stage), sync2 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory transfer->transfer (same stage), sync2 | 173.4 ± 1.46 | | 1 | |
| gpu | vkCmdBlitImage | rgba16f, linear | 2.063e+04 | dst pixels: 0.01791 | 2 | 0% |
| cpu_record | vkCmdBlitImage | rgba16f, linear | 536.5 | dst pixels: 1.912e-05 | 2 | 0% |
| gpu | pair barrier+barrier | copy 4MiB; barrier t->t; barrier color->fragment (two calls) | 2.138e+04 ± 88.8 | | 1 | |
| cpu_record | pair barrier+barrier | copy 4MiB; barrier t->t; barrier color->fragment (two calls) | 718.8 ± 9.67 | | 1 | |
| gpu | vkCmdBindIndexBuffer | uint32, alternate offsets [trivial] | 2.75 ± 0 | | 1 | |
| cpu_record | vkCmdBindIndexBuffer | uint32, alternate offsets [trivial] | 14.74 ± 0.103 | | 1 | |
| gpu | vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate [trivial] | 5.25 ± 0.537 | | 1 | |
| cpu_record | vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate [trivial] | 20.8 ± 0.125 | | 1 | |
| gpu | pair dispatch+barrier | dispatch 1024 groups of 64; barrier compute->compute [medium] | 1658 ± 6.93 | | 1 | |
| cpu_record | pair dispatch+barrier | dispatch 1024 groups of 64; barrier compute->compute [medium] | 770 ± 10.7 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory transfer->fragment, sync1 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory transfer->fragment, sync1 | 219.1 ± 3.61 | | 1 | |
| gpu | vkCmdSetEvent/vkCmdWaitEvents | set+wait+reset, transfer->transfer, sync1 | 2216 ± 19.6 | | 1 | |
| cpu_record | vkCmdSetEvent/vkCmdWaitEvents | set+wait+reset, transfer->transfer, sync1 | 338.1 ± 12.9 | | 1 | |
| gpu | vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) [trivial dynamic] | 3.5 ± 0 | | 1 | |
| cpu_record | vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) [trivial dynamic] | 32.14 ± 0.318 | | 1 | |
| gpu | pair barrier+barrier | idle: barrier t->t; barrier color->fragment (two calls) | 0 ± 0 | | 1 | |
| cpu_record | pair barrier+barrier | idle: barrier t->t; barrier color->fragment (two calls) | 355.2 ± 3.18 | | 1 | |
| gpu | vkCmdSetBlendConstants | alternate values, +draw(3, 1px) [trivial dynamic] | 4.75 ± 0 | | 1 | |
| cpu_record | vkCmdSetBlendConstants | alternate values, +draw(3, 1px) [trivial dynamic] | 43.15 ± 0.873 | | 1 | |
| gpu | pair barrier+copy | copy 64B; barrier transfer->transfer | 947.5 ± 0.172 | | 1 | |
| cpu_record | pair barrier+copy | copy 64B; barrier transfer->transfer | 346.9 ± 3.65 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | buffer 256B transfer->transfer, sync2 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | buffer 256B transfer->transfer, sync2 | 176.1 ± 1.8 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory compute->compute (same stage), sync2 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory compute->compute (same stage), sync2 | 176.6 ± 3.43 | | 1 | |
| gpu | reorder copies | copy A 256KiB; barrier; copy B 256KiB; barrier | 3285 ± 17.4 | | 1 | |
| cpu_record | reorder copies | copy A 256KiB; barrier; copy B 256KiB; barrier | 950.5 ± 10.9 | | 1 | |
| gpu | vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets, +draw(3, 1px) [trivial] | 6 ± 0.0516 | | 1 | |
| cpu_record | vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets, +draw(3, 1px) [trivial] | 55.15 ± 1.22 | | 1 | |
| gpu | vkCmdSetEvent/vkCmdWaitEvents | set+wait, transfer->transfer, sync1 | 813.2 ± 2.01 | | 1 | |
| cpu_record | vkCmdSetEvent/vkCmdWaitEvents | set+wait, transfer->transfer, sync1 | 285.9 ± 20 | | 1 | |
| gpu | vkCmdSetDepthBias | alternate values [trivial dynamic] | 2 ± 0.0516 | | 1 | |
| cpu_record | vkCmdSetDepthBias | alternate values [trivial dynamic] | 15.91 ± 0.4 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory transfer->transfer (same stage), sync1 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory transfer->transfer (same stage), sync1 | 220.6 ± 3.04 | | 1 | |
| gpu | vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets, +draw(3, 1px) [trivial] | 6 ± 0.107 | | 1 | |
| cpu_record | vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets, +draw(3, 1px) [trivial] | 61.28 ± 1.29 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | buffer 64MiB transfer->compute, sync2 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | buffer 64MiB transfer->compute, sync2 | 176 ± 2.12 | | 1 | |
| gpu | pair barrier+copy | copy 4MiB; barrier transfer->transfer | 2.136e+04 ± 12.3 | | 1 | |
| cpu_record | pair barrier+copy | copy 4MiB; barrier transfer->transfer | 528.9 ± 5.56 | | 1 | |
| gpu | pair barrier+barrier | copy 4MiB; one barrier with both (merged) | 2.136e+04 ± 26.7 | | 1 | |
| cpu_record | pair barrier+barrier | copy 4MiB; one barrier with both (merged) | 600.2 ± 5.08 | | 1 | |
| gpu | vkCmdSetStencilReference | alternate values [trivial dynamic] | 2 ± 0 | | 1 | |
| cpu_record | vkCmdSetStencilReference | alternate values [trivial dynamic] | 23 ± 0.679 | | 1 | |
| gpu | pair barrier+barrier | idle: one barrier with both (merged) | 0 ± 0 | | 1 | |
| cpu_record | pair barrier+barrier | idle: one barrier with both (merged) | 231.6 ± 2.26 | | 1 | |
| gpu | reorder copies | copy A 64B; barrier; copy B 64B; barrier | 946.9 ± 2.23 | | 1 | |
| cpu_record | reorder copies | copy A 64B; barrier; copy B 64B; barrier | 620.3 ± 4.37 | | 1 | |
| gpu | pair barrier+barrier | copy 4KiB; barrier t->t; barrier color->fragment (two calls) | 1078 ± 7.27 | | 1 | |
| cpu_record | pair barrier+barrier | copy 4KiB; barrier t->t; barrier color->fragment (two calls) | 533 ± 1.91 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, clear/store | 1261 ± 94.4 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, clear/store | 1225 ± 6.21 | | 1 | |
| gpu | vkCmdSetScissor | alternate values, +draw(3, 1px) [trivial dynamic] | 4.25 ± 0 | | 1 | |
| cpu_record | vkCmdSetScissor | alternate values, +draw(3, 1px) [trivial dynamic] | 47.5 ± 0.31 | | 1 | |
| gpu | vkCmdBindDescriptorSets | compute, 1 set, alternate [trivial] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdBindDescriptorSets | compute, 1 set, alternate [trivial] | 28.93 ± 0.219 | | 1 | |
| gpu | vkCmdSetViewport | alternate values, +draw(3, 1px) [trivial dynamic] | 7 ± 0 | | 1 | |
| cpu_record | vkCmdSetViewport | alternate values, +draw(3, 1px) [trivial dynamic] | 126.2 ± 0.477 | | 1 | |
| gpu | vkCmdBindPipeline | compute, same pipeline again [trivial] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdBindPipeline | compute, same pipeline again [trivial] | 41.01 ± 1.07 | | 1 | |
| gpu | vkCmdPipelineBarrier | image 1024 rgba8 color-attachment<->shader-read, sync1 | 0 ± 0 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 1024 rgba8 color-attachment<->shader-read, sync1 | 211.2 ± 4.23 | | 1 | |
| gpu | vkCmdSetEvent2/vkCmdWaitEvents2 | set, transfer->transfer, sync2 | 818 ± 2.08 | | 1 | |
| cpu_record | vkCmdSetEvent2/vkCmdWaitEvents2 | set, transfer->transfer, sync2 | 70.18 ± 1.78 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth, dontcare/store, +draw(3, half the target) | 3510 ± 53.6 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth, dontcare/store, +draw(3, half the target) | 986 ± 19.8 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch shaders trivial<->medium, +draw(3, 1px) [trivial|medium] | 147.2 ± 1.18 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch shaders trivial<->medium, +draw(3, 1px) [trivial|medium] | 284.5 ± 1.25 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch shaders trivial<->medium [trivial|medium] | 130.8 ± 0.537 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch shaders trivial<->medium [trivial|medium] | 250.8 ± 0.666 | | 1 | |
| gpu | vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets [trivial] | 5.25 ± 0.107 | | 1 | |
| cpu_record | vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets [trivial] | 31.02 ± 0.335 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory all->all, sync2 | 1540 ± 0.146 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory all->all, sync2 | 293.1 ± 3.17 | | 1 | |
| gpu | vkCmdSetCullMode | alternate values, +draw(3, 1px) [trivial dynamic] | 4.25 ± 0.0559 | | 1 | |
| cpu_record | vkCmdSetCullMode | alternate values, +draw(3, 1px) [trivial dynamic] | 43.8 ± 1.15 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory compute->indirect+vertex-input, sync1 | 1539 ± 0.615 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory compute->indirect+vertex-input, sync1 | 334.1 ± 2.86 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth, load/store, +draw(3, half the target) | 3532 ± 55.7 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth, load/store, +draw(3, half the target) | 975.7 ± 33.2 | | 1 | |
| gpu | vkCmdSetFrontFace | alternate values, +draw(3, 1px) [trivial dynamic] | 3.75 ± 0.107 | | 1 | |
| cpu_record | vkCmdSetFrontFace | alternate values, +draw(3, 1px) [trivial dynamic] | 41.42 ± 0.469 | | 1 | |
| cpu | vkQueueSubmit | empty | 1994 ± 5.38 | command buffers: 54.62 ± 0.347 | 7 | 1% |
| cpu | vkQueueSubmit | fill64 | 2000 ± 8.65 | command buffers: 54.28 ± 0.557 | 7 | 1% |
| cpu | vkQueueSubmit2 | empty | 2017 ± 19.6 | command buffers: 52.46 ± 1.25 | 7 | 2% |
| cpu | vkQueueSubmit2 | fill64 | 2014 ± 9.28 | command buffers: 50.85 ± 0.582 | 7 | 1% |
| cpu | vkQueueSubmit2 | 1 command buffer empty, timeline signal | 2016 ± 36.5 | | 1 | |
| cpu | vkWaitForFences | signaled fence | 77.51 ± 1.18 | | 1 | |
| cpu | vkGetFenceStatus | signaled fence | 28.6 ± 3.87 | | 1 | |
| cpu | vkResetFences | unsignaled fence | 6.66 ± 0.83 | | 1 | |
| cpu | vkGetSemaphoreCounterValue | timeline | 30.83 ± 0.168 | | 1 | |
| cpu | vkWaitSemaphores | value reached | 41.77 ± 0.335 | | 1 | |
| cpu | vkSignalSemaphore | host signal | 5032 ± 26.7 | | 1 | |
| cpu | vkWaitForFences | submit+wait round trip | 2.795e+04 ± 718 | | 1 | |
| cpu | vkWaitSemaphores | submit+wait round trip | 2.783e+04 ± 5.73e+03 | | 1 | |
| cpu | vkQueueWaitIdle | submit+wait round trip | 2.806e+04 ± 5.74e+03 | | 1 | |
