;;;; package.lisp - the PRESENT package: RSX frames to Vulkan, shown in a window or offscreen.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :present
  (:use :cl :core :isa.rsx :isa.vk)
  (:shadowing-import-from :isa.rsx #:reg)
  (:export
    ;; the presenter (frame.lisp): open it, then RSX events become Vulkan commands
    #:*present* #:present-open #:present-close #:present-poll
    #:pr-frames #:pr-draws #:pr-clears #:pr-skipped #:pr-skip-why #:pr-open
    ;; textures (texture.lisp): the shader translation's interface
    #:present-texture-kind #:present-texture-control #:present-prepare-textures #:present-bind-textures
    #:present-texture-view #:present-texture-sampler #:*texcache* #:tc-uploads #:tc-hits #:tc-rtt #:tc-full
    ;; surfaces (surface.lisp)
    #:*present-write-back* #:present-surface-vk-format
    ;; the translated programs (program.lisp)
    #:present-program-texture-mask #:*present-shaders* #:psh-made #:psh-failed #:psh-untranslated
    ;; the device layer (hosts.lisp)
    #:host-vkp-pixel #:host-vkp-dump #:*present-trace*))
