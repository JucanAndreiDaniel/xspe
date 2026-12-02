;; A device's format support forced in on purpose over the spec's
;; (tests/CMakeLists.txt pins the tests' limits to the spec): BC1, BC2 and
;; BC3 textures and D24S8 depth, which the spec's limits leave out, so the
;; plans for them stay tested (rsx_plan_forced). Load it after the Vulkan area.
(in-package :isa.vk)

(dolist (f '(("VK_FORMAT_BC1_RGBA_UNORM_BLOCK" :sampled :filter :transfer-dst)
             ("VK_FORMAT_BC2_UNORM_BLOCK" :sampled :filter :transfer-dst)
             ("VK_FORMAT_BC3_UNORM_BLOCK" :sampled :filter :transfer-dst)
             ("VK_FORMAT_D24_UNORM_S8_UINT" :sampled :filter :compare :depth :transfer-dst :transfer-src)))
  (setf (gethash (car f) *vk-format-support*) (union (gethash (car f) *vk-format-support*) (cdr f))))
;; the host formats again, with their features from that support, and no plan kept from before
(vk-register-formats)
(clrhash *vk-plans*)
