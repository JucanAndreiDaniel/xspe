;;;; sputhr.lisp - SPU thread groups: LV2's SPU threads on the SPUs of the pool.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A game makes a group of one to six SPU threads (sys_spu_thread_group_
;;;; create), gives each an image, an SPU number and four 64-bit arguments
;;;; (sys_spu_thread_initialize), connects event queues to its SPU ports and
;;;; to the group's events, starts the group and joins it. Here each thread
;;;; of a started group runs on an SPU of the pool (spu.lisp), its owner
;;;; SPU-OWNER-THREAD, so it runs in the deterministic mode and on a host
;;;; thread of its own in the host mode, as a SPURS task does. A group starts
;;;; when the pool has an SPU for each of its threads, at once or as soon as
;;;; one comes free (SPUTHR-DISPATCH), as LV2 runs a group's threads together.
;;;;
;;;; Starting a thread: its local store cleared, its image's segments put in
;;;; (COPY from guest memory, FILL with a word; INFO skipped), r3..r6 its four
;;;; arguments in their preferred doublewords, then it runs from the image's
;;;; entry. What the SPU asks of LV2 (RPCS3's SPUThread.cpp and lv2/sys_spu.cpp,
;;;; facts only):
;;;;   SPU_WrOutIntrMbox   the word's top byte: 0..63 sys_spu_thread_send_event
;;;;                       on that SPU port (data1 the thread's id, data2 the
;;;;                       port and the word's low 24 bits, data3 SPU_WrOutMbox;
;;;;                       the result in SPU_RdInMbox), 64..127 throw_event (no
;;;;                       result), 128 sys_event_flag_set_bit (the flag's id in
;;;;                       SPU_WrOutMbox, the bit the low 24 bits; the result in
;;;;                       SPU_RdInMbox), 192 its impatient form (no result)
;;;;   stop 0x100          yield: it goes on
;;;;   stop 0x101          sys_spu_thread_group_exit: every thread of the group
;;;;                       stops, the join's cause GROUP_EXIT, its status the word
;;;;                       in SPU_WrOutMbox
;;;;   stop 0x102          sys_spu_thread_exit: the thread ends with the word in
;;;;                       SPU_WrOutMbox (sys_spu_thread_get_exit_status); the
;;;;                       last one to end ends the group, cause ALL_THREADS_EXIT
;;;; A group that ends is initialized again (it may start again) and its joiner
;;;; gets the cause and the status. The RUN event goes to its queue when the
;;;; group starts. Not modelled, each refused or logged with its value: the
;;;; receive events (stop 0x110, 0x111, bind_queue), suspend and resume, the
;;;; priorities between groups, kernel images (sys_spu_image_open and the
;;;; PROTECT import), the SPU memory a group takes from the memory container,
;;;; the EXCEPTION and SYSTEM_MODULE events (an SPU that halts is said and ends).

(in-package :sys.ps3.lv2)

(defconstant spug-max 16)                  ; groups at once
(defconstant spug-thr-max 6)               ; LV2's most threads in a group
(defconstant spt-max 96)                   ; SPUG-MAX * SPUG-THR-MAX
(defconstant spug-id-base #x04000100)      ; LV2's: base + 0x100 per group
(defconstant spu-port-max 64)

;; a group's state
(defconstant spug-free 0)
(defconstant spug-not-initialized 1)
(defconstant spug-initialized 2)
(defconstant spug-running 3)               ; its threads on SPUs, or waiting for them

;; a thread's state
(defconstant spt-none 0)
(defconstant spt-ready 1)                  ; initialized, not running
(defconstant spt-running 2)                ; on its SPU
(defconstant spt-ended 3)
(defconstant spt-stopping 4)               ; ended while its SPU ran a turn: given back after it

(defconstant sys_spu_thread_group_join_group_exit 1)
(defconstant sys_spu_thread_group_join_all_threads_exit 2)
(defconstant sys_spu_thread_group_join_terminated 4)
(defconstant sys_spu_thread_group_event_run 1)
(defconstant sys_spu_thread_group_event_exception 2)
(defconstant sys_spu_thread_group_event_system_module 4)
(defconstant sys_spu_thread_group_event_run_key #xFFFFFFFF53505500)
(defconstant sys_spu_thread_event_user 1)
(defconstant sys_spu_segment_type_copy 1)
(defconstant sys_spu_segment_type_fill 2)
(defconstant sys_spu_segment_type_info 4)
(defconstant sys_spu_image_type_user 0)
(defconstant sys_spu_image_protect 0)
(defconstant sys_spu_image_direct 1)
(defconstant sys_spu_thread_option_mask 3)  ; ASYNC_INTR_ENABLE | DEC_SYNC_TB_ENABLE
(defconstant spu-ls-size #x40000)
(defconstant spu-segment-size #x18)

(declaim (type (simple-array (unsigned-byte 8) (16)) *spug-state* *spug-num* *spug-init* *spug-running*)
         (type (simple-array (unsigned-byte 32) (16)) *spug-prio* *spug-type* *spug-join* *spug-status*
               *spug-eq-run* *spug-eq-exception*)
         (type (simple-array (unsigned-byte 8) (96)) *spt-state* *spt-slot* *spt-spunum* *spt-exited*)
         (type (simple-array (unsigned-byte 32) (96)) *spt-entry* *spt-segs* *spt-nsegs* *spt-exit*)
         (type (simple-array (unsigned-byte 64) (384)) *spt-args*)
         (type (simple-array (unsigned-byte 32) (6144)) *spt-port*))
(defparameter *spug-state* (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *spug-num* (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *spug-init* (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *spug-running* (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *spug-prio* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *spug-type* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *spug-join* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *spug-status* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *spug-eq-run* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *spug-eq-exception* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
;; thread I of group G at (+ (* G SPUG-THR-MAX) I), I in the order of initialization
(defparameter *spt-state* (make-array 96 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *spt-slot* (make-array 96 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *spt-spunum* (make-array 96 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *spt-entry* (make-array 96 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *spt-segs* (make-array 96 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *spt-nsegs* (make-array 96 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *spt-exit* (make-array 96 :element-type '(unsigned-byte 32) :initial-element 0))
;; 1: the thread ended through sys_spu_thread_exit since its group last started (*SPT-EXIT* its status)
(defparameter *spt-exited* (make-array 96 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *spt-args* (make-array 384 :element-type '(unsigned-byte 64) :initial-element 0))
;; the event queue of SPU port P of thread T at (+ (* T SPU-PORT-MAX) P), 0 for none
(defparameter *spt-port* (make-array 6144 :element-type '(unsigned-byte 32) :initial-element 0))

(defun sputhr-reset ()
  (dotimes (g spug-max)
    (setf (aref *spug-state* g) spug-free (aref *spug-num* g) 0 (aref *spug-init* g) 0
          (aref *spug-running* g) 0 (aref *spug-prio* g) 0 (aref *spug-type* g) 0 (aref *spug-join* g) 0
          (aref *spug-status* g) 0 (aref *spug-eq-run* g) 0 (aref *spug-eq-exception* g) 0))
  (dotimes (t1 spt-max)
    (setf (aref *spt-state* t1) spt-none (aref *spt-slot* t1) spu-max (aref *spt-spunum* t1) 0
          (aref *spt-entry* t1) 0 (aref *spt-segs* t1) 0 (aref *spt-nsegs* t1) 0 (aref *spt-exit* t1) 0
          (aref *spt-exited* t1) 0))
  (dotimes (i 384) (setf (aref *spt-args* i) 0))
  (dotimes (i 6144) (setf (aref *spt-port* i) 0)))

(defun spug-id (g)
  (declare (type (unsigned-byte 32) g))
  (+ spug-id-base (* #x100 g)))

(defun spug-find (id)
  "the slot of the live group ID, or SPUG-MAX"
  (declare (type (unsigned-byte 32) id))
  (if (or (< id spug-id-base) (/= (logand id #xFF) 0))
      spug-max
      (let ((g (ash (- id spug-id-base) -8)))
        (if (and (< g spug-max) (/= (aref *spug-state* g) spug-free)) g spug-max))))

(defun spt-id (t1)
  "the id of thread T1: its index in the group in the top byte, its group's id below"
  (declare (type (unsigned-byte 32) t1))
  (logior (ash (mod t1 spug-thr-max) 24) (logand (spug-id (floor t1 spug-thr-max)) #xFFFFFF)))

(defun spt-find (id)
  "the thread whose id is ID, or SPT-MAX"
  (declare (type (unsigned-byte 32) id))
  (let ((g (spug-find (logior #x04000000 (logand id #xFFFFFF)))) (i (ash id -24)))
    (if (and (< g spug-max) (< i spug-thr-max) (/= (aref *spt-state* (+ (* g spug-thr-max) i)) spt-none))
        (+ (* g spug-thr-max) i)
        spt-max)))

;;; ---- images ----------------------------------------------------------------------------------
;;;; sys_spu_image (16 bytes): type, entry point, segments, segment count.
;;;; sys_spu_segment (24 bytes): type, LS address, size, then at 16 (a union
;;;; with a u64, 8-aligned) the guest address of a COPY or the word of a FILL.

(defun spu-elf-phdr (elf i)
  (declare (type (unsigned-byte 32) elf i))
  (+ elf (mem-read 32 (+ elf 28)) (* 32 i)))

(defun spu-elf-check (elf)
  "CELL_OK when ELF is an SPU executable whose program headers are LOAD or NOTE, else CELL_ENOEXEC"
  (declare (type (unsigned-byte 32) elf))
  (cond ((= (mem-read 32 elf) #x53434500) cell_enoexec)          ; "SCE\0": a SELF
        ((or (/= (mem-read 32 elf) #x7F454C46) (/= (mem-read 16 (+ elf 18)) #x17)
             (= (mem-read 16 (+ elf 44)) 0))
         cell_enoexec)
        (t (dotimes (i (mem-read 16 (+ elf 44)) cell_ok)
             (let ((type (mem-read 32 (spu-elf-phdr elf i))))
               (unless (or (= type 1) (= type 4)) (return cell_enoexec)))))))

(defun spu-elf-nsegs (elf)
  "the segments ELF's program headers give: a COPY for a LOAD's file bytes, a FILL for the rest
   of its memory, an INFO for a NOTE"
  (declare (type (unsigned-byte 32) elf))
  (let ((n 0))
    (declare (type (unsigned-byte 32) n))
    (dotimes (i (mem-read 16 (+ elf 44)) n)
      (let* ((ph (spu-elf-phdr elf i)) (filesz (mem-read 32 (+ ph 16))) (memsz (mem-read 32 (+ ph 20))))
        (setq n (+ n (if (and (= (mem-read 32 ph) 1) (/= filesz memsz) (/= filesz 0)) 2 1)))))))

(defun spu-seg-put (s type ls size addr)
  "the segment at S: TYPE, LS address, SIZE, the COPY address or FILL word ADDR"
  (declare (type (unsigned-byte 32) s type ls size addr))
  (mem-write 32 s type) (mem-write 32 (+ s 4) ls) (mem-write 32 (+ s 8) size)
  (mem-write 32 (+ s 12) 0) (mem-write 64 (+ s 16) 0) (mem-write 32 (+ s 16) addr))

(defun spu-elf-fill (elf segs)
  "write ELF's segments at SEGS, their COPY addresses in the ELF at ELF -> how many"
  (declare (type (unsigned-byte 32) elf segs))
  (let ((n 0))
    (declare (type (unsigned-byte 32) n))
    (dotimes (i (mem-read 16 (+ elf 44)) n)
      (let* ((ph (spu-elf-phdr elf i)) (off (mem-read 32 (+ ph 4))) (vaddr (mem-read 32 (+ ph 8)))
             (filesz (mem-read 32 (+ ph 16))) (memsz (mem-read 32 (+ ph 20))))
        (if (= (mem-read 32 ph) 1)
            (progn
              (unless (= filesz 0)
                (spu-seg-put (+ segs (* n spu-segment-size)) sys_spu_segment_type_copy vaddr filesz (wrap 32 (+ elf off)))
                (setq n (+ n 1)))
              (when (> memsz filesz)
                (spu-seg-put (+ segs (* n spu-segment-size)) sys_spu_segment_type_fill (wrap 32 (+ vaddr filesz))
                             (- memsz filesz) 0)
                (setq n (+ n 1))))
            (progn (spu-seg-put (+ segs (* n spu-segment-size)) sys_spu_segment_type_info 0 #x20 (wrap 32 (+ elf off #x14)))
                   (setq n (+ n 1))))))))

(defhle "sysPrxForUser" "sys_spu_image_import" ((img u32) (src u32) (type u32))
  (cond ((and (/= type sys_spu_image_protect) (/= type sys_spu_image_direct)) cell_einval)
        ((/= (spu-elf-check src) cell_ok) cell_enoexec)
        ((= type sys_spu_image_protect)
         (lib:say 1 "spu: sys_spu_image_import of " (hex src 8) " as PROTECT (0): kernel images are not"
                  " modelled, refused")
         cell_enosys)
        (t (let* ((n (spu-elf-nsegs src)) (segs (hle-alloc (* n spu-segment-size) 16)))
             (if (= segs 0)
                 cell_enomem
                 (progn (spu-elf-fill src segs)
                        (mem-write 32 img sys_spu_image_type_user) (mem-write 32 (+ img 4) (mem-read 32 (+ src 24)))
                        (mem-write 32 (+ img 8) segs) (mem-write 32 (+ img 12) n)
                        cell_ok))))))

(defhle "sysPrxForUser" "sys_spu_image_close" ((img u32))
  (cond ((/= (mem-read 32 img) sys_spu_image_type_user) cell_einval)
        (t (arena-free *sys-arena* (mem-read 32 (+ img 8))) cell_ok)))

(defhle "sysPrxForUser" "sys_spu_elf_get_information" ((elf u32) (entry u32) (nseg u32))
  (cond ((/= (spu-elf-check elf) cell_ok) cell_enoexec)
        (t (mem-write 32 entry (mem-read 32 (+ elf 24))) (mem-write 32 nseg (spu-elf-nsegs elf)) cell_ok)))

(defhle "sysPrxForUser" "sys_spu_elf_get_segments" ((elf u32) (segs u32) (nseg s32))
  (cond ((/= (spu-elf-check elf) cell_ok) cell_enoexec)
        ((< nseg (spu-elf-nsegs elf)) cell_einval)
        (t (spu-elf-fill elf segs) cell_ok)))

(defun spu-segs-error (segs n)
  "CELL_OK when the N segments at SEGS are a valid user image's, as sys_spu_thread_initialize checks them"
  (declare (type (unsigned-byte 32) segs n))
  (let ((copy 0) (info 0))
    (declare (type (unsigned-byte 1) copy info))
    (dotimes (i n)
      (let* ((s (+ segs (* i spu-segment-size)))
             (type (mem-read 32 s)) (ls (mem-read 32 (+ s 4))) (size (mem-read 32 (+ s 8))))
        (cond ((= type sys_spu_segment_type_info)
               (when (or (> size 256) (= info 1)) (return-from spu-segs-error cell_einval))
               (setq info 1))
              ((or (= type sys_spu_segment_type_copy) (= type sys_spu_segment_type_fill))
               (when (= type sys_spu_segment_type_copy)
                 (when (/= (logand (mem-read 32 (+ s 16)) 3) 0) (return-from spu-segs-error cell_einval))
                 (setq copy 1))
               (when (or (= size 0) (/= (logand (logior ls size) 15) 0) (>= ls spu-ls-size) (> size spu-ls-size))
                 (return-from spu-segs-error cell_einval))
               (dotimes (j i)
                 (let* ((o (+ segs (* j spu-segment-size))) (ols (mem-read 32 (+ o 4))) (osize (mem-read 32 (+ o 8))))
                   (when (and (/= (mem-read 32 o) sys_spu_segment_type_info)
                              (> (+ ls size) ols) (> (+ ols osize) ls))
                     (return-from spu-segs-error cell_einval)))))
              (t (return-from spu-segs-error cell_einval)))))
    (if (= copy 1) cell_ok cell_einval)))

(defun spt-deploy (t1 slot)
  "thread T1's image into the cleared LS of SLOT"
  (declare (type (unsigned-byte 32) t1 slot))
  (let ((segs (aref *spt-segs* t1)))
    (dotimes (i (aref *spt-nsegs* t1))
      (let* ((s (+ segs (* i spu-segment-size))) (type (mem-read 32 s))
             (ls (mem-read 32 (+ s 4))) (size (min (mem-read 32 (+ s 8)) (- spu-ls-size ls)))
             (addr (mem-read 32 (+ s 16))))
        (cond ((= type sys_spu_segment_type_copy) (spu-ls-from-mem slot ls addr size))
              ((= type sys_spu_segment_type_fill)
               (dotimes (k (floor size 4)) (spu-ls-put32 slot (+ ls (* 4 k)) addr))))))))

;;; ---- running the threads ---------------------------------------------------------------------

(defun spug-launch (g)
  "the threads of running group G onto SPUs of the pool, when there is one for each -> T when they run"
  (declare (type (unsigned-byte 32) g))
  (let ((free 0) (want 0))
    (declare (type (unsigned-byte 32) free want))
    (dotimes (s spu-max) (when (= (aref *spu-state* s) spu-free) (setq free (+ free 1))))
    (dotimes (i (aref *spug-num* g))
      (when (= (aref *spt-state* (+ (* g spug-thr-max) i)) spt-ready) (setq want (+ want 1))))
    (when (or (= want 0) (< free want)) (return-from spug-launch nil))
    (dotimes (i (aref *spug-num* g))
      (let ((t1 (+ (* g spug-thr-max) i)))
        (when (= (aref *spt-state* t1) spt-ready)
          (let ((slot (spu-alloc spu-owner-thread t1)))
            (spt-deploy t1 slot)
            (dotimes (r 4)
              (spu-set-reg slot (+ r 3) (ash (aref *spt-args* (+ (* t1 4) r)) 64)))
            (setf (aref *spt-state* t1) spt-running (aref *spt-slot* t1) slot)
            (lib:say 2 "spu: thread " (hex (spt-id t1) 8) " of group " (hex (spug-id g) 8) " starts on SPU "
                     (udec slot) " at " (hex (aref *spt-entry* t1) 5))
            (spu-go slot (aref *spt-entry* t1))))))
    t))

(defun sputhr-dispatch ()
  "end the threads whose SPU was in a turn when they ended, now that it is not, then start the
   groups waiting for SPUs; after every unit's turn in the host mode, before the SPUs' turns otherwise"
  (dotimes (t1 spt-max)
    (when (and (= (aref *spt-state* t1) spt-stopping) (= (aref *unit-running* (aref *spt-slot* t1)) 0))
      (spt-release t1)))
  (dotimes (g spug-max)
    (when (= (aref *spug-state* g) spug-running) (spug-launch g))))

(defun spug-ended (g)
  "every thread of group G ended: it is initialized again, and its joiner learns why"
  (declare (type (unsigned-byte 32) g))
  (setf (aref *spug-state* g) spug-initialized)
  (when (= (aref *spug-join* g) 0) (setf (aref *spug-join* g) sys_spu_thread_group_join_all_threads_exit))
  (dotimes (i (aref *spug-num* g))
    (let ((t1 (+ (* g spug-thr-max) i)))
      (when (= (aref *spt-state* t1) spt-ended) (setf (aref *spt-state* t1) spt-ready))))
  (lib:say 2 "spu: group " (hex (spug-id g) 8) " ends, cause " (udec (aref *spug-join* g)) " status "
           (hex (aref *spug-status* g) 8))
  (let ((w (sched-waiter wait-spu-group g 1)))
    (when (< w ppu-thread-max)
      (let ((cause (aref *thr-warg0* w)) (status (aref *thr-warg1* w)))
        (unless (= cause 0) (mem-write 32 cause (aref *spug-join* g)))
        (unless (= status 0) (mem-write 32 status (aref *spug-status* g)))
        (setf (aref *spug-join* g) 0)
        (sched-wake w (if (or (= cause 0) (= status 0)) cell_efault cell_ok))))))

(defun spt-release (t1)
  "thread T1 has ended and its SPU runs no turn: the SPU given back, the group's count down"
  (declare (type (unsigned-byte 32) t1))
  (let ((g (floor t1 spug-thr-max)) (slot (aref *spt-slot* t1)))
    (when (< slot spu-max) (spu-release slot))
    (setf (aref *spt-state* t1) spt-ended (aref *spt-slot* t1) spu-max
          (aref *spug-running* g) (- (aref *spug-running* g) 1))
    (when (= (aref *spug-running* g) 0) (spug-ended g))))

(defun spt-end (t1)
  "thread T1 ends: at once, or, when its SPU runs a turn on its host thread now, parked until
   the turn is over (SPUTHR-DISPATCH)"
  (declare (type (unsigned-byte 32) t1))
  (let ((slot (aref *spt-slot* t1)))
    (when (or (= (aref *spt-state* t1) spt-running) (= (aref *spt-state* t1) spt-ready))
      (if (and (< slot spu-max) (= (aref *unit-running* slot) 1))
          (progn (spu-park slot) (setf (aref *spt-state* t1) spt-stopping))
          (spt-release t1)))))

(defun spug-stop (g join status)
  "end every thread of running group G (an exit or a termination): JOIN its joiner's cause, STATUS its status"
  (declare (type (unsigned-byte 32) g join status))
  (setf (aref *spug-join* g) join (aref *spug-status* g) status)
  (dotimes (i (aref *spug-num* g))
    (let ((t1 (+ (* g spug-thr-max) i)))
      (when (and (= (aref *spug-state* g) spug-running)
                 (or (= (aref *spt-state* t1) spt-running) (= (aref *spt-state* t1) spt-ready)))
        (spt-end t1)))))

(defun spt-out-word (cpu)
  "the word in SPU_WrOutMbox, taken, or 0 when it is empty"
  (declare (type isa.spu:spu cpu))
  (if (= (isa.spu:spu-out-mbox-count cpu) 1)
      (progn (setf (isa.spu:spu-out-mbox-count cpu) 0) (isa.spu:spu-out-mbox cpu))
      0))

(defun sputhr-spu-stop (slot halted)
  "the SPU of a thread stopped (HALTED 0) or halted (1)"
  (declare (type (unsigned-byte 32) slot) (type (unsigned-byte 1) halted))
  (let* ((t1 (aref *spu-tag* slot)) (g (floor t1 spug-thr-max)) (cpu (spu-cpu slot))
         (code (isa.spu:spu-stop-code cpu)))
    (cond ((/= (aref *spt-state* t1) spt-running) nil)      ; its group ended it during the turn
          ((= halted 1)
           (lib:say 1 "spu: thread " (hex (spt-id t1) 8) " of group " (hex (spug-id g) 8)
                    " halted; the EXCEPTION event is not modelled, the thread ends")
           (spt-end t1))
          ((= code #x100) (spu-go slot (isa.spu:spu-pc cpu)))
          ((= code #x101)
           (let ((status (spt-out-word cpu)))
             (lib:say 2 "spu: thread " (hex (spt-id t1) 8) " exits its group with " (hex status 8))
             (spug-stop g sys_spu_thread_group_join_group_exit status)))
          ((= code #x102)
           (setf (aref *spt-exit* t1) (spt-out-word cpu) (aref *spt-exited* t1) 1)
           (lib:say 2 "spu: thread " (hex (spt-id t1) 8) " exits with " (hex (aref *spt-exit* t1) 8))
           (spt-end t1))
          (t (lib:say 1 "spu: thread " (hex (spt-id t1) 8) " stopped with " (hex code 4) " at "
                      (hex (isa.spu:spu-pc cpu) 5) ", a stop LV2's SPU threads do not answer here; it stays stopped")))))

(defun sputhr-spu-events (slot)
  "what the SPU of a thread asked through SPU_WrOutIntrMbox (the head of this file)"
  (declare (type (unsigned-byte 32) slot))
  (let ((cpu (spu-cpu slot)))
    (when (and (= (isa.spu:spu-out-intr-mbox-count cpu) 1) (= (aref *spt-state* (aref *spu-tag* slot)) spt-running))
      (let* ((t1 (aref *spu-tag* slot)) (v (isa.spu:spu-out-intr-mbox cpu)) (code (ash v -24))
             (data (spt-out-word cpu)) (port (logand code 63)))
        (setf (isa.spu:spu-out-intr-mbox-count cpu) 0)
        (cond ((< code 128)
               (let* ((queue (aref *spt-port* (+ (* t1 spu-port-max) port))) (q (obj-find queue obj-equeue))
                      (r (if (= q obj-max)
                             cell_enotconn
                             (eq-send q sys_spu_thread_event_user_key (spt-id t1)
                                      (logior (ash port 32) (logand v #xFFFFFF)) data))))
                 (when (< code 64) (isa.spu:spu-write-in-mbox cpu r))
                 ;; a full queue answers EBUSY, which the thread's code handles; anything else is said
                 (unless (= r cell_ok)
                   (if (= r cell_ebusy)
                       (lib:say 2 "spu: thread " (hex (spt-id t1) 8) ": SPU port " (udec port) "'s queue is full (EBUSY)")
                       (lib:say 1 "spu: thread " (hex (spt-id t1) 8) ": the event of SPU port " (udec port)
                                " was not sent (" (hex r 8) ")")))))
              ((or (= code 128) (= code 192))
               (let ((r (if (< (logand v #xFFFFFF) 64)
                            (call-lv2 "sys_event_flag_set" (thr-cpu 0) data (ash 1 (logand v #xFFFFFF)))
                            cell_einval)))
                 (when (= code 128) (isa.spu:spu-write-in-mbox cpu r))))
              (t (lib:say 1 "spu: thread " (hex (spt-id t1) 8) " wrote " (hex v 8)
                          " to SPU_WrOutIntrMbox, a request LV2 does not have")))
        (spu-wake slot)))))

;;; ---- the syscalls ----------------------------------------------------------------------------

;; attr: nsize, name, type (and a memory container's id for type 4)
(deflv2 170 "sys_spu_thread_group_create" ((id u32) (num u32) (prio s32) (attr u32))
  (let ((type (mem-read 32 (+ attr 8))) (g spug-max))
    (declare (type (unsigned-byte 32) g))
    (cond ((or (= id 0) (= attr 0)) (return-from hle cell_efault))
          ((or (> (mem-read 32 attr) #x80) (= num 0) (> num spug-thr-max)) (return-from hle cell_einval))
          ((not (or (= type 0) (= type 4) (= type #x18)))
           (lib:say 1 "spu: sys_spu_thread_group_create of type " (hex type 8)
                    ": only types 0, 4 and 0x18 are modelled, refused")
           (return-from hle cell_einval))
          ((and (/= type #x18) (or (< prio 16) (> prio 255))) (return-from hle cell_einval)))
    (dotimes (i spug-max)
      (when (and (= g spug-max) (= (aref *spug-state* i) spug-free)) (setq g i)))
    (when (= g spug-max) (return-from hle cell_eagain))
    (setf (aref *spug-state* g) spug-not-initialized (aref *spug-num* g) num (aref *spug-init* g) 0
          (aref *spug-running* g) 0 (aref *spug-prio* g) (wrap 32 prio) (aref *spug-type* g) type
          (aref *spug-join* g) 0 (aref *spug-status* g) 0 (aref *spug-eq-run* g) 0 (aref *spug-eq-exception* g) 0)
    (dotimes (i spug-thr-max)
      (let ((t1 (+ (* g spug-thr-max) i)))
        (setf (aref *spt-state* t1) spt-none (aref *spt-slot* t1) spu-max)
        (dotimes (p spu-port-max) (setf (aref *spt-port* (+ (* t1 spu-port-max) p)) 0))))
    (mem-write 32 id (spug-id g))
    cell_ok))

(deflv2 171 "sys_spu_thread_group_destroy" ((id u32))
  (let ((g (spug-find id)))
    (cond ((= g spug-max) cell_esrch)
          ((= (aref *spug-state* g) spug-running) cell_ebusy)
          (t (dotimes (i spug-thr-max)
               (let ((t1 (+ (* g spug-thr-max) i)))
                 (unless (= (aref *spt-segs* t1) 0) (arena-free *sys-arena* (aref *spt-segs* t1)))
                 (setf (aref *spt-state* t1) spt-none (aref *spt-segs* t1) 0)))
             (setf (aref *spug-state* g) spug-free)
             cell_ok))))

;; attr: name, name_len, option; arg: four u64; img: a user image
(deflv2 172 "sys_spu_thread_initialize" ((thread u32) (group u32) (spu-num u32) (img u32) (attr u32) (arg u32))
  (let ((g (spug-find group)))
    (cond ((>= spu-num spug-thr-max) cell_einval)
          ((= attr 0) cell_efault)
          ((> (mem-read 32 (+ attr 4)) #x80) cell_einval)
          ((= arg 0) cell_efault)
          ((/= (logand (mem-read 32 (+ attr 8)) (lognot sys_spu_thread_option_mask)) 0) cell_einval)
          ((= img 0) cell_efault)
          ((/= (mem-read 32 img) sys_spu_image_type_user)
           (lib:say 1 "spu: sys_spu_thread_initialize with an image of type " (hex (mem-read 32 img) 8)
                    ": kernel images are not modelled, refused")
           cell_einval)
          ((or (> (mem-read 32 (+ img 4)) #x3FFFC) (< (sext 32 (mem-read 32 (+ img 12))) 1)
               (> (mem-read 32 (+ img 12)) #x20))
           cell_einval)
          ((/= (spu-segs-error (mem-read 32 (+ img 8)) (mem-read 32 (+ img 12))) cell_ok) cell_einval)
          ((= g spug-max) cell_esrch)
          ((/= (aref *spug-state* g) spug-not-initialized) cell_ebusy)
          ((dotimes (i (aref *spug-init* g) nil)
             (when (= (aref *spt-spunum* (+ (* g spug-thr-max) i)) spu-num) (return t)))
           cell_ebusy)
          (t (let* ((i (aref *spug-init* g)) (t1 (+ (* g spug-thr-max) i))
                    (n (mem-read 32 (+ img 12))) (segs (hle-alloc (* n spu-segment-size) 16)))
               (if (= segs 0)
                   cell_enomem
                   (progn
                     (guest-copy segs (mem-read 32 (+ img 8)) (* n spu-segment-size))
                     (setf (aref *spt-state* t1) spt-ready (aref *spt-slot* t1) spu-max (aref *spt-spunum* t1) spu-num
                           (aref *spt-entry* t1) (mem-read 32 (+ img 4)) (aref *spt-segs* t1) segs
                           (aref *spt-nsegs* t1) n (aref *spt-exit* t1) 0)
                     (dotimes (r 4) (setf (aref *spt-args* (+ (* t1 4) r)) (mem-read 64 (+ arg (* 8 r)))))
                     (setf (aref *spug-init* g) (+ i 1))
                     (when (= (+ i 1) (aref *spug-num* g)) (setf (aref *spug-state* g) spug-initialized))
                     (mem-write 32 thread (spt-id t1))
                     cell_ok)))))))

(deflv2 173 "sys_spu_thread_group_start" ((id u32))
  (let ((g (spug-find id)))
    (cond ((= g spug-max) cell_esrch)
          ((/= (aref *spug-state* g) spug-initialized) cell_estat)
          (t (setf (aref *spug-state* g) spug-running (aref *spug-join* g) 0 (aref *spug-status* g) 0
                   (aref *spug-running* g) (aref *spug-num* g))
             (dotimes (i (aref *spug-num* g)) (setf (aref *spt-exited* (+ (* g spug-thr-max) i)) 0))
             (let ((q (obj-find (aref *spug-eq-run* g) obj-equeue)))
               (unless (= q obj-max) (eq-send q sys_spu_thread_group_event_run_key id 0 0)))
             (unless (spug-launch g)
               (lib:say 1 "spu: group " (hex id 8) " of " (udec (aref *spug-num* g))
                        " threads waits for that many SPUs of the pool"))
             cell_ok))))

(deflv2 177 "sys_spu_thread_group_terminate" ((id u32) (value s32))
  (let ((g (spug-find id)))
    (cond ((= g spug-max) cell_esrch)
          ((/= (aref *spug-state* g) spug-running) cell_estat)
          (t (spug-stop g sys_spu_thread_group_join_terminated (wrap 32 value)) cell_ok))))

(deflv2 178 "sys_spu_thread_group_join" ((id u32) (cause u32) (status u32))
  (let ((g (spug-find id)))
    (cond ((= g spug-max) cell_esrch)
          ((= (aref *spug-state* g) spug-not-initialized) cell_estat)
          ((> (sched-waiters wait-spu-group g) 0) cell_ebusy)
          ((and (/= (aref *spug-join* g) 0) (= (aref *spug-state* g) spug-initialized))
           (unless (= cause 0) (mem-write 32 cause (aref *spug-join* g)))
           (unless (= status 0) (mem-write 32 status (aref *spug-status* g)))
           (setf (aref *spug-join* g) 0)
           (if (or (= cause 0) (= status 0)) cell_efault cell_ok))
          (t (sched-block *thr-current* wait-spu-group g 0)
             (setf (aref *thr-warg0* *thr-current*) cause (aref *thr-warg1* *thr-current*) status)
             cell_ok))))

(deflv2 165 "sys_spu_thread_get_exit_status" ((id u32) (status u32))
  (let ((t1 (spt-find id)))
    (cond ((= t1 spt-max) cell_esrch)
          ((= (aref *spt-exited* t1) 0) cell_estat)
          ((= status 0) cell_efault)
          (t (mem-write 32 status (aref *spt-exit* t1)) cell_ok))))

(deflv2 185 "sys_spu_thread_group_connect_event" ((id u32) (eq u32) (et u32))
  (let ((g (spug-find id)) (q (obj-find eq obj-equeue)))
    (cond ((= g spug-max) cell_esrch)
          ((= q obj-max) cell_esrch)
          ((= et sys_spu_thread_group_event_run)
           (if (/= (aref *spug-eq-run* g) 0) cell_ebusy (progn (setf (aref *spug-eq-run* g) eq) cell_ok)))
          ((= et sys_spu_thread_group_event_exception)
           (if (/= (aref *spug-eq-exception* g) 0)
               cell_ebusy
               (progn (setf (aref *spug-eq-exception* g) eq) cell_ok)))
          ((= et sys_spu_thread_group_event_system_module)
           (lib:say 1 "spu: group " (hex id 8) "'s SYSTEM_MODULE event is not modelled, refused")
           cell_einval)
          (t cell_einval))))

(deflv2 186 "sys_spu_thread_group_disconnect_event" ((id u32) (et u32))
  (let ((g (spug-find id)))
    (cond ((= g spug-max) cell_esrch)
          ((= et sys_spu_thread_group_event_run)
           (if (= (aref *spug-eq-run* g) 0) cell_enotconn (progn (setf (aref *spug-eq-run* g) 0) cell_ok)))
          ((= et sys_spu_thread_group_event_exception)
           (if (= (aref *spug-eq-exception* g) 0)
               cell_enotconn
               (progn (setf (aref *spug-eq-exception* g) 0) cell_ok)))
          (t cell_einval))))

(deflv2 191 "sys_spu_thread_connect_event" ((id u32) (eq u32) (et u32) (spup u32))
  (let ((t1 (spt-find id)) (q (obj-find eq obj-equeue)))
    (cond ((or (= t1 spt-max) (= q obj-max)) cell_esrch)
          ((/= et sys_spu_thread_event_user)
           (lib:say 1 "spu: sys_spu_thread_connect_event of type " (udec et) ": only USER (1) is modelled, refused")
           cell_einval)
          ((>= spup spu-port-max) cell_einval)
          ((/= (aref *spt-port* (+ (* t1 spu-port-max) spup)) 0) cell_eisconn)
          (t (setf (aref *spt-port* (+ (* t1 spu-port-max) spup)) eq) cell_ok))))

(deflv2 192 "sys_spu_thread_disconnect_event" ((id u32) (et u32) (spup u32))
  (let ((t1 (spt-find id)))
    (cond ((= t1 spt-max) cell_esrch)
          ((or (/= et sys_spu_thread_event_user) (>= spup spu-port-max)) cell_einval)
          ((= (aref *spt-port* (+ (* t1 spu-port-max) spup)) 0) cell_enotconn)
          (t (setf (aref *spt-port* (+ (* t1 spu-port-max) spup)) 0) cell_ok))))

(deflv2-todo
  (155 "_sys_spu_image_get_information") (156 "sys_spu_image_open") (157 "_sys_spu_image_import")
  (158 "_sys_spu_image_close") (159 "_sys_spu_image_get_segments") (166 "sys_spu_thread_set_argument")
  (174 "sys_spu_thread_group_suspend") (175 "sys_spu_thread_group_resume") (176 "sys_spu_thread_group_yield")
  (179 "sys_spu_thread_group_set_priority") (180 "sys_spu_thread_group_get_priority")
  (181 "sys_spu_thread_write_ls") (182 "sys_spu_thread_read_ls") (184 "sys_spu_thread_write_snr")
  (187 "sys_spu_thread_set_spu_cfg") (188 "sys_spu_thread_get_spu_cfg") (190 "sys_spu_thread_write_spu_mb")
  (193 "sys_spu_thread_bind_queue") (194 "sys_spu_thread_unbind_queue")
  (251 "sys_spu_thread_group_connect_event_all_threads")
  (252 "sys_spu_thread_group_disconnect_event_all_threads"))
