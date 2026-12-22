;;;; key1.lisp - the card's KEY1 encryption: Blowfish keyed by the game code over the ARM7 BIOS's table.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2016-2026 melonDS team
;;;; Copyright 2026 the ScarletNX contributors
;;;;
;;;; Ported from [SCARLETNX-NDS] src/nds/cartridge/key1.c, which is melonDS's
;;;; NDSCart.cpp at 497aa6c (Key1_Encrypt, Key1_Decrypt, Key1_ApplyKeycode,
;;;; Key1_InitKeycode, DecryptSecureArea; GPL-3.0-or-later), which GBATEK's
;;;; "DS Encryption by Gamecode/Idcode (KEY1)" gives as encrypt_64bit,
;;;; apply_keycode, init_keycode and gamecart_decryption. A card holds the
;;;; first 2 KiB of its secure area (the ARM9 program's start, 4000h-7FFFh)
;;;; encrypted with it; the firmware decrypts them as it boots the card, checks
;;;; that they start with the ID "encryObj" and writes E7FFDEFFh twice over
;;;; the ID. The key is the P array (18 words) and the four S boxes (256 words
;;;; each) at 30h of the DS's ARM7 BIOS (16 KiB, CRC-32 1280F0D5h, the one
;;;; melonDS knows), which only the user has (card.lisp: --bios7).

(in-package :sys.nds)

(defconstant +key1-words+ #x412)
(defconstant +key1-table-at+ #x30)
(defconstant +bios7-size+ #x4000)
(defconstant +bios7-crc32+ #x1280F0D5)
(defconstant +secure-destroyed+ #xE7FFDEFF)

(declaim (type (simple-array u32 (1042)) *key1*) (type u32 *k1-x* *k1-y*))
(defparameter *key1* (make-array 1042 :element-type 'u32 :initial-element 0))
(defparameter *k1-x* 0)                  ; the block in work: its low word
(defparameter *k1-y* 0)                  ; its high word

(defun key1-f (z)
  (declare (type u32 z))
  (let ((x (aref *key1* (+ #x012 (ldb (byte 8 24) z)))))
    (declare (type u32 x))
    (setq x (wrap 32 (+ x (aref *key1* (+ #x112 (ldb (byte 8 16) z))))))
    (setq x (logxor x (aref *key1* (+ #x212 (ldb (byte 8 8) z)))))
    (wrap 32 (+ x (aref *key1* (+ #x312 (ldb (byte 8 0) z)))))))

(defun key1-encrypt ()
  "the block *K1-X* (low word), *K1-Y* (high word) encrypted in place"
  (let ((y *k1-x*) (x *k1-y*))
    (declare (type u32 x y))
    (dotimes (i 16)
      (let ((z (logxor (aref *key1* i) x)))
        (setq x (logxor (key1-f z) y) y z)))
    (setq *k1-x* (logxor x (aref *key1* #x10)) *k1-y* (logxor y (aref *key1* #x11))))
  nil)

(defun key1-decrypt ()
  (let ((y *k1-x*) (x *k1-y*) (i #x11))
    (declare (type u32 x y i))
    (loop while (>= i 2)
          do (let ((z (logxor (aref *key1* i) x)))
               (setq x (logxor (key1-f z) y) y z))
             (setq i (- i 1)))
    (setq *k1-x* (logxor x (aref *key1* 1)) *k1-y* (logxor y (aref *key1* 0))))
  nil)

(declaim (type (simple-array u32 (3)) *k1-code*))
(defparameter *k1-code* (make-array 3 :element-type 'u32 :initial-element 0))

(defun key1-apply-code ()
  "Key1_ApplyKeycode with the card's modulo, 8 bytes"
  (setq *k1-x* (aref *k1-code* 1) *k1-y* (aref *k1-code* 2))
  (key1-encrypt)
  (setf (aref *k1-code* 1) *k1-x* (aref *k1-code* 2) *k1-y*)
  (setq *k1-x* (aref *k1-code* 0) *k1-y* (aref *k1-code* 1))
  (key1-encrypt)
  (setf (aref *k1-code* 0) *k1-x* (aref *k1-code* 1) *k1-y*)
  (dotimes (i 18)
    (setf (aref *key1* i) (logxor (aref *key1* i) (bswap 32 (aref *k1-code* (logand i 1))))))
  (setq *k1-x* 0 *k1-y* 0)
  (let ((i 0))
    (declare (type u32 i))
    (loop while (< i +key1-words+)
          do (key1-encrypt)
             (setf (aref *key1* i) *k1-y* (aref *key1* (+ i 1)) *k1-x*)
             (setq i (+ i 2))))
  nil)

(defun key1-init (table idcode level)
  "the key for IDCODE (the game code) from the BIOS's table at guest TABLE, the code applied LEVEL times"
  (declare (type u32 table idcode) (type u8 level))
  (dotimes (i +key1-words+) (setf (aref *key1* i) (mem-read 32 (+ table (* 4 i)) :le)))
  (setf (aref *k1-code* 0) idcode (aref *k1-code* 1) (ash idcode -1) (aref *k1-code* 2) (wrap 32 (ash idcode 1)))
  (when (>= level 1) (key1-apply-code))
  (when (>= level 2) (key1-apply-code))
  (setf (aref *k1-code* 1) (wrap 32 (ash (aref *k1-code* 1) 1)) (aref *k1-code* 2) (ash (aref *k1-code* 2) -1))
  (when (>= level 3) (key1-apply-code))
  nil)

(defun key1-decrypt-at (ea)
  (declare (type u32 ea))
  (setq *k1-x* (mem-read 32 ea :le) *k1-y* (mem-read 32 (+ ea 4) :le))
  (key1-decrypt)
  (mem-write 32 ea *k1-x* :le)
  (mem-write 32 (+ ea 4) *k1-y* :le)
  nil)

(defun key1-encrypt-at (ea)
  (declare (type u32 ea))
  (setq *k1-x* (mem-read 32 ea :le) *k1-y* (mem-read 32 (+ ea 4) :le))
  (key1-encrypt)
  (mem-write 32 ea *k1-x* :le)
  (mem-write 32 (+ ea 4) *k1-y* :le)
  nil)

(defun key1-secure-encrypt (area table gamecode)
  "KEY1-SECURE-DECRYPT's inverse: the 2 KiB at guest AREA, decrypted, as the card holds them, the ID \"encryObj\" first"
  (declare (type u32 area table gamecode))
  (mem-write 32 area #x72636E65 :le)
  (mem-write 32 (+ area 4) #x6A624F79 :le)
  (key1-init table gamecode 3)
  (let ((at 0))
    (declare (type u32 at))
    (loop while (< at #x800) do (key1-encrypt-at (+ area at)) (setq at (+ at 8))))
  (key1-init table gamecode 2)
  (key1-encrypt-at area)
  nil)

(defun key1-secure-decrypt (area table gamecode)
  "the 2 KiB at guest AREA as the card holds them, decrypted in place as the firmware does: the first block
   at level 2, then every block at level 3 -> T when they start with the ID \"encryObj\""
  (declare (type u32 area table gamecode))
  (key1-init table gamecode 2)
  (key1-decrypt-at area)
  (key1-init table gamecode 3)
  (let ((at 0))
    (declare (type u32 at))
    (loop while (< at #x800) do (key1-decrypt-at (+ area at)) (setq at (+ at 8))))
  (and (= (mem-read 32 area :le) #x72636E65) (= (mem-read 32 (+ area 4) :le) #x6A624F79)))
