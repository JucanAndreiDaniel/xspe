;; What an off driver ban does to the models (tests/isa/vk/bans.cmake loads this after a vklimits.lisp that
;; cmake/vkdevice.cmake matched against tests/isa/vk/bans-test.txt): each line prints a value an off line on
;; RADV from 23.0.0 changes, then the warn and prefer lines' instructions, which no line changes.
(in-package :isa.vk)

(defun say (what value)
  (format t "~A: ~S~%" what value))

(say "the bans that hold" (mapcar (lambda (b) (list (first b) (second b) (third b) (fourth b))) core:*driver-bans*))
(say "feature samplerMirrorClampToEdge" (vk-feature sampler-mirror-clamp-to-edge))
(say "extension VK_KHR_push_descriptor (a spec build lists none)" (vk-extension "VK_KHR_push_descriptor"))
(say "limit maxPushConstantsSize" (vk-limit max-push-constants-size))
(say "format R16G16B16A16_SFLOAT sampled" (vk-format-feature-p "VK_FORMAT_R16G16B16A16_SFLOAT" :sampled))
(say "cull mode with its dynamic state enabled"
     (let ((p (vk-state-change-plan '((raster cull-mode)) :dynamic '("VK_DYNAMIC_STATE_CULL_MODE"))))
       (list :commands (getf p :commands) :pipeline (getf p :pipeline))))
(say "clear" (getf (vk-op-plan 'clear) :command))
(say "OpConvertSToF i32 -> f32, its price (nil: unavailable)" (isa.spirv::spv-op-cost-units "OpConvertSToF" 'f32))
(say "OpConvertSToF in the matcher" (isel::spv-tile-cost "OpConvertSToF" :f32))
(say "GLSL Fma, its price" (isa.spirv::spv-op-cost-units '(glsl "Fma") 'f32))
(say "GLSL Fma in the matcher" (isel::spv-tile-cost '(glsl "Fma") :f32))
(say "OpFAdd (a warn line), its price" (isa.spirv::spv-op-cost-units "OpFAdd" 'f32))
(say "OpFMul (a prefer line), its price" (isa.spirv::spv-op-cost-units "OpFMul" 'f32))
