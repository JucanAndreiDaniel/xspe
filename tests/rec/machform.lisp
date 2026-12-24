;;;; machform.lisp - what DEFINE-REC-MACHINE makes of two machines made up here (src/rec/guest.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Both run the Gekko and hold code in 1.5 MiB, no power of two. The blocks are made by hand, so the reference of a
;;;; block's code (HOST-CODE-RUN, HOST-CODE-RUN-CHAIN) runs them with no host code: which instructions of a block ran is
;;;; the machine's own, its step's body. The first machine's blocks do not link, as on IA-32, and one instruction takes
;;;; as long as another; the second's link, and each instruction takes its own time.

(defpackage :sys.made
  (:use :cl :core :isa.ppc))
(in-package :sys.made)

(define-code-watch :base 0 :bytes #x180000 :views (#x80000000))
(declaim (type u64 *now* *next-event* *insns* *limit*) (type u32 *fetched* *loaded* *word* *taken*))
(defparameter *now* 0)
(defparameter *next-event* 100000)
(defparameter *insns* 0)
(defparameter *limit* 0)
(defparameter *fetched* 1)
(defparameter *loaded* 0)
(defparameter *word* 0)
(defparameter *taken* 0 "the exceptions taken")

(defun one-timed (cpu each) (declare (type ppu cpu) (type u32 each)) (ppu-step cpu) (setq *now* (+ *now* each) *insns* (+ *insns* 1)) nil)
(defun one-costed (cpu) (declare (type ppu cpu)) (ppu-step cpu) (setq *insns* (+ *insns* 1)) nil)
(defun take (cpu) (declare (type ppu cpu)) (setq *taken* (+ *taken* 1)) (setf (ppu-exc cpu) 0) nil)
(defun charge (cpu) (declare (ignore cpu)) (setq *now* (+ *now* *fetched* *loaded*)) nil)
;; a fetch takes 2 cycles in the first 512 KiB, 3 beyond
(defun fetch-cycles (pc physical) (declare (type u32 pc physical) (ignore pc)) (if (< physical #x80000) 2 3))
(defun fetch-run-cycles (pc physical n) (declare (type u32 pc physical n) (ignore pc physical n)) 0)

;; the machine's memory is the first 1.5 MiB through both views, big-endian as the Gekko's
(defun isa.ppc:ppc-bus-fetch32 (ea) (declare (type u32 ea)) (mem-read 32 (logand ea #x1FFFFFF) :be))

(in-package :rec)

(defconstant +ibat1u+ 530)
(defvar *made-cpu* (isa.ppc::make-ppu))
(defun word (name &rest fields) (apply #'isa-encode 'isa.ppc::ppu (intern (symbol-name name) :isa.ppc) fields))
(defun rec-vaddr (insn cpu) (declare (ignore insn cpu)) 1)

(defun put-block (pc mask &rest words)
  "WORDS at PC, and the block of them, those of MASK native; the CPU before it, addresses translated by IBAT0"
  (let ((slot (rec-slot pc)))
    (loop for w in words for a from (logand pc #x1FFFFFF) by 4 do (mem-write 32 a w :be))
    (setf (aref *rec-tag* slot) (+ pc 1) (aref *rec-entry* slot) 64 (aref *rec-len* slot) (length words)
          (aref *rec-mask* slot) mask (aref *rec-cell* slot) +code-full+)
    (setf (aref (isa.ppc::ppu-spr *made-cpu*) 528) #x800001FF (aref (isa.ppc::ppu-spr *made-cpu*) 529) 2
          (isa.ppc::ppu-msr *made-cpu*) #x20 (isa.ppc::ppu-pc *made-cpu*) pc (isa.ppc::ppu-npc *made-cpu*) pc
          (isa.ppc::ppu-exc *made-cpu*) 0 (aref (isa.ppc::ppu-gpr *made-cpu*) 3) 0)
    slot))

(defun ran (what n)
  (format t "~A: ~D ran, r3 ~D, on at ~8,'0X, exception ~D~%" what n (aref (isa.ppc::ppu-gpr *made-cpu*) 3)
          (wrap 32 (isa.ppc::ppu-pc *made-cpu*)) (isa.ppc::ppu-exc *made-cpu*)))

(defmacro try-blocks (run)
  "the same three blocks in each machine, RUN their entry's run: only what BAT-READS names ends one early"
  `(let ((add (word 'addi :rt 3 :ra 3 :si 1)))
     (put-block #x80001000 0 add add add add)
     (ran "four ADDIs" ,run)
     (put-block #x80002000 0 add (word 'mtspr :rs 4 :spr (logior (ash (logand +ibat1u+ 31) 5) (ash +ibat1u+ -5))) add add)
     (ran "ADDI, MTSPR of an IBAT, two ADDIs" ,run)
     (put-block #x80003000 0 add (word 'mtmsr :rs 4) add add)
     (ran "ADDI, MTMSR, two ADDIs" ,run)))

;; what may change what BAT-READS reads, by the instructions' own descriptions
(format t "leave their block:~{ ~A~}~%"
        (mapcar #'insn-name (rec-writers-of 'isa.ppc::ppu (append (isa.ppc::bat-reads 1 'cpu) (isa.ppc::bat-reads 0 'cpu)))))

(define-rec-machine :sys.made isa.ppc::ppu
  :step isa.ppc::ppu-step :steps made-timed :insns sys.made::*insns* :takes sys.made::take
  :clock (:one sys.made::one-timed :each each :now sys.made::*now* :next-event sys.made::*next-event* :limit sys.made::*limit*
          :links nil)
  :translate (:by isa.ppc:ppc-translate :reads isa.ppc::bat-reads :grain #x20000))
(format t "blocks that do not link~%")
(try-blocks (host-code-run 64 *made-cpu*))

(define-rec-machine :sys.made isa.ppc::ppu
  :step isa.ppc::ppu-step :steps made-costed :insns sys.made::*insns* :takes sys.made::take
  :costs (:one sys.made::one-costed :now sys.made::*now* :next-event sys.made::*next-event*
          :fetch (sys.made::fetch-cycles sys.made::fetch-run-cycles 3) :load 6
          :record (sys.made::*fetched* sys.made::*loaded* sys.made::*word*) :charge sys.made::charge)
  :inside (:below #xC0000000 :mask #x1FFFFFFF :ranges ((0 #x180000)))
  :translate (:by isa.ppc:ppc-translate :reads isa.ppc::bat-reads :grain #x20000))
(format t "blocks that link, each instruction its own time~%")
(try-blocks (host-code-run-chain 64 *made-cpu* 1000))

(defun charge-block (pc)
  "the block of two ADDIs at PC as native code ran it: the time charged, and the word of the last one as the step leaves it"
  (let ((add (word 'addi :rt 3 :ra 3 :si 1)) (at sys.made::*now*))
    (rec-acc-block (put-block pc 3 add (+ add (logand (ash pc -12) #xFFF))) 0)
    (setq *rec-acc* 0)
    (rec-account 2)
    (format t "~8,'0X: ~D cycles, the last word ~8,'0X~%" pc (- sys.made::*now* at) sys.made::*word*)))
;; each bit of an address in the 1.5 MiB counts, bit 19 too
(dolist (pc '(#x80004000 #x80080000 #x80104000 #x8017F000)) (charge-block pc))
