;; A host by its registered name (DEFINE-ISEL-HOST) is the table that its own function gives: as many tiles, an
;; addition covered at the same cost by the same instruction, and HOST-FLAG-MODEL / HOST-COUNT answering for each.
(in-package :isel)

(let ((*print-pretty* nil))
  (loop for (name table kind . sum) in `((:pru ,(pru-host) :i64 wrap 32 (+ (:reg a) (:reg b)))
                                         (:ft32 ,(ft32-host) :i64 wrap 32 (+ (:reg a) (:reg b)))
                                         (:mep ,(mep-host) :i64 wrap 32 (+ (:reg a) (:reg b)))
                                         (:ip2k ,(ip2k-host) :w wrap 8 (+ (:rf isa.ip2k::w) 1))
                                         (:ceva ,(ceva-host) :a0 wrap 16 (+ (:rf isa.ceva::a0) 1)))
        do (flet ((tried (host)
                    (with-isel-host (host)
                      (multiple-value-bind (cost plan) (cover (simp sum) kind nil (make-hash-table :test 'equal))
                        (format nil "~D tiles, ~S at ~A" (length (funcall (getf host :tiles))) plan cost)))))
             (let ((one (tried table)) (other (tried (isel-host name))) (fm (host-flag-model name)))
               (format t "~(~A~): ~A; by its name ~A; flag-model gpr=~D flags=~(~A~) unified=~(~A~) carry=~S count=~D~%"
                       name one (if (string= one other) "the same" other) (getf fm :gpr-width)
                       (getf fm :has-flags-p) (getf fm :unified-cc-p) (getf fm :hw-carry-widths)
                       (host-count fm 1))))))
