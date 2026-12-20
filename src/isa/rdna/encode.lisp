;;;; encode.lisp - RDNA's encoder: an instruction of the opcode table and its fields -> its dwords.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The decoder's tables read the other way (defrdna.lisp): an instruction's
;;;; family (gen/fmt-<table>.lisp, by tools/gcngen --xml) with
;;;; its opcode (gen/<table>.lisp, by tools/gcngen) fixed is its encoding
;;;; string; the fields given fill the rest.
;;;;
;;;;   (rdna-encode 'v_add_nc_u32 :vdst 5 :vsrc1 2 :src0 (rdna-vgpr-operand 1))   ; -> #x4A0A0501 1
;;;;   (rdna-encode-vop3 'v_add_nc_u32 :vdst 5 :src0 257 :src1 258)                ; its VOP3 form
;;;;
;;;; -> the instruction's dwords as one integer (the first in bits 31-0, as
;;;; RDNA-FIELD reads them) and their count. A field the family does not
;;;; have, a value that does not fit its field, or a fixed field given, is an
;;;; error naming the instruction, the field and the value. A field not
;;;; given is 0, but a VOP3 source not given, which is the inline constant 0
;;;; (LLVM's choice for an operand the opcode does not read). RDNA-ENCODE-VOP3 writes a VOP1, VOP2 or VOPC opcode's VOP3
;;;; form (the family's offset, DEFRDNAVOP3; a compare's mask in VDST, an
;;;; SGPR's number) or a VOP3-only opcode as itself. tests/isa/rdna/encode.lisp
;;;; (rdna_encode) checks every encoding it writes against llvm-mc's
;;;; disassembler; rdna_sem_gpu's and isel_sm53rdna_gpu's kernels run them.
;;;;
;;;; The operand codes of a 9-bit source (state.lisp's +SRC-...+, [RDNA2ISA]
;;;; 13.3: SGPRs 0-105, the inline integers 0-64 and -1 to -16, a literal,
;;;; VGPRs from 256): RDNA-VGPR-OPERAND, RDNA-INLINE-OPERAND.

(in-package :isa.rdna)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun rdna-encoding-fields (encoding width)
    "ENCODING (a family's string with its opcode fixed) -> its fixed bits' value and its fields ((name lsb
     width) ...)"
    (multiple-value-bind (mask match fields) (parse-encoding encoding width)
      (declare (ignore mask))
      (values match fields)))

  (defun rdna-fill (what match fields width values)
    "MATCH with VALUES (:field value ...) put in FIELDS -> the dwords and their count; WHAT names the
     instruction in an error"
    (let ((word match))
      (loop for (k v) on values by #'cddr
            do (let ((f (find (string k) fields :key (lambda (x) (string (first x))) :test #'string-equal)))
                 (unless f
                   (error "RDNA ~A has no field ~A (given ~A): its fields are ~{~(~A~)~^ ~}" what k v
                          (mapcar #'first fields)))
                 (unless (and (integerp v) (<= 0 v (1- (ash 1 (third f)))))
                   (error "RDNA ~A: ~A ~A does not fit its ~D bits" what k v (third f)))
                 (setq word (dpb v (byte (third f) (second f)) word))))
      (values word (floor width 32))))

  (defun rdna-encode (name &rest values)
    "instruction NAME with VALUES (:field value ...) -> its dwords and their count (header)"
    (let* ((e (or (assoc name (rdna-encodings) :test #'string-equal)
                  (error "no RDNA instruction ~A in the opcode table (gen/<table>.lisp)" name)))
           (f (rdna-format (second e))))
      (multiple-value-bind (match fields) (rdna-encoding-fields (rdna-encoding (first e)) (second f))
        (rdna-fill name match fields (second f) values))))

  (defun rdna-encode-vop3 (name &rest values)
    "instruction NAME's VOP3 (VOP3A, or VOP3B for a vop3b opcode or when :sdst is given) form with VALUES ->
     its dwords and their count: a VOP1, VOP2 or VOPC opcode at its family's offset (DEFRDNAVOP3), a VOP3A or
     VOP3B opcode as it is (header)"
    (let* ((e (or (assoc name (rdna-encodings) :test #'string-equal)
                  (error "no RDNA instruction ~A in the opcode table (gen/<table>.lisp)" name)))
           (fmt (second e))
           (op (cond ((member fmt '(vop3a vop3b) :test #'string-equal) (third e))
                     ((assoc fmt (rdna-vop3-forms) :test #'string-equal)
                      (+ (third e) (second (assoc fmt (rdna-vop3-forms) :test #'string-equal))))
                     (t (error "RDNA ~A is ~(~A~): it has no VOP3 form" name fmt))))
           (v3 (rdna-format (if (or (string-equal fmt 'vop3b) (getf values :sdst)) 'vop3b 'vop3a))))
      (multiple-value-bind (match fields) (rdna-encoding-fields (third v3) 64)
        (when (getf values :op) (error "RDNA ~A: OP ~A given, it is the opcode's (~D)" name (getf values :op) op))
        ;; a source not given is the inline constant 0, as LLVM's assembler writes an operand the opcode does
        ;; not read: an SGPR there (0, s0) would count against the constant bus
        (rdna-fill name match fields 64
                   (append (list :op op) values
                           (loop for k in '(:src0 :src1 :src2)
                                 unless (getf values k) append (list k +src-zero+)))))))

  (defun rdna-vgpr-operand (n)
    "VGPR N as a 9-bit source"
    (unless (<= 0 n 255) (error "VGPR ~A is not one of v0-v255" n))
    (+ +src-vgpr0+ n))

  (defun rdna-inline-operand (x)
    "the inline constant of the 32-bit integer X (0-64, or -1 to -16 as FFFFFFFFh to FFFFFFF0h), or nil"
    (cond ((<= 0 x 64) (+ +src-zero+ x))
          ((<= #xFFFFFFF0 x #xFFFFFFFF) (+ 192 (- #x100000000 x)))
          (t nil)))

  (defun rdna-gfx-sym (sym)
    "resolve an RDNA 2 opcode symbol to its active-model ISA.RDNA symbol (GFX9 wave64 / RDNA 3/4 renames)"
    (cond
      ((< (rdna-gfx) 10)
       (case sym
         (s_and_b32          's_and_b64)
         (s_or_b32           's_or_b64)
         (s_xor_b32          's_xor_b64)
         (s_not_b32          's_not_b64)
         (s_andn2_b32        's_andn2_b64)
         (s_and_saveexec_b32 's_and_saveexec_b64)
         (v_add_nc_u32       'v_add_u32)
         (v_sub_nc_u32       'v_sub_u32)
         (v_add_co_ci_u32    'v_addc_co_u32)
         (v_sub_co_ci_u32    'v_subb_co_u32)
         (t sym)))
      ((and (>= (rdna-gfx) 12)
            (case sym
              (v_min_f32 'v_min_num_f32) (v_max_f32 'v_max_num_f32)
              (v_min_f64 'v_min_num_f64) (v_max_f64 'v_max_num_f64)
              (t nil))))
      ((>= (rdna-gfx) 11)
       (case sym
         (s_andn2_b32         's_and_not1_b32)
         (v_ffbh_u32          'v_clz_i32_u32)
         (v_cvt_pkrtz_f16_f32 'v_cvt_pk_rtz_f16_f32)
         (s_load_dwordx4      's_load_b128)
         (s_load_dwordx8      's_load_b256)
         (global_load_dword   'global_load_b32)
         (global_load_dwordx4 'global_load_b128)
         (global_store_dword  'global_store_b32)
         (global_atomic_add   'global_atomic_add_u32)
         (global_atomic_and   'global_atomic_and_b32)
         (global_atomic_or    'global_atomic_or_b32)
         (t sym)))
      (t sym))))
