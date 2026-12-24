;;;; int.lisp - the dispatch of INT 20h, 21h, 27h and their neighbours, the calls of the clock, the vectors and the
;;;; system's switches, and the start.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :os.dos)

(defparameter *verify* 0)
(defparameter *break-check* 0)
(defparameter *flushed* 0)              ; AH=0Ch emptied the input of the call that is being made
(declaim (type u8 *verify* *break-check* *flushed*) (type (simple-array u8 (256)) *refusal-said*))
(defparameter *refusal-said* (make-array 256 :element-type 'u8 :initial-element 0))

(defun dos-set-vector ()
  (vector-put (dos-al) (logior (ash (dos-reg +ds+) 16) (dos-reg +dx+)))
  +dos-iret+)

(defun dos-get-vector ()
  (let ((v (vector-get (dos-al))))
    (declare (type u32 v))
    (dos-set-reg +es+ (ash v -16))
    (dos-set-reg +bx+ (logand v #xFFFF))
    +dos-iret+))

;; 4.00, as [MSDOS] v4.0: AL the major, AH the minor; BX and CX, the OEM and user numbers, 0
(defun dos-get-version ()
  (dos-set-reg +bx+ 0)
  (dos-set-reg +cx+ 0)
  (dos-ok #x0004))

(defun dos-get-time ()
  (let ((c (dos-hw-time)))
    (declare (type u32 c))
    (dos-set-reg +cx+ (logior (ash (floor c 360000) 8) (mod (floor c 6000) 60)))
    (dos-set-reg +dx+ (logior (ash (mod (floor c 100) 60) 8) (mod c 100)))
    +dos-iret+))

;; AL: the day of the week, 0 Sunday, by the Gregorian calendar
(defun dos-get-date ()
  (let* ((d (dos-hw-date))
         (year (ash d -16))
         (month (logand (ash d -8) #xFF))
         (day (logand d #xFF))
         (y (if (< month 3) (- year 1) year))
         (m (if (< month 3) (+ month 12) month))
         (w (mod (+ day (floor (* 13 (+ m 1)) 5) y (floor y 4) (- (floor y 100)) (floor y 400)) 7)))
    (declare (type u32 d year month day y m w))
    (dos-set-reg +cx+ year)
    (dos-set-reg +dx+ (logior (ash month 8) day))
    (dos-set-al (mod (+ w 6) 7))
    +dos-iret+))

(defun dos-set-verify () (setq *verify* (logand (dos-al) 1)) +dos-iret+)
(defun dos-get-verify () (dos-set-al *verify*) +dos-iret+)

;; AL=0 reads the Ctrl-C check switch, 1 sets it from DL; input calls check Ctrl-C either way
(defun dos-break-flag ()
  (case (dos-al)
    (0 (dos-set-reg +dx+ (logior (logand (dos-reg +dx+) #xFF00) *break-check*)))
    (1 (setq *break-check* (logand (dos-dl) 1)))
    (t (say 0 "dos: INT 21h AX=33" (hex (dos-al) 2) "h is not served")
       (dos-set-al #xFF)))
  +dos-iret+)

;; C with its pending input gone, then the input call AL names
(defun dos-in-flush ()
  (let ((f (dos-al)))
    (declare (type u8 f))
    ;; once: a call that waited is made again, and what was typed meanwhile stays
    (when (= *flushed* 0)
      (setq *flushed* 1 *key-ahead* -1 *line-end* 0)
      (loop (when (< (dos-hw-getc) 0) (return))))
    (case f
      ((1 6 7 8 #x0A)
       ;; the call becomes that one, so that a wait does not flush again
       (dos-set-reg +ax+ (logior (ash f 8) f))
       (let ((r (dos-int21)))
         (declare (type u8 r))
         (when (/= r +dos-wait+) (setq *flushed* 0))
         r))
      (t (setq *flushed* 0)
         +dos-iret+))))

;; a function of the table that is not served: CP/M's numbers answer AL=FFh, the others CF and error 1
(defun dos-refuse (ah)
  (declare (type u8 ah))
  (when (= (aref *refusal-said* ah) 0)
    (setf (aref *refusal-said* ah) 1)
    (dos-say-refusal ah))
  (if (< ah #x30)
      (progn (dos-set-al #xFF) +dos-iret+)
      (dos-fail +err-invalid-function+)))

;; the table as code: each served function's call, each refused one's words
(defmacro define-int21-dispatch ()
  (let ((served nil) (refused nil))
    (dolist (d *svc-decls*)
      (let ((ah (logand (first d) #xFF))
            (why (getf (fourth d) :refused)))
        (if why
            (push `(,ah (say 0 ,(format nil "dos: INT 21h AH=~2,'0Xh (~A) is not served: ~A" ah (third d) why)))
                  refused)
            (push `(,ah (,(second d))) served))))
    `(progn
       (defun dos-say-refusal (ah)
         (declare (type u8 ah))
         (case ah ,@(reverse refused))
         nil)
       ;; a number the table lacks answers AL=0, as DOS's dispatcher does past its last
       (defun dos-int21 ()
         (let ((ah (dos-ah)))
           (declare (type u8 ah))
           (case ah
             ,@(reverse served)
             ((,@(mapcar #'first (reverse refused))) (dos-refuse ah))
             (t (dos-set-al 0) +dos-iret+)))))))

(define-int21-dispatch)

;; a way into DOS whose caller cannot be answered: say which, and end the program
(defun dos-refuse-entry (vec)
  (declare (type u32 vec))
  (cond ((= vec +cpm-slot+) (say 0 "dos: CALL 5 (the CP/M entry) is not served"))
        ((= vec #x25) (say 0 "dos: INT 25h (absolute disk read) is not served: no disk is described"))
        ((= vec #x26) (say 0 "dos: INT 26h (absolute disk write) is not served: no disk is described"))
        (t (say 0 "dos: INT " (hex vec 2) "h is not served")))
  (terminate 255 0 0))

;; the interrupt VEC (+CPM-SLOT+: CALL 5) with the registers set -> what the board does next (+DOS-IRET+ ...)
(defun dos-int (vec)
  (declare (type u32 vec))
  (case vec
    (#x20 (terminate 0 0 0))
    (#x21 (when (> *dos-psp* 0)
            (dos-poke16 (dos-lin *dos-psp* #x2E) (dos-reg +sp+))
            (dos-poke16 (dos-lin *dos-psp* #x30) (dos-reg +ss+)))
          (dos-int21))
    (#x22 (terminate 0 0 0))
    (#x23 (terminate 0 1 0))
    (#x24 (dos-set-al 3) +dos-iret+)    ; fail the call; DOS itself never raises it here
    (#x27 (terminate 0 3 (ash (+ (dos-reg +dx+) 15) -4)))
    ((#x28 #x2F) +dos-iret+)            ; idle; multiplex: nothing is installed
    (t (dos-refuse-entry vec))))

;; DOS's state over an arena from segment FIRST (above 70h) up to TOP, its entry points at TRAP:vector, which the
;; board watches for +DOS-TRAP-BYTES+ bytes
(defun dos-boot (first top trap)
  (declare (type u16 first top trap))
  (dotimes (r +regs+) (dos-set-reg r 0))
  (setq *dos-psp* 0 *dos-exit-code* 0 *dos-trap-seg* trap *depth* 0 *last-return* 0 *dta-seg* 0 *dta-off* 0
        *verify* 0 *break-check* 0 *flushed* 0)
  (dotimes (i 256) (setf (aref *refusal-said* i) 0))
  (sf-reset)
  (cwd-reset)
  (search-reset)
  (con-reset)
  (mcb-init first top)
  (dotimes (v 16) (vector-put (+ #x20 v) (logior (ash trap 16) (+ #x20 v))))
  nil)

;; the first program: the name at PATH, its environment at segment ENV (0: an empty one), its command tail at TAIL
;; (the count, the characters, CR) -> +DOS-GO+ with the registers to start it, or +DOS-IRET+ with CF and the error
(defun dos-exec-root (path env tail-seg tail-off)
  (declare (type u32 path) (type u16 env tail-seg tail-off))
  (let ((block +block-scratch+))
    (declare (type u32 block))
    (dos-fill block 22 0)
    (dos-poke16 block env)
    (dos-poke16 (+ block 2) tail-off)
    (dos-poke16 (+ block 4) tail-seg)
    (exec-program 0 path block)))
