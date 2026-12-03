/* placecal.c - K, D and the local store window of src/rec/place.lisp, measured on this machine.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * K: CPU units per GPU unit. A CPU unit is 1/1000 of a cycle of one core;
 *    a GPU unit is 1/1000 of one fadd issued by a warp of W (32) lanes with
 *    the GPU full. K = f_cpu / F_gpu, f_cpu the core's cycles per second
 *    (a chain of dependent ADDs, one a cycle), F_gpu the warp-fadds per
 *    second (fadd.spv: 8 independent chains per invocation, many groups).
 * D: the fixed cost of a dispatch, submit to fence, of a dispatch that does
 *    nothing (empty.spv), median of many.
 * The window: the round trip of a 256 KiB window (an SPU local store) host
 *    -> device -> host, median of many: what a program pays per instance for
 *    the part of its local store it touches.
 * Prints the measurements and the three constants place.lisp takes
 * (+place-k-ppm+, +place-dispatch-units+, +place-window-units+). Headless:
 * no surface. Built and run by hand, with nothing else on the GPU or that core:
 *
 *   glslc -O -o fadd.spv fadd.comp && glslc -O -o empty.spv empty.comp
 *   cc -std=c99 -D_POSIX_C_SOURCE=200809L -O2 -o placecal placecal.c -lvulkan
 *   ./placecal .
 *
 * On an AMD Radeon RX 6700 XT (RADV) and a Ryzen 5 7500F core, 2026-12-03:
 * D 64.0 us, F_gpu 2.01e11 warp-fadds/s, f_cpu 5.168 GHz, K 0.02568, the
 * window 1266 us.
 */
#include <vulkan/vulkan.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define CHECK(x) do { VkResult r_ = (x); if (r_ != VK_SUCCESS) { fprintf(stderr, "%s: %d\n", #x, r_); exit(1); } } while (0)

static VkDevice dev;
static VkPhysicalDevice pd;
static VkQueue queue;
static uint32_t family;
static VkCommandPool cpool;

static double now(void)
{
	struct timespec ts;
	clock_gettime(CLOCK_MONOTONIC, &ts);
	return ts.tv_sec + ts.tv_nsec * 1e-9;
}

static void *slurp(const char *path, size_t *n)
{
	FILE *f = fopen(path, "rb");
	if (!f) { perror(path); exit(1); }
	fseek(f, 0, SEEK_END);
	*n = (size_t)ftell(f);
	fseek(f, 0, SEEK_SET);
	void *p = malloc(*n);
	if (fread(p, 1, *n, f) != *n) { perror(path); exit(1); }
	fclose(f);
	return p;
}

static uint32_t memtype(uint32_t bits, VkMemoryPropertyFlags want)
{
	VkPhysicalDeviceMemoryProperties mp;
	vkGetPhysicalDeviceMemoryProperties(pd, &mp);
	for (uint32_t i = 0; i < mp.memoryTypeCount; i++)
		if ((bits & (1u << i)) && (mp.memoryTypes[i].propertyFlags & want) == want)
			return i;
	fprintf(stderr, "no memory type %x\n", want);
	exit(1);
}

typedef struct { VkBuffer b; VkDeviceMemory m; void *map; } buf;

static buf mkbuf(VkDeviceSize size, VkBufferUsageFlags use, VkMemoryPropertyFlags props)
{
	buf r = {0};
	VkBufferCreateInfo bi = { .sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = size, .usage = use };
	CHECK(vkCreateBuffer(dev, &bi, NULL, &r.b));
	VkMemoryRequirements mr;
	vkGetBufferMemoryRequirements(dev, r.b, &mr);
	VkMemoryAllocateInfo ai = { .sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = mr.size,
	                            .memoryTypeIndex = memtype(mr.memoryTypeBits, props) };
	CHECK(vkAllocateMemory(dev, &ai, NULL, &r.m));
	CHECK(vkBindBufferMemory(dev, r.b, r.m, 0));
	if (props & VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT)
		CHECK(vkMapMemory(dev, r.m, 0, VK_WHOLE_SIZE, 0, &r.map));
	return r;
}

typedef struct { VkPipeline p; VkPipelineLayout l; VkDescriptorSet s; } pipe;

static pipe mkpipe(const char *spv, VkBuffer out)
{
	pipe r;
	size_t n;
	void *code = slurp(spv, &n);
	VkShaderModuleCreateInfo si = { .sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, .codeSize = n, .pCode = code };
	VkShaderModule mod;
	CHECK(vkCreateShaderModule(dev, &si, NULL, &mod));
	VkDescriptorSetLayoutBinding b = { .binding = 0, .descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER,
	                                   .descriptorCount = 1, .stageFlags = VK_SHADER_STAGE_COMPUTE_BIT };
	VkDescriptorSetLayoutCreateInfo dl = { .sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO,
	                                       .bindingCount = 1, .pBindings = &b };
	VkDescriptorSetLayout sl;
	CHECK(vkCreateDescriptorSetLayout(dev, &dl, NULL, &sl));
	VkPushConstantRange pc = { .stageFlags = VK_SHADER_STAGE_COMPUTE_BIT, .offset = 0, .size = 12 };
	VkPipelineLayoutCreateInfo pli = { .sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, .setLayoutCount = 1,
	                                   .pSetLayouts = &sl, .pushConstantRangeCount = 1, .pPushConstantRanges = &pc };
	CHECK(vkCreatePipelineLayout(dev, &pli, NULL, &r.l));
	VkComputePipelineCreateInfo ci = { .sType = VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO, .layout = r.l,
	                                   .stage = { .sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO,
	                                              .stage = VK_SHADER_STAGE_COMPUTE_BIT, .module = mod, .pName = "main" } };
	CHECK(vkCreateComputePipelines(dev, VK_NULL_HANDLE, 1, &ci, NULL, &r.p));
	VkDescriptorPoolSize ps = { .type = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .descriptorCount = 1 };
	VkDescriptorPoolCreateInfo dpi = { .sType = VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = 1,
	                                   .poolSizeCount = 1, .pPoolSizes = &ps };
	VkDescriptorPool pool;
	CHECK(vkCreateDescriptorPool(dev, &dpi, NULL, &pool));
	VkDescriptorSetAllocateInfo dai = { .sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = pool,
	                                    .descriptorSetCount = 1, .pSetLayouts = &sl };
	CHECK(vkAllocateDescriptorSets(dev, &dai, &r.s));
	VkDescriptorBufferInfo dbi = { .buffer = out, .offset = 0, .range = VK_WHOLE_SIZE };
	VkWriteDescriptorSet w = { .sType = VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = r.s, .dstBinding = 0,
	                           .descriptorCount = 1, .descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER,
	                           .pBufferInfo = &dbi };
	vkUpdateDescriptorSets(dev, 1, &w, 0, NULL);
	free(code);
	return r;
}

static VkCommandBuffer cmd(void)
{
	VkCommandBuffer cb;
	VkCommandBufferAllocateInfo ai = { .sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = cpool,
	                                   .level = VK_COMMAND_BUFFER_LEVEL_PRIMARY, .commandBufferCount = 1 };
	CHECK(vkAllocateCommandBuffers(dev, &ai, &cb));
	return cb;
}

static void run(VkCommandBuffer cb, VkFence fence)
{
	VkSubmitInfo sub = { .sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = &cb };
	CHECK(vkQueueSubmit(queue, 1, &sub, fence));
	CHECK(vkWaitForFences(dev, 1, &fence, VK_TRUE, UINT64_MAX));
	CHECK(vkResetFences(dev, 1, &fence));
}

static int cmpd(const void *a, const void *b)
{
	double x = *(const double *)a, y = *(const double *)b;
	return x < y ? -1 : x > y;
}

/* cycles per second of one core: ADDs in a dependent chain, one a cycle */
static double core_hz(void)
{
	double best = 0;
	for (int rep = 0; rep < 5; rep++) {
		uint64_t x = 1, n = 1000000000ull;
		double t0 = now();
		for (uint64_t i = 0; i < n; i += 8)
			__asm__ volatile("add %0, %0\n\tadd %0, %0\n\tadd %0, %0\n\tadd %0, %0\n\t"
			                 "add %0, %0\n\tadd %0, %0\n\tadd %0, %0\n\tadd %0, %0" : "+r"(x));
		double hz = n / (now() - t0);
		if (hz > best) best = hz;
	}
	return best;
}

int main(int argc, char **argv)
{
	const char *dir = argc > 1 ? argv[1] : ".";
	char p1[1024], p2[1024];
	snprintf(p1, sizeof p1, "%s/fadd.spv", dir);
	snprintf(p2, sizeof p2, "%s/empty.spv", dir);

	VkApplicationInfo app = { .sType = VK_STRUCTURE_TYPE_APPLICATION_INFO, .apiVersion = VK_API_VERSION_1_3 };
	VkInstanceCreateInfo ii = { .sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app };
	VkInstance inst;
	CHECK(vkCreateInstance(&ii, NULL, &inst));
	uint32_t n = 1;
	VkPhysicalDevice pds[8];
	n = 8;
	CHECK(vkEnumeratePhysicalDevices(inst, &n, pds));
	if (n == 0) { fprintf(stderr, "no Vulkan device\n"); return 77; }
	pd = pds[0];
	VkPhysicalDeviceProperties props;
	vkGetPhysicalDeviceProperties(pd, &props);
	uint32_t nq = 16;
	VkQueueFamilyProperties qf[16];
	vkGetPhysicalDeviceQueueFamilyProperties(pd, &nq, qf);
	family = UINT32_MAX;
	for (uint32_t i = 0; i < nq; i++)
		if ((qf[i].queueFlags & VK_QUEUE_COMPUTE_BIT) && qf[i].timestampValidBits) { family = i; break; }
	if (family == UINT32_MAX) { fprintf(stderr, "no compute queue with timestamps\n"); return 1; }
	float prio = 1;
	VkDeviceQueueCreateInfo qi = { .sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueFamilyIndex = family,
	                               .queueCount = 1, .pQueuePriorities = &prio };
	VkDeviceCreateInfo di = { .sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, .queueCreateInfoCount = 1, .pQueueCreateInfos = &qi };
	CHECK(vkCreateDevice(pd, &di, NULL, &dev));
	vkGetDeviceQueue(dev, family, 0, &queue);
	VkCommandPoolCreateInfo cpi = { .sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = family,
	                                .flags = VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT };
	CHECK(vkCreateCommandPool(dev, &cpi, NULL, &cpool));
	VkFenceCreateInfo fi = { .sType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO };
	VkFence fence;
	CHECK(vkCreateFence(dev, &fi, NULL, &fence));
	printf("device: %s (vendor 0x%04x, device 0x%04x), timestamp period %.3f ns\n",
	       props.deviceName, props.vendorID, props.deviceID, props.limits.timestampPeriod);

	const uint32_t groups = 8192, lanes = groups * 64, iter = 8192;
	buf out = mkbuf((VkDeviceSize)lanes * 4, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT,
	                VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
	pipe fadd = mkpipe(p1, out.b), empty = mkpipe(p2, out.b);
	VkQueryPoolCreateInfo qpi = { .sType = VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO, .queryType = VK_QUERY_TYPE_TIMESTAMP,
	                              .queryCount = 2 };
	VkQueryPool qp;
	CHECK(vkCreateQueryPool(dev, &qpi, NULL, &qp));

	/* D: an empty dispatch, submit to fence */
	VkCommandBuffer cb = cmd();
	VkCommandBufferBeginInfo bi = { .sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO };
	CHECK(vkBeginCommandBuffer(cb, &bi));
	vkCmdBindPipeline(cb, VK_PIPELINE_BIND_POINT_COMPUTE, empty.p);
	vkCmdBindDescriptorSets(cb, VK_PIPELINE_BIND_POINT_COMPUTE, empty.l, 0, 1, &empty.s, 0, NULL);
	vkCmdDispatch(cb, 1, 1, 1);
	CHECK(vkEndCommandBuffer(cb));
	enum { RT = 2000 };
	static double rt[RT];
	for (int i = 0; i < 100; i++) run(cb, fence);           /* warm */
	for (int i = 0; i < RT; i++) { double t0 = now(); run(cb, fence); rt[i] = now() - t0; }
	qsort(rt, RT, sizeof rt[0], cmpd);
	double d = rt[RT / 2];
	printf("D: empty dispatch round trip, %d runs: median %.1f us, p10 %.1f us, p90 %.1f us\n",
	       RT, d * 1e6, rt[RT / 10] * 1e6, rt[RT * 9 / 10] * 1e6);

	/* a 256 KiB window, host -> device -> host */
	const VkDeviceSize win = 256 * 1024;
	buf host = mkbuf(win, VK_BUFFER_USAGE_TRANSFER_SRC_BIT | VK_BUFFER_USAGE_TRANSFER_DST_BIT,
	                 VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT);
	buf gpu = mkbuf(win, VK_BUFFER_USAGE_TRANSFER_SRC_BIT | VK_BUFFER_USAGE_TRANSFER_DST_BIT,
	                VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
	VkCommandBuffer cc = cmd();
	CHECK(vkBeginCommandBuffer(cc, &bi));
	VkBufferCopy cp = { .size = win };
	vkCmdCopyBuffer(cc, host.b, gpu.b, 1, &cp);
	VkMemoryBarrier mb = { .sType = VK_STRUCTURE_TYPE_MEMORY_BARRIER, .srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT,
	                       .dstAccessMask = VK_ACCESS_TRANSFER_READ_BIT };
	vkCmdPipelineBarrier(cc, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 1, &mb, 0, NULL, 0, NULL);
	vkCmdCopyBuffer(cc, gpu.b, host.b, 1, &cp);
	CHECK(vkEndCommandBuffer(cc));
	static unsigned char ls[256 * 1024];
	memset(ls, 0x5a, sizeof ls);
	for (int i = 0; i < 20; i++) run(cc, fence);
	enum { WT = 500 };
	static double wt[WT];
	for (int i = 0; i < WT; i++) {
		double t0 = now();
		memcpy(host.map, ls, win);
		run(cc, fence);
		memcpy(ls, host.map, win);
		wt[i] = now() - t0;
	}
	qsort(wt, WT, sizeof wt[0], cmpd);
	printf("a 256 KiB window there and back, %d runs: median %.1f us (per instance)\n",
	       WT, wt[WT / 2] * 1e6);

	/* F_gpu: fadds at the GPU's throughput, timestamps around the dispatch */
	VkCommandBuffer cf = cmd();
	CHECK(vkBeginCommandBuffer(cf, &bi));
	vkCmdResetQueryPool(cf, qp, 0, 2);
	vkCmdBindPipeline(cf, VK_PIPELINE_BIND_POINT_COMPUTE, fadd.p);
	vkCmdBindDescriptorSets(cf, VK_PIPELINE_BIND_POINT_COMPUTE, fadd.l, 0, 1, &fadd.s, 0, NULL);
	struct { float a, b; uint32_t iter; } pcv = { 1e-7f, 2e-7f, iter };
	vkCmdPushConstants(cf, fadd.l, VK_SHADER_STAGE_COMPUTE_BIT, 0, sizeof pcv, &pcv);
	vkCmdWriteTimestamp(cf, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, qp, 0);
	vkCmdDispatch(cf, groups, 1, 1);
	vkCmdWriteTimestamp(cf, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT, qp, 1);
	CHECK(vkEndCommandBuffer(cf));
	run(cf, fence);
	double best = 1e30;
	for (int i = 0; i < 7; i++) {
		run(cf, fence);
		uint64_t ts[2];
		CHECK(vkGetQueryPoolResults(dev, qp, 0, 2, sizeof ts, ts, 8, VK_QUERY_RESULT_64_BIT | VK_QUERY_RESULT_WAIT_BIT));
		double s = (double)(ts[1] - ts[0]) * props.limits.timestampPeriod * 1e-9;
		if (s < best) best = s;
	}
	double lane_fadds = (double)lanes * 8.0 * iter;
	double fgpu = lane_fadds / 32.0 / best;
	printf("F_gpu: %u invocations x 8 chains x %u fadds in %.3f ms (best of 7): %.3g warp-fadds/s (warp 32)\n",
	       lanes, iter, best * 1e3, fgpu);

	double fcpu = core_hz();
	printf("f_cpu: one core, dependent ADDs: %.3f GHz (best of 5)\n", fcpu * 1e-9);

	double k = fcpu / fgpu;
	printf("K = f_cpu / F_gpu = %.5f CPU units per GPU unit: +place-k-ppm+ %.0f\n", k, k * 1e6);
	printf("D = %.1f us x f_cpu: +place-dispatch-units+ %.0f\n", d * 1e6, d * fcpu * 1000.0);
	printf("the window = %.1f us x f_cpu: +place-window-units+ %.0f\n", wt[WT / 2] * 1e6, wt[WT / 2] * fcpu * 1000.0);
	return 0;
}
