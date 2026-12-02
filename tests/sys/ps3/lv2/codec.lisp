;; The firmware's flash codecs (codec.lisp): flashMP3.pic opens as our image,
;; and an SPU calling its entry gets the frame decoded by the media layer (here
;; its stand-in decoder, src/lib/media.lisp) into the PCM area, as the mixer
;; of a game's audio library calls it.
(in-package :sys.ps3.lv2)

(hle-reset)
(defparameter *m* #x00200000)

;;; ---- the file ---------------------------------------------------------------------------------
(let ((cpu (make-cpu)) (fs (hle-module "sys_fs")) (path (+ *m* #x100)) (fdp (+ *m* #x200)) (nread (+ *m* #x300))
      (sb (+ *m* #x400)) (buf (+ *m* #x1000)))
  (poke-string path "/dev_flash/sys/external/flashMP3.pic")
  (call cpu fs (nid "cellFsStat") path sb)
  (check "stat: a read-only file of 512 bytes" (list (r3 cpu) (guest-ref cell-fs-stat size sb)) (list cell_ok #x200))
  (call cpu fs (nid "cellFsOpen") path cell_fs_o_rdonly fdp 0 0)
  (check "open" (r3 cpu) cell_ok)
  (let ((fd (mem-read 32 fdp)))
    (call cpu fs (nid "cellFsRead") fd buf #x400 nread)
    (check "read: the whole image" (list (r3 cpu) (mem-read 64 nread)) (list cell_ok #x200))
    (check "an SPU ELF: magic, class and data, machine 23, entry 0, its sections at 0x40, two"
           (list (hexs (mem-read 32 buf)) (hexs (mem-read 32 (+ buf 4))) (mem-read 16 (+ buf 18))
                 (mem-read 32 (+ buf 24)) (mem-read 32 (+ buf 32)) (mem-read 16 (+ buf 48)))
           (list "7F454C46" "01020100" 23 0 #x40 2))
    (check "the code's section: PROGBITS, ALLOC|EXECINSTR, address 0, at 0x100, 8 bytes"
           (loop for o in '(4 8 12 16 20) collect (mem-read 32 (+ buf #x40 40 o)))
           (list 1 6 0 #x100 8))
    (check "the code: stop 0x3F70, bi r0"
           (mapcar #'hexs (list (mem-read 32 (+ buf #x100)) (mem-read 32 (+ buf #x104))))
           '("00003F70" "35000000"))
    (call cpu fs (nid "cellFsRead") fd buf #x400 nread)
    (check "read at the end" (list (r3 cpu) (mem-read 64 nread)) (list cell_ok 0))
    (call cpu fs (nid "cellFsClose") fd)
    (check "close" (r3 cpu) cell_ok))
  (call cpu fs (nid "cellFsOpen") path (logior cell_fs_o_wronly cell_fs_o_creat) fdp 0 0)
  (check "open for writing: read-only" (r3 cpu) cell_erofs)
  (poke-string path "/dev_flash/sys/external/flashATRAC.pic")
  (call cpu fs (nid "cellFsOpen") path cell_fs_o_rdonly fdp 0 0)
  (check "another flash file: not mounted" (r3 cpu) cell_enotmounted))

;;; ---- frame lengths ----------------------------------------------------------------------------
(check "MPEG audio frames: 128k at 48 kHz, 128k at 44.1 kHz padded, MPEG-2 64k at 22.05 kHz, layer II"
       (list (codec-mp3-length #xFA #x94) (codec-mp3-length #xFB #x92) (codec-mp3-length #xF3 #x80)
             (codec-mp3-length #xFC #x94))
       '(384 418 208 0))

;;; ---- an SPU's call ----------------------------------------------------------------------------
(defun spu-sym (x)
  (if (and (symbolp x) x (not (keywordp x))) (intern (symbol-name x) :isa.spu) x))

(defun ls-u16 (slot a) (logior (ash (codec-ls-byte slot a) 8) (codec-ls-byte slot (+ a 1))))
(defun s16 (v) (if (>= v #x8000) (- v #x10000) v))

(let* ((words (isa.spu:spu-assemble
               (mapcar (lambda (x) (if (consp x) (mapcar #'spu-sym x) (spu-sym x)))
                       '((ila 3 #x32900) (ila 4 #x3F980) (ila 5 #x3F990) (ila 6 #x2C900) (ila 9 #x34100)
                         (ila 7 #x1A980) (bisl 0 7) (stop 0)))))
       (slot (spu-alloc spu-owner-none 0))
       (frame '(#xFF #xFA #x94 #x60 #x10 #x80 #xF0)))
  (loop for w in words for a from 0 by 4 do (spu-ls-put32 slot a w))
  ;; the code as the mixer loads it: to 0x1A980, entry there
  (dotimes (i 16)
    (setf (aref (isa.spu:spu-ls (spu-cpu slot)) (+ #x1A980 i)) (codec-image-byte codec-trap-mp3 (+ codec-image-code i))))
  (dotimes (i 384)
    (setf (aref (isa.spu:spu-ls (spu-cpu slot)) (+ #x32900 i)) (if (< i (length frame)) (nth i frame) 0)))
  (spu-go slot 0)
  (spu-tick 1000)                       ; up to the codec's stop, decoded
  (spu-tick 1000)                       ; its bi r0, back to the caller's stop 0
  (check "the SPU came back from the codec to its stop 0"
         (list (spu-reg-word slot 3) (isa.spu:spu-stop-code (spu-cpu slot)))
         (list #x2C900 0))
  (check "bytes consumed, bytes per channel"
         (list (spu-ls-u32 slot #x3F980) (spu-ls-u32 slot #x3F990)) '(384 8))
  (check "channel 0's samples: the stand-in's (byte - 128) * 256"
         (loop for i below 4 collect (s16 (ls-u16 slot (+ #x2C900 (* 2 i)))))
         (loop for b in '(#xFF #xFA #x94 #x60) collect (* (- b 128) 256)))
  (check "the work area at r9 names the stream's decoder" (list (hexs (spu-ls-u32 slot #x34100)) (spu-ls-u32 slot #x34104))
         (list "5853504D" 0))
  (check "channel 1's, 0x1000 bytes on: + 1"
         (loop for i below 4 collect (s16 (ls-u16 slot (+ #x2D900 (* 2 i)))))
         (loop for b in '(#xFF #xFA #x94 #x60) collect (+ (* (- b 128) 256) 1)))
  ;; a frame that is not MPEG audio: -1, said
  (setf (aref (isa.spu:spu-ls (spu-cpu slot)) #x32900) 0)
  (spu-ls-put32 slot #x3F980 #x55555555)
  (spu-go slot 0)
  (spu-tick 1000)
  (spu-tick 1000)
  (check "not a frame: r3 -1, nothing consumed"
         (list (hexs (spu-reg-word slot 3)) (hexs (spu-ls-u32 slot #x3F980))) '("FFFFFFFF" "55555555")))
