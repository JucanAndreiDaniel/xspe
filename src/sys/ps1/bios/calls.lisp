;;;; calls.lisp - the HLE BIOS's functions: the A, B and C tables.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSXSPX] "BIOS Function Summary" names them; what each does follows
;;;; the "BIOS ... Functions" chapters and [XPS1EMU]'s hle.c. A function not
;;;; here returns 0 and is counted (*BIOS-UNKNOWN*; logged with --log 2).
;;;; Memory cards: the sector functions and _card_info work on the cards of
;;;; card.lisp (--cards); the "bu00:" file system is not there yet (its
;;;; files are not found). Each returns 0 (go on), 1 (blocked: WaitEvent on an event not ready,
;;;; the machine idles until an interrupt) or 2 (the program ended).

(in-package :sys.ps1.bios)

(defun unknown-call (table n)
  (declare (type u32 table n))
  (setq *bios-unknown* (+ *bios-unknown* 1))
  (when (>= *bios-log* 2)
    (say 0 "bios: no " (hex table 1) "(" (hex n 2) ") ra " (hex (reg r-ra) 8)))
  (ret 0))

(defun card-done (port)
  "a card operation on PORT (00h or 10h) ends: EvSpIOE with a card, EvSpTIMOUT without"
  (declare (type u32 port))
  (let ((spec (if (= (aref *card-on* (if (logbitp 4 port) 1 0)) 1) evspec-ioe evspec-timeout)))
    (post-event evclass-swcard spec)
    (post-event evclass-hwcard spec)))

(defun card-absent () (card-done 0) (card-done #x10))

(defun card-sector (port sector buf write)
  "B(4Eh)/B(4Fh): a 128-byte frame of the card on PORT to or from BUF -> 1, 0 without a card"
  (declare (type u32 port sector buf write))
  (let ((p (if (logbitp 4 port) 1 0)))
    (if (or (= (aref *card-on* p) 0) (>= sector 1024))
        (progn (card-done port) 0)
        (let ((o (+ (* p card-bytes) (* 128 sector))))
          (dotimes (i 128)
            (if (= write 1)
                (setf (aref *card-data* (+ o i)) (rd8 (+ buf i)))
                (wr8 (+ buf i) (aref *card-data* (+ o i)))))
          (when (= write 1) (card-save-frame p sector))
          (card-done port)
          1))))

(defun gpu-upload (x y w h src)
  (declare (type u32 x y w h src))
  (io-write32 #x1F801810 #xA0000000)
  (io-write32 #x1F801810 (logior (ash (logand y #xFFFF) 16) (logand x #xFFFF)))
  (io-write32 #x1F801810 (logior (ash (logand h #xFFFF) 16) (logand w #xFFFF)))
  (dotimes (i (floor (+ (* (logand w #xFFFF) (logand h #xFFFF)) 1) 2))
    (io-write32 #x1F801810 (rd32 (+ src (* 4 i)))))
  nil)

(defun gpu-linked-list (addr)
  (declare (type u32 addr))
  (dotimes (guard #x100000)
    (let ((hdr (rd32 addr)))
      (dotimes (i (ash hdr -24)) (io-write32 #x1F801810 (rd32 (+ addr 4 (* 4 i)))))
      (when (logbitp 23 hdr) (return))
      (setq addr (logand hdr #x1FFFFC))))
  nil)

;; qsort: an insertion sort through the guest's comparison; frame 1 base,
;; 2 count, 3 size, 4 the comparison, 5 i, 6 j, 7 the caller's ra
(defun qsort-compare ()
  "compare elements j-1 and j of the sort in the top frame, or end it"
  (let ((base (fr 1)) (sz (fr 3)) (j (fr 6)))
    (if (>= (fr 5) (fr 2))
        (let ((ra (fr 7))) (fr-pop) (set-pc ra))
        (set-call (fr 4) (+ base (* (- j 1) sz)) (+ base (* j sz)))))
  0)

(defun qsort-resume ()
  "the comparison returned: swap and go down, or take the next element"
  (let ((base (fr 1)) (sz (fr 3)) (j (fr 6)))
    (if (> (sext 32 (reg r-v0)) 0)
        (progn
          (dotimes (k sz)
            (let ((x (rd8 (+ base (* (- j 1) sz) k))))
              (wr8 (+ base (* (- j 1) sz) k) (rd8 (+ base (* j sz) k)))
              (wr8 (+ base (* j sz) k) x)))
          (setf (fr 6) (- j 1))
          (when (= (fr 6) 0)
            (setf (fr 5) (+ (fr 5) 1) (fr 6) (fr 5))))
        (setf (fr 5) (+ (fr 5) 1) (fr 6) (fr 5))))
  (qsort-compare))

(defun rcnt-io (n r) (declare (type u32 n r)) (+ #x1F801100 (* n 16) r))

(defun call-a (n)
  (declare (type u32 n))
  (let ((a0 (reg r-a0)) (a1 (reg r-a1)) (a2 (reg r-a2)))
    (case n
      (#x00 (ret (f-open a0 a1)))
      (#x01 (ret (f-lseek a0 a1 a2)))
      (#x02 (ret (f-read a0 a1 a2)))
      (#x03 (ret (f-write a0 a1 a2)))
      (#x04 (ret (f-close a0)))
      (#x05 (ret 0))                                          ; ioctl
      ((#x06 #x3A) (say 1 "bios: the program exited (" (dec (sext 32 a0)) ")")   ; exit
       (set-pc trap-exit))
      (#x08 (ret #xFFFFFFFF))                                 ; getc
      (#x09 (tty-char a0) (ret a0))                           ; putc
      (#x0A (let ((c (logand a0 #xFF)))                        ; todigit
              (ret (cond ((and (>= c 48) (<= c 57)) (- c 48))
                         ((and (>= c 97) (<= c 122)) (- c 87))
                         ((and (>= c 65) (<= c 90)) (- c 55))
                         (t 9999999)))))
      ((#x0C #x0D) (let ((v (g-strtol a0 a2)))                 ; strtoul, strtol
                     (unless (= a1 0) (wr32 a1 *strtol-end*))
                     (ret v)))
      ((#x0E #x0F) (ret (if (logbitp 31 a0) (wrap 32 (- a0)) a0)))    ; abs, labs
      ((#x10 #x11) (ret (g-strtol a0 10)))                    ; atoi, atol
      (#x12 (let ((v (g-strtol a0 10))) (wr32 a1 v) (ret *strtol-end*)))  ; atob
      (#x13 (wr32 a0 (reg r-ra)) (wr32 (+ a0 4) (reg r-sp)) (wr32 (+ a0 8) (reg r-fp))   ; setjmp
            (dotimes (i 8) (wr32 (+ a0 12 (* 4 i)) (reg (+ r-s0 i))))
            (wr32 (+ a0 #x2C) (reg r-gp))
            (ret 0))
      (#x14 (set-reg r-ra (rd32 a0)) (set-reg r-sp (rd32 (+ a0 4))) (set-reg r-fp (rd32 (+ a0 8)))  ; longjmp
            (dotimes (i 8) (set-reg (+ r-s0 i) (rd32 (+ a0 12 (* 4 i)))))
            (set-reg r-gp (rd32 (+ a0 #x2C)))
            (ret a1))
      (#x15 (let ((d (+ a0 (g-strlen a0))) (s a1))             ; strcat
              (loop (let ((c (rd8 s))) (wr8 d c) (setq d (+ d 1) s (+ s 1)) (when (= c 0) (return))))
              (ret a0)))
      (#x16 (let ((d (+ a0 (g-strlen a0))) (s a1) (k a2))       ; strncat
              (loop while (> k 0) do
                (let ((c (rd8 s))) (when (= c 0) (return)) (wr8 d c) (setq d (+ d 1) s (+ s 1) k (- k 1))))
              (wr8 d 0)
              (ret a0)))
      (#x17 (ret (g-strncmp a0 a1 #xFFFFFFFF)))               ; strcmp
      (#x18 (ret (g-strncmp a0 a1 a2)))                       ; strncmp
      (#x19 (let ((d a0) (s a1))                              ; strcpy
              (loop (let ((c (rd8 s))) (wr8 d c) (setq d (+ d 1) s (+ s 1)) (when (= c 0) (return))))
              (ret a0)))
      (#x1A (let ((i 0))                                      ; strncpy
              (declare (type u32 i))
              (loop while (< i a2) do
                (let ((c (rd8 (+ a1 i)))) (wr8 (+ a0 i) c) (setq i (+ i 1)) (when (= c 0) (return))))
              (loop while (< i a2) do (wr8 (+ a0 i) 0) (setq i (+ i 1)))
              (ret a0)))
      (#x1B (ret (g-strlen a0)))
      ((#x1C #x1E) (ret (g-strchr a0 a1)))                    ; index, strchr
      ((#x1D #x1F) (ret (g-strrchr a0 a1)))                   ; rindex, strrchr
      (#x20 (let ((s a0) (r 0))                               ; strpbrk
              (declare (type u32 s r))
              (loop while (/= (rd8 s) 0) do
                (when (g-in-set a1 (rd8 s)) (setq r s) (return))
                (setq s (+ s 1)))
              (ret r)))
      ((#x21 #x22) (let ((s a0))                              ; strspn, strcspn
                     (declare (type u32 s))
                     (loop while (and (/= (rd8 s) 0) (if (= n #x21) (g-in-set a1 (rd8 s)) (not (g-in-set a1 (rd8 s))))) do (setq s (+ s 1)))
                     (ret (- s a0))))
      (#x23 (let ((s (if (= a0 0) *strtok-save* a0)))          ; strtok
              (declare (type u32 s))
              (if (= s 0)
                  (ret 0)
                  (progn
                    (loop while (and (/= (rd8 s) 0) (g-in-set a1 (rd8 s))) do (setq s (+ s 1)))
                    (if (= (rd8 s) 0)
                        (progn (setq *strtok-save* 0) (ret 0))
                        (let ((tok s))
                          (loop while (and (/= (rd8 s) 0) (not (g-in-set a1 (rd8 s)))) do (setq s (+ s 1)))
                          (if (/= (rd8 s) 0)
                              (progn (wr8 s 0) (setq *strtok-save* (+ s 1)))
                              (setq *strtok-save* 0))
                          (ret tok)))))))
      (#x24 (let ((nl (g-strlen a1)) (s a0) (r 0))              ; strstr
              (declare (type u32 s r))
              (if (= nl 0)
                  (ret a0)
                  (progn
                    (loop while (/= (rd8 s) 0) do
                      (when (= (g-strncmp s a1 nl) 0) (setq r s) (return))
                      (setq s (+ s 1)))
                    (ret r)))))
      (#x25 (let ((c (logand a0 #xFF))) (ret (if (and (>= c 97) (<= c 122)) (- c 32) c))))   ; toupper
      (#x26 (let ((c (logand a0 #xFF))) (ret (if (and (>= c 65) (<= c 90)) (+ c 32) c))))    ; tolower
      (#x27 (g-memmove a1 a0 a2) (ret a1))                    ; bcopy
      (#x28 (dotimes (i a1) (wr8 (+ a0 i) 0)) (ret a0))       ; bzero
      ((#x29 #x2D) (let ((r 0))                               ; bcmp, memcmp
                     (declare (type u32 r))
                     (dotimes (i a2)
                       (let ((d (- (rd8 (+ a0 i)) (rd8 (+ a1 i)))))
                         (unless (= d 0) (setq r (wrap 32 d)) (return))))
                     (ret r)))
      (#x2A (dotimes (i a2) (wr8 (+ a0 i) (rd8 (+ a1 i)))) (ret a0))   ; memcpy
      (#x2B (dotimes (i a2) (wr8 (+ a0 i) a1)) (ret a0))                ; memset
      (#x2C (g-memmove a0 a1 a2) (ret a0))                              ; memmove
      (#x2E (let ((r 0))                                                ; memchr
              (declare (type u32 r))
              (dotimes (i a2) (when (= (rd8 (+ a0 i)) (logand a1 #xFF)) (setq r (+ a0 i)) (return)))
              (ret r)))
      (#x2F (setq *rand-seed* (wrap 32 (+ (* *rand-seed* 1103515245) 12345)))   ; rand
            (ret (logand (ash *rand-seed* -16) #x7FFF)))
      (#x30 (setq *rand-seed* a0) (ret-void))                  ; srand
      (#x31 (if (or (< a1 2) (/= (fr-push fr-qsort) 0))       ; qsort(base, n, size, cmp)
                (ret-void)
                (progn
                  (setf (fr 1) a0 (fr 2) a1 (fr 3) a2 (fr 4) (reg r-a3) (fr 5) 1 (fr 6) 1 (fr 7) (reg r-ra))
                  (qsort-compare))))
      (#x33 (ret (heap-malloc a0)))
      (#x34 (heap-free a0) (ret-void))
      (#x37 (let* ((sz (wrap 32 (* a0 a1))) (p (heap-malloc sz)))   ; calloc
              (unless (= p 0) (dotimes (i sz) (wr8 (+ p i) 0)))
              (ret p)))
      (#x38 (cond ((= a0 0) (ret (heap-malloc a1)))                  ; realloc
                  ((= a1 0) (heap-free a0) (ret 0))
                  (t (let ((old (- (logand (rd32 (- a0 4)) #xFFFFFFFC) 4)) (p (heap-malloc a1)))
                       (unless (= p 0) (g-memmove p a0 (min old a1)) (heap-free a0))
                       (ret p)))))
      (#x39 (heap-init a0 a1) (ret-void))                      ; InitHeap
      (#x3B (ret #xFFFFFFFF))                                  ; getchar
      (#x3C (tty-char a0) (ret a0))                            ; putchar
      (#x3D (ret 0))                                           ; gets
      (#x3E (tty-puts a0) (ret 0))                             ; puts
      (#x3F (ret (g-printf a0 1)))                             ; printf
      (#x40 (say 1 "bios: SystemErrorUnresolvedException ra " (hex (reg r-ra) 8)) (ret-void))
      (#x41 (if (= (find-file a0) 0)                           ; LoadExeHeader
                (progn (iso-read *iso-file-lba* 2048 *file-buf*) (to-ram a1 (+ *file-buf* #x10) #x3C) (ret 1))
                (ret 0)))
      (#x42 (ret (load-exe a0 a1)))                            ; LoadExeFile
      (#x43 (hle-exec a0 a1 a2))                               ; DoExecute
      ((#x44 #x45) (ret-void))                                 ; FlushCache, init_a0_b0_c0_vectors
      ((#x46 #x47) (gpu-upload a0 a1 a2 (reg r-a3) (arg 4)) (ret 0))   ; GPU_dw, gpu_send_dma
      (#x48 (io-write32 #x1F801814 a0) (ret 0))                 ; SendGP1Command
      (#x49 (io-write32 #x1F801810 a0) (ret 0))                 ; GPU_cw
      (#x4A (dotimes (i a1) (io-write32 #x1F801810 (rd32 (+ a0 (* 4 i))))) (ret 0))   ; GPU_cwp
      (#x4B (gpu-linked-list a0) (ret 0))                      ; send_gpu_linked_list
      (#x4C (ret-void))                                        ; gpu_abort_dma
      (#x4D (ret (io-read32 #x1F801814)))                      ; GetGPUStatus
      (#x4E (ret 0))                                           ; gpu_sync
      (#x51 (let ((hdr (logior k-exehdr #x80000000)))          ; LoadAndExecute
              (if (= (load-exe a0 hdr) 0)
                  (ret 0)
                  (progn (wr32 (+ hdr xh-saddr) a1) (wr32 (+ hdr xh-ssize) a2) (hle-exec hdr 1 0)))))
      ((#x54 #x71 #x55 #x70) (ret 1))                          ; CdInit, _96_init, _bu_init
      ((#x56 #x72) (ret-void))                                 ; CdRemove, _96_remove
      (#x9C (setq *conf-ev* a0 *conf-tcb* a1 *conf-sp* a2) (ret-void))   ; SetConf
      (#x9D (wr32 a0 *conf-ev*) (wr32 a1 *conf-tcb*) (wr32 a2 *conf-sp*) (ret-void))   ; GetConf
      (#x9F (ret-void))                                        ; SetMemSize
      ((#xA2 #xA3) (ret 0))                                    ; EnqueueCdIntr, DequeueCdIntr
      (#xA5 (dotimes (i a0)                                    ; CdReadSector(count, sector, buffer)
              (iso-read (+ a1 i) 2048 *file-buf*)
              (to-ram (+ a2 (* i 2048)) *file-buf* 2048))
            (ret a0))
      (#xA6 (ret 0))                                           ; CdGetStatus
      ((#xAB #xAC) (card-done a0) (ret 1))                     ; _card_info, _card_async_load_directory
      (#xAD (ret-void))                                        ; set_card_auto_format
      (#xAF (ret 1))                                           ; card_write_test
      (#xB4 (ret 0))                                           ; GetSystemInfo
      (t (unknown-call #xA n))))
  0)

(defun call-b (n)
  (declare (type u32 n))
  (let ((a0 (reg r-a0)) (a1 (reg r-a1)) (a2 (reg r-a2)))
    (case n
      (#x00 (let ((sz (logand (+ a0 3) #xFFFFFFFC)))              ; alloc_kernel_memory
              (if (> (+ *kheap-ptr* sz) k-kheap-end)
                  (ret 0)
                  (progn (ret (logior *kheap-ptr* #x80000000)) (setq *kheap-ptr* (+ *kheap-ptr* sz))))))
      (#x01 (ret 0))                                           ; free_kernel_memory
      (#x02 (let ((tm (logand a0 3)) (mode 0))                 ; SetRCnt(spec, target, mode)
              (declare (type u32 mode))
              (if (= tm 3)
                  (ret 0)
                  (progn
                    (io-write16 (rcnt-io tm 4) 0)
                    (io-write16 (rcnt-io tm 8) (logand a1 #xFFFF))
                    (when (logbitp 12 a2) (setq mode (logior mode #x50)))
                    (when (logbitp 8 a2) (setq mode (logior mode 8)))
                    (when (logbitp 4 a2) (setq mode (logior mode 1)))
                    (when (logbitp 0 a2) (setq mode (logior mode (if (= tm 2) #x200 #x100))))
                    (io-write16 (rcnt-io tm 4) mode)
                    (ret 1)))))
      (#x03 (ret (if (= (logand a0 3) 3) 0 (io-read16 (rcnt-io (logand a0 3) 0)))))   ; GetRCnt
      (#x04 (let ((tm (logand a0 3)))                          ; StartRCnt
              (io-write32 #x1F801074 (logior (io-read32 #x1F801074) (if (= tm 3) 1 (ash 1 (+ tm 4)))))
              (ret 1)))
      (#x05 (let ((tm (logand a0 3)))                          ; StopRCnt
              (io-write32 #x1F801074 (logand (io-read32 #x1F801074) (lognot (if (= tm 3) 1 (ash 1 (+ tm 4))))))
              (ret 1)))
      (#x06 (unless (= (logand a0 3) 3) (io-write16 (rcnt-io (logand a0 3) 0) 0)) (ret 1))   ; ResetRCnt
      (#x07 (deliver-event a0 a1 (reg r-ra)))                  ; DeliverEvent
      (#x08 (let ((h #xFFFFFFFF))                              ; OpenEvent(class, spec, mode, func)
              (declare (type u32 h))
              (dotimes (i *evcb-count*)
                (let ((e (evcb i)))
                  (when (= (rd32 (+ e 4)) evst-free)
                    (wr32 e a0) (wr32 (+ e 8) a1) (wr32 (+ e 12) a2) (wr32 (+ e 16) (reg r-a3))
                    (wr32 (+ e 4) evst-disabled)
                    (setq h (logior #xF1000000 i))
                    (return))))
              (when (= h #xFFFFFFFF) (say 1 "bios: OpenEvent: no EvCB left"))
              (ret h)))
      (#x09 (let ((s (ev-slot a0)))                             ; CloseEvent
              (when (>= s 0) (wr32 (+ (evcb s) 4) evst-free))
              (ret 1)))
      ((#x0A #x0B) (let ((s (ev-slot a0)))                      ; WaitEvent, TestEvent
                     (if (< s 0)
                         (ret 0)
                         (let ((st (rd32 (+ (evcb s) 4))))
                           (cond ((= st evst-ready)
                                  (when (= (rd32 (+ (evcb s) 12)) evmd-ready)
                                    (wr32 (+ (evcb s) 4) evst-enabled))
                                  (ret 1))
                                 ((and (= n #x0A) (= st evst-enabled))
                                  (return-from call-b 1))
                                 (t (ret 0)))))))
      ((#x0C #x0D) (let ((s (ev-slot a0)))                      ; EnableEvent, DisableEvent
                     (when (and (>= s 0) (/= (rd32 (+ (evcb s) 4)) evst-free))
                       (wr32 (+ (evcb s) 4) (if (= n #x0C) evst-enabled evst-disabled)))
                     (ret 1)))
      (#x0E (let ((h #xFFFFFFFF))                              ; OpenThread(pc, sp, gp)
              (declare (type u32 h))
              (dotimes (i *tcb-count*)
                (let ((tc (+ k-tcb (* i sizeof-tcb))))
                  (when (= (rd32 tc) tcb-free)
                    (wr32 tc tcb-used)
                    (wr32 (+ tc 8 (* 4 r-gp)) a2) (wr32 (+ tc 8 (* 4 r-sp)) a1) (wr32 (+ tc 8 (* 4 r-fp)) a1)
                    (wr32 (+ tc #x88) a0) (wr32 (+ tc #x94) #x40000404)
                    (setq h (logior #xFF000000 i))
                    (return))))
              (ret h)))
      (#x0F (when (< (logand a0 #xFFFF) *tcb-count*)             ; CloseThread
              (wr32 (+ k-tcb (* (logand a0 #xFFFF) sizeof-tcb)) tcb-free))
            (ret 1))
      (#x10 (if (>= (logand a0 #xFFFF) *tcb-count*)             ; ChangeThread
                (ret #xFFFFFFFF)
                (let ((from (cur-tcb)) (to (+ k-tcb (* (logand a0 #xFFFF) sizeof-tcb))))
                  (set-reg r-v0 1)
                  (save-context from (reg r-ra))
                  (wr32 (+ from #x94) (sr-push (cop0r 12)))
                  (wr32 (logand (rd32 k-process) #x1FFFFF) (logior to #x80000000))
                  (restore-context to))))
      (#x12 (say 1 "bios: InitPAD")                            ; InitPAD(buf1, siz1, buf2, siz2)
            (setq *pad-buf-old* 0 *pad-buf1* a0 *pad-buf2* a2)
            (unless (= a0 0) (wr8 a0 #xFF) (wr8 (+ a0 1) #xFF))
            (unless (= a2 0) (wr8 a2 #xFF) (wr8 (+ a2 1) #xFF))
            (ret 1))
      (#x13 (say 1 "bios: StartPAD")                           ; StartPAD
            (setq *pad-started* 1)
            (io-write32 #x1F801074 (logior (io-read32 #x1F801074) 1))
            (setf (cop0r 12) (logior (cop0r 12) #x401))
            (irq-update)
            (ret 1))
      (#x14 (setq *pad-started* 0) (ret-void))                 ; StopPAD
      (#x15 (if (and (/= a0 #x20000000) (/= a0 #x20000001))   ; PAD_init(type, buf)
                (ret 0)
                (progn
                  (setq *pad-buf-old* a1 *pad-buf1* 0 *pad-buf2* 0 *pad-started* 1)
                  (wr32 a1 #xFFFFFFFF)
                  (io-write32 #x1F801074 (logior (io-read32 #x1F801074) 1))
                  (setf (cop0r 12) (logior (cop0r 12) #x401))
                  (irq-update)
                  (ret 2))))
      (#x16 (ret #xFFFFFFFF))                                  ; PAD_dr
      (#x17 (return-from-exception))                           ; ReturnFromException
      (#x18 (setq *custom-exit* 0) (ret-void))                 ; ResetEntryInt
      (#x19 (setq *custom-exit* a0) (ret-void))                ; HookEntryInt
      (#x20 (dotimes (i *evcb-count*)                          ; UnDeliverEvent(class, spec)
              (let ((e (evcb i)))
                (when (and (= (rd32 (+ e 4)) evst-ready) (= (rd32 e) a0) (= (rd32 (+ e 8)) a1)
                           (= (rd32 (+ e 12)) evmd-ready))
                  (wr32 (+ e 4) evst-enabled))))
            (ret-void))
      (#x32 (ret (f-open a0 a1)))
      (#x33 (ret (f-lseek a0 a1 a2)))
      (#x34 (ret (f-read a0 a1 a2)))
      (#x35 (ret (f-write a0 a1 a2)))
      (#x36 (ret (f-close a0)))
      (#x37 (ret 0))                                           ; ioctl
      (#x38 (say 1 "bios: the program exited (" (dec (sext 32 a0)) ")") (set-pc trap-exit))
      (#x39 (ret 0))                                           ; FileGetDeviceFlag
      (#x3A (ret #xFFFFFFFF))                                  ; getc
      (#x3B (tty-char a0) (ret a0))                            ; putc
      (#x3C (ret #xFFFFFFFF))                                  ; getchar
      (#x3D (tty-char a0) (ret a0))                            ; putchar
      (#x3E (ret 0))                                           ; gets
      (#x3F (tty-puts a0) (ret 0))                             ; puts
      (#x40 (ret 1))                                           ; cd
      (#x41 (ret 0))                                           ; format
      (#x42 (ret (f-firstfile a0 a1)))                         ; firstfile
      (#x43 (ret 0))                                           ; nextfile
      ((#x44 #x45 #x46) (ret 0))                               ; rename, erase, undelete
      ((#x47 #x48 #x49 #x4A #x4B #x4C) (ret 1))                ; AddDevice ..., InitCARD, StartCARD, StopCARD
      (#x4D (card-done a0) (ret 1))                            ; _card_info_subfunc
      (#x4E (ret (card-sector a0 a1 a2 1)))                    ; write_card_sector(port, sector, src)
      (#x4F (ret (card-sector a0 a1 a2 0)))                    ; read_card_sector(port, sector, dst)
      (#x50 (ret-void))                                        ; allow_new_card
      ((#x51 #x53) (ret #xFFFFFFFF))                           ; Krom2RawAdd, Krom2Offset
      ((#x54 #x55) (ret 0))                                    ; GetLastError, GetLastFileError
      (#x56 (ret k-table-c0))                                  ; GetC0Table
      (#x57 (ret k-table-b0))                                  ; GetB0Table
      ((#x58 #x59) (ret 0))                                    ; get_bu_callback_port, testdevice
      (#x5B (setq *clear-pad* a0) (ret-void))                  ; ChangeClearPad
      (#x5C (ret 0))                                           ; get_card_status
      (#x5D (ret 1))                                           ; wait_card_status
      (t (unknown-call #xB n))))
  0)

(defun call-c (n)
  (declare (type u32 n))
  (let ((a0 (reg r-a0)) (a1 (reg r-a1)))
    (case n
      (#x00 (dotimes (i 4) (setf (aref *autoack* i) 1)) (ret 0))   ; EnqueueTimerAndVblankIrqs
      (#x01 (ret 0))                                           ; EnqueueSyscallHandler
      (#x02 (let ((head (+ k-excb (* (logand a0 3) 8))))       ; SysEnqIntRP(prio, elem)
              (wr32 a1 (rd32 head))
              (wr32 head a1)
              (ret 0)))
      (#x03 (let* ((prev (+ k-excb (* (logand a0 3) 8))) (cur (rd32 prev)) (guard 0))   ; SysDeqIntRP
              (declare (type u32 prev cur guard))
              (loop while (and (/= cur 0) (< guard 64)) do
                (when (= cur a1) (wr32 prev (rd32 cur)) (return))
                (setq prev cur cur (rd32 cur) guard (+ guard 1)))
              (ret 0)))
      (#x04 (let ((r #xFFFFFFFF))                              ; get_free_EvCB_slot
              (declare (type u32 r))
              (dotimes (i *evcb-count*) (when (= (rd32 (+ (evcb i) 4)) evst-free) (setq r i) (return)))
              (ret r)))
      (#x05 (let ((r #xFFFFFFFF))                              ; get_free_TCB_slot
              (declare (type u32 r))
              (dotimes (i *tcb-count*) (when (= (rd32 (+ k-tcb (* i sizeof-tcb))) tcb-free) (setq r i) (return)))
              (ret r)))
      (#x06 (hle-exception))                                   ; ExceptionHandler
      ((#x07 #x08 #x09) (ret 0))                               ; InstallExceptionHandlers, SysInitMemory, ...
      (#x0A (let ((old (aref *autoack* (logand a0 3))))         ; ChangeClearRCnt(t, flag)
              (setf (aref *autoack* (logand a0 3)) a1)
              (ret old)))
      ((#x0C #x0D) (ret 0))                                    ; InitDefInt, SetIrqAutoAck
      (#x1C (ret-void))                                        ; AdjustA0Table
      (t (unknown-call #xC n))))
  0)
