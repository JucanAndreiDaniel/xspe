;;;; package.lisp - the DEV.MISC.TPMTIS package: TCG PC Client TPM 2.0 TIS (FIFO) interface.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.misc.tpmtis
  (:use :cl :core :lib :dev)
  (:export
    #:+tpm-localities+ #:+tpm-buf-size+
    #:+tpm-state-idle+ #:+tpm-state-ready+ #:+tpm-state-reception+
    #:+tpm-state-execution+ #:+tpm-state-completion+
    #:tpmtis #:make-tpmtis #:tpmtis-reset #:tpmtis-read #:tpmtis-write
    #:tpmtis-active-loc #:tpmtis-state #:tpmtis-buf #:tpmtis-rx-len #:tpmtis-tx-len
    #:tpmtis-execute-cmd))
