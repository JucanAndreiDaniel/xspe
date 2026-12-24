;;;; mem.lisp - TKG4 Z80 64 KiB memory map, i8255A PPI, controls, DIPs and latches.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.dkong)

(defun dk-set-inputs (p1 p2 sys dip)
  (declare (type u8 p1 p2 sys dip))
  (setq *in-p1* p1 *in-p2* p2 *in-sys* sys *in-dip* dip)
  nil)

;;; ---- Z80 bus (redefining src/isa/z80/bus.lisp) -------------------------------------------------

(defbusmap dk (:bits 16 :sizes (8) :open #xFF :peek (8 (8 isa.z80::z80-rec-peek8)) :for ((isa.z80::z80-bus))
               :rom-p isa.z80::z80-rec-code-p)
  (rom    #x0000 #x4000 :rom +zrom+ :wraps *zrom-size* :when (> *zrom-size* 0))
  (no-rom #x0000 #x4000 :read 0 :quiet t)
  (wram   #x6000 #x1000 :ram +wram+)
  (oam    #x7000 #x0400 :ram +oam+)
  (vram   #x7400 #x0400 :ram +vram+)
  ;; a write to port A is the sound latch too
  (ppi-a  #x7800 1 :write (ppi-write 0 v) :after-write (dk-sound-latch v))
  (ppi    #x7800 4 :read (ppi-read off) :write (ppi-write off v) :quiet t)
  (p1     #x7C00 1 :value *in-p1* :access :ro)
  (sound  #x7C00 1 :write (dk-sound-latch v))
  (p2     #x7C80 1 :value *in-p2* :access :ro)
  (sys    #x7D00 1 :value *in-sys* :access :ro)
  (dip    #x7D80 1 :value *in-dip* :access :ro)
  ;; eight trigger lines, one address each; the sixth is the sound CPU's T0 pin too
  (t0     #x7D05 1 :write (dk-discrete-trigger (ash (logand v 1) 5))
          :after-write (setf (mcs48-t0 *mcu*) (logand v 1)))
  (discrete #x7D00 8 :write (dk-discrete-trigger (ash (logand v 1) off)))
  (flip   #x7D82 1 :value *flip-screen* :store-mask 1 :access :wo)
  (nmi-en #x7D84 1 :value *nmi-en* :store-mask 1 :access :wo)
  (palette #x7D85 3 :value *pal-bank* :store-mask 3 :access :wo))
