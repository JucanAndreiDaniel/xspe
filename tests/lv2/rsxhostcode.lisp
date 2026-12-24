;;;; rsxhostcode.lisp - 3-step RSX hostdraw probe lists (init, clear+copy, draw+copy) printed as C (draw.cmake, #4676).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Emits the exact FIFO command words produced by ISA.RSX:RSX-HD-EMIT-{INIT,CLEAR,DRAW,COPY}
;;;; and ISEL::GRVRSX-{VP,FP}-COMPILE so both kit.ps3 (lv2_rsxhost) and a real PS3 test our
;;;; live host presenter command stream in three separate steps, each with its own log line.
(in-package :isel)

(defparameter *rsxhost-size* 64)
(defparameter *rsxhost-pitch* (* 4 64))
(defparameter *rsxhost-vram* #x1000000)
(defparameter *rsxhost-surf* #x1000000)
(defparameter *rsxhost-depth* #x1010000)
(defparameter *rsxhost-fp* #x1020000)
(defparameter *rsxhost-ground* #xFF202040)
(defparameter *rsxhost-colour* '(255 51 153 255))
(defparameter *rsxhost-dst-tag* #xDEAD0000)
(defparameter *rsxhost-va0-tag* #x8EAD0000)

(defun rsxhost-slice (buf n)
  (loop for i below n collect (aref buf i)))

(defun rsxhost-find (words tag)
  (or (position tag words) (error "rsxhostcode: tag 0x~8,'0X not found" tag)))

(defun rsxhost-items (name words)
  (format t "static const struct rsx_item ~A_items[] = {~%" name)
  (let ((i 0) (len (length words)) (nitems 0))
    (loop while (< i len) do
      (let* ((hdr (nth i words))
             (cnt (ldb (byte 11 18) hdr))
             (addr (ldb (byte 16 0) hdr))
             (n (1+ cnt))
             (mname (isa.rsx::rsx-method-name-at addr))
             (label (cond ((consp mname) (format nil "~A ~D" (first mname) (second mname)))
                          ((symbolp mname) (symbol-name mname))
                          (t (format nil "0x~4,'0X" addr)))))
        (format t "{ \"~A\", ~D, ~D },~%" label i n)
        (incf i n)
        (incf nitems)))
    (format t "};~%#define ~A_ITEMS_N ~Du~%" (string-upcase name) nitems)))

(let ((buf (make-array 4096 :element-type '(unsigned-byte 32) :initial-element 0)))
  ;; Step 1: exact RSX-HD-EMIT-INIT word stream
  (isa.rsx:rsx-hd-reset-hw)
  (let* ((n-init (isa.rsx:rsx-hd-emit-init buf 0 #xFEED0000 #xFEED0001))
         (init-words (rsxhost-slice buf n-init)))
    (draw-c "rsxhost_init" init-words)
    (rsxhost-items "rsxhost_init" init-words)
    (format t "#define RSXHOST_INIT_N ~Du~%" n-init))

  ;; Step 2: exact RSX-HD-EMIT-CLEAR + RSX-HD-EMIT-COPY
  (setq isa.rsx:*rsx-hd-surf-w* *rsxhost-size*
        isa.rsx:*rsx-hd-surf-h* *rsxhost-size*
        isa.rsx:*rsx-hd-surf-pitch* *rsxhost-pitch*
        isa.rsx:*rsx-hd-surf-off* *rsxhost-surf*
        isa.rsx:*rsx-hd-depth-pitch* *rsxhost-pitch*
        isa.rsx:*rsx-hd-depth-off* *rsxhost-depth*
        isa.rsx:*rsx-hd-clear-color* *rsxhost-ground*
        isa.rsx:*rsx-hd-clear-mask* #xF0)
  (isa.rsx:rsx-hd-set-scissor 0 0 *rsxhost-size* *rsxhost-size*)
  (isa.rsx:rsx-hd-set-viewport 0 0 *rsxhost-size* *rsxhost-size*)
  (let* ((n1 (isa.rsx:rsx-hd-emit-clear buf 0))
         (n2 (isa.rsx:rsx-hd-emit-copy buf n1 #xFEED0000 #xFEED0001
                                       *rsxhost-surf* *rsxhost-dst-tag*
                                       *rsxhost-pitch* *rsxhost-pitch*
                                       *rsxhost-pitch* *rsxhost-size*))
         (cc-words (rsxhost-slice buf n2)))
    (draw-c "rsxhost_clear_copy" cc-words)
    (rsxhost-items "rsxhost_clear_copy" cc-words)
    (format t "#define RSXHOST_CLEAR_N ~Du~%" n2)
    (format t "#define RSXHOST_CLEAR_DST_IDX ~Du~%" (rsxhost-find cc-words *rsxhost-dst-tag*)))

  ;; Step 3: exact GRVRSX VP + FP + RSX-HD-EMIT-DRAW + RSX-HD-EMIT-COPY
  (flet ((position-in (k) (grv "input" :imm k))
         (constant-col (k) (grv "const" :imm (f32-bits (/ (float (nth k *rsxhost-colour*) 1.0) 255.0)))))
    (let* ((fp-ctrl (draw-fragment "rsxhost_fp" #'constant-col))
           (vp-words (draw-vertex 1 (list 0 #'position-in)))
           (vp-nw (length vp-words)))
      (setq isa.rsx:*rsx-hd-vp-start* 0
            isa.rsx:*rsx-hd-vp-nwords* vp-nw
            isa.rsx:*rsx-hd-vp-nconsts* 0
            isa.rsx:*rsx-hd-vp-in-mask* 1
            isa.rsx:*rsx-hd-vp-out-mask* #x20
            isa.rsx:*rsx-hd-fp-off* *rsxhost-fp*
            isa.rsx:*rsx-hd-fp-loc* 1
            isa.rsx:*rsx-hd-fp-control* fp-ctrl
            isa.rsx:*rsx-hd-depth-en* 0
            isa.rsx:*rsx-hd-depth-write* 0
            isa.rsx:*rsx-hd-blend-en* 0
            isa.rsx:*rsx-hd-cull-en* 0
            isa.rsx:*rsx-hd-va-dirty* 1
            isa.rsx:*rsx-hd-first* 0
            isa.rsx:*rsx-hd-count* 3)
      (dotimes (k vp-nw)
        (setf (aref isa.rsx:*rsx-hd-vp-words* k) (nth k vp-words)))
      (dotimes (a 16)
        (setf (aref isa.rsx:*rsx-hd-va-en* a) 0
              (aref isa.rsx:*rsx-hd-va-off* a) 0
              (aref isa.rsx:*rsx-hd-va-fmt* a) 2))
      ;; Attribute 0: 4x f32 clip-space position in IO memory (bit 31 = 1 -> MAIN DMA)
      (isa.rsx:rsx-hd-set-va 0 *rsxhost-va0-tag* 2 4 16)
      (let* ((d1 (isa.rsx:rsx-hd-emit-draw buf 0))
             (d2 (isa.rsx:rsx-hd-emit-copy buf d1 #xFEED0000 #xFEED0001
                                           *rsxhost-surf* *rsxhost-dst-tag*
                                           *rsxhost-pitch* *rsxhost-pitch*
                                           *rsxhost-pitch* *rsxhost-size*))
             (dc-words (rsxhost-slice buf d2)))
        (draw-c "rsxhost_draw_copy" dc-words)
        (rsxhost-items "rsxhost_draw_copy" dc-words)
        (format t "#define RSXHOST_DRAW_N ~Du~%" d2)
        (format t "#define RSXHOST_DRAW_VA0_IDX ~Du~%" (rsxhost-find dc-words *rsxhost-va0-tag*))
        (format t "#define RSXHOST_DRAW_DST_IDX ~Du~%" (rsxhost-find dc-words *rsxhost-dst-tag*)))))

  ;; Three clip-space vertices covering (16,16)-(48,16)-(16,48) in 64x64 viewport (ox=32, oy=32, sx=32, sy=32)
  (draw-c "rsxhost_verts"
          (mapcar #'f32-bits '(-0.5 -0.5 0.5 1.0   0.5 -0.5 0.5 1.0   -0.5 0.5 0.5 1.0)))
  (format t "#define DRAW_REFERENCE 0x~Xu~%" (isa.rsx::rmi-base (isa.rsx::rsx-find-method "NV406E_SET_REFERENCE")))
  (format t "enum { RSXHOST_SIZE = ~Du, RSXHOST_VRAM = 0x~Xu, RSXHOST_SURF = 0x~Xu, RSXHOST_FP = 0x~Xu };~%"
          *rsxhost-size* *rsxhost-vram* *rsxhost-surf* *rsxhost-fp*)
  (format t "#define RSXHOST_GROUND 0x~8,'0Xu~%" *rsxhost-ground*)
  (format t "#define RSXHOST_COLOUR 0x~2,'0X~{~2,'0X~}u~%"
          (fourth *rsxhost-colour*) (subseq *rsxhost-colour* 0 3)))
