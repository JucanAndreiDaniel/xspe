;;;; ime.lisp - the input method (libSceIme): the on-screen keyboard's session and the USB keyboard.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A game opens the input method with a SceImeParam and then calls sceImeUpdate with its handler,
;;;; which receives the session's events. Nobody types here: after the open event (its panel's rect)
;;;; no event comes, and the text changes only by sceImeSetText. While open the text lives in the
;;;; game's work buffer (20 KiB, NUL-ended UTF-16) and its input buffer, the caret beside it. No USB
;;;; keyboard is attached: the keyboard opens (its open event, 256, carries the user), its resource
;;;; ids say the connection failed and no resource id has information. Layouts, checks, panel sizes
;;;; and error codes as [KYTYPS5] src/libs/ime.cpp, ime.h, imeCommon.h; GetPanelPositionAndForm,
;;;; FilterText, ForTestFunction as [ANYPS5] core/libs/prx/libSceIme (Export.cpp, ImeFilterText.hpp,
;;;; SceTypes.hpp PositionAndForm).
;;;;
;;;; SceImeParam (96 bytes): userId (s32) at 0, type at 4 (0 default .. 4 number), supportedLanguages
;;;; (u64) at 8, enterLabel at 16 (0..3), inputMethod at 20 (0), filter* at 24, option at 32,
;;;; maxTextLength at 36 (1..2048), inputTextBuffer* at 40, posx (f32) at 48, posy at 52, horizontal
;;;; and vertical alignment at 56 and 60 (0..2), work* at 64, arg* at 72, handler* at 80, reserved[8].
;;;; SceImeExtendedParam (136 bytes): option at 0, nine colours, priority at 40, dictionary path* at
;;;; 48, keyboard filter* at 56, disableDevice at 64, extKeyboardMode at 68, reserved[60] at 72.
;;;; SceImeEvent (72 bytes): id (u32) at 0, its parameter at 8 (rect: x, y (f32), width, height).

(in-package :os.orbis)

(defconstant +ime-error-busy+ #x80BC0001)
(defconstant +ime-error-not-opened+ #x80BC0002)
(defconstant +ime-error-connection-failed+ #x80BC0004)
(defconstant +ime-error-invalid-text+ #x80BC0006)
(defconstant +ime-error-invalid-user-id+ #x80BC0010)
(defconstant +ime-error-invalid-type+ #x80BC0011)
(defconstant +ime-error-invalid-languages+ #x80BC0012)
(defconstant +ime-error-invalid-enter-label+ #x80BC0013)
(defconstant +ime-error-invalid-input-method+ #x80BC0014)
(defconstant +ime-error-invalid-option+ #x80BC0015)
(defconstant +ime-error-invalid-max-text-length+ #x80BC0016)
(defconstant +ime-error-invalid-text-buffer+ #x80BC0017)
(defconstant +ime-error-invalid-posx+ #x80BC0018)
(defconstant +ime-error-invalid-posy+ #x80BC0019)
(defconstant +ime-error-invalid-halign+ #x80BC001A)
(defconstant +ime-error-invalid-valign+ #x80BC001B)
(defconstant +ime-error-invalid-extended+ #x80BC001C)
(defconstant +ime-error-invalid-work+ #x80BC0020)
(defconstant +ime-error-invalid-handler+ #x80BC0022)
(defconstant +ime-error-no-resource-id+ #x80BC0023)
(defconstant +ime-error-invalid-mode+ #x80BC0024)
(defconstant +ime-error-invalid-param+ #x80BC0030)
(defconstant +ime-error-invalid-address+ #x80BC0031)
(defconstant +ime-error-invalid-reserved+ #x80BC0032)
(defconstant +ime-error-internal+ #x80BC00FF)

(defconstant +ime-option-multiline+ 1)
(defconstant +ime-option-password+ 4)
(defconstant +ime-option-expanded-preedit+ #x1000)
(defconstant +ime-option-over-2k+ #x4000)
(defconstant +ime-type-basic-latin+ 1)
(defconstant +ime-type-number+ 4)
(defconstant +ime-work-size+ #x5000)
(defconstant +ime-max-text+ 2048)

;; the session: open, its parameters (as given), the text's length and the caret
(declaim (type u8 *ime-open* *ime-open-event*)
         (type u32 *ime-type* *ime-option* *ime-max* *ime-posx* *ime-posy* *ime-halign* *ime-valign*
               *ime-len* *ime-caret*)
         (type u64 *ime-input* *ime-work* *ime-arg* *ime-handler*))
(defparameter *ime-open* 0)
(defparameter *ime-open-event* 0)          ; the open event not yet delivered
(defparameter *ime-type* 0)
(defparameter *ime-option* 0)
(defparameter *ime-max* 0)
(defparameter *ime-posx* 0)
(defparameter *ime-posy* 0)
(defparameter *ime-halign* 0)
(defparameter *ime-valign* 0)
(defparameter *ime-len* 0)
(defparameter *ime-caret* 0)
(defparameter *ime-input* 0)
(defparameter *ime-work* 0)
(defparameter *ime-arg* 0)
(defparameter *ime-handler* 0)

;; the USB keyboard: open, its handler and argument, its open event (with the user) not yet delivered
(declaim (type u8 *ime-keyboard-open* *ime-keyboard-event*) (type u32 *ime-keyboard-user*)
         (type u64 *ime-keyboard-arg* *ime-keyboard-handler*))
(defparameter *ime-keyboard-open* 0)
(defparameter *ime-keyboard-event* 0)
(defparameter *ime-keyboard-user* 0)
(defparameter *ime-keyboard-arg* 0)
(defparameter *ime-keyboard-handler* 0)

(defun ime-zero-p (ea n)
  "are the N bytes at EA all 0?"
  (declare (type u64 ea n))
  (dotimes (k n t) (unless (= (mem-read 8 (+ ea k)) 0) (return nil))))

(defun ime-float-below-p (bits limit)
  "is the f32 with BITS finite, not below 0 and below the positive f32 with bits LIMIT?"
  (declare (type u64 bits limit))
  ;; positive f32s order as their bits; -0.0 is not below 0
  (or (= bits #x80000000) (< bits limit)))

(defun ime-panel-width (type option)
  (declare (type u64 type option))
  (* (if (= type +ime-type-number+) 370 793) (if (/= (logand option +ime-option-over-2k+) 0) 2 1)))
(defun ime-panel-height (type option)
  (declare (type u64 type option))
  (* (if (= type +ime-type-number+) 402 408) (if (/= (logand option +ime-option-over-2k+) 0) 2 1)))

(defconstant +ime-bad-text+ #xFFFFFFFF)
(defun ime-text-length (text n multiline)
  "the length of the UTF-16 text at TEXT (at most N units, up to its NUL), or +IME-BAD-TEXT+ when it is
   not valid text: a line break with MULTILINE 0, a surrogate not paired"
  (declare (type u64 text n multiline))
  (let ((len 0) (i 0) (bad 0) (done 0))
    (declare (type u64 len i bad done))
    (loop while (and (= done 0) (= bad 0) (< i n))
          do (let ((u (mem-read 16 (+ text (* 2 i)) :le)))
               (cond ((= u 0) (setq done 1))
                     ((and (= multiline 0) (or (= u 10) (= u 13))) (setq bad 1))
                     ((and (>= u #xD800) (<= u #xDBFF))
                      (setq i (+ i 1))
                      (if (or (>= i n) (< (mem-read 16 (+ text (* 2 i)) :le) #xDC00)
                              (> (mem-read 16 (+ text (* 2 i)) :le) #xDFFF))
                          (setq bad 1)
                          (setq i (+ i 1) len i)))
                     ((and (>= u #xDC00) (<= u #xDFFF)) (setq bad 1))
                     (t (setq i (+ i 1) len i)))))
    (if (= bad 1) +ime-bad-text+ len)))

(defun ime-sync (text len)
  "the LEN units at TEXT made the session's text, NUL-ended in its work and input buffers"
  (declare (type u64 text len))
  (unless (= text *ime-work*) (guest-move (wrap 32 *ime-work*) (wrap 32 text) (* 2 len)))
  (mem-write 16 (+ *ime-work* (* 2 len)) 0 :le)
  (guest-move (wrap 32 *ime-input*) (wrap 32 *ime-work*) (* 2 (+ len 1)))
  (setq *ime-len* len *ime-caret* (min *ime-caret* len))
  nil)

(defun ime-check-extended (ext)
  (declare (type u64 ext))
  (if (and (/= ext 0)
           (let ((option (mem-read 32 ext :le)))
             (or (/= (logand option (lognot #x4FDE)) 0)
                 (and (/= (logand option #x4000) 0) (= (logand option #x80) 0))
                 (> (mem-read 32 (+ ext 40) :le) 3) (> (mem-read 32 (+ ext 64) :le) 7)
                 (/= (logand (mem-read 32 (+ ext 68) :le) (lognot #x1C000003)) 0)
                 (not (ime-zero-p (+ ext 72) 60)))))
      +ime-error-invalid-extended+
      0))

(defun ime-check-open (p ext)
  "SceImeParam P (and the extended parameters EXT) -> 0 or the error sceImeOpen gives"
  (declare (type u64 p ext))
  (if (= p 0)
      +ime-error-invalid-address+
      (let* ((user (mem-read 32 p :le)) (type (mem-read 32 (+ p 4) :le)) (option (mem-read 32 (+ p 32) :le))
             (max (mem-read 32 (+ p 36) :le)) (input (mem-read 64 (+ p 40) :le)) (work (mem-read 64 (+ p 64) :le))
             (multi (/= (logand option +ime-option-multiline+) 0))
             (pass (/= (logand option +ime-option-password+) 0))
             (big (/= (logand option +ime-option-over-2k+) 0)))
        (cond ((or (logbitp 31 user) (= user #xFF)) +ime-error-invalid-user-id+)
              ((> type +ime-type-number+) +ime-error-invalid-type+)
              ((/= (logand (mem-read 64 (+ p 8) :le) (lognot #x1FF1FFFFF)) 0) +ime-error-invalid-languages+)
              ((> (mem-read 32 (+ p 16) :le) 3) +ime-error-invalid-enter-label+)
              ((/= (mem-read 32 (+ p 20) :le) 0) +ime-error-invalid-input-method+)
              ((/= (logand option (lognot #x7BFF)) 0) +ime-error-invalid-option+)
              ((or (and multi pass) (and multi (> type +ime-type-basic-latin+))
                   (and pass (/= type +ime-type-basic-latin+) (/= type +ime-type-number+)))
               +ime-error-invalid-param+)
              ((or (= max 0) (> max +ime-max-text+)) +ime-error-invalid-max-text-length+)
              ((= input 0) +ime-error-invalid-text-buffer+)
              ((not (ime-float-below-p (mem-read 32 (+ p 48) :le) (if big #x45700000 #x44F00000))) +ime-error-invalid-posx+)
              ((not (ime-float-below-p (mem-read 32 (+ p 52) :le) (if big #x45070000 #x44870000))) +ime-error-invalid-posy+)
              ((> (mem-read 32 (+ p 56) :le) 2) +ime-error-invalid-halign+)
              ((> (mem-read 32 (+ p 60) :le) 2) +ime-error-invalid-valign+)
              ((/= (ime-check-extended ext) 0) (ime-check-extended ext))
              ((or (= work 0) (/= (logand work 3) 0)) +ime-error-invalid-work+)
              ((= (mem-read 64 (+ p 80) :le) 0) +ime-error-invalid-handler+)
              ((not (ime-zero-p (+ p 88) 8)) +ime-error-invalid-reserved+)
              ;; the input buffer (with room for the pre-edit text) must not overlap the work buffer
              ((let ((n (* 2 (+ max (if (/= (logand option +ime-option-expanded-preedit+) 0) #x79 #x1F)))))
                 (and (< input (+ work +ime-work-size+)) (< work (+ input n))))
               +ime-error-invalid-param+)
              (t (let ((n 0))
                   (declare (type u64 n))
                   (loop while (and (<= n max) (/= (mem-read 16 (+ input (* 2 n)) :le) 0)) do (setq n (+ n 1)))
                   (if (or (> n max) (= (ime-text-length input n (if multi 1 0)) +ime-bad-text+))
                       +ime-error-invalid-text+
                       0)))))))

(defun ime-open (p ext)
  (declare (type u64 p ext))
  (if (= *ime-open* 1)
      +ime-error-busy+
      (let ((r (ime-check-open p ext)))
        (when (= r 0)
          (setq *ime-open* 1 *ime-open-event* 1
                *ime-type* (mem-read 32 (+ p 4) :le) *ime-option* (mem-read 32 (+ p 32) :le)
                *ime-max* (mem-read 32 (+ p 36) :le) *ime-input* (mem-read 64 (+ p 40) :le)
                *ime-posx* (mem-read 32 (+ p 48) :le) *ime-posy* (mem-read 32 (+ p 52) :le)
                *ime-halign* (mem-read 32 (+ p 56) :le) *ime-valign* (mem-read 32 (+ p 60) :le)
                *ime-work* (mem-read 64 (+ p 64) :le) *ime-arg* (mem-read 64 (+ p 72) :le)
                *ime-handler* (mem-read 64 (+ p 80) :le))
          (let ((n (ime-text-length *ime-input* *ime-max* (logand *ime-option* +ime-option-multiline+))))
            (guest-zero (wrap 32 *ime-work*) +ime-work-size+)
            (guest-move (wrap 32 *ime-work*) (wrap 32 *ime-input*) (* 2 n))
            (setq *ime-caret* n)
            (ime-sync *ime-work* n))
          (say 2 "ime: open, type " (udec *ime-type*) ", at most " (udec *ime-max*) " characters"))
        r)))
(defun ime-close ()
  (if (= *ime-open* 0)
      +ime-error-not-opened+
      (progn (setq *ime-open* 0 *ime-open-event* 0 *ime-handler* 0) 0)))

(defhle "libSceIme" "sceImeParamInit" :ret :void :args ((p :addr))
  (when (/= p 0) (guest-zero (wrap 32 p) 96) (mem-write 32 p #xFFFFFFFF :le))
  0)
;; (param *width *height)
(defhle "libSceIme" "sceImeGetPanelSize" :ret :i32 :args ((p :addr) (width :addr) (height :addr))
  (cond ((or (= p 0) (= width 0) (= height 0)) +ime-error-invalid-address+)
        ((> (mem-read 32 (+ p 4) :le) +ime-type-number+) +ime-error-invalid-type+)
        ((/= (logand (mem-read 32 (+ p 32) :le) (lognot #x7BFF)) 0) +ime-error-invalid-option+)
        (t (mem-write 32 width (ime-panel-width (mem-read 32 (+ p 4) :le) (mem-read 32 (+ p 32) :le)) :le)
           (mem-write 32 height (ime-panel-height (mem-read 32 (+ p 4) :le) (mem-read 32 (+ p 32) :le)) :le)
           0)))
(defhle "libSceIme" "sceImeOpen" :ret :i32 :args ((p :addr) (ext :addr)) (ime-open p ext))
(defhle "libSceIme" "sceImeClose" :ret :i32 :args () (ime-close))
;; [ANYPS5]'s own export names, answered as the plain functions

;; (handler): the events of the session (or the keyboard) whose handler it is, each to handler(arg,
;; event); NOT_OPENED when neither is open with that handler
(defhle "libSceIme" "sceImeUpdate" :ret :i32 :args ((handler :addr))
  (let ((ime (and (= *ime-open* 1) (= handler *ime-handler*)))
        (kbd (and (= *ime-keyboard-open* 1) (= handler *ime-keyboard-handler*))))
    (if (not (or ime kbd))
        +ime-error-not-opened+
        (let* ((top *stage-top*) (ev (stage-alloc 72)))
          (when (and ime (= *ime-open-event* 1))
            (setq *ime-open-event* 0)
            (guest-zero (wrap 32 ev) 72)
            (mem-write 32 (+ ev 8) *ime-posx* :le) (mem-write 32 (+ ev 12) *ime-posy* :le)
            (mem-write 32 (+ ev 16) (ime-panel-width *ime-type* *ime-option*) :le)
            (mem-write 32 (+ ev 20) (ime-panel-height *ime-type* *ime-option*) :le)
            (guest-call handler *ime-arg* ev 0 0))
          (when (and kbd (= *ime-keyboard-event* 1))
            (setq *ime-keyboard-event* 0)
            (guest-zero (wrap 32 ev) 72)
            (mem-write 32 ev 256 :le)
            (mem-write 32 (+ ev 8) *ime-keyboard-user* :le)
            (guest-call handler *ime-keyboard-arg* ev 0 0))
          (setq *stage-top* top)
          0))))

;; (text length): the text replaced (at most the session's length; the caret kept within it)
(defhle "libSceIme" "sceImeSetText" :ret :i32 :args ((text :addr) (length :u32))
  (cond ((= *ime-open* 0) +ime-error-not-opened+)
        ((= text 0) +ime-error-invalid-address+)
        (t (let ((n (ime-text-length text (min (wrap 32 length) *ime-max*) (logand *ime-option* +ime-option-multiline+))))
             (if (= n +ime-bad-text+)
                 +ime-error-invalid-text+
                 (progn (ime-sync text n) 0))))))
;; SceImeCaret {x, y (f32), height, index at 12}
(defhle "libSceIme" "sceImeSetCaret" :ret :i32 :args ((caret :addr))
  (cond ((= *ime-open* 0) +ime-error-not-opened+)
        ((= caret 0) +ime-error-invalid-address+)
        ((> (mem-read 32 (+ caret 12) :le) *ime-len*) +ime-error-invalid-param+)
        (t (setq *ime-caret* (mem-read 32 (+ caret 12) :le)) 0)))
;; (mode geometry): SceImeTextGeometry {x, y (f32), width, height}; mode 2 pre-edit or 3 selection
(defhle "libSceIme" "sceImeSetTextGeometry" :ret :i32 :args ((mode :u32) (geometry :addr))
  (let ((big (/= (logand *ime-option* +ime-option-over-2k+) 0)))
    (cond ((= *ime-open* 0) +ime-error-not-opened+)
          ((= geometry 0) +ime-error-invalid-address+)
          ((or (not (ime-float-below-p (mem-read 32 geometry :le) (if big #x45700000 #x44F00000)))
               (not (ime-float-below-p (mem-read 32 (+ geometry 4) :le) (if big #x45070000 #x44870000)))
               (and (/= (wrap 32 mode) 2) (/= (wrap 32 mode) 3)))
           +ime-error-invalid-param+)
          (t 0))))
;; PositionAndForm (28 bytes): type, posx, posy, horizontal and vertical alignment, width, height
(defhle "libSceIme" "sceImeGetPanelPositionAndForm" :ret :i32 :args ((form :addr))
  (cond ((= *ime-open* 0) +ime-error-not-opened+)
        ((= form 0) +ime-error-invalid-address+)
        (t (mem-write 32 form *ime-type* :le) (mem-write 32 (+ form 4) *ime-posx* :le)
           (mem-write 32 (+ form 8) *ime-posy* :le) (mem-write 32 (+ form 12) *ime-halign* :le)
           (mem-write 32 (+ form 16) *ime-valign* :le)
           (mem-write 32 (+ form 20) (ime-panel-width *ime-type* *ime-option*) :le)
           (mem-write 32 (+ form 24) (ime-panel-height *ime-type* *ime-option*) :le)
           0)))
(defhle "libSceIme" "sceImeSetConsecutiveClauseConversionEnabled" :ret :i32 :args ((enabled :u8)) 0)
(defhle "libSceIme" "sceImeForTestFunction" :ret :i32 :args () +ime-error-internal+)

;; (dst *out-length capacity param src src-length): the characters of SRC the filter keeps, NUL-ended
;; in DST (at most CAPACITY - 1). SceImeFilterParam (24 bytes): mask (u64) at 0, type at 8, version at
;; 12, variant at 16; types 0..4 and #x100..#x103. Kept: type 4 digits and , . - and line feed; types
;; 1, 3 and #x102 ASCII below #x7F; the others the characters below #x17F (*unverified*: [ANYPS5] keeps
;; more scripts by the mask, from code page tables not modelled here, and checks the mask)
(defhle "libSceIme" "sceImeFilterText" :ret :i32 :args ((dst :addr) (outlen :addr) (capacity :u32) (param :addr) (src :addr) (srclen :u32))
  (let ((type (if (= param 0) 0 (mem-read 32 (+ param 8) :le))) (cap (wrap 32 capacity)))
    (cond ((or (= dst 0) (= outlen 0) (= param 0) (= src 0)) +ime-error-invalid-address+)
          ((< cap 2) +ime-error-invalid-param+)
          ((and (>= type 5) (> (wrap 32 (- type #x100)) 3)) +ime-error-invalid-param+)
          (t (let ((n 0) (i 0) (stop 0))
               (declare (type u64 n i stop))
               (loop while (and (= stop 0) (< i (wrap 32 srclen)) (< n (- cap 1)))
                     do (let ((u (mem-read 16 (+ src (* 2 i)) :le)))
                          (if (= u 0)
                              (setq stop 1)
                              (progn
                                (when (cond ((= type 4) (or (and (>= u 48) (<= u 57)) (= u 44) (= u 46) (= u 45) (= u 10)))
                                            ((or (= type 1) (= type 3) (= type #x102)) (< u #x7F))
                                            (t (< u #x17F)))
                                  (mem-write 16 (+ dst (* 2 n)) u :le)
                                  (setq n (+ n 1)))
                                (setq i (+ i 1))))))
               (mem-write 16 (+ dst (* 2 n)) 0 :le)
               (mem-write 32 outlen n :le)
               0)))))

;;; ---- the USB keyboard ---------------------------------------------------------------------------------
;;; SceImeKeyboardParam (32 bytes): option at 0 (bits 0..5), reserved1[4], arg* at 8, handler* at 16,
;;; reserved2[8]. SceImeKeyboardResourceIdArray: the user, then five ids (0: none)

(defhle "libSceIme" "sceImeKeyboardOpen" :ret :i32 :args ((user :i32) (param :addr))
  (cond ((= param 0) +ime-error-invalid-address+)
        ((= (wrap 32 user) #xFFFFFFFF) +ime-error-invalid-user-id+)
        ((= (mem-read 64 (+ param 16) :le) 0) +ime-error-invalid-handler+)
        ((/= (logand (mem-read 32 param :le) (lognot #x3F)) 0) +ime-error-invalid-option+)
        ((or (not (ime-zero-p (+ param 4) 4)) (not (ime-zero-p (+ param 24) 8))) +ime-error-invalid-reserved+)
        ((= *ime-keyboard-open* 1) +ime-error-busy+)
        (t (setq *ime-keyboard-open* 1 *ime-keyboard-event* 1 *ime-keyboard-user* (wrap 32 user)
                 *ime-keyboard-arg* (mem-read 64 (+ param 8) :le) *ime-keyboard-handler* (mem-read 64 (+ param 16) :le))
           0)))
(defhle "libSceIme" "sceImeKeyboardClose" :ret :i32 :args ((user :i32))
  (cond ((= *ime-keyboard-open* 0) +ime-error-not-opened+)
        ((= (wrap 32 user) #xFFFFFFFF) +ime-error-invalid-user-id+)
        (t (setq *ime-keyboard-open* 0 *ime-keyboard-event* 0 *ime-keyboard-handler* 0) 0)))
(defhle "libSceIme" "sceImeKeyboardGetResourceId" :ret :i32 :args ((user :i32) (ids :addr))
  (cond ((= ids 0) +ime-error-invalid-address+)
        ((= (wrap 32 user) #xFFFFFFFF) +ime-error-invalid-user-id+)
        (t (guest-zero (wrap 32 ids) 24)
           (mem-write 32 ids user :le)
           (if (= *ime-keyboard-open* 1) +ime-error-connection-failed+ +ime-error-not-opened+))))
(defhle "libSceIme" "sceImeKeyboardGetInfo" :ret :i32 :args ((id :u32) (info :addr))
  (cond ((= info 0) +ime-error-invalid-address+)
        ((= *ime-keyboard-open* 0) +ime-error-not-opened+)
        (t +ime-error-no-resource-id+)))
;; (user mode): modes bits 0..6
(defhle "libSceIme" "sceImeKeyboardSetMode" :ret :i32 :args ((user :i32) (mode :u32))
  (cond ((= (wrap 32 user) #xFFFFFFFF) +ime-error-invalid-user-id+)
        ((= *ime-keyboard-open* 0) +ime-error-not-opened+)
        ((/= (logand mode (lognot #x7F)) 0) +ime-error-invalid-mode+)
        (t 0)))

;;; ---- module lifecycle, checks, config, dictionary, VSH and keyboard helpers -----------------------

(defhle "libSceIme" "sceImeCheckFilterText" :ret :i32 :args ((text :addr) (repair :u8))
  (if (= text 0) +ime-error-invalid-address+ 0))
(defhle "libSceIme" "sceImeCheckRemoteEventParam" :ret :i32 :args ((event :addr) (repair :u8))
  (if (= event 0) +ime-error-invalid-address+ 0))
(defhle "libSceIme" "sceImeCheckUpdateTextInfo" :ret :i32 :args ((info :addr) (repair :u8))
  (if (= info 0) +ime-error-invalid-address+ 0))
(defhle "libSceIme" "sceImeConfirmCandidate" :ret :i32 :args ((index :i32))
  (if (= *ime-open* 0) +ime-error-not-opened+ 0))
(defhle "libSceIme" "sceImeSetCandidateIndex" :ret :i32 :args ((index :i32))
  (if (= *ime-open* 0) +ime-error-not-opened+ 0))

;; user dictionaries: no persistent dictionary words stored
(defhle "libSceIme" "sceImeDicAddWord" :ret :i32 :args ((user-id :i32) (dictionary :u64) (word :addr))
  (cond ((= (wrap 32 user-id) #xFFFFFFFF) +ime-error-invalid-user-id+)
        ((= word 0) +ime-error-invalid-address+)
        (t 0)))
(defhle "libSceIme" "sceImeDicDeleteLearnDics" :ret :i32 :args ((user-id :i32))
  (if (= (wrap 32 user-id) #xFFFFFFFF) +ime-error-invalid-user-id+ 0))
(defhle "libSceIme" "sceImeDicDeleteUserDics" :ret :i32 :args ((user-id :i32))
  (if (= (wrap 32 user-id) #xFFFFFFFF) +ime-error-invalid-user-id+ 0))
(defhle "libSceIme" "sceImeDicDeleteWord" :ret :i32 :args ((user-id :i32) (dictionary :u64) (word :addr))
  (cond ((= (wrap 32 user-id) #xFFFFFFFF) +ime-error-invalid-user-id+)
        ((= word 0) +ime-error-invalid-address+)
        (t 0)))
(defhle "libSceIme" "sceImeDicGetWords" :ret :i32 :args ((user-id :i32) (dictionary :u64) (words :addr))
  (cond ((= (wrap 32 user-id) #xFFFFFFFF) +ime-error-invalid-user-id+)
        ((= words 0) +ime-error-invalid-address+)
        (t (mem-write 32 words 0 :le) 0)))
(defhle "libSceIme" "sceImeDicReplaceWord" :ret :i32
  :args ((user-id :i32) (dictionary :u64) (old-word :addr) (new-word :addr))
  (cond ((= (wrap 32 user-id) #xFFFFFFFF) +ime-error-invalid-user-id+)
        ((or (= old-word 0) (= new-word 0)) +ime-error-invalid-address+)
        (t 0)))

;; internal keyboard open and update
(defhle "libSceIme" "sceImeKeyboardOpenInternal" :ret :i32 :args ((user-id :i32) (handler :addr) (param :addr))
  (cond ((= (wrap 32 user-id) #xFFFFFFFF) +ime-error-invalid-user-id+)
        ((= handler 0) +ime-error-invalid-handler+)
        ((= *ime-keyboard-open* 1) +ime-error-busy+)
        (t (setq *ime-keyboard-open* 1 *ime-keyboard-event* 1 *ime-keyboard-user* (wrap 32 user-id)
                 *ime-keyboard-arg* (if (= param 0) 0 (mem-read 64 (+ param 8) :le))
                 *ime-keyboard-handler* handler)
           0)))
(defhle "libSceIme" "sceImeKeyboardUpdate" :ret :i32 :args ((handler :addr))
  (if (not (and (= *ime-keyboard-open* 1) (= handler *ime-keyboard-handler*)))
      +ime-error-not-opened+
      (progn
        (when (= *ime-keyboard-event* 1)
          (let* ((top *stage-top*) (ev (stage-alloc 72)))
            (setq *ime-keyboard-event* 0)
            (guest-zero (wrap 32 ev) 72)
            (mem-write 32 ev 256 :le)
            (mem-write 32 (+ ev 8) *ime-keyboard-user* :le)
            (guest-call handler *ime-keyboard-arg* ev 0 0)
            (setq *stage-top* top)))
        0)))

;; VSH IME session helpers: accepted cleanly without VSH compositor
(defhle "libSceIme" "sceImeVshGetPanelPositionAndForm" :ret :i32 :args ((context :addr) (form :addr))
  (if (= form 0) +ime-error-invalid-address+ (progn (guest-zero (wrap 32 form) 28) 0)))

;;; ---- unimplemented exports (logged once via hle-todo-call) --------------------------------------
(defhle-todo "libSceIme"
  "InitializeImeModule" :ret :i32 :args ()
  "FinalizeImeModule" :ret :i32 :args ()
  "sceImeConfigGet" :ret :i32 :args ((unused-argument :u64) (configuration :u64) (key :u32))
  "sceImeConfigSet" :ret :i32 :args ((unused-argument :u64) (configuration :u64) (key :u32) (value :u32))
  "sceImeDisableController" :ret :i32 :args ()
  "sceImeSetEditEventWithRemotePlayEnabled" :ret :i32 :args ((enabled :bool))
  "sceImeSetVoiceDictationEnabled" :ret :i32 :args ((enabled :bool))
  "sceImeVshCheckAutoReConvertingPreeditText" :ret :i32 :args ((context :addr) (text :addr))
  "sceImeVshClearPreedit" :ret :i32 :args ((context :addr))
  "sceImeVshClose" :ret :i32 :args ((context :addr))
  "sceImeVshConfirmPreedit" :ret :i32 :args ((context :addr))
  "sceImeVshInformConfirmdString" :ret :i32 :args ((context :addr) (text :addr) (parameter :i32))
  "sceImeVshInformConfirmdString2" :ret :i32
  :args ((context :addr) (text :addr) (first-parameter :i32) (second-parameter :i32) (third-parameter :i32))
  "sceImeVshNotifyCurrentTextInfo" :ret :i32
  :args ((context :addr) (text :addr) (caret-index :i32) (preedit-first :i32) (preedit-second :i32) (selection-first :i32) (selection-second :i32))
  "sceImeVshNotifyCurrentTextInfoForReconvertText" :ret :i32
  :args ((context :addr) (text :addr) (caret-index :i32) (preedit-first :i32) (preedit-second :i32) (selection-first :i32) (selection-second :i32) (option :i32))
  "sceImeVshNotifyDeleteText" :ret :i32 :args ((context :addr) (text :addr) (length :i32) (parameter :i32))
  "sceImeVshNotifyPreeditMetaInfo" :ret :i32 :args ((context :addr) (info :addr))
  "sceImeVshNotifySetText" :ret :i32 :args ((context :addr) (text :addr) (length :u32))
  "sceImeVshNotifyUpdateCaretText" :ret :i32 :args ((context :addr) (text :addr) (length :i32) (parameter :i32))
  "sceImeVshOpen" :ret :i32 :args ((context :addr) (parameter :addr) (text :addr))
  "sceImeVshSendTextInfo" :ret :i32 :args ((context :addr) (info :addr) (size :u32))
  "sceImeVshSetCaretGeometry" :ret :i32 :args ((context :addr) (geometry :addr))
  "sceImeVshSetCaretIndexInPreedit" :ret :i32 :args ((context :addr) (index :i32))
  "sceImeVshSetPanelPosition" :ret :i32
  :args ((context :addr) (x :f32) (y :f32) (horizontal-alignment :i32) (vertical-alignment :i32))
  "sceImeVshSetParam" :ret :i32 :args ((context :addr) (parameter :addr))
  "sceImeVshSetPreeditGeometry" :ret :i32 :args ((context :addr) (geometry :addr))
  "sceImeVshSetSelectGeometry" :ret :i32 :args ((context :addr) (geometry :addr))
  "sceImeVshSetSelectionText" :ret :i32 :args ((context :addr) (text :addr) (length :u32))
  "sceImeVshUpdate" :ret :i32 :args ((context :addr))
  "sceImeVshUpdateContext" :ret :i32 :args ((context :addr) (text :addr) (caret-index :u32))
  "sceImeVshUpdateContext2" :ret :i32 :args ((context :addr) (text :addr) (caret-index :u32))
  "#NbbzN9GRg+c" :ret :i32 :args ()
  "#aChMGUoc7QI" :ret :i32 :args ())
