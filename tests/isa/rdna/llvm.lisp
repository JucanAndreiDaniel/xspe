;;;; llvm.lisp - every instruction of a model's RDNA table as words for llvm-mc's disassembler (tests/isa/rdna/llvm.cmake).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One line for each try: the instruction's name, then its words as bytes
;;;; for `llvm-mc --disassemble`, the fields zero but those that make an
;;;; instruction LLVM takes: VGPR sources (256 up), a literal dword after
;;;; it, and the second try where LLVM refuses the first (a VOP3 with two
;;;; sources and a third; DS's GWS forms with GDS; an image with one
;;;; channel; BVH with R128 and UNRM; VOPD's X half the same, where it can
;;;; be, or V_DUAL_FMAC_F32). An instruction passes when one of its tries
;;;; disassembles to its name (llvm.cmake).

(in-package :isa.rdna)

(defun put (fmt field value word)
  (let ((s (rdna-field-spec fmt field)))
    (dpb value (byte (third s) (second s)) word)))

(defun try (name w &optional (bits 64))
  (format t "~(~A~)" name)
  (let ((dwords (if (> bits 64)
                    (list (ldb (byte 32 0) w) (ldb (byte 32 32) w) (ldb (byte 32 64) w))
                    (list (ldb (byte 32 0) w) (ldb (byte 32 32) w) #x3F800000))))
    (dolist (d dwords)
      (dotimes (k 4) (format t " 0x~2,'0X" (ldb (byte 8 (* 8 k)) d)))))
  (terpri))

(dolist (e (rdna-encodings))
  (destructuring-bind (name fmt op) e
    (let* ((f (rdna-format fmt))
           (bits (second f))
           (w (nth-value 1 (parse-encoding (rdna-encoding name) bits))))
      (cond ((member fmt '(vop1 vop2 vopc) :test #'string=)
             (try name (put fmt 'src0 256 w) bits))
            ((member fmt '(vop3a vop3b vop3p) :test #'string=)
             (let ((w (put fmt 'src1 257 (put fmt 'src0 256 w))))
               (when (string= fmt 'vop3b) (setq w (put fmt 'sdst +src-vcc-lo+ w)))
               (when (string= fmt 'vop3p) (setq w (put fmt 'opsel-hi 3 (put fmt 'opsel-hi2 1 w))))
               (try name (put fmt 'src2 258 w) bits)
               (try name w bits)))
            ((string= fmt 'ds) (try name w bits) (try name (put fmt 'gds 1 w) bits))
            ((string= fmt 'vds) (try name w bits))
            ((string= fmt 'mimg)
             (try name (put fmt 'dmask 15 w) bits)
             (try name (put fmt 'dmask 1 w) bits)
             (if (assoc 'r128 (rdna-format-fields 'mimg) :test #'string=)
                 (try name (put fmt 'unrm 1 (put fmt 'r128 1 (put fmt 'dmask 15 w))) bits)
                 (try name (put fmt 'unrm 1 (put fmt 'dmask 15 w)) bits)))
            ((member fmt '(vimage vsample) :test #'string=)
             (try name (put fmt 'dmask 15 w) bits)
             (try name (put fmt 'dmask 1 w) bits)
             (try name (put fmt 'r128 1 (put fmt 'dmask 15 w)) bits))
            ;; SADDR off: GFX9 flat requires 0, global/scratch use 127 (+src-saddr-off+); gfx10 uses 125, gfx11/12 124
            ((string= fmt 'flat)
             (if (< (rdna-gfx) 10)
                 (try name w bits)
                 (try name (put fmt 'saddr +src-null+ w) bits)))
            ((member fmt '(global scratch vflat vglobal vscratch) :test #'string=)
             (try name (put fmt 'saddr +src-saddr-off+ w) bits))
            ((string= fmt 'smem)
             (if (< (rdna-gfx) 10)
                 (progn (try name (put fmt 'imm 1 w) bits) (try name w bits))
                 (try name w bits)))
            ((string= fmt 'mubuf)
             (try name w bits)
             (when (< (rdna-gfx) 10)
               (try name (put fmt 'lds 1 w) bits)))
            ((string= fmt 'vbuffer)
             (try name (put fmt 'soffset +src-null+ w) bits)
             (try name (put fmt 'format 1 (put fmt 'soffset +src-null+ w)) bits))
            ;; gfx11/12's VOPD: both halves this instruction where OPX has it, VGPR sources in four banks
            ((string= fmt 'vopd)
             (let ((w (put fmt 'srcy0 257 (put fmt 'srcx0 256 (put fmt 'vsrcx1 2 (put fmt 'vsrcy1 3 w))))))
               (when (< op 14) (setq w (put fmt 'opx op w)))
               (try name w bits)))
            ((string= fmt 'mtbuf)
             (if (assoc 'dfmt (rdna-format-fields 'mtbuf) :test #'string=)
                 (try name (put fmt 'nfmt 7 (put fmt 'dfmt 4 w)) bits)
                 (try name (put fmt 'format 1 w) bits)))
            ((member fmt '(exp vexport) :test #'string=) (try name (put fmt 'en 15 w) bits))
            (t (try name w bits))))))
