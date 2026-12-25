;;;; rtc.lisp - libSceRtc's RFC 3339 text and libSceRandom's numbers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A tick is libSceRtc's time: microseconds since 0001-01-01 00:00:00
;;;; UTC in the proleptic Gregorian calendar; the Unix epoch is tick
;;;; #xDCBFFEFF2BC000 (kernel.lisp's sceRtcGetCurrentTick). Dates go to
;;;; and from days with Howard Hinnant's days_from_civil and
;;;; civil_from_days [HINNANT-DATE], counted from 0001-01-01 (day 0)
;;;; where those count from 1970-01-01. The text is RFC 3339's date-time
;;;; [RFC3339]: "YYYY-MM-DDTHH:MM:SS", an optional fraction, then "Z" or
;;;; an offset "+hh:mm" / "-hh:mm". The error codes, the fields' checks
;;;; and the formatted form (hundredths of a second, "Z" for no offset)
;;;; are as [ANYPS5] core/libs/prx/libSceRtc/Export.cpp has them.
;;;;
;;;; libSceRandom gives bytes of a 64-bit xorshift* generator with a fixed
;;;; seed: a run repeats itself (the console's are its hardware's random
;;;; numbers; nothing here depends on them being unpredictable). At most
;;;; 64 bytes a call ([KYTYPS5] src/libs/libNet.cpp, [ANYPS5]
;;;; core/libs/prx/libSceRandom).

(in-package :os.orbis)

(defconstant +rtc-error-invalid-pointer+ #x80B50002)
(defconstant +rtc-error-invalid-value+ #x80B50003)
(defconstant +rtc-error-bad-parse+ #x80B50007)
(defconstant +rtc-error-invalid-year+ #x80B50008)
(defconstant +rtc-error-invalid-month+ #x80B50009)
(defconstant +rtc-error-invalid-day+ #x80B5000A)
(defconstant +rtc-error-invalid-hour+ #x80B5000B)
(defconstant +rtc-error-invalid-minute+ #x80B5000C)
(defconstant +rtc-error-invalid-second+ #x80B5000D)
(defconstant +rtc-error-invalid-microsecond+ #x80B5000E)

(defconstant +tick-unix-epoch+ #xDCBFFEFF2BC000)
(defconstant +ticks-per-day+ 86400000000)
(defconstant +ticks-per-minute+ 60000000)
(defconstant +rtc-max-tick+ (1- (* 3652059 86400000000)))   ; 9999-12-31 23:59:59.999999

;;; ---- the calendar ------------------------------------------------------------------------------

(declaim (type u32 *rtc-year* *rtc-month* *rtc-day*))
(defparameter *rtc-year* 1)
(defparameter *rtc-month* 1)
(defparameter *rtc-day* 1)

(defun rtc-days-from-civil (y m d)
  "the days from 0001-01-01 to year Y (1..9999), month M (1..12), day D"
  (declare (type u64 y m d))
  (civil-to-days y m d +civil-epoch-0001+))

(defun rtc-civil-from-days (days)
  "the date of DAYS since 0001-01-01 into *RTC-YEAR*, *RTC-MONTH*, *RTC-DAY*"
  (declare (type u64 days))
  (let ((ymd (days-to-civil days +civil-epoch-0001+)))
    (declare (type (signed-byte 64) ymd))
    (setq *rtc-year* (civil-year ymd) *rtc-month* (civil-month ymd) *rtc-day* (civil-day ymd))
    nil))

(defun rtc-leap-p (y) (declare (type u64 y)) (and (= (mod y 4) 0) (or (/= (mod y 100) 0) (= (mod y 400) 0))))

(defun rtc-month-days (y m)
  (declare (type u64 y m))
  (case m (2 (if (rtc-leap-p y) 29 28)) ((4 6 9 11) 30) (t 31)))

;;; ---- RFC 3339 text -----------------------------------------------------------------------------

(defun rtc-put2 (ea v)
  "two decimal digits of V (0..99) at EA"
  (declare (type u64 ea v))
  (mem-write 8 ea (+ 48 (floor v 10)))
  (mem-write 8 (+ ea 1) (+ 48 (mod v 10))))

;; (*out *utc tz): the tick at UTC (NULL: now) shifted by TZ minutes (-1439..1439) as
;; "YYYY-MM-DDTHH:MM:SS.hh" and "Z" (TZ 0) or "+hh:mm" / "-hh:mm", then a NUL: 23 to 29 bytes
(defhle "libSceRtc" "sceRtcFormatRFC3339" :ret :i32 :args ((out :addr) (utc :addr) (tzm :i32)) (rtc-format-3339 out utc tzm))
(defun rtc-format-3339 (out utc tzm)
  (declare (type u64 out utc tzm))
  (let* ((tz (sext 32 (wrap 32 tzm)))
         (tick (if (= utc 0) (+ (guest-usec) +tick-unix-epoch+) (mem-read 64 utc :le)))
         (local (+ (wrap 63 tick) (* tz +ticks-per-minute+))))
    (declare (type (signed-byte 64) tz local) (type u64 tick))
    (cond ((= out 0) +rtc-error-invalid-pointer+)
          ((or (< tz -1439) (> tz 1439)) +rtc-error-invalid-value+)
          ((or (> tick +rtc-max-tick+) (< local 0) (> local +rtc-max-tick+)) +rtc-error-invalid-year+)
          (t
            (let* ((days (floor local +ticks-per-day+)) (in-day (mod local +ticks-per-day+))
                   (sec (floor in-day 1000000)) (a (abs tz)))
              (declare (type u64 days in-day sec a))
              (rtc-civil-from-days days)
              (rtc-put2 out (floor *rtc-year* 100))
              (rtc-put2 (+ out 2) (mod *rtc-year* 100))
              (mem-write 8 (+ out 4) 45)                                  ; -
              (rtc-put2 (+ out 5) *rtc-month*)
              (mem-write 8 (+ out 7) 45)
              (rtc-put2 (+ out 8) *rtc-day*)
              (mem-write 8 (+ out 10) 84)                                 ; T
              (rtc-put2 (+ out 11) (floor sec 3600))
              (mem-write 8 (+ out 13) 58)                                 ; :
              (rtc-put2 (+ out 14) (mod (floor sec 60) 60))
              (mem-write 8 (+ out 16) 58)
              (rtc-put2 (+ out 17) (mod sec 60))
              (mem-write 8 (+ out 19) 46)                                 ; .
              (rtc-put2 (+ out 20) (floor (mod in-day 1000000) 10000))
              (if (= tz 0)
                  (progn (mem-write 8 (+ out 22) 90) (mem-write 8 (+ out 23) 0))   ; Z
                  (progn (mem-write 8 (+ out 22) (if (< tz 0) 45 43))              ; - or +
                         (rtc-put2 (+ out 23) (floor a 60))
                         (mem-write 8 (+ out 25) 58)
                         (rtc-put2 (+ out 26) (mod a 60))
                         (mem-write 8 (+ out 28) 0)))
              0)))))

(defun rtc-digits (ea n)
  "the value of the N decimal digits at EA, or #xFFFFFFFF when one is not a digit"
  (declare (type u64 ea n))
  (let ((v 0))
    (declare (type u64 v))
    (dotimes (i n v)
      (let ((c (mem-read 8 (+ ea i))))
        (declare (type u64 c))
        (if (and (>= c 48) (<= c 57))
            (setq v (+ (* v 10) (- c 48)))
            (return #xFFFFFFFF))))))

(defun rtc-check (y mo d h mi s us)
  "0 when the fields make a date and time, else the error of the first that does not (second 60 is a
   leap second and passes)"
  (declare (type u64 y mo d h mi s us))
  (cond ((or (< y 1) (> y 9999)) +rtc-error-invalid-year+)
        ((or (< mo 1) (> mo 12)) +rtc-error-invalid-month+)
        ((or (< d 1) (> d (rtc-month-days y mo))) +rtc-error-invalid-day+)
        ((> h 23) +rtc-error-invalid-hour+)
        ((> mi 59) +rtc-error-invalid-minute+)
        ((> s 60) +rtc-error-invalid-second+)
        ((> us 999999) +rtc-error-invalid-microsecond+)
        (t 0)))

;; (*utc text): the date-time TEXT -> its tick in UTC at *UTC. The fraction takes any number of digits
;; (those past the sixth add nothing); the text after the offset or "Z" is not looked at. A leap second
;; (second 60) is the next minute's second 0.
(defhle "libSceRtc" "sceRtcParseRFC3339" :ret :i32 :args ((utc :addr) (s :addr)) (rtc-parse-3339 utc s))
(defun rtc-parse-3339 (utc s)
  (declare (type u64 utc s))
  (if (or (= utc 0) (= s 0))
      +rtc-error-invalid-pointer+
      (let ((y (rtc-digits s 4)) (mo (rtc-digits (+ s 5) 2)) (d (rtc-digits (+ s 8) 2))
            (h (rtc-digits (+ s 11) 2)) (mi (rtc-digits (+ s 14) 2)) (sec (rtc-digits (+ s 17) 2))
            (sep (mem-read 8 (+ s 10))) (at (+ s 19)) (us 0) (scale 100000) (off 0) (bad 0))
        (declare (type u64 y mo d h mi sec sep at us scale bad) (type (signed-byte 64) off))
        (when (or (= y #xFFFFFFFF) (/= (mem-read 8 (+ s 4)) 45) (= mo #xFFFFFFFF) (/= (mem-read 8 (+ s 7)) 45)
                  (= d #xFFFFFFFF) (and (/= sep 84) (/= sep 116)) (= h #xFFFFFFFF) (/= (mem-read 8 (+ s 13)) 58)
                  (= mi #xFFFFFFFF) (/= (mem-read 8 (+ s 16)) 58) (= sec #xFFFFFFFF))
          (setq bad 1))
        ;; the fraction
        (when (and (= bad 0) (= (mem-read 8 at) 46))
          (setq at (+ at 1))
          (loop while (and (>= (mem-read 8 at) 48) (<= (mem-read 8 at) 57))
                do (setq us (+ us (* (- (mem-read 8 at) 48) scale)) scale (floor scale 10) at (+ at 1))))
        ;; the offset
        (when (= bad 0)
          (let ((c (mem-read 8 at)))
            (declare (type u64 c))
            (cond ((or (= c 43) (= c 45))
                   (let ((oh (rtc-digits (+ at 1) 2)) (om (rtc-digits (+ at 4) 2)))
                     (declare (type u64 oh om))
                     (if (or (= oh #xFFFFFFFF) (/= (mem-read 8 (+ at 3)) 58) (= om #xFFFFFFFF))
                         (setq bad 1)
                         (setq off (if (= c 45) (- (+ (* oh 60) om)) (+ (* oh 60) om))))))
                  ((or (= c 90) (= c 122)))
                  (t (setq bad 1)))))
        (if (= bad 1)
            +rtc-error-bad-parse+
            (let ((e (rtc-check y mo d h mi sec us)))
              (declare (type u64 e))
              (if (/= e 0)
                  e
                  (progn
                    (mem-write 64 utc
                               (wrap 64 (- (+ (* (rtc-days-from-civil y mo d) +ticks-per-day+)
                                              (* (+ (* h 3600) (* mi 60) sec) 1000000) us)
                                           (* off +ticks-per-minute+)))
                               :le)
                    0)))))))

;;; ---- libSceRandom ------------------------------------------------------------------------------

(defconstant +random-error-invalid+ #x817C0016)
(defconstant +random-max-size+ 64)
(declaim (type u64 *random-state*))
(defparameter *random-state* #x9E3779B97F4A7C15)

(defun random-next ()
  "the next 64 bits of xorshift64* (Marsaglia's xorshift, Vigna's multiplier) [VIGNA-XORSHIFT]"
  (let ((x *random-state*))
    (declare (type u64 x))
    (setq x (logxor x (ash x -12)))
    (setq x (logxor x (wrap 64 (ash x 25))))
    (setq x (logxor x (ash x -27)))
    (setq *random-state* x)
    (wrap 64 (* x #x2545F4914F6CDD1D))))

;; (buf size): SIZE bytes (at most 64) at BUF
(defhle "libSceRandom" "sceRandomGetRandomNumber" :ret :i32 :args ((buf :addr) (size :usize))
  (if (or (= buf 0) (> size +random-max-size+))
      +random-error-invalid+
      (progn
        (dotimes (i size)
          (mem-write 8 (+ buf i) (ash (random-next) -56)))
        0)))
