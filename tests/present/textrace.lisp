;; the textures of texgpu.lisp's frames against the reference device and
;; Vulkan: on a build without VK_KHR_push_descriptor (the tests' spec limits)
;; each draw's units are written to a set of the frame's pool and bound
;; (host-vkp-bind-textures), with the views and samplers the model makes

(in-package :rsxvk)

(defvar *model* (make-vk-model))
(setq *present-arena* (vkm-arena *model*)
      *vk-reference-model* *model*)
(main)
(let ((g (vkm-gfx *model*)))
  (format t "push descriptors ~:[no~;yes~]: texture sets bound ~D, bindings ~D; model: draws ~D~%"
          (vk-extension "VK_KHR_push_descriptor") *ref-texture-binds* *ref-texture-bindings*
          (gfx-draw-serial g)))
