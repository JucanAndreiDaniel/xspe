;;;; package.lisp - the ISA.TRICORE package (Infineon TriCore TC1.3 through TC1.6.2).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.tricore
  (:use :cl :core)
  (:export
   #:tricore #:make-tricore #:tricore-p
   #:tricore-d #:tricore-a #:tricore-psw #:tricore-pcxi #:tricore-fcx #:tricore-lcx
   #:tricore-syscon #:tricore-btv #:tricore-biv #:tricore-icr #:tricore-isp
   #:tricore-cpu-id #:tricore-core-id
   #:tricore-dprs #:tricore-cprs #:tricore-dpre #:tricore-dpwe #:tricore-cpxe
   #:tricore-csfr #:tricore-pc #:tricore-npc #:tricore-exc #:tricore-tin
   #:tricore-stop #:tricore-refused #:tricore-sys-mode
   #:+exc-none+ #:+exc-mmu+ #:+exc-prot+ #:+exc-inst+ #:+exc-ctx+
   #:+exc-bus+ #:+exc-assert+ #:+exc-syscall+ #:+exc-nmi+ #:+exc-debug+ #:+exc-refused+
   #:+refused-undescribed+
   #:+tin-priv+ #:+tin-mpr+ #:+tin-mpw+ #:+tin-mpx+
   #:+tin-fcd+ #:+tin-fcu+ #:+tin-csu+ #:+tin-ctyp+
   #:+tin-ovf+ #:+tin-sovf+
   #:+syscon-fcdsf+ #:+syscon-proten+ #:+syscon-tproten+
   #:+icr-ccpn-mask+ #:+icr-ie-bit+ #:+icr-pipn-shift+
   #:+pcxi-pcx-mask+ #:+pcxi-ul-bit+ #:+pcxi-pie-bit+ #:+pcxi-pcpn-shift+
   #:tc-models #:tc-model-isa #:tc-encodings #:tc-encoding #:tc-csfrs
   #:tc-csfr-read #:tc-csfr-write #:tc-set-cpu-id
   #:tc-csa-ea #:tc-save-upper-ctx #:tc-restore-upper-ctx
   #:tc-save-lower-ctx #:tc-restore-lower-ctx
   #:tc-mpu-check #:tc-raise-irq #:tc-clear-irq #:tc-irq-pending-p
   #:tc-take-trap #:tc-take-interrupt #:tc-reset
   #:tc-load #:tc-store #:tc-encode #:tc-assemble #:tc-write-code
   #:tc13-step #:tc13-run #:tc13-start #:tc13-sys-start #:tc13-decode16 #:tc13-decode32
   #:tc131-step #:tc131-run #:tc131-start #:tc131-sys-start #:tc131-decode16 #:tc131-decode32
   #:tc16-step #:tc16-run #:tc16-start #:tc16-sys-start #:tc16-decode16 #:tc16-decode32
   #:tc161-step #:tc161-run #:tc161-start #:tc161-sys-start #:tc161-decode16 #:tc161-decode32
   #:tc162-step #:tc162-run #:tc162-start #:tc162-sys-start #:tc162-decode16 #:tc162-decode32))
