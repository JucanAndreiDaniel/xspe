;;;; kanji.lisp - the BIOS's Kanji font: the glyphs in the ROM, B(51h) Krom2RawAdd and B(53h) Krom2Offset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSXSPX] "BIOS Character Sets": the ROM holds 16x15-pixel glyphs of 1Eh
;;;; bytes, two bytes a row, the first byte's bit 7 the leftmost pixel:
;;;; charset 2 at BFC66000h for the Shift-JIS codes 8140h-84BEh (punctuation,
;;;; digits, Latin, kana, Greek, Cyrillic, box drawing), charset 3 at
;;;; BFC69D68h for 889Fh-9872h (the JIS X 0208 level 1 kanji). Krom2RawAdd
;;;; gives a code's glyph address, -1 outside both ranges; Krom2Offset its
;;;; index in its charset. Japanese programs draw their text from there
;;;; (libgpu's Krom2Tim).
;;;;
;;;; The glyphs are OpenBIOS's [OPENBIOSFONT], the public domain Shinonome
;;;; 14-dot font in that format, at the same two addresses; cmake/ps1.cmake
;;;; fetches its two files and <build>/gen/ps1font.lisp names them. Their
;;;; layout is OpenBIOS's table for them (charset/sjis.c, newBiosTable),
;;;; *KANJI-RUNS*: runs of codes, each from its first code on at a glyph
;;;; index. For every code charset 2 assigns it is the original BIOS's, and
;;;; charset 3 has 94 glyphs a JIS row (the original's table counts trail
;;;; byte 7Fh). A code no glyph has, inside the ranges, falls in the run
;;;; before it, a glyph of another code, as on OpenBIOS. Codes are their
;;;; argument's low 16 bits: programs pass them sign-extended too (OpenBIOS's
;;;; note on charset/sjis.h).

(in-package :sys.ps1.bios)

(defconstant kanji-rom2 #xBFC66000)     ; charset 2's first glyph
(defconstant kanji-rom3 #xBFC69D68)     ; charset 3's
(defconstant kanji-size2 15718)         ; the bytes of each file: the last glyph without its last row
(defconstant kanji-size3 88948)
(defconstant kanji-runs 68)

;; each run's first code and its glyph index, in code order: charset 2's then charset 3's (newBiosTable)
(declaim (type (simple-array (unsigned-byte 16) (136)) *kanji-runs*))
(defparameter *kanji-runs*
  (make-array 136 :element-type '(unsigned-byte 16) :initial-contents '(
   #x8140 #x0000 #x8180 #x003F #x81AD #x006D #x81B8 #x006C #x81C0 #x0080 #x81C8 #x0074
   #x81CF #x008F #x81DA #x007B #x81E9 #x00A9 #x81F0 #x008A #x81F8 #x00B8 #x81FC #x0092
   #x81FD #x00BD #x824F #x0093 #x8259 #x0119 #x8260 #x009D #x827A #x013A #x8281 #x00B7
   #x829B #x015B #x829F #x00D1 #x82F2 #x01B2 #x8340 #x0124 #x837F #x023F #x8380 #x0163
   #x8397 #x0257 #x839F #x017A #x83B7 #x0277 #x83BF #x0192 #x83D7 #x0297 #x8440 #x01AA
   #x8461 #x0321 #x8470 #x01CB #x847F #x033F #x8480 #x01DA #x8492 #x0352 #x849F #x01EC
   #x889F #x0000 #x8900 #x001E #x897F #x009C #x8A00 #x00DA #x8A7F #x0158 #x8B00 #x0196
   #x8B7F #x0214 #x8C00 #x0252 #x8C7F #x02D0 #x8D00 #x030E #x8D7F #x038C #x8E00 #x03CA
   #x8E7F #x0448 #x8F00 #x0486 #x8F7F #x0504 #x9000 #x0542 #x907F #x05C0 #x9100 #x05FE
   #x917F #x067C #x9200 #x06BA #x927F #x0738 #x9300 #x0776 #x937F #x07F4 #x9400 #x0832
   #x947F #x08B0 #x9500 #x08EE #x957F #x096C #x9600 #x09AA #x967F #x0A28 #x9700 #x0A66
   #x977F #x0AE4 #x9800 #x0B22)))

;; 1 for each charset (2, 3) whose glyphs are in the ROM
(declaim (type u8 *kanji-on2* *kanji-on3*))
(defparameter *kanji-on2* 0)
(defparameter *kanji-on3* 0)

(defun krom2-offset (code)
  "B(53h) Krom2Offset: the glyph index of Shift-JIS CODE in its charset; 0 outside 8140h-9872h"
  (declare (type u32 code))
  (let ((c (logand code #xFFFF)) (i 1))
    (declare (type u32 c i))
    (if (or (< c #x8140) (> c #x9872))
        0
        (progn
          (loop while (and (< i kanji-runs) (<= (aref *kanji-runs* (* 2 i)) c)) do (setq i (+ i 1)))
          (logand (+ (- c (aref *kanji-runs* (* 2 (- i 1)))) (aref *kanji-runs* (+ (* 2 (- i 1)) 1))) #xFFFF)))))

(defun krom2-raw-add (code)
  "B(51h) Krom2RawAdd: the ROM address of Shift-JIS CODE's glyph; -1 outside both charsets or for one not loaded"
  (declare (type u32 code))
  (let ((c (logand code #xFFFF)))
    (declare (type u32 c))
    (cond ((and (>= c #x8140) (<= c #x84BE) (= *kanji-on2* 1)) (+ kanji-rom2 (* #x1E (krom2-offset c))))
          ((and (>= c #x889F) (<= c #x9872) (= *kanji-on3* 1)) (+ kanji-rom3 (* #x1E (krom2-offset c))))
          (t #xFFFFFFFF))))

(defun kanji-font-file (n at size)
  "the font's file N (1 charset 2, 2 charset 3) into the ROM at AT -> 1, or 0 when the build has none, it does not
   open, or it is not SIZE bytes (said)"
  (declare (type u32 n at size))
  (let* ((p (stage-alloc 1024)) (len (kanji-font-path p n)) (h (if (= len 0) -1 (host-file-open p len))))
    (declare (type u32 p len) (type s32 h))
    (cond ((= len 0)
           (say 0 "bios: the Kanji font's charset " (udec (+ n 1)) " is not in this build (cmake/ps1.cmake could not"
                " fetch it): B(51h) Krom2RawAdd answers -1 for its codes")
           0)
          ((< h 0)
           (say 0 "bios: the Kanji font's charset " (udec (+ n 1)) " file (<build>/gen/ps1font.lisp names it) does"
                " not open (" (dec h) "): B(51h) Krom2RawAdd answers -1 for its codes")
           0)
          (t
           (let* ((got (host-file-size h)) (nread (if (= got size) (host-file-read h 0 (logand at #x1FFFFFFF) size) 0)))
             (declare (type s64 got nread))
             (host-file-close h)
             (cond ((/= got size)
                    (say 0 "bios: the Kanji font's charset " (udec (+ n 1)) " file has " (dec got) " bytes, not "
                         (udec size) ": B(51h) Krom2RawAdd answers -1 for its codes")
                    0)
                   ((/= nread size)
                    (say 0 "bios: the Kanji font's charset " (udec (+ n 1)) " file gave " (dec nread) " of its "
                         (udec size) " bytes: B(51h) Krom2RawAdd answers -1 for its codes")
                    0)
                   (t 1)))))))

(defun kanji-font-load ()
  "charsets 2 and 3 into the ROM, as the BIOS image holds them"
  (setq *kanji-on2* (kanji-font-file 1 kanji-rom2 kanji-size2)
        *kanji-on3* (kanji-font-file 2 kanji-rom3 kanji-size3))
  nil)
