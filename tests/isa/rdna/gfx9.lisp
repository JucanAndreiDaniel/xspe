;;;; gfx9.lisp - GCN 5.1 / Vega (gfx90c, family 142) constants, KMD, PM4, ELF, and wave64 executor test (rdna_gfx9).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.rdna)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun g9enc (name &rest fields)
    (multiple-value-bind (w n) (apply #'rdna-encode name fields)
      (loop for i below n collect (ldb (byte 32 (* 32 i)) w))))
  (defun g9enc3 (name &rest fields)
    (multiple-value-bind (w n) (apply #'rdna-encode-vop3 name fields)
      (loop for i below n collect (ldb (byte 32 (* 32 i)) w)))))

(defparameter *g9-wrong* 0)

(defun g9-check (label got want)
  (unless (= got want)
    (format t "WRONG ~A: got #x~X want #x~X~%" label got want)
    (incf *g9-wrong*)))

(defun g9-load (dwords)
  (loop for w in dwords for i from 0 do (rdna-exec-prog-put i w))
  (rdna-exec-set-nprog (length dwords)))

;;; ---- 1. Compile-time GFX9 constants --------------------------------------------------------------

(format t "gfx9: rdna-gfx=~D wave=~D saddr-off=~D rsrc1-base=~8,'0X dispatch=~8,'0X gcr-gl0=~8,'0X gcr-icache=~8,'0X gcr-gl2=~8,'0X gcr-all=~8,'0X~%"
        (rdna-gfx) (rdna-wave-size) +src-saddr-off+ +rdna-rsrc1-base+ +rdna-dispatch-init+
        +gcr-gl0-gl1-inv+ +gcr-icache-inv+ +gcr-gl2-wb-inv+ +gcr-all-inv+)

;;; ---- 2. KMD family 142 selection & GFX9 PM4 packets ----------------------------------------------

(setq *amdgpu-ref-mode* :amdgpu
      *amdgpu-ref-trace* nil
      *amdgpu-ref-nodes* '((152 #x7550) (142 #x15E7)))

(let ((g (make-amdgpu)) (ib (make-rdna-ib)))
  (let ((ok (amdgpu-open g)))
    (format t "kmd open (152+142): ok=~D fd=~D~%" ok (amdgpu-fd g))
    (g9-check "kmd open" ok 1)
    (when (= ok 1)
      (amdgpu-query-info g)
      (amdgpu-ctx-create g)
      (amdgpu-syncobj-create g)
      (format t "kmd info: dev=~4,'0X family=~D CUs=~D GC=~D.~D wave=~D~%"
              (amdgpu-device-id g) (amdgpu-family g) (amdgpu-cu-count g)
              (amdgpu-gc-major g) (amdgpu-gc-minor g) (amdgpu-wave-size g))
      (g9-check "kmd dev" (amdgpu-device-id g) #x15E7)
      (g9-check "kmd family" (amdgpu-family g) 142)
      (g9-check "kmd gc-major" (amdgpu-gc-major g) 9)
      (g9-check "kmd gc-minor" (amdgpu-gc-minor g) 3)
      (g9-check "kmd wave" (amdgpu-wave-size g) 64)
      (let* ((vm-rwx (logior (amdgpu-const "AMDGPU_VM_PAGE_READABLE")
                             (amdgpu-const "AMDGPU_VM_PAGE_WRITEABLE")
                             (amdgpu-const "AMDGPU_VM_PAGE_EXECUTABLE")))
             (ib-bo (amdgpu-bo-alloc g 4096 (amdgpu-const "AMDGPU_GEM_DOMAIN_GTT")
                                     (amdgpu-const "AMDGPU_GEM_CREATE_CPU_ACCESS_REQUIRED") vm-rwx)))
        (rdna-ib-reset ib (aref (amdgpu-bo-map g) ib-bo))
        ;; 1D wave64: 4 VGPRs (vgran=0), 16 SGPRs (sgran=1) -> RSRC1 = 00AC0040
        (rdna-ib-dispatch-w64 ib #x10010000 #x10020000 4 16 4 64)
        ;; 1D wave64: 5 VGPRs (vgran=1), 16 SGPRs (sgran=1) -> RSRC1 = 00AC0041
        (rdna-ib-dispatch-w64 ib #x10010000 #x10020000 5 16 2 64)
        ;; 2D wave64 with FLOAT_MODE=0xF0 -> RSRC1=00AF0041, RSRC2=00000184 + 6-dword ACQUIRE_MEM
        (rdna-ib-dispatch-w64-2d ib #x10010000 #x10020000 5 16 3 2 64 #xF0 +gcr-gl0-gl1-inv+)
        ;; L2 WB+INV acquire + EOP timestamp
        (rdna-ib-acquire-mem ib +gcr-gl2-wb-inv+)
        (rdna-ib-release-ts ib #x10030000)
        (rdna-ib-pad ib (amdgpu-ib-size-align g))
        (format t "pm4 ib (~D dwords):~{ ~8,'0X~}~%" (rdna-ib-pos ib)
                (loop for k below (rdna-ib-pos ib)
                      collect (host-amdgpu-map-read32 (aref (amdgpu-bo-map g) ib-bo) (* 4 k)))))
      (amdgpu-close g))))

(setq *amdgpu-ref-nodes* '((149 #x13C0)))
(let ((g (make-amdgpu)))
  (let ((ok (amdgpu-open g)))
    (format t "kmd open (149 only): ok=~D~%" ok)
    (g9-check "kmd refuse 149" ok 0))
  (amdgpu-close g))

;;; ---- 3. GFX9 HSA ELF code object ---------------------------------------------------------------

(let ((co (rdna-code-object (append (g9enc 's_endpgm)) :processor "gfx90c" :vgprs 8 :sgprs 16)))
  (flet ((rd (off n) (loop for i below n sum (ash (nth (+ off i) co) (* 8 i)))))
    (let* ((shoff (rd 40 8))
           (rodata-off (rd (+ shoff (* 64 5) 24) 8))
           (flags (rd 48 4))
           (rsrc1 (rd (+ rodata-off 48) 4))
           (rsrc2 (rd (+ rodata-off 52) 4))
           (props (rd (+ rodata-off 56) 2)))
      (format t "elf gfx90c: ~D bytes flags=~3,'0X rsrc1=~8,'0X rsrc2=~8,'0X props=~4,'0X~%"
              (length co) flags rsrc1 rsrc2 props)
      (g9-check "elf flags" flags #x232)
      (g9-check "elf rsrc1" rsrc1 #x00AC0041)
      (g9-check "elf rsrc2" rsrc2 #x00000084)
      (g9-check "elf props" props #x0008))))

(let ((co (rdna-code-object (append (g9enc 's_endpgm)) :processor "gfx902" :vgprs 8 :sgprs 16)))
  (flet ((rd (off n) (loop for i below n sum (ash (nth (+ off i) co) (* 8 i)))))
    (let* ((shoff (rd 40 8))
           (rodata-off (rd (+ shoff (* 64 5) 24) 8))
           (flags (rd 48 4))
           (rsrc1 (rd (+ rodata-off 48) 4))
           (rsrc2 (rd (+ rodata-off 52) 4))
           (props (rd (+ rodata-off 56) 2)))
      (format t "elf gfx902: ~D bytes flags=~3,'0X rsrc1=~8,'0X rsrc2=~8,'0X props=~4,'0X~%"
              (length co) flags rsrc1 rsrc2 props)
      (g9-check "elf gfx902 flags" flags #x22D)
      (g9-check "elf gfx902 rsrc1" rsrc1 #x00AC0041)
      (g9-check "elf gfx902 rsrc2" rsrc2 #x00000084)
      (g9-check "elf gfx902 props" props #x0008))))

;;; ---- 4. Wave64 compute kernel on rdnaexec (64 lanes: SMEM imm=1, v_add_u32, v_add3_u32, fma) ----

(let ((wave (make-rdna))
      (ka-va #x100000000) (in-va #x200000000) (out-va #x300000000)
      (code (append
             (g9enc 's_load_dwordx4 :sdata 4 :sbase 0 :offset 0 :imm 1)
             (g9enc 's_lshl_b32 :sdst 10 :ssrc0 2 :ssrc1 (rdna-inline-operand 6))
             (g9enc 'v_add_u32 :vdst 1 :src0 10 :vsrc1 0)
             (g9enc 'v_lshlrev_b32 :vdst 2 :src0 (rdna-inline-operand 2) :vsrc1 1)
             (g9enc 's_waitcnt :simm16 0)
             (g9enc 'global_load_dword :vdst 3 :addr 2 :saddr 4 :offset 0)
             (g9enc 's_waitcnt :simm16 0)
             (g9enc3 'v_mul_lo_u32 :vdst 4 :src0 (rdna-vgpr-operand 3) :src1 (rdna-inline-operand 3))
             (g9enc3 'v_add3_u32 :vdst 4 :src0 (rdna-vgpr-operand 4) :src1 (rdna-inline-operand 5)
                     :src2 (rdna-inline-operand 2))
             (g9enc3 'v_cvt_f32_u32 :vdst 5 :src0 (rdna-vgpr-operand 3))
             (g9enc 'v_mov_b32 :vdst 6 :src0 +src-literal+) (list #x40200000)
             (g9enc 'v_mov_b32 :vdst 7 :src0 +src-literal+) (list #x3F800000)
             (g9enc3 'v_fma_f32 :vdst 5 :src0 (rdna-vgpr-operand 5) :src1 (rdna-vgpr-operand 6)
                     :src2 (rdna-vgpr-operand 7))
             (g9enc 'global_store_dword :addr 2 :data 4 :saddr 6 :offset 0)
             (g9enc 'global_store_dword :addr 2 :data 5 :saddr 6 :offset 256)
             (g9enc 's_waitcnt :simm16 0)
             (g9enc 's_endpgm))))
  (rdna-exec-reset-mem)
  (rdna-exec-map-va ka-va 64)
  (rdna-exec-map-va in-va 256)
  (rdna-exec-map-va out-va 512)
  (rdna-exec-mem-write64 ka-va in-va)
  (rdna-exec-mem-write64 (+ ka-va 8) out-va)
  (dotimes (i 64) (rdna-exec-mem-write32 (+ in-va (* i 4)) (+ (* i 5) 1)))
  (g9-load code)
  (g9-check "w64 kernel status" (rdna-exec-dispatch-w64 wave 0 64 ka-va) +rdna-exec-ended+)
  (g9-check "w64 kernel faults" *rdna-exec-faults* 0)
  (dotimes (i 64)
    (let* ((x (+ (* i 5) 1))
           (want-i (wrap 32 (+ (* x 3) 7)))
           (want-f (ffma :f32 :rne (int-to-f :f32 :rne x) #x40200000 #x3F800000)))
      (g9-check (format nil "w64 int[~D]" i) (rdna-exec-mem-read32 (+ out-va (* i 4))) want-i)
      (g9-check (format nil "w64 flt[~D]" i) (rdna-exec-mem-read32 (+ out-va (* (+ i 64) 4))) want-f)))
  (format t "w64 compute kernel (64 lanes): ok~%"))

;;; ---- 5. Wave64 EXEC-mask branch across all 64 lanes (bits 32..63 exercised) ----------------------

(let ((wave (make-rdna))
      (code (append
             (g9enc 'v_mov_b32 :vdst 1 :src0 (rdna-inline-operand 20))
             ;; vcc[63:0] = (40 > v0) -> lanes 0..39
             (g9enc 'v_cmp_gt_u32 :src0 (rdna-inline-operand 40) :vsrc1 0)
             (g9enc 's_and_saveexec_b64 :sdst 4 :ssrc0 +src-vcc-lo+)
             (g9enc 's_cbranch_execz :simm16 1)
             (g9enc 'v_mov_b32 :vdst 1 :src0 (rdna-inline-operand 10))
             (g9enc 's_mov_b64 :sdst +src-exec-lo+ :ssrc0 4)
             (g9enc 's_endpgm))))
  (g9-load code)
  (rdna-exec-init wave #xFFFFFFFFFFFFFFFF 1)
  (g9-check "w64 cf status" (rdna-exec-run wave) +rdna-exec-ended+)
  (dotimes (l 64)
    (g9-check (format nil "w64 cf v1[~D]" l) (rdna-vgpr-get32 wave 1 l) (if (< l 40) 10 20)))
  (format t "w64 exec-mask branch (64 lanes): ok~%"))

;;; ---- 6. 64-bit carry (VOP2 + VOP3B), f64 FMA, and GFX9 global atomics ----------------------------

(let ((wave (make-rdna))
      (buf-va #x400000000)
      (code (append
             (g9enc 'v_mov_b32 :vdst 1 :src0 (rdna-inline-operand #xFFFFFFFF))
             (g9enc 'v_mov_b32 :vdst 2 :src0 (rdna-inline-operand 1))
             (g9enc 'v_mov_b32 :vdst 3 :src0 (rdna-inline-operand 5))
             (g9enc 'v_mov_b32 :vdst 4 :src0 (rdna-inline-operand 2))
             ;; VOP2 carry chain
             (g9enc 'v_add_co_u32 :vdst 5 :src0 (rdna-vgpr-operand 1) :vsrc1 3)
             (g9enc 'v_addc_co_u32 :vdst 6 :src0 (rdna-vgpr-operand 2) :vsrc1 4)
             ;; VOP3B carry chain using s[8:9]
             (g9enc3 'v_add_co_u32 :vdst 11 :sdst 8 :src0 (rdna-vgpr-operand 1) :src1 (rdna-vgpr-operand 3))
             (g9enc3 'v_addc_co_u32 :vdst 12 :sdst 10 :src0 (rdna-vgpr-operand 2) :src1 (rdna-vgpr-operand 4)
                     :src2 8)
             ;; f64 FMA: (v0 + 3) * 2.0 + 0.5
             (g9enc 'v_add_u32 :vdst 7 :src0 (rdna-inline-operand 3) :vsrc1 0)
             (g9enc 'v_cvt_f64_i32 :vdst 8 :src0 (rdna-vgpr-operand 7))
             (g9enc3 'v_fma_f64 :vdst 14 :src0 (rdna-vgpr-operand 8) :src1 244 :src2 240)
             (g9enc 'v_cvt_i32_f64 :vdst 16 :src0 (rdna-vgpr-operand 14))
             ;; GFX9 global atomics: add (glc=1) and or (glc=0)
             (g9enc 'v_mov_b32 :vdst 17 :src0 (rdna-inline-operand 0))
             (g9enc 'v_mov_b32 :vdst 18 :src0 (rdna-inline-operand 10))
             (g9enc 'global_atomic_add :vdst 19 :addr 17 :data 18 :saddr 4 :offset 0 :glc 1)
             (g9enc 'v_lshlrev_b32 :vdst 20 :src0 (rdna-vgpr-operand 0) :vsrc1 21)
             (g9enc 'global_atomic_or :vdst 0 :addr 17 :data 20 :saddr 4 :offset 4 :glc 0)
             (g9enc 's_endpgm))))
  (rdna-exec-reset-mem)
  (rdna-exec-map-va buf-va 64)
  (rdna-exec-mem-write32 buf-va 100)
  (rdna-exec-mem-write32 (+ buf-va 4) 0)
  (g9-load code)
  (rdna-exec-init wave #xF 1)
  (rdna-sgpr-set64 wave 4 buf-va)
  (dotimes (l 4) (rdna-vgpr-set32 wave 21 l 1))
  (g9-check "carry/f64/atom status" (rdna-exec-run wave) +rdna-exec-ended+)
  (g9-check "vop2 add_co lo" (rdna-vgpr-get32 wave 5 0) 4)
  (g9-check "vop2 addc_co hi" (rdna-vgpr-get32 wave 6 0) 4)
  (g9-check "vop3b add_co lo" (rdna-vgpr-get32 wave 11 0) 4)
  (g9-check "vop3b addc_co hi" (rdna-vgpr-get32 wave 12 0) 4)
  (g9-check "f64 fma lane 0 (6.5d)" (rdna-vgpr-get64 wave 14 0) #x401A000000000000)
  (g9-check "f64 cvt lane 0" (rdna-vgpr-get32 wave 16 0) 6)
  (g9-check "f64 cvt lane 3" (rdna-vgpr-get32 wave 16 3) 12)
  (g9-check "atomic_add final" (rdna-exec-mem-read32 buf-va) 140)
  (g9-check "atomic_add old[0]" (rdna-vgpr-get32 wave 19 0) 100)
  (g9-check "atomic_add old[3]" (rdna-vgpr-get32 wave 19 3) 130)
  (g9-check "atomic_or final" (rdna-exec-mem-read32 (+ buf-va 4)) #xF)
  (format t "carry + f64 + global atomics: ok~%"))

(format t "~D wrong~%" *g9-wrong*)
(unless (= *g9-wrong* 0) (error "~D rdna_gfx9 checks failed" *g9-wrong*))
