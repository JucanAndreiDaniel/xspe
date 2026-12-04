;; a closure's GO after its TAGBODY ended: the tag it kept is no longer active
(funcall (let ((f nil)) (tagbody (setq f (lambda () (go a))) a) f))
