;; PRX modules: each relocation type, then an executable that loads a PRX
;; (a SELF of an ELF of type 0xFFA4) with sys_prx_load_module, starts it
;; (its module_start calls the HLE through the module's own import), and
;; calls the function the module exports through an import that was
;; unbound at boot
(in-package :sys.ps3.loader)

(defparameter *cpu* (make-ppu))
(defun gpr (r) (aref (ppu-gpr *cpu*) r))

;;; ---- the relocation types ------------------------------------------------------------------

(flet ((rel (type before data &optional (size 4) (at #x58000100))
         (ecase size (2 (w16 at before)) (4 (w32 at before)) (8 (w64 at before)))
         (list (prx-relocate-one at type data)
               (ecase size (2 (mem-read 16 at)) (4 (mem-read 32 at)) (8 (mem-read 64 at))))))
  (check "ADDR32" (rel 1 0 #x12345678) '(0 #x12345678))
  (check "ADDR16_LO" (rel 4 0 #x12345678 2) '(0 #x5678))
  (check "ADDR16_HI" (rel 5 0 #x12345678 2) '(0 #x1234))
  (check "ADDR16_HA carries bit 15" (rel 6 0 #x12348000 2) '(0 #x1235))
  (check "ADDR16_HA without it" (rel 6 0 #x12347FFF 2) '(0 #x1234))
  (check "REL24 keeps the opcode and LK" (rel 10 #x48000001 #x58000200) '(0 #x48000101))
  (check "REL24 backwards" (rel 10 #x48000000 #x58000000) '(0 #x4BFFFF00))
  (check "REL14 keeps BO, BI and the hints" (rel 11 #x41820003 #x58000120) '(0 #x41820023))
  (check "ADDR64" (rel 38 0 #x123456789ABC 8) '(0 #x123456789ABC))
  (check "REL64" (rel 44 0 #x58000000 8) '(0 #xFFFFFFFFFFFFFF00))
  (check "ADDR16_LO_DS keeps the low two bits" (rel 57 #x0002 #x12345678 2) '(0 #x567A))
  (check "an unknown type is refused" (first (rel 99 0 0)) cell_prx_error_unsupported_relocation_type))

;;; ---- the module ------------------------------------------------------------------------------
;;; file 0x000 ehdr, 0x040 three program headers, 0x100 segment 0 (text and the
;;; module information, vaddr 0), 0x200 segment 1 (data, vaddr 0x10000, 0x120
;;; bytes in the file, 0x200 in memory), 0x300 the relocations. Segment 1:
;;;   0x00 OPD of func, 0x08 OPD of module_start (code in segment 0, TOC 1+0x80)
;;;   0x10 the management export's NID (module_start), 0x14 its address
;;;   0x18 testPrxLib's export NID, 0x1C its address, 0x20 "testPrxLib"
;;;   0x40 41 (func returns it + 1), 0x44 module_start's mark (strlen of "abc")
;;;   0x48 "sysPrxForUser", 0x58 "abc", 0x60 the import's stub slot, 0x64 its FNID
;;;   0x90 two libent entries (management, then testPrxLib), 0xE8 one libstub entry

(defparameter *test-prx-nid* #x1234ABCD)

(defun test-prx-text ()
  (append
   '((lis 3 0) (addi 3 3 0) (lwz 3 0 3) (addi 3 3 1) (blr)          ; 0x00 func
     (mflr 0) (std 0 16 1) (stdu 1 -112 1)                           ; 0x14 module_start
     (lis 3 0) (addi 3 3 0) (bl strlen) (ld 2 40 1)                  ; 0x20 strlen ("abc")
     (lis 4 0) (addi 4 4 0) (stw 3 0 4)                              ; 0x30 the mark
     (li 3 0) (addi 1 1 112) (ld 0 16 1) (mtlr 0) (blr)              ; 0x3C SYS_PRX_RESIDENT
     strlen                                                          ; 0x50 the import's stub
     (lis 12 0) (lwz 12 0 12) (std 2 40 1) (lwz 0 0 12) (lwz 2 4 12) (mtctr 0) (bctr))))

;; (offset index-value index-addr type addend): segment INDEX-ADDR's OFFSET gets
;; segment INDEX-VALUE's address + ADDEND
(defparameter *test-prx-relocs*
  (append
   ;; segment 0: the lis/addi pairs, the module information's pointers
   '((#x02 1 0 6 #x40) (#x06 1 0 4 #x40) (#x22 1 0 6 #x58) (#x26 1 0 4 #x58)
     (#x32 1 0 6 #x44) (#x36 1 0 4 #x44) (#x52 1 0 6 #x60) (#x56 1 0 4 #x60)
     (#xA0 1 0 1 #x80) (#xA4 1 0 1 #x90) (#xA8 1 0 1 #xE8) (#xAC 1 0 1 #xE8) (#xB0 1 0 1 #x114))
   ;; segment 1: the OPDs, the export and import tables
   '((#x00 0 1 1 #x00) (#x04 1 1 1 #x80) (#x08 0 1 1 #x14) (#x0C 1 1 1 #x80)
     (#x14 1 1 1 #x08) (#x1C 1 1 1 #x00)
     (#xA4 1 1 1 #x10) (#xA8 1 1 1 #x14)
     (#xCC 1 1 1 #x20) (#xD0 1 1 1 #x18) (#xD4 1 1 1 #x1C)
     (#xF8 1 1 1 #x48) (#xFC 1 1 1 #x64) (#x100 1 1 1 #x60))))

(defun make-test-prx (ea)
  "write the test PRX (a plain ELF of type 0xFFA4) at EA -> its size"
  (let ((nrel (length *test-prx-relocs*)))
    (loop for i below (+ #x300 (* 24 nrel)) do (w8 (+ ea i) 0))
    (w32 ea #x7F454C46) (w8 (+ ea 4) 2) (w8 (+ ea 5) 2) (w8 (+ ea 6) 1) (w8 (+ ea 7) #x66)
    (w16 (+ ea 16) #xFFA4) (w16 (+ ea 18) 21) (w32 (+ ea 20) 1)
    (w64 (+ ea 32) #x40) (w16 (+ ea 52) #x40) (w16 (+ ea 54) #x38) (w16 (+ ea 56) 3) (w16 (+ ea 58) #x40)
    ;; segment 0: its module information at offset 0x80 (p_paddr - p_offset)
    (put-phdr (+ ea #x40) 1 5 #x100 0 #xC0 #xC0)
    (w64 (+ ea #x40 24) #x180)
    (put-phdr (+ ea #x78) 1 6 #x200 #x10000 #x120 #x200)
    (put-phdr (+ ea #xB0) #x700000A4 0 #x300 0 (* 24 nrel) 0)
    (loop for w in (ppu-assemble (test-prx-text) 0) for a from (+ ea #x100) by 4 do (w32 a w))
    (let ((info (+ ea #x180)))
      (w16 info 0) (w8 (+ info 2) 1) (w8 (+ info 3) 1) (poke-string (+ info 4) "testPrx"))
    (let ((d (+ ea #x200)))
      (w32 (+ d #x10) #xBC9A0086) (w32 (+ d #x18) *test-prx-nid*)
      (poke-string (+ d #x20) "testPrxLib") (w32 (+ d #x40) 41)
      (poke-string (+ d #x48) "sysPrxForUser") (poke-string (+ d #x58) "abc")
      (w32 (+ d #x64) (nid "_sys_strlen"))
      ;; libent: management (0x8000, module_start), then the library (bit 0)
      (w8 (+ d #x90) #x2C) (w16 (+ d #x94) #x8000) (w16 (+ d #x96) 1)
      (w8 (+ d #xBC) #x2C) (w16 (+ d #xBE) 1) (w16 (+ d #xC0) 1) (w16 (+ d #xC2) 1)
      ;; libstub: sysPrxForUser, one function
      (w8 (+ d #xE8) #x2C) (w16 (+ d #xEA) 1) (w16 (+ d #xEC) 9) (w16 (+ d #xEE) 1))
    (loop for (off value addr type addend) in *test-prx-relocs* for r from (+ ea #x300) by 24
          do (w64 r off) (w8 (+ r 10) value) (w8 (+ r 11) addr) (w32 (+ r 12) type) (w64 (+ r 16) addend))
    (+ #x300 (* 24 nrel))))

;;; ---- the executable --------------------------------------------------------------------------
;;; as MAKE-TEST-ELF, without TLS: text at 0x10200, data at 0x20000 (0x1000 in memory):
;;;   0x20000 entry OPD; 0x20010 FNIDs of sysPrxForUser (load, start, exit), 0x20020 their slots
;;;   0x20030 "sysPrxForUser", 0x20040 "testPrxLib", 0x20050 its FNID, 0x20054 its slot
;;;   0x20060 two libstub entries; 0x200C0 sys_process_param; 0x200E0 the PRX param
;;;   0x20110 "/dev_hdd0/test.sprx"; 0x20130 the result word

(defun test-prx-program ()
  (append
   '(main
     (lis 3 2) (addi 3 3 #x110) (li 4 0) (li 5 0) (bl load) (mr 31 3)
     (mr 3 31) (li 4 0) (li 5 0) (lis 6 2) (addi 6 6 #x130) (li 7 0) (li 8 0) (bl start) (mr 30 3)
     (lis 3 2) (lwz 28 #x130 3)
     (bl func) (mr 29 3)
     (li 3 0) (bl exit))
   '(load) (stub-code #x20020)
   '(start) (stub-code #x20024)
   '(exit) (stub-code #x20028)
   '(func) (stub-code #x20054)))

(defun make-test-prx-game (ea)
  "write the executable that loads the test PRX at EA -> its size"
  (loop for i below #x500 do (w8 (+ ea i) 0))
  (w32 ea #x7F454C46) (w8 (+ ea 4) 2) (w8 (+ ea 5) 2) (w8 (+ ea 6) 1) (w8 (+ ea 7) #x66)
  (w16 (+ ea 16) 2) (w16 (+ ea 18) 21) (w32 (+ ea 20) 1) (w64 (+ ea 24) #x20000)
  (w64 (+ ea 32) #x40) (w16 (+ ea 52) #x40) (w16 (+ ea 54) #x38) (w16 (+ ea 56) 4) (w16 (+ ea 58) #x40)
  (put-phdr (+ ea #x40) 1 5 #x200 #x10200 #x100 #x100)
  (put-phdr (+ ea #x78) 1 6 #x300 #x20000 #x200 #x1000)
  (put-phdr (+ ea #xB0) #x60000001 4 #x3C0 #x200C0 #x20 #x20)
  (put-phdr (+ ea #xE8) #x60000002 4 #x3E0 #x200E0 #x28 #x28)
  (loop for w in (ppu-assemble (test-prx-program) #x10200) for a from (+ ea #x200) by 4 do (w32 a w))
  (let ((d (+ ea #x300)))
    (w32 d #x10200) (w32 (+ d 4) #x28000)
    (w32 (+ d #x10) (nid "sys_prx_load_module")) (w32 (+ d #x14) (nid "sys_prx_start_module"))
    (w32 (+ d #x18) (nid "sys_process_exit"))
    (poke-string (+ d #x30) "sysPrxForUser") (poke-string (+ d #x40) "testPrxLib")
    (w32 (+ d #x50) *test-prx-nid*)
    (flet ((lib (p name nfunc fnids fstubs)
             (w8 p #x2C) (w16 (+ p 2) 1) (w16 (+ p 4) 9) (w16 (+ p 6) nfunc)
             (w32 (+ p #x10) name) (w32 (+ p #x14) fnids) (w32 (+ p #x18) fstubs)))
      (lib (+ d #x60) #x20030 3 #x20010 #x20020)
      (lib (+ d #x8C) #x20040 1 #x20050 #x20054))
    (loop for v in (list #x20 #x13BCC5F6 #x330000 #x360001 1000 #x10000 #x100000 0)
          for o from #xC0 by 4 do (w32 (+ d o) v))
    (loop for v in (list #x28 #x1B434CEC 4 0 0 0 #x20060 #x200B8)
          for o from #xE0 by 4 do (w32 (+ d o) v))
    (poke-string (+ d #x110) "/dev_hdd0/test.sprx")
    (w32 (+ d #x130) #xFFFFFFFF))
  #x500)

;;; ---- the run ---------------------------------------------------------------------------------

(defun put-prx-file (path ea n)
  (setf (gethash path sys.ps3.lv2::*ref-fs-files*) (peek-vector ea n)))

(let ((n (make-test-prx-game #x50000000)))
  (ref-host-file-put "/test/PRXGAME.ELF" (peek-vector #x50000000 n)))

(dolist (form '(:self :elf))
  (let ((n (make-test-prx #x53000000)))
    (if (eq form :self)
        (put-prx-file "/dev_hdd0/test.sprx" #x54000000 (make-test-self #x53000000 #x54000000 :compress t))
        (put-prx-file "/dev_hdd0/test.sprx" #x53000000 n)))
  (check (format nil "~(~A~): boot" form) (ldr-boot-literal *cpu* "/test/PRXGAME.ELF") 0)
  (check (format nil "~(~A~): the export's slot is unbound at boot" form)
         (< (mem-read 32 #x20054) #x30000) nil)
  (ldr-run *cpu* 100000)
  (check (format nil "~(~A~): runs to its exit" form) *run-stop* run-exit)
  (check (format nil "~(~A~): the module's id" form) (gpr 31) #x23000001)
  (check (format nil "~(~A~): sys_prx_start_module's result and module_start's" form)
         (list (gpr 30) (gpr 28)) '(0 0))
  (check (format nil "~(~A~): segments above the executable, 64 KiB apart" form)
         (list (aref *prx-seg* 0) (aref *prx-seg* 1)) '(#x30000 #x40000))
  (check (format nil "~(~A~): module_start ran, through the module's own import" form)
         (mem-read 32 #x40044) 3)
  (check (format nil "~(~A~): the module's import is bound to the HLE" form) (mem-read 32 #x40060)
         (hle-opd-address (hle-index "sysPrxForUser" "_sys_strlen")))
  (check (format nil "~(~A~): the executable's import is linked to the export" form)
         (mem-read 32 #x20054) #x40000)
  (check (format nil "~(~A~): the export's OPD" form) (list (mem-read 32 #x40000) (mem-read 32 #x40004))
         '(#x30000 #x40080))
  (check (format nil "~(~A~): the exported function, its data relocated" form) (gpr 29) 42)
  (check (format nil "~(~A~): one PRX object" form) (sys.ps3.lv2::process-object-count #x23) 1))

;; a module that is not there: sys_fs's error, the slot given back
(sys.ps3.lv2::ref-fs-reset)
(check "missing: boot" (ldr-boot-literal *cpu* "/test/PRXGAME.ELF") 0)
(ldr-run *cpu* 100000)
(check "missing: sys_prx_load_module answers ENOENT" (wrap 32 (gpr 31)) #x80010006)
(check "missing: no PRX object" (sys.ps3.lv2::process-object-count #x23) 0)
