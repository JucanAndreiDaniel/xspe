;;;; win64-x86.lisp - Win64 x64 ABI thunk and host-call shadow-space hooks for cbcaot --format=coff / --abi=win64.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded before src/rec/aot.lisp for the x86-64 cbcaot target (tools/cbcaot/CMakeLists.txt), deriving
;;;; all Win64 argument registers (RCX, RDX, R8, R9; XMM0..XMM3) from src/core/abi.lisp's (defabi win64).

(in-package :rec)

(defmacro define-cbcaot-win64-x86 ()
  (let* ((tf (plan-thunk-frame 'win64 :max-int 6 :max-float 8 :save-base :abi
                               :int-stride 6 :float-stride 8 :align-stack-link t))
         (sp (getf tf :sp))
         (home (abi-frame 'win64 :linkage))
         (fb (getf tf :frame-bytes))
         (sbase (getf tf :save-base))
         (a0 (getf tf :call-arg0))
         (a1 (getf tf :call-arg1))
         (ri (getf tf :ret-int))
         (rf (getf tf :ret-float))
         (xmm-entry (find "XMM" (abi 'win64 :callee-saved-bits)
                          :key (lambda (e) (symbol-name (first e))) :test #'string-equal))
         (xmm-lo (second xmm-entry))
         (xmm-hi (third xmm-entry))
         (xmm-stride (ash (fifth xmm-entry) -3))
         (xmm-frame (* (1+ (- xmm-hi xmm-lo)) xmm-stride)))
    `(progn
       (defun rec-aot-win64-hcall-pre ()
         "allocate Win64 home/shadow space (DEFABI win64 :frame :linkage) before a host call"
         (rec-x86 (rec-form sub.r/m64.imm8) 0 ,sp 0 ,home)
         nil)

       (defun rec-aot-win64-hcall-post ()
         "release Win64 home/shadow space after a host call"
         (rec-x86 (rec-form add.r/m64.imm8) 0 ,sp 0 ,home)
         nil)

       (defun aot-win64-sysv-save-bytes () ,xmm-frame)

       (defun rec-aot-win64-sysv-save ()
         "save Win64 callee-saved XMM registers (DEFABI win64 :callee-saved-bits) before a sysv_abi host call"
         (rec-x86 (rec-form sub.r/m64.imm32) 0 ,sp 0 ,xmm-frame)
         ,@(loop for r from xmm-lo to xmm-hi for off from 0 by xmm-stride
                 collect `(rec-x86-at (rec-form movdqu.xmm/m128.xmm) ,r ,sp ,off 0))
         nil)

       (defun rec-aot-win64-sysv-restore ()
         "restore Win64 callee-saved XMM registers after a sysv_abi host call"
         ,@(loop for r from xmm-lo to xmm-hi for off from 0 by xmm-stride
                 collect `(rec-x86-at (rec-form movdqu.xmm.xmm/m128) ,r ,sp ,off 0))
         (rec-x86 (rec-form add.r/m64.imm32) 0 ,sp 0 ,xmm-frame)
         nil)

       (defun rec-aot-emit-win64-thunk ()
         "emit Win64 x64 C-to-CBC thunk derived from core:plan-thunk-frame (no hardcoded offsets or register lists)"
         (setq *rec-pos* 0 *rec-aot-nrel* 0)
         (rec-x86 (rec-form sub.r/m64.imm32) 0 ,sp 0 ,fb)
         ,@(loop for (r . off) in (getf tf :int-slots)
                 collect `(rec-x86-at (rec-form mov.r/m64.r64) ,r ,sp ,off 0))
         ,@(when (getf tf :zero-slots)
             `((rec-mov-imm ,ri 0)
               ,@(loop for off in (getf tf :zero-slots)
                       collect `(rec-x86-at (rec-form mov.r/m64.r64) ,ri ,sp ,off 0))))
         ,@(loop for (r . off) in (getf tf :float-slots)
                 collect `(rec-x86-at (rec-form movsd.xmm/m64.xmm) ,r ,sp ,off 0))
         (rec-emit-m (rec-form lea.r64.m) ,a0 16 (rec-no-index) 1 0 0 0)
         (rec-aot-note 0 4)
         (rec-emit-m (rec-form lea.r64.m) ,a1 ,sp (rec-no-index) 1 ,sbase 0 0)
         (rec-x86 (rec-form call.rel32) 0 0 0 0)
         (rec-aot-note 0 0)
         (rec-x86 (rec-form movq.xmm.r/m64) ,rf ,ri 0 0)
         (rec-x86 (rec-form add.r/m64.imm32) 0 ,sp 0 ,fb)
         (rec-x86 (rec-form ret) 0 0 0 0)
         nil))))
(define-cbcaot-win64-x86)
