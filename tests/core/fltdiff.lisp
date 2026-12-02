;; The IEEE primitives (src/core/float.lisp) against the host's C floats: the
;; random cases fltdiff.c generated (loaded before this file as
;; fltcases.lisp), each primitive's result and its fflags (tininess after
;; rounding, as the host detects it) compared (core_fltdiff: ctil --eval
;; with run.lisp calling main, the reference; lower_fltdiff: the same as C,
;; where round to nearest even lowers to the host's C operations, fadd, fsub,
;; fmul, ffma, fdiv and fsqrt in the other modes to ctilrt.h's fdir helpers,
;; and the rest to the reference). Prints the cases per operation and the
;; differences, if any.
(in-package :core)

(defvar *flt-seen* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(declaim (type (simple-array (unsigned-byte 32) (16)) *flt-seen*))

;; one operation of the format FMT (the other one, OTHER, for conversions):
;; its result (WHAT 0) or its flags. The result's mode is written as a constant
;; and the flags' mode is the value RM, so that the lowered program takes both
;; of ctil's native paths (a constant mode, a mode read at run time)
(defmacro flt-ops (fmt other w)
  (flet ((both (op &rest args)
           `(if (= what 0)
                (case rm
                  (0 (,op ,fmt :rne ,@args))
                  (2 (,op ,fmt :rtz ,@args))
                  (3 (,op ,fmt :rup ,@args))
                  (4 (,op ,fmt :rdn ,@args))
                  (t (,op ,fmt rm ,@args)))
                (fflags ,op ,fmt rm ,@args)))
         (plain (op &rest args)
           `(if (= what 0) (,op ,fmt ,@args) (fflags ,op ,fmt ,@args))))
    `(let ((a (wrap ,w a)) (b (wrap ,w b)) (c (wrap ,w c)))
       (case op
         (0 ,(both 'fadd 'a 'b))
         (1 ,(both 'fsub 'a 'b))
         (2 ,(both 'fmul 'a 'b))
         (3 ,(both 'fdiv 'a 'b))
         (4 ,(both 'fsqrt 'a))
         (5 ,(both 'ffma 'a 'b 'c))
         (6 (let ((x (wrap ,(- 96 w) a0)))
              (if (= what 0)
                  (if (= rm 0) (fcvt ,fmt ,other :rne x) (fcvt ,fmt ,other rm x))
                  (fflags fcvt ,fmt ,other rm x))))
         (7 ,(both 'int-to-f '(sext 64 a0)))
         (8 (if (= what 0)
                (wrap 64 (fcvt-to-int ,fmt rm a ,(- (ash 1 63)) ,(- (ash 1 63) 1)))
                (fflags fcvt-to-int ,fmt rm a ,(- (ash 1 63)) ,(- (ash 1 63) 1))))
         (9 ,(both 'fround-int 'a))
         (10 ,(plain 'frem 'a 'b))
         (11 ,(plain 'feq 'a 'b))
         (12 ,(plain 'flt 'a 'b))
         (13 ,(plain 'fle 'a 'b))
         (t ,(plain 'funord 'a 'b))))))

(defun flt-op (op w rm a0 b c what)
  (declare (type u64 a0 b c) (type u8 op w) (type u3 rm what))
  (let ((a a0))
    (if (= w 32) (flt-ops :f32 :f64 32) (flt-ops :f64 :f32 64))))

(defun flt-show (c what got want)
  (host-write-string "case ")
  (host-write-dec c)
  (host-write-string (if (= what 0) " result " " flags "))
  (host-write-hex got 16)
  (host-write-string ", the host ")
  (host-write-hex want 16)
  (host-newline))

(define-entry main "main" ()
  (let ((bad 0) (shown 0))
    (dotimes (c +flt-ncases+)
      (let* ((base (* c 8))
             (op (aref *flt-cases* base)) (w (aref *flt-cases* (+ base 1))) (rm (aref *flt-cases* (+ base 2)))
             (a (aref *flt-cases* (+ base 3))) (b (aref *flt-cases* (+ base 4))) (cc (aref *flt-cases* (+ base 5)))
             (r (flt-op op w rm a b cc 0))
             (want (aref *flt-cases* (+ base 6))) (wantf (aref *flt-cases* (+ base 7)))
             (diff 0))
        (setf (aref *flt-seen* op) (+ (aref *flt-seen* op) 1))
        (unless (= r want)
          (setq diff 1)
          (when (< shown 20) (setq shown (+ shown 1)) (flt-show c 0 r want)))
        (unless (= wantf 255)
          (let ((f (flt-op op w rm a b cc 1)))
            (unless (= f wantf)
              (setq diff 1)
              (when (< shown 20) (setq shown (+ shown 1)) (flt-show c 1 f wantf)))))
        (setq bad (+ bad diff))))
    (host-write-string "cases per operation:")
    (dotimes (op 15)
      (host-write-string " ")
      (host-write-dec (aref *flt-seen* op)))
    (host-newline)
    (host-write-dec +flt-ncases+)
    (host-write-string " cases, ")
    (host-write-dec bad)
    (host-write-string " differ")
    (host-newline)))

#-ctil (main)
