;;;; vec.lisp - CDC Cyber 200 / Model 205 64-bit memory-to-memory vector & control-vector instructions.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Every 64-bit vector instruction has format:  f:8 g:8 x:8 a:8 y:8 b:8 z:8 c:8
;;;;   R[a], R[b], R[z], R[c] hold 64-bit descriptors (len:16 | base_bit_addr:48);
;;;;   R[x] and R[y] hold signed 48-bit bit offsets for A and B (R0 = 0).
;;;;   g modifier flags:
;;;;     bit 0 (+vg-half+):      32-bit halfword elements (1) vs 64-bit fullword elements (0)
;;;;     bit 1 (+vg-mask+):      control-vector bit-masking via descriptor R[z]
;;;;     bit 2 (+vg-mask-zero+): store when control bit is 0 instead of 1
;;;;     bit 3 (+vg-bcast-a+):   source A is scalar register R[a]
;;;;     bit 4 (+vg-bcast-b+):   source B is scalar register R[b]
;;;;
;;;; Strict sequential element store order (0, 1, ..., len-1) is preserved for every vector op,
;;;; including control-vector masked writes and scatter ([C205HR]).

(in-package :isa.cy200)

(defun cy200-vec-ctrl-allow (cpu g ctrl-base idx)
  "Return 1 if element IDX should be stored under modifier byte G and control-vector base CTRL-BASE."
  (declare (type cy200 cpu) (type (unsigned-byte 8) g)
           (type (unsigned-byte 64) ctrl-base) (type (unsigned-byte 32) idx))
  (if (= (logand g +vg-mask+) 0)
      1
      (let* ((bit (cy200-read-bit cpu (wrap 48 (+ ctrl-base idx))))
             (want (if (/= (logand g +vg-mask-zero+) 0) 0 1)))
        (declare (type (unsigned-byte 8) bit want))
        (if (= (cy200-exc cpu) 0)
            (b2i (= bit want))
            0))))

(defun cy200-vec-read-elem (cpu half-p bit-addr)
  (declare (type cy200 cpu) (type (unsigned-byte 8) half-p) (type (unsigned-byte 64) bit-addr))
  (if (/= half-p 0)
      (wrap 64 (cy200-read-32 cpu bit-addr))
      (cy200-read-64 cpu bit-addr)))

(defun cy200-vec-write-elem (cpu half-p bit-addr val)
  (declare (type cy200 cpu) (type (unsigned-byte 8) half-p)
           (type (unsigned-byte 64) bit-addr val))
  (if (/= half-p 0)
      (cy200-write-32 cpu bit-addr (wrap 32 val))
      (cy200-write-64 cpu bit-addr val))
  nil)

(defun cy200-vec-alu-op (op half-p va vb)
  "Apply binary vector operation OP (0=add 1=sub 2=mul 3=fadd 4=fsub 5=fmul 6=and 7=or 8=xor 9=mov) to VA, VB."
  (declare (type (unsigned-byte 8) op half-p) (type (unsigned-byte 64) va vb))
  (if (/= half-p 0)
      (let ((a32 (wrap 32 va)) (b32 (wrap 32 vb)))
        (declare (type (unsigned-byte 32) a32 b32))
        (case op
          (0 (wrap 32 (+ a32 b32)))
          (1 (wrap 32 (- a32 b32)))
          (2 (wrap 32 (* (sext 32 a32) (sext 32 b32))))
          (3 (fadd :f32 :rne a32 b32))
          (4 (fsub :f32 :rne a32 b32))
          (5 (fmul :f32 :rne a32 b32))
          (6 (logand a32 b32))
          (7 (logior a32 b32))
          (8 (logxor a32 b32))
          (t a32)))
      (case op
        (0 (wrap 64 (+ va vb)))
        (1 (wrap 64 (- va vb)))
        (2 (wrap 64 (* (sext 64 va) (sext 64 vb))))
        (3 (fadd :f64 :rne va vb))
        (4 (fsub :f64 :rne va vb))
        (5 (fmul :f64 :rne va vb))
        (6 (logand va vb))
        (7 (logior va vb))
        (8 (logxor va vb))
        (t va))))

(defun cy200-vec-len-ok (cpu len)
  "Enforce CY200-VEC-MAX-LEN in system mode; raises +exc-vec-bound+ if LEN exceeds limit."
  (declare (type cy200 cpu) (type (unsigned-byte 32) len))
  (when (and (/= (cy200-sys-mode cpu) 0)
             (> (cy200-vec-max-len cpu) 0)
             (> len (cy200-vec-max-len cpu)))
    (setf (cy200-exc cpu) +exc-vec-bound+
          (cy200-faddr cpu) (the (unsigned-byte 64) len))
    (return-from cy200-vec-len-ok 0))
  1)

(defun cy200-vec-binop (cpu op g x a y b z c)
  "Execute memory-to-memory vector binary op OP in strict sequential element order 0..len-1."
  (declare (type cy200 cpu) (type (unsigned-byte 8) op g x a y b z c))
  (let* ((half-p (logand g +vg-half+))
         (bcast-a (logand g +vg-bcast-a+))
         (bcast-b (logand g +vg-bcast-b+))
         (stride (if (/= half-p 0) 32 64))
         (ra (aref (cy200-r cpu) a))
         (rb (aref (cy200-r cpu) b))
         (rz (aref (cy200-r cpu) z))
         (rc (aref (cy200-r cpu) c))
         (off-a (aref (cy200-r cpu) x))
         (off-b (aref (cy200-r cpu) y))
         (len (cy200-desc-len rc))
         (base-a (wrap 48 (+ (cy200-desc-base ra) off-a)))
         (base-b (wrap 48 (+ (cy200-desc-base rb) off-b)))
         (base-z (cy200-desc-base rz))
         (base-c (cy200-desc-base rc)))
    (declare (type (unsigned-byte 8) half-p bcast-a bcast-b)
             (type (unsigned-byte 32) stride len)
             (type (unsigned-byte 64) ra rb rz rc off-a off-b base-a base-b base-z base-c))
    (when (/= (cy200-vec-len-ok cpu len) 0)
      (dotimes (i len)
        (when (/= (cy200-exc cpu) 0) (return))
        (let ((allow (cy200-vec-ctrl-allow cpu g base-z i)))
          (declare (type (unsigned-byte 8) allow))
          (when (and (= (cy200-exc cpu) 0) (/= allow 0))
            (let* ((ea (if (/= bcast-a 0) ra
                           (cy200-vec-read-elem cpu half-p (wrap 48 (+ base-a (* i stride))))))
                   (eb (if (or (= op 9) (/= bcast-b 0)) rb
                           (cy200-vec-read-elem cpu half-p (wrap 48 (+ base-b (* i stride)))))))
              (when (= (cy200-exc cpu) 0)
                (let ((res (cy200-vec-alu-op op half-p ea eb)))
                  (cy200-vec-write-elem cpu half-p (wrap 48 (+ base-c (* i stride))) res)))))))))
  nil)

;;; ---- 64-bit Memory-to-Memory Vector Instructions (0x80..0x8E) -------------

(defc200-vec vadd #x80
  (:asm "vadd" g x a y b z c) (:doc "Memory-to-Memory Vector Integer Add (C[i] <- A[i] + B[i] under Z)")
  (cy200-vec-binop cpu 0 g x a y b z c))

(defc200-vec vsub #x81
  (:asm "vsub" g x a y b z c) (:doc "Memory-to-Memory Vector Integer Subtract (C[i] <- A[i] - B[i] under Z)")
  (cy200-vec-binop cpu 1 g x a y b z c))

(defc200-vec vmul #x82
  (:asm "vmul" g x a y b z c) (:doc "Memory-to-Memory Vector Integer Multiply (C[i] <- A[i] * B[i] under Z)")
  (cy200-vec-binop cpu 2 g x a y b z c))

(defc200-vec vfadd #x83
  (:asm "vfadd" g x a y b z c) (:doc "Memory-to-Memory Vector Floating-Point Add (C[i] <- A[i] + B[i] under Z)")
  (cy200-vec-binop cpu 3 g x a y b z c))

(defc200-vec vfsub #x84
  (:asm "vfsub" g x a y b z c) (:doc "Memory-to-Memory Vector Floating-Point Subtract (C[i] <- A[i] - B[i] under Z)")
  (cy200-vec-binop cpu 4 g x a y b z c))

(defc200-vec vfmul #x85
  (:asm "vfmul" g x a y b z c) (:doc "Memory-to-Memory Vector Floating-Point Multiply (C[i] <- A[i] * B[i] under Z)")
  (cy200-vec-binop cpu 5 g x a y b z c))

(defc200-vec vand #x86
  (:asm "vand" g x a y b z c) (:doc "Memory-to-Memory Vector Bitwise AND (C[i] <- A[i] & B[i] under Z)")
  (cy200-vec-binop cpu 6 g x a y b z c))

(defc200-vec vor #x87
  (:asm "vor" g x a y b z c) (:doc "Memory-to-Memory Vector Bitwise OR (C[i] <- A[i] | B[i] under Z)")
  (cy200-vec-binop cpu 7 g x a y b z c))

(defc200-vec vxor #x88
  (:asm "vxor" g x a y b z c) (:doc "Memory-to-Memory Vector Bitwise XOR (C[i] <- A[i] ^ B[i] under Z)")
  (cy200-vec-binop cpu 8 g x a y b z c))

(defc200-vec vmov #x89
  (:asm "vmov" g x a y b z c) (:doc "Memory-to-Memory Vector Copy / Masked Move / Scalar Broadcast")
  (cy200-vec-binop cpu 9 g x a y b z c))

(defc200-vec vcmp #x8A
  (:asm "vcmp" g x a y b z c) (:doc "Vector Compare -> Control Bit Vector C[i] (g[7:5]: 0=EQ 1=NE 2=LT 3=LE 4=GT 5=GE 6=FEQ 7=FLT)")
  (let* ((rel (bit-field g 5 3))
         (half-p (logand g +vg-half+))
         (bcast-a (logand g +vg-bcast-a+))
         (bcast-b (logand g +vg-bcast-b+))
         (stride (if (/= half-p 0) 32 64))
         (ra (reg r a))
         (rb (reg r b))
         (rc (reg r c))
         (len (cy200-desc-len rc))
         (base-a (wrap 48 (+ (cy200-desc-base ra) (reg r x))))
         (base-b (wrap 48 (+ (cy200-desc-base rb) (reg r y))))
         (base-c (cy200-desc-base rc)))
    (declare (type (unsigned-byte 8) rel half-p bcast-a bcast-b)
             (type (unsigned-byte 32) stride len)
             (type (unsigned-byte 64) ra rb rc base-a base-b base-c))
    (when (/= (cy200-vec-len-ok cpu len) 0)
      (dotimes (i len)
        (when (/= (cy200-exc cpu) 0) (return))
        (let* ((ea (if (/= bcast-a 0) ra
                       (cy200-vec-read-elem cpu half-p (wrap 48 (+ base-a (* i stride))))))
               (eb (if (/= bcast-b 0) rb
                       (cy200-vec-read-elem cpu half-p (wrap 48 (+ base-b (* i stride)))))))
          (when (= (cy200-exc cpu) 0)
            (let* ((sa (if (/= half-p 0) (sext 32 ea) (sext 64 ea)))
                   (sb (if (/= half-p 0) (sext 32 eb) (sext 64 eb)))
                   (bit (case rel
                          (0 (b2i (= sa sb)))
                          (1 (b2i (/= sa sb)))
                          (2 (b2i (< sa sb)))
                          (3 (b2i (<= sa sb)))
                          (4 (b2i (> sa sb)))
                          (5 (b2i (>= sa sb)))
                          (6 (if (/= half-p 0) (feq :f32 (wrap 32 ea) (wrap 32 eb)) (feq :f64 ea eb)))
                          (t (if (/= half-p 0) (flt :f32 (wrap 32 ea) (wrap 32 eb)) (flt :f64 ea eb))))))
              (declare (type (unsigned-byte 8) bit))
              (cy200-write-bit cpu (wrap 48 (+ base-c i)) bit))))))))

(defc200-vec vgath #x8B
  (:asm "vgath" g x a y b z c) (:doc "Vector Gather: C[i] <- A[index B[i]] under control vector Z")
  (let* ((half-p (logand g +vg-half+))
         (stride (if (/= half-p 0) 32 64))
         (ra (reg r a))
         (rb (reg r b))
         (rz (reg r z))
         (rc (reg r c))
         (len (cy200-desc-len rc))
         (base-a (wrap 48 (+ (cy200-desc-base ra) (reg r x))))
         (base-b (wrap 48 (+ (cy200-desc-base rb) (reg r y))))
         (base-z (cy200-desc-base rz))
         (base-c (cy200-desc-base rc)))
    (declare (type (unsigned-byte 8) half-p) (type (unsigned-byte 32) stride len)
             (type (unsigned-byte 64) ra rb rz rc base-a base-b base-z base-c))
    (when (/= (cy200-vec-len-ok cpu len) 0)
      (dotimes (i len)
        (when (/= (cy200-exc cpu) 0) (return))
        (let ((allow (cy200-vec-ctrl-allow cpu g base-z i)))
          (declare (type (unsigned-byte 8) allow))
          (when (and (= (cy200-exc cpu) 0) (/= allow 0))
            (let ((idx (cy200-vec-read-elem cpu half-p (wrap 48 (+ base-b (* i stride))))))
              (when (= (cy200-exc cpu) 0)
                (let ((val (cy200-vec-read-elem cpu half-p (wrap 48 (+ base-a (* (wrap 32 idx) stride))))))
                  (when (= (cy200-exc cpu) 0)
                    (cy200-vec-write-elem cpu half-p (wrap 48 (+ base-c (* i stride))) val)))))))))))

(defc200-vec vscat #x8C
  (:asm "vscat" g x a y b z c) (:doc "Vector Scatter: C[index B[i]] <- A[i] in strict sequential order under Z")
  (let* ((half-p (logand g +vg-half+))
         (stride (if (/= half-p 0) 32 64))
         (ra (reg r a))
         (rb (reg r b))
         (rz (reg r z))
         (rc (reg r c))
         (len (cy200-desc-len ra))
         (base-a (wrap 48 (+ (cy200-desc-base ra) (reg r x))))
         (base-b (wrap 48 (+ (cy200-desc-base rb) (reg r y))))
         (base-z (cy200-desc-base rz))
         (base-c (cy200-desc-base rc)))
    (declare (type (unsigned-byte 8) half-p) (type (unsigned-byte 32) stride len)
             (type (unsigned-byte 64) ra rb rz rc base-a base-b base-z base-c))
    (when (/= (cy200-vec-len-ok cpu len) 0)
      (dotimes (i len)
        (when (/= (cy200-exc cpu) 0) (return))
        (let ((allow (cy200-vec-ctrl-allow cpu g base-z i)))
          (declare (type (unsigned-byte 8) allow))
          (when (and (= (cy200-exc cpu) 0) (/= allow 0))
            (let* ((val (cy200-vec-read-elem cpu half-p (wrap 48 (+ base-a (* i stride)))))
                   (idx (if (= (cy200-exc cpu) 0)
                            (cy200-vec-read-elem cpu half-p (wrap 48 (+ base-b (* i stride))))
                            0)))
              (when (= (cy200-exc cpu) 0)
                (cy200-vec-write-elem cpu half-p (wrap 48 (+ base-c (* (wrap 32 idx) stride))) val)))))))))

(defc200-vec vcomp #x8D
  (:asm "vcomp" g x a y b z c) (:doc "Vector Compress: pack A[i] where Z[i] active contiguously into C; count -> R[y]")
  (let* ((half-p (logand g +vg-half+))
         (stride (if (/= half-p 0) 32 64))
         (ra (reg r a))
         (rz (reg r z))
         (rc (reg r c))
         (len (cy200-desc-len ra))
         (base-a (wrap 48 (+ (cy200-desc-base ra) (reg r x))))
         (base-z (cy200-desc-base rz))
         (base-c (cy200-desc-base rc))
         (out 0))
    (declare (type (unsigned-byte 8) half-p) (type (unsigned-byte 32) stride len out)
             (type (unsigned-byte 64) ra rz rc base-a base-z base-c))
    (when (/= (cy200-vec-len-ok cpu len) 0)
      (dotimes (i len)
        (when (/= (cy200-exc cpu) 0) (return))
        (let* ((bit (cy200-read-bit cpu (wrap 48 (+ base-z i))))
               (want (if (/= (logand g +vg-mask-zero+) 0) 0 1)))
          (declare (type (unsigned-byte 8) bit want))
          (when (and (= (cy200-exc cpu) 0) (= bit want))
            (let ((val (cy200-vec-read-elem cpu half-p (wrap 48 (+ base-a (* i stride))))))
              (when (= (cy200-exc cpu) 0)
                (cy200-vec-write-elem cpu half-p (wrap 48 (+ base-c (* out stride))) val)
                (setq out (+ out 1)))))))
      (when (and (= (cy200-exc cpu) 0) (/= y 0))
        (set-reg r y out)))))

(defc200-vec vsum #x8E
  (:asm "vsum" g x a y b z c) (:doc "Vector Sum Reduction: sum A[i] (optionally masked by Z) into scalar register R[c]")
  (let* ((half-p (logand g +vg-half+))
         (stride (if (/= half-p 0) 32 64))
         (ra (reg r a))
         (rz (reg r z))
         (len (cy200-desc-len ra))
         (base-a (wrap 48 (+ (cy200-desc-base ra) (reg r x))))
         (base-z (cy200-desc-base rz))
         (acc 0))
    (declare (type (unsigned-byte 8) half-p) (type (unsigned-byte 32) stride len)
             (type (unsigned-byte 64) ra rz base-a base-z acc))
    (when (/= (cy200-vec-len-ok cpu len) 0)
      (dotimes (i len)
        (when (/= (cy200-exc cpu) 0) (return))
        (let ((allow (cy200-vec-ctrl-allow cpu g base-z i)))
          (declare (type (unsigned-byte 8) allow))
          (when (and (= (cy200-exc cpu) 0) (/= allow 0))
            (let ((val (cy200-vec-read-elem cpu half-p (wrap 48 (+ base-a (* i stride))))))
              (when (= (cy200-exc cpu) 0)
                (setq acc (wrap 64 (+ acc (if (/= half-p 0) (sext 32 val) val)))))))))
      (when (= (cy200-exc cpu) 0)
        (set-reg r c acc)))))
