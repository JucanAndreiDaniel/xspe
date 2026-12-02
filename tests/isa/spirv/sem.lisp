;; SPIR-V semantics on sample values and their canonical trees (the broad
;; sweep is semall.lisp)

(in-package :isa.spirv)

(setq *print-pretty* nil)
(defvar *strict* '(:denorm :preserve :nan :preserve))

(defmacro show (label form)
  `(progn (setq *undefined* 0)
          (format t "~A ~X~[~; undef~; UB~]~%" ,label ,form *undefined*)))

;; canonical trees: what the matcher sees
(format t "~S~%" (spv-sem-lambda 'OpIAdd 'v4i32))
(format t "~S~%" (car (last (spv-sem-lambda 'OpIAddCarry '(:struct i32 i32) :ops '(i32 i32)))))
(format t "~S~%" (car (last (spv-sem-lambda 'OpFAdd 'f32 :fenv *strict*))))
(format t "~S~%" (car (last (spv-sem-lambda 'OpBitFieldUExtract 'i32))))

(show "iaddcarry" (spv-eval (OpIAddCarry (:struct v4i32 v4i32) :ops (v4i32 v4i32))
                            #xFFFFFFFF000000017FFFFFFF00000003 #x00000001FFFFFFFF0000000100000001))
(show "isubborrow" (spv-eval (OpISubBorrow (:struct i32 i32) :ops (i32 i32)) 1 2))
(show "umulext" (spv-eval (OpUMulExtended (:struct i32 i32) :ops (i32 i32)) #xFFFFFFFF #xFFFFFFFF))
(show "smulext" (spv-eval (OpSMulExtended (:struct i32 i32) :ops (i32 i32)) #xFFFFFFFF 2))
(show "ubfe" (spv-eval (OpBitFieldUExtract v2i32 :ops (v2i32 i32 i32)) #x12345678ABCDEF01 8 12))
(show "sbfe" (spv-eval (OpBitFieldSExtract i32 :ops (i32 i32 i32)) #x0000F000 12 4))
(show "ubfe-undef" (spv-eval (OpBitFieldUExtract i32 :ops (i32 i32 i32)) 1 30 3))
(show "shl-undef" (spv-eval (OpShiftLeftLogical i32) 1 32))
(show "sra" (spv-eval (OpShiftRightArithmetic i32 :ops (i32 i8)) #x80000000 4))
(show "sdiv-ub" (spv-eval (OpSDiv i32) #x80000000 #xFFFFFFFF))
(show "smod" (spv-eval (OpSMod i32) (wrap 32 -7) 2))
(show "shuffle" (spv-eval (OpVectorShuffle v4i32 :ops (v4i32 v2i32) :lits (5 0 4 #xFFFFFFFF))
                          #x00000000111111112222222233333333 #x4444444455555555))
(show "bitcast" (spv-eval (OpBitcast v4i16 :ops (v2i32)) #x1111222233334444))
(show "select" (spv-eval (OpSelect v4i32 :ops (v4bool v4i32 v4i32)) #b1010
                         #x11111111111111111111111111111111 #x22222222222222222222222222222222))
(show "fadd" (spv-eval (OpFAdd f32 :fenv (:denorm :preserve :nan :preserve)) (f32-bits 1.5) (f32-bits 2.25)))
(show "fadd-ftz" (spv-eval (OpFAdd f32 :fenv (:denorm :flush :nan :fast)) 1 2))
(show "fdiv0" (spv-eval (OpFDiv f32 :fenv (:denorm :preserve :nan :preserve)) (f32-bits -1.0) 0))
(show "ftos" (spv-eval (OpConvertFToS i32 :ops (f32)) (f32-bits -2.75)))
(show "findumsb" (spv-eval ((glsl FindUMsb) i32) #x00F00000))
(show "trunc" (spv-eval ((glsl Trunc) f32 :fenv (:denorm :preserve :nan :preserve)) (f32-bits -0.5)))
