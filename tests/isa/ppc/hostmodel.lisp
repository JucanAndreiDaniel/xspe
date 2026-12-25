;; Same-ISA / different-model PowerPC: a 32-bit Broadway guest (on PPU, with bus)
;; alongside a 64-bit Cell host (on PPU-CELL, flat memory, no filtering of either ISA).
(in-package :isa.ppc)

(flet ((has (isa name) (if (gethash name (core::isa-insns-by-name (find-isa isa))) "defined" "absent")))
  (let ((guest 'ppu)
        (host (ppu-host-isa)))
    (format t "guest ~(~A~) model ~(~A~) xlen ~D~%" guest (isa-model guest) (model-prop (isa-model guest) :xlen))
    (format t "host ~(~A~) model ~(~A~) xlen ~D~%" host (isa-model host) (model-prop (isa-model host) :xlen))
    (format t "guest insns: ps_add ~A, fsqrt ~A, ld ~A, vaddubm ~A~%"
            (has guest 'ps_add) (has guest 'fsqrt) (has guest 'ld) (has guest 'vaddubm))
    (format t "host insns: ps_add ~A, fsqrt ~A, ld ~A, vaddubm ~A~%"
            (has host 'ps_add) (has host 'fsqrt) (has host 'ld) (has host 'vaddubm))
    (let ((*isa-context* guest))
      (format t "guest mem: bus ~(~A~), width ~D~%"
              (core::mem-bus (core::find-mem 'ppu) nil)
              (core::mem-addr-width (core::find-mem 'ppu) nil)))
    (let ((*isa-context* host))
      (format t "host mem: bus ~(~A~), width ~D~%"
              (core::mem-bus (core::find-mem 'ppu) nil)
              (core::mem-addr-width (core::find-mem 'ppu) nil)))
    (format t "cost fsqrt: ~(~A~)~%" (ppc-insn-class 'fsqrt))
    (format t "host tiles: fsqrt ~A, ld ~A, vmx ~A~%"
            (if (isel::ppc-tile-of host 'fsqrt) "ok" "missing")
            (if (isel::ppc-tile-of host 'ld) "ok" "missing")
            (if (> (length (isel::vmx-vec-tiles)) 1) "ok" "missing"))))
