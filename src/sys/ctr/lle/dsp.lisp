;;;; dsp.lisp - 3DS Teak/CEVA XpertTeak DSP host interface (#x10103000 / #x10203000) & CSND.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ctr.lle)

(declaim (notinline lle-write32))

(declaim (type u32 *dsp-pdata* *dsp-padr* *dsp-pcfg* *dsp-psts*
                    *dsp-psem* *dsp-pmask* *dsp-pclear* *dsp-sem*)
         (type (simple-array u16 (3)) *dsp-cmd* *dsp-rep*)
         (type (simple-array u32 (512)) *csnd-regs*)
         (type (simple-array u32 (32)) *csnd-ch-pos* *csnd-ch-rem*))

(defparameter *dsp-pdata*  0)
(defparameter *dsp-padr*   0)
(defparameter *dsp-pcfg*   #x1)
(defparameter *dsp-psts*   0)
(defparameter *dsp-psem*   0)
(defparameter *dsp-pmask*  0)
(defparameter *dsp-pclear* 0)
(defparameter *dsp-sem*    0)
(defparameter *dsp-cmd*    (make-array 3 :element-type 'u16 :initial-element 0))
(defparameter *dsp-rep*    (make-array 3 :element-type 'u16 :initial-element 0))
(defparameter *csnd-regs*   (make-array 512 :element-type 'u32 :initial-element 0))
(defparameter *csnd-ch-pos* (make-array 32 :element-type 'u32 :initial-element 0))
(defparameter *csnd-ch-rem* (make-array 32 :element-type 'u32 :initial-element 0))

(defun dsp-compute-psts ()
  (let ((s (logior (logand *dsp-psts* #xFC00) #x0020)))
    (declare (type u32 s))
    (when (not (logbitp 0 *dsp-pcfg*))
      (setq s (logior s #x0004)))
    (when (/= (logandc2 *dsp-sem* *dsp-pmask*) 0)
      (setq s (logior s #x0100)))
    s))

(defun dsp-update-irq ()
  (let* ((sem-irq (/= (logandc2 *dsp-sem* *dsp-pmask*) 0))
         (rep-mask (ash (logand *dsp-pcfg* #x0E00) 1))
         (rep-irq (/= (logand *dsp-psts* rep-mask) 0)))
    (declare (type u32 rep-mask))
    (lle-irq11 74 (if (or sem-irq rep-irq) 1 0)))
  nil)

(defun dsp-raise-sem (mask)
  (declare (type u32 mask))
  (setq *dsp-sem* (logior *dsp-sem* (logand mask #xFFFF)))
  (dsp-update-irq)
  nil)

(defun dsp-post-reply (idx val)
  (declare (type u32 idx val))
  (when (< idx 3)
    (setf (aref *dsp-rep* idx) (logand val #xFFFF))
    (setq *dsp-psts* (logior *dsp-psts* (ash #x0400 idx)))
    (dsp-update-irq))
  nil)

(defun csnd-step-channels (bytes)
  (declare (type u32 bytes))
  (dotimes (ch 32)
    (let* ((base (* ch 4))
           (cnt (aref *csnd-regs* base)))
      (declare (type u32 base cnt))
      (when (logbitp 31 cnt)
        (let ((rem (aref *csnd-ch-rem* ch))
              (loop-mode (ldb (byte 2 10) cnt)))
          (declare (type u32 rem loop-mode))
          (if (<= rem bytes)
              (cond
                ((= loop-mode 2)
                 (setf (aref *csnd-ch-pos* ch)
                       (logand (+ (aref *csnd-ch-pos* ch) rem) #xFFFFFFFF)
                       (aref *csnd-ch-rem* ch) 0
                       (aref *csnd-regs* base) (logandc2 cnt #x80000000)))
                ((or (= loop-mode 1) (= loop-mode 3))
                 (let ((sad (aref *csnd-regs* (+ base 2)))
                       (size (aref *csnd-regs* (+ base 3))))
                   (declare (type u32 sad size))
                   (if (= size 0)
                       (setf (aref *csnd-ch-pos* ch) sad
                             (aref *csnd-ch-rem* ch) 0)
                       (let ((over (mod (- bytes rem) size)))
                         (declare (type u32 over))
                         (setf (aref *csnd-ch-pos* ch) (logand (+ sad over) #xFFFFFFFF)
                               (aref *csnd-ch-rem* ch) (- size over))))))
                (t
                 (setf (aref *csnd-ch-pos* ch)
                       (logand (+ (aref *csnd-ch-pos* ch) rem) #xFFFFFFFF)
                       (aref *csnd-ch-rem* ch) 0)))
              (setf (aref *csnd-ch-pos* ch)
                    (logand (+ (aref *csnd-ch-pos* ch) bytes) #xFFFFFFFF)
                    (aref *csnd-ch-rem* ch) (- rem bytes)))))))
  nil)

(defun csnd-run-capture (cap cnt-val)
  (declare (type u32 cap cnt-val))
  (let* ((base (+ 256 (* cap 4)))
         (dad (aref *csnd-regs* (+ base 1)))
         (size (aref *csnd-regs* (+ base 2)))
         (words (min (ash size -2) 1024)))
    (declare (type u32 base dad size words))
    (when (and (/= dad 0) (> words 0))
      (dotimes (i words)
        (lle-write32 0 (logand (+ dad (* i 4)) #xFFFFFFFF) 0)))
    (when (not (logbitp 1 cnt-val))
      (setf (aref *csnd-regs* base) (logandc2 cnt-val #x80000000))))
  nil)

(defun dsp-sync-dmem-in ()
  "Copy flat +dsp-data+ u16 words into (ceva-dmem *dsp*)."
  (dotimes (i 65536)
    (setf (aref (ceva-dmem *dsp*) i) (mem-read 16 (+ +dsp-data+ (* i 2)) :le)))
  nil)

(defun dsp-sync-dmem-out ()
  "Mirror (ceva-dmem *dsp*) into +dsp-data+."
  (dotimes (i 65536)
    (mem-write 16 (+ +dsp-data+ (* i 2)) (aref (ceva-dmem *dsp*) i) :le))
  nil)

(defun dsp-reset ()
  (setq *dsp-pdata* 0 *dsp-padr* 0 *dsp-pcfg* #x1 *dsp-psts* 0
        *dsp-psem* 0 *dsp-pmask* 0 *dsp-pclear* 0 *dsp-sem* 0)
  (dotimes (i 3)
    (setf (aref *dsp-cmd* i) 0 (aref *dsp-rep* i) 0))
  (dotimes (i 512)
    (setf (aref *csnd-regs* i) 0))
  (dotimes (i 32)
    (setf (aref *csnd-ch-pos* i) 0 (aref *csnd-ch-rem* i) 0))
  (ceva-reset *dsp*)
  (dsp-update-irq)
  nil)

;; PDATA's window into the DSP's memory, at PADR (PCFG: bits 12-13 the bank, 14 program memory, 1 PADR goes on)
(defun dsp-pdata-read ()
  (let* ((bank (ldb (byte 2 12) *dsp-pcfg*))
         (a (logior (ash bank 16) (logand *dsp-padr* #xFFFF)))
         (v (if (logbitp 14 *dsp-pcfg*)
                (mem-read 16 (+ +dsp-code+ (* (logand a #x3FFFF) 2)) :le)
                (aref (ceva-dmem *dsp*) (logand a #xFFFF)))))
    (declare (type u32 bank a v))
    (when (logbitp 1 *dsp-pcfg*)
      (setq *dsp-padr* (logand (+ *dsp-padr* 1) #xFFFF)))
    v))

(defun dsp-pdata-write (v16)
  (declare (type u16 v16))
  (let* ((bank (ldb (byte 2 12) *dsp-pcfg*))
         (a (logior (ash bank 16) (logand *dsp-padr* #xFFFF))))
    (declare (type u32 bank a))
    (if (logbitp 14 *dsp-pcfg*)
        (mem-write 16 (+ +dsp-code+ (* (logand a #x3FFFF) 2)) v16 :le)
        (progn
          (setf (aref (ceva-dmem *dsp*) (logand a #xFFFF)) v16)
          (mem-write 16 (+ +dsp-data+ (* (logand a #xFFFF) 2)) v16 :le)))
    (when (logbitp 1 *dsp-pcfg*)
      (setq *dsp-padr* (logand (+ *dsp-padr* 1) #xFFFF))))
  nil)

;; the host's registers
(defdevice dsp :size #x40)
(defdevreg dsp pdata #x00 :place *dsp-pdata* :access :ro :read (dsp-pdata-read) :read-acts t
  :write ((dsp-pdata-write (logand v #xFFFF)) (setq *dsp-pdata* (logand v #xFFFF))))
(defdevreg dsp padr  #x04 :place *dsp-padr* :keep #xFFFF)
;; bit 0 falling starts the DSP
(defdevreg dsp pcfg  #x08 :place *dsp-pcfg* :keep #xFFFF
  :write ((when (and (logbitp 0 old) (not (logbitp 0 v)))
            (ceva-start *dsp* 0)
            (dsp-sync-dmem-in))
          (dsp-update-irq)))
(defdevreg dsp psts  #x0C :access :ro :read (dsp-compute-psts))
(defdevreg dsp psem  #x10 :place *dsp-psem* :access :ro :write ((setq *dsp-psem* (logior *dsp-psem* (logand v #xFFFF)))))
(defdevreg dsp pmask #x14 :place *dsp-pmask* :keep #xFFFF :write ((dsp-update-irq)))
;; a write clears the semaphore's bits
(defdevreg dsp pclear #x18 :place *dsp-pclear* :access :ro
  :write ((setq *dsp-sem* (logandc2 *dsp-sem* (logand v #xFFFF)))
          (dsp-update-irq)))
(defdevreg dsp sem   #x1C :place *dsp-sem* :access :ro)
;; the three mailboxes: a command sets its PSTS bit, reading a reply clears its own
(defdevreg dsp cmd (#x20 :count 3 :stride 8) :place (aref *dsp-cmd* i) :keep #xFFFF
  :write ((setq *dsp-psts* (logior *dsp-psts* (ash #x2000 i)))))
(defdevreg dsp rep (#x24 :count 3 :stride 8) :access :ro :read-acts t
  :read (progn (setq *dsp-psts* (logandc2 *dsp-psts* (ash #x0400 i)))
               (dsp-update-irq)
               (aref *dsp-rep* i)))
(define-device-access dsp :read dsp-register-read :write dsp-register-write)

;; CSND: 512 words, of which the channels' (four each) and the two captures' have a meaning here
(defdevice csnd :size #x800
  :rest (aref *csnd-regs* (ash off -2))
  :rest-write ((setf (aref *csnd-regs* (ash off -2)) v)))
;; bit 31 keys the channel on, from its address and size
(defdevreg csnd channel-control (#x000 :count 32 :stride 16) :place (aref *csnd-regs* (* i 4))
  :write ((when (logbitp 31 v)
            (setf (aref *csnd-ch-pos* i) (aref *csnd-regs* (+ (* i 4) 2))
                  (aref *csnd-ch-rem* i) (aref *csnd-regs* (+ (* i 4) 3))))))
(defdevreg csnd channel-address (#x008 :count 32 :stride 16) :place (aref *csnd-regs* (+ (* i 4) 2)))
(defdevreg csnd channel-size    (#x00C :count 32 :stride 16) :place (aref *csnd-regs* (+ (* i 4) 3)))
(defdevreg csnd capture-control (#x400 :count 2 :stride 16) :place (aref *csnd-regs* (+ 256 (* i 4)))
  :write ((when (logbitp 31 v) (csnd-run-capture i v))))
(defdevreg csnd capture-address (#x404 :count 2 :stride 16) :place (aref *csnd-regs* (+ 257 (* i 4))))
(defdevreg csnd capture-size    (#x408 :count 2 :stride 16) :place (aref *csnd-regs* (+ 258 (* i 4))))
(define-device-access csnd :read csnd-register-read :write csnd-register-write)

;; The host's window of 4 KiB: CSND's at 400h to BFFh, else a register of DSP's where an aligned address reaches one
(defbusmap dsp-window (:bits 12 :sizes (8 16 32) :order :le :aligned :own :open 0)
  (csnd #x400 #x800 :read (csnd-register-read off) :write (csnd-register-write off v))
  (host (:decode #x3 0) :read (dsp-register-read a) :write (dsp-register-write a v)))

(defun dsp-step-tick (steps)
  (declare (type u32 steps))
  (when (and (not (logbitp 0 *dsp-pcfg*)) (= (ceva-stop *dsp*) 0))
    (dotimes (i steps)
      (when (= (ceva-stop *dsp*) 0)
        (ceva-step *dsp*)
        (setq *lle-dsp-insns* (+ *lle-dsp-insns* 1))))
    ;; Expose APBP mailbox words if DSP writes dmem[#xF000..#xF003] reply block:
    ;; #xF000 = magic #x5A5A triggers reply + sem raise
    (when (= (aref (ceva-dmem *dsp*) #xF000) #x5A5A)
      (setf (aref (ceva-dmem *dsp*) #xF000) 0
            (aref *dsp-rep* 0) (aref (ceva-dmem *dsp*) #xF001)
            (aref *dsp-rep* 1) (aref (ceva-dmem *dsp*) #xF002)
            (aref *dsp-rep* 2) (aref (ceva-dmem *dsp*) #xF003))
      (setq *dsp-psts* (logior *dsp-psts* #x1C00)
            *dsp-sem* (logior *dsp-sem* 1))
      (dsp-update-irq)))
  nil)
