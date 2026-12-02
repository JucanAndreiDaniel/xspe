;; a texture whose guest format has no Vulkan format in this build (the
;; tests' pinned limits are the spec's: no BC, so the DXT formats have none):
;; the presenter draws without it, counts it, and says so once per format,
;; with the format's name and the build's limits

(in-package :rsxvk)

(defun check-tex (what got want)
  (format t "~:[FAIL~;ok~] ~A~%" (equal got want) what))

(defun set-texture (g format)
  "unit 0: a 4 x 4 2D texture of guest FORMAT in local memory"
  (setf (gfx-ref g texture 0 enable) 1 (gfx-ref g texture 0 address) #xC0100000 (gfx-ref g texture 0 format) format
        (gfx-ref g texture 0 width) 4 (gfx-ref g texture 0 height) 4))

(texcache-reset *texcache*)
(let ((p present:*present*) (g (make-gfx)) (dxt1 #x10086) (dxt45 #x10088))
  (check-tex "DXT1 has no Vulkan format under the spec's limits" (vk-format-of dxt1 :texture) 0)
  (set-texture g dxt1)
  (check-tex "a DXT1 texture gives no image" (present-texture-image p g 0 0) 0)
  (check-tex "nor a second time, said once" (present-texture-image p g 0 0) 0)
  (set-texture g dxt45)
  (check-tex "a DXT45 texture, said once too" (present-texture-image p g 0 0) 0)
  (check-tex "three textures drawn without a format, two formats said"
             (list (tc-no-format *texcache*) (tc-no-format-said *texcache*)) (list 3 2)))
