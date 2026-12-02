;; The watch on guest memory (watch.lisp): program A of schedprg.lisp under
;; a watch of its value word, which its main thread writes 20 times (each a
;; line with the thread and the pc of its store) next to the flag word, which
;; both threads write and no line shows; then an SPU's DMA put into a watched
;; quadword (a line with the SPU and the pc of its MFC command).
(in-package :sys.ps3.lv2)

(defparameter *cpu* (make-ppu))

;;; a PPU thread's stores
(sched-program *cpu* (prog-label main-a))
(watch-start (+ prog-data #x54) 4)
(sched-run *cpu* 1000000)
(check "A ran to its end under the watch" (list *sched-stop* (mem-read 64 (+ prog-data #x68))) (list sched-stop-exit 210))

;;; an SPU's DMA put
(defun spu-sym (x)
  (if (and (symbolp x) x (not (keywordp x))) (intern (symbol-name x) :isa.spu) x))

(let* ((ea (+ prog-data #x200))
       (words (isa.spu:spu-assemble
               (mapcar (lambda (x) (if (consp x) (mapcar #'spu-sym x) (spu-sym x)))
                       `((ila 1 #x100) (wrch 16 1) (il 2 0) (wrch 17 2)
                         (ilhu 3 ,(ash ea -16)) (iohl 3 ,(logand ea #xFFFF)) (wrch 18 3)
                         (il 4 16) (wrch 19 4) (il 5 0) (wrch 20 5) (il 6 #x20) (wrch 21 6)
                         (stop 0)))))
       (slot (spu-alloc spu-owner-none 0)))
  (loop for w in words for a from 0 by 4 do (spu-ls-put32 slot a w))
  (dotimes (i 4) (spu-ls-put32 slot (+ #x100 (* 4 i)) (+ #xA0A0A0A0 i)))
  (watch-start ea 16)
  (spu-go slot 0)
  (spu-tick 1000)
  (check "the SPU's put landed" (format nil "~8,'0X" (mem-read 32 (+ ea 12))) "A0A0A0A3")
  (watch-start 0 0))
