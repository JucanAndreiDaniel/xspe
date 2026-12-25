;;;; mem.lisp - AVR register transfer, SRAM, I/O, stack, flash and XMEGA RMW instructions.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [AVRISAM] chapter 5: MOV, MOVW, LDI, IN, OUT, PUSH, POP, LDS/STS (32-bit
;;;; and 16-bit AVRrc), LD/ST/LDD/STD (X/Y/Z indirect, displacement, post-inc,
;;;; pre-dec), LPM/ELPM, SPM/SPM Z+, and XMEGA atomic RMW (XCH, LAS, LAC, LAT).

(in-package :isa.avr)

;;; ---- 24-bit pointer helpers (XMEGA uses RAMPX/Y/Z/D; classic AVR 16-bit) --

(defun avr-x-read (cpu)
  (declare (type avr cpu))
  (with-isa (avr)
    (feature-case
      (:rmw (logior (ash (avr-rampx cpu) 16) (avr-pair-read cpu 26)))
      (t (avr-pair-read cpu 26)))))

(defun avr-x-write (cpu addr)
  (declare (type avr cpu) (type (unsigned-byte 32) addr))
  (avr-pair-write cpu 26 (wrap 16 addr))
  (with-isa (avr)
    (feature-case
      (:rmw (setf (avr-rampx cpu) (bit-field addr 16 8)))
      (t nil)))
  nil)

(defun avr-y-read (cpu)
  (declare (type avr cpu))
  (with-isa (avr)
    (feature-case
      (:rmw (logior (ash (avr-rampy cpu) 16) (avr-pair-read cpu 28)))
      (t (avr-pair-read cpu 28)))))

(defun avr-y-write (cpu addr)
  (declare (type avr cpu) (type (unsigned-byte 32) addr))
  (avr-pair-write cpu 28 (wrap 16 addr))
  (with-isa (avr)
    (feature-case
      (:rmw (setf (avr-rampy cpu) (bit-field addr 16 8)))
      (t nil)))
  nil)

(defun avr-z-read (cpu)
  (declare (type avr cpu))
  (with-isa (avr)
    (feature-case
      (:rmw (logior (ash (avr-rampz cpu) 16) (avr-pair-read cpu 30)))
      (t (avr-pair-read cpu 30)))))

(defun avr-z-write (cpu addr)
  (declare (type avr cpu) (type (unsigned-byte 32) addr))
  (avr-pair-write cpu 30 (wrap 16 addr))
  (with-isa (avr)
    (feature-case
      (:rmw (setf (avr-rampz cpu) (bit-field addr 16 8)))
      (t nil)))
  nil)

(defun avr-rampz-z-read (cpu)
  "24-bit flash byte address RAMPZ:Z for ELPM and SPM Z+."
  (declare (type avr cpu))
  (logior (ash (avr-rampz cpu) 16) (avr-pair-read cpu 30)))

(defun avr-rampz-z-write (cpu addr)
  "Write 24-bit address back to RAMPZ:Z."
  (declare (type avr cpu) (type (unsigned-byte 32) addr))
  (avr-pair-write cpu 30 (wrap 16 addr))
  (setf (avr-rampz cpu) (bit-field addr 16 8))
  nil)

;;; ---- register moves, immediate load, I/O and stack ------------------------

(defavr mov (:asm "mov" rd (rr r1 r0)) (:doc "Copy Register")
  (set-reg gpr rd (reg gpr (avr-rr))))

(defavr movw (:asm "movw" (reven rd4) (reven rr4)) (:doc "Copy Register Word")
  (let ((d (ash rd4 1)) (s (ash rr4 1)))
    (set-reg gpr d (reg gpr s))
    (set-reg gpr (+ d 1) (reg gpr (+ s 1)))))

(defavr ldi (:asm "ldi" (rhi rd4) (k8 k1 k0)) (:doc "Load Immediate")
  (set-reg gpr (avr-rd4) (avr-k8)))

(defavr in (:asm "in" rd (io6 p1 p0)) (:doc "Load an I/O Location to Register")
  (set-reg gpr rd (avr-io-read cpu (avr-io6))))

(defavr out (:asm "out" (io6 p1 p0) rr) (:doc "Store Register to I/O Location")
  (avr-io-write cpu (avr-io6) (reg gpr rr)))

(defavr push (:asm "push" rr) (:doc "Push Register on Stack")
  (avr-push8 cpu (reg gpr rr)))

(defavr pop (:asm "pop" rr) (:doc "Pop Register from Stack")
  (set-reg gpr rr (avr-pop8 cpu)))

;;; ---- direct data load/store (32-bit standard and 16-bit AVRrc) ------------

(defavr lds (:asm "lds" rd (w16)) (:doc "Load Direct from Data Space")
  (let* ((k (avr-next-word cpu))
         (addr (feature-case (:rmw (logior (ash (avr-rampd cpu) 16) k)) (t k))))
    (set-reg gpr rd (avr-data-read cpu addr))))

(defavr sts (:asm "sts" (w16) rd) (:doc "Store Direct to Data Space")
  (let* ((k (avr-next-word cpu))
         (addr (feature-case (:rmw (logior (ash (avr-rampd cpu) 16) k)) (t k))))
    (avr-data-write cpu addr (reg gpr rd))))

(defavr lds16 (:asm "lds16" (rhi rd4) (tiny7 k1 k0)) (:doc "Load Direct from Data Space (16-bit AVRrc)")
  (set-reg gpr (avr-rd4) (avr-data-read cpu (avr-tiny-addr))))

(defavr sts16 (:asm "sts16" (tiny7 k1 k0) (rhi rd4)) (:doc "Store Direct to Data Space (16-bit AVRrc)")
  (avr-data-write cpu (avr-tiny-addr) (reg gpr (avr-rd4))))

;;; ---- indirect data loads (X, Y, Z with displacement, post-inc, pre-dec) ---

(defavr ldd (:asm "ldd" rd yz (q6 q2 q1 q0)) (:doc "Load Indirect with Displacement (Y+q / Z+q)")
  (let* ((base (if (/= yz 0) (avr-y-read cpu) (avr-z-read cpu)))
         (addr (wrap 24 (+ base (avr-q6)))))
    (set-reg gpr rd (avr-data-read cpu addr))))

(defavr ld-x (:asm "ld-x" rd) (:doc "Load Indirect using X")
  (set-reg gpr rd (avr-data-read cpu (avr-x-read cpu))))

(defavr ld-x+ (:asm "ld-x+" rd) (:doc "Load Indirect using X and Post-Increment")
  (let ((a (avr-x-read cpu)))
    (set-reg gpr rd (avr-data-read cpu a))
    (avr-x-write cpu (wrap 24 (+ a 1)))))

(defavr ld--x (:asm "ld--x" rd) (:doc "Load Indirect using X and Pre-Decrement")
  (let ((a (wrap 24 (- (avr-x-read cpu) 1))))
    (avr-x-write cpu a)
    (set-reg gpr rd (avr-data-read cpu a))))

(defavr ld-y+ (:asm "ld-y+" rd) (:doc "Load Indirect using Y and Post-Increment")
  (let ((a (avr-y-read cpu)))
    (set-reg gpr rd (avr-data-read cpu a))
    (avr-y-write cpu (wrap 24 (+ a 1)))))

(defavr ld--y (:asm "ld--y" rd) (:doc "Load Indirect using Y and Pre-Decrement")
  (let ((a (wrap 24 (- (avr-y-read cpu) 1))))
    (avr-y-write cpu a)
    (set-reg gpr rd (avr-data-read cpu a))))

(defavr ld-z+ (:asm "ld-z+" rd) (:doc "Load Indirect using Z and Post-Increment")
  (let ((a (avr-z-read cpu)))
    (set-reg gpr rd (avr-data-read cpu a))
    (avr-z-write cpu (wrap 24 (+ a 1)))))

(defavr ld--z (:asm "ld--z" rd) (:doc "Load Indirect using Z and Pre-Decrement")
  (let ((a (wrap 24 (- (avr-z-read cpu) 1))))
    (avr-z-write cpu a)
    (set-reg gpr rd (avr-data-read cpu a))))

(defavr ld-yz (:asm "ld-yz" rd yz) (:doc "Load Indirect using Y or Z (AVRrc q=0)")
  (let ((a (if (/= yz 0) (avr-y-read cpu) (avr-z-read cpu))))
    (set-reg gpr rd (avr-data-read cpu a))))

;;; ---- indirect data stores (X, Y, Z with displacement, post-inc, pre-dec) --

(defavr std (:asm "std" yz (q6 q2 q1 q0) rr) (:doc "Store Indirect with Displacement (Y+q / Z+q)")
  (let* ((base (if (/= yz 0) (avr-y-read cpu) (avr-z-read cpu)))
         (addr (wrap 24 (+ base (avr-q6)))))
    (avr-data-write cpu addr (reg gpr rr))))

(defavr st-x (:asm "st-x" rr) (:doc "Store Indirect using X")
  (avr-data-write cpu (avr-x-read cpu) (reg gpr rr)))

(defavr st-x+ (:asm "st-x+" rr) (:doc "Store Indirect using X and Post-Increment")
  (let ((a (avr-x-read cpu)))
    (avr-data-write cpu a (reg gpr rr))
    (avr-x-write cpu (wrap 24 (+ a 1)))))

(defavr st--x (:asm "st--x" rr) (:doc "Store Indirect using X and Pre-Decrement")
  (let ((a (wrap 24 (- (avr-x-read cpu) 1))))
    (avr-x-write cpu a)
    (avr-data-write cpu a (reg gpr rr))))

(defavr st-y+ (:asm "st-y+" rr) (:doc "Store Indirect using Y and Post-Increment")
  (let ((a (avr-y-read cpu)))
    (avr-data-write cpu a (reg gpr rr))
    (avr-y-write cpu (wrap 24 (+ a 1)))))

(defavr st--y (:asm "st--y" rr) (:doc "Store Indirect using Y and Pre-Decrement")
  (let ((a (wrap 24 (- (avr-y-read cpu) 1))))
    (avr-y-write cpu a)
    (avr-data-write cpu a (reg gpr rr))))

(defavr st-z+ (:asm "st-z+" rr) (:doc "Store Indirect using Z and Post-Increment")
  (let ((a (avr-z-read cpu)))
    (avr-data-write cpu a (reg gpr rr))
    (avr-z-write cpu (wrap 24 (+ a 1)))))

(defavr st--z (:asm "st--z" rr) (:doc "Store Indirect using Z and Pre-Decrement")
  (let ((a (wrap 24 (- (avr-z-read cpu) 1))))
    (avr-z-write cpu a)
    (avr-data-write cpu a (reg gpr rr))))

(defavr st-yz (:asm "st-yz" yz rr) (:doc "Store Indirect using Y or Z (AVRrc q=0)")
  (let ((a (if (/= yz 0) (avr-y-read cpu) (avr-z-read cpu))))
    (avr-data-write cpu a (reg gpr rr))))

;;; ---- program memory load and store (LPM, ELPM, SPM) -----------------------

(defavr lpm (:asm "lpm") (:doc "Load Program Memory (implicit r0, Z)")
  (set-reg gpr 0 (avr-flash-read8 (avr-pair-read cpu 30))))

(defavr lpm-z (:asm "lpm-z" rd inc) (:doc "Load Program Memory (Rd, Z / Z+)")
  (let ((z (avr-pair-read cpu 30)))
    (set-reg gpr rd (avr-flash-read8 z))
    (when (/= inc 0)
      (avr-pair-write cpu 30 (wrap 16 (+ z 1))))))

(defavr elpm (:asm "elpm") (:doc "Extended Load Program Memory (implicit r0, RAMPZ:Z)")
  (set-reg gpr 0 (avr-flash-read8 (avr-rampz-z-read cpu))))

(defavr elpm-z (:asm "elpm-z" rd inc) (:doc "Extended Load Program Memory (Rd, RAMPZ:Z / Z+)")
  (let ((addr (avr-rampz-z-read cpu)))
    (set-reg gpr rd (avr-flash-read8 addr))
    (when (/= inc 0)
      (avr-rampz-z-write cpu (wrap 24 (+ addr 1))))))

(defavr spm (:asm "spm") (:doc "Store Program Memory")
  (avr-do-spm cpu))

(defavr spm-z+ (:asm "spm-z+") (:doc "Store Program Memory and Post-Increment Z by 2")
  (avr-do-spm cpu)
  (avr-rampz-z-write cpu (wrap 24 (+ (avr-rampz-z-read cpu) 2))))

;;; ---- XMEGA atomic read-modify-write (XCH, LAS, LAC, LAT) ------------------

(defavr xch (:asm "xch" rr) (:doc "Exchange")
  (let* ((a (avr-z-read cpu))
         (old (avr-data-read cpu a)))
    (avr-data-write cpu a (reg gpr rr))
    (set-reg gpr rr old)))

(defavr las (:asm "las" rr) (:doc "Load and Set")
  (let* ((a (avr-z-read cpu))
         (old (avr-data-read cpu a)))
    (avr-data-write cpu a (wrap 8 (logior old (reg gpr rr))))
    (set-reg gpr rr old)))

(defavr lac (:asm "lac" rr) (:doc "Load and Clear")
  (let* ((a (avr-z-read cpu))
         (old (avr-data-read cpu a)))
    (avr-data-write cpu a (wrap 8 (logandc2 old (reg gpr rr))))
    (set-reg gpr rr old)))

(defavr lat (:asm "lat" rr) (:doc "Load and Toggle")
  (let* ((a (avr-z-read cpu))
         (old (avr-data-read cpu a)))
    (avr-data-write cpu a (wrap 8 (logxor old (reg gpr rr))))
    (set-reg gpr rr old)))
