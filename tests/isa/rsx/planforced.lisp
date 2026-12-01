;; The RSX's formats whose plans the spec's limits leave out (BC textures, the
;; D24S8 depth surface), planned with a device's support forced in
;; (tests/vk/forced-bc-d24s8.lisp)
(in-package :isa.rsx)

(dolist (u '((:texture "RSX-TEX-DXT1") (:texture "RSX-TEX-DXT23") (:texture "RSX-TEX-DXT45")
             (:depth "RSX-SURF-Z24S8")))
  (let* ((use (first u))
         (g (find (second u) (isa.vk::vk-guest-formats use) :key (lambda (f) (symbol-name (isa.vk::tf-name f)))
                  :test #'string=))
         (p (isa.vk::vk-plan g use)))
    (format t "~(~A~) ~(~A~) -> ~A~%" use (second u)
            (if p
                (format nil "~A ~(~S~) cost ~A" (isa.vk::tf-name (getf p :host)) (getf p :transform)
                        (isa.vk::texfmt-cost p))
                "none"))))
