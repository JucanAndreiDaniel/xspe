;;;; nvrmpkg.lisp - the PRESENT package of a build whose GPU host is Linux NVIDIA RM (XSPE_GPU=nvrm).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :present
  (:use :cl :core :hostisa.nvrm)
  (:export
    ;; the presenter (nvrmframe.lisp)
    #:present-open #:present-close #:present-poll #:present-video-mode
    #:present-clear #:present-draw #:present-skip #:present-pair-summary
    #:present-frame #:present-frame-end #:present-flush
    ;; direct Linux NVIDIA RM channel and SM75+ GPU compute & clear surface (nvrmframe.lisp + nvcommon.lisp)
    #:present-nv-gpu #:present-nv-exec #:present-nv-sync
    #:present-nv-buf-map #:present-nv-kern-off #:present-nv-cb0-off
    #:present-nv-buf-off #:present-nv-buf-gpu #:present-nv-buf-cap
    #:present-nv-fill-gpu #:present-nv-fill-guest
    #:present-nv-blit-gpu #:present-nv-blit-guest #:present-nv-draw-tri-gpu
    #:present-nv-compute #:present-nv-compute-at #:present-nv-status
    #:present-nv-pack-color #:present-nv-pack-color16 #:present-nv-pack-mask #:present-nv-pack-mask16
    #:present-nv-pack-depth #:present-nv-pack-depth-mask
    #:present-nv-prmt-sel #:present-nv-prmt-alpha-or #:present-nv-prmt-compose
    #:define-nv-clear-pack
    #:*nvrm-ctx* #:*nvrm-exec* #:*nvrm-exec-open*
    #:*nvrm-gpu-clears* #:*nvrm-fallback-clears*
    #:*nvrm-draws* #:*nvrm-gpu-draws* #:*nvrm-fallback-draws*
    #:*nvrm-dispatches*
    ;; pictures a machine makes itself
    #:present-picture #:present-picture-put #:present-picture-guest #:present-show #:present-show-black
    #:present-show-guest #:present-shot
    ;; compute rasterizer fallback (noraster.lisp)
    #:present-raster-open #:present-raster-draw #:present-raster-upload-begin #:present-raster-upload
    #:present-raster-show #:present-raster-read #:present-raster-put16 #:present-raster-get
    #:present-raster-want-x #:present-raster-want-y #:present-raster-want-w #:present-raster-want-h
    ;; the platform's screen (vdhosts.lisp)
    #:host-scr-open #:host-scr-begin #:host-scr-put #:host-scr-show #:host-scr-poll #:host-scr-dump #:host-scr-close
    ;; what the run layer's title reads (vdhosts.lisp + nvrmframe.lisp)
    #:host-vkp-title #:host-vkp-title-fact #:present #:*present*
    #:pr-open #:pr-frames #:pr-draws #:pr-skipped #:pr-uploads))
