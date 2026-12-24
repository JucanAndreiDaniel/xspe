;;;; sdmmc.lisp - Tegra's SDMMC: the standard SD host controller with Tegra's capabilities and vendor registers 100h-1FFh.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; src/dev/storage/sdhci with what Tegra adds, as [HEKATE] bdk/storage/sdmmc_t210.h
;;;; and sdmmc_driver.c give it (the T210 TRM "SDMMC", not read here:
;;;; *unverified* beyond that use). Each controller's window is 200h bytes
;;;; (SDMMC1-4 at 700B0000h + 200h * n).
;;;;
;;;;   40h CAPABILITIES 376CD08Ch: 12 MHz timeout clock, 208 MHz base clock,
;;;;       512-byte blocks, 8-bit, ADMA2, high speed, SDMA, 3.3/3.0/1.8 V,
;;;;       64-bit addressing, asynchronous interrupts, removable
;;;;   44h CAPABILITIES_HI 10002F73h: SDR50, SDR104, drive types A-D, retuning
;;;;   FEh the version 0303h (version 4.00)
;;;;   1B0h DLLCAL_CFG: CALIBRATE (31) clears itself; 1BCh DLLCAL_CFG_STA:
;;;;       ACTIVE (31) reads 0, the calibration done
;;;;   1C0h VENDOR_TUNING_CNTRL0: TAP_HW_UPDATED (17) and the tuning tries, kept
;;;;   1E4h AUTO_CAL_CONFIG: START (31) clears itself; 1ECh AUTO_CAL_STATUS:
;;;;       ACTIVE (31) reads 0, PU_OFFSET (4:0) 10h, PD_OFFSET (12:8) 10h
;;;;       (non-open/non-shorted model values, UNVERIFIED)
;;;;
;;;; The other vendor registers read back what was written.

(in-package :dev.soc.tegra)

(defstruct (tegra-sdmmc (:include sdhci) (:conc-name tsdmmc-)))

(defun tsdmmc-reset (s)
  "after the controller's reset: its capabilities and version"
  (declare (type tegra-sdmmc s))
  (dev-reset s)
  (sdhci-reset s 1)
  (setf (dev-irq s) 0
        (dev-reg s #x40) #x376CD08C (dev-reg s #x44) #x10002F73 (dev-reg s #xFC) (ash #x0303 16))
  nil)

(defun tsdmmc-boot (s)
  "VENDOR_BOOT_CNTRL.BOOT_EN: trigger JEDEC eMMC boot-stream mode and stream via DMA or PIO"
  (declare (type tegra-sdmmc s))
  (let ((card (sdhci-card s)))
    (when (and (= (sd-mmc card) 1) (sd-present-p card))
      (sd-command card 0 #xFFFFFFFA)
      (when (= (sd-boot card) 1)
        (if (logbitp 0 (dev-reg s #x0C))
            (sdhci-data s)
            (sdhci-pio-start s)))))
  nil)

;; the vendor registers, above the SDHCI's 00h..FFh: by the exact offset, and what is not listed reads back
(defdevice tsdmmc-vendor :size #x200 :width 32 :lanes t :aligned t :state (tegra-sdmmc s :declared t)
  :rest (dev-read s off) :rest-write ((dev-store s off v mask)))
(defmacro deftsdmmcreg (name offset &rest options)
  `(defdevreg tsdmmc-vendor ,name ,offset :place (dev-reg s ,offset) ,@options))
;; VENDOR_BOOT_CNTRL: BOOT_EN (bit 0) is not kept
(deftsdmmcreg boot-control #x104 :keep #xFFFFFFFE
  :write ((when (logbitp 0 written)
            (setf (dev-reg s #x108) 0)
            (tsdmmc-boot s))))
(deftsdmmcreg boot-status #x108 :fields ((pending 0 32 :w1c)))
;; DLLCAL_CFG's and AUTO_CAL_CONFIG's start bits clear themselves
(deftsdmmcreg dllcal-config   #x1B0 :keep #x7FFFFFFF)
(deftsdmmcreg autocal-config  #x1E4 :keep #x7FFFFFFF)
(deftsdmmcreg dllcal-status   #x1BC :access :ro :read (logand (dev-reg s #x1BC) #x7FFFFFFF))
(deftsdmmcreg autocal-status  #x1EC :access :ro :read (logior (logand (dev-reg s #x1EC) #x7FFFE0E0) #x1010))
(define-device-access tsdmmc-vendor)

(defun tsdmmc-read (s off)
  (declare (type tegra-sdmmc s) (type u32 off))
  (cond ((>= off #x200) 0)
        ((< off #x100) (sdhci-read s off))
        (t (tsdmmc-vendor-read s off))))

(defun tsdmmc-write (s off v mask)
  (declare (type tegra-sdmmc s) (type u32 off v mask))
  (cond ((>= off #x200) nil)
        ((< off #x100) (sdhci-write s off v mask))
        (t (tsdmmc-vendor-write s off v mask)))
  nil)
