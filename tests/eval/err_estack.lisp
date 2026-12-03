;; a closure's RETURN-FROM after its BLOCK ended: the block entry it kept outlived the stack's
(funcall (block b (lambda () (return-from b 1))))
