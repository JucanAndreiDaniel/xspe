;;;; covshade.lisp - host-neutral core:grv coverage-bit and coverage-resolve tests via grvrun (no GPU needed).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Builds core:cov-bit-fp-graph and core:cov-resolve-fp-graph (src/core/gfx/covshade.lisp),
;;;; executes them on the CPU grv interpreter (src/isel/grvrun.lisp), and verifies:
;;;;   1. cov-bit-fp-graph: phase-mask #xF (all pixels alive) and partial 2x2 phase masks across
;;;;      all 4 quadrants (0,0), (1,0), (0,1), (1,1)
;;;;   2. cov-resolve-fp-graph: per-quadrant sample mask ANDing and zero-coverage kill
;;;;   3. alpha-to-coverage with and without 2x2 Bayer dither (including a <= 0 and a >= 1 clamps)
;;;;   4. linear coverage modulation (popcnt(mask) / ns) on RGB, alpha, and both
;;;;   5. table coverage modulation (16-entry mcoeff table)
;;;;   6. alpha-to-one (a2o)
;;;;   7. coverage-to-color (cov-to-col) into selected target
;;;;   8. multi-target (4 RTs) with mixed float/uint/sint target kinds (int RTs passed through bit-exact)

(in-package :isel)

(defvar *frame* (make-array +gf-size+ :element-type 'u32 :initial-element 0))
(defvar *banks* (make-array 4096 :element-type 'u32 :initial-element 0))
(defvar *params* (make-array 32 :element-type 'u32 :initial-element 0))
(defvar *tex-words* (make-array 20 :element-type 'u32 :initial-element 0)) ; 5 units x 4 u32 words
(defparameter *cov-checks* 0)

(defun cov-assert (ok msg)
  (unless ok (error "present_covshade FAIL: ~A" msg))
  (setq *cov-checks* (+ *cov-checks* 1)))

(defun cov-near (got want eps label)
  (cov-assert (< (abs (- got want)) eps)
              (format nil "~A: got ~,5F want ~,5F" label got want)))

(defun grvrun-load (binding addr)
  (declare (type u32 binding addr))
  (if (= binding 1)
      (let ((w (ash addr -2)))
        (if (< w 32) (aref *params* w) 0))
      0))

(defun grvrun-sample (frame imm n mask)
  (declare (type (simple-array u32 (8192)) frame) (type u32 imm n mask) (ignore n))
  (let ((unit (logand imm #xFF))
        (what (logand (ash imm -24) 7)))
    (cov-assert (= what 1) "covshade uses texel fetch (what=1)")
    (dotimes (l 8)
      (when (logbitp l mask)
        (dotimes (c 4)
          (let ((v (if (< unit 5) (aref *tex-words* (+ (* 4 unit) c)) 0)))
            (setf (aref frame (+ +gf-sres+ (* 8 c) l)) v))))))
  nil)

(defun set-tex-u (unit w0 w1 w2 w3)
  (setf (aref *tex-words* (+ (* 4 unit) 0)) w0
        (aref *tex-words* (+ (* 4 unit) 1)) w1
        (aref *tex-words* (+ (* 4 unit) 2)) w2
        (aref *tex-words* (+ (* 4 unit) 3)) w3))

(defun set-tex-f (unit r g b a)
  (set-tex-u unit (f32-bits r) (f32-bits g) (f32-bits b) (f32-bits a)))

(defun run-cov-bit (bit-mask phase-mask fx fy)
  (cov-assert (= (cov-bit-fp-graph bit-mask phase-mask) 1) "cov-bit-fp-graph builds")
  (grv-dead)
  (dotimes (i +gf-size+) (setf (aref *frame* i) 0))
  (setf (aref *frame* +gf-ctl+) 1
        (aref *frame* (+ +gf-ctl+ 1)) 1
        (aref *frame* (+ +gf-in+ 0)) (f32-bits fx)
        (aref *frame* (+ +gf-in+ 8)) (f32-bits fy))
  (setq *gr-mem-ok* 1 *grvrun-undefined* 0)
  (cov-assert (= (grvrun *frame* *banks*) 0) "grvrun executes cov-bit-fp-graph")
  (cov-assert (= *grvrun-undefined* 0) "no undefined values in cov-bit-fp-graph")
  (values (aref *frame* (+ +gf-out+ 0))
          (aref *frame* (+ +gf-out+ 8))
          (aref *frame* (+ +gf-out+ 16))
          (aref *frame* (+ +gf-out+ 24))
          (logand (aref *frame* (+ +gf-ctl+ 2)) 1)))

(defun run-cov-resolve (n-ct ct-kinds cov-to-col cov-ct fx fy)
  (cov-assert (= (cov-resolve-fp-graph n-ct ct-kinds cov-to-col cov-ct) 1) "cov-resolve-fp-graph builds")
  (grvrun-prepare)
  (dotimes (i +gf-size+) (setf (aref *frame* i) 0))
  (setf (aref *frame* +gf-ctl+) 1
        (aref *frame* (+ +gf-ctl+ 1)) 1
        (aref *frame* (+ +gf-in+ 0)) (f32-bits fx)
        (aref *frame* (+ +gf-in+ 8)) (f32-bits fy))
  (setq *grvrun-undefined* 0)
  (cov-assert (= (grvrun-wave *frame* *banks* 0 0 0 0) 0) "grvrun-wave executes cov-resolve-fp-graph")
  (cov-assert (= *grvrun-undefined* 0) "no undefined values in cov-resolve-fp-graph")
  (logand (aref *frame* (+ +gf-ctl+ 2)) 1))

(defun out-u (rt comp)
  (aref *frame* (+ +gf-out+ (* 8 (+ (* 4 rt) comp)) 0)))

(defun out-f (rt comp)
  (bits-f32 (out-u rt comp)))

(defun setup-params (sm00 sm10 sm01 sm11 ns flags)
  (dotimes (i 32) (setf (aref *params* i) 0))
  (setf (aref *params* 0) sm00 (aref *params* 1) sm10
        (aref *params* 2) sm01 (aref *params* 3) sm11
        (aref *params* 4) ns   (aref *params* 5) flags))

;;; 1. cov-bit-fp-graph: full mask and 2x2 phase parity
(defun test-cov-bit ()
  (multiple-value-bind (x y z w kill) (run-cov-bit #x0008 #xF 3.5 5.5)
    (cov-assert (and (= x #x0008) (= y 0) (= z 0) (= w 0) (= kill 0)) "cov-bit full phase"))
  ;; phase-mask = #b0101 (quadrants 0=(0,0) and 2=(0,1) alive; 1=(1,0) and 3=(1,1) killed)
  (dolist (pt '((0.5 0.5 0) (1.5 0.5 1) (0.5 1.5 0) (1.5 1.5 1)))
    (destructuring-bind (fx fy want-kill) pt
      (multiple-value-bind (x y z w kill) (run-cov-bit #x0004 #b0101 fx fy)
        (declare (ignore y z w))
        (cov-assert (= kill want-kill) (format nil "cov-bit phase (~,1F,~,1F)" fx fy))
        (when (= want-kill 0) (cov-assert (= x #x0004) "cov-bit output mask"))))))

;;; 2. Per-quadrant sample mask and zero-coverage kill
(defun test-sample-mask ()
  (setup-params #xF #x3 #x0 #xC 4 0)
  (set-tex-u 0 #xA 0 0 0) ; samples 1 and 3 covered
  (set-tex-f 1 0.8 0.4 0.2 0.5)
  ;; q=0: #xA & #xF = #xA (alive)
  (cov-assert (= (run-cov-resolve 1 0 0 0 0.5 0.5) 0) "q0 alive")
  (cov-near (out-f 0 0) 0.8 1e-5 "q0 r")
  ;; q=1: #xA & #x3 = #x2 (alive)
  (cov-assert (= (run-cov-resolve 1 0 0 0 1.5 0.5) 0) "q1 alive")
  ;; q=2: #xA & #x0 = 0 (killed)
  (cov-assert (= (run-cov-resolve 1 0 0 0 0.5 1.5) 1) "q2 killed")
  ;; q=3: #xA & #xC = #x8 (alive)
  (cov-assert (= (run-cov-resolve 1 0 0 0 1.5 1.5) 0) "q3 alive")
  (cov-near (out-f 0 0) 0.8 1e-5 "q3 r"))

;;; 3. Alpha-to-coverage with and without 2x2 Bayer dither
(defun test-a2c ()
  ;; ns=4, a2c=1, dither=0, mod-rgb=1 -> flags = 1 | 8 = 9
  (setup-params #xF #xF #xF #xF 4 (logior 1 8))
  (set-tex-u 0 #xF 0 0 0)
  ;; alpha = 0.5 -> tv = 2.5 -> cnt = 2 -> am = #x3 -> pop=2 -> mf=0.5
  (set-tex-f 1 1.0 0.5 0.25 0.5)
  (cov-assert (= (run-cov-resolve 1 0 0 0 0.5 0.5) 0) "a2c 0.5 alive")
  (cov-near (out-f 0 0) 0.5 1e-5 "a2c 0.5 mod r")
  ;; alpha = 0.0 -> am = 0 -> killed
  (set-tex-f 1 1.0 0.5 0.25 0.0)
  (cov-assert (= (run-cov-resolve 1 0 0 0 0.5 0.5) 1) "a2c 0.0 killed")
  ;; alpha >= 1.0 -> full mask (#xF, pop=4, mf=1.0)
  (set-tex-f 1 0.6 0.4 0.2 1.5)
  (cov-assert (= (run-cov-resolve 1 0 0 0 0.5 0.5) 0) "a2c >=1.0 alive")
  (cov-near (out-f 0 0) 0.6 1e-5 "a2c >=1.0 full mask r")
  ;; dither=1: flags = 1 | 2 | 8 = 11, alpha = 0.2 -> a*4 = 0.8
  ;; q=0 (off=0.125): 0.925 -> cnt=0 -> killed; q=1 (off=0.625): 1.425 -> cnt=1 -> mf=0.25
  ;; q=2 (off=0.875): 1.675 -> cnt=1 -> mf=0.25; q=3 (off=0.375): 1.175 -> cnt=1 -> mf=0.25
  (setup-params #xF #xF #xF #xF 4 (logior 1 2 8))
  (set-tex-f 1 1.0 0.0 0.0 0.2)
  (cov-assert (= (run-cov-resolve 1 0 0 0 0.5 0.5) 1) "a2c dither q0 killed")
  (cov-assert (= (run-cov-resolve 1 0 0 0 1.5 0.5) 0) "a2c dither q1 alive")
  (cov-near (out-f 0 0) 0.25 1e-5 "a2c dither q1 mf=0.25")
  (cov-assert (= (run-cov-resolve 1 0 0 0 0.5 1.5) 0) "a2c dither q2 alive")
  (cov-near (out-f 0 0) 0.25 1e-5 "a2c dither q2 mf=0.25")
  (cov-assert (= (run-cov-resolve 1 0 0 0 1.5 1.5) 0) "a2c dither q3 alive")
  (cov-near (out-f 0 0) 0.25 1e-5 "a2c dither q3 mf=0.25")
  ;; alpha = 0.1 -> a*4 = 0.4: distinguishes q=2 (0.4+0.875=1.275 -> alive) from q=3 (0.4+0.375=0.775 -> killed)
  (set-tex-f 1 1.0 0.0 0.0 0.1)
  (cov-assert (= (run-cov-resolve 1 0 0 0 0.5 1.5) 0) "a2c dither q2(0.875) alive at a=0.1")
  (cov-near (out-f 0 0) 0.25 1e-5 "a2c dither q2(0.875) mf=0.25")
  (cov-assert (= (run-cov-resolve 1 0 0 0 1.5 1.5) 1) "a2c dither q3(0.375) killed at a=0.1"))

;;; 4. Linear & table modulation + alpha-to-one
(defun test-modulation ()
  ;; ns=4, mask=#x5 (pop=2), a2o=1, mod-rgb=1, mod-a=1 -> flags = 4|8|16 = 28
  (setup-params #xF #xF #xF #xF 4 (logior 4 8 16))
  (set-tex-u 0 #x5 0 0 0)
  (set-tex-f 1 0.8 0.4 0.2 0.1)
  (cov-assert (= (run-cov-resolve 1 0 0 0 0.5 0.5) 0) "lin mod alive")
  (cov-near (out-f 0 0) 0.4 1e-5 "lin mod r")
  (cov-near (out-f 0 1) 0.2 1e-5 "lin mod g")
  (cov-near (out-f 0 2) 0.1 1e-5 "lin mod b")
  (cov-near (out-f 0 3) 0.5 1e-5 "a2o=1 then mod-a=0.5")
  ;; alpha-only modulation (mod-a=1, mod-rgb=0, a2o=0 -> flags = 16)
  (setup-params #xF #xF #xF #xF 4 16)
  (set-tex-f 1 0.8 0.4 0.2 0.6)
  (cov-assert (= (run-cov-resolve 1 0 0 0 0.5 0.5) 0) "mod-a only alive")
  (cov-near (out-f 0 0) 0.8 1e-5 "mod-a only preserves r")
  (cov-near (out-f 0 1) 0.4 1e-5 "mod-a only preserves g")
  (cov-near (out-f 0 2) 0.2 1e-5 "mod-a only preserves b")
  (cov-near (out-f 0 3) 0.3 1e-5 "mod-a only modulates a")
  ;; table modulation: flags = 8 | 32 = 40; pop=2, ns=4 -> tidx = (2*16)/4 - 1 = 7
  (setup-params #xF #xF #xF #xF 4 (logior 8 32))
  (setf (aref *params* (+ 6 7)) (f32-bits 0.75))
  (cov-assert (= (run-cov-resolve 1 0 0 0 0.5 0.5) 0) "tab mod alive")
  (cov-near (out-f 0 0) 0.6 1e-5 "tab mod r = 0.8*0.75"))

;;; 5. Multi-target mixed float/uint/sint + coverage-to-color
(defun test-multi-rt ()
  ;; 4 targets: rt0=float(0), rt1=uint(1), rt2=sint(2), rt3=uint(1) (cov-to-col target)
  (let ((ct-kinds (logior 0 (ash 1 2) (ash 2 4) (ash 1 6))))
    (setup-params #xF #xF #xF #xF 4 8) ; mod-rgb
    (set-tex-u 0 #x7 0 0 0)            ; pop=3, mf=0.75
    (set-tex-f 1 0.8 0.4 0.0 0.5)
    (set-tex-u 2 #x12345678 #x9ABCDEF0 #x11112222 #x33334444)
    (set-tex-u 3 #xFFFFFFFE #x80000001 #x00000007 #xFFFFFFFF)
    (set-tex-u 4 #xDEADBEEF 0 0 0)
    (cov-assert (= (run-cov-resolve 4 ct-kinds 1 3 0.5 0.5) 0) "multi-rt alive")
    (cov-near (out-f 0 0) 0.6 1e-5 "rt0 float modulated r")
    (cov-assert (and (= (out-u 1 0) #x12345678) (= (out-u 1 1) #x9ABCDEF0)
                     (= (out-u 1 2) #x11112222) (= (out-u 1 3) #x33334444))
                "rt1 uint passthrough bit-exact")
    (cov-assert (and (= (out-u 2 0) #xFFFFFFFE) (= (out-u 2 1) #x80000001)
                     (= (out-u 2 2) #x00000007) (= (out-u 2 3) #xFFFFFFFF))
                "rt2 sint passthrough bit-exact")
    (cov-assert (and (= (out-u 3 0) #x7) (= (out-u 3 1) 0) (= (out-u 3 2) 0) (= (out-u 3 3) 0))
                "rt3 cov-to-col mask")))

(test-cov-bit)
(test-sample-mask)
(test-a2c)
(test-modulation)
(test-multi-rt)
(format t "present_covshade: all checks passed (~D checks)~%" *cov-checks*)
