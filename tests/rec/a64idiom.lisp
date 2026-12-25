;;;; a64idiom.lisp - bit-exact AArch64 interpreter verification of declarative emitidiom.lisp.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Emits guarded AArch64 NEON JIT copy & fill fast-path blocks via REC-JIT-EMIT-IDIOM-FASTPATH
;;;; (src/rec/emitidiom.lisp) and executes the emitted A64 machine words
;;;; through isa.a64's interpreter (isa.a64:a64-run) across:
;;;;   - Copy & fill lengths 16..257 (every boundary around 16/32/64/128/257)
;;;;   - Source & destination alignments 0..15
;;;;   - Pre-increment (*jid-pre-dst*=1, *jid-pre-src*=1) and post-increment modes
;;;;   - Mid-loop budget exhaustion (verifying exact k, guest GPRs, tmp byte, pc=loop-pc, chain credit)
;;;;   - Every guard fallback path: budget < 16, cnt < 16, forward overlap < 32, out-of-RAM limit!

(in-package :rec)

(defconstant +a64id-code+  #x10000)
(defconstant +a64id-ctx+   #x20000)
(defconstant +a64id-chain+ #x28000)
(defconstant +a64id-sp+    #x40000)
(defconstant +a64id-mem+   #x50000)
(defconstant +a64id-ret+   #x90000)
(defconstant +a64id-span+  2048)

(defun a64id-w8 (addr v)  (with-isa (isa.a64::a64) (set-mem 8  addr (ldb (byte 8 0) v))))
(defun a64id-r8 (addr)    (with-isa (isa.a64::a64) (mem 8  addr)))
(defun a64id-w32 (addr v) (with-isa (isa.a64::a64) (set-mem 32 addr (ldb (byte 32 0) v))))
(defun a64id-r32 (addr)   (with-isa (isa.a64::a64) (mem 32 addr)))
(defun a64id-w64 (addr v) (with-isa (isa.a64::a64) (set-mem 64 addr (ldb (byte 64 0) v))))
(defun a64id-r64 (addr)   (with-isa (isa.a64::a64) (mem 64 addr)))

(defun a64id-emit-block (op insns pre-dst pre-src ram-lim)
  "Emit prologue + REC-JIT-EMIT-IDIOM-FASTPATH + fallback sentinel into *rec-code*.
   Returns (values entry-off fallback-off end-off)."
  (setq *rec-chain* 1 *rec-aot* 0 *rec-gpr-bytes* 8 *rec-gpr-stride* 8
        *rec-gpr-base* 0 *rec-pc-at* 512 *rec-npc-at* 520 *rec-pc-bytes* 8
        *rec-idiom-ram-limit* ram-lim
        *jid-op* op *jid-dst* 0 *jid-src* 1 *jid-val* 1 *jid-cnt* 2 *jid-tmp* 3
        *jid-has-tmp* (if (= op +jid-copy+) 1 0)
        *jid-has-val* (if (= op +jid-fill+) 1 0)
        *jid-pre-dst* pre-dst *jid-pre-src* pre-src *jid-flags-written* 0
        *jid-insns* insns *jid-loop-pc* #x1000 *jid-exit-pc* #x1030)
  (dotimes (g *rec-gprs-held*) (setf (aref *rec-alias* g) +no-reg+))
  (let ((entry (rec-emit-prologue))
        (ok (rec-jit-emit-idiom-fastpath))
        (fb-off *rec-pos*))
    (unless ok (error "rec-jit-emit-idiom-fastpath returned NIL on A64"))
    ;; Verify every emitted word decodes cleanly on isa.a64!
    (let ((insns-list (core::isa-insn-list 'isa.a64::a64)))
      (declare (ignore insns-list))
      (loop for p from 0 below *rec-pos* by 4
            do (let ((w (logior (aref *rec-code* p)
                                (ash (aref *rec-code* (+ p 1)) 8)
                                (ash (aref *rec-code* (+ p 2)) 16)
                                (ash (aref *rec-code* (+ p 3)) 24))))
                 (when (< (isa.a64::a64-decode w) 0)
                   (error "a64idiom: illegal A64 word #x~8,'0X at offset ~D" w p)))))
    (values entry fb-off *rec-pos*)))

(defun a64id-run (entry fb-off end-off dst src cnt budget &key (pre-dst 0) (pre-src 0) (is-copy t) (expect-fb nil))
  "Execute emitted A64 idiom fast-path on isa.a64 and verify bit-exact state/memory/chain/fallback."
  (let ((a64 (isa.a64:make-a64))
        (ref (make-array +a64id-span+ :element-type '(unsigned-byte 8)))
        (insns *jid-insns*)
        (fb-pc (+ +a64id-code+ fb-off)))
    ;; Load code
    (dotimes (i end-off)
      (a64id-w8 (+ +a64id-code+ i) (aref *rec-code* i)))
    ;; Seed guest RAM
    (dotimes (i +a64id-span+)
      (let ((b (logand (+ (* i 37) (ldb (byte 8 0) cnt) #x33) #xFF)))
        (a64id-w8 (+ +a64id-mem+ i) b)
        (setf (aref ref i) b)))
    ;; Seed guest context GPRs + PC/NPC
    (a64id-w64 (+ +a64id-ctx+ 0) dst)
    (a64id-w64 (+ +a64id-ctx+ 8) src)
    (a64id-w64 (+ +a64id-ctx+ 16) cnt)
    (a64id-w64 (+ +a64id-ctx+ 24) #xCAFE)
    (a64id-w64 (+ +a64id-ctx+ 512) #x1000)
    (a64id-w64 (+ +a64id-ctx+ 520) #x1000)
    ;; Seed chain record: total=100, left=budget, last_cell=#x1234, native=50
    (a64id-w32 (+ +a64id-chain+ 0) 100)
    (a64id-w32 (+ +a64id-chain+ 4) budget)
    (a64id-w64 (+ +a64id-chain+ 8) #x1234)
    (a64id-w32 (+ +a64id-chain+ 16) 50)
    ;; Run A64 CPU
    (setf (aref (isa.a64:a64-x a64) 0) +a64id-ctx+
          (aref (isa.a64:a64-x a64) 1) +a64id-mem+
          (aref (isa.a64:a64-x a64) 2) +a64id-chain+
          (aref (isa.a64:a64-x a64) 30) +a64id-ret+
          (aref (isa.a64:a64-x a64) 31) +a64id-sp+
          (isa.a64:a64-pc a64) (+ +a64id-code+ entry))
    (loop for step from 0 below 20000
          for pc = (isa.a64:a64-pc a64)
          until (or (= pc +a64id-ret+) (= pc fb-pc) (/= (isa.a64:a64-exc a64) 0))
          do (isa.a64:a64-step a64))
    (when (/= (isa.a64:a64-exc a64) 0)
      (error "a64idiom: A64 exception ~D at pc=~X" (isa.a64:a64-exc a64) (isa.a64:a64-pc a64)))
    (if expect-fb
        (progn
          (unless (= (isa.a64:a64-pc a64) fb-pc)
            (error "a64idiom: expected fallback pc=~X, got ~X" fb-pc (isa.a64:a64-pc a64)))
          ;; Verify guest memory untouched on fallback
          (dotimes (i +a64id-span+)
            (unless (= (a64id-r8 (+ +a64id-mem+ i)) (aref ref i))
              (error "a64idiom: memory modified on fallback at off ~D" i))))
        (let* ((k (min cnt (floor budget insns)))
               (ran (* k insns))
               (dst-eff (+ dst pre-dst))
               (src-eff (+ src pre-src))
               (want-pc (if (= k cnt) #x1030 #x1000))
               (last-byte #xCAFE))
          (unless (= (isa.a64:a64-pc a64) +a64id-ret+)
            (error "a64idiom: expected return pc=~X, got ~X" +a64id-ret+ (isa.a64:a64-pc a64)))
          ;; Reference semantics
          (if is-copy
              (dotimes (i k)
                (let ((b (aref ref (+ src-eff i))))
                  (setf (aref ref (+ dst-eff i)) b
                        last-byte b)))
              (dotimes (i k)
                (setf (aref ref (+ dst-eff i)) (logand src #xFF))))
          ;; Check return value (epilogue adds chain->total=100 to W0=ran)
          (let ((got-ret (ldb (byte 32 0) (aref (isa.a64:a64-x a64) 0))))
            (unless (= got-ret (+ ran 100))
              (error "a64idiom: return mismatch got=~D want=~D (k=~D)" got-ret (+ ran 100) k)))
          ;; Check chain record
          (unless (and (= (a64id-r32 (+ +a64id-chain+ 4)) (- budget ran))
                       (= (a64id-r64 (+ +a64id-chain+ 8)) 0)
                       (= (a64id-r32 (+ +a64id-chain+ 16)) (+ 50 ran)))
            (error "a64idiom: chain record mismatch left=~D cell=~X native=~D"
                   (a64id-r32 (+ +a64id-chain+ 4)) (a64id-r64 (+ +a64id-chain+ 8))
                   (a64id-r32 (+ +a64id-chain+ 16))))
          ;; Check guest GPRs & PC/NPC
          (unless (and (= (a64id-r64 (+ +a64id-ctx+ 0)) (+ dst k))
                       (= (a64id-r64 (+ +a64id-ctx+ 8)) (if is-copy (+ src k) src))
                       (= (a64id-r64 (+ +a64id-ctx+ 16)) (- cnt k))
                       (= (a64id-r64 (+ +a64id-ctx+ 24)) last-byte)
                       (= (a64id-r64 (+ +a64id-ctx+ 512)) want-pc)
                       (= (a64id-r64 (+ +a64id-ctx+ 520)) want-pc))
            (error "a64idiom: guest state mismatch dst=~X src=~X cnt=~D tmp=~X pc=~X"
                   (a64id-r64 (+ +a64id-ctx+ 0)) (a64id-r64 (+ +a64id-ctx+ 8))
                   (a64id-r64 (+ +a64id-ctx+ 16)) (a64id-r64 (+ +a64id-ctx+ 24))
                   (a64id-r64 (+ +a64id-ctx+ 512))))
          ;; Check every byte of guest memory including canaries
          (dotimes (i +a64id-span+)
            (unless (= (a64id-r8 (+ +a64id-mem+ i)) (aref ref i))
              (error "a64idiom: mem mismatch at off ~D (copy=~A k=~D)" i is-copy k)))))))

(defun a64id-fnv64 (n)
  (let ((h #xCBF29CE484222325))
    (dotimes (i n h)
      (setq h (ldb (byte 64 0) (* (logxor h (aref *rec-code* i)) #x100000001B3))))))

(defun a64id-check-bytes ()
  "Verify exact AArch64 NEON emitted lengths and FNV-1a checksums across copy/fill/pre-inc."
  (dolist (c `((,+jid-copy+ 1 0 0 304 #x9F1A8614A0E56E81)
               (,+jid-copy+ 4 0 0 312 #x0230449A76694418)
               (,+jid-copy+ 6 0 0 324 #x34F6565A931A2FE6)
               (,+jid-copy+ 4 1 1 320 #x82F35E59EBF7380D)
               (,+jid-fill+ 1 0 0 248 #x43E2011C24E10B88)
               (,+jid-fill+ 4 0 0 256 #x5A06F7873458F20D)
               (,+jid-fill+ 5 1 0 272 #x3BE5A8CD35544B1C)))
    (destructuring-bind (op insns pre-d pre-s want-len want-fnv) c
      (setq *rec-pos* 0 *rec-exit* 64 *rec-chain* 1 *rec-aot* 0
            *rec-gpr-bytes* 8 *rec-gpr-stride* 8 *rec-gpr-base* 0
            *rec-pc-at* 512 *rec-npc-at* 520 *rec-pc-bytes* 8
            *rec-idiom-ram-limit* #x10000000
            *jid-op* op *jid-dst* 0 *jid-src* 1 *jid-val* 1 *jid-cnt* 2 *jid-tmp* 3
            *jid-has-tmp* (if (= op +jid-copy+) 1 0) *jid-has-val* (if (= op +jid-fill+) 1 0)
            *jid-pre-dst* pre-d *jid-pre-src* pre-s *jid-flags-written* 0
            *jid-insns* insns *jid-loop-pc* #x1000 *jid-exit-pc* #x1030)
      (dotimes (g *rec-gprs-held*) (setf (aref *rec-alias* g) +no-reg+))
      (unless (rec-jit-emit-idiom-fastpath)
        (error "a64idiom: expected T for op=~D insns=~D" op insns))
      (let ((got-fnv (a64id-fnv64 *rec-pos*)))
        (unless (and (= *rec-pos* want-len) (= got-fnv want-fnv))
          (error "a64idiom: byte mismatch op=~D insns=~D pre=(~D ~D) len=~D/~D fnv=#x~16,'0X/#x~16,'0X"
                 op insns pre-d pre-s *rec-pos* want-len got-fnv want-fnv)))))
  7)

(host-wmem-reserve 39)
(let ((cases (a64id-check-bytes)))
  ;; 1. Copy fast-path: lengths 16..257 x alignments + mid-loop budget + pre-inc + fallbacks
  (multiple-value-bind (e fb end) (a64id-emit-block +jid-copy+ 6 0 0 +a64id-span+)
    (dolist (len '(16 17 31 32 33 47 48 63 64 65 127 128 129 257))
      (dolist (al '(0 1 7 15))
        (a64id-run e fb end (+ #x300 al) (+ #x40 (logand (* al 3) 15)) len 10000 :is-copy t)
        (incf cases)))
    ;; Mid-loop budget exhaustion (k = floor(200/6) = 33 < 200)
    (a64id-run e fb end #x300 #x40 200 200 :is-copy t)
    (incf cases)
    ;; Backward overlap (dst < src): safe! (u64)(dst - src) wraps high >= 32
    (a64id-run e fb end #x100 #x105 96 10000 :is-copy t)
    (incf cases)
    ;; Guard fallbacks: budget < 16*6, cnt < 16, forward overlap d=0/1/16/31, out-of-RAM
    (a64id-run e fb end #x300 #x40 64 90 :is-copy t :expect-fb t)
    (a64id-run e fb end #x300 #x40 15 10000 :is-copy t :expect-fb t)
    (dolist (d '(0 1 16 31))
      (a64id-run e fb end (+ #x100 d) #x100 64 10000 :is-copy t :expect-fb t)
      (incf cases))
    ;; Forward overlap d=32: safe!
    (a64id-run e fb end #x120 #x100 64 10000 :is-copy t)
    (incf cases)
    ;; Out-of-RAM fallback
    (a64id-run e fb end (- +a64id-span+ 20) #x40 64 10000 :is-copy t :expect-fb t)
    (incf cases 3))

  ;; 2. Copy pre-increment mode (*jid-pre-dst*=1, *jid-pre-src*=1)
  (multiple-value-bind (e fb end) (a64id-emit-block +jid-copy+ 4 1 1 +a64id-span+)
    (a64id-run e fb end #x2FF #x3F 77 10000 :pre-dst 1 :pre-src 1 :is-copy t)
    (incf cases))

  ;; 3. Fill fast-path: lengths 16..257 x alignments + mid-loop budget + fallbacks
  (multiple-value-bind (e fb end) (a64id-emit-block +jid-fill+ 4 0 0 +a64id-span+)
    (dolist (len '(16 17 31 32 33 48 64 65 129 257))
      (dolist (al '(0 1 5 15))
        (a64id-run e fb end (+ #x200 al) (logand (+ #xA5 len al) #xFF) len 10000 :is-copy nil)
        (incf cases)))
    (a64id-run e fb end #x200 #x5C 180 120 :is-copy nil)
    (a64id-run e fb end #x200 #x5C 15 10000 :is-copy nil :expect-fb t)
    (a64id-run e fb end (- +a64id-span+ 10) #x5C 32 10000 :is-copy nil :expect-fb t)
    (incf cases 3))

  (format t "rec_a64_idiom: ~D cases bit-exact on isa.a64 PASS~%" cases))
