;;;; package.lisp - the DEV.STORAGE.SCSI package: generic SCSI target core, LSI 53C895A and NCR 53C9x ESP HBAs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.storage.scsi
  (:use :cl :core :lib :dev :dev.bus.pci :dev.storage.blk)
  (:export
    ;; SCSI status, phase, and sense constants (target.lisp)
    #:+scsi-good+ #:+scsi-check-cond+ #:+scsi-busy+
    #:+scsi-phase-dout+ #:+scsi-phase-din+ #:+scsi-phase-cmd+
    #:+scsi-phase-stat+ #:+scsi-phase-mout+ #:+scsi-phase-min+
    #:+scsi-dir-none+ #:+scsi-dir-in+ #:+scsi-dir-out+
    #:+scsi-sk-none+ #:+scsi-sk-not-ready+ #:+scsi-sk-illegal+ #:+scsi-sk-unit-attn+ #:+scsi-sk-data-prot+
    ;; Generic SCSI target (target.lisp)
    #:scsi-target #:make-scsi-target #:scsi-target-reset #:scsi-target-attach #:scsi-target-detach
    #:scsi-target-present #:scsi-target-block-size #:scsi-target-status #:scsi-target-dir #:scsi-target-xfer-len
    #:scsi-target-sense-key #:scsi-target-asc #:scsi-target-ascq
    #:scsi-exec-cdb #:scsi-read-byte #:scsi-write-byte #:scsi-complete-write
    ;; LSI/Symbios 53C895A HBA (hba.lisp)
    #:lsi53c895a #:make-lsi53c895a #:lsi53c895a-reset #:lsi53c895a-attach
    #:lsi53c895a-read #:lsi53c895a-write #:lsi53c895a-read-part #:lsi53c895a-write-part
    #:lsi53c895a-pci-read #:lsi53c895a-pci-write
    #:lsi53c895a-cfg #:lsi53c895a-pirq #:lsi53c895a-dsp #:lsi53c895a-istat #:lsi53c895a-dstat
    ;; NCR 53C9x ESP HBA (hba.lisp)
    #:esp53c9x #:make-esp53c9x #:esp53c9x-reset #:esp53c9x-attach
    #:esp53c9x-read #:esp53c9x-write #:esp53c9x-dma-step))
