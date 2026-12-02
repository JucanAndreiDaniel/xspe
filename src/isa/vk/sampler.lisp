;;;; sampler.lisp - samplers, image views and pushed texture descriptors from the abstract state.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The emitter's texture side (emit.lisp has the rest): a VkSampler from
;;;; element i of the abstract SAMPLER group, a VkImageView with a component
;;;; mapping, and the texture set's descriptors pushed for a draw
;;;; (VK_KHR_push_descriptor). Canonical values become Vulkan's here: the
;;;; address modes and filters Vulkan lacks take their nearest Vulkan
;;;; equivalent (the RSX's GL-style CLAMP is clamp to edge, its mirror-once
;;;; modes mirror clamp to edge, convolution filters linear). The build's
;;;; device decides at build time (limits.lisp): anisotropy and its maximum,
;;;; mirror clamp to edge, custom border colours (else the nearest of
;;;; Vulkan's three). A level-0
;;;; only filter (mipmap-mode none) is nearest mipmapping clamped to LOD
;;;; 0.25, as Vulkan's specification advises for GL's non-mipmap filters.

(in-package :isa.vk)

(define-vk-enum address-mode "VK_SAMPLER_ADDRESS_MODE_")
(define-vk-enum filter "VK_FILTER_")
(define-vk-enum mipmap-mode "VK_SAMPLER_MIPMAP_MODE_")
(define-vk-enum component-swizzle "VK_COMPONENT_SWIZZLE_")

(define-vk-host vkCreateSampler vkDestroySampler vkCreateImageView vkDestroyImageView vkCmdPushDescriptorSet)

(defmacro vk-mirror-clamp ()
  "mirror clamp to edge, or clamp to edge without the feature"
  (if (vk-feature sampler-mirror-clamp-to-edge)
      (vk-find-value "VK_SAMPLER_ADDRESS_MODE_MIRROR_CLAMP_TO_EDGE")
      (vk-find-value "VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE")))

(defun vk-address-mode (mode)
  "the VkSamplerAddressMode of a canonical address-mode"
  (declare (type u8 mode))
  (cond ((= mode (gfx-code address-mode clamp)) (vk-value VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE))
        ((or (= mode (gfx-code address-mode mirror-once-clamp))
             (= mode (gfx-code address-mode mirror-once-clamp-to-border))
             (= mode (gfx-code address-mode mirror-clamp-to-edge)))
         (vk-mirror-clamp))
        (t (gfx->vk address-mode mode))))

(defmacro vk-custom-border-p ()
  "can a sampler have any border colour (VK_EXT_custom_border_color, without a format)?"
  (and (vk-extension "VK_EXT_custom_border_color") (vk-feature custom-border-colors)
       (vk-feature custom-border-color-without-format) t))

(defun vk-border-color (gfx i)
  "the VkBorderColor of sampler I: custom, or the nearest of Vulkan's three without the extension"
  (declare (type gfx gfx) (type u8 i))
  (cond ((vk-custom-border-p) (vk-value VK_BORDER_COLOR_FLOAT_CUSTOM_EXT))
        ((< (gs sampler i border-a) 0.5) (vk-value VK_BORDER_COLOR_FLOAT_TRANSPARENT_BLACK))
        ((< (+ (gs sampler i border-r) (gs sampler i border-g) (gs sampler i border-b)) 1.5)
         (vk-value VK_BORDER_COLOR_FLOAT_OPAQUE_BLACK))
        (t (vk-value VK_BORDER_COLOR_FLOAT_OPAQUE_WHITE))))

(defun vk-filter (f)
  (declare (type u8 f))
  (if (= f (gfx-code filter nearest)) (vk-value VK_FILTER_NEAREST) (vk-value VK_FILTER_LINEAR)))

(defun vk-border-p (gfx i)
  "does sampler I clamp to its border on some axis?"
  (declare (type gfx gfx) (type u8 i))
  (or (= (gs sampler i address-u) (gfx-code address-mode clamp-to-border))
      (= (gs sampler i address-v) (gfx-code address-mode clamp-to-border))
      (= (gs sampler i address-w) (gfx-code address-mode clamp-to-border))))

(defun vk-emit-sampler (a device gfx i)
  "a VkSampler made from element I of the SAMPLER group of GFX -> its handle, 0 on failure"
  (declare (type vk-arena a) (type (unsigned-byte 64) device) (type gfx gfx) (type u8 i))
  (let* ((info (vk-alloc a VkSamplerCreateInfo))
         (custom (vk-alloc a VkSamplerCustomBorderColorCreateInfoEXT))
         (out (vk-alloc a VkSampler))
         (none (= (gs sampler i mipmap-mode) (gfx-code mipmap-mode none)))
         (aniso (and (vk-feature sampler-anisotropy) (> (gs sampler i anisotropy) 1.0)
                     (/= (gs sampler i min-filter) (gfx-code filter nearest))))
         (border (vk-border-p gfx i)))
    (when (= (vka-overflow a) 1)
      (return-from vk-emit-sampler 0))
    (vk-set a VkSamplerCustomBorderColorCreateInfoEXT custom
            :custom-border-color.float32.0 (gs sampler i border-r)
            :custom-border-color.float32.1 (gs sampler i border-g)
            :custom-border-color.float32.2 (gs sampler i border-b)
            :custom-border-color.float32.3 (gs sampler i border-a)
            :format (vk-value VK_FORMAT_UNDEFINED))
    (vk-set a VkSamplerCreateInfo info
            :p-next (if (and border (vk-custom-border-p)) custom 0)
            :mag-filter (vk-filter (gs sampler i mag-filter))
            :min-filter (vk-filter (gs sampler i min-filter))
            :mipmap-mode (if (= (gs sampler i mipmap-mode) (gfx-code mipmap-mode linear))
                             (vk-value VK_SAMPLER_MIPMAP_MODE_LINEAR)
                             (vk-value VK_SAMPLER_MIPMAP_MODE_NEAREST))
            :address-mode-u (vk-address-mode (gs sampler i address-u))
            :address-mode-v (vk-address-mode (gs sampler i address-v))
            :address-mode-w (vk-address-mode (gs sampler i address-w))
            :mip-lod-bias (gs sampler i lod-bias)
            :anisotropy-enable (if aniso 1 0)
            :max-anisotropy (if aniso (min (gs sampler i anisotropy) (vk-limit max-sampler-anisotropy)) 1.0)
            :compare-enable (gs sampler i compare-enable)
            :compare-op (gfx->vk compare-op (gs sampler i compare))
            :min-lod (if none 0.0 (gs sampler i min-lod))
            :max-lod (if none 0.25 (max (gs sampler i min-lod) (gs sampler i max-lod)))
            :border-color (if border (vk-border-color gfx i) (vk-value VK_BORDER_COLOR_FLOAT_TRANSPARENT_BLACK))
            :unnormalized-coordinates 0)
    (if (= (host-vk-create-sampler device info 0 out) (vk-value VK_SUCCESS))
        (vk-read a VkSampler out)
        0)))

(defun vk-emit-image-view (a device image format view-type swizzle aspect levels layers)
  "a VkImageView of IMAGE (a VkImage): FORMAT, VIEW-TYPE (a VkImageViewType), SWIZZLE four
   canonical component-swizzle codes for R G B A (R in the low byte), ASPECT (VkImageAspectFlags),
   every level and LAYERS layers -> its handle, 0 on failure"
  (declare (type vk-arena a) (type (unsigned-byte 64) device image) (type u32 format view-type swizzle aspect)
           (type u32 levels layers))
  (let ((info (vk-alloc a VkImageViewCreateInfo)) (out (vk-alloc a VkImageView)))
    (when (= (vka-overflow a) 1)
      (return-from vk-emit-image-view 0))
    (vk-set a VkImageViewCreateInfo info
            :image image :view-type view-type :format format
            :components.r (gfx->vk component-swizzle (ldb (byte 8 0) swizzle))
            :components.g (gfx->vk component-swizzle (ldb (byte 8 8) swizzle))
            :components.b (gfx->vk component-swizzle (ldb (byte 8 16) swizzle))
            :components.a (gfx->vk component-swizzle (ldb (byte 8 24) swizzle))
            :subresource-range.aspect-mask aspect
            :subresource-range.base-mip-level 0 :subresource-range.level-count levels
            :subresource-range.base-array-layer 0 :subresource-range.layer-count layers)
    (if (= (host-vk-create-image-view device info 0 out) (vk-value VK_SUCCESS))
        (vk-read a VkImageView out)
        0)))

(defun vk-texture-writes (a mask views samplers layouts)
  "-> the VkWriteDescriptorSet (in A) of the combined image samplers of the
   bindings in MASK (bit b: binding b): VIEWS, SAMPLERS and image LAYOUTS
   (VkImageLayout) per binding, their set left to who writes them; 0 when
   MASK is empty or A is full"
  (declare (type vk-arena a) (type u32 mask)
           (type (simple-array (unsigned-byte 64) (20)) views samplers)
           (type (simple-array (unsigned-byte 32) (20)) layouts))
  (let* ((n (logcount mask))
         (writes (vk-alloc a VkWriteDescriptorSet n))
         (infos (vk-alloc a VkDescriptorImageInfo n))
         (k 0))
    (declare (type u32 k))
    (when (or (= n 0) (= (vka-overflow a) 1))
      (return-from vk-texture-writes 0))
    (dotimes (b 20)
      (when (logbitp b mask)
        (let ((info (vk-elt VkDescriptorImageInfo infos k)))
          (vk-set a VkDescriptorImageInfo info
                  :sampler (aref samplers b) :image-view (aref views b) :image-layout (aref layouts b))
          (vk-set a VkWriteDescriptorSet (vk-elt VkWriteDescriptorSet writes k)
                  :dst-binding b :descriptor-count 1
                  :descriptor-type (vk-value VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER)
                  :p-image-info info)
          (setq k (+ k 1)))))
    writes))

(defun vk-emit-push-textures (a cb layout set mask views samplers layouts)
  "push the combined image samplers of the bindings in MASK (bit b: binding b) of set SET:
   VIEWS, SAMPLERS and image LAYOUTS (VkImageLayout) per binding (VK_KHR_push_descriptor)"
  (declare (type vk-arena a) (type (unsigned-byte 64) cb layout) (type u32 set mask)
           (type (simple-array (unsigned-byte 64) (20)) views samplers)
           (type (simple-array (unsigned-byte 32) (20)) layouts))
  (let ((writes (vk-texture-writes a mask views samplers layouts)))
    (declare (type (unsigned-byte 64) writes))
    (unless (= writes 0)
      (host-vk-cmd-push-descriptor-set cb (vk-value VK_PIPELINE_BIND_POINT_GRAPHICS) layout set
                                       (logcount mask) writes))))

(defun vk-destroy-sampler (device sampler)
  (declare (type (unsigned-byte 64) device sampler))
  (host-vk-destroy-sampler device sampler 0))

(defun vk-destroy-image-view (device view)
  (declare (type (unsigned-byte 64) device view))
  (host-vk-destroy-image-view device view 0))
