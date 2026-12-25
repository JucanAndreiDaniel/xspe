;;;; libci.lisp - libSceLibcInternal: the C functions the game imports from it under NIDs no name
;;;; of ours gives (sin, cos, strtol, the time functions, setenv, fflush, and the start-up's).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Which function each NID is: [KYTYPS5] src/libs/libC.cpp and libcInternal (its export tables);
;;;; no code of theirs is taken. The behaviour is the C standard's [C11] (7.12 sin/cos, 7.22.1.4
;;;; strtol, 7.27 the time functions, 7.21.5.2 fflush) and POSIX's [POSIX] (setenv); sincos (a GNU
;;;; extension, no standard's) writes sin to *S and cos to *C. The offline console has no time zone set: local time is
;;;; UTC. A struct tm is nine ints (sec min hour mday mon year wday yday isdst); gmtime's and
;;;; localtime's is one static object of 64 bytes, the rest zero. The start-up's two ([KYTYPS5]):
;;;; init_env keeps argc/argv, catchReturnFromMain logs the status and returns.

(in-package :os.orbis)

;;; ---- <math.h> -------------------------------------------------------------------------------------

(defhle "libSceLibcInternal" "sin" :ret :f64 :args ((x :f64)) (host-f64 sin x))                 ; sin
(defhle "libSceLibcInternal" "cos" :ret :f64 :args ((x :f64)) (host-f64 cos x))                 ; cos
(defhle "libSceLibcInternal" "sinf" :ret :f32 :args ((x :f32)) (host-f32 sin x))                 ; sinf
(defhle "libSceLibcInternal" "cosf" :ret :f32 :args ((x :f32)) (host-f32 cos x))                 ; cosf
;; sincos(x, double *s, double *c); sincosf(x, float *s, float *c)
(defhle "libSceLibcInternal" "sincos" :ret :void :args ((x :f64) (ps :addr) (pc :addr))
  (mem-write 64 ps (host-f64 sin x) :le) (mem-write 64 pc (host-f64 cos x) :le) 0)
(defhle "libSceLibcInternal" "sincosf" :ret :void :args ((x :f32) (ps :addr) (pc :addr))
  (mem-write 32 ps (host-f32 sin x) :le) (mem-write 32 pc (host-f32 cos x) :le) 0)

;;; ---- strtol ---------------------------------------------------------------------------------------

;; strtol(s, *endptr, base) ([C11] 7.22.1.4): spaces, a sign, "0x" for base 0 or 16, digits of BASE;
;; out of range: LONG_MAX or LONG_MIN and ERANGE; a base not 0 or 2..36: 0 and EINVAL
;; strtoul (UNS 1): the magnitude up to ULONG_MAX (ERANGE and ULONG_MAX past it), negated as an unsigned
;; long after a "-"; atoi is (int)strtol(s, NULL, 10) ([C11] 7.22.1.2), its errno left as strtol's
(defun lci-strto (str endp base uns)
  (declare (type u64 str endp base uns))
  (let ((p str) (neg 0) (b (wrap 32 base)) (v 0) (any 0) (over 0))
    (declare (type u64 p neg b v any over))
    (loop while (let ((c (mem-read 8 p))) (or (= c 32) (and (>= c 9) (<= c 13)))) do (setq p (+ p 1)))
    (cond ((= (mem-read 8 p) 45) (setq neg 1 p (+ p 1)))
          ((= (mem-read 8 p) 43) (setq p (+ p 1))))
    (when (and (or (= b 0) (= b 16)) (= (mem-read 8 p) 48) (= (logior (mem-read 8 (+ p 1)) 32) 120)
               (< (digit-value (mem-read 8 (+ p 2))) 16))
      (setq b 16 p (+ p 2)))
    (when (= b 0) (setq b (if (= (mem-read 8 p) 48) 8 10)))
    (if (or (< b 2) (> b 36))
        (progn (unless (= endp 0) (mem-write 64 endp str :le)) (set-errno 22) 0)
        (let ((lim (cond ((= uns 1) #xFFFFFFFFFFFFFFFF) ((= neg 1) #x8000000000000000) (t #x7FFFFFFFFFFFFFFF))))
          (declare (type u64 lim))
          (loop while (< (digit-value (mem-read 8 p)) b) do
            (let ((d (digit-value (mem-read 8 p))))
              (declare (type u64 d))
              (if (or (= over 1) (> v (floor (- lim d) b)))
                  (setq over 1)
                  (setq v (+ (* v b) d)))
              (setq any 1 p (+ p 1))))
          (unless (= endp 0) (mem-write 64 endp (if (= any 1) p str) :le))
          (cond ((= over 1) (set-errno 34) lim)
                ((= neg 1) (wrap 64 (- 0 v)))
                (t v))))))
(defhle "libSceLibcInternal" "strtol" :ret :i64 :args ((str :addr) (endp :addr) (base :i32))   ; strtol
  (lci-strto str endp base 0))
(defhle "libSceLibcInternal" "strtoul" :ret :u64 :args ((str :addr) (endp :addr) (base :i32)) (lci-strto str endp base 1))
(defhle "libSceLibcInternal" "strtoll" :ret :i64 :args ((str :addr) (endp :addr) (base :i32)) (lci-strto str endp base 0))
(defhle "libSceLibcInternal" "strtoull" :ret :u64 :args ((str :addr) (endp :addr) (base :i32)) (lci-strto str endp base 1))
(defhle "libSceLibcInternal" "atoi" :ret :i32 :args ((str :addr)) (lci-strto str 0 10 0))
(defhle "libSceLibcInternal" "atol" :ret :i64 :args ((str :addr)) (lci-strto str 0 10 0))
(defhle "libSceLibcInternal" "atoll" :ret :i64 :args ((str :addr)) (lci-strto str 0 10 0))

;;; ---- <time.h> -------------------------------------------------------------------------------------

(defparameter *lci-tm* 0)                               ; gmtime's and localtime's struct tm

(defun lci-s32 (v)
  "the s32 V as a signed integer"
  (declare (type u64 v))
  (sext 32 v))
(defun lci-days-from-civil (y m d)
  "the days from 1970-01-01 of the date Y-M-D (M 1..12; shared lib/util.lisp)"
  (declare (type (signed-byte 64) y m d))
  (civil-to-days y m d +civil-epoch-1970+))
(defun lci-fill-tm (tm tv)
  "the struct tm at TM of the UTC time TV (seconds, signed) -> 0, or 1 when the year is out of int's range"
  (declare (type u64 tm) (type (signed-byte 64) tv))
  (let* ((days (floor tv 86400)) (s (- tv (* days 86400)))
         (ymd (days-to-civil days +civil-epoch-1970+))
         (y (civil-year ymd)) (m (civil-month ymd)) (d (civil-day ymd)))
    (declare (type (signed-byte 64) days s ymd y m d))
    (if (or (> (- y 1900) #x7FFFFFFF) (< (- y 1900) (- #x80000000)))
        1
        (progn
          (mem-write 32 tm (wrap 32 (mod s 60)) :le)
          (mem-write 32 (+ tm 4) (wrap 32 (mod (floor s 60) 60)) :le)
          (mem-write 32 (+ tm 8) (wrap 32 (floor s 3600)) :le)
          (mem-write 32 (+ tm 12) (wrap 32 d) :le)
          (mem-write 32 (+ tm 16) (wrap 32 (- m 1)) :le)
          (mem-write 32 (+ tm 20) (wrap 32 (- y 1900)) :le)
          (mem-write 32 (+ tm 24) (wrap 32 (mod (+ days 4) 7)) :le)
          (mem-write 32 (+ tm 28) (wrap 32 (- days (lci-days-from-civil y 1 1))) :le)
          (mem-write 32 (+ tm 32) 0 :le)
          0))))
(defun lci-gmtime (pt)
  "the static struct tm of the time at PT -> its address, or 0 (EOVERFLOW)"
  (declare (type u64 pt))
  (when (= *lci-tm* 0)
    (setq *lci-tm* (heap-alloc 64 16))
    (when (/= *lci-tm* 0) (dotimes (i 8) (mem-write 64 (+ *lci-tm* (* 8 i)) 0 :le))))
  (cond ((or (= pt 0) (= *lci-tm* 0)) 0)
        ((= (lci-fill-tm *lci-tm* (sext 64 (mem-read 64 pt :le))) 1) (set-errno 84) 0)
        (t *lci-tm*)))
(defhle "libSceLibcInternal" "gmtime" :ret :addr :args ((pt :addr)) (lci-gmtime pt))           ; gmtime
(defhle "libSceLibcInternal" "localtime" :ret :addr :args ((pt :addr)) (lci-gmtime pt))           ; localtime: UTC
(defun lci-gmtime-r (pt res)
  (declare (type u64 pt res))
  (cond ((or (= pt 0) (= res 0)) (set-errno 22) 0)
        ((= (lci-fill-tm res (sext 64 (mem-read 64 pt :le))) 1) (set-errno 84) 0)
        (t res)))
(defhle "libSceLibcInternal" "gmtime_r" :ret :addr :args ((pt :addr) (result :addr)) (lci-gmtime-r pt result))
(defhle "libSceLibcInternal" "localtime_r" :ret :addr :args ((pt :addr) (result :addr)) (lci-gmtime-r pt result))
(defhle "libSceLibcInternal" "clock" :ret :i64 :args () (guest-usec))
;; mktime(struct tm *): the fields normalized (months into years, the rest into seconds), wday and
;; yday set, isdst 0 -> the time
(defhle "libSceLibcInternal" "mktime" :ret :i64 :args ((tm :addr))
  (if (= tm 0)
      (wrap 64 -1)
      (let* ((mon (lci-s32 (mem-read 32 (+ tm 16) :le))) (year (+ (lci-s32 (mem-read 32 (+ tm 20) :le)) 1900))
             (my (floor mon 12)) (m (- mon (* my 12)))
             (days (lci-days-from-civil (+ year my) (+ m 1) 1))
             (tv (+ (* (+ days (- (lci-s32 (mem-read 32 (+ tm 12) :le)) 1)) 86400)
                    (* (lci-s32 (mem-read 32 (+ tm 8) :le)) 3600) (* (lci-s32 (mem-read 32 (+ tm 4) :le)) 60)
                    (lci-s32 (mem-read 32 tm :le)))))
        (declare (type (signed-byte 64) mon year my m days tv))
        (if (= (lci-fill-tm tm tv) 1) (progn (set-errno 84) (wrap 64 -1)) (wrap 64 tv)))))
;; difftime(t1, t0) -> t1 - t0 as a double
(defhle "libSceLibcInternal" "difftime" :ret :f64 :args ((t1 :i64) (t0 :i64))
  (let ((d (wrap 64 (- t1 t0))))
    (if (logbitp 63 d)
        (fsub :f64 :rne 0 (int-to-f :f64 :rne (wrap 64 (- 0 d))))
        (int-to-f :f64 :rne d))))

;;; strftime(s, max, format, tm) ([C11] 7.27.3.5) in the "C" locale: the conversions a b c d D e F
;;; H I j m M n p r R S t T u w x X y Y z Z %; another is copied as it is. -> the bytes written
;;; without the NUL, or 0 when they and the NUL don't fit in MAX
(defparameter *lci-out* 0)
(defparameter *lci-left* 0)
(defun lci-put (s c)
  (declare (type u64 s c))
  (if (> *lci-left* 1)
      (progn (mem-write 8 (+ s *lci-out*) c) (setq *lci-out* (+ *lci-out* 1) *lci-left* (- *lci-left* 1)))
      (setq *lci-left* 0))
  nil)
(defun lci-num (s v width pad)
  "V (not negative) in at least WIDTH places, PAD before"
  (declare (type u64 s v width pad))
  (let ((n 1) (k v) (div 1))
    (declare (type u64 n k div))
    (loop while (>= k 10) do (setq k (floor k 10) n (+ n 1) div (* div 10)))
    (dotimes (i (if (> width n) (- width n) 0)) (lci-put s pad))
    (dotimes (i n) (lci-put s (+ 48 (mod (floor v div) 10))) (setq div (floor div 10))))
  nil)
(defmacro lci-names (i str w)
  "the I-th name of W letters in STR, put"
  `(case ,i
     ,@(loop for k below (floor (length str) w)
             collect `(,k ,@(loop for j below w
                                  for ch = (char str (+ (* w k) j))
                                  unless (char= ch #\Space) collect `(lci-put s ,(char-code ch)))))
     (otherwise (lci-put s 63))))
(defun lci-wday-name (s i full)
  (declare (type u64 s i full))
  (if (= full 0)
      (lci-names i "SunMonTueWedThuFriSat" 3)
      (lci-names i "Sunday   Monday   Tuesday  WednesdayThursday Friday   Saturday " 9))
  nil)
(defun lci-mon-name (s i full)
  (declare (type u64 s i full))
  (if (= full 0)
      (lci-names i "JanFebMarAprMayJunJulAugSepOctNovDec" 3)
      (lci-names i "January  February March    April    May      June     July     August   SeptemberOctober  November December " 9))
  nil)
(defun lci-conv (s c tm)
  "the conversion C of TM put"
  (declare (type u64 s c tm))
  (let ((sec (mem-read 32 tm :le)) (mn (mem-read 32 (+ tm 4) :le)) (hr (mem-read 32 (+ tm 8) :le))
        (mday (mem-read 32 (+ tm 12) :le)) (mon (mem-read 32 (+ tm 16) :le))
        (year (wrap 64 (+ (lci-s32 (mem-read 32 (+ tm 20) :le)) 1900))) (wday (mem-read 32 (+ tm 24) :le))
        (yday (mem-read 32 (+ tm 28) :le)))
    (declare (type u64 sec mn hr mday mon year wday yday))
    (case c
      (97 (lci-wday-name s wday 0)) (65 (lci-wday-name s wday 1))                       ; a A
      ((98 104) (lci-mon-name s mon 0)) (66 (lci-mon-name s mon 1))                     ; b h B
      (99 (lci-wday-name s wday 0) (lci-put s 32) (lci-mon-name s mon 0) (lci-put s 32)  ; c
          (lci-num s mday 2 32) (lci-put s 32) (lci-conv s 84 tm) (lci-put s 32) (lci-num s year 4 48))
      (100 (lci-num s mday 2 48)) (101 (lci-num s mday 2 32))                           ; d e
      ((68 120) (lci-num s (+ mon 1) 2 48) (lci-put s 47) (lci-num s mday 2 48) (lci-put s 47)
       (lci-num s (mod year 100) 2 48))                                                 ; D x
      (70 (lci-num s year 4 48) (lci-put s 45) (lci-num s (+ mon 1) 2 48) (lci-put s 45) (lci-num s mday 2 48))
      (72 (lci-num s hr 2 48))                                                          ; H
      (73 (lci-num s (if (= (mod hr 12) 0) 12 (mod hr 12)) 2 48))                       ; I
      (106 (lci-num s (+ yday 1) 3 48))                                                 ; j
      (109 (lci-num s (+ mon 1) 2 48)) (77 (lci-num s mn 2 48))                         ; m M
      (110 (lci-put s 10)) (116 (lci-put s 9))                                          ; n t
      (112 (lci-put s (if (< hr 12) 65 80)) (lci-put s 77))                             ; p
      (114 (lci-conv s 73 tm) (lci-put s 58) (lci-num s mn 2 48) (lci-put s 58) (lci-num s sec 2 48)
           (lci-put s 32) (lci-conv s 112 tm))                                          ; r
      (82 (lci-num s hr 2 48) (lci-put s 58) (lci-num s mn 2 48))                       ; R
      (83 (lci-num s sec 2 48))                                                         ; S
      ((84 88) (lci-num s hr 2 48) (lci-put s 58) (lci-num s mn 2 48) (lci-put s 58) (lci-num s sec 2 48))
      (117 (lci-num s (if (= wday 0) 7 wday) 1 48)) (119 (lci-num s wday 1 48))          ; u w
      (121 (lci-num s (mod year 100) 2 48)) (89 (lci-num s year 1 48))                  ; y Y
      (122 (lci-put s 43) (lci-num s 0 4 48))                                           ; z: +0000
      (90 (lci-put s 85) (lci-put s 84) (lci-put s 67))                                 ; Z: UTC
      (37 (lci-put s 37))
      (otherwise (lci-put s 37) (lci-put s c))))
  nil)
(defhle "libSceLibcInternal" "strftime" :ret :usize :args ((s :addr) (max :usize) (fmt :addr) (tm :addr))
  (if (or (= s 0) (= max 0) (= fmt 0) (= tm 0))
      0
      (let ((f fmt))
        (declare (type u64 f))
        (setq *lci-out* 0 *lci-left* max)
        (loop while (and (> *lci-left* 0) (/= (mem-read 8 f) 0)) do
          (let ((c (mem-read 8 f)))
            (if (and (= c 37) (/= (mem-read 8 (+ f 1)) 0))
                (let ((k (mem-read 8 (+ f 1))))
                  ;; the E and O modifiers: the "C" locale's own forms
                  (when (and (or (= k 69) (= k 79)) (/= (mem-read 8 (+ f 2)) 0))
                    (setq f (+ f 1) k (mem-read 8 (+ f 1))))
                  (lci-conv s k tm)
                  (setq f (+ f 2)))
                (progn (lci-put s c) (setq f (+ f 1))))))
        (if (= *lci-left* 0)
            (progn (mem-write 8 s 0) 0)
            (progn (mem-write 8 (+ s *lci-out*) 0) *lci-out*)))))

(declaim (type u64 *lci-asc*))
(defparameter *lci-asc* 0)
(defun lci-asctime-buf (tm)
  "format struct tm at TM into a static 32-byte guest buffer -> its address, or 0"
  (declare (type u64 tm))
  (when (= *lci-asc* 0) (setq *lci-asc* (heap-alloc 32 16)))
  (if (or (= tm 0) (= *lci-asc* 0))
      0
      (progn (setq *lci-out* 0 *lci-left* 32)
             (lci-conv *lci-asc* 99 tm)
             (lci-put *lci-asc* 10)
             (mem-write 8 (+ *lci-asc* *lci-out*) 0)
             *lci-asc*)))
(defhle "libSceLibcInternal" "asctime" :ret :addr :args ((tm :addr)) (lci-asctime-buf tm))
(defhle "libSceLibcInternal" "ctime" :ret :addr :args ((pt :addr))
  (let ((tm (lci-gmtime pt))) (if (= tm 0) 0 (lci-asctime-buf tm))))

;;; ---- the rest -------------------------------------------------------------------------------------

;; setenv(name, value, overwrite) [POSIX]: EINVAL for no name, an empty one or one with '='; the
;; pairs kept here (64), a copy of each string from the heap; none is read back by a getenv of
;; ours yet
(defconstant +lci-envs+ 64)
(defparameter *lci-env-name* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *lci-env-val* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *lci-env-count* 0)
(defun lci-strdup (p)
  (declare (type u64 p))
  (let* ((n (cstr-len p #xFFFF)) (q (heap-alloc (+ n 1) 16)))
    (declare (type u64 n q))
    (when (/= q 0) (dotimes (i (+ n 1)) (mem-write 8 (+ q i) (mem-read 8 (+ p i)))))
    q))
(defun lci-streq (a b)
  (declare (type u64 a b))
  (let ((i 0) (same 2))
    (declare (type u64 i same))
    (loop while (= same 2) do
      (let ((x (mem-read 8 (+ a i))) (y (mem-read 8 (+ b i))))
        (cond ((/= x y) (setq same 0)) ((= x 0) (setq same 1)) (t (setq i (+ i 1))))))
    (= same 1)))
(defhle "libSceLibcInternal" "setenv" :ret :i32 :args ((name :addr) (val :addr) (overwrite :i32))
  (let ((bad (or (= name 0) (= (mem-read 8 name) 0))))
    (unless bad
      (let ((i 0)) (declare (type u64 i))
        (loop while (/= (mem-read 8 (+ name i)) 0) do
          (when (= (mem-read 8 (+ name i)) 61) (setq bad t))
          (setq i (+ i 1)))))
    (if bad
        (progn (set-errno 22) (wrap 64 -1))
        (let ((k -1))
          (declare (type (signed-byte 32) k))
          (dotimes (i *lci-env-count*) (when (lci-streq (aref *lci-env-name* i) name) (setq k i)))
          (cond ((and (>= k 0) (= (wrap 32 overwrite) 0)) 0)
                ((>= k 0) (setf (aref *lci-env-val* k) (lci-strdup (if (= val 0) name val))) 0)
                ((>= *lci-env-count* +lci-envs+) (set-errno 12) (wrap 64 -1))
                (t (setf (aref *lci-env-name* *lci-env-count*) (lci-strdup name)
                         (aref *lci-env-val* *lci-env-count*) (lci-strdup val))
                   (setq *lci-env-count* (+ *lci-env-count* 1))
                   0))))))
;; guest environment lookup and removal over the table setenv keeps (reads no host env)
(defhle "libSceLibcInternal" "getenv" :ret :addr :args ((name :addr))
  (if (= name 0)
      0
      (let ((r 0))
        (declare (type u64 r))
        (dotimes (i *lci-env-count*)
          (when (and (= r 0) (lci-streq (aref *lci-env-name* i) name))
            (setq r (aref *lci-env-val* i))))
        r)))
(defhle "libSceLibcInternal" "unsetenv" :ret :i32 :args ((name :addr))
  (let ((bad (or (= name 0) (= (mem-read 8 name) 0))))
    (unless bad
      (let ((i 0)) (declare (type u64 i))
        (loop while (/= (mem-read 8 (+ name i)) 0) do
          (when (= (mem-read 8 (+ name i)) 61) (setq bad t))
          (setq i (+ i 1)))))
    (if bad
        (progn (set-errno 22) (wrap 64 -1))
        (progn
          (dotimes (i *lci-env-count*)
            (when (lci-streq (aref *lci-env-name* i) name)
              (setq *lci-env-count* (- *lci-env-count* 1))
              (setf (aref *lci-env-name* i) (aref *lci-env-name* *lci-env-count*)
                    (aref *lci-env-val* i) (aref *lci-env-val* *lci-env-count*))
              (return)))
          0))))
;; fflush(FILE *): the HLE's streams keep nothing back -> 0
(defhle "libSceLibcInternal" "fflush" :ret :i32 :args ((f :addr)) 0)

;; _Execute_once(int *flag, func, arg): FUNC(0, ARG, &context) run when the flag is 0 (not done);
;; its result nonzero marks the flag done (1), zero leaves it 0 -> the result, or 1 when done before
(defhle "libSceLibcInternal" "_ZSt13_Execute_onceRSt9once_flagPFiPvS1_PS1_ES1_" :ret :i32 :args ((flag :addr) (fn :addr) (arg :addr))
  (cond ((or (= flag 0) (= fn 0)) 0)
        ((= (mem-read 32 flag :le) 1) 1)
        (t (mem-write 32 flag 2 :le)
           (let* ((top *stage-top*) (ctx (stage-alloc 8)))
             (mem-write 64 ctx 0 :le)
             (let ((r (wrap 32 (guest-call fn 0 arg ctx 0))))
               (setq *stage-top* top)
               (mem-write 32 flag (if (= r 0) 0 1) :le)
               r)))))

;; _init_env(params {int argc; pad; char *argv[]}) of the start-up: argc and argv kept
(defparameter *lci-argc* 0)
(defparameter *lci-argv* 0)
(defhle "libSceLibcInternal" "_init_env" :ret :void :args ((params :u64))
  (if (= params 0)
      (setq *lci-argc* 0 *lci-argv* 0)
      (setq *lci-argc* (mem-read 32 params :le) *lci-argv* (+ params 8)))
  (say 2 "libc: init_env argc " (udec *lci-argc*) " argv " (hex *lci-argv* 8))
  0)
;; catchReturnFromMain(status): logged; the start-up's exit follows
(defhle "libSceLibcInternal" "catchReturnFromMain" :ret :addr :args ((status :i32))
  (say 1 "libc: return from main = " (udec (wrap 32 status)))
  0)
