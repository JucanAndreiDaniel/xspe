// mtloob.m - a compute shader that reads its buffer at the index it is given, past the end or not (mtloob.cmake).
// SPDX-License-Identifier: GPL-3.0-or-later
#import <Metal/Metal.h>
#include <stdio.h>
#include <stdlib.h>

// mtloob INDEX: element INDEX of a buffer of 4. The exit status is 0 also when the validation finds a fault
int main(int argc, char **argv)
{
	@autoreleasepool {
		uint32_t index = argc > 1 ? (uint32_t)strtoul(argv[1], NULL, 10) : 0;
		id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
		NSError *err = nil;
		NSString *src = @"#include <metal_stdlib>\nusing namespace metal;\n"
				 "kernel void oob(device const uint *in [[buffer(0)]], device uint *out [[buffer(1)]],\n"
				 "                constant uint &i [[buffer(2)]]) { out[0] = in[i]; }\n";
		id<MTLLibrary> lib = [dev newLibraryWithSource:src options:nil error:&err];
		id<MTLFunction> fn = [lib newFunctionWithName:@"oob"];
		id<MTLComputePipelineState> pipe = fn ? [dev newComputePipelineStateWithFunction:fn error:&err] : nil;
		if (!pipe) {
			printf("no pipeline: %s\n", err ? [[err localizedDescription] UTF8String] : "no device");
			return 1;
		}
		uint32_t in[4] = { 7, 7, 7, 7 };
		id<MTLBuffer> ib = [dev newBufferWithBytes:in length:sizeof in options:MTLResourceStorageModeShared];
		id<MTLBuffer> ob = [dev newBufferWithLength:16 options:MTLResourceStorageModeShared];
		id<MTLCommandBuffer> cb = [[dev newCommandQueue] commandBuffer];
		id<MTLComputeCommandEncoder> enc = [cb computeCommandEncoder];
		[enc setComputePipelineState:pipe];
		[enc setBuffer:ib offset:0 atIndex:0];
		[enc setBuffer:ob offset:0 atIndex:1];
		[enc setBytes:&index length:sizeof index atIndex:2];
		[enc dispatchThreadgroups:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
		[enc endEncoding];
		[cb commit];
		[cb waitUntilCompleted];
		printf("completed=%d error=%d value=%u\n", cb.status == MTLCommandBufferStatusCompleted, cb.error != nil,
			((const uint32_t *)[ob contents])[0]);
	}
	return 0;
}
