;;;; custom.lisp - Amiga 500 OCS custom chips at DFF000h: Agnus (Copper, Blitter), Denise (bitplanes, palette), Paula (DMACON, INTENA/INTREQ).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.amiga)

(declaim (type u16 *dmacon* *intena* *intreq* *adkcon* *copcon*
               *bltcon0* *bltcon1* *bltafwm* *bltalwm* *bltadat* *bltbdat* *bltcdat*
               *bplcon0* *bplcon1* *bplcon2* *diwstrt* *diwstop* *ddfstrt* *ddfstop*
               *joy0dat* *joy1dat*)
         (type (signed-byte 16) *bltamod* *bltbmod* *bltcmod* *bltdmod* *bpl1mod* *bpl2mod*)
         (type u32 *cop1lc* *cop2lc* *cop-pc* *bltapt* *bltbpt* *bltcpt* *bltdpt*
               *blits-run* *cop-insns*)
         (type u8 *cop-halted*)
         (type (simple-array (unsigned-byte 32) (6)) *bplpt*)
         (type (simple-array (unsigned-byte 16) (32)) *color*)
         (type (simple-array u8 (256)) *denise-chip-marks*)
         (type (simple-array u8 (1)) *denise-colour-marks*))

(defparameter *dmacon* 0)
(defparameter *intena* 0)
(defparameter *intreq* 0)
(defparameter *adkcon* 0)
(defparameter *cop1lc* 0)
(defparameter *cop2lc* 0)
(defparameter *cop-pc* 0)
(defparameter *cop-halted* 1)
(defparameter *cop-insns* 0)

(defparameter *bltapt* 0)
(defparameter *bltbpt* 0)
(defparameter *bltcpt* 0)
(defparameter *bltdpt* 0)
(defparameter *bltamod* 0)
(defparameter *bltbmod* 0)
(defparameter *bltcmod* 0)
(defparameter *bltdmod* 0)
(defparameter *blits-run* 0)

(defparameter *bpl1mod* 0)
(defparameter *bpl2mod* 0)

(defparameter *bplpt* (make-array 6 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *color* (make-array 32 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *denise-chip-marks* (make-array 256 :element-type 'u8 :initial-element 1)
  "1: these 4 KiB of Chip RAM were written since a Denise line saw them")
(defparameter *denise-colour-marks* (make-array 1 :element-type 'u8 :initial-element 1))
(define-run-variables *denise-chip-marks* *denise-colour-marks*)

(defun denise-mark-chip (addr)
  "mark the 4 KiB Chip RAM page containing ADDR as written"
  (declare (type u32 addr))
  (mark-picture-page *denise-chip-marks* 4096 (logand addr #xFFFFF))
  nil)

;;; ---- Custom registers (DFF000h..DFF1FEh): (CUSTOM-READ16 off), (CUSTOM-WRITE16 off v) -------
;;; A register that is read is read at another offset than it is written; an offset with none reads 0.

(defdevice custom :size #x200 :width 16)

(defmacro def-chip-pointer (high low offset place)
  "a chip RAM address of 21 bits, its high word at OFFSET and its low at OFFSET + 2"
  `(progn
     (defdevreg custom ,high ,offset :access :wo :keep 0
       :write ((setf ,place (logior (ash (logand v #x1F) 16) (logand ,place #xFFFF)))))
     (defdevreg custom ,low ,(+ offset 2) :access :wo :keep 0
       :write ((setf ,place (logior (logand ,place #x1F0000) (logand v #xFFFE)))))))

(defmacro def-modulo (name offset var)
  "a modulo: a signed even number"
  `(defdevreg custom ,name ,offset :access :wo :keep 0 :write ((setq ,var (sext 16 (logand v #xFFFE))))))

(defmacro def-setclr (name offset var &rest then)
  "bit 15 of the word written says whether its other 1s set or clear"
  `(defdevreg custom ,name ,offset :access :wo :keep 0 :write ((setq ,var (setclr16 ,var v)) ,@then)))

(defdevreg custom dmaconr  #x002 :access :ro :read (logand *dmacon* #x1FFF))        ; BBUSY = 0
(defdevreg custom vposr    #x004 :access :ro :read (ash *scanline* -8))             ; bit 0 = V8
(defdevreg custom vhposr   #x006 :access :ro :read (ash (logand *scanline* #xFF) 8))
(defdevreg custom joy0dat  #x00A :var *joy0dat* :access :ro)
(defdevreg custom joy1dat  #x00C :var *joy1dat* :access :ro)
(defdevreg custom adkconr  #x010 :access :ro :read *adkcon*)
(defdevreg custom intenar  #x01C :access :ro :read (logand *intena* #x7FFF))
(defdevreg custom intreqr  #x01E :access :ro :read (logand *intreq* #x7FFF))
(defdevreg custom copcon   #x02E :var *copcon* :access :wo)
(defdevreg custom bltcon0  #x040 :var *bltcon0* :access :wo)
(defdevreg custom bltcon1  #x042 :var *bltcon1* :access :wo)
(defdevreg custom bltafwm  #x044 :var *bltafwm* :access :wo :reset #xFFFF)
(defdevreg custom bltalwm  #x046 :var *bltalwm* :access :wo :reset #xFFFF)
(def-chip-pointer bltcpth bltcptl #x048 *bltcpt*)
(def-chip-pointer bltbpth bltbptl #x04C *bltbpt*)
(def-chip-pointer bltapth bltaptl #x050 *bltapt*)
(def-chip-pointer bltdpth bltdptl #x054 *bltdpt*)
(defdevreg custom bltsize  #x058 :access :wo :keep 0 :write ((blitter-run v)))
(def-modulo bltcmod #x060 *bltcmod*)
(def-modulo bltbmod #x062 *bltbmod*)
(def-modulo bltamod #x064 *bltamod*)
(def-modulo bltdmod #x066 *bltdmod*)
(defdevreg custom bltcdat  #x070 :var *bltcdat* :access :wo)
(defdevreg custom bltbdat  #x072 :var *bltbdat* :access :wo)
(defdevreg custom bltadat  #x074 :var *bltadat* :access :wo)
(defdevreg custom deniseid #x07C :access :ro :read #x00FF)                          ; OCS
(def-chip-pointer cop1lch cop1lcl #x080 *cop1lc*)
(def-chip-pointer cop2lch cop2lcl #x084 *cop2lc*)
(defdevreg custom copjmp1  #x088 :access :wo :keep 0 :write ((setq *cop-pc* *cop1lc* *cop-halted* 0)))
(defdevreg custom copjmp2  #x08A :access :wo :keep 0 :write ((setq *cop-pc* *cop2lc* *cop-halted* 0)))
(defdevreg custom diwstrt  #x08E :var *diwstrt* :access :wo :reset #x2C81)
(defdevreg custom diwstop  #x090 :var *diwstop* :access :wo :reset #x2CC1)
(defdevreg custom ddfstrt  #x092 :var *ddfstrt* :access :wo :reset #x0038)
(defdevreg custom ddfstop  #x094 :var *ddfstop* :access :wo :reset #x00D0)
(def-setclr dmacon #x096 *dmacon*)
(def-setclr intena #x09A *intena* (paula-update-irq))
(def-setclr intreq #x09C *intreq* (paula-update-irq))
(def-setclr adkcon #x09E *adkcon*)
(defdevreg custom bplpth   (#x0E0 :count 6 :stride 4) :access :wo :keep 0
  :write ((setf (aref *bplpt* i) (logior (ash (logand v #x1F) 16) (logand (aref *bplpt* i) #xFFFF)))))
(defdevreg custom bplptl   (#x0E2 :count 6 :stride 4) :access :wo :keep 0
  :write ((setf (aref *bplpt* i) (logior (logand (aref *bplpt* i) #x1F0000) (logand v #xFFFE)))))
(defdevreg custom bplcon0  #x100 :var *bplcon0* :access :wo)
(defdevreg custom bplcon1  #x102 :var *bplcon1* :access :wo)
(defdevreg custom bplcon2  #x104 :var *bplcon2* :access :wo)
(def-modulo bpl1mod #x108 *bpl1mod*)
(def-modulo bpl2mod #x10A *bpl2mod*)
(defdevreg custom color    (#x180 :count 32 :stride 2) :access :wo :place (aref *color* i) :keep #x0FFF
  :write ((mark-picture-page *denise-colour-marks* 32 0)))

(define-device-access custom :read custom-read16 :write custom-write16)

(defun custom-reset ()
  (custom-registers-reset)
  (setq *dmacon* 0 *intena* 0 *intreq* 0 *adkcon* 0
        *cop1lc* 0 *cop2lc* 0 *cop-pc* 0 *cop-halted* 1 *cop-insns* 0
        *bltapt* 0 *bltbpt* 0 *bltcpt* 0 *bltdpt* 0
        *bltamod* 0 *bltbmod* 0 *bltcmod* 0 *bltdmod* 0 *blits-run* 0
        *bpl1mod* 0 *bpl2mod* 0)
  (dotimes (i 6) (setf (aref *bplpt* i) 0))
  (dotimes (i 32) (setf (aref *color* i) 0))
  (dotimes (i 256) (setf (aref *denise-chip-marks* i) 1))
  (setf (aref *denise-colour-marks* 0) 1)
  nil)

(defun setclr16 (old val)
  (declare (type u16 old val))
  (if (/= (logand val #x8000) 0)
      (logior old (logand val #x7FFF))
      (logandc2 old (logand val #x7FFF))))

(defun paula-update-irq ()
  "Drive 68000 IPL (0..6) from Paula INTENA & INTREQ."
  (let ((active (if (/= (logand *intena* #x4000) 0) (logand *intena* *intreq*) 0))
        (lvl 0))
    (declare (type u16 active) (type u8 lvl))
    (cond ((/= (logand active #x2000) 0) (setq lvl 6))
          ((/= (logand active #x1800) 0) (setq lvl 5))
          ((/= (logand active #x0780) 0) (setq lvl 4))
          ((/= (logand active #x0070) 0) (setq lvl 3))
          ((/= (logand active #x0008) 0) (setq lvl 2))
          ((/= (logand active #x0007) 0) (setq lvl 1)))
    (setf (m68k-irq *cpu*) lvl))
  nil)

(defun paula-raise-irq (mask)
  (declare (type u16 mask))
  (setq *intreq* (logior *intreq* (logand mask #x3FFF)))
  (paula-update-irq)
  nil)

;;; ---- Agnus Blitter -------------------------------------------------------------------------

(defun blt-minterm (lf a b c)
  (declare (type u8 lf) (type u16 a b c))
  (let ((na (logand (lognot a) #xFFFF))
        (nb (logand (lognot b) #xFFFF))
        (nc (logand (lognot c) #xFFFF))
        (res 0))
    (declare (type u16 na nb nc res))
    (when (/= (logand lf #x01) 0) (setq res (logior res (logand na nb nc))))
    (when (/= (logand lf #x02) 0) (setq res (logior res (logand na nb c))))
    (when (/= (logand lf #x04) 0) (setq res (logior res (logand na b nc))))
    (when (/= (logand lf #x08) 0) (setq res (logior res (logand na b c))))
    (when (/= (logand lf #x10) 0) (setq res (logior res (logand a nb nc))))
    (when (/= (logand lf #x20) 0) (setq res (logior res (logand a nb c))))
    (when (/= (logand lf #x40) 0) (setq res (logior res (logand a b nc))))
    (when (/= (logand lf #x80) 0) (setq res (logior res (logand a b c))))
    res))

(defun blitter-run (bltsize)
  "Execute synchronous 4-channel OCS Blitter operation on Chip RAM."
  (declare (type u16 bltsize))
  (let* ((w-raw (logand bltsize #x3F))
         (h-raw (ash bltsize -6))
         (w (if (= w-raw 0) 64 w-raw))
         (h (if (= h-raw 0) 1024 h-raw))
         (use-a (/= (logand *bltcon0* #x0800) 0))
         (use-b (/= (logand *bltcon0* #x0400) 0))
         (use-c (/= (logand *bltcon0* #x0200) 0))
         (use-d (/= (logand *bltcon0* #x0100) 0))
         (ash-cnt (ldb (byte 4 12) *bltcon0*))
         (bsh-cnt (ldb (byte 4 12) *bltcon1*))
         (desc (/= (logand *bltcon1* 2) 0))
         (step (if desc -2 2))
         (lf (ldb (byte 8 0) *bltcon0*))
         (prev-a 0)
         (prev-b 0))
    (declare (type u32 w-raw h-raw w h) (type u8 ash-cnt bsh-cnt lf)
             (type (signed-byte 32) step) (type u16 prev-a prev-b))
    (dotimes (row h)
      (dotimes (col w)
        (when use-a
          (setq *bltadat* (mem-read 16 (logand *bltapt* #xFFFFE))
                *bltapt* (logand (+ *bltapt* step) #xFFFFE)))
        (when use-b
          (setq *bltbdat* (mem-read 16 (logand *bltbpt* #xFFFFE))
                *bltbpt* (logand (+ *bltbpt* step) #xFFFFE)))
        (when use-c
          (setq *bltcdat* (mem-read 16 (logand *bltcpt* #xFFFFE))
                *bltcpt* (logand (+ *bltcpt* step) #xFFFFE)))
        (let* ((amask (logand (if (= col 0) *bltafwm* #xFFFF)
                              (if (= col (- w 1)) *bltalwm* #xFFFF)))
               (am (logand *bltadat* amask))
               (as (if (= ash-cnt 0) am
                       (if desc
                           (logand (logior (ash am ash-cnt) (ash prev-a (- ash-cnt 16))) #xFFFF)
                           (logand (logior (ash am (- ash-cnt)) (ash prev-a (- 16 ash-cnt))) #xFFFF))))
               (bs (if (= bsh-cnt 0) *bltbdat*
                       (if desc
                           (logand (logior (ash *bltbdat* bsh-cnt) (ash prev-b (- bsh-cnt 16))) #xFFFF)
                           (logand (logior (ash *bltbdat* (- bsh-cnt)) (ash prev-b (- 16 bsh-cnt))) #xFFFF))))
               (dval (blt-minterm lf as bs *bltcdat*)))
          (declare (type u16 amask am as bs dval))
          (setq prev-a am prev-b *bltbdat*)
          (when use-d
            (let ((da (logand *bltdpt* #xFFFFE)))
              (declare (type u32 da))
              (mem-write 16 da dval)
              (denise-mark-chip da))
            (setq *bltdpt* (logand (+ *bltdpt* step) #xFFFFE)))))
      (let ((sgn (if desc -1 1)))
        (declare (type (signed-byte 32) sgn))
        (when use-a (setq *bltapt* (logand (+ *bltapt* (* sgn *bltamod*)) #xFFFFE)))
        (when use-b (setq *bltbpt* (logand (+ *bltbpt* (* sgn *bltbmod*)) #xFFFFE)))
        (when use-c (setq *bltcpt* (logand (+ *bltcpt* (* sgn *bltcmod*)) #xFFFFE)))
        (when use-d (setq *bltdpt* (logand (+ *bltdpt* (* sgn *bltdmod*)) #xFFFFE))))))
  (setq *blits-run* (+ *blits-run* 1))
  (paula-raise-irq #x0040)              ; BLIT IRQ (bit 6, Level 3)
  nil)

;;; ---- Agnus Copper & Denise per-scanline renderer -------------------------------------------

(defun copper-start-frame ()
  (when (= (logand *dmacon* #x0280) #x0280)
    (setq *cop-pc* *cop1lc* *cop-halted* 0))
  nil)

(defun copper-on (bytes)
  "an instruction is done, the next one is BYTES on"
  (declare (type u32 bytes))
  (setq *cop-pc* (logand (+ *cop-pc* bytes) #xFFFFE)
        *cop-insns* (+ *cop-insns* 1))
  nil)

(defun copper-reached-p (vpos vp ve)
  "is line VPOS at VP or below it, in the bits of the line that VE looks at, and bit 7 always?"
  (declare (type u32 vpos) (type u8 vp ve))
  (let ((vm (logior #x80 ve)))
    (declare (type u32 vm))
    (>= (logand vpos vm) (logand vp vm))))

;;; The Copper's instructions, two words each, on line VPOS; the answer: does the next one come on the same line?
(defcommands copper :width 32 :with ((vpos u32)) :answers u32)
(definsn copper move "------- reg:8 0 data:16" (:doc "DATA into a chip register; the lowest ones only with COPCON's CDANG, else it stops")
  (cond ((and (< reg #x20) (= (logand *copcon* 2) 0)) (setq *cop-halted* 1) 0)
        ;; first on, then the write: it may be COPJMP's
        (t (copper-on 4) (custom-write16 (* 2 reg) data) 1)))
(definsn copper wait "vp:8 hp:7 1 bfd:1 ve:7 he:7 0" (:doc "until the beam is there")
  (cond ((copper-reached-p vpos vp ve) (copper-on 4) 1)
        (t 0)))
(definsn copper skip "vp:8 hp:7 1 bfd:1 ve:7 he:7 1" (:doc "the next instruction not, if the beam is there")
  (copper-on (if (copper-reached-p vpos vp ve) 8 4))
  1)
(definsn copper end "1111111111111111 1111111111111110" (:doc "a WAIT for what never comes: the list's end")
  (setq *cop-halted* 1)
  0)
(define-commands copper :run copper-run)

(defun copper-step-line (vpos)
  "Run Copper instructions up to scanline VPOS."
  (declare (type u32 vpos))
  (when (and (= *cop-halted* 0) (= (logand *dmacon* #x0280) #x0280))
    (let ((steps 0))
      (declare (type u32 steps))
      (loop while (and (= *cop-halted* 0) (< steps 128)) do
        (let ((pc (logand *cop-pc* #xFFFFE)))
          (declare (type u32 pc))
          (when (= (copper-run vpos (logior (ash (mem-read 16 pc) 16) (mem-read 16 (logand (+ pc 2) #xFFFFE)))) 0)
            (return)))
        (setq steps (+ steps 1)))))
  nil)

(defun rgb444-to-rgb888 (c)
  (declare (type u16 c))
  (let* ((r4 (ldb (byte 4 8) c))
         (g4 (ldb (byte 4 4) c))
         (b4 (ldb (byte 4 0) c))
         (r (logior (ash r4 4) r4))
         (g (logior (ash g4 4) g4))
         (b (logior (ash b4 4) b4)))
    (declare (type u8 r4 g4 b4 r g b))
    (logior (ash r 16) (ash g 8) b)))

(defun denise-bpu ()
  "active OCS bitplane count (0..6) when both DMAEN and BPLEN are set"
  (if (= (logand *dmacon* #x0300) #x0300)
      (min 6 (ldb (byte 3 12) *bplcon0*))
      0))

(defun denise-page-seen-p (p)
  "1 when 4 KiB Chip RAM page P holds bytes read by an active bitplane on this line"
  (declare (type u32 p))
  (let ((n (min 5 (denise-bpu)))
        (seen 0))
    (declare (type u8 n seen))
    (dotimes (i n)
      (let* ((a (logand (aref *bplpt* i) #xFFFFF))
             (b (logand (+ a 39) #xFFFFF)))
        (declare (type u32 a b))
        (when (or (= p (ash a -12)) (= p (ash b -12)))
          (setq seen 1))))
    seen))

;; the picture is ISA.DENISE:PICTURE (src/isa/denise); each line is taken from the registers and Chip RAM as it begins
(define-layer-rows denise isa.denise:picture
  (chip i (mem-read 8 (+ +chip-ram+ i)) :page 4096 :marks *denise-chip-marks* :seen (p (/= (denise-page-seen-p p) 0)))
  (r i (if (= i 0) (denise-bpu) (aref *bplpt* (- i 1))))
  (colours i (rgb444-to-rgb888 (aref *color* i)) :page 32 :marks *denise-colour-marks* :copies 256))

(defun denise-render-line (vpos)
  "Render one visible PAL scanline (vpos 44..299 -> y 0..255)."
  (declare (type u32 vpos))
  (when (and (>= vpos +vdisp-start+) (< vpos (+ +vdisp-start+ +screen-h+)))
    (let ((y (- vpos +vdisp-start+))
          (bpu (denise-bpu)))
      (declare (type u32 y) (type u8 bpu))
      (denise-line y)
      (when (> bpu 0)
        ;; Advance bitplane pointers by 40 bytes + odd/even modulo
        (dotimes (p bpu)
          (let ((m (if (= (logand p 1) 0) *bpl1mod* *bpl2mod*)))
            (declare (type (signed-byte 16) m))
            (setf (aref *bplpt* p) (logand (+ (aref *bplpt* p) 40 m) #xFFFFE)))))))
  nil)
