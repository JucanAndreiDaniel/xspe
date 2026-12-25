;;;; libcs.lisp - libc's bounds-checked functions (C11 Annex K) and others libSceAmpr shares
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The _s functions of [C11] Annex K the console's libc exports (strtok_s, wcscpy_s, wcstombs_s,
;;;; asctime_s, ctime_s) with their runtime-constraint handler, and localeconv, mbstowcs, _Sinh and
;;;; __udivti3. libSceAmpr exports the same functions under the same NIDs (ps5/hle/ampr2.lisp): its
;;;; forms call the helpers here, one mechanism for both. The facts are [ANYPS5]'s
;;;; core/libs/prx/libc: include/SonyCrt.hpp (SonyStrtokS, SonyCopyStringS, SonyFormatAsctime,
;;;; SonyAsctimeS, SonyCtimeS, SonyUdivti3), src/SonyCrt.cpp (the handler, SonyLocaleconv),
;;;; src/Multibyte.cpp (LocaleToWide, WideToLocaleChecked, EncodeUtf8), src/Math.cpp (SinhProduct,
;;;; _Sinh), core/libs/SceTypes.hpp (SonyLconv) and core/libs/prx/libSceAmpr/Export.cpp (its NIDs); no
;;;; code of theirs is taken. The console's wchar_t is 16 bits and the "C" locale's multibyte form is
;;;; UTF-8 of at most three bytes (a lead byte from #xF0 is invalid).
;;;;
;;;; A violated runtime constraint calls the handler set_constraint_handler_s set ([C11] K.3.6.1.1):
;;;; the default one (0 here) writes the message to stderr (said here); a guest function is called
;;;; synchronously (guest-call) with the message in a guest buffer of 64 bytes, a null pointer and the
;;;; errno, as AnyPS5's SonyInvokeConstraintHandler calls it. ignore_handler_s is an HLE function: the
;;;; guest's pointer to it is its thunk, which a guest-call reaches as well.

(in-package :os.orbis)

(declaim (type u64 *lcs-handler* *lcs-msg* *lcs-lconv* *lcs-tm*))
(defparameter *lcs-handler* 0)       ; set_constraint_handler_s's handler, 0 the default
(defparameter *lcs-msg* 0)           ; the message's guest buffer
(defparameter *lcs-lconv* 0)         ; localeconv's object
(defparameter *lcs-tm* 0)            ; ctime_s's struct tm
(defconstant +lcs-rsize-max+ #x1FFFFFFFFFFFFFFF)   ; RSIZE_MAX, SIZE_MAX >> 3

;;; ---- the runtime-constraint handler -------------------------------------------------------------

(defun lcs-msg-buf ()
  (when (= *lcs-msg* 0) (setq *lcs-msg* (heap-alloc 64 16)))
  *lcs-msg*)

;; (lcs-violation "message" errno): the handler called with the literal -> ERRNO
(defmacro lcs-violation (msg err)
  (let ((b (gensym "B")))
    `(progn
       (if (= *lcs-handler* 0)
           (say 1 "libc: " ,msg)
           (let ((,b (lcs-msg-buf)))
             (declare (type u64 ,b))
             (when (/= ,b 0)
               ,@(loop for c across msg for i from 0 collect `(mem-write 8 (+ ,b ,i) ,(char-code c)))
               (mem-write 8 (+ ,b ,(length msg)) 0)
               (guest-call *lcs-handler* ,b 0 ,err 0))))
       ,err)))

(defun lcs-set-handler (h)
  "set_constraint_handler_s (handler) -> the one before; a null handler is the default (AnyPS5's
   returns its default's address, here 0, which given back sets the default again)"
  (declare (type u64 h))
  (let ((old *lcs-handler*)) (setq *lcs-handler* h) old))

;;; ---- strtok_s ([C11] K.3.7.3.1) ------------------------------------------------------------------

(defun lcs-delim-p (dl c)
  "is C one of the delimiters at DL"
  (declare (type u64 dl c))
  (let ((k dl))
    (declare (type u64 k))
    (loop while (/= (mem-read 8 k) 0) do
      (when (= (mem-read 8 k) c) (return-from lcs-delim-p t))
      (setq k (+ k 1)))
    nil))

(defun lcs-strtok-s (str pmax dl ctx)
  "strtok_s (str, rsize_t *remaining, delimiters, char **context) -> the token, or 0"
  (declare (type u64 str pmax dl ctx))
  (when (or (= pmax 0) (= ctx 0) (= dl 0) (> (mem-read 64 pmax :le) +lcs-rsize-max+)
            (and (= str 0) (= (mem-read 64 ctx :le) 0)))
    (lcs-violation "strtok_s: bad argument" 22)
    (return-from lcs-strtok-s 0))
  (let ((s (if (= str 0) (mem-read 64 ctx :le) str)) (avail (mem-read 64 pmax :le)) (skip 0))
    (declare (type u64 s avail skip))
    (when (= avail 0) (lcs-violation "strtok_s: missing token" 22) (return-from lcs-strtok-s 0))
    ;; the delimiters before the token; *REMAINING runs out among them: no token
    (loop while (and (/= (mem-read 8 (+ s skip)) 0) (lcs-delim-p dl (mem-read 8 (+ s skip)))) do
      (setq skip (+ skip 1))
      (when (= skip avail) (lcs-violation "strtok_s: missing token" 22) (return-from lcs-strtok-s 0)))
    (let ((tok (+ s skip)) (left (- avail skip)) (len 0))
      (declare (type u64 tok left len))
      (mem-write 64 pmax left :le)
      (when (= (mem-read 8 tok) 0) (mem-write 64 ctx tok :le) (return-from lcs-strtok-s 0))
      (loop while (and (/= (mem-read 8 (+ tok len)) 0) (not (lcs-delim-p dl (mem-read 8 (+ tok len))))) do
        (setq len (+ len 1))
        (when (= len left) (lcs-violation "strtok_s: missing delimiter" 22) (return-from lcs-strtok-s 0)))
      (let ((next (+ tok len)))
        (declare (type u64 next))
        (mem-write 64 pmax (- left len) :le)
        (when (/= (mem-read 8 next) 0)
          (mem-write 8 next 0)
          (setq next (+ next 1))
          (mem-write 64 pmax (- left len 1) :le))
        (mem-write 64 ctx next :le)
        tok))))

;;; ---- wcscpy_s ([C11] K.3.9.2.1.1), wcstombs_s (K.3.6.5.2), mbstowcs (7.22.8.1) ------------------

(defun lcs-wcscpy-s (d size s)
  "wcscpy_s (u16 *dest, size, u16 *src) -> 0 or the errno; DEST emptied on an error past its own"
  (declare (type u64 d size s))
  (when (or (= d 0) (= size 0) (> size +lcs-rsize-max+))
    (return-from lcs-wcscpy-s (lcs-violation "wcscpy_s: bad destination argument" 22)))
  (when (= s 0)
    (mem-write 16 d 0 :le)
    (return-from lcs-wcscpy-s (lcs-violation "wcscpy_s: bad argument" 22)))
  (let ((n 0))
    (declare (type u64 n))
    (loop while (and (< n size) (/= (mem-read 16 (+ s (* 2 n)) :le) 0)) do (setq n (+ n 1)))
    (when (>= n size)
      (mem-write 16 d 0 :le)
      (return-from lcs-wcscpy-s (lcs-violation "wcscpy_s: buffer too small" 34)))
    (when (and (< d (+ s (* 2 (+ n 1)))) (< s (+ d (* 2 (+ n 1)))))
      (mem-write 16 d 0 :le)
      (return-from lcs-wcscpy-s (lcs-violation "wcscpy_s: buffer overlap" 22)))
    (dotimes (i n) (mem-write 16 (+ d (* 2 i)) (mem-read 16 (+ s (* 2 i)) :le) :le))
    (mem-write 16 (+ d (* 2 n)) 0 :le)
    0))

(defun lcs-utf8-len (c)
  (declare (type u64 c))
  (cond ((< c #x80) 1) ((< c #x800) 2) (t 3)))
(defun lcs-utf8-put (p c)
  "the UTF-8 bytes of the u16 C at P (a surrogate as it is, as EncodeUtf8 does)"
  (declare (type u64 p c))
  (cond ((< c #x80) (mem-write 8 p c))
        ((< c #x800) (mem-write 8 p (logior #xC0 (ash c -6))) (mem-write 8 (+ p 1) (logior #x80 (logand c 63))))
        (t (mem-write 8 p (logior #xE0 (ash c -12)))
           (mem-write 8 (+ p 1) (logior #x80 (logand (ash c -6) 63)))
           (mem-write 8 (+ p 2) (logior #x80 (logand c 63)))))
  nil)

(defun lcs-wcstombs-s (res d cap s lim)
  "wcstombs_s (size_t *result, dest, capacity, u16 *src, limit) -> 0 or the errno; *RESULT the bytes
   written without the NUL, or -1. With LIMIT below CAPACITY, a character past it ends the text (no
   error); one past CAPACITY is a violation. No destination: the length the whole text would take"
  (declare (type u64 res d cap s lim))
  (when (or (= res 0) (= s 0) (and (/= d 0) (or (= cap 0) (> cap +lcs-rsize-max+) (> lim +lcs-rsize-max+))))
    (when (and (/= d 0) (/= cap 0) (<= cap +lcs-rsize-max+)) (mem-write 8 d 0))
    (when (/= res 0) (mem-write 64 res #xFFFFFFFFFFFFFFFF :le))
    (return-from lcs-wcstombs-s (lcs-violation "wcstombs_s: bad argument" 22)))
  (when (and (= d 0) (/= cap 0))
    (mem-write 64 res #xFFFFFFFFFFFFFFFF :le)
    (return-from lcs-wcstombs-s (lcs-violation "wcstombs_s: bad argument" 22)))
  (let ((w s) (n 0) (stop (< lim cap)) (done nil))
    (declare (type u64 w n))
    (when (= d 0)
      (loop while (/= (mem-read 16 w :le) 0) do
        (setq n (+ n (lcs-utf8-len (mem-read 16 w :le))) w (+ w 2)))
      (mem-write 64 res n :le)
      (return-from lcs-wcstombs-s 0))
    (loop while (and (> lim 0) (not done)) do
      (let* ((c (mem-read 16 w :le)) (len (lcs-utf8-len c)))
        (declare (type u64 c len))
        (when (and (> len lim) stop) (setq done t))
        (when (and (not done) (or (> len lim) (> len cap)))
          (mem-write 8 d 0)
          (mem-write 64 res #xFFFFFFFFFFFFFFFF :le)
          (return-from lcs-wcstombs-s (lcs-violation "wcstombs_s: buffer overflow" 34)))
        (unless done
          (lcs-utf8-put (+ d n) c)
          (setq n (+ n len))
          (when (= c 0)
            (mem-write 64 res (- n 1) :le)
            (return-from lcs-wcstombs-s 0))
          (setq w (+ w 2) cap (- cap len))
          (when (= cap 0)
            (mem-write 8 d 0)
            (mem-write 64 res #xFFFFFFFFFFFFFFFF :le)
            (return-from lcs-wcstombs-s (lcs-violation "wcstombs_s: buffer overflow" 34)))
          (setq lim (- lim len)))))
    (mem-write 8 (+ d n) 0)
    (mem-write 64 res n :le)
    0))

(defun lcs-mbstowcs (d s n)
  "mbstowcs (u16 *dest, src, n): the UTF-8 text at SRC as u16s, to the NUL or N of them -> the count
   (without the NUL); no DEST: the whole text's; an invalid sequence: EILSEQ and -1"
  (declare (type u64 d s n))
  (when (= s 0) (return-from lcs-mbstowcs 0))
  (let ((p s) (k 0))
    (declare (type u64 p k))
    (loop while (or (= d 0) (< k n)) do
      (let* ((b (mem-read 8 p))
             (more (cond ((< b #x80) 0) ((= (logand b #xE0) #xC0) 1) ((= (logand b #xF0) #xE0) 2) (t 9)))
             (v (cond ((= more 1) (logand b #x1F)) ((= more 2) (logand b #x0F)) (t b))))
        (declare (type u64 b more v))
        (when (= more 9) (set-errno 86) (return-from lcs-mbstowcs #xFFFFFFFFFFFFFFFF))
        (dotimes (i more)
          (let ((c (mem-read 8 (+ p 1 i))))
            (when (/= (logand c #xC0) #x80) (set-errno 86) (return-from lcs-mbstowcs #xFFFFFFFFFFFFFFFF))
            (setq v (logior (ash v 6) (logand c 63)))))
        (when (/= d 0) (mem-write 16 (+ d (* 2 k)) v :le))
        (when (= v 0) (return-from lcs-mbstowcs k))
        (setq p (+ p 1 more) k (+ k 1))))
    k))

;;; ---- asctime_s ([C11] K.3.8.2.1), ctime_s (K.3.8.2.2): "Www Mmm dd hh:mm:ss yyyy\n" -----------

(defmacro lcs-name3 (i str)
  "the I-th three-letter name of STR, its bytes in one integer"
  `(case ,i
     ,@(loop for k below (floor (length str) 3)
             collect `(,k ,(+ (char-code (char str (* 3 k))) (ash (char-code (char str (+ (* 3 k) 1))) 8)
                              (ash (char-code (char str (+ (* 3 k) 2))) 16))))
     (otherwise #x3F3F3F)))
(defun lcs-put3 (p v) (declare (type u64 p v)) (dotimes (k 3) (mem-write 8 (+ p k) (logand (ash v (* -8 k)) 255))) nil)
(defun lcs-put2 (p v pad)
  "V (0..99) in two places: PAD the tens' character when V < 10"
  (declare (type u64 p v pad))
  (mem-write 8 p (if (< v 10) pad (+ 48 (floor v 10))))
  (mem-write 8 (+ p 1) (+ 48 (mod v 10)))
  nil)

(defun lcs-asctime (buf size tm ct)
  "the struct tm at TM as text into BUF -> 0, or EINVAL for a field out of range or SIZE under 26
   (CT 1: ctime_s's message)"
  (declare (type u64 buf size tm ct))
  (let ((sec (lci-s32 (mem-read 32 tm :le))) (mn (lci-s32 (mem-read 32 (+ tm 4) :le)))
        (hr (lci-s32 (mem-read 32 (+ tm 8) :le))) (mday (lci-s32 (mem-read 32 (+ tm 12) :le)))
        (mon (lci-s32 (mem-read 32 (+ tm 16) :le))) (y (+ (lci-s32 (mem-read 32 (+ tm 20) :le)) 1900))
        (wday (lci-s32 (mem-read 32 (+ tm 24) :le))) (yday (lci-s32 (mem-read 32 (+ tm 28) :le))))
    (declare (type (signed-byte 64) sec mn hr mday mon y wday yday))
    (when (or (< size 26) (< wday 0) (> wday 6) (< mon 0) (> mon 11) (< mday 1) (> mday 31) (< hr 0) (> hr 23)
              (< mn 0) (> mn 59) (< sec 0) (> sec 60) (< yday 0) (> yday 365) (< y 0) (> y 9999))
      (mem-write 8 buf 0)
      (return-from lcs-asctime
        (if (= ct 1) (lcs-violation "ctime_s: bad argument" 22) (lcs-violation "asctime_s: bad argument" 22))))
    (lcs-put3 buf (lcs-name3 wday "SunMonTueWedThuFriSat"))
    (mem-write 8 (+ buf 3) 32)
    (lcs-put3 (+ buf 4) (lcs-name3 mon "JanFebMarAprMayJunJulAugSepOctNovDec"))
    (mem-write 8 (+ buf 7) 32)
    (lcs-put2 (+ buf 8) (wrap 64 mday) 32)
    (mem-write 8 (+ buf 10) 32)
    (lcs-put2 (+ buf 11) (wrap 64 hr) 48) (mem-write 8 (+ buf 13) 58)
    (lcs-put2 (+ buf 14) (wrap 64 mn) 48) (mem-write 8 (+ buf 16) 58)
    (lcs-put2 (+ buf 17) (wrap 64 sec) 48) (mem-write 8 (+ buf 19) 32)
    (lcs-put2 (+ buf 20) (wrap 64 (floor y 100)) 48) (lcs-put2 (+ buf 22) (wrap 64 (mod y 100)) 48)
    (mem-write 8 (+ buf 24) 10) (mem-write 8 (+ buf 25) 0)
    0))

(defun lcs-asctime-s (buf size tm)
  "asctime_s (buffer, size, struct tm *) -> 0 or EINVAL"
  (declare (type u64 buf size tm))
  (cond ((or (= buf 0) (= size 0) (> size +lcs-rsize-max+)) (lcs-violation "asctime_s: bad destination argument" 22))
        ((= tm 0) (mem-write 8 buf 0) (lcs-violation "asctime_s: bad argument" 22))
        (t (lcs-asctime buf size tm 0))))

(defun lcs-ctime-s (buf size pt)
  "ctime_s (buffer, size, time_t *) -> 0 or EINVAL: localtime_s's fields (UTC: the offline console has
   no zone set, as libci.lisp's localtime) as asctime_s writes them"
  (declare (type u64 buf size pt))
  (cond ((or (= buf 0) (= size 0) (> size +lcs-rsize-max+)) (lcs-violation "ctime_s: bad destination argument" 22))
        ((or (< size 26) (= pt 0)) (mem-write 8 buf 0) (lcs-violation "ctime_s: bad argument" 22))
        (t (when (= *lcs-tm* 0) (setq *lcs-tm* (heap-alloc 64 16)))
           (if (or (= *lcs-tm* 0) (= (lci-fill-tm *lcs-tm* (sext 64 (mem-read 64 pt :le))) 1))
               (progn (mem-write 8 buf 0) 22)
               (lcs-asctime buf size *lcs-tm* 1)))))

;;; ---- localeconv ([C11] 7.11.2.1) ----------------------------------------------------------------
;;; The console's struct lconv (SonyLconv, #x90 bytes): seven monetary strings at 0, fourteen chars at
;;; #x38 (CHAR_MAX, 127), then decimal_point at #x48, grouping, thousands_sep, frac_grouping,
;;; frac_sep, false_text, true_text, no_text, yes_text. The "C" locale's: "." the decimal point,
;;; "false" and "true", the others empty. One object; its strings after it.

(defun lcs-localeconv ()
  (when (= *lcs-lconv* 0)
    (let ((p (heap-alloc #xA0 16)))
      (declare (type u64 p))
      (when (/= p 0)
        (dotimes (i #xA0) (mem-write 8 (+ p i) 0))
        ;; the strings: "" at #x90, "." at #x91, "false" at #x93, "true" at #x99
        (mem-write 8 (+ p #x91) 46)
        (mem-write 32 (+ p #x93) #x736C6166 :le) (mem-write 8 (+ p #x97) 101)
        (mem-write 32 (+ p #x99) #x65757274 :le)
        (dotimes (i 7) (mem-write 64 (+ p (* 8 i)) (+ p #x90) :le))
        (dotimes (i 14) (mem-write 8 (+ p #x38 i) 127))
        (dotimes (i 9) (mem-write 64 (+ p #x48 (* 8 i)) (+ p #x90) :le))
        (mem-write 64 (+ p #x48) (+ p #x91) :le)
        (mem-write 64 (+ p #x70) (+ p #x93) :le)
        (mem-write 64 (+ p #x78) (+ p #x99) :le)
        (setq *lcs-lconv* p))))
  *lcs-lconv*)

;;; ---- _Sinh, __udivti3 ----------------------------------------------------------------------------

(defun lcs-sinh (x)
  "sinh of the double of bits X: below 1 in size its series to x^17, else (e^x - e^-x) / 2"
  (declare (type u64 x))
  (if (< (logand x #x7FFFFFFFFFFFFFFF) #x3FF0000000000000)
      (let ((x2 (fmul :f64 :rne x x)) (term x) (sum x))
        (declare (type u64 x2 term sum))
        (dotimes (k 8)
          (setq term (fdiv :f64 :rne (fmul :f64 :rne term x2) (int-to-f :f64 :rne (* (+ (* 2 k) 2) (+ (* 2 k) 3)))))
          (setq sum (fadd :f64 :rne sum term)))
        sum)
      (let ((e (host-f64 exp x)))
        (fmul :f64 :rne #x3FE0000000000000 (fsub :f64 :rne e (fdiv :f64 :rne #x3FF0000000000000 e))))))

(defun lcs-sinh-product (x y)
  "_Sinh (x, y) -> y * sinh x (SinhProduct): a NaN argument itself; an infinity times a zero a NaN;
   from |x| 18.738 on, y * e^|x| / 2 with x's sign (e^|x| past the double's range is an infinity,
   where the console scales: *unverified* for |x| over 709). EDOM for a NaN made, ERANGE for an
   infinity made of finite arguments"
  (declare (type u64 x y))
  (let* ((ex (logand x #x7FFFFFFFFFFFFFFF)) (ey (logand y #x7FFFFFFFFFFFFFFF))
         (r (cond ((> ex #x7FF0000000000000) x)
                  ((> ey #x7FF0000000000000) y)
                  ((or (and (= ex #x7FF0000000000000) (= ey 0)) (and (= ex 0) (= ey #x7FF0000000000000)))
                   #x7FF8000000000000)
                  ((or (= ex 0) (= ey 0) (= ex #x7FF0000000000000) (= ey #x7FF0000000000000))
                   (fmul :f64 :rne x y))
                  ((< ex #x4032BCED916872B0) (fmul :f64 :rne y (lcs-sinh x)))   ; 18.738
                  (t (let ((v (fmul :f64 :rne #x3FE0000000000000 (fmul :f64 :rne y (host-f64 exp ex)))))
                       (if (logbitp 63 x) (logxor v #x8000000000000000) v))))))
    (declare (type u64 ex ey r))
    (let ((er (logand r #x7FFFFFFFFFFFFFFF)))
      (cond ((and (> er #x7FF0000000000000) (<= ex #x7FF0000000000000) (<= ey #x7FF0000000000000)) (set-errno 33))
            ((and (= er #x7FF0000000000000) (< ex #x7FF0000000000000) (< ey #x7FF0000000000000)) (set-errno 34))))
    r))

(defun lcs-udivti3 (lo hi dlo dhi)
  "the unsigned 128-bit quotient of (HI:LO) / (DHI:DLO) -> its low half, the high one in RDX; a zero
   divisor (AnyPS5 throws, the console's code faults) said, 0"
  (declare (type u64 lo hi dlo dhi))
  (let ((ql 0) (qh 0) (rl 0) (rh 0))
    (declare (type u64 ql qh rl rh))
    (if (and (= dlo 0) (= dhi 0))
        (say 1 "libc: __udivti3 by zero")
        (dotimes (i 128)
          (let* ((idx (- 127 i))
                 (bit (if (>= idx 64) (logand (ash hi (- 64 idx)) 1) (logand (ash lo (- idx)) 1)))
                 (carry (ash rh -63)))
            (setq rh (logior (wrap 64 (ash rh 1)) (ash rl -63)) rl (logior (wrap 64 (ash rl 1)) bit))
            (when (or (= carry 1) (> rh dhi) (and (= rh dhi) (>= rl dlo)))
              (let ((borrow (if (< rl dlo) 1 0)))
                (setq rl (wrap 64 (- rl dlo)) rh (wrap 64 (- rh dhi borrow))))
              (if (>= idx 64) (setq qh (logior qh (ash 1 (- idx 64)))) (setq ql (logior ql (ash 1 idx))))))))
    (setf (gpr 2) qh)
    ql))

;;; ---- libc's exports -----------------------------------------------------------------------------

(defhle "libc" "set_constraint_handler_s" :ret :addr :args ((handler :addr)) (lcs-set-handler handler))
(defhle "libc" "ignore_handler_s" :ret :void :args ((message :addr) (pointer :addr) (error :i32)) 0)
(defhle "libc" "abort_handler_s" :ret :void :args ((message :addr) (pointer :addr) (error :i32))
  (say 0 "libc: abort_handler_s: " (text (wrap 32 message) (if (= message 0) 0 (cstr-len (wrap 32 message) 128))))
  (setq *cpu-stopped* 1 *exit-code* 134)
  0)
(defhle "libc" "strtok_s" :ret :addr :args ((str :addr) (remaining :addr) (delimiters :addr) (context :addr))
  (lcs-strtok-s str remaining delimiters context))
(defhle "libc" "wcscpy_s" :ret :i32 :args ((dest :addr) (size :usize) (src :addr)) (lcs-wcscpy-s dest size src))
(defhle "libc" "wcstombs_s" :ret :i32
  :args ((result :addr) (destination :addr) (capacity :usize) (source :addr) (limit :usize))
  (lcs-wcstombs-s result destination capacity source limit))
(defhle "libc" "mbstowcs" :ret :usize :args ((dest :addr) (src :addr) (size :usize)) (lcs-mbstowcs dest src size))
(defhle "libc" "asctime_s" :ret :i32 :args ((buffer :addr) (size :usize) (time :addr)) (lcs-asctime-s buffer size time))
(defhle "libc" "ctime_s" :ret :i32 :args ((buffer :addr) (size :usize) (time :addr)) (lcs-ctime-s buffer size time))
(defhle "libc" "localeconv" :ret :addr :args () (lcs-localeconv))
(defhle "libc" "_Sinh" :ret :f64 :args ((x :f64) (y :f64)) (lcs-sinh-product x y))
;; unsigned __int128 (dividend, divisor): each in two registers, the quotient in RAX and RDX
(defhle "libc" "__udivti3" :ret :u64 :args ((lo :u64) (hi :u64) (dlo :u64) (dhi :u64)) (lcs-udivti3 lo hi dlo dhi))

;;; ---- additional C11 Annex K bounds-checked functions ([C11] K.3.5, K.3.7, K.3.9) -----------------

(defhle "libc" "memcpy_s" :ret :i32 :args ((d :addr) (dmax :usize) (s :addr) (n :usize))
  (cond ((or (= d 0) (> dmax +lcs-rsize-max+)) (lcs-violation "memcpy_s: bad destination" 22))
        ((or (= s 0) (> n +lcs-rsize-max+) (> n dmax) (and (< d (+ s n)) (< s (+ d n))))
         (guest-zero (wrap 32 d) dmax)
         (lcs-violation "memcpy_s: bad argument" 22))
        (t (guest-move (wrap 32 d) (wrap 32 s) n) 0)))
(defhle "libc" "memmove_s" :ret :i32 :args ((d :addr) (dmax :usize) (s :addr) (n :usize))
  (cond ((or (= d 0) (> dmax +lcs-rsize-max+)) (lcs-violation "memmove_s: bad destination" 22))
        ((or (= s 0) (> n +lcs-rsize-max+) (> n dmax))
         (guest-zero (wrap 32 d) dmax)
         (lcs-violation "memmove_s: bad argument" 22))
        (t (c-memmove d s n) 0)))
(defhle "libc" "memset_s" :ret :i32 :args ((d :addr) (dmax :usize) (c :i32) (n :usize))
  (cond ((or (= d 0) (> dmax +lcs-rsize-max+)) (lcs-violation "memset_s: bad destination" 22))
        ((or (> n +lcs-rsize-max+) (> n dmax))
         (dotimes (i dmax) (mem-write 8 (+ d i) (logand c 255)))
         (lcs-violation "memset_s: bad count" 22))
        (t (dotimes (i n) (mem-write 8 (+ d i) (logand c 255))) 0)))
(defhle "libc" "strcpy_s" :ret :i32 :args ((d :addr) (dmax :usize) (s :addr))
  (cond ((or (= d 0) (= dmax 0) (> dmax +lcs-rsize-max+)) (lcs-violation "strcpy_s: bad destination" 22))
        ((= s 0) (mem-write 8 d 0) (lcs-violation "strcpy_s: null source" 22))
        (t (let ((n (c-strnlen s dmax)))
             (cond ((>= n dmax) (mem-write 8 d 0) (lcs-violation "strcpy_s: buffer too small" 34))
                   ((and (< d (+ s n 1)) (< s (+ d n 1))) (mem-write 8 d 0) (lcs-violation "strcpy_s: overlap" 22))
                   (t (guest-move (wrap 32 d) (wrap 32 s) (+ n 1)) 0))))))
(defhle "libc" "strncpy_s" :ret :i32 :args ((d :addr) (dmax :usize) (s :addr) (n :usize))
  (cond ((or (= d 0) (= dmax 0) (> dmax +lcs-rsize-max+)) (lcs-violation "strncpy_s: bad destination" 22))
        ((or (= s 0) (> n +lcs-rsize-max+)) (mem-write 8 d 0) (lcs-violation "strncpy_s: bad argument" 22))
        (t (let ((k (c-strnlen s n)))
             (cond ((>= k dmax) (mem-write 8 d 0) (lcs-violation "strncpy_s: buffer too small" 34))
                   ((and (< d (+ s k)) (< s (+ d k 1))) (mem-write 8 d 0) (lcs-violation "strncpy_s: overlap" 22))
                   (t (guest-move (wrap 32 d) (wrap 32 s) k) (mem-write 8 (+ d k) 0) 0))))))
(defhle "libc" "strcat_s" :ret :i32 :args ((d :addr) (dmax :usize) (s :addr))
  (cond ((or (= d 0) (= dmax 0) (> dmax +lcs-rsize-max+)) (lcs-violation "strcat_s: bad destination" 22))
        ((= s 0) (mem-write 8 d 0) (lcs-violation "strcat_s: null source" 22))
        (t (let ((dl (c-strnlen d dmax)))
             (if (>= dl dmax)
                 (progn (mem-write 8 d 0) (lcs-violation "strcat_s: unterminated dest" 22))
                 (let ((sl (c-strnlen s (- dmax dl))))
                   (cond ((>= (+ dl sl) dmax) (mem-write 8 d 0) (lcs-violation "strcat_s: buffer too small" 34))
                         ((and (< d (+ s sl 1)) (< s (+ d dl sl 1)))
                          (mem-write 8 d 0) (lcs-violation "strcat_s: overlap" 22))
                         (t (guest-move (wrap 32 (+ d dl)) (wrap 32 s) (+ sl 1)) 0))))))))
(defhle "libc" "strncat_s" :ret :i32 :args ((d :addr) (dmax :usize) (s :addr) (n :usize))
  (cond ((or (= d 0) (= dmax 0) (> dmax +lcs-rsize-max+)) (lcs-violation "strncat_s: bad destination" 22))
        ((or (= s 0) (> n +lcs-rsize-max+)) (mem-write 8 d 0) (lcs-violation "strncat_s: bad argument" 22))
        (t (let ((dl (c-strnlen d dmax)))
             (if (>= dl dmax)
                 (progn (mem-write 8 d 0) (lcs-violation "strncat_s: unterminated dest" 22))
                 (let ((sl (c-strnlen s n)))
                   (cond ((>= (+ dl sl) dmax) (mem-write 8 d 0) (lcs-violation "strncat_s: buffer too small" 34))
                         ((and (< d (+ s sl)) (< s (+ d dl sl 1)))
                          (mem-write 8 d 0) (lcs-violation "strncat_s: overlap" 22))
                         (t (guest-move (wrap 32 (+ d dl)) (wrap 32 s) sl) (mem-write 8 (+ d dl sl) 0) 0))))))))
(defhle "libc" "strnlen_s" :ret :usize :args ((s :addr) (maxsize :usize))
  (if (= s 0) 0 (c-strnlen s maxsize)))
(defhle "libc" "wcsncpy_s" :ret :i32 :args ((d :addr) (dmax :usize) (s :addr) (n :usize))
  (cond ((or (= d 0) (= dmax 0) (> dmax +lcs-rsize-max+)) (lcs-violation "wcsncpy_s: bad destination" 22))
        ((or (= s 0) (> n +lcs-rsize-max+)) (mem-write 16 d 0 :le) (lcs-violation "wcsncpy_s: bad argument" 22))
        (t (let ((k 0))
             (declare (type u64 k))
             (loop while (and (< k n) (< k dmax) (/= (mem-read 16 (+ s (* 2 k)) :le) 0)) do (setq k (+ k 1)))
             (cond ((>= k dmax) (mem-write 16 d 0 :le) (lcs-violation "wcsncpy_s: buffer too small" 34))
                   ((and (< d (+ s (* 2 k))) (< s (+ d (* 2 (+ k 1)))))
                    (mem-write 16 d 0 :le) (lcs-violation "wcsncpy_s: overlap" 22))
                   (t (dotimes (i k) (mem-write 16 (+ d (* 2 i)) (mem-read 16 (+ s (* 2 i)) :le) :le))
                      (mem-write 16 (+ d (* 2 k)) 0 :le)
                      0))))))
(defhle "libc" "wcscat_s" :ret :i32 :args ((d :addr) (dmax :usize) (s :addr))
  (cond ((or (= d 0) (= dmax 0) (> dmax +lcs-rsize-max+)) (lcs-violation "wcscat_s: bad destination" 22))
        ((= s 0) (mem-write 16 d 0 :le) (lcs-violation "wcscat_s: null source" 22))
        (t (let ((dl 0))
             (declare (type u64 dl))
             (loop while (and (< dl dmax) (/= (mem-read 16 (+ d (* 2 dl)) :le) 0)) do (setq dl (+ dl 1)))
             (if (>= dl dmax)
                 (progn (mem-write 16 d 0 :le) (lcs-violation "wcscat_s: unterminated dest" 22))
                 (let ((sl 0) (rem (- dmax dl)))
                   (declare (type u64 sl rem))
                   (loop while (and (< sl rem) (/= (mem-read 16 (+ s (* 2 sl)) :le) 0)) do (setq sl (+ sl 1)))
                   (cond ((>= sl rem) (mem-write 16 d 0 :le) (lcs-violation "wcscat_s: buffer too small" 34))
                         ((and (< d (+ s (* 2 (+ sl 1)))) (< s (+ d (* 2 (+ dl sl 1)))))
                          (mem-write 16 d 0 :le) (lcs-violation "wcscat_s: overlap" 22))
                         (t (dotimes (i (+ sl 1)) (mem-write 16 (+ d (* 2 (+ dl i))) (mem-read 16 (+ s (* 2 i)) :le) :le))
                            0))))))))
(defhle "libc" "wcsnlen_s" :ret :usize :args ((s :addr) (maxsize :usize))
  (if (= s 0)
      0
      (let ((n 0))
        (declare (type u64 n))
        (loop while (and (< n maxsize) (/= (mem-read 16 (+ s (* 2 n)) :le) 0)) do (setq n (+ n 1)))
        n)))
(defhle "libc" "sprintf_s" :ret :i32 :args ((buf :addr) (n :usize) (f :addr)) :variadic 1
  (cond ((or (= buf 0) (= f 0) (= n 0) (> n +lcs-rsize-max+))
         (when (and (/= buf 0) (> n 0) (<= n +lcs-rsize-max+)) (mem-write 8 buf 0))
         (lcs-violation "sprintf_s: bad argument" 22)
         0)
        (t (va-from-regs cpu 3)
           (let ((r (fo-to-buffer buf n f)))
             (if (>= r n) (progn (mem-write 8 buf 0) (lcs-violation "sprintf_s: buffer too small" 34) 0) r)))))
(defhle "libc" "vsprintf_s" :ret :i32 :args ((buf :addr) (n :usize) (f :addr) (va :addr))
  (cond ((or (= buf 0) (= f 0) (= n 0) (> n +lcs-rsize-max+))
         (when (and (/= buf 0) (> n 0) (<= n +lcs-rsize-max+)) (mem-write 8 buf 0))
         (lcs-violation "vsprintf_s: bad argument" 22)
         0)
        (t (va-from-list va)
           (let ((r (fo-to-buffer buf n f)))
             (if (>= r n) (progn (mem-write 8 buf 0) (lcs-violation "vsprintf_s: buffer too small" 34) 0) r)))))
(defhle "libc" "snprintf_s" :ret :i32 :args ((buf :addr) (n :usize) (f :addr)) :variadic 1
  (cond ((or (= buf 0) (= f 0) (= n 0) (> n +lcs-rsize-max+))
         (when (and (/= buf 0) (> n 0) (<= n +lcs-rsize-max+)) (mem-write 8 buf 0))
         (lcs-violation "snprintf_s: bad argument" 22)
         (wrap 64 -1))
        (t (va-from-regs cpu 3) (fo-to-buffer buf n f))))
(defhle "libc" "vsnprintf_s" :ret :i32 :args ((buf :addr) (n :usize) (f :addr) (va :addr))
  (cond ((or (= buf 0) (= f 0) (= n 0) (> n +lcs-rsize-max+))
         (when (and (/= buf 0) (> n 0) (<= n +lcs-rsize-max+)) (mem-write 8 buf 0))
         (lcs-violation "vsnprintf_s: bad argument" 22)
         (wrap 64 -1))
        (t (va-from-list va) (fo-to-buffer buf n f))))
