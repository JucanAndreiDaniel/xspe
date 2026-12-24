;;;; mapper.lisp - the cartridge's mapper: its PRG and CHR banks, its PRG RAM, its nametable wiring, the MMC3's IRQ.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [NESDEV] "NROM", "MMC1", "UxROM", "CNROM", "MMC3", "Mirroring". The CPU sees
;;;; PRG ROM through four 8 KiB windows at $8000, $A000, $C000 and $E000 and PRG
;;;; RAM at $6000; the PPU sees CHR through eight 1 KiB windows at $0000-$1FFF.
;;;; Each mapper sets the windows from its registers (MAPPER-BANKS):
;;;;
;;;; - NROM (0): 16 KiB of PRG mirrored or 32 KiB; 8 KiB of CHR.
;;;; - MMC1 (1): a write to $8000-$FFFF with bit 7 set empties the shift register
;;;;   and sets the PRG mode to 3; else bit 0 goes in, and the fifth bit writes
;;;;   the register $8000 (control: the wiring, the PRG mode, the CHR mode),
;;;;   $A000 or $C000 (the CHR banks, 4 KiB each, or 8 KiB from the first) or $E000
;;;;   (the 16 KiB PRG bank; bit 4 turns PRG RAM off). PRG mode 0 or 1 switches
;;;;   32 KiB, 2 fixes the first bank at $8000, 3 the last at $C000. A write on the
;;;;   cycle after another is not taken (a read-modify-write's second write). With
;;;;   more than 256 KiB of PRG, the first CHR bank's bit 4 picks the half (SUROM).
;;;; - UxROM (2): a write picks the 16 KiB bank at $8000; $C000 holds the last.
;;;; - CNROM (3): a write picks the 8 KiB CHR bank.
;;;; - MMC3 (4): $8000 picks the register (bits 0-2) and the modes (6: PRG, 7: CHR
;;;;   A12 inverted), $8001 writes it: R0 and R1 are 2 KiB CHR banks, R2-R5 1 KiB
;;;;   ones, R6 and R7 the 8 KiB PRG banks at $8000 (or $C000) and $A000, the
;;;;   second-last bank in the other window and the last at $E000. $A000 is the
;;;;   wiring, $A001 PRG RAM's enable (bit 7) and write protection (bit 6). $C000 is
;;;;   the IRQ latch, $C001 reloads the counter, $E000 turns the IRQ off (and drops
;;;;   it), $E001 on. The counter is clocked by a rise of the PPU's A12 after it was
;;;;   low for 3 CPU cycles (PPU-BUS): at 0 or after a reload it takes the latch,
;;;;   else it counts down, and at 0 with the IRQ on it asserts the IRQ.
;;;;
;;;; PRG RAM's size is the header's (cart.lisp). Power on fixes MMC1's last bank at
;;;; $C000 and leaves MMC3's PRG RAM on.
(in-package :sys.nes)

(declaim (type (simple-array u32 (4)) *prg-map*) (type (simple-array u32 (8)) *chr-map* *mmc3-r*)
         (type u8 *mmc1-shift* *mmc1-control* *mmc1-chr0* *mmc1-chr1* *mmc1-prg* *mmc3-select* *mmc3-ram*
               *irq-latch* *irq-count* *irq-reload* *irq-on* *a12*)
         (type u64 *mmc1-last* *a12-low-at*))
(defparameter *prg-map* (make-array 4 :element-type 'u32 :initial-element 0))   ; each 8 KiB window's PRG offset
(defparameter *chr-map* (make-array 8 :element-type 'u32 :initial-element 0))   ; each 1 KiB window's CHR offset
(defparameter *mmc1-shift* #x10)       ; the shift register, its marker bit at 4 when empty
(defparameter *mmc1-control* #x0C)
(defparameter *mmc1-chr0* 0)
(defparameter *mmc1-chr1* 0)
(defparameter *mmc1-prg* 0)
(defparameter *mmc1-last* 0)           ; the CPU cycle of the last write it saw
(defparameter *mmc3-r* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *mmc3-select* 0)
(defparameter *mmc3-ram* #x80)         ; $A001: bit 7 PRG RAM on, bit 6 its writes off
(defparameter *irq-latch* 0)
(defparameter *irq-count* 0)
(defparameter *irq-reload* 0)
(defparameter *irq-on* 0)
(defparameter *a12* 0)                 ; the PPU address bus's A12
(defparameter *a12-low-at* 0)          ; the master clock it last fell at

(defun prg-window (w bank)
  "PRG window W (8 KiB at $8000 + W x $2000) onto 8 KiB bank BANK, wrapped to the ROM's size"
  (declare (type u8 w) (type u32 bank))
  (setf (aref *prg-map* w) (mod (* bank 8192) *prg-size*))
  nil)

(defun chr-window (w bank)
  "CHR window W (1 KiB at W x $400) onto 1 KiB bank BANK, wrapped to the CHR's size"
  (declare (type u8 w) (type u32 bank))
  (setf (aref *chr-map* w) (mod (* bank 1024) *chr-size*))
  nil)

(defun mapper-banks ()
  "the windows from the mapper's registers"
  (let ((last8 (- (floor *prg-size* 8192) 1)))
    (declare (type u32 last8))
    (case *mapper*
      (1 (let* ((mode (logand (ash *mmc1-control* -2) 3))
                (big (if (> *prg-size* 262144) (* (logand *mmc1-chr0* #x10) 2) 0))   ; 256 KiB half, in 8 KiB banks
                (p (logand *mmc1-prg* 15)) (top (+ big 30)))
           (declare (type u32 mode big p top))
           (case mode
             ((0 1) (dotimes (w 4) (prg-window w (+ big (* (logand p 14) 2) w))))
             (2 (prg-window 0 big) (prg-window 1 (+ big 1))
                (prg-window 2 (+ big (* p 2))) (prg-window 3 (+ big (* p 2) 1)))
             (t (prg-window 0 (+ big (* p 2))) (prg-window 1 (+ big (* p 2) 1))
                (prg-window 2 (min top (- last8 1))) (prg-window 3 (min (+ top 1) last8))))
           (if (logbitp 4 *mmc1-control*)
               (dotimes (w 4) (chr-window w (+ (* *mmc1-chr0* 4) w)) (chr-window (+ w 4) (+ (* *mmc1-chr1* 4) w)))
               (dotimes (w 8) (chr-window w (+ (* (logand *mmc1-chr0* #x1E) 4) w))))
           (setq *mirror* (case (logand *mmc1-control* 3) (0 3) (1 4) (2 1) (t 0)))))
      (4 (let ((swap (logbitp 6 *mmc3-select*)) (inv (if (logbitp 7 *mmc3-select*) 4 0)))
           (prg-window (if swap 2 0) (aref *mmc3-r* 6))
           (prg-window 1 (aref *mmc3-r* 7))
           (prg-window (if swap 0 2) (- last8 1))
           (prg-window 3 last8)
           (chr-window (logxor 0 inv) (logand (aref *mmc3-r* 0) #xFE))
           (chr-window (logxor 1 inv) (logior (aref *mmc3-r* 0) 1))
           (chr-window (logxor 2 inv) (logand (aref *mmc3-r* 1) #xFE))
           (chr-window (logxor 3 inv) (logior (aref *mmc3-r* 1) 1))
           (dotimes (k 4) (chr-window (logxor (+ 4 k) inv) (aref *mmc3-r* (+ 2 k))))))
      (t nil)))
  nil)

(defun mapper-power-on ()
  "the mapper's registers at power on, and the windows they give"
  (setq *mmc1-shift* #x10 *mmc1-control* #x0C *mmc1-chr0* 0 *mmc1-chr1* 0 *mmc1-prg* 0 *mmc1-last* 0
        *mmc3-select* 0 *mmc3-ram* #x80 *irq-latch* 0 *irq-count* 0 *irq-reload* 0 *irq-on* 0
        *a12* 0 *a12-low-at* 0)
  (dotimes (k 8) (setf (aref *mmc3-r* k) 0))
  ;; NROM, UxROM and CNROM: the first banks, the last 16 KiB at $C000
  (let ((last8 (- (floor *prg-size* 8192) 1)))
    (declare (type u32 last8))
    (prg-window 0 0) (prg-window 1 1) (prg-window 2 (- last8 1)) (prg-window 3 last8))
  (dotimes (w 8) (chr-window w w))
  (mapper-banks)
  nil)

;; MMC1's registers, by address bits 13-14: what the fifth write of the shift register fills
(defdevice mmc1 :size 4 :width 8)
(defdevreg mmc1 control #x0 :place *mmc1-control*)
(defdevreg mmc1 chr0    #x1 :place *mmc1-chr0*)
(defdevreg mmc1 chr1    #x2 :place *mmc1-chr1*)
(defdevreg mmc1 prg     #x3 :place *mmc1-prg*)
(define-device-access mmc1 :read mmc1-reg-read :write mmc1-reg-write)

;; MMC3's registers: two at each 8 KiB from $8000, the even and the odd addresses (offset: bits 13-14, then bit 0)
(defdevice mmc3 :size 8 :width 8)
(defdevreg mmc3 bank-select #x0 :place *mmc3-select* :write ((mapper-banks)))
(defdevreg mmc3 bank-data   #x1 :place (aref *mmc3-r* (logand *mmc3-select* 7)) :write ((mapper-banks)))
(defdevreg mmc3 mirroring   #x2 :access :wo :keep 0
  :write ((unless (= *mirror* 2) (setq *mirror* (if (logbitp 0 v) 0 1)))))
(defdevreg mmc3 prg-ram     #x3 :access :wo :place *mmc3-ram*)
(defdevreg mmc3 irq-latch   #x4 :access :wo :place *irq-latch*)
(defdevreg mmc3 irq-reload  #x5 :access :wo :keep 0 :write ((setq *irq-count* 0 *irq-reload* 1)))
(defdevreg mmc3 irq-disable #x6 :access :wo :keep 0 :write ((setq *irq-on* 0) (irq-set +irq-mapper+ 0)))
(defdevreg mmc3 irq-enable  #x7 :access :wo :keep 0 :write ((setq *irq-on* 1)))
(define-device-access mmc3 :read mmc3-reg-read :write mmc3-reg-write)

(defun mapper-write (a v)
  "the CPU's write of V at A ($8000-$FFFF): the mapper's registers"
  (declare (type u16 a) (type u8 v))
  (case *mapper*
    (1 (unless (= *cycles* (+ *mmc1-last* 1))
         (if (logbitp 7 v)
             (setq *mmc1-shift* #x10 *mmc1-control* (logior *mmc1-control* #x0C))
             (let ((full (logand *mmc1-shift* 1)) (s (logior (ash *mmc1-shift* -1) (ash (logand v 1) 4))))
               (declare (type u8 full s))
               (if (= full 1)
                   (progn
                     (mmc1-reg-write (logand (ash a -13) 3) s)
                     (setq *mmc1-shift* #x10))
                   (setq *mmc1-shift* s))))
         (mapper-banks))
       (setq *mmc1-last* *cycles*))
    (2 (prg-window 0 (* v 2)) (prg-window 1 (+ (* v 2) 1)))
    (3 (dotimes (w 8) (chr-window w (+ (* v 8) w))))
    (4 (mmc3-reg-write (logior (logand (ash a -12) 6) (logand a 1)) v))
    (t nil))
  nil)

(defun prg-ram-on-p (write)
  "PRG RAM answers this access (WRITE 1 a write): MMC1's bit 4 of its PRG register, MMC3's $A001"
  (declare (type u8 write))
  (and (> *prg-ram-size* 0)
       (case *mapper*
         (1 (not (logbitp 4 *mmc1-prg*)))
         (4 (and (logbitp 7 *mmc3-ram*) (or (= write 0) (not (logbitp 6 *mmc3-ram*)))))
         (t t))))

(defun cart-drives-p (a)
  "the cartridge drives the CPU's data bus at A (its PRG ROM, its PRG RAM while on); $4000-$5FFF are nobody's here"
  (declare (type u16 a))
  (or (>= a #x8000) (and (>= a #x6000) (prg-ram-on-p 0))))

(defun cart-read (a open)
  "the CPU's read at A ($4020-$FFFF): the cartridge's byte, or OPEN, the data bus, where it drives nothing"
  (declare (type u16 a) (type u8 open))
  (cond ((>= a #x8000) (mem-read 8 (+ +prg-rom+ (aref *prg-map* (ash (- a #x8000) -13)) (logand a #x1FFF))))
        ((and (>= a #x6000) (prg-ram-on-p 0)) (mem-read 8 (+ +prg-ram+ (mod (- a #x6000) *prg-ram-size*))))
        (t open)))

(defun cart-write (a v)
  "the CPU's write of V at A ($4020-$FFFF): PRG RAM's, or the mapper's registers"
  (declare (type u16 a) (type u8 v))
  (cond ((>= a #x8000) (mapper-write a v))
        ((and (>= a #x6000) (prg-ram-on-p 1))
         (mem-write 8 (+ +prg-ram+ (mod (- a #x6000) *prg-ram-size*)) v)
         (setq *cart-dirty* 1))
        (t nil))
  nil)

(defun chr-read (a)
  "the pattern tables' byte at the PPU's A ($0000-$1FFF)"
  (declare (type u16 a))
  (mem-read 8 (+ +chr+ (aref *chr-map* (ash a -10)) (logand a #x3FF))))

(defun chr-write (a v)
  (declare (type u16 a) (type u8 v))
  (when (= *chr-ram* 1) (mem-write 8 (+ +chr+ (aref *chr-map* (ash a -10)) (logand a #x3FF)) v))
  nil)

(defun nametable-offset (a)
  "the console's nametable RAM's offset for the PPU's A ($2000-$3EFF), by the cartridge's wiring"
  (declare (type u16 a))
  (let ((n (logand a #x0FFF)))
    (declare (type u16 n))
    (case *mirror*
      (0 (logior (logand n #x3FF) (if (logbitp 11 n) #x400 0)))      ; horizontal: A11
      (1 (logand n #x7FF))                                            ; vertical: A10
      (3 (logand n #x3FF))                                            ; one screen, the first
      (4 (logior (logand n #x3FF) #x400))                             ; one screen, the second
      (t n))))

(defun ppu-bus (a)
  "the PPU's address bus at A: a rise of A12 after 3 CPU cycles low clocks the MMC3's IRQ counter; the time is the
   dot's own inside a dot (*PPU-NEXT*), the CPU's access's outside one"
  (declare (type u16 a))
  (let ((hi (if (logbitp 12 a) 1 0)) (now (min *master* *ppu-next*)))
    (declare (type u8 hi) (type u64 now))
    (cond ((and (= hi 1) (= *a12* 0))
           (when (and (= *mapper* 4) (>= (- now *a12-low-at*) (* 3 *cpu-div*))) (mmc3-clock))
           (setq *a12* 1))
          ((and (= hi 0) (= *a12* 1))
           (setq *a12* 0 *a12-low-at* now))
          (t nil)))
  nil)

(defun mmc3-clock ()
  "the IRQ counter's clock: the latch at 0 or after a reload, else one less; at 0 with the IRQ on, the IRQ"
  (if (or (= *irq-count* 0) (= *irq-reload* 1))
      (setq *irq-count* *irq-latch* *irq-reload* 0)
      (setq *irq-count* (- *irq-count* 1)))
  (when (and (= *irq-count* 0) (= *irq-on* 1)) (irq-set +irq-mapper+ 1))
  nil)
