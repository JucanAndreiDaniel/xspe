;;;; mesg.lisp - libultra OSMesgQueue, OS_EVENT_* handlers, 64-bit OSTime, and OSTimer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Clean-room implementation of N64 libultra inter-thread messaging,
;;;; hardware event queue binding (all 15 OS_EVENT_* channels), VR4300 Count
;;;; / 64-bit OSTime tracking, and interval/one-shot OSTimer management
;;;; ([ULTRALIB] src/os/createmesgqueue.c, sendmesg.c, jammesg.c, recvmesg.c,
;;;; seteventmesg.c, gettime.c, settime.c, getcount.s, settimer.c,
;;;; stoptimer.c; [ZELDARET-OOT]).

(in-package :os.ultra)

;;; ---- event table, time base, and timer list ------------------------------------------------------

(declaim (type (simple-array u32 (15)) *os-event-mq* *os-event-msg*)
         (type u64 *os-time-base*)
         (type u32 *os-count-last* *os-timer-list*))
(defparameter *os-event-mq* (make-array +os-num-events+ :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *os-event-msg* (make-array +os-num-events+ :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *os-time-base* 0 "accumulated 64-bit OSTime counter")
(defparameter *os-count-last* 0 "last 32-bit VR4300 Count observed by ultra-update-time")
(defparameter *os-timer-list* 0 "guest VA head of active OSTimer list (0: empty)")

(defun ultra-mesg-reset ()
  "Reset event table, 64-bit OSTime accumulator, and timer list."
  (dotimes (i +os-num-events+)
    (setf (aref *os-event-mq* i) 0 (aref *os-event-msg* i) 0))
  (setq *os-time-base* 0 *os-count-last* 0 *os-timer-list* 0)
  nil)

(defun ultra-update-time (cpu)
  "Advance *OS-TIME-BASE* from VR4300 Count and return the current 64-bit OSTime."
  (declare (type mips cpu))
  (let* ((now (wrap 32 (vr4300-cop0-read cpu 9)))
         (delta (wrap 32 (- now *os-count-last*))))
    (declare (type u32 now delta))
    (setq *os-time-base* (wrap 64 (+ *os-time-base* delta))
          *os-count-last* now)
    *os-time-base*))

;;; ---- message queue core --------------------------------------------------------------------------

(defun ultra-send-mesg-raw (cpu mq-va msg flag jam)
  "Send (JAM=0) or jam (JAM=1) MSG into OSMesgQueue at MQ-VA with FLAG (0 noblock, 1 block) -> 0 or -1."
  (declare (type mips cpu) (type u32 mq-va msg) (type u32 flag) (type u8 jam))
  (let ((mpa (ultra-vtop-ram cpu mq-va +osmq-size+)))
    (declare (type u32 mpa))
    (when (= mpa #xFFFFFFFF) (return-from ultra-send-mesg-raw #xFFFFFFFF))
    (let ((vc (sext 32 (osmq-validcount mpa)))
          (mc (sext 32 (osmq-msgcount mpa))))
      (declare (type s32 vc mc))
      (when (<= mc 0) (return-from ultra-send-mesg-raw #xFFFFFFFF))
      (when (>= vc mc)
        (when (or (= flag +os-mesg-noblock+) (= *os-running-thread* 0) (= *os-run-queue* 0))
          (return-from ultra-send-mesg-raw #xFFFFFFFF))
        ;; Block current thread on fullqueue and switch to next runnable thread
        (let ((cur *os-running-thread*)
              (ra (wrap 32 (aref (mips-gpr cpu) 31))))
          (declare (type u32 cur ra))
          (ultra-save-context cpu cur ra)
          (let ((cpa (ultra-vtop-ram cpu cur +osthread-size+)))
            (declare (type u32 cpa))
            (unless (= cpa #xFFFFFFFF) (set-osthread-state cpa +os-state-waiting+)))
          (ultra-q-enqueue cpu (wrap 32 (+ mq-va +osmq-fullqueue+)) cur)
          (setq *os-running-thread* 0)
          (let ((nxt (ultra-runq-pop cpu)))
            (declare (type u32 nxt))
            (unless (= nxt 0) (ultra-load-context cpu nxt)))
          (return-from ultra-send-mesg-raw 0)))
      (let* ((first (sext 32 (osmq-first mpa)))
             (buf-va (osmq-msg mpa))
             (idx (if (= jam 1)
                      (mod (+ first mc -1) mc)
                      (mod (+ first vc) mc)))
             (slot-pa (ultra-vtop-ram cpu (wrap 32 (+ buf-va (* idx 4))) 4)))
        (declare (type s32 first idx) (type u32 buf-va slot-pa))
        (when (= slot-pa #xFFFFFFFF) (return-from ultra-send-mesg-raw #xFFFFFFFF))
        (ultra-wr32 slot-pa msg)
        (when (= jam 1) (set-osmq-first mpa (wrap 32 idx)))
        (set-osmq-validcount mpa (wrap 32 (+ vc 1)))
        ;; Wake one thread waiting on empty queue (mtqueue)
        (when (/= (osmq-mtqueue mpa) 0)
          (let ((woke (ultra-q-pop cpu (wrap 32 (+ mq-va +osmq-mtqueue+)))))
            (declare (type u32 woke))
            (unless (= woke 0)
              (ultra-runq-enqueue cpu woke)
              (ultra-reschedule cpu))))
        0))))

(defun ultra-deliver-event (cpu event)
  "Post the registered OS_EVENT_* message to its OSMesgQueue (non-blocking) -> 0 if posted, -1 otherwise."
  (declare (type mips cpu) (type u32 event))
  (if (and (< event +os-num-events+) (/= (aref *os-event-mq* event) 0))
      (ultra-send-mesg-raw cpu (aref *os-event-mq* event) (aref *os-event-msg* event) +os-mesg-noblock+ 0)
      #xFFFFFFFF))

;;; ---- message queue & event hooks -----------------------------------------------------------------

(defultra "osCreateMesgQueue" :ret :void :args ((mq-va :addr) (msg-va :addr) (count :i32))
  (let ((mpa (ultra-vtop-ram cpu mq-va +osmq-size+)))
    (declare (type u32 mpa))
    (if (= mpa #xFFFFFFFF)
        (ultra-decline)
        (progn
          (set-osmq-mtqueue mpa 0)
          (set-osmq-fullqueue mpa 0)
          (set-osmq-validcount mpa 0)
          (set-osmq-first mpa 0)
          (set-osmq-msgcount mpa (wrap 32 count))
          (set-osmq-msg mpa msg-va)
          (ultra-charge 10))))
  nil)

(defultra "osSendMesg" :ret :i32 :args ((mq-va :addr) (msg :addr) (flag :i32))
  (ultra-charge 20)
  (ultra-send-mesg-raw cpu mq-va msg (wrap 32 flag) 0))

(defultra "osJamMesg" :ret :i32 :args ((mq-va :addr) (msg :addr) (flag :i32))
  (ultra-charge 20)
  (ultra-send-mesg-raw cpu mq-va msg (wrap 32 flag) 1))

(defultra "osRecvMesg" :ret :i32 :args ((mq-va :addr) (msg-ptr :addr) (flag :i32))
  (let ((mpa (ultra-vtop-ram cpu mq-va +osmq-size+)))
    (declare (type u32 mpa))
    (if (= mpa #xFFFFFFFF)
        (progn (ultra-decline) 0)
        (let ((vc (sext 32 (osmq-validcount mpa)))
              (mc (sext 32 (osmq-msgcount mpa))))
          (declare (type s32 vc mc))
          (cond
            ((<= vc 0)
             (ultra-charge 16)
             (if (or (= (wrap 32 flag) +os-mesg-noblock+) (= *os-running-thread* 0) (= *os-run-queue* 0))
                 #xFFFFFFFF
                 (let ((cur *os-running-thread*)
                       (ra (wrap 32 (aref (mips-gpr cpu) 31))))
                   (declare (type u32 cur ra))
                   (ultra-save-context cpu cur ra)
                   (let ((cpa (ultra-vtop-ram cpu cur +osthread-size+)))
                     (declare (type u32 cpa))
                     (unless (= cpa #xFFFFFFFF) (set-osthread-state cpa +os-state-waiting+)))
                   (ultra-q-enqueue cpu (wrap 32 (+ mq-va +osmq-mtqueue+)) cur)
                   (setq *os-running-thread* 0)
                   (let ((nxt (ultra-runq-pop cpu)))
                     (declare (type u32 nxt))
                     (unless (= nxt 0) (ultra-load-context cpu nxt)))
                   0)))
            (t
             (let* ((first (sext 32 (osmq-first mpa)))
                    (buf-va (osmq-msg mpa))
                    (slot-pa (ultra-vtop-ram cpu (wrap 32 (+ buf-va (* first 4))) 4)))
               (declare (type s32 first) (type u32 buf-va slot-pa))
               (if (= slot-pa #xFFFFFFFF)
                   (progn (ultra-decline) 0)
                   (let ((val (ultra-rd32 slot-pa)))
                     (declare (type u32 val))
                     (when (/= msg-ptr 0)
                       (let ((out-pa (ultra-vtop-ram cpu msg-ptr 4)))
                         (declare (type u32 out-pa))
                         (unless (= out-pa #xFFFFFFFF) (ultra-wr32 out-pa val))))
                     (set-osmq-first mpa (wrap 32 (if (> mc 0) (mod (+ first 1) mc) 0)))
                     (set-osmq-validcount mpa (wrap 32 (- vc 1)))
                     ;; Wake one thread blocked on fullqueue
                     (when (/= (osmq-fullqueue mpa) 0)
                       (let ((woke (ultra-q-pop cpu (wrap 32 (+ mq-va +osmq-fullqueue+)))))
                         (declare (type u32 woke))
                         (unless (= woke 0)
                           (ultra-runq-enqueue cpu woke)
                           (ultra-reschedule cpu))))
                     (ultra-charge 20)
                     0)))))))))

(defultra "osSetEventMesg" :ret :void :args ((event :u32) (mq-va :addr) (msg :addr))
  (when (< event +os-num-events+)
    (setf (aref *os-event-mq* event) mq-va
          (aref *os-event-msg* event) msg))
  (ultra-charge 10)
  nil)

;;; ---- time and timer hooks ------------------------------------------------------------------------

;; [ULTRALIB] src/os/getcount.s: mfc0 v0, Count (9); jr ra; <slot>
(defultra "osGetCount" :ret :u32 :args () :install :inline
  :pattern ((mfc0 2 9) (jr 31) *)
  (ultra-charge 3)
  (wrap 32 (vr4300-cop0-read cpu 9)))

(defultra "osGetTime" :ret :u64 :args ()
  (ultra-charge 14)
  (ultra-update-time cpu))

(defultra "osSetTime" :ret :void :args ((time :u64))
  (setq *os-time-base* time
        *os-count-last* (wrap 32 (vr4300-cop0-read cpu 9)))
  (ultra-charge 10)
  nil)

(defun ultra-timer-unlink (cpu t-va)
  "Unlink OSTimer T-VA from *OS-TIMER-LIST* if present -> 0 if found, -1 if not found."
  (declare (type mips cpu) (type u32 t-va))
  (let ((cur *os-timer-list*) (guard 0))
    (declare (type u32 cur guard))
    (loop while (and (/= cur 0) (< guard 256)) do
      (let ((cpa (ultra-vtop-ram cpu cur +ostimer-size+)))
        (declare (type u32 cpa))
        (when (= cpa #xFFFFFFFF) (return))
        (when (= cur t-va)
          (let ((prev (ostimer-prev cpa)) (nxt (ostimer-next cpa)))
            (declare (type u32 prev nxt))
            (if (= prev 0)
                (setq *os-timer-list* nxt)
                (let ((ppa (ultra-vtop-ram cpu prev +ostimer-size+)))
                  (declare (type u32 ppa))
                  (unless (= ppa #xFFFFFFFF) (set-ostimer-next ppa nxt))))
            (when (/= nxt 0)
              (let ((npa (ultra-vtop-ram cpu nxt +ostimer-size+)))
                (declare (type u32 npa))
                (unless (= npa #xFFFFFFFF) (set-ostimer-prev npa prev))))
            (set-ostimer-next cpa 0)
            (set-ostimer-prev cpa 0)
            (return-from ultra-timer-unlink 0)))
        (setq cur (ostimer-next cpa) guard (+ guard 1)))))
  #xFFFFFFFF)

(defultra "osSetTimer" :ret :i32
  :args ((t-va :addr) (countdown :u64) (interval :u64) (mq-va :addr) (msg :addr))
  (let ((tpa (ultra-vtop-ram cpu t-va +ostimer-size+)))
    (declare (type u32 tpa))
    (if (= tpa #xFFFFFFFF)
        (progn (ultra-decline) 0)
        (let ((val (if (/= countdown 0) countdown interval)))
          (declare (type u64 val))
          (ultra-timer-unlink cpu t-va)
          (set-ostimer-interval tpa interval)
          (set-ostimer-value tpa val)
          (set-ostimer-mq tpa mq-va)
          (set-ostimer-msg tpa msg)
          ;; Prepend onto *os-timer-list* and arm COP0 Compare for the new timer
          (let ((old-head *os-timer-list*))
            (declare (type u32 old-head))
            (set-ostimer-next tpa old-head)
            (set-ostimer-prev tpa 0)
            (when (/= old-head 0)
              (let ((hpa (ultra-vtop-ram cpu old-head +ostimer-size+)))
                (declare (type u32 hpa))
                (unless (= hpa #xFFFFFFFF) (set-ostimer-prev hpa t-va))))
            (setq *os-timer-list* t-va))
          (when (> val 0)
            (let ((cnt (wrap 32 (vr4300-cop0-read cpu 9))))
              (declare (type u32 cnt))
              (vr4300-cop0-write cpu 11 (wrap 32 (+ cnt (wrap 32 val))))))
          (ultra-charge 28)
          0))))

(defultra "osStopTimer" :ret :i32 :args ((t-va :addr))
  (ultra-charge 18)
  (ultra-timer-unlink cpu t-va))
