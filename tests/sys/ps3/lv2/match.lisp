;; PPU functions found in module code by their words (:via :match), hooked by
;; code alone, and verified before every use (src/sys/ps3/lv2/match.lisp).
(in-package :sys.ps3.lv2)

(hle-reset)

;; 1. Platform vias, installs, and core:hook declarations
(check "ps3 vias" *ps3-vias* '(:import :match))
(check "ps3 installs" *ps3-installs* '(:thunk))
(dolist (name '("ppu_bzero" "ppu_memset" "ppu_memcpy" "ppu_strlen"))
  (let ((d (second (assoc name *hook-decls* :test #'string=))))
    (check (format nil "decl ~A abi/via/install" name)
           (list (getf d :abi) (getf d :via) (getf d :install))
           '(:ppc64-elf :match :thunk))))

;; 2. Plant known PPU functions inside other synthetic module code, along with
;;    near-miss decoys (mismatched register capture and wrong instruction).
(defparameter *mod-base* #x40000)

(defun write-words (ea words)
  (loop for w in words for a from ea by 4 do (mem-write 32 a w))
  (+ ea (* 4 (length words))))

(let* ((a *mod-base*)
       ;; Leading unrelated PPU code
       (a (write-words a (ppu-assemble '((nop) (addi 3 3 1) (mr 4 3) (blr)) a)))
       ;; Decoy 1: bzero with mismatched register capture (li r8,0 then stbu r9,1(r7))
       (decoy1 a)
       (a (write-words a (ppu-assemble
                           '((cmplwi 4 0) (beqlr) (mtctr 4)
                             (addi 7 3 -1) (li 8 0)
                             loop1 (stbu 9 1 7) (bdnz loop1) (blr)) a)))
       ;; Planted ppu_bzero (32-bit compare, scratch r9/r10)
       (addr-bzero a)
       (a (write-words a (ppu-assemble
                           '((cmplwi 4 0) (beqlr) (mtctr 4)
                             (addi 9 3 -1) (li 10 0)
                             loop2 (stbu 10 1 9) (bdnz loop2) (blr)) a)))
       ;; Padding code between functions
       (a (write-words a (ppu-assemble '((li 5 42) (add 3 3 5) (blr)) a)))
       ;; Planted ppu_memset (64-bit compare cmpldi, scratch r11)
       (addr-memset a)
       (a (write-words a (ppu-assemble
                           '((cmpldi 5 0) (beqlr) (mtctr 5)
                             (addi 11 3 -1)
                             loop3 (stbu 4 1 11) (bdnz loop3) (blr)) a)))
       ;; Decoy 2: strlen with addi instead of subf (wrong instruction)
       (decoy2 a)
       (a (write-words a (ppu-assemble
                           '((addi 8 3 -1)
                             loop4 (lbzu 9 1 8) (cmpwi 9 0) (bne loop4)
                             (addi 3 8 0) (blr)) a)))
       ;; Aliasing decoys: valid opcode/capture-equality patterns whose registers alias
       ;; r0, each other, or live argument/return registers — must all be rejected!
       (decoy-bz-r0 a)
       (a (write-words a (ppu-assemble
                           '((cmplwi 4 0) (beqlr) (mtctr 4)
                             (addi 0 3 -1) (li 10 0)
                             lbz0 (stbu 10 1 0) (bdnz lbz0) (blr)) a)))
       (decoy-bz-same a)
       (a (write-words a (ppu-assemble
                           '((cmplwi 4 0) (beqlr) (mtctr 4)
                             (addi 9 3 -1) (li 9 0)
                             lbz1 (stbu 9 1 9) (bdnz lbz1) (blr)) a)))
       (decoy-ms-r3 a)
       (a (write-words a (ppu-assemble
                           '((cmplwi 5 0) (beqlr) (mtctr 5)
                             (addi 3 3 -1)
                             lms3 (stbu 4 1 3) (bdnz lms3) (blr)) a)))
       (decoy-ms-r4 a)
       (a (write-words a (ppu-assemble
                           '((cmplwi 5 0) (beqlr) (mtctr 5)
                             (addi 4 3 -1)
                             lms4 (stbu 4 1 4) (bdnz lms4) (blr)) a)))
       (decoy-mc-same a)
       (a (write-words a (ppu-assemble
                           '((cmplwi 5 0) (beqlr) (mtctr 5)
                             (addi 6 3 -1) (addi 6 4 -1)
                             lmc0 (lbzu 8 1 6) (stbu 8 1 6) (bdnz lmc0) (blr)) a)))
       (decoy-mc-r3 a)
       (a (write-words a (ppu-assemble
                           '((cmplwi 5 0) (beqlr) (mtctr 5)
                             (addi 3 3 -1) (addi 7 4 -1)
                             lmc1 (lbzu 8 1 7) (stbu 8 1 3) (bdnz lmc1) (blr)) a)))
       (decoy-mc-tmp a)
       (a (write-words a (ppu-assemble
                           '((cmplwi 5 0) (beqlr) (mtctr 5)
                             (addi 6 3 -1) (addi 7 4 -1)
                             lmc2 (lbzu 7 1 7) (stbu 7 1 6) (bdnz lmc2) (blr)) a)))
       (decoy-sl-ch3 a)
       (a (write-words a (ppu-assemble
                           '((addi 10 3 -1)
                             lsl3 (lbzu 3 1 10) (cmpwi 3 0) (bne lsl3)
                             (subf 3 3 10) (blr)) a)))
       (decoy-sl-same a)
       (a (write-words a (ppu-assemble
                           '((addi 10 3 -1)
                             lsl4 (lbzu 10 1 10) (cmpwi 10 0) (bne lsl4)
                             (subf 3 3 10) (blr)) a)))
       ;; Planted ppu_memcpy (scratch r6/r7/r8)
       (addr-memcpy a)
       (a (write-words a (ppu-assemble
                           '((cmplwi 5 0) (beqlr) (mtctr 5)
                             (addi 6 3 -1) (addi 7 4 -1)
                             loop5 (lbzu 8 1 7) (stbu 8 1 6) (bdnz loop5) (blr)) a)))
       ;; Planted ppu_strlen (scratch r10/r11)
       (addr-strlen a)
       (a (write-words a (ppu-assemble
                           '((addi 10 3 -1)
                             loop6 (lbzu 11 1 10) (cmpwi 11 0) (bne loop6)
                             (subf 3 3 10) (blr)) a)))
       ;; Trailing unrelated code
       (a (write-words a (ppu-assemble '((li 3 0) (blr)) a)))
       (mod-bytes (- a *mod-base*))
       (want-addrs (list addr-bzero addr-memset addr-memcpy addr-strlen))
       (alias-decoys (list decoy-bz-r0 decoy-bz-same decoy-ms-r3 decoy-ms-r4
                           decoy-mc-same decoy-mc-r3 decoy-mc-tmp decoy-sl-ch3 decoy-sl-same)))

  ;; 3. All three matcher modes (tree+shifts, naive, tree) agree on the same raw hits;
  ;;    filtering through PS3-MATCH-REGS-OK leaves only the 4 valid sites.
  (dolist (mode '(0 1 2))
    (let* ((n (ps3-sigmatch-scan *mod-base* mod-bytes mode))
           (got (loop for i below n
                      when (= (ps3-match-regs-ok (aref *ps3-sigmatch-hit-pat* i)
                                                 (aref *ps3-sigmatch-hit-addr* i)) 1)
                        collect (aref *ps3-sigmatch-hit-addr* i))))
      (check (format nil "sigmatch mode ~D hits" mode) got want-addrs)))

  ;; 4. Scan and install traps; decoys (including all aliasing decoys) remain untouched; re-scan is idempotent
  (let ((decoy1-w0 (mem-read 32 decoy1))
        (decoy2-w0 (mem-read 32 decoy2))
        (alias-w0 (mapcar (lambda (ea) (mem-read 32 ea)) alias-decoys)))
    (check "hle-match-scan installs 4" (hle-match-scan *mod-base* mod-bytes) 4)
    (check "hle-match-scan idempotent" (hle-match-scan *mod-base* mod-bytes) 0)
    (check "high-end scan no u32 wrap" (hle-match-scan #xFFFFFFFE 8) 0)
    (check "decoy 1 untouched" (mem-read 32 decoy1) decoy1-w0)
    (check "decoy 2 untouched" (mem-read 32 decoy2) decoy2-w0)
    (check "aliasing decoys untouched"
           (mapcar (lambda (ea) (mem-read 32 ea)) alias-decoys)
           alias-w0)
    (dolist (ea want-addrs)
      (check (format nil "trapped ~X" ea) (>= (hle-trap-index (mem-read 32 ea)) +hle-match-trap-base+) t)))

  ;; Helper: call guest address EA with r3..r5 and run up to LIMIT steps until LR reached -> (values r3 steps)
  (flet ((call-guest (ea r3 &optional (r4 0) (r5 0) (limit 200))
           (let ((cpu (make-cpu :lr #x10000)))
             (setf (ppu-pc cpu) ea
                   (aref (ppu-gpr cpu) 3) r3
                   (aref (ppu-gpr cpu) 4) r4
                   (aref (ppu-gpr cpu) 5) r5)
             (let ((steps 0))
               (loop while (and (/= (ppu-pc cpu) #x10000) (< steps limit))
                     do (ppu-step cpu) (incf steps))
               (values (aref (ppu-gpr cpu) 3) steps)))))

    ;; 5. Invoke each planted function by address alone (no symbols, no imports)
    (let ((buf1 #x50000) (buf2 #x50100) (str #x50200))
      ;; ppu_memset(buf1, #x5A, 12) -> returns buf1 in 1 step
      (multiple-value-bind (res steps) (call-guest addr-memset buf1 #x5A 12)
        (check "memset ret/steps" (list res steps) (list buf1 1))
        (check "memset bytes" (loop for i below 12 collect (mem-read 8 (+ buf1 i)))
               (make-list 12 :initial-element #x5A)))
      ;; ppu_memcpy(buf2, buf1, 12) -> returns buf2 in 1 step
      (multiple-value-bind (res steps) (call-guest addr-memcpy buf2 buf1 12)
        (check "memcpy ret/steps" (list res steps) (list buf2 1))
        (check "memcpy bytes" (loop for i below 12 collect (mem-read 8 (+ buf2 i)))
               (make-list 12 :initial-element #x5A)))
      ;; ppu_memcpy overlapping forward copy (dst = src + 1): must match forward lbzu/stbu run-fill, not memmove
      (let ((ov #x50300))
        (mem-write 8 ov #xAB)
        (loop for i from 1 below 8 do (mem-write 8 (+ ov i) i))
        (multiple-value-bind (res steps) (call-guest addr-memcpy (+ ov 1) ov 7)
          (check "memcpy overlap ret/steps" (list res steps) (list (+ ov 1) 1))
          (check "memcpy overlap forward bytes" (loop for i below 8 collect (mem-read 8 (+ ov i)))
                 (make-list 8 :initial-element #xAB))))
      ;; ppu_bzero(buf2 + 4, 4) -> zeroes middle 4 bytes in 1 step
      (multiple-value-bind (res steps) (call-guest addr-bzero (+ buf2 4) 4)
        (declare (ignore res))
        (check "bzero steps" steps 1)
        (check "bzero bytes" (loop for i below 12 collect (mem-read 8 (+ buf2 i)))
               '(#x5A #x5A #x5A #x5A 0 0 0 0 #x5A #x5A #x5A #x5A)))
      ;; ppu_strlen("abcdefg") -> 7 in 1 step
      (poke-string str "abcdefg")
      (multiple-value-bind (res steps) (call-guest addr-strlen str)
        (check "strlen ret/steps" (list res steps) '(7 1)))
      (check "matched call count" *hle-match-calls* 5)
      (check "rejected count before overwrite" *hle-match-rejected* 0)

      ;; 5b. Matched trap disassembly via HLE-WRITE-INSN and save-state match-table hash check
      (format t "trap insn: ")
      (hle-write-insn (mem-read 32 addr-memset))
      (format t "~%")
      (check "match state hash matches" (hle-state-match-check) 0)
      (hle-state-before-load)
      (setf (aref *hle-table* 0) hle-function-count
            (aref *hle-table* 1) hle-table-hash
            (aref *hle-match-table* 0) hle-match-pattern-count
            (aref *hle-match-table* 1) (logxor hle-match-table-hash 1))
      (check "match state hash mismatch refused" (hle-state-after-load 0) -4)
      (setf (aref *hle-match-table* 0) hle-match-pattern-count
            (aref *hle-match-table* 1) hle-match-table-hash)
      (check "match state hash restored ok" (hle-state-after-load 0) 0)

      ;; 6. Pre-use verification: overwrite word 1..2 of planted ppu_strlen after scan;
      ;;    next call rejects the site, restores word 0, and executes the modified guest code
      (let ((patch (ppu-assemble '((li 3 77) (blr)) (+ addr-strlen 4))))
        (mem-write 32 (+ addr-strlen 4) (first patch))
        (mem-write 32 (+ addr-strlen 8) (second patch)))
      (multiple-value-bind (res steps) (call-guest addr-strlen str)
        (check "overwritten site falls back to guest" res 77)
        (check "overwritten site ran restored+patched words" (> steps 1) t)
        (check "rejected count incremented" *hle-match-rejected* 1)
        (check "matched call count unchanged" *hle-match-calls* 5)
        (check "entry word restored (not a trap)" (< (hle-trap-index (mem-read 32 addr-strlen)) 0) t))

      ;; 7. Unmap restores remaining sites so guest code runs directly
      (hle-match-unmap *mod-base* mod-bytes)
      (check "unmapped memset entry restored" (< (hle-trap-index (mem-read 32 addr-memset)) 0) t)
      (multiple-value-bind (res steps) (call-guest addr-memset buf1 #x3C 8)
        (check "unmapped memset runs guest loop" (list res (> steps 5)) (list buf1 t))
        (check "unmapped memset bytes" (loop for i below 8 collect (mem-read 8 (+ buf1 i)))
               (make-list 8 :initial-element #x3C))
        (check "matched call count still 5" *hle-match-calls* 5)))))
