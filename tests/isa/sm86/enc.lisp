;; SM86's scaffold: every encoding parses at 128 bits, its name is its own,
;; and it fixes the low 12 bits (the opcode and an ALU instruction's form,
;; sm86.decode); no semantics are written yet
(in-package :isa.sm86)

(let ((names (mapcar #'first (sm86-encodings))) (fails 0))
  (dolist (e (sm86-encodings))
    (let ((mask (parse-encoding (second e) 128)))
      (unless (= (ldb (byte 12 0) mask) #xFFF)
        (format t "~A does not fix bits 0-11~%" (first e))
        (incf fails))))
  (format t "~D encodings, ~D names~%" (length (sm86-encodings)) (length (remove-duplicates names)))
  (format t "iadd3-rr: ~A~%" (sm86-encoding 'iadd3-rr))
  (format t "~:[FAIL~;PASS~]~%" (and (= fails 0) (= (length names) (length (remove-duplicates names))))))
