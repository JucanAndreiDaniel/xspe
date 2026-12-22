;; a texture whose guest format has no Vulkan format here (the tests' pinned
;; limits are the spec's, and no device has picked an optional BC format: no
;; presenter opens in this eval): a BC format (DXT1, DXT45) is decoded on the
;; GPU into R8G8B8A8, counted and said once per format; one with no format at
;; all is drawn without it, counted and said once

(in-package :sys.ps3.present)

(defun check-tex (what got want)
  (format t "~:[FAIL~;ok~] ~A~%" (equal got want) what))

(defun set-texture (g format)
  "unit 0: a 4 x 4 2D texture of guest FORMAT in local memory"
  (setf (gfx-ref g texture 0 enable) 1 (gfx-ref g texture 0 address) #xC0100000 (gfx-ref g texture 0 format) format
        (gfx-ref g texture 0 width) 4 (gfx-ref g texture 0 height) 4))

(present-vkgfx-reset *vkgfx* 0)
(let ((g (make-gfx)) (dxt1 #x10086) (dxt45 #x10088) (none #x1008A))
  (check-tex "DXT1 has no Vulkan format under the spec's limits, so it is decoded"
             (list (isa.vk:vk-format-of dxt1 :texture) (present-vkgfx-bc-codec dxt1) (present-vkgfx-bc-codec dxt45)) (list 0 1 3))
  (check-tex "an RSX code that is no format has neither" (list (isa.vk:vk-format-of none :texture) (present-vkgfx-bc-codec none))
             (list 0 0))
  (set-texture g dxt1)
  (present-replay-texture-decoded dxt1)
  (present-replay-texture-decoded dxt1)
  (set-texture g none)
  (check-tex "a texture of no format gives no image" (present-texture-image present:*present* g 0 0) 0)
  (check-tex "two BC textures decoded and one without a format, two formats said"
             (list (vgx-tex-decoded *vkgfx*) (present:texrefusal-count (vgx-refusal *vkgfx*))
                   (present:texrefusal-said (vgx-refusal *vkgfx*))) (list 2 1 2)))
