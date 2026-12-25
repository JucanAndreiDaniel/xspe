;;;; mdec.lisp - declarative MDEC commands, DEFUN-IN-PLACE expansion, quant/scale loads, macroblock decode & status.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ps1)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun expand-mdec-body (form)
    "Recursively expand DEFUN-IN-PLACE (:in-place) calls and core macros inside FORM."
    (cond ((atom form) form)
          ((eq (car form) 'quote) form)
          ((and (symbolp (car form)) (get (car form) :in-place))
           (expand-mdec-body (macroexpand-1 (cons (get (car form) :in-place) (cdr form)))))
          ((and (symbolp (car form)) (member (car form) '(saturate bit-field bit-at)))
           (expand-mdec-body (macroexpand-1 form)))
          (t (cons (expand-mdec-body (car form)) (expand-mdec-body (cdr form))))))

  (defun collect-opaque-mdec-calls (form)
    "Collect any unexpanded MDEC-* function call or RETURN-FROM remaining in FORM."
    (let ((bad nil))
      (labels ((walk (x)
                 (when (and (consp x) (not (eq (car x) 'quote)))
                   (let ((h (car x)))
                     (when (or (eq h 'return-from)
                               (and (symbolp h)
                                    (let ((s (symbol-name h)))
                                      (and (>= (length s) 5) (string= s "MDEC-" :end1 5)))))
                       (pushnew h bad)))
                   (walk (car x))
                   (walk (cdr x)))))
        (walk form)
        (nreverse bad)))))

(defun hash-mdec-out ()
  "Drain *MDEC-OUT* via MDEC-READ (#x820), returning (values count fnv1a-hash first-word last-word)."
  (let ((n (- *mdec-out-n* *mdec-out-pos*)) (h #x811C9DC5) (first 0) (last 0))
    (declare (type u32 n h first last))
    (dotimes (i n)
      (let ((w (mdec-read #x820)))
        (when (= i 0) (setq first w))
        (setq last w)
        (setq h (wrap 32 (* (logxor h (logand w #xFF)) #x01000193)))
        (setq h (wrap 32 (* (logxor h (logand (ash w -8) #xFF)) #x01000193)))
        (setq h (wrap 32 (* (logxor h (logand (ash w -16) #xFF)) #x01000193)))
        (setq h (wrap 32 (* (logxor h (logand (ash w -24) #xFF)) #x01000193)))))
    (values n h first last)))

(defun load-mdec-tables ()
  "Load standard PS1 quantisation (Y + colour) and identity-like IDCT scale tables via MDEC commands."
  (mdec-write #x824 #x80000000)          ; reset
  ;; MDEC(2) colour=1: 32 words (64 bytes Y quant + 64 bytes C quant)
  (mdec-write #x820 (command-word mdec quant (colour 1)))
  (dotimes (i 32)
    (let ((b0 (+ 2 (mod (* i 3) 13))) (b1 (+ 3 (mod (* i 5) 11)))
          (b2 (+ 4 (mod (* i 7) 17))) (b3 (+ 5 (mod (* i 11) 19))))
      (mdec-write #x820 (logior b0 (ash b1 8) (ash b2 16) (ash b3 24)))))
  ;; MDEC(3): 32 words (64 signed 16-bit IDCT scale entries, [PSXSPX] standard cosine matrix scaled by 2^14)
  (let ((row0 #(#x5A82 #x5A82 #x5A82 #x5A82 #x5A82 #x5A82 #x5A82 #x5A82
                #x7D8A #x6A6D #x471C #x18F8 #xE707 #xB8E3 #x9592 #x8275
                #x7641 #x30FB #xCF04 #x89BE #x89BE #xCF04 #x30FB #x7641
                #x6A6D #xE707 #x8275 #xB8E3 #x471C #x7D8A #x18F8 #x9592
                #x5A82 #xA57D #xA57D #x5A82 #x5A82 #xA57D #xA57D #x5A82
                #x471C #x8275 #x18F8 #x6A6D #x9592 #xE707 #x7D8A #xB8E3
                #x30FB #x89BE #x7641 #xCF04 #xCF04 #x7641 #x89BE #x30FB
                #x18F8 #xB8E3 #x6A6D #x8275 #x7D8A #x9592 #x471C #xE707)))
    (mdec-write #x820 (command-word mdec scale))
    (dotimes (i 32)
      (mdec-write #x820 (logior (aref row0 (* 2 i)) (ash (aref row0 (+ (* 2 i) 1)) 16))))))

(defmacro def-expanded-mdec-decode ()
  "Compile MDEC-DECODE's recursively :IN-PLACE-expanded body to verify macro expansion matches runtime."
  `(defun mdec-decode-expanded (depth signed bit15)
     (declare (type u32 depth signed bit15))
     ,(expand-mdec-body '(mdec-decode depth signed bit15))))
(def-expanded-mdec-decode)

(let ((*print-pretty* nil))
  ;; 1. Verify every MDEC DEFCOMMANDS instruction expands completely via DEFUN-IN-PLACE
  (dolist (insn (isa-insn-list 'mdec))
    (let* ((expanded (expand-mdec-body (insn-body insn)))
           (bad (collect-opaque-mdec-calls expanded)))
      (format t "expand ~(~A~): bad=~S~%" (insn-name insn) bad)
      (unless (null bad) (error "mdec: unexpanded calls in ~S: ~S" (insn-name insn) bad))))

  ;; 2. Command encoding, takes counts, status register flags & DMA requests, reset
  (mdec-write #x824 #x80000000)
  (mdec-write #x824 #x60000000)          ; enable DREQ0 (bit 30) and DREQ1 (bit 29)
  (let ((st-idle (mdec-read #x824)))
    (format t "takes: quant0=~D quant1=~D scale=~D decode12=~D~%"
            (mdec-takes (command-word mdec quant (colour 0)))
            (mdec-takes (command-word mdec quant (colour 1)))
            (mdec-takes (command-word mdec scale))
            (mdec-takes (command-word mdec decode (depth 2) (signed 0) (bit15 0) (words 12))))
    ;; Start a quant(colour=0) command and inspect status mid-transfer
    (mdec-write #x820 (command-word mdec quant (colour 0)))
    (let ((st-start (mdec-read #x824)))
      (dotimes (i 15) (mdec-write #x820 #x01020304))
      (let ((st-last (mdec-read #x824)))
        (mdec-write #x820 #x05060708)
        (let ((st-done (mdec-read #x824)))
          (format t "status: idle=~8,'0X start=~8,'0X last=~8,'0X done=~8,'0X iq0=~2,'0X iq63=~2,'0X~%"
                  st-idle st-start st-last st-done (aref *mdec-iq* 0) (aref *mdec-iq* 63))))))

  ;; 3. Load tables and decode macroblocks across all 4 depths, signed/unsigned, bit15, q=0, and #xFE00 padding
  (load-mdec-tables)
  (mdec-write #x824 #x60000000)

  ;; 4-bit and 8-bit monochrome (with #xFE00 leading pad, q=4 DC + AC run, and q=0 linear mode)
  (dolist (cfg '((0 0 "mono4-u") (0 1 "mono4-s") (1 0 "mono8-u") (1 1 "mono8-s")))
    (destructuring-bind (depth signed label) cfg
      ;; 3 words = 6 halfwords: FE00 (pad), DC (q=4, val=+20), AC (skip=1, val=-8), FE00 (EOB),
      ;; then second block with q=0 (linear) DC=+12, EOB
      (mdec-write #x820 (command-word mdec decode (depth depth) (signed signed) (bit15 0) (words 3)))
      (mdec-write #x820 (logior #xFE00 (ash (logior (ash 4 10) 20) 16)))
      (mdec-write #x820 (logior (logior (ash 1 10) (logand -8 #x3FF)) (ash #xFE00 16)))
      (mdec-write #x820 (logior 12 (ash #xFE00 16)))
      (let ((st-out (mdec-read #x824)))
        (multiple-value-bind (n h first last) (hash-mdec-out)
          (format t "~A: st=~8,'0X words=~D hash=~8,'0X first=~8,'0X last=~8,'0X cycles=~D~%"
                  label st-out n h first last *mdec-word-cycles*)))))

  ;; 24-bit (depth=2) and 15-bit (depth=3) colour macroblocks (Cr, Cb, Y1..Y4 with non-zero DC + AC)
  (dolist (cfg '((2 0 0 "rgb24-u") (2 1 0 "rgb24-s") (3 0 0 "rgb15-u-b0") (3 0 1 "rgb15-u-b1") (3 1 1 "rgb15-s-b1")))
    (destructuring-bind (depth signed bit15 label) cfg
      ;; 6 blocks x 2 words (DC + 2 ACs + EOB) = 12 words
      (mdec-write #x820 (command-word mdec decode (depth depth) (signed signed) (bit15 bit15) (words 12)))
      (dolist (blk '((#x1018 #x040A #x08F8 #xFE00)   ; Cr
                     (#x10F0 #x0406 #x0C04 #xFE00)   ; Cb
                     (#x0C20 #x040C #x08F4 #xFE00)   ; Y1
                     (#x0C10 #x04F8 #x0808 #xFE00)   ; Y2
                     (#x0CE8 #x0405 #x08FB #xFE00)   ; Y3
                     (#x0C08 #x0403 #x08FD #xFE00))) ; Y4
        (mdec-write #x820 (logior (first blk) (ash (second blk) 16)))
        (mdec-write #x820 (logior (third blk) (ash (fourth blk) 16))))
      (let ((st-out (mdec-read #x824)))
        (multiple-value-bind (n h first last) (hash-mdec-out)
          (format t "~A: st=~8,'0X words=~D hash=~8,'0X first=~8,'0X last=~8,'0X cycles=~D~%"
                  label st-out n h first last *mdec-word-cycles*)))))

  ;; Mid-macroblock EOF truncation: only Cr, Cb, Y1 supplied (no Y2..Y4) -> 0 words flushed
  (mdec-write #x820 (command-word mdec decode (depth 2) (signed 0) (bit15 0) (words 3)))
  (dotimes (i 3) (mdec-write #x820 #xFE001010))
  (format t "eof-trunc: out=~D empty=~D~%" *mdec-out-n* (bit-at (mdec-read #x824) 31))

  ;; Control bit 31 reset clears pending command and out FIFO while keeping new DMA enable bits
  (mdec-write #x820 (command-word mdec decode (depth 3) (signed 0) (bit15 0) (words 6)))
  (dotimes (i 6) (mdec-write #x820 #xFE000C10))
  (mdec-write #x824 #xA0000000)          ; reset + DREQ1 on, DREQ0 off
  (format t "after-reset: st=~8,'0X ctrl=~8,'0X out=~D need=~D~%"
          (mdec-read #x824) *mdec-ctrl* *mdec-out-n* *mdec-need*)

  ;; 4. Verify the recursively :IN-PLACE-expanded MDEC-DECODE body matches runtime MDEC-DECODE across all 4 depths
  (load-mdec-tables)
  (let ((sample '(#x040A1018 #xFE0008F8 #x040610F0 #xFE000C04
                  #x040C0C20 #xFE0008F4 #x04F80C10 #xFE000808
                  #x04050CE8 #xFE0008FB #x04030C08 #xFE0008FD))
        (mismatches 0))
    (dolist (cfg '((0 0 0) (1 1 0) (2 0 0) (3 0 1)))
      (destructuring-bind (depth signed bit15) cfg
        (loop for w in sample for i from 0 do (setf (aref *mdec-in* i) w))
        (setq *mdec-need* 12 *mdec-have* 12 *mdec-out-n* 0 *mdec-out-pos* 0 *mdec-dropped* 0)
        (mdec-decode depth signed bit15)
        (multiple-value-bind (n1 h1 f1 l1) (hash-mdec-out)
          (let ((c1 *mdec-word-cycles*))
            (setq *mdec-need* 12 *mdec-have* 12 *mdec-out-n* 0 *mdec-out-pos* 0 *mdec-dropped* 0)
            (mdec-decode-expanded depth signed bit15)
            (multiple-value-bind (n2 h2 f2 l2) (hash-mdec-out)
              (unless (and (= n1 n2) (= h1 h2) (= f1 f2) (= l1 l2) (= c1 *mdec-word-cycles*))
                (incf mismatches)
                (error "in-place expansion mismatch for ~S: (~D ~8,'0X) vs (~D ~8,'0X)" cfg n1 h1 n2 h2)))))))
    (format t "in-place-eval: depths=4 mismatches=~D~%" mismatches)))
