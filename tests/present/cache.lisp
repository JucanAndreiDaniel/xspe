;; the presenter's pipeline cache: 1024 pipelines; a pipeline put out of it
;; is kept until the next frame begins (the GPU may still run it), then
;; destroyed; a frame that put out every slot takes no more

(in-package :present)

(setq *print-pretty* nil)
(defvar *p* (make-present))
(dotimes (i (present-pipelines)) (present-pipeline-store *p* (+ 1 i) (+ #x1000 i)))
(format t "full: ~D cached, ~D retired, room ~A~%" (pr-pipe-count *p*) (pr-pipe-retired-count *p*)
        (present-pipeline-room-p *p*))
(present-pipeline-store *p* 5000 #x9000)
(present-pipeline-store *p* 5001 #x9001)
(format t "two more: ~D cached, ~D retired (~X ~X), slots 0 and 1 hold ~D ~D~%" (pr-pipe-count *p*)
        (pr-pipe-retired-count *p*) (aref (pr-pipe-retired *p*) 0) (aref (pr-pipe-retired *p*) 1)
        (aref (pr-pipe-key *p*) 0) (aref (pr-pipe-key *p*) 1))
(present-destroy-retired *p*)
(format t "the next frame: ~D retired~%" (pr-pipe-retired-count *p*))
(dotimes (i (present-pipelines)) (present-pipeline-store *p* (+ 6000 i) (+ #xA000 i)))
(format t "a frame that put out every slot: ~D retired, room ~A~%" (pr-pipe-retired-count *p*)
        (present-pipeline-room-p *p*))
