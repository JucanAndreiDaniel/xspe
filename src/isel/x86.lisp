;;;; x86.lisp - the x86-64 host layer: x86 forms as tiles, for every guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A pair onto x86-64 (ppcx86.lisp) covers guest operations with these
;;;; tiles (tile.lisp), each built from one x86 form's semantics (or a
;;;; producer and a consumer of flags) by symbolic execution:
;;;;
;;;;   :op       the form's name; (:mem name) its memory variant (the r/m is
;;;;             [membase + addr], ADDR an extra operand: a load reads
;;;;             (x86-mem w addr), a store is the effect (x86-store w addr v));
;;;;             (:cc producer consumer) a flags pair: a form that only sets
;;;;             flags (CMP, TEST, BT) then SETcc (and MOVZX r32, r/m8) or
;;;;             CMOVcc, whose condition is read as the comparison of the
;;;;             producer's operands it equals
;;;;   :rkind    :i64 (a 64-bit GPR result; a 32-bit write zero extends) or
;;;;             :effect (a store)
;;;;   :params   the operands the body reads, :okinds their kinds (:i64 a
;;;;             GPR, (:imm w :sext/:zext) an immediate)
;;;;   :body     the result, an expression over the params in the core
;;;;             vocabulary; flags the guest does not read fall away
;;;;
;;;; Only forms the build CPU runs (src/isa/x86/hostcpu.lisp) and the cost
;;;; model prices (docs/cost.md) are tiles. Guest state the pair names
;;;; (registers (:reg r), slots (:slot s)) are leaves; values known when an
;;;; instruction is translated (static-p, tile.lisp) are immediates or
;;;; loaded constants. The unify hook reads an operand's view ((sext 32
;;;; imm), (wrap 5 imm)) as any constant that fits it. The other spellings
;;;; of a value the cover tries are the core's (tile.lisp's
;;;; VOCABULARY-ALTERNATIVES), true on any host.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)

  ;; the host's memory reads are N-bit values (UWIDTH)
  (pushnew 'x86-mem *sized-forms*)
  (pushnew 'x86-smem *sized-forms*)

  (defparameter *x86-flag-names* '("CF" "OF" "SF" "ZF" "PF" "AF" "MVAL"))

  (defun x86-flag-p (x)
    (and (symbolp x) (member (symbol-name x) *x86-flag-names* :test #'string=)))

  (defparameter *x86-implicit-gprs* '("RAX" "RCX" "RDX" "RBX" "RSI" "RDI")
    "the registers a form may read or write without naming them as operands")

  (defun x86-implicit-gpr-p (x)
    (and (symbolp x) (member (symbol-name x) *x86-implicit-gprs* :test #'string=)))

  (defun x86-operand-kind (o)
    "o = (name role class width access . options): :i64 for a GPR (an 8-, 16-
     or 32-bit one reads the low bits of its 64-bit register), :v128 for a
     128-bit XMM vector register, (:imm width :sext/:zext) for an immediate,
     nil for anything else"
    (destructuring-bind (name role class width access &rest opts) o
      (declare (ignore name access))
      (cond ((and (eq class 'isa.x86::gpr) (member width '(8 16 32 64)) (member role '(:reg :rm :vvvv :opreg))) :i64)
            ((and (eq class 'isa.x86::vec) (= width 128) (member role '(:reg :rm :vvvv))) :v128)
            ((and (eq class 'isa.x86::imm) (<= width 32))
             (list :imm width (if (member :sext opts) :sext :zext)))
            (t nil))))

  (defun x86-mem-operand-p (o)
    "can operand O be memory: an r/m that may be (:mem w), or memory only"
    (and (eq (second o) :rm)
         (or (eq (third o) 'isa.x86::mem) (getf (nthcdr 5 o) :mem))))

  (defun x86-mem-width (o) (or (getf (nthcdr 5 o) :mem) (fourth o)))

  ;; ---- guest memory as the host sees it ----------------------------------------
  ;; The unix resolute maps the guest's 4 GiB effective address space flat,
  ;; at membase (docs/rec.md): guest address a is host address membase +
  ;; (wrap 32 a), and the host is little-endian. (x86-mem w a) is the w-bit
  ;; little-endian value there, (x86-store w a v) writes one. A declared
  ;; secondary space (DEFMEM :space, e.g. A64's 39-bit wide space or the
  ;; SPU's 18-bit local store) uses (x86-smem w a space) and (x86-sstore w
  ;; a v space). An x86 form's memory operand is [base + a], the address a
  ;; in a register.

  (defvar *verify-space-read* nil "bound by VERIFY-PLANS for a per-state secondary space")
  (defvar *verify-space-write* nil "bound by VERIFY-PLANS for a per-state secondary space")

  (defun x86-mem (w a)
    "the W-bit little-endian value at guest address A (verification)"
    (let ((v 0))
      (dotimes (i (floor w 8) v)
        (setq v (logior v (ash (mem-read 8 (+ a i)) (* 8 i)))))))

  (defun x86-store (w a v)
    "write V's low W bits little-endian at guest address A (verification)"
    (dotimes (i (floor w 8) nil)
      (mem-write 8 (+ a i) (ldb (byte 8 (* 8 i)) v))))

  (defun x86-smem (w a space)
    "the W-bit little-endian value at address A in secondary SPACE (verification)"
    (cond ((eq space :wide)
           (let ((v 0))
             (dotimes (i (floor w 8) v)
               (setq v (logior v (ash (wmem-read 8 (ldb (byte 64 0) (+ a i)) :le) (* 8 i)))))))
          (*verify-space-read* (funcall *verify-space-read* w a space))
          (t (error "no reader for secondary memory space ~S" space))))

  (defun x86-sstore (w a v space)
    "write V's low W bits little-endian at address A in secondary SPACE (verification)"
    (cond ((eq space :wide)
           (dotimes (i (floor w 8) nil)
             (wmem-write 8 (ldb (byte 64 0) (+ a i)) (ldb (byte 8 (* 8 i)) v) :le)))
          (*verify-space-write* (funcall *verify-space-write* w a v space))
          (t (error "no writer for secondary memory space ~S" space))))

  (defun strip-operand-wraps (e ops)
    "drop (wrap w o) of an operand O where only its low w bits are used
     anyway (under a (wrap v ...), v <= w, through modular operations)"
    (labels ((walk (x m)
               (cond ((atom x) x)
                     ((and (eq (car x) 'wrap) (integerp (second x)) (symbolp (third x))
                           (member (third x) ops) m (<= m (second x)))
                      (third x))
                     ((and (eq (car x) 'wrap) (integerp (second x)))
                      (list 'wrap (second x) (walk (third x) (if m (min m (second x)) (second x)))))
                     ((member (car x) '(+ - * logand logior logxor lognot))
                      (cons (car x) (mapcar (lambda (y) (walk y m)) (cdr x))))
                     ((and (eq (car x) 'ash) (integerp (third x)) (>= (third x) 0))
                      (list 'ash (walk (second x) m) (third x)))
                     (t (cons (car x) (mapcar (lambda (y) (walk y nil)) (cdr x)))))))
      (walk e nil)))

  (defvar *x86-tiles* nil)

  (defun x86-weakly-ordered-p (f)
    "a non-temporal or direct store (MOVNTI, MOVDIRI, ...): the same value,
     but outside the ordering of ordinary stores, which the semantics do not
     model; never selected"
    (let ((n (symbol-name (isa.x86:x86f-name f))))
      (or (and (>= (length n) 5) (string= (subseq n 0 5) "MOVNT"))
          (and (>= (length n) 7) (string= (subseq n 0 7) "MOVDIRI")))))

  (defun x86-unaligned-memory-p (f)
    "may form F's 128-bit memory operand be at any address? A legacy SSE
     form faults (#GP) on one that is not 16-byte aligned, and so do the
     aligned and non-temporal moves in either encoding: only the unaligned
     moves and the other VEX forms take any address. The semantics do not
     model the fault, so such a form is no memory tile"
    (let ((m (string-downcase (isa.x86::x86-mnemonic f))))
      (or (member m '("movdqu" "movups" "movupd" "lddqu") :test #'string=)
          (and (char= (char m 0) #\v)
               (not (member m '("vmovdqa" "vmovaps" "vmovapd" "vmovntdq" "vmovntdqa" "vmovntps" "vmovntpd")
                            :test #'string=))))))

  (defun x86-tile-variant (f mem)
    "the tile of form F, its operand MEM (or nil) being memory: a load (MEM
     read: its value is (x86-mem w addr)) or a store (MEM the destination:
     the tile's result is the effect (x86-store w addr value)); the address
     is the extra operand ADDR"
    (let* ((ops (isa.x86:x86f-operands f))
           (outs (remove-if-not (lambda (o) (member (fifth o) '(:w :rw))) ops))
           (dest (car outs))
           (store (and mem (eq mem dest)))
           (dkind (and dest (x86-operand-kind dest)))
           (regs (remove mem ops)))
      (when (and (null (isa.x86:x86f-unread f)) (not (isa.x86:x86f-float f))
                 (isa.x86:x86f-body f) (= (length outs) 1) (not (x86-weakly-ordered-p f))
                 (or (null mem) (/= (x86-mem-width mem) 128) (x86-unaligned-memory-p f))
                 (if store
                     (member (fifth dest) '(:w :rw))
                     (or (and (eq dkind :i64) (member (fourth dest) '(32 64)))
                         (eq dkind :v128)))
                 (every #'x86-operand-kind regs)
                 (or mem (notany (lambda (o) (eq (third o) 'isa.x86::mem)) ops))
                 (isa.x86:x86-form-host-p f)
                 (isa.x86::x86-form-cost-units (isa.x86:x86f-name f)))
        (multiple-value-bind (w env)
            (symexec (isa.x86:x86f-body f)
                     (append
                      (mapcar (lambda (o)
                                (cons (first o)
                                      (if (and (eq o mem) (not store)) `(x86-mem ,(x86-mem-width o) addr) (first o))))
                              ops)
                      ;; the memory operand's address (LEA's EffectiveAddress, <name>-EA) is ADDR
                      (and mem (list (cons (isa.x86::x86-ea-name mem) 'addr)))))
          (let ((e (second (assoc (first dest) env))))
            ;; a destination the body leaves as it was is not a result (the
            ;; one-operand IMUL writes RDX:RAX, not its r/m), and a form that
            ;; writes a register it does not name would clobber it unseen
            (when (or (eq e (first dest)) (some (lambda (p) (x86-implicit-gpr-p (car p))) w))
              (setq e nil))
            ;; a narrower operand reads the low bits of its register; a
            ;; 32-bit result is zero-extended into the 64-bit register
            (when (and e (not (eq e :unknown)))
              (setq e (sublis (loop for o in regs
                                    when (and (eq (third o) 'isa.x86::gpr) (member (fourth o) '(8 16 32))
                                              (not (eq o dest)))
                                      collect (cons (first o) `(wrap ,(fourth o) ,(first o))))
                              e))
              (when (and (not store) (eq dkind :i64) (eql (fourth dest) 32))
                (setq e (sublis (list (cons (first dest) `(wrap 32 ,(first dest)))) e))
                (setq e `(wrap 32 ,e)))
              ;; a GPR holds its value modulo 2^64, a 128-bit XMM modulo 2^128
              (let ((*uwidth-leaf* (lambda (x)
                                     (let ((o (and (symbolp x) (find x ops :key #'first))))
                                       (cond ((and o (eq (third o) 'isa.x86::gpr)) 64)
                                             ((and o (eq (third o) 'isa.x86::vec)) (fourth o))
                                             (t nil))))))
                (setq e (cond (store
                               (let ((width (x86-mem-width mem)))
                                 `(x86-store ,width addr ,(simp `(wrap ,width ,e)))))
                              ((eq dkind :v128) (simp `(wrap 128 ,e)))
                              (t (simp `(wrap 64 ,e)))))
                (setq e (simp (strip-operand-wraps e (mapcar #'first ops))))))
            (when (and e (not (eq e :unknown)) (not (mentions-p e '(:unknown)))
                       (not (free-flags-p e))
                       ;; a store's old memory value must not matter
                       (not (and store (mentions-p e (list (first mem))))))
              (let ((params (remove-if-not (lambda (o) (mentions-p e (list (first o)))) regs)))
                (list :op (if mem (list :mem (isa.x86:x86f-name f)) (isa.x86:x86f-name f))
                      :rkind (if store :effect dkind)
                      :params (append (mapcar #'first params) (and mem '(addr)))
                      :okinds (append (mapcar #'x86-operand-kind params) (and mem '(:i64)))
                      :mem (and mem (first mem))
                      :body e))))))))

  (defun x86-smem-body (e)
    "E with (x86-mem w addr) -> (x86-smem w addr space) and (x86-store w addr v) -> (x86-sstore w addr v space)"
    (cond ((atom e) e)
          ((eq (car e) 'quote) e)
          ((eq (car e) 'x86-mem) (list 'x86-smem (second e) (x86-smem-body (third e)) 'space))
          ((eq (car e) 'x86-store)
           (list 'x86-sstore (second e) (x86-smem-body (third e)) (x86-smem-body (fourth e)) 'space))
          (t (cons (car e) (mapcar #'x86-smem-body (cdr e))))))

  (defun x86-smem-tile (mem-tile)
    "the secondary-space counterpart (:smem name) of a flat memory tile (:mem name)"
    (when (and mem-tile (mentions-p (getf mem-tile :body) '(x86-mem x86-store)))
      (list :op (list :smem (second (getf mem-tile :op)))
            :rkind (getf mem-tile :rkind)
            :params (append (getf mem-tile :params) '(space))
            :okinds (append (getf mem-tile :okinds) '(:space))
            :mem (getf mem-tile :mem)
            :body (x86-smem-body (getf mem-tile :body)))))

  (defun x86-tile (f)
    "the tiles of form F: with registers, with its flat memory operand, and
     with a declared secondary space memory operand"
    (let* ((m (find-if #'x86-mem-operand-p (isa.x86:x86f-operands f)))
           (mt (and m (x86-tile-variant f m))))
      (remove nil (list (x86-tile-variant f nil) mt (x86-smem-tile mt)))))

  (defun free-flags-p (e)
    (cond ((x86-flag-p e) t)
          ((consp e) (some #'free-flags-p e))
          (t nil)))

  ;; ---- flags as tile operands -------------------------------------------------
  ;; A form that only sets flags (CMP, TEST, BT: a producer) and one that
  ;; reads them (SETcc, CMOVcc: a consumer) make one tile: the producer's
  ;; flags put into the consumer's condition. The composed condition (say,
  ;; SF /= OF of a subtraction) is read as the comparison of the producer's
  ;; operands it equals (a signed a < b), found among a few canonical
  ;; comparisons by testing the two on edge and random values: the same
  ;; check the coverings get (verify-ppu), done once per pair. A SETcc tile
  ;; is (b2i condition), followed by MOVZX r32, r/m8 (SETcc keeps the upper
  ;; bits); a CMOVcc tile is (if condition src dest).

  (defun x86-only-flags-p (f)
    "does form F only set flags (no register or memory result)?"
    (and (null (isa.x86:x86f-unread f)) (isa.x86:x86f-body f) (not (isa.x86:x86f-float f))
         (notany (lambda (o) (member (fifth o) '(:w :rw))) (isa.x86:x86f-operands f))
         (= (length (isa.x86:x86f-operands f)) 2)
         (every (lambda (o) (let ((k (x86-operand-kind o))) (and k (not (eq k :v128)))))
                (isa.x86:x86f-operands f))
         (isa.x86:x86-form-host-p f)
         (isa.x86::x86-form-cost-units (isa.x86:x86f-name f))))

  (defun x86-flag-values (f)
    "-> alist flag symbol -> its expression over F's operand names"
    (let ((w (symexec (isa.x86:x86f-body f)
                      (mapcar (lambda (o) (cons (first o) (first o))) (isa.x86:x86f-operands f)))))
      (loop for (k . v) in w
            when (and (x86-flag-p k) (not (eq v :unknown))) collect (cons k v))))

  (defun x86-cc-condition (f)
    "the condition (over flag symbols) under which consumer F (SETcc r/m8,
     CMOVcc r64, r/m64) sets 1 or moves; nil for other forms"
    (let* ((ops (isa.x86:x86f-operands f)) (dest (first ops)))
      (when (and (null (isa.x86:x86f-unread f)) (isa.x86:x86f-body f) (isa.x86:x86-form-host-p f)
                 (isa.x86::x86-form-cost-units (isa.x86:x86f-name f)))
        (let ((m (isa.x86::x86-mnemonic f)))
          (when (or (and (= (length ops) 1) (eql (fourth dest) 8) (> (length m) 3) (string= (subseq m 0 3) "set"))
                    (and (= (length ops) 2) (eql (fourth dest) 64) (> (length m) 4) (string= (subseq m 0 4) "cmov")))
            (multiple-value-bind (w env)
                (symexec (isa.x86:x86f-body f) (mapcar (lambda (o) (cons (first o) (first o))) ops))
              (declare (ignore w))
              (let ((v (second (assoc (first dest) env))))
                (and (consp v) (eq (car v) 'if) (= (length v) 4) (second v)))))))))

  (defun x86-operand-value-range (o)
    "-> lo, hi of the values operand O's name stands for in a semantics body"
    (destructuring-bind (name role class width access &rest opts) o
      (declare (ignore name role access))
      (if (eq class 'isa.x86::imm)
          (if (member :sext opts)
              (values (- (ash 1 (1- width))) (1- (ash 1 (1- width))))
              (values 0 (1- (ash 1 width))))
          (values 0 (1- (ash 1 (min width 64)))))))

  (defun x86-cc-candidates (x y w)
    "canonical comparisons of operands X and Y read at width W"
    (let* ((a `(wrap ,w ,x)) (b `(wrap ,w ,y)) (sa `(sext ,w ,a)) (sb `(sext ,w ,b)) (ab `(logand ,a ,b)))
      (list `(< ,sa ,sb) `(<= ,sa ,sb) `(> ,sa ,sb) `(>= ,sa ,sb)
            `(< ,a ,b) `(<= ,a ,b) `(> ,a ,b) `(>= ,a ,b) `(= ,a ,b) `(/= ,a ,b)
            `(= ,ab 0) `(/= ,ab 0) `(< (sext ,w ,ab) 0) `(>= (sext ,w ,ab) 0)
            `(= (bit-at ,a (logand ,y ,(1- w))) 1) `(= (bit-at ,a (logand ,y ,(1- w))) 0))))

  (defun x86-cc-samples (o)
    "edge and random values for operand O"
    (multiple-value-bind (lo hi) (x86-operand-value-range o)
      (let ((w (fourth o)))
        (remove-if-not (lambda (v) (<= lo v hi))
                       (append (list 0 1 2 hi lo (ash hi -1) (1- (ash 1 (1- w))) (ash 1 (1- w)) (1+ (ash 1 (1- w)))
                                     (1- hi) (max lo -1))
                               (loop repeat 12 collect (+ lo (mod (rnd 64) (1+ (- hi lo))))))))))

  (defun x86-cc-canon (producer cond)
    "the canonical comparison of PRODUCER's operands that COND (over flag
     symbols) is once the producer's flags are put in, or nil"
    (let* ((ops (isa.x86:x86f-operands producer))
           (x (first (first ops))) (y (first (second ops)))
           (w (fourth (first ops)))
           (flags (x86-flag-values producer))
           (composed (sublis flags cond))
           (xs (x86-cc-samples (first ops))) (ys (x86-cc-samples (second ops)))
           (pairs nil))
      (when (and (not (free-flags-p composed)) (not (mentions-p composed '(:unknown))))
        (multiple-value-bind (lo hi) (x86-operand-value-range (second ops))
          (dolist (a xs)
            (dolist (b (cons a ys))
              (when (<= lo b hi) (push (cons a b) pairs)))))
        ;; the composed condition's value on each pair, once
        (let* ((fn (eval `(function (lambda (,x ,y) (if ,composed 1 0)))))
               (want (mapcar (lambda (p) (funcall fn (car p) (cdr p))) pairs)))
          (dolist (c (x86-cc-candidates x y w) nil)
            (let ((g (eval `(function (lambda (,x ,y) (if ,c 1 0))))))
              (when (loop for p in pairs for v in want
                          always (= v (funcall g (car p) (cdr p))))
                (return c))))))))

  (defun x86-cc-tiles ()
    "the producer/consumer tiles"
    (let ((producers (remove-if-not #'x86-only-flags-p (isa.x86:x86-form-list)))
          (consumers (loop for f in (isa.x86:x86-form-list)
                           for c = (x86-cc-condition f)
                           when c collect (cons f c)))
          (out nil))
      (dolist (p producers (nreverse out))
        (let* ((ops (isa.x86:x86f-operands p))
               (rename (list (cons (first (first ops)) 'pa) (cons (first (second ops)) 'pb))))
          (dolist (c consumers)
            (let ((canon (x86-cc-canon p (cdr c))))
              (when canon
                (let* ((cond (sublis rename canon))
                       (cops (isa.x86:x86f-operands (car c)))
                       (setcc (= (length cops) 1))
                       (*uwidth-leaf* (lambda (v) (and (member v '(pa pb src dest)) 64)))
                       (body (simp (if setcc `(b2i ,cond) `(wrap 64 (if ,cond src dest)))))
                       (pkinds (mapcar #'x86-operand-kind ops)))
                  ;; one tile per meaning (SETE and SETZ are one form twice)
                  (unless (find-if (lambda (tl) (and (eq (second (getf tl :op)) (isa.x86:x86f-name p))
                                                     (equal (getf tl :body) body)))
                                   out)
                  (push (list :op (list :cc (isa.x86:x86f-name p) (isa.x86:x86f-name (car c)))
                              :rkind :i64
                              :params (if setcc '(pa pb) '(pa pb src dest))
                              :okinds (if setcc pkinds (append pkinds '(:i64 :i64)))
                              :body body)
                        out))))))))))

  (defun x86-vector-form-p (f)
    (some (lambda (o) (eq (third o) 'isa.x86::vec)) (isa.x86:x86f-operands f)))

  (defvar *x86-scalar-tiles* nil)

  (defun x86-scalar-tiles ()
    "the tiles of the forms with no vector operand, and the pairs: all a
     guest with no 128-bit leaf can use, made without running a vector
     form's semantics"
    (or *x86-scalar-tiles*
        (setq *x86-scalar-tiles*
              (append (mapcan #'x86-tile (remove-if #'x86-vector-form-p (isa.x86:x86-form-list)))
                      (x86-cc-tiles) (x86-carry-tiles) (x86-flag-out-tiles)
                      (remove-if-not #'x86-out-emitted-p (x86-out-tiles))))))

  (defun x86-tiles ()
    (or *x86-tiles*
        (setq *x86-tiles* (append (x86-scalar-tiles)
                                  (mapcan #'x86-tile (remove-if-not #'x86-vector-form-p (isa.x86:x86-form-list)))))))

  ;; ---- tiles for the search only ---------------------------------------------------
  ;; Forms whose meaning the search and the prover can use. The recompiler
  ;; emits the carry pairs and a one-operand MUL's or IMUL's RDX or RAX
  ;; (src/rec/gen.lisp; X86-TILES holds those), not yet the other results
  ;; in an implicit register:
  ;;
  ;;  - (:out form result): one result of a form with several, or with a
  ;;    result in an implicit register: MUL's and IMUL's RDX (the high half
  ;;    of the product of RAX and the operand), MULX's high half (of RDX
  ;;    and the operand). An implicit register the form reads is an operand
  ;;    named after it;
  ;;  - (:cf producer consumer): a form that reads CF (ADC, SBB, RCL ...)
  ;;    after one that only sets flags (CMP, TEST, BT): the consumer's
  ;;    result with the producer's CF put in;
  ;;  - (:cfout producer consumer), (:ofout producer consumer): that
  ;;    consumer's own carry out or overflow, as a 0/1 value (then SETB or
  ;;    SETO, and MOVZX r32, r/m8).
  ;;
  ;; X86-SEARCH-TILES lists the (:out ...) ones it does not emit, X86-ALL-TILES is every
  ;; tile: the search (ppcx86s.lisp) and the provers use those, the plans
  ;; the recompiler emits (PPU-X86-SEARCH's tree cover) only X86-TILES. They
  ;; are :COVER-ONLY: the covers try them, the enumeration of SYNTH-COVER
  ;; does not (a pair of four operands would multiply its work for every
  ;; spec).

  (defun mentions-name-p (x name)
    "does X mention a symbol named NAME (any package)?"
    (cond ((symbolp x) (string= (symbol-name x) name))
          ((consp x) (and (not (eq (car x) 'quote)) (some (lambda (y) (mentions-name-p y name)) x)))
          (t nil)))

  (defun x86-cf-p (x) (and (symbolp x) (string= (symbol-name x) "CF")))
  (defun x86-of-p (x) (and (symbolp x) (string= (symbol-name x) "OF")))

  (defun search-shape (x)
    "X in the shape guest expressions have: nested sums flattened ((+ (+ a b)
     c) is (+ a b c), as a guest's add-extended writes it), and the high
     part of a wrapped value, (ash (wrap v y) k) with k < 0, as (wrap (+ v
     k) (ash y k)) (IMUL's RDX as a guest's high product): both exact"
    (cond ((atom x) x)
          ((eq (car x) 'quote) x)
          (t (let ((x (cons (car x) (mapcar #'search-shape (cdr x)))))
               (cond ((eq (car x) '+) (cons '+ (flatten-args '+ (cdr x))))
                     ((and (eq (car x) 'ash) (integerp (third x)) (< (third x) 0)
                           (consp (second x)) (eq (car (second x)) 'wrap) (integerp (second (second x)))
                           (> (+ (second (second x)) (third x)) 0))
                      `(wrap ,(+ (second (second x)) (third x)) (ash ,(third (second x)) ,(third x))))
                     (t x))))))

  (defun x86-register-form-p (f)
    "can form F make scalar GPR register-only tiles: read, not float, every
     operand a GPR or immediate, run by the build CPU, priced by the model?"
    (let ((ops (isa.x86:x86f-operands f)))
      (and (null (isa.x86:x86f-unread f)) (not (isa.x86:x86f-float f)) (isa.x86:x86f-body f)
           (not (x86-weakly-ordered-p f))
           (every (lambda (o) (let ((k (x86-operand-kind o))) (and k (not (eq k :v128))))) ops)
           (notany (lambda (o) (eq (third o) 'isa.x86::mem)) ops)
           (isa.x86:x86-form-host-p f)
           (isa.x86::x86-form-cost-units (isa.x86:x86f-name f)))))

  (defun x86-results (f)
    "-> ((name expr width) ...): what register form F writes that a tile can
     give, as expressions over its operands, implicit registers and flags in
     the shape tiles have: each explicit 32- or 64-bit GPR output (a 32-bit
     one zero-extended), each implicit 64-bit register, and CF and OF (width
     1) unless undefined. Nil for a form with an effect"
    (let ((ops (isa.x86:x86f-operands f)))
      (multiple-value-bind (w env)
          (symexec (isa.x86:x86f-body f) (mapcar (lambda (o) (cons (first o) (first o))) ops))
        (unless (some (lambda (p) (or (eq (car p) :unsupported) (and (consp (car p)) (eq (car (car p)) :effect)))) w)
          (let ((narrow (loop for o in ops
                              when (and (eq (third o) 'isa.x86::gpr) (member (fourth o) '(8 16 32))
                                        (not (member (fifth o) '(:w :rw))))
                                collect (cons (first o) `(wrap ,(fourth o) ,(first o)))))
                (*uwidth-leaf* (lambda (x)
                                 (and (symbolp x) (or (find x ops :key #'first) (x86-implicit-gpr-p x)) 64)))
                (out nil))
            (flet ((tidy (e width)
                     (simp (search-shape (strip-operand-wraps (simp (if (= width 1) e `(wrap 64 ,e)))
                                                              (mapcar #'first ops)))))
                   (usable (e) (and e (not (eq e :unknown)) (not (mentions-p e '(:unknown)))
                                    (not (mentions-name-p e "UNDEFINED")))))
              (dolist (o ops)
                (when (and (member (fifth o) '(:w :rw)) (eq (third o) 'isa.x86::gpr) (member (fourth o) '(32 64)))
                  (let ((e (second (assoc (first o) env))))
                    ;; an output the body leaves as it was is not written
                    (when (and (usable e) (not (eq e (first o))))
                      (let ((e (sublis narrow e)))
                        (when (eql (fourth o) 32)
                          (setq e `(wrap 32 ,(sublis (list (cons (first o) `(wrap 32 ,(first o)))) e))))
                        (push (list (first o) (tidy e 64) 64) out))))))
              (loop for (k . v) in w
                    do (cond ((and (x86-implicit-gpr-p k) (usable v))
                              (push (list k (tidy (sublis narrow v) 64) 64) out))
                             ((and (or (x86-cf-p k) (x86-of-p k)) (usable v))
                              (push (list k (tidy (sublis narrow v) 1) 1) out))))
              (nreverse out)))))))

  (defun x86-implicit-reads (e)
    "the implicit registers expression E reads, in a fixed order"
    (remove-if-not (lambda (r) (mentions-p e (list r)))
                   (remove-duplicates (let ((out nil))
                                        (labels ((walk (y) (cond ((x86-implicit-gpr-p y) (pushnew y out))
                                                                 ((consp y) (mapc #'walk y)))))
                                          (walk e))
                                        (sort out #'string< :key #'symbol-name)))))

  (defun x86-out-tiles ()
    "(:out form result) tiles: an implicit register's value, or one of
     several GPR results"
    (let ((out nil))
      (dolist (f (isa.x86:x86-form-list) (nreverse out))
        (when (x86-register-form-p f)
          (let* ((rs (remove-if-not (lambda (r) (= (third r) 64)) (x86-results f)))
                 (ops (isa.x86:x86f-operands f)))
            (dolist (r rs)
              (when (and (or (x86-implicit-gpr-p (first r)) (> (length rs) 1))
                         (not (free-flags-p (second r))))
                (let ((params (remove-if-not (lambda (o) (mentions-p (second r) (list (first o)))) ops))
                      (implicit (x86-implicit-reads (second r))))
                  (push (list :op (list :out (isa.x86:x86f-name f) (first r))
                              :rkind :i64 :cover-only t
                              :params (append (mapcar #'first params) implicit)
                              :okinds (append (mapcar #'x86-operand-kind params) (mapcar (constantly :i64) implicit))
                              :body (second r))
                        out)))))))))

  (defun x86-out-emitted-p (tile)
    "does the recompiler emit TILE, (:out form result): a one-operand MUL's
     or IMUL's (r/m64) high half (RDX) or low (RAX), its other operand RAX
     (src/rec/gen.lisp, emit.lisp's REC-MUL-HIGH)"
    (let ((op (getf tile :op)))
      (and (member (symbol-name (second op)) '("MUL.R/M64" "IMUL.R/M64") :test #'string=)
           (member (symbol-name (third op)) '("RDX" "RAX") :test #'string=)
           (= (count-if #'x86-implicit-gpr-p (getf tile :params)) 1))))

  (defun x86-carry-tiles ()
    "(:cf producer consumer), (:cfout producer consumer) and (:ofout
     producer consumer) tiles, one per meaning"
    (let ((producers nil) (consumers nil) (out nil))
      (dolist (p (remove-if-not #'x86-only-flags-p (isa.x86:x86-form-list)))
        (let ((cf (cdr (find-if #'x86-cf-p (x86-flag-values p) :key #'car))))
          (when (and cf (not (mentions-name-p cf "UNDEFINED")) (not (free-flags-p cf)))
            (push (cons p cf) producers))))
      (dolist (c (isa.x86:x86-form-list))
        (when (x86-register-form-p c)
          (let* ((rs (x86-results c))
                 (v (find-if (lambda (r) (and (= (third r) 64) (not (x86-implicit-gpr-p (first r))))) rs))
                 (cfo (find-if #'x86-cf-p rs :key #'first))
                 (ofo (find-if #'x86-of-p rs :key #'first)))
            (when (and v (= (count-if (lambda (r) (= (third r) 64)) rs) 1)
                       (mentions-name-p (second v) "CF")
                       (not (free-flags-p (subst 0 (find-if #'x86-cf-p (flatten-symbols (second v))) (second v))))
                       (null (x86-implicit-reads (second v))))
              (push (list c (second v) (and cfo (second cfo)) (and ofo (second ofo))) consumers)))))
      (dolist (p (reverse producers) (nreverse out))
        (let* ((pops (isa.x86:x86f-operands (car p)))
               (rename (list (cons (first (first pops)) 'pa) (cons (first (second pops)) 'pb)))
               (cfv (sublis rename (cdr p))))
          (dolist (c (reverse consumers))
            (destructuring-bind (cf ve co oo) c
              (let* ((cops (isa.x86:x86f-operands cf))
                     (put (lambda (e) (search-shape (simp (sublis (list (cons (find-if #'x86-cf-p (flatten-symbols e)) cfv)) e)))))
                     (pkinds (mapcar #'x86-operand-kind pops)))
                (flet ((add (kind e)
                         ;; one tile per meaning and operand kinds (BT with a
                         ;; register or an immediate index are two)
                         (let* ((cparams (remove-if-not (lambda (o) (mentions-p e (list (first o)))) cops))
                                (okinds (append pkinds (mapcar #'x86-operand-kind cparams))))
                           (unless (or (free-flags-p e)
                                       (find-if (lambda (tl) (and (eq (car (getf tl :op)) kind) (equal (getf tl :body) e)
                                                                  (equal (getf tl :okinds) okinds)))
                                                out))
                             (push (list :op (list kind (isa.x86:x86f-name (car p)) (isa.x86:x86f-name cf))
                                         :rkind :i64 :cover-only t
                                         :params (append '(pa pb) (mapcar #'first cparams))
                                         :okinds okinds
                                         :body e)
                                   out)))))
                  (add :cf (funcall put ve))
                  (when co (add :cfout (funcall put co)))
                  (when oo (add :ofout (funcall put oo)))))))))))

  (defun x86-flag-out-tiles ()
    "(:ofout1 form) and (:cfout1 form) tiles: a single flag-producing form
     (ADD, SUB, ...) followed by SETO or SETB and MOVZX r32, r/m8, when the
     flag depends on no input flags"
    (let ((out nil))
      (dolist (f (isa.x86:x86-form-list) (nreverse out))
        (when (x86-register-form-p f)
          (let ((ops (isa.x86:x86f-operands f)))
            (when (<= (length ops) 2)
              (let ((rs (x86-results f)))
                (dolist (pair (list (cons :ofout1 (find-if #'x86-of-p rs :key #'first))
                                    (cons :cfout1 (find-if #'x86-cf-p rs :key #'first))))
                  (let* ((kind (car pair)) (r (cdr pair)) (e (and r (second r))))
                    (when (and e (not (free-flags-p e)) (null (x86-implicit-reads e))
                               (consp e) (member (car e) '(add-overflow sub-overflow carry-out borrow-out)))
                      (let* ((params (remove-if-not (lambda (o) (mentions-p e (list (first o)))) ops))
                             (okinds (mapcar #'x86-operand-kind params)))
                        (unless (find-if (lambda (tl) (and (eq (car (getf tl :op)) kind)
                                                           (equal (getf tl :body) e)
                                                           (equal (getf tl :okinds) okinds)))
                                         out)
                          (push (list :op (list kind (isa.x86:x86f-name f))
                                      :rkind :i64 :cover-only t
                                      :params (mapcar #'first params)
                                      :okinds okinds
                                      :body e)
                                out)))))))))))))

  (defun x86-only-flags-gpr-p (f)
    (and (x86-only-flags-p f)
         (every (lambda (o) (not (eq (x86-operand-kind o) :v128))) (isa.x86:x86f-operands f))))

  (defun flatten-symbols (x)
    (cond ((symbolp x) (list x))
          ((consp x) (mapcan #'flatten-symbols (copy-list x)))
          (t nil)))

  (defvar *x86-search-tiles* nil)

  (defun x86-search-tiles ()
    "the tiles for the search only (above)"
    (or *x86-search-tiles* (setq *x86-search-tiles* (remove-if #'x86-out-emitted-p (x86-out-tiles)))))

  (defun x86-all-tiles ()
    "every tile: X86-TILES and X86-SEARCH-TILES"
    (append (x86-tiles) (x86-search-tiles)))

  (defun x86-operand-value (kind x)
    "operand X as an x86 form sees it, for an operand of KIND (PLAN-EXPR's
     OPERAND): a GPR its 64 bits, an XMM its 128 bits, an immediate of w bits
     its low w bits, sign-extended for a :sext operand"
    (cond ((eq kind :i64) `(wrap 64 ,x))
          ((eq kind :v128) `(wrap 128 ,x))
          ((eq kind :space) x)
          ((and (consp kind) (eq (car kind) :imm))
           (if (eq (third kind) :sext)
               `(sext ,(second kind) (wrap ,(second kind) ,x))
               `(wrap ,(second kind) ,x)))
          (t x)))

  ;; The tiles a build's plans use, saved with the plans (the pair's dump,
  ;; cmake/isplans.cmake): the kit's emitters read a tile's operands from
  ;; here instead of making every tile again (the flag pairs' sampling).
  (defvar *x86-plan-tiles* nil "((op . tile) ...) of the plans of this build")

  (defun x86-tile-of (op)
    "the tile named OP (a form name, (:mem name), (:cc producer consumer))"
    (or (cdr (assoc op *x86-plan-tiles* :test #'equal))
        (find op (x86-scalar-tiles) :key (lambda (x) (getf x :op)) :test #'equal)
        (find op (x86-tiles) :key (lambda (x) (getf x :op)) :test #'equal)))

  (defun x86-plan-ops (plan)
    "the tile names a plan uses"
    (cond ((or (null plan) (eq (car plan) :leaf)) nil)
          ((eq (car plan) :static) (append (x86-plan-ops (third plan)) (x86-plan-ops (fourth plan))))
          (t (cons (second plan) (mapcan #'x86-plan-ops (cddddr plan))))))

  (defun x86-plan-tiles (plans)
    "((op . tile) ...) for every tile PLANS use"
    (let ((ops (remove-duplicates (mapcan #'x86-plan-ops plans) :test #'equal)))
      (mapcar (lambda (op) (cons op (x86-tile-of op))) ops)))

  (defun x86-leaf-p (expr kind leaves)
    (declare (ignore leaves))
    (cond ((eq kind :space) (or (eq expr :wide) (integerp expr)))
          ((eq kind :v128)
           (or (and (consp expr) (member (car expr) '(:reg :slot :rf)) (eql (uwidth expr) 128))
               (static-p expr)))
          ((eq kind :i64)
           (or (and (consp expr) (member (car expr) '(:reg :slot :fpr :rf))
                    (let ((w (uwidth expr))) (or (null w) (<= w 64))))
               (and (static-p expr)
                    (let ((w (uwidth expr))) (or (null w) (<= w 64))))))
          ((consp kind)
           (and (static-p expr)
                (multiple-value-bind (lo hi) (const-range expr)
                  (and lo
                       (if (eq (third kind) :sext)
                           (and (>= lo (- (ash 1 (1- (second kind))))) (< hi (ash 1 (1- (second kind)))))
                           (and (>= lo 0) (< hi (ash 1 (second kind)))))))))
          (t nil)))

  (defun modular-only-p (var form &optional (max-width 64))
    "is every use of VAR in FORM under (wrap w ...) (w <= MAX-WIDTH) through
     + - *, the logic operations and left shifts only?"
    (labels ((walk (x modular)
               (cond ((eq x var) modular)
                     ((atom x) t)
                     ((and (eq (car x) 'wrap) (integerp (second x)) (<= (second x) max-width))
                      (walk (third x) t))
                     ((member (car x) '(+ - * logand logior logxor lognot))
                      (every (lambda (y) (walk y modular)) (cdr x)))
                     ((and (eq (car x) 'ash) (integerp (third x)) (>= (third x) 0))
                      (walk (second x) modular))
                     (t (every (lambda (y) (walk y nil)) (cdr x))))))
      (walk form nil)))

  (defun modular-width (var form)
    "w when every use of VAR in FORM is under a (wrap v ...), v <= w, through
     + - *, the logic operations and left shifts only (the largest such v);
     else nil"
    (let ((most 0))
      (labels ((walk (x m)
                 (cond ((eq x var) (if m (progn (setq most (max most m)) t) nil))
                       ((atom x) t)
                       ((and (eq (car x) 'wrap) (integerp (second x)))
                        (walk (third x) (if m (min m (second x)) (second x))))
                       ((member (car x) '(+ - * logand logior logxor lognot))
                        (every (lambda (y) (walk y m)) (cdr x)))
                       ((and (eq (car x) 'ash) (integerp (third x)) (>= (third x) 0))
                        (walk (second x) m))
                       (t (every (lambda (y) (walk y nil)) (cdr x))))))
        (and (walk form nil) (> most 0) most))))

  (defun x86-bind-target (tile var kind sub)
    "a 64-bit GPR holds (wrap 64 SUB), a 128-bit XMM holds (wrap 128 SUB):
     sound when SUB fits or the tile only uses the operand modulo that width"
    (cond ((eq kind :space) sub)
          ((eq kind :v128)
           (cond ((let ((w (uwidth sub))) (and w (<= w 128))) sub)
                 ((modular-only-p var (getf tile :body) 128) (simp `(wrap 128 ,sub)))
                 (t :reject)))
          ((consp kind)
           ;; an immediate the tile only uses modulo 2^w (w its width): any
           ;; value, as its low w bits
           (let ((m (modular-width var (getf tile :body))) (w (second kind)))
             (cond ((and m (<= m w) (not (x86-leaf-p sub kind nil)))
                    (simp (if (eq (third kind) :sext) `(sext ,m (wrap ,m ,sub)) `(wrap ,m ,sub))))
                   ;; a zero-extended immediate the tile reads only as (sext w
                   ;; imm) (CMP r/m32, imm32): a negative value is its low w bits
                   ((and (eq (third kind) :zext) (signed-only-p var w (getf tile :body))
                         (static-p sub) (not (x86-leaf-p sub kind nil))
                         (multiple-value-bind (lo hi) (const-range sub)
                           (and lo (>= lo (- (ash 1 (1- w)))) (< hi (ash 1 (1- w))))))
                    `(wrap ,w ,sub))
                   (t sub))))
          ((not (eq kind :i64)) sub)
          ;; a memory operand's address: 32-bit for flat :mem, up to 64-bit for secondary :smem
          ((eq var 'addr)
           (let ((w (uwidth sub))
                 (lim (if (and (consp (getf tile :op)) (eq (car (getf tile :op)) :smem)) 64 32)))
             (if (and w (<= w lim)) sub :reject)))
          ((let ((w (uwidth sub))) (and w (<= w 64))) sub)
          ((modular-only-p var (getf tile :body)) (simp `(wrap 64 ,sub)))
          ;; a value the tile reads as a signed 64-bit one: the register holds
          ;; its 64-bit pattern ((sext 64 (wrap 64 x)) is (sext 64 x))
          ((and (signed-64-only-p var (getf tile :body))
                (or (not (static-p sub))
                    (multiple-value-bind (lo hi) (const-range sub)
                      (and lo (>= lo (- (ash 1 63))) (< hi (ash 1 63))))))
           (simp `(wrap 64 ,sub)))
          (t :reject)))

  (defun signed-only-p (var w form)
    "is every use of VAR in FORM as (sext W VAR)?"
    (cond ((eq form var) nil)
          ((atom form) t)
          ((and (eq (car form) 'sext) (eql (second form) w) (eq (third form) var)) t)
          (t (every (lambda (y) (signed-only-p var w y)) (cdr form)))))

  (defun signed-64-only-p (var form) (signed-only-p var 64 form))

  (defun view-chain (p vars)
    "-> the views of a variable P is ((wrap k) (sext k) (logand m) ...,
     outermost first) and the variable, or nil"
    (let ((views nil))
      (loop
        (cond ((member p vars) (return (values (nreverse views) p)))
              ((and (consp p) (member (car p) '(wrap sext)) (= (length p) 3) (integerp (second p)))
               (push (list (car p) (second p)) views) (setq p (third p)))
              ((and (consp p) (eq (car p) 'logand) (= (length p) 3) (integerp (third p)) (> (third p) 0)
                    (= (logand (third p) (1+ (third p))) 0))
               (push (list 'logand (third p)) views) (setq p (second p)))
              (t (return nil))))))

  (defun view-maps-p (views l h lo hi)
    "do VIEWS (outermost first), applied to every value of [L, H], give
     exactly [LO, HI] (each one the identity or, for a wrap, a shift by its
     modulus)?"
    (let ((vs (reverse views)))
      (loop
        (when (null vs) (return (and (= l lo) (= h hi))))
        (let ((op (first (car vs))) (k (second (car vs))))
          ;; (sext k (wrap k x)) is x on the signed k-bit range
          (when (and (eq op 'wrap) (equal (second vs) (list 'sext k)))
            (setq op 'sext vs (cdr vs)))
          (case op
            (sext (unless (and (>= l (- (ash 1 (1- k)))) (< h (ash 1 (1- k)))) (return nil)))
            (logand (unless (and (>= l 0) (<= h k)) (return nil)))
            (wrap (cond ((and (>= l 0) (< h (ash 1 k))))
                        ((and (< h 0) (>= l (- (ash 1 k)))) (incf l (ash 1 k)) (incf h (ash 1 k)))
                        (t (return nil)))))
          (setq vs (cdr vs))))))

  (defun x86-unify-hook (pattern subject vars bindings)
    "an operand under views ((sext 32 v), (wrap 5 v), (logand v 31) ...)
     binds a subject that fits them: one known to fit (wrap k v)'s k bits,
     or a static value the views give back (a negative immediate for a
     wrapped one: (wrap 64 (sext 8 v)) binds 2^64 - 4 as -4)"
    (multiple-value-bind (views var) (view-chain pattern vars)
      (cond ((and (consp pattern) (eq (car pattern) '-) (= (length pattern) 2) (static-p subject))
             ;; a negated operand ((- (logand count 31)), a right shift)
             ;; binds the negated value
             (x86-unify-hook (second pattern) (simp `(- ,subject)) vars bindings))
            ((and (consp pattern) (eq (car pattern) '*) (= (length pattern) 3) (integerp subject))
             ;; a scaled immediate ((* (wrap 2 imm) 32), PEXTRD/PINSRD lane index)
             (cond ((and (integerp (third pattern)) (> (third pattern) 0) (zerop (mod subject (third pattern))))
                    (x86-unify-hook (second pattern) (floor subject (third pattern)) vars bindings))
                   ((and (integerp (second pattern)) (> (second pattern) 0) (zerop (mod subject (second pattern))))
                    (x86-unify-hook (third pattern) (floor subject (second pattern)) vars bindings))
                   (t :none)))
            ((or (null views) (assoc var bindings)) :none)
            ((and (= (length views) 1) (eq (car (first views)) 'wrap) (not (static-p subject))
                  (uwidth subject) (<= (uwidth subject) (second (first views))))
             (acons var subject bindings))
            ;; (logand v 2^k-1) (a shift count read modulo 2^k): a value of k
            ;; bits, or the register whose low k bits the subject is
            ((and (= (length views) 1) (eq (car (first views)) 'logand) (not (static-p subject)))
             (let ((k (integer-length (second (first views)))))
               (cond ((and (consp subject) (eq (car subject) 'wrap) (eql (second subject) k)
                           (uwidth (third subject)) (<= (uwidth (third subject)) 64))
                      (acons var (third subject) bindings))
                     ((and (consp subject) (eq (car subject) 'bit-field) (eql (third subject) 0)
                           (eql (fourth subject) k) (uwidth (second subject)) (<= (uwidth (second subject)) 64))
                      (acons var (second subject) bindings))
                     ((and (uwidth subject) (<= (uwidth subject) k)) (acons var subject bindings))
                     (t :none))))
            ((static-p subject)
             (multiple-value-bind (lo hi) (const-range subject)
               (cond ((null lo) :none)
                     ((view-maps-p views lo hi lo hi) (acons var subject bindings))
                     ((and (eq (car (first views)) 'wrap)
                           (let ((m (ash 1 (second (first views)))))
                             (view-maps-p views (- lo m) (- hi m) lo hi)))
                      (acons var `(- ,subject ,(ash 1 (second (first views)))) bindings))
                     (t :none))))
            (t :none))))

  (defun x86-leaf-cost (expr kind)
    "a constant as a register operand is loaded first (MOV r64, imm64 or
     MOVDQU xmm, m128), a state slot or non-GPR register from the state;
     guest GPRs, immediates and memory-space tags are free"
    (cond ((eq kind :v128)
           (if (and (consp expr) (eq (car expr) :reg))
               0
               (x86-cost 'isa.x86::movdqu.xmm.xmm/m128 kind)))
          ((not (eq kind :i64)) 0)
          ((and (consp expr) (eq (car expr) :reg)) 0)
          ((and (consp expr) (member (car expr) '(:slot :fpr :rf))) (x86-cost 'isa.x86::mov.r64.r/m64 kind))
          (t (x86-cost 'isa.x86::mov.r64.imm64 kind))))

  (defun x86-cost (op kind)
    "OP's price in the build's cost model; a form whose r/m is memory costs a
     load (MOV r64, m64) more, unless it only has a memory form (MOVBE); a
     producer/consumer pair both, and a SETcc its MOVZX"
    (declare (ignore kind))
    (cond
      ((and (consp op) (eq (car op) :cc))
       (+ (x86-cost (second op) nil) (x86-cost (third op) nil)
          (let ((m (isa.x86::x86-mnemonic (isa.x86:find-x86-form (third op)))))
            (if (string= (subseq m 0 3) "set") (x86-cost 'isa.x86::movzx.r32.r/m8 nil) 0))))
      ;; a carry pair; its carry out or overflow then SETB or SETO, and MOVZX
      ((and (consp op) (member (car op) '(:cf :cfout :ofout)))
       (+ (x86-cost (second op) nil) (x86-cost (third op) nil)
          (case (car op)
            (:cfout (+ (x86-cost 'isa.x86::setb.r/m8 nil) (x86-cost 'isa.x86::movzx.r32.r/m8 nil)))
            (:ofout (+ (x86-cost 'isa.x86::seto.r/m8 nil) (x86-cost 'isa.x86::movzx.r32.r/m8 nil)))
            (t 0))))
      ;; a single flag-producing form followed by SETB/SETO and MOVZX
      ((and (consp op) (member (car op) '(:cfout1 :ofout1)))
       (+ (x86-cost (second op) nil)
          (x86-cost (if (eq (car op) :cfout1) 'isa.x86::setb.r/m8 'isa.x86::seto.r/m8) nil)
          (x86-cost 'isa.x86::movzx.r32.r/m8 nil)))
      ;; a result in an implicit register: a MOV into each implicit register
      ;; read and one out of the result's
      ((and (consp op) (eq (car op) :out))
       (let ((tile (find op (x86-all-tiles) :key (lambda (x) (getf x :op)) :test #'equal)))
         (+ (x86-cost (second op) nil)
            (* (x86-cost 'isa.x86::mov.r64.r/m64 nil)
               (+ (count-if #'x86-implicit-gpr-p (getf tile :params))
                  (if (x86-implicit-gpr-p (third op)) 1 0))))))
      (t (x86-cost-1 op))))

  (defun x86-cost-1 (op)
    (if (consp op)
        (let* ((f (isa.x86:find-x86-form (second op)))
               (m (find-if #'x86-mem-operand-p (isa.x86:x86f-operands f))))
          (+ (x86-cost (second op) nil)
             (if (eq (third m) 'isa.x86::mem) 0 (x86-cost 'isa.x86::mov.r64.r/m64 nil))))
        (or (isa.x86::x86-form-cost-units op) 1000000)))

  ;; the host table (tile.lisp): what a pair onto x86-64 binds and emits with
  (define-isel-host :x86
    :tiles x86-tiles :narrow-tiles x86-scalar-tiles :search-tiles x86-all-tiles :leaf-p x86-leaf-p :cost x86-cost :leaf-cost x86-leaf-cost
    :unify-hook x86-unify-hook :bind-target x86-bind-target :operand x86-operand-value
    :memory (:order :le :read x86-mem :write x86-store :address-width 32 :space-read x86-smem :space-write x86-sstore)
    :emitter (:rec "GEN-EMITTER")))
