;; A device's facts under the driver bans (tests/isa/vk/bans.cmake loads this after the vklimits.lisp that
;; cmake/vkdevice.cmake wrote from tests/isa/vk/bans-device.json, as it is and with an older driver): an off line
;; takes the extension out and the limit down to the spec's, which a spec build cannot show.
(in-package :isa.vk)

(format t "extension VK_KHR_push_descriptor (the device lists it): ~S~%" (vk-extension "VK_KHR_push_descriptor"))
(format t "extension VK_EXT_custom_border_color (no line on it): ~S~%" (vk-extension "VK_EXT_custom_border_color"))
(format t "limit maxPushConstantsSize (the device's 256, the spec's 128): ~S~%" (vk-limit max-push-constants-size))
(format t "feature samplerMirrorClampToEdge (the device has it): ~S~%" (vk-feature sampler-mirror-clamp-to-edge))
