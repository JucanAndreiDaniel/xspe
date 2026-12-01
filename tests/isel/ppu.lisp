;; PPU -> x86-64: covering each single-result PPU instruction with x86-64 forms,
;; cheapest first (znver4 by default), each covering checked against the PPU
(in-package :isel)
(print-ppu-x86 8)
;; a form is no tile when its destination is left as it was or it writes a
;; register it does not name: the one-operand IMUL writes RDX:RAX, not its r/m
(format t "one-operand IMUL r/m64 as a tile: ~S~%"
        (and (find 'isa.x86::imul.r/m64 (x86-tiles) :key (lambda (tl) (getf tl :op))) t))
