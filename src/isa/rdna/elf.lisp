;;;; elf.lisp - a kernel's dwords as a code object ROCm's HSA runtime loads.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (rdna-code-object dwords :processor "gfx1031" :vgprs 6 :sgprs 13)   ; -> the file's bytes, a list
;;;;   (rdna-co-write co dwords n mach args vgprs sgprs max-workgroup)     ; -> their count in (rdna-co-bytes co)
;;;;
;;;; The second is the writer itself, in the subset ctil lowers, so a kit
;;;; writes the file at run time from the dwords its translator made
;;;; (rdnaxl.lisp): CO (MAKE-RDNA-CO) holds the bytes and the kernel's name
;;;; (RDNA-CO-SET-NAME), MACH is the processor's EF_AMDGPU_MACH
;;;; (RDNA-ELF-MACH-OF, from the number the HSA agent's name gives:
;;;; gfx1031 is #x1031), and a value it cannot write is refused: 0 bytes, and
;;;; RDNA-CO-WHY says which (+RDNA-CO-WHY-...+). The first, evaluated, is
;;;; the same writer behind checks that name the value they refuse.
;;;;
;;;; The loader takes a shared object (ET_DYN) for amdgcn-amd-amdhsa, as
;;;; LLVM's linker makes of an assembled kernel; this writes that file from
;;;; the kernel's dwords alone, so no assembler or linker stands between
;;;; the encoder (encode.lisp) and the device. What it holds, after LLVM's
;;;; AMDGPU back-end's documentation, "Code Object V3 and above" [LLVMAMDGPU]:
;;;;
;;;;   the ELF header   EI_OSABI ELFOSABI_AMDGPU_HSA (64), EI_ABIVERSION 4 (code object V6, the one LLVM 23
;;;;                    writes by default), e_machine EM_AMDGPU (224), e_flags the processor's
;;;;                    EF_AMDGPU_MACH (*RDNA-ELF-MACH*)
;;;;   .note            one note, owner "AMDGPU", type NT_AMDGPU_METADATA (32): a MessagePack map with
;;;;                    amdhsa.version (1 2) and amdhsa.kernels, one kernel with its name, its descriptor's
;;;;                    symbol, its kernel argument segment and each argument in it, its SGPR and VGPR counts,
;;;;                    its wavefront size
;;;;   .dynsym, .hash, .dynstr   two symbols: NAME (the code, STT_FUNC, protected) and NAME.kd (the
;;;;                    descriptor, STT_OBJECT); the runtime finds a kernel by the second
;;;;   .rodata          the kernel descriptor, 64 bytes ("Kernel Descriptor", Tables 1-4 there): the
;;;;                    argument segment's size, the offset from the descriptor to the code,
;;;;                    COMPUTE_PGM_RSRC1 (the VGPRs in granules of 8 for wave32; float mode, DX10 clamp
;;;;                    and IEEE as LLVM sets them; WGP mode, memory ordered, forward progress, as it
;;;;                    sets for gfx10), COMPUTE_PGM_RSRC2 (two user SGPRs: the argument segment's
;;;;                    pointer; the workgroup's X in the next), the code properties (that pointer, wave32)
;;;;   .text            the dwords, at a 256-byte boundary
;;;;   .dynamic         DT_SYMTAB, DT_SYMENT, DT_STRTAB, DT_STRSZ, DT_HASH
;;;;   .symtab, .strtab the two symbols again, in no segment: ROCr 7.2.4's loader finds a kernel in the
;;;;                    static table (a file with .dynsym alone loads and then has "no symbol with the
;;;;                    given name")
;;;;
;;;; in three PT_LOAD segments (read; read and execute; read and write, the
;;;; dynamic section's) whose addresses are their file offsets plus a page
;;;; each, as the linker lays them, with PT_PHDR, PT_DYNAMIC and PT_NOTE.
;;;; The harness ABI is the one kernel shape of tests/isel/hsarun.c: wave32,
;;;; the arguments ARGS global buffers' pointers (8 bytes each) behind
;;;; s[0:1], the workgroup's X in s2. tests/isa/rdna/elf.lisp (rdna_elf)
;;;; reads a file back; tests/isa/rdna/elflow.lisp (lower_rdna_elf) writes
;;;; the same files from the lowered C; rdna_hsa, rdna_sem_gpu,
;;;; isel_sm53rdna_gpu and rdna_kit_gpu load them on the device.

(in-package :isa.rdna)

;; what RDNA-CO-WRITE refuses (RDNA-CO-WHY)
(defconstant +rdna-co-why-room+ 1)      ; the file would be past the buffer, or the dwords past +RDNA-CO-MAX-DWORDS+
(defconstant +rdna-co-why-value+ 2)     ; a count out of its range: VGPRs 1-256, SGPRs 1-106, arguments 1-15, a
                                        ; workgroup 1-1024, the dwords 1 or more, the name 1-64 bytes, MACH not 0
(defconstant +rdna-co-max-dwords+ 16384 "a kernel's dwords at most: a translator's (rdnaxl.lisp) default bound")
(defmacro rdna-co-capacity () 73728)    ; the dwords' 64 KiB and the rest of the file

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *rdna-elf-mach*
    '(("gfx1030" . #x36) ("gfx1031" . #x37) ("gfx1032" . #x38) ("gfx1033" . #x39)
      ("gfx1034" . #x3E) ("gfx1035" . #x3D) ("gfx1036" . #x45) ("gfx902" . #x2D) ("gfx90c" . #x32))
    "EF_AMDGPU_MACH of the supported processors (LLVM's BinaryFormat/ELF.h; its assembler writes the same for
     each), by the name the HSA agent gives: RDNA 2 (gfx1030-gfx1036) and Vega / GCN 5 (gfx902, gfx90c). RDNA 1's
     (gfx1010-gfx1013) are left out: no such device has loaded a file of ours")

  (defun rdna-elf-chars (s) (loop for c across s collect (char-code c))))

(defmacro rdna-elf-mach-cases (g)
  `(case ,g ,@(loop for (name . mach) in *rdna-elf-mach*
                    collect `(,(parse-integer name :start 3 :radix 16) ,mach))
     (otherwise 0)))

(defun rdna-elf-mach-of (gfx)
  "EF_AMDGPU_MACH of the processor whose name's digits, read in hex, are GFX (gfx1031: #x1031); 0 for one
   *RDNA-ELF-MACH* does not know"
  (declare (type u32 gfx))
  (rdna-elf-mach-cases gfx))

(defstruct (rdna-co (:conc-name rdna-co-))
  (bytes (make-array (rdna-co-capacity) :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (73728)))
  ;; the kernel's name (its symbol; its descriptor's is the name and ".kd")
  (name (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (64)))
  (name-length 0 :type u32)
  (why 0 :type u8))

(defmacro rdna-co-set-name (co name)
  "CO's kernel is called NAME, a constant string"
  (let ((codes (rdna-elf-chars name)))
    (unless (<= 1 (length codes) 64) (error "RDNA code object: the kernel name ~S is not 1 to 64 bytes" name))
    `(let ((c ,co))
       ,@(loop for b in codes for i from 0 collect `(setf (aref (rdna-co-name c) ,i) ,b))
       (setf (rdna-co-name-length c) ,(length codes))
       nil)))

(defun rdna-co-le (co at value n)
  "VALUE as N little-endian bytes at AT -> the offset after them"
  (declare (type rdna-co co) (type u32 at n) (type (unsigned-byte 64) value))
  (let ((b (rdna-co-bytes co)))
    (dotimes (i n) (setf (aref b (+ at i)) (ldb (byte 8 (* 8 i)) value))))
  (+ at n))

(defmacro rdna-co-lit (co at &rest items)
  "the bytes of ITEMS (each a constant string, its characters, or a byte) at AT -> the offset after them"
  (let ((codes (loop for it in items append (if (stringp it) (rdna-elf-chars it) (list it)))))
    `(let ((c ,co) (a ,at))
       (declare (type u32 a))
       ,@(loop for b in codes for i from 0 collect `(setf (aref (rdna-co-bytes c) (+ a ,i)) ,b))
       (+ a ,(length codes)))))

(defmacro rdna-co-mp-str (co at s)
  "the MessagePack string S, a constant below 32 bytes, at AT -> the offset after it"
  (unless (< (length s) 32) (error "rdna-co-mp-str: ~S is not below 32 bytes" s))
  `(rdna-co-lit ,co ,at ,(+ #xA0 (length s)) ,s))

(defun rdna-co-mp-uint (co at x)
  "the MessagePack form of X, below 2^32: a positive fixint, uint 8, 16 or 32 (big-endian) -> the offset after it"
  (declare (type rdna-co co) (type u32 at x))
  (let ((b (rdna-co-bytes co)))
    (cond ((<= x 127) (setf (aref b at) x) (+ at 1))
          ((<= x #xFF) (setf (aref b at) #xCC (aref b (+ at 1)) x) (+ at 2))
          ((<= x #xFFFF)
           (setf (aref b at) #xCD (aref b (+ at 1)) (ldb (byte 8 8) x) (aref b (+ at 2)) (ldb (byte 8 0) x))
           (+ at 3))
          (t (setf (aref b at) #xCE)
             (dotimes (i 4) (setf (aref b (+ at 1 i)) (ldb (byte 8 (- 24 (* 8 i))) x)))
             (+ at 5)))))

(defun rdna-co-mp-name (co at kd)
  "the kernel's name as a MessagePack string at AT, with \".kd\" after it when KD is 1 -> the offset after it"
  (declare (type rdna-co co) (type u32 at) (type u1 kd))
  (let* ((b (rdna-co-bytes co)) (n (rdna-co-name-length co)) (len (+ n (* 3 kd)))
         (p (if (< len 32)
                (progn (setf (aref b at) (+ #xA0 len)) (+ at 1))
                (progn (setf (aref b at) #xD9 (aref b (+ at 1)) len) (+ at 2)))))
    (declare (type u32 n len p))
    (dotimes (i n) (setf (aref b (+ p i)) (aref (rdna-co-name co) i)))
    (if (= kd 1) (rdna-co-lit co (+ p n) ".kd") (+ p n))))

(defmacro rdna-co-wavefront-byte () (if (< (rdna-gfx) 10) 64 32))
(defmacro rdna-co-eflags (mach) (if (< (rdna-gfx) 10) `(logior ,mach #x200) mach))
(defmacro rdna-co-rsrc1 (vgprs sgprs)
  (if (< (rdna-gfx) 10)
      `(logior #x00AC0000 (ash (ldb (byte 4 0) (floor (- ,sgprs 1) 8)) 6) (floor (- ,vgprs 1) 4))
      `(logior #xE0AC0000 (floor (- ,vgprs 1) 8))))
(defmacro rdna-co-props () (if (< (rdna-gfx) 10) (ash 1 3) (logior (ash 1 3) (ash 1 10))))

(defun rdna-co-metadata (co at args vgprs sgprs max-workgroup)
  "the NT_AMDGPU_METADATA map of the one kernel (header) at AT, its keys in LLVM's order (sorted) -> the
   offset after it"
  (declare (type rdna-co co) (type u32 at args vgprs sgprs max-workgroup))
  (let ((p at))
    (declare (type u32 p))
    ;; {"amdhsa.kernels": [{".args": [ARGS maps], ... 11 keys}], "amdhsa.version": [1, 2]}
    (setq p (rdna-co-lit co p #x82))
    (setq p (rdna-co-mp-str co p "amdhsa.kernels"))
    (setq p (rdna-co-lit co p #x91 #x8B))
    (setq p (rdna-co-mp-str co p ".args"))
    (setf (aref (rdna-co-bytes co) p) (+ #x90 args))
    (setq p (+ p 1))
    (dotimes (i args)
      (setq p (rdna-co-lit co p #x84))
      (setq p (rdna-co-mp-str co p ".address_space"))
      (setq p (rdna-co-mp-str co p "global"))
      (setq p (rdna-co-mp-str co p ".offset"))
      (setq p (rdna-co-mp-uint co p (* 8 i)))
      (setq p (rdna-co-mp-str co p ".size"))
      (setq p (rdna-co-lit co p 8))
      (setq p (rdna-co-mp-str co p ".value_kind"))
      (setq p (rdna-co-mp-str co p "global_buffer")))
    (setq p (rdna-co-mp-str co p ".group_segment_fixed_size"))
    (setq p (rdna-co-lit co p 0))
    (setq p (rdna-co-mp-str co p ".kernarg_segment_align"))
    (setq p (rdna-co-lit co p 8))
    (setq p (rdna-co-mp-str co p ".kernarg_segment_size"))
    (setq p (rdna-co-mp-uint co p (* 8 args)))
    (setq p (rdna-co-mp-str co p ".max_flat_workgroup_size"))
    (setq p (rdna-co-mp-uint co p max-workgroup))
    (setq p (rdna-co-mp-str co p ".name"))
    (setq p (rdna-co-mp-name co p 0))
    (setq p (rdna-co-mp-str co p ".private_segment_fixed_size"))
    (setq p (rdna-co-lit co p 0))
    (setq p (rdna-co-mp-str co p ".sgpr_count"))
    (setq p (rdna-co-mp-uint co p sgprs))
    (setq p (rdna-co-mp-str co p ".symbol"))
    (setq p (rdna-co-mp-name co p 1))
    (setq p (rdna-co-mp-str co p ".vgpr_count"))
    (setq p (rdna-co-mp-uint co p vgprs))
    (setq p (rdna-co-mp-str co p ".wavefront_size"))
    (setq p (rdna-co-lit co p (rdna-co-wavefront-byte)))
    (setq p (rdna-co-mp-str co p "amdhsa.version"))
    (rdna-co-lit co p #x92 1 2)))

(defun rdna-co-phdr (co at type flags off addr size align)
  "a program header (64-bit) at AT, its file and memory sizes both SIZE -> the offset after it"
  (declare (type rdna-co co) (type u32 at type flags off addr size align))
  (let ((p at))
    (declare (type u32 p))
    (setq p (rdna-co-le co p type 4))
    (setq p (rdna-co-le co p flags 4))
    (setq p (rdna-co-le co p off 8))
    (setq p (rdna-co-le co p addr 8))
    (setq p (rdna-co-le co p addr 8))
    (setq p (rdna-co-le co p size 8))
    (setq p (rdna-co-le co p size 8))
    (rdna-co-le co p align 8)))

(defun rdna-co-syms (co at text-addr text-size rodata-off)
  "the null symbol, NAME (the code: STB_GLOBAL STT_FUNC, STV_PROTECTED, in .text) and NAME.kd (the
   descriptor: STB_GLOBAL STT_OBJECT, in .rodata) at AT -> the offset after them"
  (declare (type rdna-co co) (type u32 at text-addr text-size rodata-off))
  (let ((p at))
    (declare (type u32 p))
    (dotimes (i 24) (setf (aref (rdna-co-bytes co) (+ at i)) 0))
    (setq p (+ at 24))
    (setq p (rdna-co-le co p 1 4))
    (setq p (rdna-co-lit co p #x12 3))
    (setq p (rdna-co-le co p 6 2))
    (setq p (rdna-co-le co p text-addr 8))
    (setq p (rdna-co-le co p text-size 8))
    (setq p (rdna-co-le co p (+ 2 (rdna-co-name-length co)) 4))
    (setq p (rdna-co-lit co p #x11 0))
    (setq p (rdna-co-le co p 5 2))
    (setq p (rdna-co-le co p rodata-off 8))
    (rdna-co-le co p 64 8)))

(defun rdna-co-dynstr (co at)
  "the names: \"\", NAME, NAME.kd -> the offset after them"
  (declare (type rdna-co co) (type u32 at))
  (let ((b (rdna-co-bytes co)) (n (rdna-co-name-length co)))
    (declare (type u32 n))
    (setf (aref b at) 0)
    (dotimes (i n)
      (setf (aref b (+ at 1 i)) (aref (rdna-co-name co) i)
            (aref b (+ at 2 n i)) (aref (rdna-co-name co) i)))
    (setf (aref b (+ at 1 n)) 0)
    (rdna-co-lit co (+ at 2 n n) ".kd" 0)))

(defun rdna-co-shdr (co at name type flags addr off size link info align entsize)
  "a section header (64-bit) at AT -> the offset after it"
  (declare (type rdna-co co) (type u32 at name type flags addr off size link info align entsize))
  (let ((p at))
    (declare (type u32 p))
    (setq p (rdna-co-le co p name 4))
    (setq p (rdna-co-le co p type 4))
    (setq p (rdna-co-le co p flags 8))
    (setq p (rdna-co-le co p addr 8))
    (setq p (rdna-co-le co p off 8))
    (setq p (rdna-co-le co p size 8))
    (setq p (rdna-co-le co p link 4))
    (setq p (rdna-co-le co p info 4))
    (setq p (rdna-co-le co p align 8))
    (rdna-co-le co p entsize 8)))

(defun rdna-co-up (x align)
  "X rounded up to a multiple of ALIGN"
  (declare (type u32 x align))
  (* align (floor (+ x (- align 1)) align)))

(defun rdna-co-write (co dwords n mach args vgprs sgprs max-workgroup)
  "the kernel of DWORDS' first N as a code object (header) in CO's bytes -> its byte count; 0 refused, with
   RDNA-CO-WHY"
  (declare (type rdna-co co) (type (simple-array (unsigned-byte 32) (16384)) dwords)
           (type u32 n mach args vgprs sgprs max-workgroup))
  (setf (rdna-co-why co) 0)
  (cond
    ((or (< vgprs 1) (> vgprs 256) (< sgprs 1) (> sgprs 106) (< args 1) (> args 15) (< max-workgroup 1)
         (> max-workgroup 1024) (< n 1) (= mach 0) (< (rdna-co-name-length co) 1) (> (rdna-co-name-length co) 64))
     (setf (rdna-co-why co) +rdna-co-why-value+)
     0)
    ((> n +rdna-co-max-dwords+) (setf (rdna-co-why co) +rdna-co-why-room+) 0)
    (t
     (let* ((b (rdna-co-bytes co))
            (len (rdna-co-name-length co))
            (phoff 64) (nphdr 6)
            ;; the note: its 12-byte header, "AMDGPU" and two zeros, then the metadata
            (note-off (+ phoff (* 56 nphdr)))
            (desc-end (rdna-co-metadata co (+ note-off 20) args vgprs sgprs max-workgroup))
            (desc (- desc-end (+ note-off 20)))
            (note (rdna-co-up (+ 20 desc) 4))
            (dynstr (+ 6 len len))
            (dynsym-off (rdna-co-up (+ note-off note) 8))
            (hash-off (+ dynsym-off 72))
            (dynstr-off (+ hash-off 24))
            (rodata-off (rdna-co-up (+ dynstr-off dynstr) 64))
            (read-end (+ rodata-off 64))
            ;; each later segment a page above its file offset
            (text-off (rdna-co-up read-end 256)) (text-addr (+ text-off #x1000)) (text (* 4 n))
            (dynamic-off (rdna-co-up (+ text-off text) 8)) (dynamic-addr (+ dynamic-off #x2000))
            ;; not loaded: the same symbols and names again, then the section names
            (symtab-off (+ dynamic-off 96))
            (strtab-off (+ symtab-off 72))
            (shstrtab-off (+ strtab-off dynstr))
            (shoff (rdna-co-up (+ shstrtab-off 78) 8))
            (total (+ shoff (* 64 11)))
            (p 0))
       (declare (type u32 len phoff nphdr note-off desc-end desc note dynstr dynsym-off hash-off dynstr-off
                      rodata-off read-end text-off text-addr text dynamic-off dynamic-addr symtab-off strtab-off
                      shstrtab-off shoff total p))
       (if (> total (rdna-co-capacity))
           (progn (setf (rdna-co-why co) +rdna-co-why-room+) 0)
           (progn
             ;; the gaps between the parts are zeros: everything but the metadata, already written, is cleared
             (dotimes (i note-off) (setf (aref b i) 0))
             (loop for i from desc-end below total do (setf (aref b i) 0))
             ;; e_ident: ELF64, little-endian, EV_CURRENT, ELFOSABI_AMDGPU_HSA, ABI version 4; ET_DYN, EM_AMDGPU
             (setq p (rdna-co-lit co 0 #x7F 69 76 70 2 1 1 64 4))
             (setq p (rdna-co-le co 16 3 2))
             (setq p (rdna-co-le co p 224 2))
             (setq p (rdna-co-le co p 1 4))
             (setq p (rdna-co-le co p 0 8))
             (setq p (rdna-co-le co p phoff 8))
             (setq p (rdna-co-le co p shoff 8))
             (setq p (rdna-co-le co p (rdna-co-eflags mach) 4))
             (setq p (rdna-co-le co p 64 2))
             (setq p (rdna-co-le co p 56 2))
             (setq p (rdna-co-le co p nphdr 2))
             (setq p (rdna-co-le co p 64 2))
             (setq p (rdna-co-le co p 11 2))
             (setq p (rdna-co-le co p 10 2))
             (setq p (rdna-co-phdr co p 6 4 phoff phoff (* 56 nphdr) 8))                    ; PT_PHDR
             (setq p (rdna-co-phdr co p 1 4 0 0 read-end #x1000))                           ; PT_LOAD R
             (setq p (rdna-co-phdr co p 1 5 text-off text-addr text #x1000))                ; PT_LOAD R X
             (setq p (rdna-co-phdr co p 1 6 dynamic-off dynamic-addr 96 #x1000))            ; PT_LOAD R W
             (setq p (rdna-co-phdr co p 2 6 dynamic-off dynamic-addr 96 8))                 ; PT_DYNAMIC
             (setq p (rdna-co-phdr co p 4 4 note-off note-off note 4))                      ; PT_NOTE
             ;; the note's header: the owner's 7 bytes, the metadata's, NT_AMDGPU_METADATA
             (setq p (rdna-co-le co note-off 7 4))
             (setq p (rdna-co-le co p desc 4))
             (setq p (rdna-co-le co p 32 4))
             (rdna-co-lit co p "AMDGPU" 0 0)
             (rdna-co-syms co dynsym-off text-addr text rodata-off)
             ;; .hash: one bucket holding every symbol (2, then 1, then the end), whatever their names' hashes
             (setq p hash-off)
             (setq p (rdna-co-le co p 1 4))
             (setq p (rdna-co-le co p 3 4))
             (setq p (rdna-co-le co p 2 4))
             (setq p (rdna-co-le co p 0 4))
             (setq p (rdna-co-le co p 0 4))
             (rdna-co-le co p 1 4)
             (rdna-co-dynstr co dynstr-off)
             ;; the kernel descriptor ("Kernel Descriptor", Tables 1-4 [LLVMAMDGPU]): GROUP_SEGMENT_FIXED_SIZE,
             ;; PRIVATE_SEGMENT_FIXED_SIZE 0; KERNARG_SIZE; KERNEL_CODE_ENTRY_BYTE_OFFSET at 16
             (rdna-co-le co (+ rodata-off 8) (* 8 args) 4)
             (rdna-co-le co (+ rodata-off 16) (- text-addr rodata-off) 8)
             ;; COMPUTE_PGM_RSRC1 at 48: GFX9 uses 4-VGPR / 8-SGPR granules without WGP/MEM_ORDERED/FWD_PROGRESS;
             ;; GFX10+ uses 8-VGPR granule with FWD_PROGRESS [31], MEM_ORDERED [30], WGP_MODE [29]
             (rdna-co-le co (+ rodata-off 48) (rdna-co-rsrc1 vgprs sgprs) 4)
             ;; COMPUTE_PGM_RSRC2: USER_SGPR_COUNT [5:1] 2 (the argument segment's pointer),
             ;; ENABLE_SGPR_WORKGROUP_ID_X [7]
             (rdna-co-le co (+ rodata-off 52) (logior (ash 2 1) (ash 1 7)) 4)
             ;; the code properties: ENABLE_SGPR_KERNARG_SEGMENT_PTR [3], ENABLE_WAVEFRONT_SIZE32 [10] (GFX10+)
             (rdna-co-le co (+ rodata-off 56) (rdna-co-props) 2)
             (dotimes (i n) (rdna-co-le co (+ text-off (* 4 i)) (aref dwords i) 4))
             ;; .dynamic: DT_SYMTAB, DT_SYMENT 24, DT_STRTAB, DT_STRSZ, DT_HASH, DT_NULL
             (setq p dynamic-off)
             (setq p (rdna-co-le co p 6 8)) (setq p (rdna-co-le co p dynsym-off 8))
             (setq p (rdna-co-le co p 11 8)) (setq p (rdna-co-le co p 24 8))
             (setq p (rdna-co-le co p 5 8)) (setq p (rdna-co-le co p dynstr-off 8))
             (setq p (rdna-co-le co p 10 8)) (setq p (rdna-co-le co p dynstr 8))
             (setq p (rdna-co-le co p 4 8)) (setq p (rdna-co-le co p hash-off 8))
             (rdna-co-syms co symtab-off text-addr text rodata-off)
             (rdna-co-dynstr co strtab-off)
             (rdna-co-lit co shstrtab-off 0 ".note" 0 ".dynsym" 0 ".hash" 0 ".dynstr" 0 ".rodata" 0 ".text" 0
                          ".dynamic" 0 ".symtab" 0 ".strtab" 0 ".shstrtab" 0)
             (setq p (rdna-co-shdr co shoff 0 0 0 0 0 0 0 0 0 0))
             (setq p (rdna-co-shdr co p 1 7 2 note-off note-off note 0 0 4 0))                 ; .note    SHT_NOTE A
             (setq p (rdna-co-shdr co p 7 11 2 dynsym-off dynsym-off 72 4 1 8 24))             ; .dynsym  SHT_DYNSYM A
             (setq p (rdna-co-shdr co p 15 5 2 hash-off hash-off 24 2 0 4 4))                  ; .hash    SHT_HASH A
             (setq p (rdna-co-shdr co p 21 3 2 dynstr-off dynstr-off dynstr 0 0 1 0))          ; .dynstr  SHT_STRTAB A
             (setq p (rdna-co-shdr co p 29 1 2 rodata-off rodata-off 64 0 0 64 0))             ; .rodata  PROGBITS A
             (setq p (rdna-co-shdr co p 37 1 6 text-addr text-off text 0 0 256 0))             ; .text    PROGBITS A X
             (setq p (rdna-co-shdr co p 43 6 3 dynamic-addr dynamic-off 96 4 0 8 16))          ; .dynamic W A
             (setq p (rdna-co-shdr co p 52 2 0 0 symtab-off 72 9 1 8 24))                      ; .symtab  SHT_SYMTAB
             (setq p (rdna-co-shdr co p 60 3 0 0 strtab-off dynstr 0 0 1 0))                   ; .strtab
             (rdna-co-shdr co p 68 3 0 0 shstrtab-off 78 0 0 1 0)                              ; .shstrtab
             total))))))

;;; ---- the writer evaluated, behind checks that name what they refuse ----------------------------------

(defun rdna-code-object (dwords &key (processor "gfx1030") (name "xspe_main") (args 3) vgprs sgprs
                                  (max-workgroup 64))
  "the kernel DWORDS as a code object for PROCESSOR (header): NAME its symbol, ARGS its global-buffer
   arguments, VGPRS and SGPRS the registers it uses (one past the highest) -> the file's bytes"
  (let ((mach (or (cdr (assoc processor *rdna-elf-mach* :test #'string=))
                  (error "RDNA code object: no EF_AMDGPU_MACH for the processor ~S (known:~{ ~A~})" processor
                         (mapcar #'car *rdna-elf-mach*))))
        (co (make-rdna-co))
        (words (make-array +rdna-co-max-dwords+ :element-type '(unsigned-byte 32) :initial-element 0)))
    (unless (and (integerp vgprs) (<= 1 vgprs 256)) (error "RDNA code object: ~A VGPRs, not 1 to 256" vgprs))
    (unless (and (integerp sgprs) (<= 1 sgprs 106)) (error "RDNA code object: ~A SGPRs, not 1 to 106" sgprs))
    (unless (and (integerp args) (<= 1 args 15)) (error "RDNA code object: ~A arguments, not 1 to 15" args))
    (unless (and (integerp max-workgroup) (<= 1 max-workgroup 1024))
      (error "RDNA code object: a workgroup of ~A invocations, not 1 to 1024" max-workgroup))
    (unless dwords (error "RDNA code object: a kernel of no dwords"))
    (unless (<= (length dwords) +rdna-co-max-dwords+)
      (error "RDNA code object: a kernel of ~D dwords, past the ~D the writer holds" (length dwords)
             +rdna-co-max-dwords+))
    (unless (<= 1 (length name) 64) (error "RDNA code object: the kernel name ~S is not 1 to 64 bytes" name))
    (loop for c across name for i from 0 do (setf (aref (rdna-co-name co) i) (char-code c)))
    (setf (rdna-co-name-length co) (length name))
    (loop for d in dwords for i from 0 do (setf (aref words i) d))
    (let ((n (rdna-co-write co words (length dwords) mach args vgprs sgprs max-workgroup)))
      (when (= n 0)
        (error "RDNA code object: the writer refused the kernel of ~D dwords (why ~D)" (length dwords)
               (rdna-co-why co)))
      (loop for i below n collect (aref (rdna-co-bytes co) i)))))
