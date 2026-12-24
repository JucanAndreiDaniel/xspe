;; the test executable as a plain ELF: loading, import binding, the main
;; thread's registers, and a run to its exit through HLE thunks
(in-package :sys.ps3.loader)

(defparameter *cpu* (make-ppu))
(defun gpr (r) (aref (ppu-gpr *cpu*) r))

(let ((n (make-test-elf #x50000000)))
  (ref-host-file-put "/test/EBOOT.ELF" (peek-octets #x50000000 n)))

(check "boot" (ldr-boot-literal *cpu* "/test/EBOOT.ELF") 0)
(check "entry" *elf-entry* #x20000)
;; mle: the process enters through liblv2.sprx's start (the tests' own, mkelf.lisp: its segments at
;; 0x30000 and 0x40000, its TOC 0x40080), which sets the TLS up and then calls the entry at r11
(check "pc" (ppu-pc *cpu*) (if (prx-mle-p) #x30000 #x10200))
(check "toc" (gpr 2) (if (prx-mle-p) #x40080 #x28000))
(check "text loaded" (mem-read 32 #x10200) (first (ppu-assemble (test-program) #x10200)))
(check "bss zeroed" (mem-read 32 #x20800) 0)
(check "tls" (list *elf-tls-addr* *elf-tls-filesz* *elf-tls-memsz*) '(#x20110 16 #x40))
(check "process param" (list *proc-sdk-version* *proc-prio* *proc-stack-size* *proc-malloc-pagesize*)
       '(#x360001 1000 #x10000 #x100000))
;; the primary stack for the parameter's size in bytes, as a console gives it ([PS3CON])
(check "primary stack, 4 KiB to 1 MiB rounded up to 4 KiB"
       (mapcar #'primary-stack-size '(#x1000 #x2000 #x4000 #x8000 #x18800 #x20000 #x100000))
       '(#x1000 #x2000 #x4000 #x8000 #x19000 #x20000 #x100000))
(check "primary stack, 64 KiB outside 4 KiB to 1 MiB"
       (mapcar #'primary-stack-size '(#x70 #x800 #xFFF #x100001 #x101000 #x400000 #x400800))
       '(#x10000 #x10000 #x10000 #x10000 #x10000 #x10000 #x10000))
(check "imports" (list *elf-imports* *elf-libs* *elf-unknown*) '(4 2 2))
(check "strlen slot" (mem-read 32 #x20020)
       (hle-opd-address (hle-index "sysPrxForUser" "_sys_strlen")))
(check "strlen OPD" (mem-read 32 (mem-read 32 #x20020))
       (hle-thunk-address (hle-index "sysPrxForUser" "_sys_strlen")))
(check "argc argv" (list (gpr 3) (mem-read 64 (gpr 4)) (gpr 6))
       (list 1 (+ (gpr 4) 32) 0))
(check "argv[0]" (peek-string (mem-read 64 (gpr 4)) 19) "/app_home/EBOOT.BIN")
(check "argv end, envp" (list (mem-read 64 (+ (gpr 4) 8)) (mem-read 64 (gpr 5))) '(0 0))
(check "tls args" (list (gpr 8) (gpr 9) (gpr 10)) '(#x20110 16 #x40))
(check "r11 r12" (list (gpr 11) (gpr 12)) '(#x20000 #x100000))
(check "stack" (logand (gpr 1) 15) 0)
;; the TLS is set up before the entry (mle: by liblv2, which has not run yet)
(check "r13" (/= (gpr 13) 0) (not (prx-mle-p)))
(check "lr" (ppu-lr *cpu*) (hle-thunk-address (hle-index "sysPrxForUser" "sys_process_exit")))

;; run: strlen, an unknown NID, an unknown library, then the exit (stops)
(ldr-run *cpu* 1000)
(check "unknown NID stops" *run-stop* run-hle-unknown)
(ldr-run *cpu* 1000)
(check "unknown library stops" *run-stop* run-hle-unknown)
(ldr-run *cpu* 1000)
(check "exit" *run-stop* run-exit)
(check "strlen result" (gpr 31) 5)
(check "tls image" (gpr 30) (mem-read 32 #x20110))
(check "tls copy" (gpr 29) (mem-read 64 #x20110))

;; the PRX arena's floor (src/sys/ps3/loader/elf.lisp, ELF-HIGH-BELOW): the end of the segments under
;; 0x10000000, so a program whose data lies at 0x10000000, as PSL1GHT links it, keeps the room above its text
(let ((n (make-test-elf #x51000000)))
  (declare (ignorable n))
  (check "the PRX arena's floor: the data's end, both segments under 0x10000000"
         (elf-high-below #x51000000 #x10000000) #x20FFF)
  (w64 (+ #x51000000 #x78 16) #x10000000) (w64 (+ #x51000000 #x78 24) #x10000000)
  (check "the PRX arena's floor: the text's end, the data at 0x10000000"
         (elf-high-below #x51000000 #x10000000) #x102FF))

;; the executable of a game installed on the HDD, by its host path
(defun game-dir-of (path)
  "the directory LDR-FIND-GAME-DIR finds in the host PATH, or NIL"
  (let ((p #x00300000))
    (dotimes (i (length path)) (mem-write 8 (+ p i) (char-code (char path i))))
    (when (ldr-find-game-dir p (length path))
      (coerce (loop for i below *ldr-game-dir-len* collect (code-char (mem-read 8 (+ *ldr-game-dir* i)))) 'string))))
(check "an installed game's executable" (game-dir-of "/data/ps3/dev_hdd0/game/NPXX00001/USRDIR/EBOOT.BIN") "NPXX00001")
(check "from the root" (game-dir-of "/dev_hdd0/game/NPXX00001/USRDIR/EBOOT.BIN") "NPXX00001")
(check "another executable of its USRDIR" (game-dir-of "/data/ps3/dev_hdd0/game/NPXX00001/USRDIR/OTHER.BIN") nil)
(check "an EBOOT.BIN elsewhere" (game-dir-of "/data/ps3/games/NPXX00001/USRDIR/EBOOT.BIN") nil)
(check "no directory" (game-dir-of "/data/ps3/dev_hdd0/game//USRDIR/EBOOT.BIN") nil)
(check "a directory name of 32 bytes"
       (game-dir-of "/data/ps3/dev_hdd0/game/ABCDEFGHIJKLMNOPQRSTUVWXYZ012345/USRDIR/EBOOT.BIN") nil)
(check "a directory name of 31 bytes"
       (game-dir-of "/data/ps3/dev_hdd0/game/ABCDEFGHIJKLMNOPQRSTUVWXYZ01234/USRDIR/EBOOT.BIN")
       "ABCDEFGHIJKLMNOPQRSTUVWXYZ01234")
(check "a path of one name" (game-dir-of "EBOOT.BIN") nil)

;; an executable whose PT_LOAD segments exceed LV2's 213 MiB user memory budget is refused with 80010004 (#4709)
(let ((n (make-test-elf #x52000000)))
  (w64 (+ #x52000000 #x78 40) #x0D600000) ; data PT_LOAD memsz = 214 MiB
  (check "oversized ELF refused (80010004)" (ldr-load-elf #x52000000 n) ldr-e-space))
