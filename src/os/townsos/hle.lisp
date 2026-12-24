;;;; hle.lisp - FM Towns flat protected-mode GDT/IDT setup and Towns OS / Phar Lap HLE.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Sets up a standard flat 32-bit protected-mode environment matching Phar Lap 386|DOS-Extender
;;;; under Towns OS:
;;;; - GDT at 00000800h: 00h null, 08h flat 32-bit code (base 0, limit 4 GiB),
;;;;                     10h flat 32-bit data/stack (base 0, limit 4 GiB).
;;;; - IDT at 00001000h: 256 32-bit interrupt gates (selector 08h, offset FFFE0000h + 4*vec).
;;;;   When guest code runs INT 21h (DOS/Phar Lap) or INT 90h (TBIOS), IA-32 delivers through
;;;;   the real IDT to the trap page; the run loop dispatches DOS-HANDLE-INT and performs IRETD.

(in-package :os.townsos)

;;; ---- what a board gives (src/sys/towns/doshw.lisp) ------------------------------------------

(declaim (notinline towns-hw-phys-write towns-hw-read towns-hw-putc towns-hw-exit towns-hw-count-int
                    towns-hw-frames towns-hw-frame-hz towns-hw-screen-width towns-hw-screen-height
                    towns-hw-vram-base towns-hw-sprite-base towns-hw-present towns-hw-pads))

(defun towns-hw-phys-write (pa size v)
  "write the SIZE bytes of V at physical address PA"
  (declare (ignorable pa size v))
  (error "TOWNS-HW-PHYS-WRITE: the board defines none"))

(defun towns-hw-read (a size)
  "the SIZE bytes at linear address A"
  (declare (ignorable a size))
  (error "TOWNS-HW-READ: the board defines none"))

(defun towns-hw-putc (ch)
  "write the character CH to the console"
  (declare (ignorable ch))
  (error "TOWNS-HW-PUTC: the board defines none"))

(defun towns-hw-exit (code)
  "the program is over with status CODE"
  (declare (ignorable code))
  (error "TOWNS-HW-EXIT: the board defines none"))

(defun towns-hw-count-int ()
  "count a software interrupt"
  (error "TOWNS-HW-COUNT-INT: the board defines none"))

(defun towns-hw-frames ()
  "the frames so far"
  (error "TOWNS-HW-FRAMES: the board defines none"))

(defun towns-hw-frame-hz ()
  "the frames a second"
  (error "TOWNS-HW-FRAME-HZ: the board defines none"))

(defun towns-hw-screen-width ()
  "the screen's width"
  (error "TOWNS-HW-SCREEN-WIDTH: the board defines none"))

(defun towns-hw-screen-height ()
  "the screen's height"
  (error "TOWNS-HW-SCREEN-HEIGHT: the board defines none"))

(defun towns-hw-vram-base ()
  "VRAM's address"
  (error "TOWNS-HW-VRAM-BASE: the board defines none"))

(defun towns-hw-sprite-base ()
  "sprite RAM's address"
  (error "TOWNS-HW-SPRITE-BASE: the board defines none"))

(defun towns-hw-present ()
  "show a frame -> the vblanks so far"
  (error "TOWNS-HW-PRESENT: the board defines none"))

(defun towns-hw-pads ()
  "the pads: pad 1 in bits 0-7, pad 2 above"
  (error "TOWNS-HW-PADS: the board defines none"))

(defconstant +gdt-base+  #x00000800)
(defconstant +idt-base+  #x00001000)
(defconstant +heap-init+ #x00180000)
(defconstant +heap-top+  #x003C0000)

(declaim (type u32 *heap-ptr* *gdt-base* *idt-base*))
(defparameter *heap-ptr* +heap-init+)
(defparameter *gdt-base* +gdt-base+)
(defparameter *idt-base* +idt-base+)

(defun dos-reset ()
  (setq *heap-ptr* +heap-init+ *gdt-base* +gdt-base+ *idt-base* +idt-base+)
  nil)

(defun write-gdt-entry (idx base limit access flags)
  (declare (type u32 idx base limit) (type u8 access flags))
  (let ((a (+ +gdt-base+ (* idx 8)))
        (lo (logior (logand limit #xFFFF)
                    (ash (logand base #xFFFF) 16)))
        (hi (logior (logand (ash base -16) #xFF)
                    (ash access 8)
                    (ash (logand (ash limit -16) #xF) 16)
                    (ash (logand flags #xF) 20)
                    (ash (logand (ash base -24) #xFF) 24))))
    (declare (type u32 a lo hi))
    (towns-hw-phys-write a 4 lo)
    (towns-hw-phys-write (+ a 4) 4 hi))
  nil)

(defun write-idt-gate (vec sel offset type-attr)
  (declare (type u32 vec offset) (type u16 sel) (type u8 type-attr))
  (let ((a (+ +idt-base+ (* vec 8)))
        (lo (logior (logand offset #xFFFF) (ash sel 16)))
        (hi (logior (ash type-attr 8) (logand offset #xFFFF0000))))
    (declare (type u32 a lo hi))
    (towns-hw-phys-write a 4 lo)
    (towns-hw-phys-write (+ a 4) 4 hi))
  nil)

(defun dos-setup-pmode (cpu entry sp)
  "Initialise CPU in flat 32-bit protected mode with GDT/IDT and Towns OS trap gates."
  (declare (type i386 cpu) (type u32 entry sp))
  ;; GDT: 0=null, 1(08h)=flat 32-bit code (P=1 DPL=0 S=1 E=1 R=1; G=1 D=1),
  ;;      2(10h)=flat 32-bit data (P=1 DPL=0 S=1 W=1; G=1 B=1)
  (write-gdt-entry 0 0 0 0 0)
  (write-gdt-entry 1 0 #xFFFFF #x9A #xC)
  (write-gdt-entry 2 0 #xFFFFF #x92 #xC)
  ;; IDT: 256 32-bit interrupt gates (P=1, DPL=3, type=0xE -> 0xEE) pointing into trap page
  (dotimes (v 256)
    (write-idt-gate v #x0008 (+ +trap-base+ (* v 4)) #xEE))
  ;; Reset CPU registers and load flat 32-bit protected-mode segment caches
  (i386-reset cpu)
  (setf (i386-cr0 cpu) #x00000011            ; PE=1, ET=1, PG=0
        (i386-eflags cpu) #x00000202         ; reserved bit 1 + IF=1
        (i386-gdtb cpu) +gdt-base+
        (i386-gdtl cpu) 23
        (i386-idtb cpu) +idt-base+
        (i386-idtl cpu) 2047
        (i386-eip cpu) entry
        (i386-neip cpu) entry
        (i386-halted cpu) 0)
  ;; Segment order in isa.i386: ES=0 CS=1 SS=2 DS=3 FS=4 GS=5
  (dotimes (s 6)
    (setf (aref (i386-sel cpu) s) (if (= s 1) #x0008 #x0010)
          (aref (i386-sbase cpu) s) 0
          (aref (i386-slimit cpu) s) #xFFFFFFFF
          (aref (i386-sattr cpu) s) (if (= s 1) #xC09B #xC093)))
  ;; Zero GPRs and set ESP
  (dotimes (r 8) (setf (aref (i386-gprs cpu) r) 0))
  (setf (aref (i386-gprs cpu) 4) sp)
  nil)

(defun dos-iretd (cpu carry)
  "Pop EIP, CS and EFLAGS from stack (32-bit IRETD) and set/clear CF according to CARRY."
  (declare (type i386 cpu) (type u8 carry))
  (let* ((esp (aref (i386-gprs cpu) 4))
         (ret-eip (towns-hw-read esp 4))
         (ret-eflags (towns-hw-read (wrap 32 (+ esp 8)) 4))
         (new-eflags (if (= carry 0)
                         (logand ret-eflags #xFFFFFFFE)
                         (logior ret-eflags 1))))
    (declare (type u32 esp ret-eip ret-eflags new-eflags))
    (setf (aref (i386-gprs cpu) 4) (wrap 32 (+ esp 12))
          (i386-eip cpu) ret-eip
          (i386-neip cpu) ret-eip
          (i386-eflags cpu) (logior new-eflags 2)))
  nil)

;;; ---- declarative INT 21h / INT 90h HLE hooks (src/core/hook.lisp) -----------------------------
;;; DEFTOWNS-INT takes a declared service (svc.lisp) and registers it in core's shared hook grammar (:abi :sysv-i386, :via :address at the IDT trap gate address,
;;; :selector ("EAX" (ash ah 8)) with :selector-mask #xFF00). DEFINE-TOWNS-INT-DISPATCH generates
;;; DOS-INT21 and DOS-INT90 from HOOK-SYSCALLS.

(defconstant +dos-int21-entry+ (+ +trap-base+ (* #x21 4)))
(defconstant +dos-int90-entry+ (+ +trap-base+ (* #x90 4)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *towns-int-entries*
    `((:dos   ,+dos-int21-entry+ #x21)
      (:tbios ,+dos-int90-entry+ #x90))
    "(TABLE ENTRY VECTOR): each HLE interrupt table's IDT trap gate address and vector number")
  (defparameter *towns-int-outcomes* '(:go :error :exit)
    "outcomes of an HLE interrupt body: :go (CF=0), :error (CF=1), :exit (process terminated)")

  (defun towns-int-handler (table ah)
    (intern (format nil "HLE-~A-~2,'0X" (symbol-name table) ah) :os.townsos)))

(defmacro deftowns-int (name &body body)
  "Implement the declared Towns OS (INT 21h) or TBIOS (INT 90h) service NAME and register its hook."
  (let ((decl (svc-decl-by-name name)))
    (unless decl
      (error "DEFTOWNS-INT: ~S is not declared (svc.lisp)" name))
    (let* ((num (first decl))
           (props (fourth decl))
           (plist (loop for k in '(:ret :outcomes :clobbers)
                        when (member k props) append (list k (getf props k))))
           (table (if (= (ash num -8) #x21) :dos :tbios))
           (ah (logand num #xFF))
           (spec (assoc table *towns-int-entries*))
           (entry (second spec))
           (vec (third spec))
           (sym (third decl))
           (where (format nil "~A (INT ~2,'0Xh AH=~2,'0Xh)" sym vec ah))
           (h (towns-int-handler table ah))
           (p (if (getf plist :ret) plist (list* :ret :void plist))))
      (hook-declare-syscall where sym :sysv-i386 entry (list "EAX" (ash ah 8)) h p
                            :selector-mask #xFF00 :outcomes *towns-int-outcomes*)
      `(defun ,h (cpu)
         (declare (type i386 cpu) (ignorable cpu))
         (let ((eax (aref (i386-gprs cpu) 0))
               (ecx (aref (i386-gprs cpu) 1))
               (edx (aref (i386-gprs cpu) 2))
               (ebx (aref (i386-gprs cpu) 3)))
           (declare (type u32 eax ecx edx ebx) (ignorable eax ecx edx ebx))
           (macrolet ((int-error () '(return-from ,h 1))
                      (int-exit (code) (list 'progn (list 'towns-hw-exit code) '(return-from ,h 0))))
             ,@body))
         0))))

;;; ---- Towns OS / Phar Lap INT 21h services -----------------------------------------------------

(deftowns-int dos-putchar
  ;; Write character in DL to console; return character in AL.
  (towns-hw-putc (logand edx #xFF))
  (setf (aref (i386-gprs cpu) 0) (logior (logand eax #xFFFFFF00) (logand edx #xFF))))

(deftowns-int dos-puts
  ;; Write '$'-terminated string at EDX.
  (let ((p edx))
    (declare (type u32 p))
    (dotimes (i 1024)
      (let ((c (towns-hw-read p 1)))
        (declare (type u8 c))
        (when (or (= c os.dos:+string-end+) (= c 0)) (return))
        (towns-hw-putc c)
        (setq p (wrap 32 (+ p 1)))))))

(deftowns-int dos-get-time
  ;; Get time (deterministic from frame count).
  (let* ((sec (mod (floor (towns-hw-frames) (towns-hw-frame-hz)) 60))
         (cs (floor (* (mod (towns-hw-frames) (towns-hw-frame-hz)) 100) (towns-hw-frame-hz))))
    (declare (type u32 sec cs))
    (setf (aref (i386-gprs cpu) 1) 0
          (aref (i386-gprs cpu) 2) (logior (ash sec 8) (logand cs #xFF)))))

(deftowns-int dos-get-version
  ;; Get DOS / Towns OS version (5.0, OEM "TO").
  (setf (aref (i386-gprs cpu) 0) #x00000005
        (aref (i386-gprs cpu) 3) #x0000544F
        (aref (i386-gprs cpu) 1) 0))

(deftowns-int dos-write
  ;; Write ECX bytes from EDX to handle EBX (stdout=1 / stderr=2).
  (if (or (= ebx 1) (= ebx 2))
      (let ((n (min ecx 1024)))
        (declare (type u32 n))
        (dotimes (i n)
          (towns-hw-putc (towns-hw-read (wrap 32 (+ edx i)) 1)))
        (setf (aref (i386-gprs cpu) 0) n))
      (progn
        (setf (aref (i386-gprs cpu) 0) os.dos:+err-invalid-handle+)
        (int-error))))

(deftowns-int dos-alloc
  ;; Allocate EBX paragraphs (16 bytes each) from extended heap.
  (let* ((bytes (wrap 32 (ash (max ebx 1) 4)))
         (aligned (logand (+ *heap-ptr* 15) #xFFFFFFF0)))
    (declare (type u32 bytes aligned))
    (if (<= (+ aligned bytes) +heap-top+)
        (progn
          (setq *heap-ptr* (+ aligned bytes))
          (setf (aref (i386-gprs cpu) 0) aligned))
        (progn
          (setf (aref (i386-gprs cpu) 0) os.dos:+err-not-enough-memory+
                (aref (i386-gprs cpu) 3) (ash (- +heap-top+ *heap-ptr*) -4))
          (int-error)))))

(deftowns-int dos-exit
  ;; Terminate process with return code AL.
  (int-exit (logand eax #xFF)))

;;; ---- FM Towns TBIOS INT 90h services ----------------------------------------------------------

(deftowns-int tbios-query-screen
  ;; Query screen geometry and VRAM/Sprite RAM bases.
  (setf (aref (i386-gprs cpu) 0) (towns-hw-screen-width)
        (aref (i386-gprs cpu) 3) (towns-hw-screen-height)
        (aref (i386-gprs cpu) 1) (towns-hw-vram-base)
        (aref (i386-gprs cpu) 2) (towns-hw-sprite-base)))

(deftowns-int tbios-present
  ;; Present frame / wait VBlank -> return frame count in EAX.
  (setf (aref (i386-gprs cpu) 0) (towns-hw-present)))

(deftowns-int tbios-read-pads
  ;; Read joypads -> AL=pad1, AH=pad2.
  (setf (aref (i386-gprs cpu) 0) (towns-hw-pads)))

;;; ---- Generated dispatch tables via DEFINE-SWI-DISPATCH ----------------------------------------

(define-swi-dispatch dos-int21-dispatch
  :abi :sysv-i386
  :at +dos-int21-entry+
  :mask nil
  :cpu-sym cpu
  :cpu-type i386
  :num-sym nil
  :num-expr (logand (aref (i386-gprs cpu) 0) #xFF00)
  :return-value t
  :otherwise ((setf (aref (i386-gprs cpu) 0) 1) 1))

(define-swi-dispatch dos-int90-dispatch
  :abi :sysv-i386
  :at +dos-int90-entry+
  :mask nil
  :cpu-sym cpu
  :cpu-type i386
  :num-sym nil
  :num-expr (logand (aref (i386-gprs cpu) 0) #xFF00)
  :return-value t
  :otherwise ((setf (aref (i386-gprs cpu) 0) 0) 0))

(defun dos-int21 (cpu)
  "Handle Towns OS / Phar Lap DOS-Extender INT 21h service calls."
  (declare (type i386 cpu))
  (dos-iretd cpu (the u8 (dos-int21-dispatch cpu)))
  nil)

(defun dos-int90 (cpu)
  "Handle FM Towns TBIOS INT 90h minimal HLE services."
  (declare (type i386 cpu))
  (dos-iretd cpu (the u8 (dos-int90-dispatch cpu)))
  nil)

(defun dos-handle-int (cpu vec)
  "Dispatch IDT trap gate for interrupt vector VEC."
  (declare (type i386 cpu) (type u32 vec))
  (towns-hw-count-int)
  (cond
    ((= vec #x21) (dos-int21 cpu))
    ((= vec #x90) (dos-int90 cpu))
    (t (dos-iretd cpu 0)))
  nil)
