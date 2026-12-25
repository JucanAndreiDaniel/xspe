;; ELF loader integration for :via :match: a synthetic PPU executable with no
;; symbols and no NID imports plants known routines inside its text segment;
;; LDR-LOAD-ELF scans executable PT_LOAD segments and hooks them by code alone.
(in-package :sys.ps3.loader)

(sys.ps3.lv2:hle-reset)

(defun match-elf-program ()
  '(main
    (mflr 28)
    ;; buf = 0x20000; fill 8 bytes with 0x41 ('A'), then NUL-terminate and call strlen
    (lis 3 2) (li 4 #x41) (li 5 8)
    (bl fn_memset)
    (mr 30 3)                        ; r30 = 0x20000
    (li 6 0) (stb 6 8 30)            ; buf[8] = 0
    (mr 3 30)
    (bl fn_strlen)
    (mr 31 3)                        ; r31 = 8
    (mtlr 28)
    (blr)
    ;; surrounding filler
    (nop) (li 9 123) (blr)
    ;; planted ppu_memset (scratch r9)
    fn_memset
    (cmplwi 5 0) (beqlr) (mtctr 5)
    (addi 9 3 -1)
    l_ms (stbu 4 1 9) (bdnz l_ms) (blr)
    ;; surrounding filler
    (nop) (addi 8 8 1) (blr)
    ;; planted ppu_strlen (scratch r10/r11)
    fn_strlen
    (addi 10 3 -1)
    l_sl (lbzu 11 1 10) (cmpwi 11 0) (bne l_sl)
    (subf 3 3 10) (blr)))

(defun make-match-elf (ea)
  "write a minimal PPU ELF64 at EA (no symbols, no imports) -> size"
  (let* ((words (ppu-assemble (match-elf-program) #x10200))
         (text-sz (* 4 (length words)))
         (data-off (+ #x200 text-sz))
         (total (+ data-off #x90)))
    (loop for i below total do (w8 (+ ea i) 0))
    ;; ELF64 big-endian header, ET_EXEC, EM_PPC64, 2 PT_LOAD segments
    (w32 ea #x7F454C46) (w8 (+ ea 4) 2) (w8 (+ ea 5) 2) (w8 (+ ea 6) 1) (w8 (+ ea 7) #x66)
    (w16 (+ ea 16) 2) (w16 (+ ea 18) 21) (w32 (+ ea 20) 1) (w64 (+ ea 24) #x20080)
    (w64 (+ ea 32) #x40) (w64 (+ ea 40) 0) (w16 (+ ea 52) #x40) (w16 (+ ea 54) #x38)
    (w16 (+ ea 56) 2) (w16 (+ ea 58) #x40)
    ;; PT_LOAD 0: executable text (PF_R | PF_X = 5) at 0x10200
    (put-phdr (+ ea #x40) 1 5 #x200 #x10200 text-sz text-sz)
    ;; PT_LOAD 1: writable data (PF_R | PF_W = 6) at 0x20000 (contains OPD at 0x20080)
    (put-phdr (+ ea #x78) 1 6 data-off #x20000 #x90 #x1000)
    ;; text words
    (loop for w in words for a from (+ ea #x200) by 4 do (w32 a w))
    ;; entry OPD at 0x20080: {0x10200, 0x28000}
    (w32 (+ ea data-off #x80) #x10200)
    (w32 (+ ea data-off #x84) #x28000)
    total))

(let ((sz (make-match-elf #x53000000))
      (mle (prx-mle-p)))
  (check "load match elf" (ldr-load-elf #x53000000 sz) ldr-ok)
  (check "imports none" *elf-imports* 0)
  (check "matched sites installed" sys.ps3.lv2::*hle-match-count* (if mle 0 2)))

(let ((cpu (make-ppu))
      (mle (prx-mle-p)))
  (setf (ppu-pc cpu) #x10200
        (ppu-lr cpu) #x1F000
        (aref (ppu-gpr cpu) 1) #xD0010000)
  (let ((steps 0))
    (loop while (and (/= (ppu-pc cpu) #x1F000) (< steps 200))
          do (ppu-step cpu) (incf steps))
    (check "main finished" (ppu-pc cpu) #x1F000)
    (check "memset ptr" (aref (ppu-gpr cpu) 30) #x20000)
    (check "strlen len" (aref (ppu-gpr cpu) 31) 8)
    (check "buffer filled" (peek-string #x20000 8) "AAAAAAAA")
    (check "matched calls executed" sys.ps3.lv2::*hle-match-calls* (if mle 0 2))))

;; PRX load / call / unload (hle-match-unmap) integration, guarded by XSPE_MODE=mle
(defun make-match-prx (ea)
  "write a minimal PRX (ET_SCE_PRX = 0xFFA4) with a planted ppu_memset -> size"
  (let* ((words (ppu-assemble
                  '((cmplwi 5 0) (beqlr) (mtctr 5)
                    (addi 9 3 -1)
                    l_pms (stbu 4 1 9) (bdnz l_pms) (blr))
                  0))
         (info-off #x40)
         (seg-sz #x80)
         (total (+ #x100 seg-sz)))
    (loop for i below total do (w8 (+ ea i) 0))
    ;; ELF64 BE header, ET_SCE_PRX = 0xFFA4, EM_PPC64, 1 PT_LOAD segment
    (w32 ea #x7F454C46) (w8 (+ ea 4) 2) (w8 (+ ea 5) 2) (w8 (+ ea 6) 1) (w8 (+ ea 7) #x66)
    (w16 (+ ea 16) #xFFA4) (w16 (+ ea 18) 21) (w32 (+ ea 20) 1)
    (w64 (+ ea 32) #x40) (w16 (+ ea 52) #x40) (w16 (+ ea 54) #x38) (w16 (+ ea 56) 1)
    ;; PT_LOAD 0: executable text (PF_R | PF_X = 5), paddr = info offset
    (put-phdr (+ ea #x40) 1 5 #x100 0 seg-sz seg-sz)
    (w64 (+ ea #x40 24) (+ #x100 info-off)) ; p_paddr points to module_info in file
    ;; text words at file 0x100
    (loop for w in words for a from (+ ea #x100) by 4 do (w32 a w))
    ;; minimal prx-module-info at file 0x140: name "matchPrx"
    (loop for ch across "matchPrx" for a from (+ ea #x100 info-off 4) do (w8 a (char-code ch)))
    total))

(let* ((mle (prx-mle-p))
       (prx-ea #x53100000)
       (prx-sz (make-match-prx prx-ea))
       (slot 0))
  (check "load match prx" (prx-load-image prx-ea prx-sz slot) cell_ok)
  (let ((seg-base (aref *prx-seg* (* slot prx-seg-max)))
        (seg-size (aref *prx-seg-size* (* slot prx-seg-max))))
    (check "prx matched sites" sys.ps3.lv2::*hle-match-count* (if mle 0 3))
    (check "prx entry trapped iff hle" (>= (hle-trap-index (mem-read 32 seg-base)) sys.ps3.lv2::+hle-match-trap-base+) (not mle))
    ;; Call planted ppu_memset inside PRX
    (let ((cpu (make-ppu)))
      (setf (ppu-pc cpu) seg-base
            (ppu-lr cpu) #x1F000
            (aref (ppu-gpr cpu) 3) #x20040
            (aref (ppu-gpr cpu) 4) #x42
            (aref (ppu-gpr cpu) 5) 6)
      (let ((steps 0))
        (loop while (and (/= (ppu-pc cpu) #x1F000) (< steps 200))
              do (ppu-step cpu) (incf steps))
        (check "prx memset finished" (ppu-pc cpu) #x1F000)
        (check "prx memset bytes" (peek-string #x20040 6) "BBBBBB")
        (check "prx matched calls" sys.ps3.lv2::*hle-match-calls* (if mle 0 3))))
    ;; Unmap restores PRX entry word
    (sys.ps3.lv2::hle-match-unmap seg-base seg-size)
    (check "prx entry restored after unmap" (< (hle-trap-index (mem-read 32 seg-base)) 0) t)))
