;;;; match.lisp - PPU functions found in a module's code by their words (:via :match), and their HLE.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Alongside dynamic NID imports (:via :import, nid.lisp / abi.lisp), a PPU
;;;; executable or PRX may statically link standard routines with no symbols.
;;;; DEFHLE-MATCH declares such a function in the shared hook grammar
;;;; (src/core/hook.lisp, :abi :ppc64-elf, :via :match, :install :thunk) with
;;;; one or more instruction patterns over ISA.PPC's DEFINSN descriptions
;;;; (src/core/sigmatch.lisp, verified through ISA.PPC:PPU-DECODE).
;;;;
;;;; At load time (src/sys/ps3/loader/elf.lisp and prx.lisp), HLE-MATCH-SCAN
;;;; runs one compiled matcher (PS3-SIGMATCH-SCAN) over each executable
;;;; segment, records each site's original first word, and patches the entry
;;;; with an opcode-1 trap word starting at +HLE-MATCH-TRAP-BASE+ (disjoint
;;;; from NID indices). Before every invocation (HLE-MATCH-CALL ->
;;;; HLE-MATCH-VERIFY), the site is re-checked against its full pattern
;;;; (substituting the saved first word at entry and reading live guest
;;;; memory for the rest). If guest code has overwritten the body, the site
;;;; is deactivated, its original first word is restored, OS-CODE-GONE drops
;;;; any translated block, and execution continues on the guest's own code.
;;;; Unloading a PRX (prx.lisp, PRX-FREE-SLOT) calls HLE-MATCH-UNMAP to drop
;;;; any sites in the unloaded segments.

(in-package :sys.ps3.lv2)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *ps3-vias* '(:import :match)
    "ways a PS3 PPU hook finds its site: NID :import stub or code :match")
  (defparameter *ps3-installs* '(:thunk)
    "ways a PS3 PPU hook takes over a found site: opcode-1 trap :thunk")
  (defparameter *ps3-match-sigs* nil
    "(NAME PATTERN FN-INDEX) of each pattern, newest first")
  (defparameter *ps3-match-fns* nil
    "(NAME ARGS RET BODY WRAPPER-SYM) of each DEFHLE-MATCH, newest first")

  (defun ps3-match-wrapper-sym (name)
    (intern (format nil "HLE-MATCH/~A" (string-upcase name)) :sys.ps3.lv2))

  (defun ps3-match-arg-form (type place)
    "the form reading a :ppc64-elf argument of TYPE from PLACE (HOOK-LAYOUT)"
    (ecase (first place)
      (:r (let ((raw `(hle-arg-gpr cpu ,(second place))))
            (if (eq type :addr) `(wrap 32 ,raw) (hook-narrow type raw))))
      (:f (let ((raw `(hle-fpr cpu ,(nth (second place) *hle-arg-fprs*))))
            (if (eq type :f32) `(float (bits-f64 ,raw) 1.0) `(bits-f64 ,raw))))
      (:stack (let ((raw `(mem-read 64 (wrap 32 (+ (hle-gpr cpu ,*hle-sp-reg*) ,(+ 112 (second place)))))))
                (if (eq type :addr) `(wrap 32 ,raw) (hook-narrow type raw))))))

  (defun ps3-match-ret-form (ret place val)
    "the form storing VAL as RET in PLACE (HOOK-RET-PLACE)"
    (cond ((null place) val)
          ((eq (first place) :r)
           (let ((v (gensym "V")))
             `(let ((,v ,val))
                (setf (aref (ppu-gpr cpu) ,*hle-res-reg*)
                      ,(if (hook-signed-p ret)
                           `(wrap 64 (sext ,(hook-int-bits ret) ,v))
                           `(ldb (byte ,(hook-int-bits ret) 0) ,v))))))
          ((eq (first place) :f)
           `(setf (aref (ppu-fpr cpu) ,*hle-res-fpr*) (f64-bits ,val)))
          (t (error "DEFHLE-MATCH: unsupported return place ~S" place)))))

(defmacro defhle-match (name &rest rest)
  "declare a PS3 PPU function NAME found by its :pattern or :patterns (ISA.PPC DEFINSN syntax)
   and run its body under the :ppc64-elf calling convention"
  (multiple-value-bind (plist body) (hook-split rest)
    (hook-check-proto name plist)
    (let* ((pats (or (getf plist :patterns)
                     (and (getf plist :pattern) (list (getf plist :pattern)))))
           (via (hook-check-via name plist *ps3-vias* :match))
           (install (hook-check-install name plist *ps3-installs* :thunk))
           (args (getf plist :args))
           (ret (getf plist :ret))
           (places (hook-layout :ppc64-elf args))
           (ret-place (hook-ret-place :ppc64-elf ret))
           (wsym (ps3-match-wrapper-sym name)))
      (unless pats (error "DEFHLE-MATCH ~A: missing :pattern or :patterns" name))
      (unless (eq via :match) (error "DEFHLE-MATCH ~A: :via must be :match, got ~S" name via))
      `(progn
         (eval-when (:compile-toplevel :load-toplevel :execute)
           (hook-declare ,name '(:abi :ppc64-elf :ret ,ret :args ,args
                                 :effects ,(or (getf plist :effects) :any) :via ,via :install ,install
                                 ,@(and (getf plist :inline) (list :inline (getf plist :inline)))
                                 ,@(hook-clobbers-given plist)))
           (let ((k (length *ps3-match-fns*)))
             (push (list ,name ',args ,ret ',body ',wsym) *ps3-match-fns*)
             ,@(mapcar (lambda (p) `(push (list ,name ',p k) *ps3-match-sigs*)) pats)))
         (defun ,wsym (cpu)
           (declare (type ppu cpu))
           (hle-return cpu)
           (let ,(loop for a in args for pl in places
                       collect `(,(first a) ,(ps3-match-arg-form (second a) pl)))
             (declare (ignorable ,@(mapcar #'first args)))
             ,(ps3-match-ret-form ret ret-place `(block hle ,@body)))
           0)
         ',name))))

;;; ---- matched-site table (Data-Oriented, fixed capacity) ------------------------------------

(defconstant +hle-match-max+ 256 "maximum active/recorded matched PPU sites")
(defconstant +hle-match-trap-base+ #x2000000
  "opcode-1 trap index base for matched sites (bit 25 set, disjoint from NID indices)")

(declaim (type u32 *hle-match-count* *hle-match-check-orig*)
         (type u64 *hle-match-calls* *hle-match-rejected* *hle-match-check-addr*)
         (type (simple-array u32 (256)) *hle-match-addr* *hle-match-end* *hle-match-pat*
               *hle-match-fn* *hle-match-orig*)
         (type (simple-array u8 (256)) *hle-match-active*))

(defparameter *hle-match-count* 0)
(defparameter *hle-match-addr* (make-array 256 :element-type 'u32 :initial-element 0))
(defparameter *hle-match-end* (make-array 256 :element-type 'u32 :initial-element 0))
(defparameter *hle-match-pat* (make-array 256 :element-type 'u32 :initial-element 0))
(defparameter *hle-match-fn* (make-array 256 :element-type 'u32 :initial-element 0))
(defparameter *hle-match-orig* (make-array 256 :element-type 'u32 :initial-element 0))
(defparameter *hle-match-active* (make-array 256 :element-type 'u8 :initial-element 0))

;; Diagnostic counters and transient verification state (excluded from save states in dispatch.lisp)
(defparameter *hle-match-calls* 0)
(defparameter *hle-match-rejected* 0)
(defparameter *hle-match-check-addr* #xFFFFFFFFFFFFFFFF)
(defparameter *hle-match-check-orig* 0)

;; Reader used by both PS3-SIGMATCH-SCAN and HLE-MATCH-VERIFY: during pre-use verification,
;; the entry word (which holds our trap) is substituted with its saved original word while
;; every subsequent instruction word is read live from guest memory.
(defmacro ps3-match-read (a)
  (let ((v (gensym "A")))
    `(let ((,v ,a))
       (if (= ,v *hle-match-check-addr*)
           *hle-match-check-orig*
           (mem-read 32 (wrap 32 ,v))))))

(defun hle-match-reset ()
  "Forget all matched PPU sites (new process)."
  (setq *hle-match-count* 0
        *hle-match-calls* 0
        *hle-match-rejected* 0
        *hle-match-check-addr* #xFFFFFFFFFFFFFFFF
        *hle-match-check-orig* 0)
  (dotimes (i +hle-match-max+)
    (setf (aref *hle-match-addr* i) 0
          (aref *hle-match-end* i) 0
          (aref *hle-match-pat* i) 0
          (aref *hle-match-fn* i) 0
          (aref *hle-match-orig* i) 0
          (aref *hle-match-active* i) 0))
  nil)

(defun hle-match-unmap (base size)
  "Deactivate any matched sites inside [BASE, BASE + SIZE) (e.g. PRX unload), restoring their entry word."
  (declare (type u32 base size))
  (dotimes (i *hle-match-count*)
    (when (= (aref *hle-match-active* i) 1)
      (let ((addr (aref *hle-match-addr* i)))
        (when (and (>= addr base) (< (- addr base) size))
          (when (= (mem-read 32 addr) (hle-trap-word (+ +hle-match-trap-base+ i)))
            (mem-write 32 addr (aref *hle-match-orig* i))
            (os-code-gone addr 4))
          (setf (aref *hle-match-active* i) 0)))))
  nil)

(defun hle-match-alloc-slot ()
  "Reuse an inactive slot or append a new one -> slot index, or +HLE-MATCH-MAX+ when full."
  (dotimes (i *hle-match-count*)
    (when (= (aref *hle-match-active* i) 0)
      (return-from hle-match-alloc-slot i)))
  (if (< *hle-match-count* +hle-match-max+)
      (let ((slot *hle-match-count*))
        (setq *hle-match-count* (+ slot 1))
        slot)
      +hle-match-max+))

;;; ---- statically-linked PPU routines ---------------------------------------------------------
;;;; Canonical Cell PPU byte loops (r3..r5 arguments, CTR loop, blr return).
;;;; Each pattern uses register captures (%name) for scratch registers so any
;;;; register allocation matches while mismatched registers are rejected, and
;;;; '_' for cmpli/cmpi's L bit so both 32-bit and 64-bit compares match.
;;;; SPR 288 = CTR (9, two 5-bit halves swapped in mtspr's spr:10 field).

(defhle-match "ppu_bzero" :ret :void :args ((dst :addr) (n :u64))
  :effects ((:writes dst n))
  :inline (:fill dst n 0)
  :pattern ((cmpli bf 0 l _ ra 4 ui 0)
            (bclr bo 12 bi 2 bh 0 lk 0)
            (mtspr rs 4 spr 288)
            (addi rt %ptr ra 3 si -1)
            (addi rt %zero ra 0 si 0)
            (stbu rs %zero ra %ptr d 1)
            (bc bo 16 bi 0 bd -1 aa 0 lk 0)
            (bclr bo 20 bi 0 bh 0 lk 0))
  (guest-fill dst (wrap 32 n) 0))

(defhle-match "ppu_memset" :ret :addr :args ((dst :addr) (c :u8) (n :u64))
  :effects ((:writes dst n))
  :inline (:fill dst n c)
  :pattern ((cmpli bf 0 l _ ra 5 ui 0)
            (bclr bo 12 bi 2 bh 0 lk 0)
            (mtspr rs 5 spr 288)
            (addi rt %ptr ra 3 si -1)
            (stbu rs 4 ra %ptr d 1)
            (bc bo 16 bi 0 bd -1 aa 0 lk 0)
            (bclr bo 20 bi 0 bh 0 lk 0))
  (guest-fill dst (wrap 32 n) c)
  dst)

(defhle-match "ppu_memcpy" :ret :addr :args ((dst :addr) (src :addr) (n :u64))
  :effects ((:writes dst n) (:reads src n))
  :inline (:move dst src n)
  :pattern ((cmpli bf 0 l _ ra 5 ui 0)
            (bclr bo 12 bi 2 bh 0 lk 0)
            (mtspr rs 5 spr 288)
            (addi rt %dst ra 3 si -1)
            (addi rt %src ra 4 si -1)
            (lbzu rt %tmp ra %src d 1)
            (stbu rs %tmp ra %dst d 1)
            (bc bo 16 bi 0 bd -2 aa 0 lk 0)
            (bclr bo 20 bi 0 bh 0 lk 0))
  (guest-copy dst src (wrap 32 n))
  dst)

(defhle-match "ppu_strlen" :ret :u64 :args ((s :addr))
  :effects :none
  :pattern ((addi rt %cur ra 3 si -1)
            (lbzu rt %ch ra %cur d 1)
            (cmpi bf 0 l _ ra %ch si 0)
            (bc bo 4 bi 2 bd -2 aa 0 lk 0)
            (subf rt 3 ra 3 rb %cur oe 0 rc 0)
            (bclr bo 20 bi 0 bh 0 lk 0))
  (guest-strnlen s #xFFFFFFFF))

;;; ---- matcher and dispatch generation (called from dispatch.lisp) ----------------------------

(defmacro define-ps3-match-dispatch ()
  "compile one matcher over every DEFHLE-MATCH pattern and generate HLE-MATCH-SCAN / -VERIFY / -CALL"
  (let* ((sigs (reverse *ps3-match-sigs*))
         (fns (reverse *ps3-match-fns*))
         (npats (length sigs)))
    `(progn
       (core::defsigmatch-isa ps3-sigmatch ps3-match-read ppu 256 :decoder ppu-decode
         ,@(mapcar #'second sigs))

       (declaim (type (simple-array u32 (,npats)) +ps3-match-pat-fn+))
       (defparameter +ps3-match-pat-fn+
         (make-array ,npats :element-type 'u32 :initial-contents ',(mapcar #'third sigs)))

       (defun hle-match-verify (slot)
         "re-check matched site SLOT against its pattern before use -> 1 if intact, 0 if modified"
         (declare (type u32 slot))
         (let ((addr (aref *hle-match-addr* slot))
               (end (aref *hle-match-end* slot))
               (pat (aref *hle-match-pat* slot)))
           (setq *hle-match-check-addr* addr
                 *hle-match-check-orig* (aref *hle-match-orig* slot))
           (let ((ok (ps3-sigmatch-check pat addr end)))
             (setq *hle-match-check-addr* #xFFFFFFFFFFFFFFFF
                   *hle-match-check-orig* 0)
             ok)))

       (defun hle-match-scan (base bytes)
         "scan the executable code range [BASE, BASE + BYTES) with PS3-SIGMATCH-SCAN and patch
          each matched entry with an opcode-1 trap -> count of newly hooked sites"
         (declare (type u32 base bytes))
         (when (< bytes 4) (return-from hle-match-scan 0))
         (let* ((mis (logand base 3))
                (skip (if (= mis 0) 0 (- 4 mis))))
           (when (>= skip bytes) (return-from hle-match-scan 0))
           (let* ((start (wrap 32 (+ base skip)))
                  (len (logand (- bytes skip) #xFFFFFFFC))
                  (end (wrap 32 (+ start len)))
                  (installed 0))
             (declare (type u32 start len end installed))
             (when (< len 4) (return-from hle-match-scan 0))
             (setq *hle-match-check-addr* #xFFFFFFFFFFFFFFFF
                   *hle-match-check-orig* 0)
             (let ((hits (ps3-sigmatch-scan start len 0)))
               (dotimes (i hits installed)
                 (let* ((pat (aref *ps3-sigmatch-hit-pat* i))
                        (addr (wrap 32 (aref *ps3-sigmatch-hit-addr* i)))
                        (word0 (mem-read 32 addr)))
                   (when (< (hle-trap-index word0) 0)
                     (let ((slot (hle-match-alloc-slot)))
                       (when (< slot +hle-match-max+)
                         (setf (aref *hle-match-addr* slot) addr
                               (aref *hle-match-end* slot) end
                               (aref *hle-match-pat* slot) pat
                               (aref *hle-match-fn* slot) (aref +ps3-match-pat-fn+ pat)
                               (aref *hle-match-orig* slot) word0
                               (aref *hle-match-active* slot) 1)
                         (mem-write 32 addr (hle-trap-word (+ +hle-match-trap-base+ slot)))
                         (os-code-gone addr 4)
                         (setq installed (+ installed 1)))))))))))

       (defun hle-match-call (cpu slot)
         "dispatch matched site SLOT after verifying its code is still intact -> 0 ok, 2 bad slot"
         (declare (type ppu cpu) (type u32 slot))
         (when (or (>= slot *hle-match-count*)
                   (= (aref *hle-match-active* slot) 0)
                   (/= (wrap 32 (ppu-pc cpu)) (aref *hle-match-addr* slot)))
           (return-from hle-match-call 2))
         (when (= (hle-match-verify slot) 0)
           (let ((addr (aref *hle-match-addr* slot)))
             (setf (aref *hle-match-active* slot) 0)
             (mem-write 32 addr (aref *hle-match-orig* slot))
             (os-code-gone addr 4)
             (setq *hle-match-rejected* (wrap 64 (+ *hle-match-rejected* 1)))
             (setf (ppu-npc cpu) (ppu-pc cpu))
             (return-from hle-match-call 0)))
         (setq *hle-match-calls* (wrap 64 (+ *hle-match-calls* 1)))
         (case (aref *hle-match-fn* slot)
           ,@(loop for f in fns for idx from 0
                   collect `(,idx (,(fifth f) cpu)))
           (otherwise 2)))

       (defun hle-match-write-name (slot)
         "write the name of matched site SLOT to the host log"
         (declare (type u32 slot))
         (if (< slot *hle-match-count*)
             (case (aref *hle-match-fn* slot)
               ,@(loop for f in fns for idx from 0
                       collect `(,idx (host-write-string ,(format nil "match::~A" (first f)))))
               (otherwise (host-write-string "match::?") (host-write-udec slot)))
             (progn (host-write-string "match::?") (host-write-udec slot)))
         nil))))
