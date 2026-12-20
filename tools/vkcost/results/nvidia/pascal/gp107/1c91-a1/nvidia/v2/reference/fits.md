| metric | command | group | A | per category | points | worst residual |
|---|---|---|---|---|---|---|
| gpu | vkCmdClearColorImage | color | -2072 ± 31.9 | bytes: 0.01094 ± 0.000106 | 5 | 3% |
| cpu_record | vkCmdClearColorImage | color | 615.2 ± 86.3 | bytes: 1.498e-05 ± 4.96e-06 | 5 | 23% |
| gpu | vkCmdBindDescriptorSets | alone | 1.5 ± 3.5e-14 | sets: 29.5 ± 2.06e-14 | 4 | 0% |
| cpu_record | vkCmdBindDescriptorSets | alone | 17.97 ± 2.24 | sets: 11.69 ± 1.06 | 4 | 6% |
| gpu | vkCmdDraw | trivial, blend on, depth on | 5.028 ± 0.897 | vertices: 0.3247 ± 0.0246; pixels: 0.09616 ± 0.00939 | 8 | 23% |
| cpu_record | vkCmdDraw | trivial, blend on, depth on | 44.24 ± 7.71 | vertices: 3.205e-05 ± 2.03e-05; pixels: 8.097e-05 ± 3.09e-05 | 8 | 50% |
| gpu | vkCmdDraw | medium, blend off, depth on | 5.008 ± 1.66 | vertices: 0.3315 ± 0.0481; pixels: 0.1888 ± 0.0343 | 8 | 37% |
| cpu_record | vkCmdDraw | medium, blend off, depth on | 44.67 ± 7.39 | vertices: 3.994e-05 ± 2.11e-05; pixels: 0.000105 ± 3.24e-05 | 8 | 49% |
| gpu | vkCmdBindDescriptorSets | compute, 1 set, alternate, +dispatch(1) [trivial] | 180 ± 3.98 | | 1 | |
| cpu_record | vkCmdBindDescriptorSets | compute, 1 set, alternate, +dispatch(1) [trivial] | 300.2 ± 11.1 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image 1024 rgba8 color-attachment<->shader-read, sync2 | -0.02 ± 0.0086 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 1024 rgba8 color-attachment<->shader-read, sync2 | 195.8 ± 3.96 | | 1 | |
| gpu | vkCmdBeginRenderPass+End | dontcare/store | 43.56 | color attachments: 4.68 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | dontcare/store | 636.3 | color attachments: 143.2 | 2 | 0% |
| gpu | vkCmdCopyBufferToImage | rgba8, src host-visible | 15.62 ± 12.4 | bytes: 0.0223 ± 0.0095 | 6 | 85% |
| cpu_record | vkCmdCopyBufferToImage | rgba8, src host-visible | 286.4 ± 41.7 | bytes: 1.925e-05 ± 6.72e-06 | 6 | 55% |
| gpu | vkCmdDrawIndirect | 1px | 19.03 ± 3.22 | draws: 8.042 ± 0.732 | 4 | 13% |
| cpu_record | vkCmdDrawIndirect | 1px | 46.74 ± 1.35 | draws: 0.2509 ± 0.0496 | 4 | 5% |
| gpu | vkCmdDraw | trivial, blend off, depth on | 5.032 ± 0.858 | vertices: 0.3236 ± 0.0237; pixels: 0.1045 ± 0.00972 | 8 | 20% |
| cpu_record | vkCmdDraw | trivial, blend off, depth on | 43.87 ± 6.79 | vertices: 2.285e-05 ± 1.57e-05; pixels: 7.824e-05 ± 2.62e-05 | 8 | 43% |
| gpu | vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->transfer-src, sync1 | -0.02 ± 0.0086 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->transfer-src, sync1 | 236.8 ± 2.73 | | 1 | |
| gpu | vkCmdDraw | heavy, blend off, depth on | 4.955 ± 2.06 | vertices: 0.3484 ± 0.067; pixels: 1.512 ± 0.292 | 8 | 59% |
| cpu_record | vkCmdDraw | heavy, blend off, depth on | 43.42 ± 6.73 | vertices: 7.527e-05 ± 2.82e-05; pixels: 0.0001764 ± 4.08e-05 | 8 | 39% |
| gpu | vkCmdBeginRendering+End | clear/dontcare | -997.5 ± 372 | color attachments: 4.586e+04 ± 223 | 4 | 1% |
| cpu_record | vkCmdBeginRendering+End | clear/dontcare | 1239 ± 167 | color attachments: 472.6 ± 73.5 | 4 | 6% |
| gpu | vkCmdDispatch | heavy | 132.1 ± 3.81 | groups of 64: 66.73 ± 0.732 | 4 | 2% |
| cpu_record | vkCmdDispatch | heavy | 296.2 ± 46.9 | groups of 64: 0.03009 ± 0.0124 | 4 | 28% |
| gpu | vkCmdBeginRendering+End | only depth d32 1024, load/store | 49.74 ± 0.297 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | only depth d32 1024, load/store | 976.8 ± 21.5 | | 1 | |
| gpu | vkCmdCopyBuffer | src host-visible | 9.55 ± 6.62 | bytes: 0.01713 ± 0.00701 | 6 | 89% |
| cpu_record | vkCmdCopyBuffer | src host-visible | 135.6 ± 36.6 | bytes: 2.633e-05 ± 1.34e-05 | 6 | 76% |
| gpu | vkCmdPipelineBarrier | image 1024 rgba8 undefined->color-attachment (discard), sync1 | 4.494e+04 ± 6.01 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 1024 rgba8 undefined->color-attachment (discard), sync1 | 1373 ± 46.6 | | 1 | |
| gpu | vkCmdDraw | heavy, blend on, depth off | 4.954 ± 2.06 | vertices: 0.3489 ± 0.067; pixels: 1.503 ± 0.291 | 8 | 59% |
| cpu_record | vkCmdDraw | heavy, blend on, depth off | 43.36 ± 6.48 | vertices: 2.806e-05 ± 1.64e-05; pixels: 0.0001989 ± 3.77e-05 | 8 | 46% |
| gpu | vkCmdBeginRenderPass+End | clear/dontcare | -1117 | color attachments: 4.606e+04 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | clear/dontcare | 1094 | color attachments: 339.1 | 2 | 0% |
| gpu | vkCmdPipelineBarrier2 | memory transfer->fragment, sync2 | -0.02 ± 0.0086 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory transfer->fragment, sync2 | 257.5 ± 1.04 | | 1 | |
| gpu | vkCmdSetEvent2/vkCmdWaitEvents2 | reset, transfer->transfer, sync2 | 825.2 ± 0.899 | | 1 | |
| cpu_record | vkCmdSetEvent2/vkCmdWaitEvents2 | reset, transfer->transfer, sync2 | 110.6 ± 7.8 | | 1 | |
| gpu | vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait, transfer->transfer, sync2 | 1079 ± 0.813 | | 1 | |
| cpu_record | vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait, transfer->transfer, sync2 | 580.7 ± 4.59 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | buffer barriers | -0.02 ± 6.06e-18 | buffer barriers: 0 ± 7.34e-19 | 5 | 0% |
| cpu_record | vkCmdPipelineBarrier2 | buffer barriers | 223.3 ± 3.35 | buffer barriers: 33.8 ± 0.716 | 5 | 2% |
| gpu | vkCmdDraw | trivial, blend off, depth off | 5.026 ± 0.572 | vertices: 0.3256 ± 0.0153; pixels: 0.0468 ± 0.0031 | 8 | 12% |
| cpu_record | vkCmdDraw | trivial, blend off, depth off | 43.65 ± 7.12 | vertices: 4.489e-05 ± 1.99e-05; pixels: 5.869e-05 ± 2.57e-05 | 8 | 47% |
| gpu | pair copy+copy | one call, two regions | 18.15 ± 1.54 | bytes: 0.02225 ± 0.000971 | 4 | 8% |
| cpu_record | pair copy+copy | one call, two regions | 183.8 ± 61.2 | bytes: 0.0001536 ± 8.29e-05 | 4 | 70% |
| gpu | vkCmdBindDescriptorSets | +draw | 30.11 ± 0.0719 | sets: 29.66 ± 0.0355 | 4 | 0% |
| cpu_record | vkCmdBindDescriptorSets | +draw | 59.48 ± 2.73 | sets: 10.58 ± 1.12 | 4 | 3% |
| gpu | vkCmdBeginRendering+End | load/store | 43.21 ± 0.177 | color attachments: 4.945 ± 0.07 | 4 | 0% |
| cpu_record | vkCmdBeginRendering+End | load/store | 827.8 ± 11.2 | color attachments: 171 ± 4.64 | 4 | 1% |
| gpu | vkCmdBeginRendering+End | dontcare/dontcare | -184.8 ± 138 | color attachments: 3108 ± 84 | 4 | 3% |
| cpu_record | vkCmdBeginRendering+End | dontcare/dontcare | 1118 ± 35 | color attachments: 217.2 ± 14.4 | 4 | 2% |
| gpu | vkCmdCopyBuffer | src device-local | 9.077 ± 2.5 | bytes: 0.01801 ± 0.00229 | 6 | 34% |
| cpu_record | vkCmdCopyBuffer | src device-local | 135.6 ± 36.9 | bytes: 1.743e-05 ± 9.51e-06 | 6 | 77% |
| gpu | vkCmdSetDepthCompareOp | alternate values, +draw(3, 1px) [trivial dynamic] | 6.5 ± 0.107 | | 1 | |
| cpu_record | vkCmdSetDepthCompareOp | alternate values, +draw(3, 1px) [trivial dynamic] | 71.61 ± 1.56 | | 1 | |
| gpu | vkCmdDraw | medium, blend on, depth on | 4.998 ± 1.61 | vertices: 0.3345 ± 0.0466; pixels: 0.173 ± 0.0305 | 8 | 38% |
| cpu_record | vkCmdDraw | medium, blend on, depth on | 43.38 ± 6.98 | vertices: 7.294e-05 ± 2.57e-05; pixels: 9.425e-05 ± 3.04e-05 | 8 | 46% |
| gpu | pair barrier+copy | copy 256KiB; barrier transfer->transfer | 4373 ± 35.1 | | 1 | |
| cpu_record | pair barrier+copy | copy 256KiB; barrier transfer->transfer | 800.1 ± 8.49 | | 1 | |
| gpu | vkCmdSetColorWriteMaskEXT | alternate values [trivial dynamic] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdSetColorWriteMaskEXT | alternate values [trivial dynamic] | 19.72 ± 2.03 | | 1 | |
| gpu | vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->general, sync1 | -0.02 ± 0.0043 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 4096 rgba8 transfer-dst<->general, sync1 | 238.1 ± 3.07 | | 1 | |
| gpu | vkCmdDraw | trivial, blend on, depth off | 5.053 ± 0.746 | vertices: 0.3168 ± 0.0197; pixels: 0.04453 ± 0.00396 | 8 | 17% |
| cpu_record | vkCmdDraw | trivial, blend on, depth off | 45.87 ± 8.61 | vertices: 8.949e-06 ± 1.87e-05; pixels: 6.806e-05 ± 3.27e-05 | 8 | 50% |
| gpu | vkCmdDraw | medium, blend on, depth off | 4.985 ± 1.38 | vertices: 0.3387 ± 0.0394; pixels: 0.1166 ± 0.0177 | 8 | 31% |
| cpu_record | vkCmdDraw | medium, blend on, depth off | 43.49 ± 6.84 | vertices: 7.151e-05 ± 2.52e-05; pixels: 9.897e-05 ± 3.03e-05 | 8 | 46% |
| gpu | vkCmdDraw | heavy, blend off, depth off | 4.957 ± 2.06 | vertices: 0.3478 ± 0.0667; pixels: 1.507 ± 0.291 | 8 | 59% |
| cpu_record | vkCmdDraw | heavy, blend off, depth off | 43.01 ± 6.94 | vertices: 2.986e-05 ± 1.79e-05; pixels: 0.0001969 ± 4.02e-05 | 8 | 52% |
| gpu | vkCmdBeginRenderPass+End | load/store | 46.82 | color attachments: 4.72 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | load/store | 638.6 | color attachments: 142.5 | 2 | 0% |
| gpu | vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) [trivial] | 6 ± 0.0516 | | 1 | |
| cpu_record | vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) [trivial] | 34.97 ± 0.0473 | | 1 | |
| gpu | vkCmdPushConstants | alone | 23 ± 0.776 | bytes: 0.205 ± 0.0161 | 4 | 4% |
| cpu_record | vkCmdPushConstants | alone | 57.48 ± 1.23 | bytes: -0.01389 ± 0.017 | 4 | 3% |
| gpu | vkCmdSetDepthBias | alternate values, +draw(3, 1px) [trivial dynamic] | 9.5 ± 0.43 | | 1 | |
| cpu_record | vkCmdSetDepthBias | alternate values, +draw(3, 1px) [trivial dynamic] | 53.63 ± 0.185 | | 1 | |
| gpu | vkCmdBlitImage | rgba8, nearest | 6.152e+04 ± 11.6 | | 1 | |
| cpu_record | vkCmdBlitImage | rgba8, nearest | 1229 ± 17.8 | | 1 | |
| gpu | vkCmdBeginRendering+End | load/dontcare | -309.9 ± 43.9 | color attachments: 3250 ± 27 | 4 | 1% |
| cpu_record | vkCmdBeginRendering+End | load/dontcare | 1115 ± 33.9 | color attachments: 218.6 ± 13.9 | 4 | 2% |
| gpu | vkCmdBindVertexBuffers | 1 binding, alternate buffers, +draw(3, 1px) [trivial] | 18.5 ± 0.107 | | 1 | |
| cpu_record | vkCmdBindVertexBuffers | 1 binding, alternate buffers, +draw(3, 1px) [trivial] | 59.19 ± 1.27 | | 1 | |
| gpu | vkCmdBeginRenderPass+End | clear/store | 85.28 | color attachments: 4.492e+04 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | clear/store | 956.1 | color attachments: 443.1 | 2 | 0% |
| gpu | pair clear+draw | pass(load) + draw [trivial] | 2.266e+04 ± 8.76 | | 1 | |
| cpu_record | pair clear+draw | pass(load) + draw [trivial] | 1687 ± 2.41 | | 1 | |
| gpu | vkCmdPipelineBarrier | image 1024 d32 depth-attachment<->shader-read, sync1 | -0.02 ± 0.0043 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 1024 d32 depth-attachment<->shader-read, sync1 | 239.3 ± 1.39 | | 1 | |
| gpu | vkCmdSetDepthTestEnable | alternate values [trivial dynamic] | 1.25 ± 0 | | 1 | |
| cpu_record | vkCmdSetDepthTestEnable | alternate values [trivial dynamic] | 40.18 ± 1.72 | | 1 | |
| gpu | pair barrier+copy | copy 4KiB; barrier transfer->transfer | 717.8 ± 1.97 | | 1 | |
| cpu_record | pair barrier+copy | copy 4KiB; barrier transfer->transfer | 310.2 ± 4.16 | | 1 | |
| gpu | pair barrier+barrier | copy 256KiB; one barrier with both (merged) | 4365 ± 24.5 | | 1 | |
| cpu_record | pair barrier+barrier | copy 256KiB; one barrier with both (merged) | 939.9 ± 5.6 | | 1 | |
| gpu | vkCmdDraw | heavy, blend on, depth on | 4.957 ± 2.07 | vertices: 0.3477 ± 0.0671; pixels: 1.505 ± 0.292 | 8 | 59% |
| cpu_record | vkCmdDraw | heavy, blend on, depth on | 43.17 ± 6.87 | vertices: 2.807e-05 ± 1.75e-05; pixels: 0.0001964 ± 3.99e-05 | 8 | 50% |
| gpu | pair copy+copy | two calls, disjoint | 18.16 ± 1.46 | bytes: 0.02231 ± 0.00092 | 4 | 8% |
| cpu_record | pair copy+copy | two calls, disjoint | 203.8 ± 65.1 | bytes: 0.0001556 ± 8.21e-05 | 4 | 68% |
| gpu | vkCmdPipelineBarrier2 | image 1024 rgba8 undefined->color-attachment (discard), sync2 | 4.494e+04 ± 6.34 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 1024 rgba8 undefined->color-attachment (discard), sync2 | 1270 ± 23 | | 1 | |
| gpu | vkCmdSetEvent/vkCmdWaitEvents | set, transfer->transfer, sync1 | 825.5 ± 2.19 | | 1 | |
| cpu_record | vkCmdSetEvent/vkCmdWaitEvents | set, transfer->transfer, sync1 | 92.37 ± 1.62 | | 1 | |
| gpu | vkCmdSetDepthWriteEnable | alternate values [trivial dynamic] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdSetDepthWriteEnable | alternate values [trivial dynamic] | 17.03 ± 0.043 | | 1 | |
| gpu | vkCmdDrawIndirect | half the target | 23.99 ± 0.764 | draws: 2.263e+04 ± 0.394 | 4 | 0% |
| cpu_record | vkCmdDrawIndirect | half the target | 108.8 ± 14.9 | draws: 1.692 ± 0.685 | 4 | 17% |
| gpu | vkCmdDispatch | trivial | 165.3 ± 13.7 | groups of 64: 2.656 ± 0.164 | 4 | 9% |
| cpu_record | vkCmdDispatch | trivial | 259.6 ± 21.8 | groups of 64: 0.01116 ± 0.004 | 4 | 18% |
| gpu | vkCmdSetScissor | alternate values [trivial dynamic] | 0 ± 0.107 | | 1 | |
| cpu_record | vkCmdSetScissor | alternate values [trivial dynamic] | 24.5 ± 0.0602 | | 1 | |
| gpu | reorder copies | copy A 4KiB; barrier; copy B 4KiB; barrier | 865.1 ± 3.37 | | 1 | |
| cpu_record | reorder copies | copy A 4KiB; barrier; copy B 4KiB; barrier | 527.5 ± 7.39 | | 1 | |
| gpu | vkCmdSetColorBlendEnableEXT | alternate values [trivial dynamic] | 0.62 ± 0.43 | | 1 | |
| cpu_record | vkCmdSetColorBlendEnableEXT | alternate values [trivial dynamic] | 36.18 ± 8.77 | | 1 | |
| gpu | vkCmdBlitImage | rgba32f, linear | 1.875e+05 | dst pixels: 0.2002 | 2 | 0% |
| cpu_record | vkCmdBlitImage | rgba32f, linear | 1449 | dst pixels: 0.0006455 | 2 | 0% |
| gpu | vkCmdDraw | medium, blend off, depth off | 5 ± 1.68 | vertices: 0.3338 ± 0.0479; pixels: 0.1302 ± 0.0246 | 8 | 44% |
| cpu_record | vkCmdDraw | medium, blend off, depth off | 43.5 ± 7.17 | vertices: 4.602e-05 ± 2.09e-05; pixels: 9.057e-05 ± 2.98e-05 | 8 | 48% |
| gpu | vkCmdBindVertexBuffers | 1 binding, alternate buffers [trivial] | 11.38 ± 0.215 | | 1 | |
| cpu_record | vkCmdBindVertexBuffers | 1 binding, alternate buffers [trivial] | 21.12 ± 7.03 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image barriers | -0.02 ± 1.34e-17 | image barriers: 3.469e-18 ± 5.08e-18 | 3 | 0% |
| cpu_record | vkCmdPipelineBarrier2 | image barriers | 122.4 ± 0.173 | image barriers: 65.27 ± 0.0872 | 3 | 0% |
| gpu | pair dispatch+barrier | dispatch 1 groups of 64; barrier compute->compute [medium] | 1017 ± 15.4 | | 1 | |
| cpu_record | pair dispatch+barrier | dispatch 1 groups of 64; barrier compute->compute [medium] | 784.3 ± 5.35 | | 1 | |
| gpu | pair clear+draw | pass(load op clear), no draw [trivial] | 4.503e+04 ± 6.13 | | 1 | |
| cpu_record | pair clear+draw | pass(load op clear), no draw [trivial] | 1884 ± 29 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch state depth off<->on, +draw(3, 1px) [trivial] | 215.2 ± 1.02 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch state depth off<->on, +draw(3, 1px) [trivial] | 367.2 ± 3.47 | | 1 | |
| gpu | vkCmdSetEvent/vkCmdWaitEvents | reset, transfer->transfer, sync1 | 825 ± 0.959 | | 1 | |
| cpu_record | vkCmdSetEvent/vkCmdWaitEvents | reset, transfer->transfer, sync1 | 93.07 ± 1.57 | | 1 | |
| gpu | vkCmdBlitImage | rgba8, linear | 4.776e+04 | dst pixels: 0.05252 | 2 | 0% |
| cpu_record | vkCmdBlitImage | rgba8, linear | 1212 | dst pixels: 0.0002829 | 2 | 0% |
| gpu | vkCmdBeginRendering+End | dontcare/store | 44.03 ± 0.506 | color attachments: 4.721 ± 0.199 | 4 | 1% |
| cpu_record | vkCmdBeginRendering+End | dontcare/store | 833.8 ± 7.58 | color attachments: 167.4 ± 3.13 | 4 | 1% |
| gpu | vkCmdBeginRenderPass+End | load/dontcare | 21.31 | color attachments: 3106 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | load/dontcare | 861.1 | color attachments: 190.1 | 2 | 0% |
| gpu | vkCmdPipelineBarrier | memory color-attachment->fragment, sync1 | -0.02 ± 0.0086 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory color-attachment->fragment, sync1 | 293.6 ± 0.985 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->general, sync2 | -0.02 ± 0.0043 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->general, sync2 | 196 ± 1.74 | | 1 | |
| gpu | vkCmdDispatch | medium | 156.4 ± 22.6 | groups of 64: 2.575 ± 0.273 | 4 | 16% |
| cpu_record | vkCmdDispatch | medium | 259.4 ± 21.6 | groups of 64: 0.01125 ± 0.00398 | 4 | 18% |
| gpu | vkCmdCopyBufferToImage | rgba8, src device-local | 15.48 ± 4.29 | bytes: 0.02199 ± 0.00263 | 6 | 33% |
| cpu_record | vkCmdCopyBufferToImage | rgba8, src device-local | 287.6 ± 40.5 | bytes: 1.149e-05 ± 4.51e-06 | 6 | 53% |
| gpu | reorder copies | copy A 4MiB; copy B 4MiB; barrier | 1.967e+05 ± 46.8 | | 1 | |
| cpu_record | reorder copies | copy A 4MiB; copy B 4MiB; barrier | 1908 ± 156 | | 1 | |
| gpu | reorder copies | copy A 256KiB; copy B 256KiB; barrier | 7983 ± 16.4 | | 1 | |
| cpu_record | reorder copies | copy A 256KiB; copy B 256KiB; barrier | 1242 ± 9.39 | | 1 | |
| gpu | vkCmdSetFrontFace | alternate values [trivial dynamic] | 0 ± 0.0043 | | 1 | |
| cpu_record | vkCmdSetFrontFace | alternate values [trivial dynamic] | 16.87 ± 0.0516 | | 1 | |
| gpu | vkCmdBeginRendering+End | clear/store | 92.28 ± 29.8 | color attachments: 4.491e+04 ± 17.7 | 4 | 0% |
| cpu_record | vkCmdBeginRendering+End | clear/store | 1222 ± 169 | color attachments: 525.1 ± 75.5 | 4 | 7% |
| gpu | vkCmdSetDepthCompareOp | alternate values [trivial dynamic] | 1.25 ± 0 | | 1 | |
| cpu_record | vkCmdSetDepthCompareOp | alternate values [trivial dynamic] | 38.63 ± 10.8 | | 1 | |
| gpu | vkCmdDrawIndexed | 3 vertices, 1px [trivial, blend off, depth off] | 7 ± 0.322 | | 1 | |
| cpu_record | vkCmdDrawIndexed | 3 vertices, 1px [trivial, blend off, depth off] | 31.9 ± 0.228 | | 1 | |
| gpu | pair dispatch+barrier | dispatch 16 groups of 64; barrier compute->compute [medium] | 1090 ± 24.2 | | 1 | |
| cpu_record | pair dispatch+barrier | dispatch 16 groups of 64; barrier compute->compute [medium] | 782.5 ± 7.63 | | 1 | |
| gpu | pair barrier+barrier | copy 64B; barrier t->t; barrier color->fragment (two calls) | 687.6 ± 2.91 | | 1 | |
| cpu_record | pair barrier+barrier | copy 64B; barrier t->t; barrier color->fragment (two calls) | 436.1 ± 4.66 | | 1 | |
| gpu | vkCmdDrawIndexedIndirect | 1px | 17.07 ± 2.14 | draws: 10.54 ± 0.575 | 4 | 8% |
| cpu_record | vkCmdDrawIndexedIndirect | 1px | 48.61 ± 1.47 | draws: 0.2644 ± 0.0543 | 4 | 5% |
| gpu | pair barrier+barrier | copy 64B; one barrier with both (merged) | 688.5 ± 0.525 | | 1 | |
| cpu_record | pair barrier+barrier | copy 64B; one barrier with both (merged) | 412.5 ± 5.55 | | 1 | |
| gpu | vkCmdPipelineBarrier | buffer 256B transfer->transfer, sync1 | -0.02 ± 0.0086 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | buffer 256B transfer->transfer, sync1 | 295.7 ± 1.64 | | 1 | |
| gpu | vkCmdBeginRenderPass+End | dontcare/dontcare | 225 | color attachments: 2974 | 2 | 0% |
| cpu_record | vkCmdBeginRenderPass+End | dontcare/dontcare | 861.3 | color attachments: 189.6 | 2 | 0% |
| gpu | vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait+reset, transfer->transfer, sync2 | 1930 ± 1.68 | | 1 | |
| cpu_record | vkCmdSetEvent2/vkCmdWaitEvents2 | set+wait+reset, transfer->transfer, sync2 | 773.5 ± 4.16 | | 1 | |
| gpu | reorder copies | copy A 4KiB; copy B 4KiB; barrier | 865.8 ± 3.29 | | 1 | |
| cpu_record | reorder copies | copy A 4KiB; copy B 4KiB; barrier | 413.5 ± 6.43 | | 1 | |
| gpu | vkCmdPipelineBarrier | buffer 64MiB transfer->transfer, sync1 | -0.02 ± 0.0086 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | buffer 64MiB transfer->transfer, sync1 | 295.9 ± 1.2 | | 1 | |
| gpu | vkCmdBindPipeline | compute, switch trivial<->medium, +dispatch(1) [trivial|medium] | 179.5 ± 4.89 | | 1 | |
| cpu_record | vkCmdBindPipeline | compute, switch trivial<->medium, +dispatch(1) [trivial|medium] | 347.9 ± 2.13 | | 1 | |
| gpu | vkCmdBlitImage | rgba8->rgba16f, linear | 1.517e+05 ± 13.1 | | 1 | |
| cpu_record | vkCmdBlitImage | rgba8->rgba16f, linear | 1376 ± 143 | | 1 | |
| gpu | vkCmdSetDepthTestEnable | alternate values, +draw(3, 1px) [trivial dynamic] | 7.5 ± 0.215 | | 1 | |
| cpu_record | vkCmdSetDepthTestEnable | alternate values, +draw(3, 1px) [trivial dynamic] | 76.14 ± 2.7 | | 1 | |
| gpu | vkCmdDrawIndexedIndirect | half the target | 20.73 ± 1.09 | draws: 2.263e+04 ± 0.564 | 4 | 0% |
| cpu_record | vkCmdDrawIndexedIndirect | half the target | 110.1 ± 11 | draws: 1.803 ± 0.525 | 4 | 16% |
| gpu | vkCmdBindPipeline | graphics, switch state blend off<->on [trivial] | 187.5 ± 7.63 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch state blend off<->on [trivial] | 308.2 ± 3.68 | | 1 | |
| gpu | reorder copies | copy A 4MiB; barrier; copy B 4MiB; barrier | 1.968e+05 ± 36.5 | | 1 | |
| cpu_record | reorder copies | copy A 4MiB; barrier; copy B 4MiB; barrier | 2092 ± 43.4 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory all->all, sync1 | 1794 ± 1.76 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory all->all, sync1 | 491.1 ± 7.14 | | 1 | |
| gpu | vkCmdDispatchIndirect | 64 groups of 64 [trivial] | 349.8 ± 6.23 | | 1 | |
| cpu_record | vkCmdDispatchIndirect | 64 groups of 64 [trivial] | 298 ± 1.35 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch state depth off<->on [trivial] | 185.8 ± 3.44 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch state depth off<->on [trivial] | 311.6 ± 3.63 | | 1 | |
| gpu | vkCmdSetBlendConstants | alternate values [trivial dynamic] | -0.25 ± 0 | | 1 | |
| cpu_record | vkCmdSetBlendConstants | alternate values [trivial dynamic] | 19.05 ± 0.0215 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image 1024 d32 depth-attachment<->shader-read, sync2 | -0.02 ± 0.0043 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 1024 d32 depth-attachment<->shader-read, sync2 | 196.1 ± 2.65 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, same pipeline again, +draw(3, 1px) [trivial] | 6 ± 0.0516 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, same pipeline again, +draw(3, 1px) [trivial] | 70.06 ± 1.32 | | 1 | |
| gpu | vkCmdClearAttachments | depth, in pass | 4.495e+04 ± 8.7 | | 1 | |
| cpu_record | vkCmdClearAttachments | depth, in pass | 462.5 ± 35.9 | | 1 | |
| gpu | vkCmdBindPipeline | compute, same pipeline again, +dispatch(1) [trivial] | 177.5 ± 3.12 | | 1 | |
| cpu_record | vkCmdBindPipeline | compute, same pipeline again, +dispatch(1) [trivial] | 340.4 ± 4.76 | | 1 | |
| gpu | pair barrier+barrier | copy 256KiB; barrier t->t; barrier color->fragment (two calls) | 4357 ± 14.6 | | 1 | |
| cpu_record | pair barrier+barrier | copy 256KiB; barrier t->t; barrier color->fragment (two calls) | 962.8 ± 7.58 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->transfer-src, sync2 | -0.02 ± 0.0086 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | image 4096 rgba8 transfer-dst<->transfer-src, sync2 | 197 ± 2.52 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | buffer 64MiB transfer->transfer, sync2 | -0.02 ± 0.0086 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | buffer 64MiB transfer->transfer, sync2 | 259 ± 1.18 | | 1 | |
| gpu | vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate, +draw(3, 1px) [trivial] | 29 ± 1.24 | | 1 | |
| cpu_record | vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate, +draw(3, 1px) [trivial] | 65.59 ± 1.95 | | 1 | |
| gpu | vkCmdPipelineBarrier | execution only all->all, sync1 | -0.02 ± 0.0043 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | execution only all->all, sync1 | 295.5 ± 1.45 | | 1 | |
| gpu | vkCmdPushConstants | +draw | 53.06 ± 1.16 | bytes: 0.2094 ± 0.0161 | 3 | 2% |
| cpu_record | vkCmdPushConstants | +draw | 87.56 ± 0.292 | bytes: -0.0164 ± 0.00348 | 3 | 0% |
| gpu | vkCmdClearDepthStencilImage | depth d32 1024x1024 | 4.494e+04 ± 1.68 | | 1 | |
| cpu_record | vkCmdClearDepthStencilImage | depth d32 1024x1024 | 872.3 ± 47.6 | | 1 | |
| gpu | vkCmdSetViewport | alternate values [trivial dynamic] | 5 ± 0.107 | | 1 | |
| cpu_record | vkCmdSetViewport | alternate values [trivial dynamic] | 110.6 ± 1.87 | | 1 | |
| gpu | pair clear+draw | pass(dontcare) + draw [trivial] | 2.266e+04 ± 6.61 | | 1 | |
| cpu_record | pair clear+draw | pass(dontcare) + draw [trivial] | 1695 ± 23.2 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, load/store | 54.02 ± 1.38 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, load/store | 1193 ± 25.5 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory compute->compute (same stage), sync1 | -0.02 ± 0.0043 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory compute->compute (same stage), sync1 | 292.9 ± 1.42 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, same pipeline again [trivial] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, same pipeline again [trivial] | 34.3 ± 0.241 | | 1 | |
| gpu | vkCmdSetCullMode | alternate values [trivial dynamic] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdSetCullMode | alternate values [trivial dynamic] | 17.93 ± 0.0946 | | 1 | |
| gpu | pair barrier+barrier | copy 4KiB; one barrier with both (merged) | 718.3 ± 1.65 | | 1 | |
| cpu_record | pair barrier+barrier | copy 4KiB; one barrier with both (merged) | 411.4 ± 5.6 | | 1 | |
| gpu | vkCmdDispatch | 1 group, alone (the +dispatch baseline) [trivial] | 176.5 ± 2.85 | | 1 | |
| cpu_record | vkCmdDispatch | 1 group, alone (the +dispatch baseline) [trivial] | 244.7 ± 3.14 | | 1 | |
| gpu | vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets [trivial] | 26.38 ± 1.29 | | 1 | |
| cpu_record | vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets [trivial] | 34.48 ± 0.043 | | 1 | |
| gpu | vkCmdClearAttachments | color, in pass | -124.8 | pixels: 0.04297 | 2 | 0% |
| cpu_record | vkCmdClearAttachments | color, in pass | 174.6 | pixels: 0.000149 | 2 | 0% |
| gpu | pair clear+draw | pass(load op clear) + draw [trivial] | 6.76e+04 ± 4.57 | | 1 | |
| cpu_record | pair clear+draw | pass(load op clear) + draw [trivial] | 1987 ± 7.07 | | 1 | |
| gpu | reorder copies | copy A 64B; copy B 64B; barrier | 848.4 ± 1.3 | | 1 | |
| cpu_record | reorder copies | copy A 64B; copy B 64B; barrier | 413.5 ± 5.67 | | 1 | |
| gpu | vkCmdBindIndexBuffer | uint32, alternate offsets, +draw(3, 1px) [trivial] | 8.25 ± 0.482 | | 1 | |
| cpu_record | vkCmdBindIndexBuffer | uint32, alternate offsets, +draw(3, 1px) [trivial] | 49.75 ± 4.79 | | 1 | |
| gpu | vkCmdDrawIndexed | 98304 vertices, half the target [trivial, blend off, depth off] | 6.562e+04 ± 957 | | 1 | |
| cpu_record | vkCmdDrawIndexed | 98304 vertices, half the target [trivial, blend off, depth off] | 80.03 ± 15.1 | | 1 | |
| gpu | pair clear+draw | clear-image + barriers + pass(load) + draw [trivial] | 6.766e+04 ± 14.5 | | 1 | |
| cpu_record | pair clear+draw | clear-image + barriers + pass(load) + draw [trivial] | 2999 ± 14.3 | | 1 | |
| gpu | vkCmdSetStencilReference | alternate values, +draw(3, 1px) [trivial dynamic] | 7.25 ± 0.215 | | 1 | |
| cpu_record | vkCmdSetStencilReference | alternate values, +draw(3, 1px) [trivial dynamic] | 67.52 ± 1.55 | | 1 | |
| gpu | vkCmdBeginRendering+End | only depth d32 1024, clear/store | 4.495e+04 ± 18.3 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | only depth d32 1024, clear/store | 1739 ± 53.2 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | execution only all->all, sync2 | -0.01 ± 0.0043 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | execution only all->all, sync2 | 259.8 ± 1.14 | | 1 | |
| gpu | pair dispatch+barrier | dispatch 64 groups of 64; barrier compute->compute [medium] | 1216 ± 10.7 | | 1 | |
| cpu_record | pair dispatch+barrier | dispatch 64 groups of 64; barrier compute->compute [medium] | 793.2 ± 8.59 | | 1 | |
| gpu | vkCmdBindPipeline | compute, switch trivial<->medium [trivial|medium] | 0 ± 0 | | 1 | |
| cpu_record | vkCmdBindPipeline | compute, switch trivial<->medium [trivial|medium] | 60.8 ± 0.555 | | 1 | |
| gpu | vkCmdSetColorBlendEnableEXT | alternate values, +draw(3, 1px) [trivial dynamic] | 8.38 ± 0.215 | | 1 | |
| cpu_record | vkCmdSetColorBlendEnableEXT | alternate values, +draw(3, 1px) [trivial dynamic] | 75.13 ± 24.5 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory compute->indirect+vertex-input, sync2 | 1679 ± 0.211 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory compute->indirect+vertex-input, sync2 | 365.5 ± 1.39 | | 1 | |
| gpu | vkCmdSetColorWriteMaskEXT | alternate values, +draw(3, 1px) [trivial dynamic] | 8.5 ± 0.107 | | 1 | |
| cpu_record | vkCmdSetColorWriteMaskEXT | alternate values, +draw(3, 1px) [trivial dynamic] | 64.92 ± 0.503 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory color-attachment->fragment, sync2 | -0.02 ± 0.0086 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory color-attachment->fragment, sync2 | 258.4 ± 1.05 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch state blend off<->on, +draw(3, 1px) [trivial] | 217.2 ± 0.537 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch state blend off<->on, +draw(3, 1px) [trivial] | 357.6 ± 2.36 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth, clear/store, +draw(3, half the target) | 1.126e+05 ± 5.16 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth, clear/store, +draw(3, half the target) | 2399 ± 25.2 | | 1 | |
| gpu | vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets, +draw(3, 1px) [trivial] | 25.25 ± 1.07 | | 1 | |
| cpu_record | vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets, +draw(3, 1px) [trivial] | 127.2 ± 0.778 | | 1 | |
| gpu | pair clear+draw | pass(load) + vkCmdClearAttachments + draw [trivial] | 6.759e+04 ± 5.7 | | 1 | |
| cpu_record | pair clear+draw | pass(load) + vkCmdClearAttachments + draw [trivial] | 2054 ± 20.5 | | 1 | |
| gpu | vkCmdSetDepthWriteEnable | alternate values, +draw(3, 1px) [trivial dynamic] | 6.75 ± 0.107 | | 1 | |
| cpu_record | vkCmdSetDepthWriteEnable | alternate values, +draw(3, 1px) [trivial dynamic] | 49.34 ± 8.4 | | 1 | |
| gpu | vkCmdPipelineBarrier | buffer 64MiB transfer->compute, sync1 | -0.02 ± 0.0086 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | buffer 64MiB transfer->compute, sync1 | 293.3 ± 1.16 | | 1 | |
| gpu | vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets [trivial] | 24.75 ± 5.16 | | 1 | |
| cpu_record | vkCmdPushDescriptorSetKHR | 1 UBO, alternate offsets [trivial] | 90.02 ± 0.911 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory transfer->transfer (same stage), sync2 | -0.02 ± 0.0043 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory transfer->transfer (same stage), sync2 | 258.8 ± 1.23 | | 1 | |
| gpu | vkCmdBlitImage | rgba16f, linear | 9.637e+04 | dst pixels: 0.09577 | 2 | 0% |
| cpu_record | vkCmdBlitImage | rgba16f, linear | 1369 | dst pixels: 0.0002385 | 2 | 0% |
| gpu | pair barrier+barrier | copy 4MiB; barrier t->t; barrier color->fragment (two calls) | 9.885e+04 ± 8.58 | | 1 | |
| cpu_record | pair barrier+barrier | copy 4MiB; barrier t->t; barrier color->fragment (two calls) | 1275 ± 222 | | 1 | |
| gpu | vkCmdBindIndexBuffer | uint32, alternate offsets [trivial] | 0.25 ± 0.107 | | 1 | |
| cpu_record | vkCmdBindIndexBuffer | uint32, alternate offsets [trivial] | 18.74 ± 0.0817 | | 1 | |
| gpu | vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate [trivial] | 26.5 ± 11 | | 1 | |
| cpu_record | vkCmdSetDescriptorBufferOffsetsEXT | offsets only, alternate [trivial] | 35.37 ± 2.29 | | 1 | |
| gpu | pair dispatch+barrier | dispatch 1024 groups of 64; barrier compute->compute [medium] | 3674 ± 89.8 | | 1 | |
| cpu_record | pair dispatch+barrier | dispatch 1024 groups of 64; barrier compute->compute [medium] | 1043 ± 6.85 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory transfer->fragment, sync1 | -0.02 ± 0.0043 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory transfer->fragment, sync1 | 292.7 ± 1.15 | | 1 | |
| gpu | vkCmdSetEvent/vkCmdWaitEvents | set+wait+reset, transfer->transfer, sync1 | 1869 ± 2.93 | | 1 | |
| cpu_record | vkCmdSetEvent/vkCmdWaitEvents | set+wait+reset, transfer->transfer, sync1 | 748.2 ± 6.39 | | 1 | |
| gpu | vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) [trivial dynamic] | 6 ± 0.0516 | | 1 | |
| cpu_record | vkCmdDraw | 3 vertices, 1px, alone (the +draw baseline) [trivial dynamic] | 35.01 ± 0.757 | | 1 | |
| gpu | pair barrier+barrier | idle: barrier t->t; barrier color->fragment (two calls) | -0.02 ± 0.0043 | | 1 | |
| cpu_record | pair barrier+barrier | idle: barrier t->t; barrier color->fragment (two calls) | 521.6 ± 4.23 | | 1 | |
| gpu | vkCmdSetBlendConstants | alternate values, +draw(3, 1px) [trivial dynamic] | 8 ± 0 | | 1 | |
| cpu_record | vkCmdSetBlendConstants | alternate values, +draw(3, 1px) [trivial dynamic] | 49.21 ± 0.456 | | 1 | |
| gpu | pair barrier+copy | copy 64B; barrier transfer->transfer | 688.7 ± 1.03 | | 1 | |
| cpu_record | pair barrier+copy | copy 64B; barrier transfer->transfer | 309.9 ± 3.86 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | buffer 256B transfer->transfer, sync2 | -0.02 ± 0.0043 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | buffer 256B transfer->transfer, sync2 | 259 ± 1.29 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory compute->compute (same stage), sync2 | -0.02 ± 0.0043 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory compute->compute (same stage), sync2 | 257.4 ± 1.2 | | 1 | |
| gpu | reorder copies | copy A 256KiB; barrier; copy B 256KiB; barrier | 7988 ± 24.4 | | 1 | |
| cpu_record | reorder copies | copy A 256KiB; barrier; copy B 256KiB; barrier | 1414 ± 8.96 | | 1 | |
| gpu | vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets, +draw(3, 1px) [trivial] | 29 ± 0.107 | | 1 | |
| cpu_record | vkCmdBindDescriptorBuffersEXT+Offsets | bind buffers + set offsets, +draw(3, 1px) [trivial] | 69.38 ± 2.16 | | 1 | |
| gpu | vkCmdSetEvent/vkCmdWaitEvents | set+wait, transfer->transfer, sync1 | 1328 ± 1.29 | | 1 | |
| cpu_record | vkCmdSetEvent/vkCmdWaitEvents | set+wait, transfer->transfer, sync1 | 596.6 ± 6.24 | | 1 | |
| gpu | vkCmdSetDepthBias | alternate values [trivial dynamic] | 0.75 ± 0 | | 1 | |
| cpu_record | vkCmdSetDepthBias | alternate values [trivial dynamic] | 20.94 ± 1.41 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory transfer->transfer (same stage), sync1 | -0.02 ± 0.0043 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory transfer->transfer (same stage), sync1 | 295.1 ± 1.26 | | 1 | |
| gpu | vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets, +draw(3, 1px) [trivial] | 26.5 ± 0.967 | | 1 | |
| cpu_record | vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets, +draw(3, 1px) [trivial] | 61.37 ± 0.0559 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | buffer 64MiB transfer->compute, sync2 | -0.02 ± 0.0043 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | buffer 64MiB transfer->compute, sync2 | 257.2 ± 17.9 | | 1 | |
| gpu | pair barrier+copy | copy 4MiB; barrier transfer->transfer | 9.885e+04 ± 6.48 | | 1 | |
| cpu_record | pair barrier+copy | copy 4MiB; barrier transfer->transfer | 1275 ± 230 | | 1 | |
| gpu | pair barrier+barrier | copy 4MiB; one barrier with both (merged) | 9.885e+04 ± 13.9 | | 1 | |
| cpu_record | pair barrier+barrier | copy 4MiB; one barrier with both (merged) | 1280 ± 190 | | 1 | |
| gpu | vkCmdSetStencilReference | alternate values [trivial dynamic] | 0.75 ± 0.215 | | 1 | |
| cpu_record | vkCmdSetStencilReference | alternate values [trivial dynamic] | 34.49 ± 0.318 | | 1 | |
| gpu | pair barrier+barrier | idle: one barrier with both (merged) | -0.02 ± 0.0043 | | 1 | |
| cpu_record | pair barrier+barrier | idle: one barrier with both (merged) | 359.3 ± 5.95 | | 1 | |
| gpu | reorder copies | copy A 64B; barrier; copy B 64B; barrier | 847.6 ± 1.03 | | 1 | |
| cpu_record | reorder copies | copy A 64B; barrier; copy B 64B; barrier | 527.6 ± 6.99 | | 1 | |
| gpu | pair barrier+barrier | copy 4KiB; barrier t->t; barrier color->fragment (two calls) | 717.5 ± 0.954 | | 1 | |
| cpu_record | pair barrier+barrier | copy 4KiB; barrier t->t; barrier color->fragment (two calls) | 436.2 ± 3.86 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, clear/store | 9e+04 ± 20 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth d32 1024, clear/store | 2576 ± 162 | | 1 | |
| gpu | vkCmdSetScissor | alternate values, +draw(3, 1px) [trivial dynamic] | 7.5 ± 0.107 | | 1 | |
| cpu_record | vkCmdSetScissor | alternate values, +draw(3, 1px) [trivial dynamic] | 57.9 ± 0.0516 | | 1 | |
| gpu | vkCmdBindDescriptorSets | compute, 1 set, alternate [trivial] | 0 ± 0.0043 | | 1 | |
| cpu_record | vkCmdBindDescriptorSets | compute, 1 set, alternate [trivial] | 48.65 ± 3.68 | | 1 | |
| gpu | vkCmdSetViewport | alternate values, +draw(3, 1px) [trivial dynamic] | 12.25 ± 0.378 | | 1 | |
| cpu_record | vkCmdSetViewport | alternate values, +draw(3, 1px) [trivial dynamic] | 142.6 ± 0.546 | | 1 | |
| gpu | vkCmdBindPipeline | compute, same pipeline again [trivial] | 0 ± 0.0086 | | 1 | |
| cpu_record | vkCmdBindPipeline | compute, same pipeline again [trivial] | 58.87 ± 0.83 | | 1 | |
| gpu | vkCmdPipelineBarrier | image 1024 rgba8 color-attachment<->shader-read, sync1 | -0.02 ± 0.0086 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | image 1024 rgba8 color-attachment<->shader-read, sync1 | 241.2 ± 2.78 | | 1 | |
| gpu | vkCmdSetEvent2/vkCmdWaitEvents2 | set, transfer->transfer, sync2 | 825.2 ± 0.451 | | 1 | |
| cpu_record | vkCmdSetEvent2/vkCmdWaitEvents2 | set, transfer->transfer, sync2 | 113.6 ± 1.23 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth, dontcare/store, +draw(3, half the target) | 2.266e+04 ± 8.71 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth, dontcare/store, +draw(3, half the target) | 1702 ± 5.06 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch shaders trivial<->medium, +draw(3, 1px) [trivial|medium] | 227.2 ± 14.1 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch shaders trivial<->medium, +draw(3, 1px) [trivial|medium] | 347 ± 74.9 | | 1 | |
| gpu | vkCmdBindPipeline | graphics, switch shaders trivial<->medium [trivial|medium] | 196.5 ± 1.07 | | 1 | |
| cpu_record | vkCmdBindPipeline | graphics, switch shaders trivial<->medium [trivial|medium] | 302 ± 5.25 | | 1 | |
| gpu | vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets [trivial] | 23.62 ± 8.71 | | 1 | |
| cpu_record | vkCmdBindDescriptorSets | 1 set, one dynamic UBO offset, alternate offsets [trivial] | 27.34 ± 0.107 | | 1 | |
| gpu | vkCmdPipelineBarrier2 | memory all->all, sync2 | 1794 ± 0.254 | | 1 | |
| cpu_record | vkCmdPipelineBarrier2 | memory all->all, sync2 | 448 ± 3.72 | | 1 | |
| gpu | vkCmdSetCullMode | alternate values, +draw(3, 1px) [trivial dynamic] | 6.25 ± 0.107 | | 1 | |
| cpu_record | vkCmdSetCullMode | alternate values, +draw(3, 1px) [trivial dynamic] | 52.82 ± 1.33 | | 1 | |
| gpu | vkCmdPipelineBarrier | memory compute->indirect+vertex-input, sync1 | 1679 ± 8.57 | | 1 | |
| cpu_record | vkCmdPipelineBarrier | memory compute->indirect+vertex-input, sync1 | 414.1 ± 1.97 | | 1 | |
| gpu | vkCmdBeginRendering+End | 1 color rgba8 + depth, load/store, +draw(3, half the target) | 2.266e+04 ± 7.95 | | 1 | |
| cpu_record | vkCmdBeginRendering+End | 1 color rgba8 + depth, load/store, +draw(3, half the target) | 1692 ± 3.42 | | 1 | |
| gpu | vkCmdSetFrontFace | alternate values, +draw(3, 1px) [trivial dynamic] | 6.5 ± 0.107 | | 1 | |
| cpu_record | vkCmdSetFrontFace | alternate values, +draw(3, 1px) [trivial dynamic] | 46.82 ± 0.0731 | | 1 | |
| cpu | vkQueueSubmit | empty | 1.849e+04 ± 665 | command buffers: 79.81 ± 27.3 | 7 | 12% |
| cpu | vkQueueSubmit | fill64 | 1.896e+04 ± 338 | command buffers: 61.58 ± 13.6 | 7 | 5% |
| cpu | vkQueueSubmit2 | empty | 1.897e+04 ± 521 | command buffers: 56.88 ± 20.8 | 7 | 10% |
| cpu | vkQueueSubmit2 | fill64 | 1.924e+04 ± 562 | command buffers: 48.03 ± 22.1 | 7 | 7% |
| cpu | vkQueueSubmit2 | 1 command buffer empty, timeline signal | 1.677e+04 ± 5.24e+03 | | 1 | |
| cpu | vkWaitForFences | signaled fence | 2872 ± 45.9 | | 1 | |
| cpu | vkGetFenceStatus | signaled fence | 1403 ± 26.1 | | 1 | |
| cpu | vkResetFences | unsignaled fence | 12.61 ± 0.12 | | 1 | |
| cpu | vkGetSemaphoreCounterValue | timeline | 8.59 ± 0.0301 | | 1 | |
| cpu | vkWaitSemaphores | value reached | 1490 ± 23.9 | | 1 | |
| cpu | vkSignalSemaphore | host signal | 6013 ± 27.7 | | 1 | |
| cpu | vkWaitForFences | submit+wait round trip | 2.979e+04 ± 4.47e+03 | | 1 | |
| cpu | vkWaitSemaphores | submit+wait round trip | 2.097e+04 ± 3.81e+03 | | 1 | |
| cpu | vkQueueWaitIdle | submit+wait round trip | 5.38e+04 ± 6.4e+03 | | 1 | |
