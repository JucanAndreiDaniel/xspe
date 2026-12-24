;;;; pflash.lisp - a CFI parallel flash, 8 bits wide, with the Intel command set: read array, status, program, block erase.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The flash QEMU puts at the top of a PC's 4 GiB for OVMF ([QEMU-PFLASH]:
;;;; hw/block/pflash_cfi01.c, hw/i386/pc_sysfw.c): 4 KiB blocks, a bank 8
;;;; bits wide. Its contents are a block of the staging area (PFLASH-ATTACH),
;;;; which a write changes for the run. A command is a byte written
;;;; anywhere in the flash:
;;;;
;;;;   FFh, 00h, F0h  read array: reads give the contents
;;;;   70h            read status: reads give the status register (bit 7
;;;;                  ready, 5 an erase failed, 4 a program failed)
;;;;   50h            clear the status, then read array
;;;;   10h, 40h       program: the next write stores its value
;;;;   20h, 28h       block erase: the block is all ones at once; D0h
;;;;                  confirms, FFh goes back to read array
;;;;   60h            block lock or unlock: D0h, 01h confirm (no block is
;;;;                  locked)
;;;;   90h, 98h       the device ID and the CFI query: reads give 0
;;;;
;;;; After a command other than read array, reads give the status (QEMU's
;;;; model: one byte, twice for a 32-bit read). A read-only flash fails
;;;; programs and erases in the status. The write-to-buffer command (E8h)
;;;; and an unknown sequence go back to read array, refused by name.

(in-package :dev.storage.pflash)

(defconstant +block+ 4096)
(defconstant +rf-buffer+ 0)
(defconstant +rf-sequence+ 1)

(defstruct (pflash (:include dev) (:conc-name pflash-))
  (ea 0 :type u32)            ; the contents: the staging area's
  (size 0 :type u32)
  (ro 0 :type u8)
  (cmd 0 :type u8)            ; 0 read array
  (wcycle 0 :type u8)
  (status #x80 :type u8)
  (writes 0 :type u32))       ; the bytes programmed and blocks erased (the machine's log)

(defun pflash-attach (f ea size ro)
  "F's contents the SIZE bytes at EA of the staging area, read only when RO is 1"
  (declare (type pflash f) (type u32 ea size) (type u8 ro))
  (setf (pflash-ea f) ea (pflash-size f) size (pflash-ro f) ro)
  nil)

(defun pflash-reset (f)
  (declare (type pflash f))
  (setf (pflash-cmd f) 0 (pflash-wcycle f) 0 (pflash-status f) #x80)
  nil)

(defun pflash-array-p (f)
  "reads give the contents (a machine may read them itself)"
  (declare (type pflash f))
  (= (pflash-cmd f) 0))

(defun read-array (f)
  (declare (type pflash f))
  (setf (pflash-cmd f) 0 (pflash-wcycle f) 0)
  nil)

(defun pflash-read (f off size)
  "SIZE bytes (1, 2, 4) at offset OFF"
  (declare (type pflash f) (type u32 off size))
  (let ((c (pflash-cmd f)))
    (declare (type u8 c))
    (cond ((= c 0)
           (let ((v 0))
             (declare (type u32 v))
             (dotimes (k size)
               (when (< (+ off k) (pflash-size f))
                 (setq v (logior v (ash (mem-read 8 (+ (pflash-ea f) off k)) (* 8 k))))))
             v))
          ((or (= c #x90) (= c #x98)) 0)
          (t (let ((s (pflash-status f))) (if (> size 2) (logior s (ash s 16)) s))))))

(defun program (f off size v)
  (declare (type pflash f) (type u32 off size v))
  (if (= (pflash-ro f) 1)
      (setf (pflash-status f) (logior (pflash-status f) #x10))
      (dotimes (k size)
        (when (< (+ off k) (pflash-size f))
          (mem-write 8 (+ (pflash-ea f) off k) (ldb (byte 8 (* 8 k)) v))
          (setf (pflash-writes f) (+ (pflash-writes f) 1)))))
  (setf (pflash-status f) (logior (pflash-status f) #x80))
  nil)

(defun erase (f off)
  (declare (type pflash f) (type u32 off))
  (if (= (pflash-ro f) 1)
      (setf (pflash-status f) (logior (pflash-status f) #x20))
      (let ((b (logand off (wrap 32 (lognot (- +block+ 1))))))
        (declare (type u32 b))
        (when (< b (pflash-size f))
          (dotimes (k +block+) (mem-write 8 (+ (pflash-ea f) b k) #xFF))
          (setf (pflash-writes f) (+ (pflash-writes f) 1)))))
  (setf (pflash-status f) (logior (pflash-status f) #x80))
  nil)

;; what follows 20h, 28h and 60h: B is the second byte, C the command that waits for it
(defcommands pflash-confirm
  :width 8 :state (pflash f) :with ((c u32) (b u32))
  :unknown ((dev-refuse f +rf-sequence+ "pflash: " (hex b 2) " after " (hex c 2)) (read-array f))
  :doc "the second write of an erase or a lock")
(definsn pflash-confirm confirm-d0 "11010000"
  (setf (pflash-wcycle f) 0 (pflash-status f) (logior (pflash-status f) #x80)))
(definsn pflash-confirm confirm-01 "00000001" (:when (= c #x60))
  (setf (pflash-wcycle f) 0 (pflash-status f) (logior (pflash-status f) #x80)))
(definsn pflash-confirm confirm-read-array "11111111"
  (read-array f))
(define-commands pflash-confirm :run pflash-confirm)

;; the commands: B the byte, then, for some, a second write of V, SIZE bytes at OFF
(defcommands pflash-command
  :width 8 :state (pflash f) :with ((off u32) (size u32) (v u32)) :item b
  :step (pflash-wcycle f) :word (pflash-cmd f) :answers u32
  ;; the step is 1 where the byte is a command, more where it is a write that no command waits for
  :unknown ((when (= (pflash-wcycle f) 1)
              (dev-refuse f +rf-sequence+ "pflash: an unknown command " (hex (pflash-cmd f) 2)))
            (read-array f)
            0)
  :doc "the Intel command set")

(definsn pflash-command read-array "11111111" (read-array f) 0)
(definsn pflash-command read-array-00 "00000000" (read-array f) 0)
(definsn pflash-command read-array-f0 "11110000" (read-array f) 0)
(definsn pflash-command clear-status "01010000" (setf (pflash-status f) 0) (read-array f) 0)
(definsn pflash-command read-status "01110000" (setf (pflash-cmd f) #x70) 0)
(definsn pflash-command device-id "10010000" (setf (pflash-cmd f) #x90) 0)
(definsn pflash-command program "00010000"
  (:then ((program f off size v) (setf (pflash-wcycle f) 0) 0))
  0)
(definsn pflash-command program-40 "01000000"
  (:then ((program f off size v) (setf (pflash-wcycle f) 0) 0))
  0)
(definsn pflash-command block-erase "0010-000" (:doc "20h, 28h: the block is all ones at once")
  (:then ((pflash-confirm f (pflash-cmd f) b b) 0))
  (erase f off)
  0)
(definsn pflash-command lock "01100000" (:doc "block lock or unlock")
  (:then ((pflash-confirm f (pflash-cmd f) b b) 0))
  0)
(definsn pflash-command cfi-query "10011000"
  ;; FFh reads the array, anything else stays in the query
  (:then ((if (= b #xFF) (read-array f) (setf (pflash-wcycle f) 1)) 0))
  0)
(definsn pflash-command write-to-buffer "11101000"
  (dev-refuse f +rf-buffer+ "pflash: write to buffer (E8h) is not described")
  (read-array f)
  0)
(define-commands pflash-command :take pflash-command)

(defun pflash-write (f off size v)
  "SIZE bytes (1, 2, 4) written V at offset OFF: a command, or the data a command waits for"
  (declare (type pflash f) (type u32 off size v))
  (pflash-command f off size v (logand v #xFF))
  nil)
