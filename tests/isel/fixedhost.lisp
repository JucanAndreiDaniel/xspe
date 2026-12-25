;; DEFINE-FIXED-HOST (src/isel/host-acc.lisp) says what is wrong in a declaration: the hosts whose declarations
;; have every kind of line (including two 6502 models that need each other's lines), as they are, then each slip.
(in-package :isel)

(defun slip-with (spec key value)
  "SPEC with VALUE for KEY"
  (loop for (k v) on spec by #'cddr append (list k (if (eq k key) value v))))

(defun slip-key (spec key new)
  "SPEC with NEW for the name KEY"
  (loop for (k v) on spec by #'cddr append (list (if (eq k key) new k) v)))

(defun slip-line (spec key from to)
  "SPEC with TO for FROM in KEY's lines"
  (slip-with spec key (subst to from (getf spec key))))

(let ((*print-pretty* nil) (agc *agc-fixed-host*) (ceva *ceva-fixed-host*) (c16 *c16-fixed-host*) (m65 *m65-fixed-host*))
  (flet ((say (what spec isa)
           (let ((faults (fixed-host-faults spec)))
             (multiple-value-bind (tiles more) (if faults (values nil nil) (fixed-host-made spec isa))
               (format t "~A: ~:[no tiles~;~:*~D tiles~]~%~{  ~A~%~}" what (and tiles (length tiles))
                       (append faults more))))))
    (say "agc" agc 'isa.agc:agc)
    (say "ceva" ceva 'isa.ceva::ceva)
    (say "c16" c16 'isa.cdc16::cdc1700)
    (say "mos6507" m65 'isa.m6502::mos6507)
    (say "w65c816" m65 'isa.m6502::w65c816)
    (say "idle beside in every m65 model"
         (slip-with m65 :beside (cons '(isa.m6502:m6502-rst) (getf m65 :beside))) 'isa.m6502::mos6507)
    (say "idle register in every m65 model"
         (slip-with m65 :registers (append (getf m65 :registers) '((:z isa.m6502::gpr isa.m6502:+rz+)))) 'isa.m6502::w65c816)
    (say ":costs for :cost" (slip-key agc :cost :costs) 'isa.agc:agc)
    (say "no :cost" (loop for (k v) on agc by #'cddr unless (eq k :cost) append (list k v)) 'isa.agc:agc)
    (say ":hold for :holds" (slip-key ceva :holds :hold) 'isa.ceva::ceva)
    (say "another flag in :holds" (slip-line ceva :holds 'isa.ceva::sata 'isa.ceva::satb) 'isa.ceva::ceva)
    (say "another function in :beside" (slip-line agc :beside 'isa.agc:agc-ext 'isa.agc:agc-inhint) 'isa.agc:agc)
    (say "another function in :functions" (slip-line agc :functions 'isa.agc::add1c 'isa.agc::add2c) 'isa.agc:agc)
    (say "another function in :rewrites" (slip-line agc :rewrites 'isa.agc:agc-write 'isa.agc::agc-wr) 'isa.agc:agc)
    (say "another field in :assume" (slip-line c16 :assume 'isa.cdc16::w 'isa.cdc16::ww) 'isa.cdc16::cdc1700)
    (say "another field to hold in :assume" (slip-line c16 :assume 'isa.cdc16::wi 'isa.cdc16::wj) 'isa.cdc16::cdc1700)
    (say "another register" (slip-line agc :registers 'isa.agc::a 'isa.agc::l) 'isa.agc:agc)
    (say "a kind for two registers" (slip-with agc :registers (append (getf agc :registers) '((:a isa.agc::l)))) 'isa.agc:agc)))
