;;;; sys.lisp - TMS99000 system-mode tests: TIM99610 mapper, User privilege trap & fault-precise MOV.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isa.tms9900)

(defvar *fails* 0)

(defun chk (name got want)
  (unless (equal got want)
    (format t "FAIL ~A: got ~S, want ~S~%" name got want)
    (incf *fails*)))

(defun load-phys (pa bytes)
  (loop for b in bytes for i from 0 do (tms9900-phys-write8 (+ pa i) b)))

(defun run-tests ()
  (let ((cpu (make-tms9900)))
    ;; Reset vector #x0000 -> WP=#x0200, PC=#x0100; Level-2 trap vector #x0008 -> WP=#x0300, PC=#x0400
    ;; Level-3 vector (TMS9995 Decrementer) #x000C -> WP=#x0380, PC=#x0480
    (tms9900-write16 #x0000 #x0200) (tms9900-write16 #x0002 #x0100)
    (tms9900-write16 #x0008 #x0300) (tms9900-write16 #x000A #x0400)
    (tms9900-write16 #x000C #x0380) (tms9900-write16 #x000E #x0480)
    (tms99000-reset-sys cpu)
    ;; Map File 0 (Sup): page 0 -> frame 0, page 1 (#x1000) -> frame 4 (#x4000), page 2 -> invalid
    ;; Map File 1 (User): page 0 -> frame 5 (#x5000, distinct from Sup page 0!)
    (tms9900-map-set cpu 0 0 0 0 1)
    (tms9900-map-set cpu 0 1 4 0 1)
    (tms9900-map-set cpu 0 2 0 0 0)
    (tms9900-map-set cpu 1 0 5 0 1)
    (tms9900-map-enable cpu 1)

    ;; 1. Translated MOV @#x1010, @#x1012 (PA #x4010 -> PA #x4012)
    (tms9900-phys-write8 #x4010 #xBE) (tms9900-phys-write8 #x4011 #xEF)
    (tms9900-phys-write8 #x4012 #x00) (tms9900-phys-write8 #x4013 #x00)
    (load-phys #x0100 (tms9900-assemble '((mov (:sym #x1010) (:sym #x1012))) #x0100))
    (tms99000-step-sys cpu)
    (chk "map-mov-hi" (tms9900-phys-read8 #x4012) #xBE)
    (chk "map-mov-lo" (tms9900-phys-read8 #x4013) #xEF)

    ;; 2. Fault-precise MOV from invalid page @#x2000 to valid @#x1014:
    ;;    Must deliver Level-2 trap (#x0400) AND leave @#x1014 untouched AND NOT set irq-mask bit 2!
    (tms9900-phys-write8 #x4014 #x5A) (tms9900-phys-write8 #x4015 #xA5)
    (load-phys #x0110 (tms9900-assemble '((mov (:sym #x2000) (:sym #x1014))) #x0110))
    (setf (tms9900-pc cpu) #x0110)
    (tms99000-step-sys cpu)
    (chk "map-fault-pc" (tms9900-pc cpu) #x0400)
    (chk "map-fault-cause" (tms9900-trap-cause cpu) +trap-map+)
    (chk "map-fault-no-irq2-latch" (logand (tms9900-irq-mask cpu) (ash 1 2)) 0)
    (chk "map-fault-dst-hi-intact" (tms9900-phys-read8 #x4014) #x5A)
    (chk "map-fault-dst-lo-intact" (tms9900-phys-read8 #x4015) #xA5)

    ;; 3. XOR through TIM99610 mapper (translated read, and fault-precise on invalid page)
    (tms9900-phys-write8 #x0200 #xFF) (tms9900-phys-write8 #x0201 #x00) ; R0 = #xFF00
    (load-phys #x0118 (tms9900-assemble '((xor (:sym #x1010) 0)) #x0118)) ; #xBEEF ^ #xFF00 = #x41EF
    (setf (tms9900-wp cpu) #x0200 (tms9900-pc cpu) #x0118 (tms9900-st cpu) 0)
    (tms99000-step-sys cpu)
    (chk "map-xor-r0" (logior (ash (tms9900-phys-read8 #x0200) 8) (tms9900-phys-read8 #x0201)) #x41EF)
    ;; Faulting XOR from invalid @#x2000 must leave R0 intact
    (load-phys #x0120 (tms9900-assemble '((xor (:sym #x2000) 0)) #x0120))
    (setf (tms9900-pc cpu) #x0120)
    (tms99000-step-sys cpu)
    (chk "map-xor-fault-pc" (tms9900-pc cpu) #x0400)
    (chk "map-xor-r0-intact" (logior (ash (tms9900-phys-read8 #x0200) 8) (tms9900-phys-read8 #x0201)) #x41EF)

    ;; 4. User-mode (ST.P=1, ST.M=1) privileged LIMI trap -> saves R13/R14/R15 under Sup Map File 0
    ;;    with original user ST (ST.P|ST.M|IM=15) in R15, and RTWP returns cleanly without double trap!
    (load-phys #x5120 (tms9900-assemble '((limi 0)) #x0120)) ; User Map File 1 page 0 -> PA #x5000
    (load-phys #x0400 (tms9900-assemble '((rtwp)) #x0400))
    (setf (tms9900-wp cpu) #x0200
          (tms9900-pc cpu) #x0120
          (tms9900-st cpu) (logior +st-p+ +st-m+ #x0F))
    (tms99000-step-sys cpu)
    (chk "priv-limi-pc" (tms9900-pc cpu) #x0400)
    (chk "priv-limi-cause" (tms9900-trap-cause cpu) +trap-priv+)
    (chk "priv-limi-sup" (logand (tms9900-st cpu) +st-p+) 0)
    ;; R15 in Supervisor workspace #x0300 (#x031E) must hold saved user ST (not written to #x531E!)
    (chk "priv-r15-saved-st"
         (logior (ash (tms9900-phys-read8 #x031E) 8) (tms9900-phys-read8 #x031F))
         (logior +st-p+ +st-m+ #x0F))
    ;; RTWP restores user mode and must NOT trigger a second spurious Level-2 trap
    (tms99000-step-sys cpu)
    (chk "rtwp-back-pc" (tms9900-pc cpu) #x0120)
    (chk "rtwp-no-double-trap" (tms9900-irq-mask cpu) 0)

    ;; 5. X (execute indirect) to unmapped page faults cleanly without executing garbage
    (load-phys #x0130 (tms9900-assemble '((x (:sym #x2000))) #x0130))
    (setf (tms9900-wp cpu) #x0200 (tms9900-pc cpu) #x0130 (tms9900-st cpu) 0)
    (tms99000-step-sys cpu)
    (chk "x-fault-pc" (tms9900-pc cpu) #x0400)
    (chk "x-fault-cause" (tms9900-trap-cause cpu) +trap-map+)

    ;; 6. TMS9995 compile-time model Decrementer timer -> Level-3 IRQ (#x0480)
    (tms9995-reset-sys cpu)
    (setf (tms9900-st cpu) #x0F) ; enable levels 0..15
    (load-phys #x0100 (tms9900-assemble '((li 0 0) (li 0 0)) #x0100))
    (tms9900-set-decrementer cpu 1 1)
    (tms9995-step-sys cpu)
    (chk "tms9995-dec-irq3" (tms9900-pc cpu) #x0480))
  (format t "tms9900_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "tms9900_sys failed")))

(run-tests)
