;; Horizon's loader on programs made from tests/sys/horizon's assembly
;; (mkfix.cmake): hello.nro, one module with RELR, ABS64 and GLOB_DAT; and an
;; ExeFS of main.npdm and two NSOs (LZ4), main importing a function (a
;; JUMP_SLOT through the PLT) and a variable (GLOB_DAT) from subsdk0. Each is
;; loaded, its module table and relocations printed, and run by the A64
;; interpreter to its svc #0x7; the registers are what the assembly says it
;; leaves. Only computed values are printed, no path.
(in-package :sys.horizon)

(defvar *fails* 0)

(defun want (what got expected)
  (format t "~40A ~16,'0X~:[  WRONG, want ~16,'0X~;~]~%" what got (= got expected) expected)
  (unless (= got expected) (incf *fails*)))

(defun show (what v) (format t "~40A ~16,'0X~%" what v))

;; register the host file DIR/NAME and stage the path STRING -> (values ea len)
(defun stage-string (s)
  (let ((p (stage-alloc (length s))))
    (dotimes (i (length s)) (mem-write 8 (+ p i) (char-code (char s i))))
    (values p (length s))))

(defun fix (name)
  (let ((path (concatenate 'string *fix-dir* "/" name)))
    (ref-host-file-slurp path)
    path))

(defun show-modules ()
  (dotimes (m *mod-count*)
    (format t "module ~D~%" m)
    (show "  base" (aref *mod-base* m))
    (show "  size" (aref *mod-size* m))
    (show "  text off, size" (logior (ash (aref *mod-text* m) 32) (aref *mod-text-size* m)))
    (show "  ro off, size" (logior (ash (aref *mod-ro* m) 32) (aref *mod-ro-size* m)))
    (show "  data off, size" (logior (ash (aref *mod-data* m) 32) (aref *mod-data-size* m)))
    (show "  bss" (aref *mod-bss* m))
    (show "  MOD0" (aref *mod-mod0* m))
    (show "  dynamic" (aref *mod-dynamic* m))
    (show "  MOD0 bss start, end" (logior (ash (aref *mod-bss-start* m) 32) (aref *mod-bss-end* m)))
    (show "  symbols" (aref *mod-nsyms* m))))

(defun show-relocations ()
  (show "relocations: RELATIVE" *rel-relative*)
  (show "  RELR" *rel-relr*)
  (show "  ABS64" *rel-abs*)
  (show "  GLOB_DAT" *rel-glob*)
  (show "  JUMP_SLOT" *rel-jump*)
  (show "  unresolved" *rel-unresolved*)
  (show "  unknown" *rel-unknown*))

(defvar *cpu* (make-a64))

;; run from the program's entry, the stack at the top of the space's half
(defun run-program ()
  (setf *cpu* (make-a64))
  (setf (a64-pc *cpu*) *program-entry* (aref (a64-x *cpu*) 31) #x4000000000)
  (let ((n (a64-run *cpu* 0 1000)))
    (show "ran" n)
    (want "  stopped at svc" (a64-exc *cpu*) +exc-syscall+)
    (want "  svc #0x7" (ldb (byte 16 5) (wr32 (a64-pc *cpu*))) 7)))

(defun x (n) (aref (a64-x *cpu*) n))

;;; ---- hello.nro ----
(stage-reset)
(multiple-value-bind (p n) (stage-string (fix "hello.nro"))
  (want "load hello.nro" (program-load-nro p n) fmt-ok))
(show-modules)
(show-relocations)
(want "entry" *program-entry* +code-base+)
(want "the NRO header kept: NRO0 at 0x10" (wr32 (+ +code-base+ #x10)) #x304F524E)
;; table: &local_a, &local_b (RELR), &counter (ABS64); the GOT (GLOB_DAT)
(want "table[0], RELR" (wr64 (+ +code-base+ #x2018)) (+ +code-base+ #x2008))
(want "table[1], RELR" (wr64 (+ +code-base+ #x2020)) (+ +code-base+ #x2010))
(want "table[2], ABS64 to counter" (wr64 (+ +code-base+ #x2028)) (+ +code-base+ #x2000))
(run-program)
(want "x0: &counter, from the GOT" (x 0) (+ +code-base+ #x2000))
(want "x1: counter" (x 1) #x0123456789ABCDEF)
(want "x3: local_a" (x 3) #x1111111111111111)
(want "x4: local_b" (x 4) #x2222222222222222)
(want "x5: ABS64 - GLOB_DAT" (x 5) 0)
(want "x6: BSS" (x 6) 0)

;;; ---- the ExeFS: main.npdm, main, subsdk0 ----
(stage-reset)
(fix "exefs/main.npdm") (fix "exefs/main") (fix "exefs/subsdk0")
(multiple-value-bind (p n) (stage-string (concatenate 'string *fix-dir* "/exefs"))
  (want "load the ExeFS" (program-load-exefs p n) fmt-ok))
(want "npdm: 64-bit" *npdm-is64* 1)
(want "npdm: 39-bit space" *npdm-aspace* 3)
(want "npdm: priority" *npdm-prio* 44)
(want "npdm: stack" *npdm-stack* #x40000)
(want "npdm: program id" *npdm-title* #x0100000000001234)
(want "modules" *mod-count* 2)
(show-modules)
(show-relocations)
(want "subsdk0 after main" (aref *mod-base* 1) (+ (aref *mod-base* 0) (aref *mod-size* 0)))
(let ((name "helper_fn") (at #x5000000000))
  (dotimes (i (length name)) (ww8 (+ at i) (char-code (char name i))))
  (ww8 (+ at (length name)) 0)
  (want "helper_fn found, in subsdk0" (symbol-find at) (+ (aref *mod-base* 1) #x8)))
(run-program)
(want "x0: helper_fn(5) = 5 * 3 + 0x40" (x 0) #x4F)
(want "x1: helper_value through main's GOT" (x 1) #x40)
(want "x2: main's own data, RELATIVE" (x 2) #x3333333333333333)

(format t "~:[FAIL~;PASS~]~%" (= *fails* 0))
