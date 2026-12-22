;; RSX VkSampler emission (src/isel/rsxvktx.lisp): fragment shaders divide
;; unnormalised coordinates by texture size in SPIR-V (rsxspvt.lisp, control
;; bit 12), so present-sampler must always emit a normalised VkSampler, keep
;; the sampler's filter/wrap/compare fields unclamped, preserve the abstract
;; texture unnormalized flag, and share the cached handle with normalised units.
;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ps3.present)

(defvar *m* (isa.vk:make-vk-model))
(defvar *a* (isa.vk:vkm-arena *m*))
(isa.vk:vka-init *a*)
(setq *present-arena* *a*
      isa.vk:*vk-reference-model* *m*)

(defvar *p* (present::make-present))
(setf (pr-device *p*) 1)
(pair-cache-open (vgx-pc *vkgfx*))

(let ((g (make-gfx)))
  (setf (gfx-ref g texture 0 unnormalized) 1
        (gfx-ref g sampler 0 min-filter) (gfx-code filter nearest)
        (gfx-ref g sampler 0 mag-filter) (gfx-code filter linear)
        (gfx-ref g sampler 0 mipmap-mode) (gfx-code mipmap-mode linear)
        (gfx-ref g sampler 0 address-u) (gfx-code address-mode repeat)
        (gfx-ref g sampler 0 address-v) (gfx-code address-mode clamp-to-border)
        (gfx-ref g sampler 0 min-lod) 1.0
        (gfx-ref g sampler 0 max-lod) 4.0
        (gfx-ref g sampler 0 anisotropy) 8.0
        (gfx-ref g sampler 0 compare-enable) 1)
  (isa.vk:vka-reset *a*)
  (let* ((base (isa.vk:vk-alloc *a* isa.vk::VkSamplerCreateInfo))
         (s1 (progn (isa.vk:vka-reset *a*) (present-replay-sampler-normalized *p* g 0)))
         (after-unnorm (gfx-ref g texture 0 unnormalized))
         (unnorm-vk (isa.vk:vk-read *a* isa.vk::VkSamplerCreateInfo base :unnormalized-coordinates))
         (min-f (isa.vk:vk-read *a* isa.vk::VkSamplerCreateInfo base :min-filter))
         (mag-f (isa.vk:vk-read *a* isa.vk::VkSamplerCreateInfo base :mag-filter))
         (mip-m (isa.vk:vk-read *a* isa.vk::VkSamplerCreateInfo base :mipmap-mode))
         (addr-u (isa.vk:vk-read *a* isa.vk::VkSamplerCreateInfo base :address-mode-u))
         (addr-v (isa.vk:vk-read *a* isa.vk::VkSamplerCreateInfo base :address-mode-v))
         (cmp-en (isa.vk:vk-read *a* isa.vk::VkSamplerCreateInfo base :compare-enable)))
    (setf (gfx-ref g texture 0 unnormalized) 0)
    (let ((s2 (present-replay-sampler-normalized *p* g 0)))
      (format t "rsx-unnorm: ok=~D same=~D kept=~D vk-unnorm=~D min=~D mag=~D mip=~D u=~D v=~D cmp=~D~%"
              (if (/= s1 0) 1 0) (if (= s1 s2) 1 0) after-unnorm
              unnorm-vk min-f mag-f mip-m addr-u addr-v cmp-en))))
