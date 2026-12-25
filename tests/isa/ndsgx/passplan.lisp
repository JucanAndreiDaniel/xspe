;;;; passplan.lisp - eval tests for DS 3D core:passplan host derivation and frame DAG verification.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.ndsgx)

;; 1. Host derivation paths: explicit :slots, bound core:*gpu-slots* without :slots, and fallback
(gx-register-pass-host :host :ndsgx-sw)
(gx-register-pass-host :host :ndsgx-het
  :slots '((0 :host :sw :memory :shared)
           (1 :host :vk :memory :local :link-mbps 16000)))
(let ((prev-bound (boundp 'core::*gpu-slots*))
      (prev-val   (and (boundp 'core::*gpu-slots*) (symbol-value 'core::*gpu-slots*))))
  (unwind-protect
      (progn
        (setf (symbol-value 'core::*gpu-slots*)
              '((0 :host :sw :memory :shared)
                (1 :host :vk :memory :local :link-mbps 16000)))
        (gx-register-pass-host :host :ndsgx-auto))
    (if prev-bound
        (setf (symbol-value 'core::*gpu-slots*) prev-val)
        (makunbound 'core::*gpu-slots*))))

(let ((n-sw   (length (getf (passplan-host :ndsgx-sw)   :engines)))
      (n-het  (length (getf (passplan-host :ndsgx-het)  :engines)))
      (n-auto (length (getf (passplan-host :ndsgx-auto) :engines))))
  (unless (and (= n-sw 1) (= n-het 2) (= n-auto 2))
    (error "unexpected derived engine counts: sw=~D het=~D auto=~D" n-sw n-het n-auto))
  (format t "hosts: sw=~D het=~D auto=~D~%" n-sw n-het n-auto))

;; 2. Shadow polygons modulate when textured and NEVER read TOON_TABLE (:gx-toon)
(let* ((ops-tex   (gx-frame-pass-ops #x4001 :opaque 64 :shadows 16))
       (ops-notex (gx-frame-pass-ops #x4000 :opaque 64 :shadows 16))
       (shd-tex   (find "gx-shadow-polys" ops-tex   :key #'core::po-label :test #'string=))
       (shd-notex (find "gx-shadow-polys" ops-notex :key #'core::po-label :test #'string=))
       (res-tex   (mapcar #'core::pa-res (core::po-accesses shd-tex)))
       (res-notex (mapcar #'core::pa-res (core::po-accesses shd-notex))))
  (unless (and (member :gx-tex res-tex) (member :gx-pal res-tex) (not (member :gx-toon res-tex)))
    (error "textured shadow op unexpected accesses: ~S" res-tex))
  (unless (and (not (member :gx-tex res-notex)) (not (member :gx-toon res-notex)))
    (error "untextured shadow op unexpected accesses: ~S" res-notex))
  (format t "shadow-accesses: tex=~D notex=~D~%" (length res-tex) (length res-notex)))

;; 3. Combined post-frame pass (gx-pass-end matches pass-assemble-end: edge, fog, or both in one pass)
(flet ((end-res (dc)
         (let ((op (find "gx-pass-end" (gx-frame-pass-ops dc :opaque 16) :key #'core::po-label :test #'string=)))
           (mapcar #'core::pa-res (core::po-accesses op)))))
  (let ((re (end-res #x0020)) (rf (end-res #x0080)) (rb (end-res #x00A0)))
    (unless (and (member :gx-edge-tbl re) (not (member :gx-fog-tbl re))
                 (not (member :gx-edge-tbl rf)) (member :gx-fog-tbl rf)
                 (member :gx-edge-tbl rb) (member :gx-fog-tbl rb))
      (error "gx-pass-end accesses mismatch: edge=~S fog=~S both=~S" re rf rb))
    (format t "end-pass-accesses: edge=~D fog=~D both=~D~%" (length re) (length rf) (length rb))))

;; 4. core:passplan-solve, passplan-verify, and non-bouncing GPU placement across DS 3D frame DAGs
(dolist (spec '(("full-edge-fog"    #x00A9 128 32 0)
                ("clearimg-shadow"  #x4001  64  0 16)
                ("empty-clear"      #x0000   0  0 0)
                ("opaque-fog"       #x0081 512  0 0)))
  (destructuring-bind (label dc opq trn shd) spec
    (dolist (host '(:ndsgx-het :ndsgx-auto :ndsgx-sw :cpu))
      (multiple-value-bind (plan ops)
          (gx-plan-frame dc :host host :opaque opq :translucent trn :shadows shd)
        (let ((v (passplan-verify ops plan :host host :live-outs '(:gx-color) :transient '(:gx-depth :gx-attr))))
          (unless (eq (car v) :ok)
            (error "passplan ~A on ~S failed verify: ~S" label host v))
          ;; Verify render ops (non-flip) never bounce GPU -> CPU -> GPU on heterogeneous hosts
          (when (and (member host '(:ndsgx-het :ndsgx-auto))
                     (member label '("full-edge-fog" "opaque-fog") :test #'string=))
            (dolist (op ops)
              (unless (eq (core::po-kind op) :flip)
                (let ((eng (getf (find (core::po-id op) (getf plan :placement) :key (lambda (x) (getf x :id))) :engine)))
                  (unless (eq eng :vk-1)
                    (error "passplan ~A on ~S bounced op ~A onto ~S (expected :vk-1)"
                           label host (core::po-label op) eng))))))
          (format t "passplan ~A ~(~A~): ops=~D ok=1~%" label host (length ops)))))))
