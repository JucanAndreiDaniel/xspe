;;;; sem24.lisp - CDC 3300 (3000 lower series, :word24) 24-bit instruction semantics ([C3200RM]/[C3300RM]).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shares src/isa/cdc48's one's-complement adders (oc-add, oc-sub), f/b/m instruction word,
;;;; fault indicators and equipment hooks on 24-bit words (one 24-bit instruction per word,
;;;; 15-bit logical P, 16x2K Page Index File relocation to 262,144 words).

(in-package :isa.cdc48)

;;; ---- helpers ----------------------------------------------------------------------

(defmacro with-k24 ((kk) &body body)
  `(with-m24 (,kk)
     (when (> ,kk 127) (fault +fault-shift+))
     ,@body))

(defmacro sra24 (v k)
  `(if (>= ,k 23) (if (neg24-p ,v) (ones 24) 0) (wrap 24 (ash (sext 24 ,v) (- ,k)))))

(defmacro add-a24 (x)
  (let ((v (gensym "X")) (s (gensym "S")))
    `(let* ((,v (wrap 24 ,x)) (,s (oc-add 24 (ar24) ,v)))
       (when (add24-overflow-p (ar24) ,v ,s) (fault +fault-overflow+))
       (set-ar24 ,s))))

(defmacro sub-a24 (x) `(add-a24 (logxor (wrap 24 ,x) (ones 24))))

(defmacro cond24-holds (v j)
  `(let ((c (logand ,j 3)))
     (cond ((= c 0) (zero24-p ,v))
           ((= c 1) (not (zero24-p ,v)))
           ((= c 2) (not (neg24-p ,v)))
           (t (neg24-p ,v)))))

(defmacro key24-set (j)
  `(or (= (logand ,j 3) 0) (= (bit-at (cdc48-keys cpu) (- (logand ,j 3) 1)) 1)))

(defmacro oc24-equal (x y)
  `(or (= (wrap 24 ,x) (wrap 24 ,y)) (and (zero24-p ,x) (zero24-p ,y))))

;;; ---- control, jumps and stops -----------------------------------------------------

(defc48-24 hlt
  (setf (cdc48-stop cpu) +stop-fault+)
  (branch-to (insn-pc)))

(defc48-24 ujp
  (with-m24 (mm) (jump24 mm)))

(defc48-24 rtj
  (with-m24 (mm) (return-jump24 mm)))

(defc48-24 azj
  (when (cond24-holds (ar24) b)
    (if (>= b 4) (return-jump24 m) (jump24 m))))

(defc48-24 qzj
  (when (cond24-holds (qr24) b)
    (if (>= b 4) (return-jump24 m) (jump24 m))))

(defc48-24 ise
  (let ((ix (logand b 3)))
    (let ((x (if (= ix 0) 0 (br ix))))
      (if (= x m)
          (progn (when (/= ix 0) (set-br ix 0)) (skip24))
          (when (/= ix 0) (set-br ix (+ x 1)))))))

(defc48-24 ijp
  (let ((ix (logand b 3)))
    (when (and (/= ix 0) (/= (br ix) 0))
      (set-br ix (- (br ix) 1))
      (jump24 m))))

(defc48-24 slj
  (when (key24-set b)
    (if (>= b 4) (return-jump24 m) (jump24 m))))

;;; ---- shifting (24-bit A, 24-bit Q, 48-bit AQ) -------------------------------------

(defc48-24 ars (with-k24 (kk) (set-ar24 (sra24 (ar24) kk))))
(defc48-24 qrs (with-k24 (kk) (set-qr24 (sra24 (qr24) kk))))
(defc48-24 lrs
  (with-k24 (kk)
    (let* ((aq (logior (ash (the (unsigned-byte 64) (ar24)) 24) (qr24)))
           (r (if (>= kk 47)
                  (if (neg24-p (ar24)) (ones 48) 0)
                  (wrap 48 (ash (sext 48 aq) (- kk))))))
      (declare (type (unsigned-byte 64) aq r))
      (set-ar24 (ldb (byte 24 24) r))
      (set-qr24 (ldb (byte 24 0) r)))))

(defc48-24 als (with-k24 (kk) (set-ar24 (rot 24 (ar24) kk))))
(defc48-24 qls (with-k24 (kk) (set-qr24 (rot 24 (qr24) kk))))
(defc48-24 lls
  (with-k24 (kk)
    (let* ((aq (logior (ash (the (unsigned-byte 64) (ar24)) 24) (qr24)))
           (r (rot 48 aq kk)))
      (declare (type (unsigned-byte 64) aq r))
      (set-ar24 (ldb (byte 24 24) r))
      (set-qr24 (ldb (byte 24 0) r)))))

;;; ---- immediate / enter / increase -------------------------------------------------

(defc48-24 ena (with-m24 (yy) (set-ar24 (sx24 yy))))
(defc48-24 enq (with-m24 (yy) (set-qr24 (sx24 yy))))
(defc48-24 ina (with-m24 (yy) (add-a24 (sx24 yy))))
(defc48-24 inq
  (with-m24 (yy)
    (let* ((x (sx24 yy)) (s (oc-add 24 (qr24) x)))
      (when (add24-overflow-p (qr24) x s) (fault +fault-overflow+))
      (set-qr24 s))))
(defc48-24 eni
  (let ((ix (logand b 3)))
    (when (/= ix 0) (set-br ix m))))
(defc48-24 ini
  (let ((ix (logand b 3)))
    (when (/= ix 0) (set-br ix (oc-add 15 (br ix) m)))))

;;; ---- data transmission (24-bit) ---------------------------------------------------

(defc48-24 lda (with-m24 (mm) (set-ar24 (word24 mm))))
(defc48-24 ldq (with-m24 (mm) (set-qr24 (word24 mm))))
(defc48-24 lac (with-m24 (mm) (set-ar24 (logxor (word24 mm) (ones 24)))))
(defc48-24 lqc (with-m24 (mm) (set-qr24 (logxor (word24 mm) (ones 24)))))
(defc48-24 sta (with-m24 (mm) (set-word24 mm (ar24))))
(defc48-24 stq (with-m24 (mm) (set-word24 mm (qr24))))
(defc48-24 ldi
  (let ((ix (logand b 3)))
    (when (/= ix 0)
      (set-br ix (ldb (byte 15 0) (word24 m))))))
(defc48-24 sti
  (let ((ix (logand b 3)))
    (set-word24 m (logior (logand (word24 m) (lognot #o77777))
                          (if (/= ix 0) (br ix) 0)))))
(defc48-24 sa
  (with-m24 (mm)
    (set-word24 mm (logior (logand (word24 mm) (lognot #o77777)) (wrap 15 (ar24))))))
(defc48-24 sca
  (let ((ix (logand b 3)) (v (ar24)) (n 0))
    (declare (type (unsigned-byte 32) ix v n))
    (loop
      (when (or (>= n m) (/= (bit-at v 22) (bit-at v 23))) (return))
      (setq v (rot 24 v 1) n (+ n 1)))
    (set-ar24 v)
    (when (/= ix 0) (set-br ix n))))

;;; ---- fixed-point 24-bit one's-complement arithmetic & replace ---------------------

(defc48-24 add (with-m24 (mm) (add-a24 (word24 mm))))
(defc48-24 sub (with-m24 (mm) (sub-a24 (word24 mm))))
(defc48-24 adm (with-m24 (mm) (add-a24 (word24 mm)) (set-word24 mm (ar24))))
(defc48-24 sbm
  (with-m24 (mm)
    (let* ((w (word24 mm)) (s (oc-sub 24 w (ar24))))
      (when (add24-overflow-p w (logxor (ar24) (ones 24)) s) (fault +fault-overflow+))
      (set-ar24 s)
      (set-word24 mm s))))
(defc48-24 ao (with-m24 (mm) (set-ar24 (oc-add 24 (word24 mm) 1)) (set-word24 mm (ar24))))
(defc48-24 so (with-m24 (mm) (set-ar24 (oc-sub 24 (word24 mm) 1)) (set-word24 mm (ar24))))

(defc48-24 mui
  (with-m24 (mm)
    (let* ((x (word24 mm))
           (neg (logxor (bit-at x 23) (bit-at (ar24) 23)))
           (p (* (the (unsigned-byte 64) (mag24 (ar24))) (mag24 x)))
           (r (if (= neg 1) (logxor p (ones 48)) p)))
      (declare (type (unsigned-byte 64) p r))
      (set-qr24 (ldb (byte 24 24) r))
      (set-ar24 (ldb (byte 24 0) r)))))

(defc48-24 dvi
  (with-m24 (mm)
    (let* ((x (word24 mm))
           (d (logior (ash (the (unsigned-byte 64) (qr24)) 24) (ar24)))
           (dneg (bit-at (qr24) 23))
           (dm (if (= dneg 1) (logxor d (ones 48)) d))
           (xm (mag24 x)))
      (declare (type (unsigned-byte 64) d dm))
      (if (or (= xm 0) (>= (floor dm xm) (ash 1 23)))
          (fault +fault-divide+)
          (let* ((qt (floor dm xm))
                 (rm (- dm (* qt xm)))
                 (qneg (logxor dneg (bit-at x 23))))
            (declare (type (unsigned-byte 64) qt rm))
            (set-ar24 (if (= qneg 1) (logxor (wrap 24 qt) (ones 24)) qt))
            (set-qr24 (if (= dneg 1) (logxor (wrap 24 rm) (ones 24)) rm)))))))

;;; ---- logical (24-bit) -------------------------------------------------------------

(defc48-24 ldl (with-m24 (mm) (set-ar24 (logand (qr24) (word24 mm)))))
(defc48-24 stl (with-m24 (mm) (set-word24 mm (logand (qr24) (ar24)))))
(defc48-24 sst (with-m24 (mm) (set-ar24 (logior (ar24) (word24 mm)))))
(defc48-24 scl (with-m24 (mm) (set-ar24 (logand (ar24) (logxor (word24 mm) (ones 24))))))
(defc48-24 scm (with-m24 (mm) (set-ar24 (logxor (ar24) (word24 mm)))))
(defc48-24 ssu (with-m24 (mm) (set-ar24 (logior (logand (ar24) (logxor (qr24) (ones 24)))
                                                (logand (word24 mm) (qr24))))))
(defc48-24 adl (with-m24 (mm) (add-a24 (logand (qr24) (word24 mm)))))

;;; ---- storage test, search & 6-bit character instructions --------------------------

(defc48-24 ssk (with-m24 (mm) (when (neg24-p (word24 mm)) (skip24))))
(defc48-24 ssh
  (with-m24 (mm)
    (let ((w (word24 mm)))
      (set-word24 mm (rot 24 w 1))
      (when (neg24-p w) (skip24)))))

(defc48-24 eqs
  (let ((ix (logand b 3)) (found nil))
    (when (/= ix 0)
      (loop
        (when (= (br ix) 0) (return))
        (set-br ix (- (br ix) 1))
        (when (oc24-equal (word24 (+ m (br ix))) (ar24))
          (setq found t)
          (return))))
    (when found (skip24))))

;; 6-bit character load/store: 4 characters per 24-bit word (char 0 = bits 23..18 .. char 3 = bits 5..0)
(defc48-24 lch
  (let* ((k (logand b 3))
         (sh (* 6 (- 3 k)))
         (w (word24 m)))
    (declare (type (unsigned-byte 32) k sh w))
    (set-ar24 (logand (ash w (- sh)) 63))))

(defc48-24 sch
  (let* ((k (logand b 3))
         (sh (* 6 (- 3 k)))
         (w (word24 m))
         (mask (ash 63 sh))
         (ch (logand (ar24) 63)))
    (declare (type (unsigned-byte 32) k sh w mask ch))
    (set-word24 m (logior (logand w (lognot mask)) (ash ch sh)))))

;;; ---- I/O transfers, external/executive functions & stops --------------------------

(defc48-24 inp
  (let ((ix (logand b 3)))
    (if (/= (cdc48-sys-mode cpu) 0)
        (if (= (cdc48-mon cpu) 0)
            (cdc48-raise-irq cpu +irq-protect+)
            (cdc48-sys-chan-start cpu 0 +ch-in+ (cdc48-translate24 cpu m 0) (if (= ix 0) 0 (br ix))))
        (when (= (cdc48-transfer cpu 8 m (if (= ix 0) 0 (br ix))) 0)
          (done)))))

(defc48-24 out
  (let ((ix (logand b 3)))
    (if (/= (cdc48-sys-mode cpu) 0)
        (if (= (cdc48-mon cpu) 0)
            (cdc48-raise-irq cpu +irq-protect+)
            (cdc48-sys-chan-start cpu 0 +ch-out+ (cdc48-translate24 cpu m 0) (if (= ix 0) 0 (br ix))))
        (when (= (cdc48-transfer cpu 9 m (if (= ix 0) 0 (br ix))) 0)
          (done)))))

(defc48-24 exf
  (let ((bb b) (mx m))
    (if (/= (cdc48-sys-mode cpu) 0)
        (let ((hit (cdc48-sys-exf cpu bb mx 1)))
          (when (and (= bb 7) (/= hit 0)) (skip24)))
        (cond ((= bb 0)
               (if (= mx #o70)
                   (setf (cdc48-fault cpu) 0)
                   (cdc48-exf-select cpu mx)))
              ((= bb 7)
               (let ((hit (cond ((and (>= mx #o110) (<= mx #o141) (= (logand mx 6) 0))
                                 (let* ((x (ldb (byte 3 3) mx))
                                        (f (cond ((= x 1) +fault-divide+) ((= x 2) +fault-shift+)
                                                 ((= x 3) +fault-overflow+) (t +fault-exponent+)))
                                        (set (/= (logand (cdc48-fault cpu) f) 0)))
                                   (if (= (logand mx 1) 0) set (not set))))
                                ((and (< mx #o100) (>= (ldb (byte 3 3) mx) 1) (<= (ldb (byte 3 3) mx) 6) (<= (logand mx 7) 1))
                                 (let ((act (= (cdc48-channel-active cpu (ldb (byte 3 3) mx)) 1)))
                                   (if (= (logand mx 1) 0) act (not act))))
                                (t (= (cdc48-exf-sense cpu mx) 1)))))
                 (when hit (skip24))))
              (t (when (= (cdc48-transfer cpu bb mx 0) 0) (done)))))))

(defc48-24 sls
  (if (>= b 4) (return-jump24 m) (jump24 m))
  (when (or (= (logand b 3) 0) (= (bit-at (cdc48-keys cpu) (+ 2 (logand b 3))) 1))
    (setf (cdc48-stop cpu) +stop-sls+)))

(defc48-24 hlt77
  (setf (cdc48-stop cpu) +stop-fault+)
  (branch-to (insn-pc)))
