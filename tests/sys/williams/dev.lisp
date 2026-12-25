;;;; dev.lisp - Williams 6809 board unit tests: palette, SC2 blitter, dual PIAs, watchdog.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.williams)

(defparameter *fails* 0)

(defun chk (name got want)
  (when (/= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~8,'0X want ~8,'0X~%" name got want)))

(defun run-tests ()
  (wms-power-on 1)
  ;; BBGGGRRR palette writes
  (wms-bus-write8 #xC001 #x07) ; red
  (wms-bus-write8 #xC002 #x38) ; green
  (wms-bus-write8 #xC003 #xC0) ; blue
  (chk "pal-r" (wms-pal-rgb 1) #xFF0000)
  (chk "pal-g" (wms-pal-rgb 2) #x00FF00)
  (chk "pal-b" (wms-pal-rgb 3) #x0000FF)
  ;; Solid SC2 DMA blit at (0,0), 2 bytes wide x 4 rows, color 12h
  (wms-bus-write8 #xCA01 #x12)
  (wms-bus-write8 #xCA04 #x00) (wms-bus-write8 #xCA05 #x00)
  (wms-bus-write8 #xCA06 #x02) (wms-bus-write8 #xCA07 #x04)
  (wms-bus-write8 #xCA00 #x12) ; solid + dst_stride256
  (wms-latch-picture)
  (chk "blit-cnt" *blit-count* 1)
  (chk "pix-even" (screen-pixel 0 0) #xFF0000)
  (chk "pix-odd"  (screen-pixel 1 0) #x00FF00)
  (chk "pix-out"  (screen-pixel 10 0) #x000000)
  ;; Transparent foreground-only copy from linear source at 9000h (30h -> keep low nibble!)
  (wms-bus-write8 #x9000 #x30)
  (wms-bus-write8 #xCA02 #x90) (wms-bus-write8 #xCA03 #x00)
  (wms-bus-write8 #xCA04 #x00) (wms-bus-write8 #xCA05 #x00)
  (wms-bus-write8 #xCA06 #x01) (wms-bus-write8 #xCA07 #x01)
  (wms-bus-write8 #xCA00 #x0A) ; fg-only + dst_stride256
  (wms-latch-picture)
  (chk "fg-hi" (screen-pixel 0 0) #x0000FF)
  (chk "fg-lo-kept" (screen-pixel 1 0) #x00FF00)
  ;; Watchdog kick
  (wms-bus-write8 #xCBFF #x39)
  (chk "watchdog" *watchdog-kicks* 1)
  ;; PIA0 CB1 rising-edge IRQ wired to 6809 IRQ
  (wms-bus-write8 #xC807 #x07)
  (pia-cb1-edge *pia0* 0)
  (pia-cb1-edge *pia0* 1)
  (wms-update-irq)
  (chk "pia-irq" (m6809-irq *cpu*) 1)
  (wms-bus-read8 #xC806)
  (chk "pia-irq-clr" (m6809-irq *cpu*) 0)
  (format t "williams_dev: ~D failures~%" *fails*))

(run-tests)
