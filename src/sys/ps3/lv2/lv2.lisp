;;;; lv2.lisp - LV2 syscalls: process, tty, timebase, memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The PPU's sc runs (lv2-syscall cpu) (dispatch.lisp), which calls the
;;;; DEFLV2 of the number in r11. Threads, synchronization, events and
;;;; time have their own files (thread.lisp, sync.lisp, event.lisp,
;;;; timer.lisp); the scheduler (sched.lisp) polls *HLE-STOP*.

;;; ---- run-loop requests ---------------------------------------------------------

(in-package :sys.ps3.lv2)

(defconstant hle-stop-none 0)
(defconstant hle-stop-thread 1)    ; the current PPU thread exited
(defconstant hle-stop-process 2)   ; the process exited

(declaim (type (unsigned-byte 32) *hle-stop*))
(defparameter *hle-stop* 0)

(defun hle-process-exit (status)
  (declare (type (signed-byte 32) status))
  (setq *hle-stop* hle-stop-process)
  (host-process-exit status))

;;; ---- process -------------------------------------------------------------------

;; a game is the process 0x01000500 of a retail console, started by the
;; system process 0x01000300
(defconstant process-pid #x01000500)
(defconstant process-ppid #x01000300)

(deflv2 22 "_sys_process_exit" ((status s32) (arg2 u32) (arg3 u32))
  (:returns void)
  (hle-process-exit status))

(deflv2-todo
  (3 "sys_process_exit3")
  (26 "_sys_process_exit2"))

;;; ---- the process's exception handler ------------------------------------------------
;;; Syscall 988 gives LV2 a handler for the exceptions of the process's PPU
;;; threads (a game's crash reporter). RPCS3's lv2/lv2.cpp has the number
;;; with part of its name (sys_dbg_..._ppu_exception_handler), does nothing
;;; for it and answers CELL_OK [RPCS3] (facts only); the word "register" of
;;; the name here and the arguments are *(unverified)*. An exception of a
;;; PPU thread ends the run, and the kit says which, so no handler is ever
;;; called: the call is answered and the handler not kept.

(deflv2 988 "sys_dbg_register_ppu_exception_handler" ()
  cell_ok)

;;; ---- tty -----------------------------------------------------------------------

(deflv2 403 "sys_tty_write" ((ch s32) (buf u32) (len u32) (pwritelen u32))
  (if (or (< ch 0) (> ch 15))
      cell_einval
      (let ((n (if (and (< len #x80000000) (> len 0)) (host-tty-write ch buf len) 0)))
        (when (/= pwritelen 0) (mem-write 32 pwritelen n))
        cell_ok)))

(deflv2-todo (402 "sys_tty_read"))

;;; ---- the console's temperature ---------------------------------------------------
;;; sys_game_get_temperature (383) answers the temperature of the CPU (SEL 0)
;;; or the RSX (SEL 1) in whole degrees Celsius in the word's top byte (what
;;; PKGi PS3 reads: temp >> 24, and 70 or more is high). There is no console
;;; here: the answer is a made-up 50, said once.

(defconstant game-temperature-celsius 50)
(declaim (type (unsigned-byte 1) *temperature-said*))
(defparameter *temperature-said* 0)

(defun temperature-reset () (setq *temperature-said* 0))

(deflv2 383 "sys_game_get_temperature" ((sel u32) (temperature u32))
  (cond ((> sel 1)
         (host-write-string "lv2: sys_game_get_temperature: no sensor ") (host-write-udec sel)
         (host-write-string " (0 the CPU, 1 the RSX)") (host-newline)
         cell_einval)
        ((= temperature 0) cell_efault)
        (t (when (= *temperature-said* 0)
             (setq *temperature-said* 1)
             (host-write-string "lv2: sys_game_get_temperature answers a made-up ")
             (host-write-udec game-temperature-celsius)
             (host-write-string " C for the CPU and the RSX (no console to read)") (host-newline))
           (mem-write 32 temperature (ash game-temperature-celsius 24))
           cell_ok)))

;;; ---- time ----------------------------------------------------------------------

(defconstant timebase-frequency 79800000)

(deflv2 147 "sys_time_get_timebase_frequency" ()
  (:returns u64)
  timebase-frequency)

;;; ---- memory --------------------------------------------------------------------

(defconstant sys_memory_page_size_64k #x200)
(defconstant sys_memory_page_size_1m #x400)

(define-guest-struct sys-memory-info
  (total-user-memory u32)
  (available-user-memory u32))

;; the bytes of user memory the mmapper's memory objects and the memory
;; containers hold (mmapper.lisp)
(declaim (type (unsigned-byte 32) *mm-used*))
(defparameter *mm-used* 0)

(defun user-memory-free ()
  "the bytes of user memory neither sys_memory_allocate nor the mmapper holds"
  (- (arena-size *user-arena*) (arena-used-bytes *user-arena*) *mm-used*))

(deflv2 348 "sys_memory_allocate" ((size u64) (flags u64) (alloc-addr u32))
  (let ((align (cond ((or (= flags 0) (= flags sys_memory_page_size_1m)) #x100000)
                     ((= flags sys_memory_page_size_64k) #x10000)
                     (t 0))))
    (cond ((= size 0) cell_ealign)
          ((= align 0) cell_einval)
          ((/= (mod size align) 0) cell_ealign)
          ((> size (user-memory-free)) cell_enomem)
          ((= alloc-addr 0) cell_efault)
          (t (let ((a (arena-alloc *user-arena* size align)))
               (cond ((= a 0) cell_enomem)
                     (t (mem-write 32 alloc-addr a) cell_ok)))))))

(deflv2 349 "sys_memory_free" ((addr u32))
  (if (= (arena-free *user-arena* addr) 0) cell_einval cell_ok))

(deflv2 352 "sys_memory_get_user_memory_size" ((mem-info u32))
  (if (= mem-info 0)
      cell_efault
      (progn
        (guest-set sys-memory-info total-user-memory mem-info (arena-size *user-arena*))
        (guest-set sys-memory-info available-user-memory mem-info (user-memory-free))
        cell_ok)))

(deflv2-todo
  (350 "sys_memory_allocate_from_container")
  (351 "sys_memory_get_page_attribute")
  (353 "sys_memory_get_user_memory_stat"))
