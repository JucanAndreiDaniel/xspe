;;;; system.lisp - Varvara's System, Console and Datetime devices.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [VARVARA] "System", "Console", "Datetime"; where it is silent, [UXN11]:
;;;;
;;;; System (#x00):
;;;;   #x02 expansion  (DEO2) the address of an operation in memory: its byte
;;;;                   0 the command, then shorts. 0 fill: length, bank,
;;;;                   address, the byte; 1 and 2 copy: length, bank,
;;;;                   address, destination bank, destination address. An
;;;;                   operation stops at its bank's end; a bank past the 16
;;;;                   does nothing ([UXN11] system_deo_expansion)
;;;;   #x04 #x05       the working and the return stack's pointers (DEI, DEO)
;;;;   #x08-#x0d       the red, green and blue shorts of the 4 colours, a
;;;;                   nibble each (colour 0 the top nibble of the first byte)
;;;;   #x0e debug      bit 0: the stacks to the error console, as [UXN11]'s
;;;;                   system_print; bit 1, a screenshot: refused, said once
;;;;   #x0f state      not 0: the halt at the vector's end (state.lisp), the
;;;;                   exit status its low 7 bits
;;;; Console (#x10):
;;;;   #x12 read, #x17 type: the input byte and its kind (loop.lisp)
;;;;   #x18 write, #x19 error: a byte to standard output, to standard error
;;;;   #x1a, #x1b: the byte, the short at #x1a, in hex to standard error
;;;;   #x1f: [UXN11]'s child process (not in [VARVARA]): refused, said once
;;;; Datetime (#xc0), each a DEI: the year (a short), the month 0-11, the day
;;;; 1-31, the hour, the minute, the second, the day of the week (0 Sunday),
;;;; the day of the year 0-365 (a short), and isdst. The time is UTC (*our
;;;; choice*: the host gives no time zone, so isdst is 0); with
;;;; --deterministic it is 2026-01-01 00:00:00 plus the virtual clock.

(in-package :sys.varvara)

(defhost host-time-usec ((clock u32)) u64 0)
;; host-console-error, the console text that follows an error's or the run's again, is core's
;; (src/core/setting.lisp)

(declaim (type u8 *said-shot* *said-fork* *said-expansion*))
(defparameter *said-shot* 0)
(defparameter *said-fork* 0)
(defparameter *said-expansion* 0)

;;; ---- System ----------------------------------------------------------------------------

(defun ram16 (a)
  "the big-endian short at bank 0's address A"
  (declare (type u32 a))
  (logior (ash (uxn-ram8 (wrap 16 a)) 8) (uxn-ram8 (wrap 16 (+ a 1)))))

(defun system-expansion ()
  (let* ((op (uxn-dev16 #x02)) (cmd (uxn-ram8 op)) (len (ram16 (+ op 1)))
         (bank (ram16 (+ op 3))) (addr (ram16 (+ op 5))))
    (declare (type u32 op cmd len bank addr))
    (when (> len (- #x10000 addr)) (setq len (- #x10000 addr)))
    (cond ((= cmd 0)
           (when (< bank +uxn-banks+)
             (let ((v (uxn-ram8 (wrap 16 (+ op 7)))) (base (+ (* bank #x10000) addr)))
               (dotimes (i len) (uxn-set-ram8 (+ base i) v)))))
          ((or (= cmd 1) (= cmd 2))
           (let ((dbank (ram16 (+ op 7))) (daddr (ram16 (+ op 9))))
             (declare (type u32 dbank daddr))
             (when (> len (- #x10000 daddr)) (setq len (- #x10000 daddr)))
             (when (and (< bank +uxn-banks+) (< dbank +uxn-banks+))
               (let ((src (+ (* bank #x10000) addr)) (dst (+ (* dbank #x10000) daddr)))
                 ;; memmove: from the end when the destination is above the source
                 (if (> dst src)
                     (loop for i from (- len 1) downto 0
                           do (uxn-set-ram8 (+ dst i) (uxn-ram8 (+ src i))))
                     (dotimes (i len) (uxn-set-ram8 (+ dst i) (uxn-ram8 (+ src i)))))))))
          ((= *said-expansion* 0)
           (setq *said-expansion* 1)
           (say 0 "varvara: System/expansion command " (hex cmd 2) " is no command (0 fill, 1 and 2 copy): nothing done")))
    nil))

(defun error-hex (v digits)
  (declare (type u32 v) (type u8 digits))
  (host-console-error 1)
  (host-write-hex v digits)
  (host-console-error 0)
  nil)

(defun print-stack (name r)
  "[UXN11]'s system_print: the 8 bytes below the pointer, | at index #ff, < and the pointer"
  (declare (type u8 r))
  (let ((p (if (= r 0) (uxn-wsp *cpu*) (uxn-rsp *cpu*))))
    (host-console-error 1)
    (host-write-string name)
    (host-write-char (if (= p 8) 124 32))
    (let ((i (wrap 8 (- p 8))))
      (loop
        (when (= i p) (return))
        (host-write-hex (if (= r 0) (uxn-wst8 i) (uxn-rst8 i)) 2)
        (host-write-char (if (= i #xff) 124 32))
        (setq i (wrap 8 (+ i 1)))))
    (host-write-char 60)
    (host-write-hex p 2)
    (host-newline)
    (host-console-error 0))
  nil)

(defun system-debug ()
  (let ((d (uxn-dev8 #x0e)))
    (when (logbitp 0 d)
      (print-stack "WST" 0)
      (print-stack "RST" 1))
    (when (and (logbitp 1 d) (= *said-shot* 0))
      (setq *said-shot* 1)
      (say 0 "varvara: System/debug's screenshot (bit 1) is not described: no file written")))
  nil)

;;; ---- Console ----------------------------------------------------------------------------

;;; the Console's DEOs, #x10 to #x1F
(defdevice vv-console :size 16 :width 8)
(defdevreg vv-console out       #x8 :access :wo :keep 0 :write ((host-write-char (uxn-dev8 #x18))))
(defdevreg vv-console error     #x9 :access :wo :keep 0
  :write ((host-console-error 1) (host-write-char (uxn-dev8 #x19)) (host-console-error 0)))
(defdevreg vv-console hex-byte  #xA :access :wo :keep 0 :write ((error-hex (uxn-dev8 #x1a) 2)))
(defdevreg vv-console hex-short #xB :access :wo :keep 0 :write ((error-hex (uxn-dev16 #x1a) 4)))
(defdevreg vv-console child     #xF :access :wo :keep 0
  :write ((when (= *said-fork* 0)
            (setq *said-fork* 1)
            (say 0 "varvara: Console #x1f, uxn11's child process, is not described: no process started"))))
(define-device-access vv-console)

(defun console-out (port)
  (declare (type u8 port))
  (when (= (logand port #xf0) #x10) (vv-console-write (logand port 15) 0))
  nil)

;;; ---- Datetime ---------------------------------------------------------------------------

(defun clock-seconds ()
  (if (= *deterministic* 1)
      (+ 1767225600 (floor *frames* 60))
      (floor (host-time-usec 1) 1000000)))

(defun days-from-civil (y m d)
  "the days from 1970-01-01 to Y-M-D (H. Hinnant's days_from_civil), for a year from 1970"
  (declare (type u32 y m d))
  (let* ((yy (if (<= m 2) (- y 1) y)) (era (floor yy 400)) (yoe (- yy (* era 400)))
         (doy (+ (floor (+ (* 153 (if (> m 2) (- m 3) (+ m 9))) 2) 5) (- d 1)))
         (doe (+ (* yoe 365) (floor yoe 4) (- (floor yoe 100)) doy)))
    (- (+ (* era 146097) doe) 719468)))

(defun date-days ()
  "the days since 1970-01-01"
  (floor (clock-seconds) 86400))

(defun civil-date (days)
  "the civil date of DAYS (H. Hinnant's civil_from_days): the year * 512 + the month * 32 + the day"
  (declare (type u32 days))
  (let* ((z (+ days 719468)) (era (floor z 146097)) (doe (- z (* era 146097)))
         (yoe (floor (+ (- doe (floor doe 1460)) (floor doe 36524) (- (floor doe 146096))) 365))
         (doy (- doe (+ (* 365 yoe) (floor yoe 4) (- (floor yoe 100)))))
         (mp (floor (+ (* 5 doy) 2) 153))
         (d (+ (- doy (floor (+ (* 153 mp) 2) 5)) 1))
         (m (if (< mp 10) (+ mp 3) (- mp 9)))
         (y (+ yoe (* era 400) (if (<= m 2) 1 0))))
    (+ (* y 512) (* m 32) d)))

(defun date-year ()
  (ash (civil-date (date-days)) -9))

(defun date-year-day ()
  "0 on the 1st of January"
  (let* ((days (date-days)))
    (- days (days-from-civil (ash (civil-date days) -9) 1 1))))

(defun time-of-day ()
  (mod (clock-seconds) 86400))

;;; Datetime's DEIs, #xC0 to #xCA; a short's DEI gives the high byte and puts the low one on the page
(defdevice vv-time :size 16 :width 8 :rest (uxn-dev8 (+ #xc0 off)))
(defdevreg vv-time year     #x0 :access :ro :read-acts t :moves t
  :read (let ((y (date-year))) (uxn-set-dev8 #xc1 y) (ash y -8)))
(defdevreg vv-time month    #x2 :access :ro :moves t :read (- (logand (ash (civil-date (date-days)) -5) 15) 1))
(defdevreg vv-time day      #x3 :access :ro :moves t :read (logand (civil-date (date-days)) 31))
(defdevreg vv-time hour     #x4 :access :ro :moves t :read (floor (time-of-day) 3600))
(defdevreg vv-time minute   #x5 :access :ro :moves t :read (mod (floor (time-of-day) 60) 60))
(defdevreg vv-time second   #x6 :access :ro :moves t :read (mod (time-of-day) 60))
(defdevreg vv-time weekday  #x7 :access :ro :moves t :read (mod (+ (date-days) 4) 7))   ; 1970-01-01 was a Thursday
(defdevreg vv-time year-day #x8 :access :ro :read-acts t :moves t
  :read (let ((yd (date-year-day))) (uxn-set-dev8 #xc9 yd) (ash yd -8)))
(defdevreg vv-time isdst    #xA :access :ro :read 0)
(define-device-access vv-time)

(defun datetime-in (port)
  "Datetime's DEI at PORT"
  (declare (type u8 port))
  (if (= (logand port #xf0) #xc0) (vv-time-read (logand port 15)) (uxn-dev8 port)))
