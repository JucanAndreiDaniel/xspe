;; rec_spuvecf: isel's SPU tilings are the single-precision instructions
;; alone, so that rec_spuvec's glue makes their emitters and no others.
(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (setq *spu-x86-tilings* (spu-x86-search (list 'isa.spu::fm 'isa.spu::fa 'isa.spu::fs 'isa.spu::fma 'isa.spu::fms
                                                 'isa.spu::fnms))))
