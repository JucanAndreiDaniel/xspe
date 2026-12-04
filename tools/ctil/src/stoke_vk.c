/* stoke_vk.c - Vulkan compute backend for GPU-parallel STOKE MCMC chains.
 * SPDX-License-Identifier: GPL-3.0-or-later
 *
 * Compiles with -DCTIL_HAVE_VULKAN=1 when Vulkan headers, libvulkan, and a
 * GLSL-to-SPIR-V compiler (glslangValidator or glslc) are available at build
 * time. Otherwise provides explicit non-silent unavailable stubs so ctil
 * builds everywhere without Vulkan.
 */
#include "stoke.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef CTIL_HAVE_VULKAN

#include <vulkan/vulkan.h>
#include "stoke_spv.h"

/* Exact std430 layout matching tools/ctil/src/stoke.comp */
struct st_vk_cfg {
	uint32_t width;
	uint32_t np;
	uint32_t nt;
	uint32_t len;
	uint32_t steps;
	uint32_t nchains;
	uint32_t beta_q10;
	uint32_t nops;
	uint32_t npool;
	uint32_t has_start;
	uint32_t seed_lo;
	uint32_t seed_hi;
	uint32_t mask_lo;
	uint32_t mask_hi;
	uint32_t ops[ST_SO_N];
	uint32_t op_cost[ST_SO_N];
	uint32_t pool_lo[CTIL_ST_MAXPOOL];
	uint32_t pool_hi[CTIL_ST_MAXPOOL];
	uint32_t start_prog[CTIL_ST_MAXLEN * 8];
	uint32_t tin_lo[CTIL_ST_MAXT * CTIL_ST_MAXP];
	uint32_t tin_hi[CTIL_ST_MAXT * CTIL_ST_MAXP];
	uint32_t tout_lo[CTIL_ST_MAXT];
	uint32_t tout_hi[CTIL_ST_MAXT];
};

struct st_vk_chain_out {
	uint32_t found;
	uint32_t best_perf;
	uint32_t proposals;
	uint32_t accepted;
	uint32_t zeros;
	uint32_t live_n;
	uint32_t pad0;
	uint32_t pad1;
	uint32_t prog[CTIL_ST_MAXLEN * 8];
};

typedef char st_vk_cfg_size_check[(sizeof(struct st_vk_cfg) == 838u * 4u) ? 1 : -1];
typedef char st_vk_out_size_check[(sizeof(struct st_vk_chain_out) == 104u * 4u) ? 1 : -1];

struct st_vk_buf {
	VkBuffer b;
	VkDeviceMemory m;
	void *p;
	VkDeviceSize size;
};

static struct {
	int probed;
	int ready;
	char dev_name[128];
	char err[128];
	VkInstance inst;
	VkPhysicalDevice pd;
	VkDevice dev;
	VkQueue queue;
	uint32_t family;
	VkShaderModule mod;
	VkDescriptorSetLayout dsl;
	VkPipelineLayout pl;
	VkPipeline pipe;
	VkCommandPool cpool;
} VK;

static void st_vk_shutdown(void)
{
	if (VK.dev != VK_NULL_HANDLE) {
		vkDeviceWaitIdle(VK.dev);
		if (VK.cpool != VK_NULL_HANDLE)
			vkDestroyCommandPool(VK.dev, VK.cpool, NULL);
		if (VK.pipe != VK_NULL_HANDLE)
			vkDestroyPipeline(VK.dev, VK.pipe, NULL);
		if (VK.pl != VK_NULL_HANDLE)
			vkDestroyPipelineLayout(VK.dev, VK.pl, NULL);
		if (VK.dsl != VK_NULL_HANDLE)
			vkDestroyDescriptorSetLayout(VK.dev, VK.dsl, NULL);
		if (VK.mod != VK_NULL_HANDLE)
			vkDestroyShaderModule(VK.dev, VK.mod, NULL);
		vkDestroyDevice(VK.dev, NULL);
	}
	if (VK.inst != VK_NULL_HANDLE)
		vkDestroyInstance(VK.inst, NULL);
	memset(&VK, 0, sizeof VK);
}

static int32_t st_vk_mem_type(uint32_t bits, VkMemoryPropertyFlags want)
{
	VkPhysicalDeviceMemoryProperties mp;
	uint32_t i;
	vkGetPhysicalDeviceMemoryProperties(VK.pd, &mp);
	for (i = 0u; i < mp.memoryTypeCount; i++) {
		if ((bits & (1u << i)) && (mp.memoryTypes[i].propertyFlags & want) == want)
			return (int32_t)i;
	}
	return -1;
}

static int st_vk_make_buf(struct st_vk_buf *b, VkDeviceSize size, VkBufferUsageFlags usage)
{
	VkBufferCreateInfo bi;
	VkMemoryRequirements req;
	VkMemoryAllocateInfo ai;
	int32_t mt;

	memset(b, 0, sizeof *b);
	memset(&bi, 0, sizeof bi);
	bi.sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO;
	bi.size = size;
	bi.usage = usage;
	if (vkCreateBuffer(VK.dev, &bi, NULL, &b->b) != VK_SUCCESS)
		return 0;
	vkGetBufferMemoryRequirements(VK.dev, b->b, &req);
	mt = st_vk_mem_type(req.memoryTypeBits,
	                    VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT |
	                    VK_MEMORY_PROPERTY_HOST_COHERENT_BIT);
	if (mt < 0) {
		vkDestroyBuffer(VK.dev, b->b, NULL);
		b->b = VK_NULL_HANDLE;
		return 0;
	}
	memset(&ai, 0, sizeof ai);
	ai.sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO;
	ai.allocationSize = req.size;
	ai.memoryTypeIndex = (uint32_t)mt;
	if (vkAllocateMemory(VK.dev, &ai, NULL, &b->m) != VK_SUCCESS) {
		vkDestroyBuffer(VK.dev, b->b, NULL);
		b->b = VK_NULL_HANDLE;
		return 0;
	}
	if (vkBindBufferMemory(VK.dev, b->b, b->m, 0) != VK_SUCCESS ||
	    vkMapMemory(VK.dev, b->m, 0, size, 0, &b->p) != VK_SUCCESS) {
		vkFreeMemory(VK.dev, b->m, NULL);
		vkDestroyBuffer(VK.dev, b->b, NULL);
		memset(b, 0, sizeof *b);
		return 0;
	}
	b->size = size;
	return 1;
}

static void st_vk_free_buf(struct st_vk_buf *b)
{
	if (b->p != NULL)
		vkUnmapMemory(VK.dev, b->m);
	if (b->b != VK_NULL_HANDLE)
		vkDestroyBuffer(VK.dev, b->b, NULL);
	if (b->m != VK_NULL_HANDLE)
		vkFreeMemory(VK.dev, b->m, NULL);
	memset(b, 0, sizeof *b);
}

static int st_vk_fail(const char *msg)
{
	st_vk_shutdown();
	VK.probed = 1;
	VK.ready = 0;
	snprintf(VK.err, sizeof VK.err, "%s", msg);
	return 0;
}

static int st_vk_init(void)
{
	VkApplicationInfo app;
	VkInstanceCreateInfo ii;
	VkPhysicalDevice pds[16];
	uint32_t npd = 16u, i, nq = 32u;
	VkQueueFamilyProperties qp[32];
	VkPhysicalDeviceProperties chosen_pp;
	float prio = 1.0f;
	VkDeviceQueueCreateInfo qi;
	VkDeviceCreateInfo di;
	VkShaderModuleCreateInfo si;
	VkDescriptorSetLayoutBinding lb[2];
	VkDescriptorSetLayoutCreateInfo dl;
	VkPipelineLayoutCreateInfo pli;
	VkComputePipelineCreateInfo ci;
	VkCommandPoolCreateInfo cpi;
	int chosen = -1;

	if (VK.probed)
		return VK.ready;
	VK.probed = 1;
	VK.ready = 0;
	memset(&chosen_pp, 0, sizeof chosen_pp);

	memset(&app, 0, sizeof app);
	app.sType = VK_STRUCTURE_TYPE_APPLICATION_INFO;
	app.pApplicationName = "ctil-stoke";
	app.apiVersion = VK_API_VERSION_1_1;

	memset(&ii, 0, sizeof ii);
	ii.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO;
	ii.pApplicationInfo = &app;
	if (vkCreateInstance(&ii, NULL, &VK.inst) != VK_SUCCESS)
		return st_vk_fail("vkCreateInstance failed");
	if (vkEnumeratePhysicalDevices(VK.inst, &npd, pds) < 0 || npd == 0u)
		return st_vk_fail("no Vulkan physical devices");

	/* Prefer discrete GPU, then integrated GPU, then any device with compute. */
	for (i = 0u; i < npd; i++) {
		VkPhysicalDeviceProperties pp;
		vkGetPhysicalDeviceProperties(pds[i], &pp);
		if (chosen < 0) {
			chosen = (int)i;
			chosen_pp = pp;
		} else if (pp.deviceType == VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU &&
		           chosen_pp.deviceType != VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU) {
			chosen = (int)i;
			chosen_pp = pp;
		} else if (pp.deviceType == VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU &&
		           chosen_pp.deviceType != VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU &&
		           chosen_pp.deviceType != VK_PHYSICAL_DEVICE_TYPE_INTEGRATED_GPU) {
			chosen = (int)i;
			chosen_pp = pp;
		}
	}
	VK.pd = pds[chosen];
	snprintf(VK.dev_name, sizeof VK.dev_name, "%s", chosen_pp.deviceName);

	vkGetPhysicalDeviceQueueFamilyProperties(VK.pd, &nq, qp);
	for (VK.family = 0u; VK.family < nq; VK.family++) {
		if (qp[VK.family].queueFlags & VK_QUEUE_COMPUTE_BIT)
			break;
	}
	if (VK.family == nq)
		return st_vk_fail("no Vulkan compute queue family");

	memset(&qi, 0, sizeof qi);
	qi.sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO;
	qi.queueFamilyIndex = VK.family;
	qi.queueCount = 1u;
	qi.pQueuePriorities = &prio;

	memset(&di, 0, sizeof di);
	di.sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO;
	di.queueCreateInfoCount = 1u;
	di.pQueueCreateInfos = &qi;
	if (vkCreateDevice(VK.pd, &di, NULL, &VK.dev) != VK_SUCCESS)
		return st_vk_fail("vkCreateDevice failed");
	vkGetDeviceQueue(VK.dev, VK.family, 0u, &VK.queue);

	memset(&si, 0, sizeof si);
	si.sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO;
	si.codeSize = sizeof(ctil_stoke_spv);
	si.pCode = ctil_stoke_spv;
	if (vkCreateShaderModule(VK.dev, &si, NULL, &VK.mod) != VK_SUCCESS)
		return st_vk_fail("vkCreateShaderModule failed");

	memset(lb, 0, sizeof lb);
	for (i = 0u; i < 2u; i++) {
		lb[i].binding = i;
		lb[i].descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER;
		lb[i].descriptorCount = 1u;
		lb[i].stageFlags = VK_SHADER_STAGE_COMPUTE_BIT;
	}
	memset(&dl, 0, sizeof dl);
	dl.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO;
	dl.bindingCount = 2u;
	dl.pBindings = lb;
	if (vkCreateDescriptorSetLayout(VK.dev, &dl, NULL, &VK.dsl) != VK_SUCCESS)
		return st_vk_fail("vkCreateDescriptorSetLayout failed");

	memset(&pli, 0, sizeof pli);
	pli.sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO;
	pli.setLayoutCount = 1u;
	pli.pSetLayouts = &VK.dsl;
	if (vkCreatePipelineLayout(VK.dev, &pli, NULL, &VK.pl) != VK_SUCCESS)
		return st_vk_fail("vkCreatePipelineLayout failed");

	memset(&ci, 0, sizeof ci);
	ci.sType = VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO;
	ci.stage.sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO;
	ci.stage.stage = VK_SHADER_STAGE_COMPUTE_BIT;
	ci.stage.module = VK.mod;
	ci.stage.pName = "main";
	ci.layout = VK.pl;
	if (vkCreateComputePipelines(VK.dev, VK_NULL_HANDLE, 1u, &ci, NULL, &VK.pipe) != VK_SUCCESS)
		return st_vk_fail("vkCreateComputePipelines failed");

	memset(&cpi, 0, sizeof cpi);
	cpi.sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO;
	cpi.queueFamilyIndex = VK.family;
	if (vkCreateCommandPool(VK.dev, &cpi, NULL, &VK.cpool) != VK_SUCCESS)
		return st_vk_fail("vkCreateCommandPool failed");

	atexit(st_vk_shutdown);
	VK.ready = 1;
	return 1;
}

int ctil_stoke_vk_available(char *info, size_t info_cap)
{
	int ok = st_vk_init();
	if (info != NULL && info_cap > 0u) {
		if (ok)
			snprintf(info, info_cap, "%s", VK.dev_name);
		else
			snprintf(info, info_cap, "%s", VK.err[0] ? VK.err : "vulkan unavailable");
	}
	return ok;
}

int ctil_stoke_vk_run(const struct ctil_stoke_cfg *cfg,
                      struct ctil_stoke_chain_out *chains,
                      char *err, size_t err_cap)
{
	struct st_vk_buf bcfg, bout;
	struct st_vk_cfg *gpu_cfg;
	const struct st_vk_chain_out *gpu_out;
	VkDeviceSize out_bytes;
	VkDescriptorPoolSize ps;
	VkDescriptorPoolCreateInfo dpi;
	VkDescriptorPool dpool = VK_NULL_HANDLE;
	VkDescriptorSetAllocateInfo dai;
	VkDescriptorSet dset = VK_NULL_HANDLE;
	VkDescriptorBufferInfo dbi[2];
	VkWriteDescriptorSet w[2];
	VkCommandBufferAllocateInfo cai;
	VkCommandBuffer cb = VK_NULL_HANDLE;
	VkCommandBufferBeginInfo bi;
	VkSubmitInfo sub;
	uint32_t i, t, p, groups;
	int ok = 0;

	if (!st_vk_init()) {
		if (err != NULL && err_cap > 0u)
			snprintf(err, err_cap, "%s", VK.err[0] ? VK.err : "vulkan unavailable");
		return 0;
	}

	memset(&bcfg, 0, sizeof bcfg);
	memset(&bout, 0, sizeof bout);
	out_bytes = (VkDeviceSize)cfg->nchains * (VkDeviceSize)sizeof(struct st_vk_chain_out);

	if (!st_vk_make_buf(&bcfg, sizeof(struct st_vk_cfg), VK_BUFFER_USAGE_STORAGE_BUFFER_BIT) ||
	    !st_vk_make_buf(&bout, out_bytes, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT)) {
		if (err != NULL && err_cap > 0u)
			snprintf(err, err_cap, "vulkan buffer allocation failed");
		goto cleanup;
	}

	gpu_cfg = (struct st_vk_cfg *)bcfg.p;
	memset(gpu_cfg, 0, sizeof *gpu_cfg);
	gpu_cfg->width = (uint32_t)cfg->width;
	gpu_cfg->np = (uint32_t)cfg->np;
	gpu_cfg->nt = (uint32_t)cfg->nt;
	gpu_cfg->len = (uint32_t)cfg->len;
	gpu_cfg->steps = cfg->steps;
	gpu_cfg->nchains = cfg->nchains;
	gpu_cfg->beta_q10 = cfg->beta_q10;
	gpu_cfg->nops = (uint32_t)cfg->nops;
	gpu_cfg->npool = (uint32_t)cfg->npool;
	gpu_cfg->has_start = (uint32_t)cfg->has_start;
	gpu_cfg->seed_lo = (uint32_t)(cfg->seed & 0xFFFFFFFFu);
	gpu_cfg->seed_hi = (uint32_t)(cfg->seed >> 32);
	gpu_cfg->mask_lo = (uint32_t)(cfg->mask & 0xFFFFFFFFu);
	gpu_cfg->mask_hi = (uint32_t)(cfg->mask >> 32);
	for (i = 0u; i < ST_SO_N; i++) {
		gpu_cfg->ops[i] = cfg->ops[i];
		gpu_cfg->op_cost[i] = cfg->op_cost[i];
	}
	for (i = 0u; i < CTIL_ST_MAXPOOL; i++) {
		gpu_cfg->pool_lo[i] = (uint32_t)(cfg->pool[i] & 0xFFFFFFFFu);
		gpu_cfg->pool_hi[i] = (uint32_t)(cfg->pool[i] >> 32);
	}
	if (cfg->has_start)
		ctil_stoke_pack_prog(&cfg->start_prog, gpu_cfg->start_prog);
	for (t = 0u; t < (uint32_t)cfg->nt; t++) {
		for (p = 0u; p < (uint32_t)cfg->np; p++) {
			uint32_t idx = t * CTIL_ST_MAXP + p;
			gpu_cfg->tin_lo[idx] = (uint32_t)(cfg->tin[t][p] & 0xFFFFFFFFu);
			gpu_cfg->tin_hi[idx] = (uint32_t)(cfg->tin[t][p] >> 32);
		}
		gpu_cfg->tout_lo[t] = (uint32_t)(cfg->tout[t] & 0xFFFFFFFFu);
		gpu_cfg->tout_hi[t] = (uint32_t)(cfg->tout[t] >> 32);
	}

	memset(&ps, 0, sizeof ps);
	ps.type = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER;
	ps.descriptorCount = 2u;
	memset(&dpi, 0, sizeof dpi);
	dpi.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO;
	dpi.maxSets = 1u;
	dpi.poolSizeCount = 1u;
	dpi.pPoolSizes = &ps;
	if (vkCreateDescriptorPool(VK.dev, &dpi, NULL, &dpool) != VK_SUCCESS) {
		if (err != NULL && err_cap > 0u)
			snprintf(err, err_cap, "vkCreateDescriptorPool failed");
		goto cleanup;
	}

	memset(&dai, 0, sizeof dai);
	dai.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO;
	dai.descriptorPool = dpool;
	dai.descriptorSetCount = 1u;
	dai.pSetLayouts = &VK.dsl;
	if (vkAllocateDescriptorSets(VK.dev, &dai, &dset) != VK_SUCCESS) {
		if (err != NULL && err_cap > 0u)
			snprintf(err, err_cap, "vkAllocateDescriptorSets failed");
		goto cleanup;
	}

	dbi[0].buffer = bcfg.b;
	dbi[0].offset = 0;
	dbi[0].range = bcfg.size;
	dbi[1].buffer = bout.b;
	dbi[1].offset = 0;
	dbi[1].range = bout.size;
	memset(w, 0, sizeof w);
	for (i = 0u; i < 2u; i++) {
		w[i].sType = VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET;
		w[i].dstSet = dset;
		w[i].dstBinding = i;
		w[i].descriptorCount = 1u;
		w[i].descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER;
		w[i].pBufferInfo = &dbi[i];
	}
	vkUpdateDescriptorSets(VK.dev, 2u, w, 0u, NULL);

	memset(&cai, 0, sizeof cai);
	cai.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO;
	cai.commandPool = VK.cpool;
	cai.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY;
	cai.commandBufferCount = 1u;
	if (vkAllocateCommandBuffers(VK.dev, &cai, &cb) != VK_SUCCESS) {
		if (err != NULL && err_cap > 0u)
			snprintf(err, err_cap, "vkAllocateCommandBuffers failed");
		goto cleanup;
	}

	memset(&bi, 0, sizeof bi);
	bi.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO;
	bi.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT;
	vkBeginCommandBuffer(cb, &bi);
	vkCmdBindPipeline(cb, VK_PIPELINE_BIND_POINT_COMPUTE, VK.pipe);
	vkCmdBindDescriptorSets(cb, VK_PIPELINE_BIND_POINT_COMPUTE, VK.pl, 0u, 1u, &dset, 0u, NULL);
	groups = (cfg->nchains + 63u) / 64u;
	vkCmdDispatch(cb, groups, 1u, 1u);
	vkEndCommandBuffer(cb);

	memset(&sub, 0, sizeof sub);
	sub.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO;
	sub.commandBufferCount = 1u;
	sub.pCommandBuffers = &cb;
	if (vkQueueSubmit(VK.queue, 1u, &sub, VK_NULL_HANDLE) != VK_SUCCESS ||
	    vkQueueWaitIdle(VK.queue) != VK_SUCCESS) {
		if (err != NULL && err_cap > 0u)
			snprintf(err, err_cap, "vulkan compute dispatch failed");
		goto cleanup;
	}

	gpu_out = (const struct st_vk_chain_out *)bout.p;
	for (i = 0u; i < cfg->nchains; i++) {
		chains[i].found = gpu_out[i].found;
		chains[i].best_perf = gpu_out[i].best_perf;
		chains[i].proposals = gpu_out[i].proposals;
		chains[i].accepted = gpu_out[i].accepted;
		chains[i].zeros = gpu_out[i].zeros;
		chains[i].live_n = gpu_out[i].live_n;
		if (gpu_out[i].found)
			ctil_stoke_unpack_prog(gpu_out[i].prog, &chains[i].best_prog);
		else
			memset(&chains[i].best_prog, 0, sizeof chains[i].best_prog);
	}
	ok = 1;

cleanup:
	if (cb != VK_NULL_HANDLE)
		vkFreeCommandBuffers(VK.dev, VK.cpool, 1u, &cb);
	if (dpool != VK_NULL_HANDLE)
		vkDestroyDescriptorPool(VK.dev, dpool, NULL);
	st_vk_free_buf(&bout);
	st_vk_free_buf(&bcfg);
	return ok;
}

#else

int ctil_stoke_vk_available(char *info, size_t info_cap)
{
	if (info != NULL && info_cap > 0u)
		snprintf(info, info_cap, "vulkan backend not compiled");
	return 0;
}

int ctil_stoke_vk_run(const struct ctil_stoke_cfg *cfg,
                      struct ctil_stoke_chain_out *chains,
                      char *err, size_t err_cap)
{
	(void)cfg;
	(void)chains;
	if (err != NULL && err_cap > 0u)
		snprintf(err, err_cap, "vulkan backend not compiled");
	return 0;
}

#endif
