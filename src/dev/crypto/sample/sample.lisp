;;;; sample.lisp - sample cipher: keys and blocks in guest memory, AES from lib.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shows a command register whose :write calls the shared cipher; no cipher of its own.

(in-package :dev.crypto.sample)

(defconstant +rf-bad-cmd+ 0)

(defstruct (sample-crypto (:include dev))
  (cmd 0 :type u32)
  (status 0 :type u32)
  (key-ea 0 :type u32)
  (src-ea 0 :type u32)
  (ops 0 :type u64))

(defun sample-crypto-command (c cmd)
  "1 encrypts the 16 bytes at SRC-EA in place with the AES-128 key at KEY-EA."
  (declare (type sample-crypto c) (type u32 cmd))
  (cond ((= cmd 1)
         (aes-set-key (sample-crypto-key-ea c) 128)
         (aes-ecb-encrypt (sample-crypto-src-ea c) 16)
         (set-devfield sample-crypto status done 1)
         (setf (sample-crypto-ops c) (+ (sample-crypto-ops c) 1)
               (dev-irq c) 1))
        ((/= cmd 0)
         (dev-refuse c +rf-bad-cmd+ "sample-crypto: unsupported command " (hex cmd 8))))
  nil)

(defdevice sample-crypto :size #x1000 :lanes t :state (sample-crypto c :declared t)
  :rest (dev-read c off)
  :rest-write ((dev-store c off v mask)))

(defdevreg sample-crypto cmd    #x00 :write ((sample-crypto-command c written)))
(defdevreg sample-crypto status #x04 :fields ((done 0 1 :w1c))
  :write ((when (= (sample-crypto-status c) 0) (setf (dev-irq c) 0))))
(defdevreg sample-crypto key-ea #x08)
(defdevreg sample-crypto src-ea #x0C)

(define-device-access sample-crypto)

(defun sample-crypto-reset (c)
  (declare (type sample-crypto c))
  (dev-reset c)
  (sample-crypto-registers-reset c)
  (setf (sample-crypto-ops c) 0)
  nil)
