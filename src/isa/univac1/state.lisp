;;;; state.lisp - the UNIVAC I's state: rA rX rL rF rV rY rI, the control counter and register, memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [U1-M54] PDF p9 and p56: rA, rX, rL and rF hold one word, rV two, rY
;;;; ten and rI sixty (the tape input buffer). CC, the control counter,
;;;; holds the address of the next pair of instructions in its digits 10 to
;;;; 12. CR, the control register, holds the pair. SR, the static register,
;;;; holds the instruction that runs: here the word that the decoder gets.
;;;;
;;;; A word is 12 characters. A character is 7 bits: a check bit, 2 zone
;;;; bits and 4 numeric bits ([U1-M54] PDF p55). The check bit makes the
;;;; count of 1 bits odd: it is a function of the other six, so the state
;;;; keeps the 6 bits (zone, numeric) of each character in a byte, and
;;;; U1-CHECK-BIT gives the seventh. A digit d is d + 3 (excess-3) in the
;;;; numeric bits with the zone 00.
;;;;
;;;; Memory: 1000 words, 000 to 999 ([U1-M54] PDF p9). Character i (0 to
;;;; 11, position i + 1 of [U1-M54]) of word w is byte 12w + i of core's
;;;; memory: one character for each byte, *our choice*.
;;;;
;;;; The cycle ([U1-M54] PDF p11, [U1-M59] printed p36): alpha and beta
;;;; take the word at CC into CR and add 1 to CC; gamma runs the left
;;;; instruction (positions 1 to 6), delta the right one (7 to 12). HALF is
;;;; the instruction that runs next: 0 the left one with a fetch first, 1
;;;; the right one. An overflow (OVF) after a pair makes the next fetch
;;;; read word 000 with CC kept (OVFETCH): [U1-M54] PDF p63.

(in-package :isa.univac1)

(deftype u1word () '(simple-array (unsigned-byte 8) (12)))

(defstruct (univac (:conc-name univac-))
  (ra (make-array 12 :element-type '(unsigned-byte 8) :initial-element 3) :type u1word)
  (rx (make-array 12 :element-type '(unsigned-byte 8) :initial-element 3) :type u1word)
  (rl (make-array 12 :element-type '(unsigned-byte 8) :initial-element 3) :type u1word)
  (rf (make-array 12 :element-type '(unsigned-byte 8) :initial-element 3) :type u1word)
  (rv (make-array 24 :element-type '(unsigned-byte 8) :initial-element 3)
   :type (simple-array (unsigned-byte 8) (24)))           ; the even word, then the odd word
  (ry (make-array 120 :element-type '(unsigned-byte 8) :initial-element 3)
   :type (simple-array (unsigned-byte 8) (120)))
  (ri (make-array 720 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (720)))
  (cr (make-array 12 :element-type '(unsigned-byte 8) :initial-element 3) :type u1word)
  (cc 0 :type (unsigned-byte 16))                         ; the address of the next pair, 0 to 999
  (npc 0 :type (unsigned-byte 16))                        ; core's next pc (not used: CC is set by the bodies)
  (half 0 :type (unsigned-byte 8))                        ; 0: a fetch, then the left one; 1: the right one
  (ovf 0 :type (unsigned-byte 8))                         ; 1: an overflow in this pair
  (ovfetch 0 :type (unsigned-byte 8))                     ; 1: the next fetch reads 000, CC kept
  (exc 0 :type (unsigned-byte 8))
  (bad 0 :type (unsigned-byte 64))                        ; the instruction of a stop or an error
  ;; ---- System mode: Supervisory Control Console & 10 Uniservo Tape Channels ----
  (sys-mode 0 :type (unsigned-byte 8))                    ; 0 = legacy mode, 1 = full Supervisory Control & Uniservos
  (ro (make-array 720 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (720)))          ; rO: 60-word Uniservo output buffer ([U1-M54] PDF p9)
  ;; Operator console switches ([U1-M54] PDF p14-18, p63)
  (bp-mask 0 :type (unsigned-byte 16))                    ; bits 0..9: breakpoint switches 0..9 (for Qnm, Tnm)
  (bp-comma 0 :type (unsigned-byte 8))                    ; 1 = comma (,) breakpoint switch ON
  (bp-resume 0 :type (unsigned-byte 8))                   ; 1 = bypass next breakpoint check after univac1-continue
  (sw-q-mode 0 :type (unsigned-byte 8))                   ; Q transfer override: 0=normal, 1=force, 2=inhibit
  (sw-t-mode 0 :type (unsigned-byte 8))                   ; T transfer override: 0=normal, 1=force, 2=inhibit
  (sw-ovf-stop 0 :type (unsigned-byte 8))                 ; 1 = stop on any arithmetic overflow
  (sw-check-stop 0 :type (unsigned-byte 8))               ; 1 = enable parity/check stop
  (sw-one-op 0 :type (unsigned-byte 8))                   ; 1 = One-Operation single-step switch
  ;; Supervisory Control Typewriter Keyboard (10m) & Printer capture (50m)
  (kbd-buf (make-array 192 :element-type '(unsigned-byte 8) :initial-element 3)
   :type (simple-array (unsigned-byte 8) (192)))          ; 16-word (16 x 12 char) keyboard queue
  (kbd-hd 0 :type (unsigned-byte 32))
  (kbd-tl 0 :type (unsigned-byte 32))
  (prt-buf (make-array 256 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (256)))          ; Supervisory Control printer capture ring
  (prt-len 0 :type (unsigned-byte 32))
  ;; 10 Uniservo Tape Units (units 0..8 = '1'..'9', unit 9 = '-' / unit 10)
  (tape-mounted (make-array 10 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (10)))
  (tape-interlock (make-array 10 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (10)))
  (tape-pos (make-array 10 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (10)))
  (tape-len (make-array 10 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (10)))
  (tape-density (make-array 10 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (10)))           ; 0=high (5n), 1=low (7n)
  (tape-dir (make-array 10 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (10))))          ; 0=forward, 1=backward

;;; pending exceptions (univac-exc): each a stop of the machine
(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)          ; a first character that is no instruction
(defconstant +exc-stop+ 2)             ; 9: "The machine stops"
(defconstant +exc-overflow-stop+ 3)    ; an overflow of A, S, X or D with "-" in digit 2
(defconstant +exc-alpha+ 4)            ; the adder-alphabetic error stop
(defconstant +exc-tank+ 5)             ; the tank selector error: an address digit that is no digit
(defconstant +exc-shift+ 6)            ; a shift whose count is not 1 to 9
(defconstant +exc-tape+ 7)             ; refused in legacy mode: a Uniservo instruction
(defconstant +exc-console+ 8)          ; refused/waiting: 10m type-in (no keyboard or queue empty)
(defconstant +exc-breakpoint+ 9)       ; Supervisory Control breakpoint stop (Qnm, Tnm, ,m)
(defconstant +exc-tape-error+ 10)      ; Uniservo error (unmounted, interlocked, BOT/EOT, bad unit)
(defconstant +exc-check+ 11)           ; Check-bit / parity error stop
(defconstant +exc-one-op+ 12)          ; One-Operation console switch stop

(defexceptions univac :place (univac-exc cpu)
  :record ((:address (univac-bad cpu) 64))
  :kinds ((:illegal +exc-illegal+) (:stop +exc-stop+) (:overflow-stop +exc-overflow-stop+)
          (:alpha +exc-alpha+) (:tank +exc-tank+) (:shift +exc-shift+) (:tape +exc-tape+)
          (:console +exc-console+) (:breakpoint +exc-breakpoint+) (:tape-error +exc-tape-error+)
          (:check +exc-check+) (:one-op +exc-one-op+)))
(defregs univac
  (ra :count 12 :width 6 :storage 8 :slot univac-ra :role :gpr :doc "rA, the accumulator")
  (rx :count 12 :width 6 :storage 8 :slot univac-rx :doc "rX")
  (rl :count 12 :width 6 :storage 8 :slot univac-rl :doc "rL")
  (rf :count 12 :width 6 :storage 8 :slot univac-rf :doc "rF, the extract mask")
  (cc :width 16 :slot univac-cc :doc "CC, the control counter")
  (ovf :width 1 :storage 8 :slot univac-ovf))
(defcontrol univac :pc (univac-cc cpu) :npc (univac-npc cpu) :addr-width 16 :insn-bytes 1 :rel-base :pc)
(defmem univac :order :be :addr-width 16)
(defisa univac1 :width 36 :endian :big :state univac
  :doc "the UNIVAC I, from the Manual of Operation (1954) and Basic Programming (1959)")


;;; ---- the printer -----------------------------------------------------------------------

(defun u1-printer (cpu c)
  "the Supervisory Control printer: character C (6 bits) out; no device here"
  (declare (type univac cpu) (type (unsigned-byte 8) c) (ignore cpu c))
  nil)

(defcall u1-print-char (cpu univac) ((c u8)) nil
  (:memory nil :channels nil :blocking nil :registers nil :flags nil :end-block nil
   :doc "One character to the Supervisory Control printer (50m)")
  (u1-printer cpu c))
