;;;; ultra.lisp - core defultra macro, MIPS-O32 ABI helpers, memory accessors, struct macros, and board hooks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Declares Nintendo 64 libultra functions in the shared hook grammar
;;;; (src/core/hook.lisp, :abi :mips-o32). Functions with canonical MIPS-O32
;;;; code words provide :pattern or :patterns (:via :match); higher-level OS
;;;; managers whose compiled schedules vary across SDK versions omit :pattern
;;;; (:via :none) and share the exact same dispatcher for symbol-bound runs.
;;;;
;;;; MIPS-O32 calling convention ([SYSVMIPS] ch. 3, [ULTRALIB]):
;;;;   - Integer/pointer args: a0-a3 (GPR 4-7), then stack sp+16, sp+20, ...
;;;;   - 64-bit integer args (:u64, :i64): aligned to even slot; big-endian
;;;;     hi32 in even slot, lo32 in odd slot (a0:a1, a2:a3, or 8-aligned stack).
;;;;   - Leading float args (before any integer arg, at most two): $f12, $f14;
;;;;     subsequent float args pass in a0-a3 or stack slots.
;;;;   - Returns: 32-bit int/ptr in v0 (sign-extended to 64 bits); 64-bit int
;;;;     hi32 in v0 and lo32 in v1 (both sign-extended); :f32 in $f0; :f64 in
;;;;     $f0/$f1.

(in-package :os.ultra)

;;; ---- compile-time hook registration and O32 ABI argument placement -------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *libultra-sigs* nil "(NAME WORDS FN-INDEX) of each pattern, newest first")
  (defparameter *libultra-fns* nil "(NAME INSTALL ARGS RET BODY INLINE-PLAN HASH) of each DEFULTRA, newest first")
  (defparameter *n64-vias* '(:match :none))
  (defparameter *n64-installs* '(:thunk :inline))

  (defun ultra-fnv32-ct (s)
    "32-bit FNV-1a hash of function name string S (compile-time)."
    (let ((h #x811C9DC5))
      (dotimes (i (length s) h)
        (setq h (logand (* (logxor h (char-code (char s i))) #x01000193) #xFFFFFFFF)))))

  (defun ultra-narrow-expr (type expr)
    "Narrow a 32-bit unsigned register/stack expression EXPR to formal hook TYPE."
    (case type
      ((:addr :u32 :usize) `(wrap 32 ,expr))
      ((:i32 :isize) `(wrap 64 (sext 32 ,expr)))
      (:bool `(if (= (wrap 8 ,expr) 0) 0 1))
      (:u8 `(wrap 8 ,expr))
      (:i8 `(wrap 64 (sext 8 (wrap 8 ,expr))))
      (:u16 `(wrap 16 ,expr))
      (:i16 `(wrap 64 (sext 16 (wrap 16 ,expr))))
      (t `(wrap 32 ,expr))))

  (defun ultra-o32-bindings (args)
    "Return LET bindings for ARGS ((NAME TYPE) ...) under the MIPS-O32 big-endian ABI."
    (let ((slot 0) (seen-int nil) (fp-idx 0) (out nil))
      (dolist (a args (nreverse out))
        (let ((name (first a)) (ty (second a)))
          (cond
            ((eq ty :f32)
             (cond ((and (not seen-int) (< fp-idx 2))
                    (let ((freg (if (= fp-idx 0) 12 14)))
                      (push `(,name (vr4300-fpr-read32 cpu ,freg)) out)
                      (incf fp-idx)
                      (incf slot)))
                   ((< slot 4)
                    (push `(,name (wrap 32 (aref (mips-gpr cpu) ,(+ 4 slot)))) out)
                    (incf slot))
                   (t
                    (push `(,name (ultra-stack-u32 cpu ,(* slot 4))) out)
                    (incf slot))))
            ((eq ty :f64)
             (setq slot (logand (+ slot 1) (lognot 1)))
             (cond ((and (not seen-int) (< fp-idx 2))
                    (let ((freg (if (= fp-idx 0) 12 14)))
                      (push `(,name (vr4300-fpr-read64 cpu ,freg)) out)
                      (incf fp-idx)
                      (incf slot 2)))
                   ((<= (+ slot 2) 4)
                    (push `(,name (logior (ash (wrap 32 (aref (mips-gpr cpu) ,(+ 4 slot))) 32)
                                          (wrap 32 (aref (mips-gpr cpu) ,(+ 5 slot)))))
                          out)
                    (incf slot 2))
                   (t
                    (push `(,name (ultra-stack-u64 cpu ,(* slot 4))) out)
                    (incf slot 2))))
            ((member ty '(:u64 :i64))
             (setq seen-int t
                   slot (logand (+ slot 1) (lognot 1)))
             (if (<= (+ slot 2) 4)
                 (push `(,name (logior (ash (wrap 32 (aref (mips-gpr cpu) ,(+ 4 slot))) 32)
                                       (wrap 32 (aref (mips-gpr cpu) ,(+ 5 slot)))))
                       out)
                 (push `(,name (ultra-stack-u64 cpu ,(* slot 4))) out))
             (incf slot 2))
            (t
             (setq seen-int t)
             (let ((raw (if (< slot 4)
                            `(aref (mips-gpr cpu) ,(+ 4 slot))
                            `(ultra-stack-u32 cpu ,(* slot 4)))))
               (push `(,name ,(ultra-narrow-expr ty raw)) out)
               (incf slot))))))))

  (defun ultra-plan-word (args plan)
    "Encode PLAN (:fill DST N BYTE) or (:move DST SRC N) into one 64-bit word for the recompiler:
     kind (1 fill, 2 move) at bits 0..7, DST/SRC/N GPRs (a0-a3: 4-7) at bits 8, 16, 24, constant
     fill byte at bits 32..39; 0 when PLAN is nil or cannot be encoded as a constant-byte plan."
    (flet ((reg (x)
             (let ((i (position x args :key #'first)))
               (and i (< i 4) (+ 4 i)))))
      (cond ((null plan) 0)
            ((eq (first plan) :fill)
             (let ((rd (reg (second plan))) (rn (reg (third plan))))
               (if (and rd rn (integerp (fourth plan)))
                   (logior 1 (ash rd 8) (ash rn 24) (ash (logand (fourth plan) 255) 32))
                   0)))
            ((eq (first plan) :move)
             (let ((rd (reg (second plan))) (rs (reg (third plan))) (rn (reg (fourth plan))))
               (if (and rd rs rn)
                   (logior 2 (ash rd 8) (ash rs 16) (ash rn 24))
                   0)))
            (t 0)))))

(defmacro defultra (name &rest rest)
  "Declare the libultra function NAME (string). When :pattern or :patterns is given, registers
   MIPS-O32 code patterns (:via :match); otherwise registers NAME as an OS service entrypoint
   (:via :none) callable by symbol binding or direct dispatch."
  (multiple-value-bind (plist body) (hook-split rest)
    (hook-check-proto name plist)
    (let* ((has-pats (or (getf plist :patterns) (getf plist :pattern)))
           (pats (cond ((getf plist :patterns) (getf plist :patterns))
                       ((getf plist :pattern) (list (getf plist :pattern)))
                       (t nil)))
           (default-via (if has-pats :match :none))
           (via (hook-check-via name plist *n64-vias* default-via))
           (install (hook-check-install name plist *n64-installs* (if has-pats :any :thunk)))
           (hash (ultra-fnv32-ct name)))
      `(eval-when (:compile-toplevel :load-toplevel :execute)
         (hook-declare ,name '(:abi :mips-o32 :ret ,(getf plist :ret) :args ,(getf plist :args)
                               :effects ,(or (getf plist :effects) :any) :via ,via :install ,install
                               ,@(and (getf plist :variadic) (list :variadic (getf plist :variadic)))
                               ,@(and (getf plist :inline) (list :inline (getf plist :inline)))
                               ,@(hook-clobbers-given plist)))
         (let ((k (length *libultra-fns*)))
           (push (list ,name ,install ',(getf plist :args) ,(getf plist :ret) ',body ',(getf plist :inline) ,hash)
                 *libultra-fns*)
           ,@(mapcar (lambda (p) `(push (list ,name ',(mips-sigpat :vr4300 p) k) *libultra-sigs*)) pats))
         ,name))))

(defmacro define-libultra-matcher (name read)
  "Define the signature matcher NAME (DEFSIGMATCH) over every DEFULTRA pattern so far, in declaration order."
  `(defsigmatch ,name ,read 4 256 ,@(mapcar #'second (reverse *libultra-sigs*))))

;;; ---- guest struct macro (big-endian N64 VR4300 ABI) ----------------------------------------------

(defmacro def-ultra-struct (name size &rest fields)
  "Define big-endian guest struct NAME of SIZE bytes with FIELDS ((FIELD OFFSET WIDTH) ...),
   emitting +NAME-SIZE+, +NAME-FIELD+ offset constants, and PA-based getters/setters."
  (let ((sname (symbol-name name)))
    `(progn
       (defconstant ,(intern (format nil "+~A-SIZE+" sname)) ,size)
       ,@(loop for (f off width) in fields
               for fn = (symbol-name f)
               for off-sym = (intern (format nil "+~A-~A+" sname fn))
               for get-sym = (intern (format nil "~A-~A" sname fn))
               for set-sym = (intern (format nil "SET-~A-~A" sname fn))
               collect `(defconstant ,off-sym ,off)
               collect (ecase width
                         (8 `(defun ,get-sym (pa) (declare (type u32 pa)) (ultra-rd8 (+ pa ,off))))
                         (16 `(defun ,get-sym (pa) (declare (type u32 pa)) (ultra-rd16 (+ pa ,off))))
                         (32 `(defun ,get-sym (pa) (declare (type u32 pa)) (ultra-rd32 (+ pa ,off))))
                         (64 `(defun ,get-sym (pa) (declare (type u32 pa)) (ultra-rd64 (+ pa ,off)))))
               collect (ecase width
                         (8 `(defun ,set-sym (pa v) (declare (type u32 pa) (type u8 v)) (ultra-wr8 (+ pa ,off) v)))
                         (16 `(defun ,set-sym (pa v) (declare (type u32 pa) (type u16 v)) (ultra-wr16 (+ pa ,off) v)))
                         (32 `(defun ,set-sym (pa v) (declare (type u32 pa) (type u32 v)) (ultra-wr32 (+ pa ,off) v)))
                         (64 `(defun ,set-sym (pa v) (declare (type u32 pa) (type u64 v)) (ultra-wr64 (+ pa ,off) v))))))))

;;; ---- runtime state and memory/ABI helpers --------------------------------------------------------

(declaim (type u32 *ultra-ram* *ultra-entry* *ultra-charge*)
         (type u8 *ultra-declined* *ultra-scanned* *ultra-context-switched*)
         (type u64 *ultra-extra* *ultra-calls* *ultra-sites*))
(defparameter *ultra-ram* (* 8 1024 1024) "RDRAM size in bytes")
(defparameter *ultra-entry* 0 "cartridge entry point (KSEG0); 0 disables boot scan")
(defparameter *ultra-scanned* 0)
(defparameter *ultra-charge* 1)
(defparameter *ultra-declined* 0)
(defparameter *ultra-context-switched* 0 "1 when an OS call loaded a new OSThread context directly into CPU")
(defparameter *ultra-extra* 0 "instructions an inline call charged beyond its one")
(defparameter *ultra-calls* 0 "HLE calls executed")
(defparameter *ultra-sites* 0 "pattern sites found")

(defun ultra-decline ()
  "Decline HLE for this call so the guest's own code runs."
  (setq *ultra-declined* 1)
  0)

(defun ultra-charge (n)
  "Charge N VR4300 instructions (minimum 1) for this HLE call."
  (declare (type u32 n))
  (setq *ultra-charge* (max n 1))
  0)

(defun ultra-phys (va n)
  "Physical address of the N bytes at KSEG0/KSEG1 VA when all lie in RDRAM, else #xFFFFFFFF."
  (declare (type u32 va n))
  (let ((p (logand va #x1FFFFFFF)))
    (declare (type u32 p))
    (if (and (>= va #x80000000) (< va #xC0000000) (<= (+ p n) *ultra-ram*))
        p
        #xFFFFFFFF)))

(defun ultra-vtop (cpu va)
  "Translate virtual address VA (32-bit KSEG0/KSEG1 or TLB-mapped) to physical address, or #xFFFFFFFF."
  (declare (type mips cpu) (type u32 va))
  (cond ((and (>= va #x80000000) (< va #xC0000000))
         (logand va #x1FFFFFFF))
        (t
         (let ((p (vr4300-vtop cpu (wrap 64 (sext 32 va)))))
           (declare (type u64 p))
           (if (< p #x100000000) (wrap 32 p) #xFFFFFFFF)))))

(defun ultra-vtop-ram (cpu va n)
  "Translate VA to a physical RDRAM address covering N bytes, or #xFFFFFFFF."
  (declare (type mips cpu) (type u32 va n))
  (let ((p (ultra-vtop cpu va)))
    (declare (type u32 p))
    (if (and (/= p #xFFFFFFFF) (<= (+ (the u64 p) n) *ultra-ram*)) p #xFFFFFFFF)))

;; Big-endian physical RDRAM accessors (guest memory on VR4300 is big-endian).
(defun ultra-rd8 (pa) (declare (type u32 pa)) (wrap 8 (isa.mips::mips-load 8 pa)))
(defun ultra-rd16 (pa) (declare (type u32 pa)) (wrap 16 (isa.mips::mips-load 16 pa)))
(defun ultra-rd32 (pa) (declare (type u32 pa)) (wrap 32 (isa.mips::mips-load 32 pa)))
(defun ultra-rd64 (pa) (declare (type u32 pa)) (wrap 64 (isa.mips::mips-load 64 pa)))

(defun ultra-wr8 (pa v) (declare (type u32 pa) (type u8 v)) (isa.mips::mips-store 8 pa v) nil)
(defun ultra-wr16 (pa v) (declare (type u32 pa) (type u16 v)) (isa.mips::mips-store 16 pa v) nil)
(defun ultra-wr32 (pa v) (declare (type u32 pa v)) (isa.mips::mips-store 32 pa v) nil)
(defun ultra-wr64 (pa v) (declare (type u32 pa) (type u64 v)) (isa.mips::mips-store 64 pa v) nil)

(defun ultra-stack-u32 (cpu off)
  "Read a 32-bit big-endian stack argument at sp + OFF, declining if unmapped."
  (declare (type mips cpu) (type u32 off))
  (let* ((sp (wrap 32 (aref (mips-gpr cpu) 29)))
         (p (ultra-vtop-ram cpu (wrap 32 (+ sp off)) 4)))
    (declare (type u32 sp p))
    (if (= p #xFFFFFFFF)
        (progn (ultra-decline) 0)
        (ultra-rd32 p))))

(defun ultra-stack-u64 (cpu off)
  "Read a 64-bit big-endian stack argument at sp + OFF, declining if unmapped."
  (declare (type mips cpu) (type u32 off))
  (let* ((sp (wrap 32 (aref (mips-gpr cpu) 29)))
         (p (ultra-vtop-ram cpu (wrap 32 (+ sp off)) 8)))
    (declare (type u32 sp p))
    (if (= p #xFFFFFFFF)
        (progn (ultra-decline) 0)
        (ultra-rd64 p))))

(defun ultra-fnv32 (pa max-len)
  "32-bit FNV-1a hash of a NUL-terminated guest string at physical address PA."
  (declare (type u32 pa max-len))
  (let ((h #x811C9DC5))
    (declare (type u32 h))
    (dotimes (i max-len h)
      (let ((b (ultra-rd8 (+ pa i))))
        (declare (type u8 b))
        (when (= b 0) (return h))
        (setq h (wrap 32 (* (logxor h b) #x01000193)))))))

;;; ---- board hardware hooks (notinline; wired by src/sys/n64/ultrahw.lisp) -------------------------
;;; Default implementations access standard N64 physical RCP MMIO via mips-bus-read32 / -write32
;;; so the OS layer remains board-independent and usable in standalone CPU+OS tests.

(declaim (notinline ultra-hw-io-read32 ultra-hw-io-write32 ultra-hw-mem-size ultra-hw-tv-type
                    ultra-hw-rom-size ultra-hw-vi-clock ultra-hw-vi-field
                    ultra-hw-pad-present ultra-hw-pad-buttons ultra-hw-pad-x ultra-hw-pad-y
                    ultra-hw-pak-type ultra-hw-pak-read32 ultra-hw-pak-write32 ultra-hw-rumble
                    ultra-hw-eeprom-size ultra-hw-eeprom-read ultra-hw-eeprom-write))

(defun ultra-hw-io-read32 (pa)
  "Read 32-bit physical RCP MMIO or cartridge register at PA."
  (declare (type u32 pa))
  (wrap 32 (mips-bus-read32 pa)))

(defun ultra-hw-io-write32 (pa v)
  "Write 32-bit value V to physical RCP MMIO or cartridge register at PA."
  (declare (type u32 pa v))
  (mips-bus-write32 pa v)
  nil)

(defun ultra-hw-mem-size ()
  "Installed RDRAM size in bytes (4 MiB or 8 MiB)."
  *ultra-ram*)

(defun ultra-hw-tv-type ()
  "TV standard: 0 PAL, 1 NTSC, 2 MPAL."
  1)

(defun ultra-hw-rom-size ()
  "Loaded cartridge ROM size in bytes."
  0)

(defun ultra-hw-vi-clock ()
  "VI clock frequency in Hz (NTSC default 48.681812 MHz)."
  48681812)

(defun ultra-hw-vi-field ()
  "Current VI field (0 or 1)."
  (logand (ultra-hw-io-read32 #x04400010) 1))

(defun ultra-hw-pad-present (port)
  "1 when a standard N64 controller is connected on PORT (0..3), else 0."
  (declare (type u8 port))
  (if (= port 0) 1 0))

(defun ultra-hw-pad-buttons (port)
  "16-bit N64 button bitmask for PORT."
  (declare (type u8 port) (ignore port))
  0)

(defun ultra-hw-pad-x (port)
  "Signed 8-bit control stick X axis for PORT."
  (declare (type u8 port) (ignore port))
  0)

(defun ultra-hw-pad-y (port)
  "Signed 8-bit control stick Y axis for PORT."
  (declare (type u8 port) (ignore port))
  0)

(defun ultra-hw-pak-type (port)
  "Accessory type in PORT: 0 none, 1 Controller Pak, 2 Rumble Pak."
  (declare (type u8 port))
  (if (= port 0) 1 0))

(defun ultra-hw-pak-read32 (port addr dst-pa)
  "Read 32 bytes from PORT's Controller Pak at byte offset ADDR into RDRAM DST-PA -> 0 ok, -1 error."
  (declare (type u8 port) (type u16 addr) (type u32 dst-pa) (ignore port addr))
  (dotimes (i 32) (ultra-wr8 (+ dst-pa i) 0))
  0)

(defun ultra-hw-pak-write32 (port addr src-pa)
  "Write 32 bytes from RDRAM SRC-PA into PORT's Controller Pak at byte offset ADDR -> 0 ok, -1 error."
  (declare (type u8 port) (type u16 addr) (type u32 src-pa) (ignore port addr src-pa))
  0)

(defun ultra-hw-rumble (port on)
  "Set Rumble Pak motor on PORT to ON (1 start, 0 stop) -> 0 ok, 1 error."
  (declare (type u8 port on) (ignore port on))
  0)

(defun ultra-hw-eeprom-size ()
  "Cartridge EEPROM size in bytes (0 none, 512 4Kbit, 2048 16Kbit)."
  512)

(defun ultra-hw-eeprom-read (block dst-pa)
  "Read 8-byte EEPROM block BLOCK into RDRAM DST-PA -> 0 ok, -1 error."
  (declare (type u32 block dst-pa) (ignore block))
  (dotimes (i 8) (ultra-wr8 (+ dst-pa i) #xFF))
  0)

(defun ultra-hw-eeprom-write (block src-pa)
  "Write 8 bytes from RDRAM SRC-PA into EEPROM block BLOCK -> 0 ok, -1 error."
  (declare (type u32 block src-pa) (ignore block src-pa))
  0)
