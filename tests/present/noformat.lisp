;; a render target whose surface format has no Vulkan format: the presenter
;; says so once per format, with the depth/stencil formats the device has
;; for a depth format, and counts the rest at close (the reference device:
;; every format)

(in-package :present)

(setq *present-trace* nil)
(present-reset *present*)
(present-no-format *present* 1280 720 #x12102)
(present-no-format *present* 1280 720 #x12102)
(present-no-format *present* 64 32 #x12008)
(present-close)
