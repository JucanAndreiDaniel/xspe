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
    (tms9900-write16 #x0000 #x0200) (tms9900-write16 #x0002 #x0100)
    (tms9900-write16 #x0008 #x0300) (tms9900-write16 #x000A #x0400)
    (tms9900-reset-sys cpu +var-99000+)
    ;; Map File 0: page 0 -> frame 0 (valid, RW), page 1 (#x1000) -> frame 4 (#x4000, valid, RW),
    ;;             page 2 (#x2000) -> invalid (valid=0)
    (tms9900-map-set cpu 0 0 0 0 1)
    (tms9900-map-set cpu 0 1 4 0 1)
    (tms9900-map-set cpu 0 2 0 0 0)
    (tms9900-map-enable cpu 1)

    ;; 1. Translated MOV @#x1010, @#x1012 (PA #x4010 -> PA #x4012)
    (tms9900-phys-write8 #x4010 #xBE) (tms9900-phys-write8 #x4011 #xEF)
    (tms9900-phys-write8 #x4012 #x00) (tms9900-phys-write8 #x4013 #x00)
    (load-phys #x0100 (tms9900-assemble '((mov (:sym #x1010) (:sym #x1012))) #x0100))
    (tms9900-step-sys cpu)
    (chk "map-mov-hi" (tms9900-phys-read8 #x4012) #xBE)
    (chk "map-mov-lo" (tms9900-phys-read8 #x4013) #xEF)

    ;; 2. Fault-precise MOV from invalid page @#x2000 to valid @#x1014:
    ;;    Must deliver Level-2 trap (#x0400) AND leave @#x1014 (PA #x4014) untouched!
    (tms9900-phys-write8 #x4014 #x5A) (tms9900-phys-write8 #x4015 #xA5)
    (load-phys #x0110 (tms9900-assemble '((mov (:sym #x2000) (:sym #x1014))) #x0110))
    (setf (tms9900-pc cpu) #x0110)
    (tms9900-step-sys cpu)
    (chk "map-fault-pc" (tms9900-pc cpu) #x0400)
    (chk "map-fault-cause" (tms9900-trap-cause cpu) +trap-map+)
    (chk "map-fault-dst-hi-intact" (tms9900-phys-read8 #x4014) #x5A)
    (chk "map-fault-dst-lo-intact" (tms9900-phys-read8 #x4015) #xA5)

    ;; 3. User-mode privileged LIMI trap -> Level-2 (#x0400), supervisor mode restored (ST.P = 0)
    (load-phys #x0120 (tms9900-assemble '((limi 0)) #x0120))
    (setf (tms9900-pc cpu) #x0120
          (tms9900-st cpu) +st-p+)
    (tms9900-step-sys cpu)
    (chk "priv-limi-pc" (tms9900-pc cpu) #x0400)
    (chk "priv-limi-cause" (tms9900-trap-cause cpu) +trap-priv+)
    (chk "priv-limi-sup" (logand (tms9900-st cpu) +st-p+) 0))
  (format t "tms9900_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "tms9900_sys failed")))

(run-tests)
