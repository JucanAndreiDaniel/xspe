;;;; passplan_rt.lisp - eval + lowered C99 test for slot-derived DS 3D PP-RT-TABLE and PP-RT-PICK-DOMAIN.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Verifies that both the fallback single-slot table (:ndsgx-sw) and a heterogeneous 2-slot table
;;;; (:ndsgx-het) derived via GX-REGISTER-PASS-HOST / PASSPLAN-HOST-FROM-SLOTS lower to C99 and
;;;; pick the CPU for small host-resident draws and the GPU slot for full-frame 256x192 passes.

(in-package :isa.ndsgx)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (gx-register-pass-host :host :ndsgx-sw)
  (gx-register-pass-host :host :ndsgx-het
    :slots '((0 :host :sw :memory :shared)
             (1 :host :vk :memory :local :link-mbps 16000))))

(define-passplan-rt-table gx-sw-rt-table  :ndsgx-sw)
(define-passplan-rt-table gx-het-rt-table :ndsgx-het)

(defconstant +sw-mem-host+  (passplan-mem-index :ndsgx-sw  :host))
(defconstant +het-mem-host+ (passplan-mem-index :ndsgx-het :host))
(defconstant +het-mem-dev+  (passplan-mem-index :ndsgx-het :device))

(defvar *rt-sw*  (make-pp-rt-table))
(defvar *rt-het* (make-pp-rt-table))
(declaim (type pp-rt-table *rt-sw* *rt-het*))

(defun show-u32 (label v)
  (declare (type string label) (type u32 v))
  (host-write-string label)
  (host-write-udec v)
  (host-newline))

(define-entry main "main" ()
  (gx-sw-rt-table  *rt-sw*)
  (gx-het-rt-table *rt-het*)
  (show-u32 "sw-domains: "     (pprt-ndomains *rt-sw*))
  (show-u32 "sw-mems: "        (pprt-nmems *rt-sw*))
  (show-u32 "sw-small: "       (pp-rt-pick-domain *rt-sw* +pp-op-draw+ 16 1024 +sw-mem-host+ +sw-mem-host+))
  (show-u32 "sw-large: "       (pp-rt-pick-domain *rt-sw* +pp-op-dispatch+ +gx-frame-pixels+ (* +gx-frame-pixels+ 4) +sw-mem-host+ +sw-mem-host+))
  (show-u32 "het-domains: "    (pprt-ndomains *rt-het*))
  (show-u32 "het-mems: "       (pprt-nmems *rt-het*))
  (show-u32 "het-small-draw: " (pp-rt-pick-domain *rt-het* +pp-op-draw+ 16 1024 +het-mem-host+ +het-mem-host+))
  (show-u32 "het-frame-disp: " (pp-rt-pick-domain *rt-het* +pp-op-dispatch+ +gx-frame-pixels+ (* +gx-frame-pixels+ 4) +het-mem-host+ +het-mem-host+))
  (show-u32 "het-frame-draw: " (pp-rt-pick-domain *rt-het* +pp-op-draw+ +gx-frame-pixels+ (* +gx-frame-pixels+ 4) +het-mem-host+ +het-mem-dev+))
  0)

#-ctil (main)
