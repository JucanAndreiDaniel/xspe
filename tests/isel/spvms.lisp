;;;; spvms.lisp - the fetch of one sample as SPIR-V: the image's MS and the fetch's operand agree, for each numeric type.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; SM53's TLDS and TLD that name a sample, through the run-time translator (src/isel/grvxl.lisp, grvspv.lisp) and then the
;;;; presenter's rewrite for integer textures (src/present/spvadapt.lisp), as a Switch build makes them at run time. [SPIRV]
;;;; 3.14: the image operand Sample is only for an image whose MS is 1, and an OpImageFetch of such an image must have it;
;;;; a driver may end the process at a module that breaks this. Two ways: images that hold their samples (MS-IMAGES 1),
;;;; and the presenter's, which hold one (0): there no module declares MS, and the level is 0 and not the sample's index.
;;;; Two tests: isel_spvms prints what each module declares; isel_spvms_val gives each module to spirv-val (usseval.cmake
;;;; binds *USSEVAL-DIR*).

(in-package :isel)

(define-spv-translator spvms :isa isa.nvsass::sm53 :hosts (:spv-float-any) :device-modes ()
  :decode isa.nvsass::sm53-decode :guard isa.nvsass::sm53-guard :skip isa.nvsass::sm53-sched-p
  :io (:handles isa.nvsass::th)
  :combine isa.nvsass::*sm53-modifier-sets*
  :arrays ((isa.nvsass::*sm53-cb* :bank-words 16384 :set 1))
  :names (isa.nvsass::exit isa.nvsass::tlds isa.nvsass::tld isa.nvsass::txq))

(defparameter *spvms-programs*
  '(("tlds-2dms" (isa.nvsass::tlds :rd 0 :rd2 2 :ra 0 :rb 2 :ttype 6 :swz 4 :fp32 1 :offset 0))
    ("tld-2dms" (isa.nvsass::tld :rd 0 :ra 0 :rb 2 :ttype 1 :ms 1 :mask 15 :offset 0))
    ("tld-2dms-offset" (isa.nvsass::tld :rd 0 :ra 0 :rb 2 :ttype 1 :aoffi 1 :ms 1 :mask 1 :offset 0))
    ("tld-2dms-array" (isa.nvsass::tld :rd 0 :ra 0 :rb 4 :ttype 1 :array 1 :ms 1 :mask 15 :offset 0))
    ;; a texture with samples beside one without, of the same numeric type: two image types
    ("tld-2d-and-2dms" (isa.nvsass::tld :rd 4 :ra 0 :rb 2 :ttype 1 :lod 1 :mask 1 :offset 1)
                       (isa.nvsass::tld :rd 8 :ra 0 :rb 2 :ttype 1 :ms 1 :mask 1 :offset 0))
    ("txq-of-2dms" (isa.nvsass::tld :rd 4 :ra 0 :rb 2 :ttype 1 :ms 1 :mask 1 :offset 0)
                   (isa.nvsass::txq :rd 0 :ra 2 :offset 0 :mask 15 :query 1 :pred 7))))

(defun spvms-look (words n)
  "the MS of each image type that a sampled image has, in order, and of each OpImageFetch its operand: Sample, Lod 0
   where the level is the constant 0, or Lod"
  (let ((ms nil) (operands nil) (images nil) (zeros nil))
    (loop with at = 5 while (< at n)
          for op = (logand (aref words at) #xFFFF)
          do (cond ((= op (isa.spirv::spv-opcode OpTypeImage))
                    (push (list (aref words (+ at 1)) (aref words (+ at 6))) images))
                   ((and (= op (isa.spirv::spv-opcode OpConstant)) (= (aref words (+ at 3)) 0))
                    (push (aref words (+ at 2)) zeros))
                   ((= op (isa.spirv::spv-opcode OpImage))
                    (push (second (assoc (aref words (+ at 1)) images)) ms))
                   ((= op (isa.spirv::spv-opcode OpImageFetch))
                    (push (case (aref words (+ at 5))
                            (2 (if (member (aref words (+ at 6)) zeros) "Lod 0" "Lod"))
                            (#x40 "Sample")
                            (t (aref words (+ at 5))))
                          operands)))
             (incf at (ash (aref words at) -16)))
    (format nil "MS ~{~D~^ ~}, fetch ~{~A~^, ~}" (reverse ms) (reverse operands))))

(let ((x (make-spvms-xl)))
  (dolist (ms-images '(1 0))
    (dolist (p *spvms-programs*)
      (let ((prog (isa.nvsass::sm53-program (append (rest p) '((isa.nvsass::exit))))))
        (loop for (kind nk) in '(("float" 0) ("uint" 1) ("sint" 2))
              for name = (format nil "~A-~A-~A" (first p) kind (if (= ms-images 1) "samples" "one"))
              do (setf (spvms-stage x) 4 (spvms-unit-count x) 4 (spvms-ms-images x) ms-images)
                 (loop for w across prog for i from 0 do (setf (aref (spvms-code x) i) w))
                 (let ((n (spvms-translate x (length prog) 0 1)))
                   (when (= n 0) (error "~A: not translated: why ~D" name (spvms-why x)))
                   ;; the key names a numeric type for each of the units 0 to 3 from bit 32 on; 0 is a float texture's
                   (setq n (present:present-spv-adapt-interface (spvms-sh x) 4 (ash (* nk #x55) 32) 0 4 (spvms-words x) n))
                   (when (= n 0) (error "~A: not adapted" name))
                   (format t "~A: ~A~%" name (spvms-look (spvms-words x) n))
                   (when (boundp '*usseval-dir*)
                     (file-out-words (format nil "~A.spv" name) (spvms-words x) n))))))))
