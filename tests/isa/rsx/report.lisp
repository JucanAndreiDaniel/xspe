;; occlusion queries and reports (GET_REPORT): a 16-byte report at the
;; report location, local or main; type 1 answers every sample of the
;; surface, the others 0 (after util.lisp)

(in-package :isa.rsx)

(defparameter *source*
  `((NV4097_SET_SURFACE_CLIP_HORIZONTAL ,(ash 1280 16) ,(ash 720 16))
    (NV4097_SET_CONTEXT_DMA_REPORT #x66626660)
    (NV4097_CLEAR_REPORT_VALUE 1)
    (NV4097_SET_ZPASS_PIXEL_COUNT_ENABLE 1)
    (NV4097_GET_REPORT ,(logior (ash 1 24) #x20))               ; an occlusion query's result
    (NV4097_GET_REPORT ,(logior (ash 2 24) #x30))               ; a ZCULL statistic
    (NV4097_SET_CONTEXT_DMA_REPORT #xBAD68000)                  ; the reports in main memory
    (NV4097_GET_REPORT ,(logior (ash 1 24) #x40))
    (NV4097_SET_CONTEXT_DMA_REPORT #x12345678)                  ; no such location: nothing written
    (NV4097_GET_REPORT ,(logior (ash 1 24) #x50))
    done
    (:jump done)))
(defparameter *commands* (rsx-assemble #x1000 *source*))
(defun at (label) (cdr (assoc label (rsx-assemble-labels #x1000 *source*))))

(defvar *rsx* (new-rsx))
(load-commands #x1000 *commands*)
(dotimes (i 16) (mem-write 32 (+ +labels+ #x1400 #x20 (* 4 i)) #xAAAAAAAA))
(mem-write 32 (+ +io-base+ #x0E000048) #xAAAAAAAA)
(set-put (at 'done)) (run *rsx*)
(let ((local (+ +labels+ #x1400)) (main (+ +io-base+ #x0E000000)))
  (format t "query: time ~:[0~;> 0~] value ~D pad ~D~%" (> (mem-read 64 (+ local #x20)) 0)
          (mem-read 32 (+ local #x28)) (mem-read 32 (+ local #x2C)))
  (format t "statistic: value ~D; main memory query: value ~D~%" (mem-read 32 (+ local #x38)) (mem-read 32 (+ main #x48)))
  (format t "unknown location: untouched ~X~%" (mem-read 32 (+ local #x58))))
