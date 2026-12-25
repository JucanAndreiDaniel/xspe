;;;; sputhread.lisp - an SPU's thread for a kit that runs on LV2: its start and its end.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; For whoever gives an SPU work (src/rec/spulink.lisp): one group with one thread in it, whose program is a piece of guest
;;;; memory. A host layer over LV2's calls, as host.lisp, after which it is loaded.

(in-package :os.lv2)

(declaim (type u32 *spu-group*))
(defparameter *spu-group* 0 "the thread's group, 0: none")
(define-run-variables *spu-group*)

(defconstant +spu-segment-copy+ 1)        ; sys_spu_segment_type_copy
(defconstant +spu-priority+ 100)

(defun spu-addr (ea n)
  "the address that LV2 and an SPU have for the N bytes of guest memory at EA"
  (declare (type u32 ea n))
  (wrap 32 (host-dev-guest-addr ea n)))

(defmacro spu-must (call &rest args)
  "LV2's CALL, without which there is no thread: its error is said, and SPU-THREAD-BEGIN ends"
  `(when (/= (multiple-value-bind (r) (lv2-call (,call what) ,@args) r) 0)
     (return-from spu-thread-begin -1)))

(defun spu-thread-begin (what a code n at x y z)
  "SPU-THREAD-START; a group that was made for nothing stays"
  (declare (type string what) (type u32 a code n at x y z))
  ;; A: the image, its one segment, the group's attributes, the thread's, the arguments; two answers; the name
  (let ((segment (+ a 16)) (group (+ a 48)) (thread (+ a 64)) (given (+ a 80)) (answer (+ a 128)) (name (+ a 160)))
    (declare (type u32 segment group thread given answer name))
    (dotimes (i 64) (mem-write 32 (+ a (* 4 i)) 0))
    (put-literal name "spu")
    (guest-set sys-spu-image entry a at)
    (guest-set sys-spu-image segs a (spu-addr segment (guest-sizeof sys-spu-segment)))
    (guest-set sys-spu-image nsegs a 1)
    (guest-set sys-spu-segment type segment +spu-segment-copy+)
    (guest-set sys-spu-segment ls segment at)
    (guest-set sys-spu-segment size segment n)
    (guest-set sys-spu-segment addr segment (spu-addr code n))
    (guest-set sys-spu-group-attribute nsize group 4)
    (guest-set sys-spu-group-attribute name group (spu-addr name 4))
    (guest-set sys-spu-thread-attribute name thread (spu-addr name 4))
    (guest-set sys-spu-thread-attribute nsize thread 4)
    (guest-set sys-spu-thread-argument arg given 0 x)
    (guest-set sys-spu-thread-argument arg given 1 y)
    (guest-set sys-spu-thread-argument arg given 2 z)
    (host-lv2-sync)
    (spu-must "sys_spu_initialize" 1 0)
    (spu-must "sys_spu_thread_group_create" (spu-addr answer 4) 1 +spu-priority+ (spu-addr group (guest-sizeof sys-spu-group-attribute)))
    (setq *spu-group* (mem-read 32 answer))
    (host-lv2-spu-group *spu-group*)
    (spu-must "sys_spu_thread_initialize" (spu-addr (+ answer 4) 4) *spu-group* 0 (spu-addr a (guest-sizeof sys-spu-image))
              (spu-addr thread (guest-sizeof sys-spu-thread-attribute)) (spu-addr given (guest-sizeof sys-spu-thread-argument)))
    (spu-must "sys_spu_thread_group_start" *spu-group*)
    0))

(defun spu-thread-start (what a code n at x y z)
  "a thread, WHAT in the log, of the program of N bytes of guest memory at CODE, which belongs at AT of the local store and is
   entered there with X, Y and Z in r3 to r5 -> 0, or -1 when LV2 gives none (its answer is said). A: 256 bytes of guest memory
   for what LV2 reads"
  (declare (type string what) (type u32 a code n at x y z))
  (let ((r (spu-thread-begin what a code n at x y z)))
    (declare (type s32 r))
    (when (and (/= r 0) (/= *spu-group* 0))
      (lv2-call ("sys_spu_thread_group_destroy" :quiet) *spu-group*)
      (host-lv2-spu-group 0)
      (setq *spu-group* 0))
    r))

(defun spu-thread-end (what a)
  "the thread's end, whatever it does -> 1 when LV2 says that it is gone, so that it writes nothing any more; else 0 (said).
   A as for SPU-THREAD-START"
  (declare (type string what) (type u32 a))
  (let ((answer (+ a 136)) (r 0))
    (declare (type u32 answer) (type s64 r))
    (setq r (lv2-call ("sys_spu_thread_group_terminate" what +lv2-estat+) *spu-group* 0))
    ;; the join waits until the thread is gone, so only for one that is ended here or had ended by itself (CELL_ESTAT)
    (when (or (= r 0) (= (wrap 32 r) +lv2-estat+))
      (setq r (lv2-call ("sys_spu_thread_group_join" what) *spu-group* (spu-addr answer 4) (spu-addr (+ answer 4) 4))))
    (host-lv2-sync)
    (if (= r 0)
        (progn (lv2-call ("sys_spu_thread_group_destroy" what) *spu-group*) (host-lv2-spu-group 0) (setq *spu-group* 0) 1)
        0)))
