;;;; codec.lisp - the firmware's SPU audio codecs (/dev_flash/sys/external/flash*.pic), decoded on the host.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A game's audio library (MultiStream) reads flashMP3.pic from the
;;;; firmware's flash, an SPU ELF, and its SPU mixer loads the code into its
;;;; local store and calls it once per MP3 frame. The HLE has no firmware:
;;;; opening that file gives an SPU ELF of ours (fs.lisp) whose code is a stop
;;;; with a code of the HLE's (CODEC-TRAP-MP3) and then bi r0. The SPU runner
;;;; (spu.lisp) hands that stop here: the frame is decoded by the media layer
;;;; (src/lib/media.lisp) and the SPU goes on to the bi r0, back to the
;;;; mixer, as the real codec returns.
;;;;
;;;; The library's PPU side checks the ELF (the magic, machine 23: SPU) and
;;;; describes it for the mixer from its sections (the ones with SHF_ALLOC):
;;;; +4 where the code starts in the file, +8 the lowest section address, +12
;;;; the size from the first section's bytes to the last's end, rounded up to
;;;; 16, +16 e_entry. The mixer copies that much code from there to its codec
;;;; area and runs it at the area + (e_entry - the lowest address). The call, as the
;;;; mixer makes it: r3 the frame in the local store, r4 the local store
;;;; address of the word that gets the bytes consumed, r5 of the word that
;;;; gets the bytes of PCM per channel, r6 the PCM area, r7..r12 the codec's
;;;; work areas, r13 0. The real codec keeps a stream's state in those areas,
;;;; which the mixer may move between streams; ours keeps it on the host, and
;;;; marks r9's area with CODEC-MARK and the index of its decoder, so a
;;;; stream's decoder goes where its area goes. It returns in r3 the
;;;; address of the PCM: each channel's signed 16-bit big-endian samples,
;;;; 0x1000 bytes from the one before; 0 when the frame gave no samples yet;
;;;; -1 for a frame it can not decode. All of it read from the mixer's code
;;;; (its loader and its calls), the firmware's codec not being at hand.

(in-package :sys.ps3.lv2)

(defconstant codec-trap-mp3 #x3F70)    ; the stop code of our flashMP3.pic's entry
(defconstant codec-image-size #x200)   ; the mixer copies whole 128-byte blocks from the code on
(defconstant codec-image-code #x100)    ; the code's offset in the file
(defconstant codec-channel-stride #x1000)
(defconstant codec-max #x10)            ; decoders open at once: one per SPU and stream
(defconstant spu-insn-bi-r0 #x35000000)

(defun codec-image-byte (codec off)
  "byte OFF of the flash image of CODEC (CODEC-TRAP-): a big-endian ELF32 for the SPU, its section headers at
   0x40 (a null one, then the code's: PROGBITS, ALLOC and EXECINSTR, at address 0), its 8 bytes of code at 0x100"
  (declare (type (unsigned-byte 32) codec off))
  (let ((w (case (ash off -2)
             (0 #x7F454C46)                            ; \x7F E L F
             (1 #x01020100)                            ; 32-bit, big-endian, version 1
             (4 #x00020017)                            ; ET_EXEC, EM_SPU
             (5 1)                                     ; e_version
             (8 #x40)                                  ; e_shoff (e_entry 0: the code's first word)
             (10 #x00340028)                           ; e_ehsize 52, e_phentsize 40
             (11 #x00000028)                           ; e_phnum 0, e_shentsize 40
             (12 #x00020000)                           ; e_shnum 2, e_shstrndx 0
             (#x1B 1)                                  ; the code: SHT_PROGBITS
             (#x1C 6)                                  ; SHF_ALLOC | SHF_EXECINSTR
             (#x1E codec-image-code)                   ; its offset, at address 0
             (#x1F 8)                                  ; its size
             (#x22 16)                                 ; its alignment
             (#x40 codec)                              ; the entry: stop CODEC
             (#x41 spu-insn-bi-r0)                     ; return to the caller
             (t 0))))
    (if (>= off codec-image-size) 0 (ldb (byte 8 (* 8 (- 3 (logand off 3)))) w))))

(defun codec-flash-path (ea len)
  "the CODEC-TRAP- of the flash codec the LEN-byte guest path at EA names, or 0"
  (declare (type (unsigned-byte 32) ea len))
  (if (and (= len 36) (guest-bytes= ea "/dev_flash/sys/external/flashMP3.pic")) codec-trap-mp3 0))

;;; ---- the decoders ----------------------------------------------------------------------------

(defconstant codec-mark #x5853504D)     ; "XSPM": a work area our decoder index lives in

(declaim (type (simple-array (signed-byte 32) (16)) *codec-handle*)
         (type (unsigned-byte 32) *codec-said* *codec-next*))
(defparameter *codec-handle* (make-array 16 :element-type '(signed-byte 32) :initial-element -1))
(defparameter *codec-said* 0)           ; the media layer's refusal is said once
(defparameter *codec-next* 0)           ; the entry a new stream takes when all are used

(defun codec-reset ()
  (dotimes (i codec-max)
    (when (>= (aref *codec-handle* i) 0) (lib:host-media-close (aref *codec-handle* i)))
    (setf (aref *codec-handle* i) -1))
  (setq *codec-said* 0 *codec-next* 0))

(defun codec-decoder (slot area)
  "the media handle of the stream whose work area is at local store AREA of SPU SLOT: the one its mark names, or
   one opened for it (the oldest entry closed when all 16 are used) -> it, or a negative HOST-MEDIA- code"
  (declare (type (unsigned-byte 32) slot area))
  (let ((i (spu-ls-u32 slot (+ area 4))))
    (if (and (= (spu-ls-u32 slot area) codec-mark) (< i codec-max) (>= (aref *codec-handle* i) 0))
        (aref *codec-handle* i)
        (let ((e codec-max))
          (dotimes (k codec-max)
            (when (and (= e codec-max) (< (aref *codec-handle* k) 0)) (setq e k)))
          (when (= e codec-max)
            (setq e *codec-next* *codec-next* (mod (+ *codec-next* 1) codec-max))
            (lib:host-media-close (aref *codec-handle* e)))
          (let ((h (lib:host-media-open lib:media-mp3)))
            (setf (aref *codec-handle* e) h)
            (when (>= h 0)
              (spu-ls-put32 slot area codec-mark)
              (spu-ls-put32 slot (+ area 4) e))
            h)))))

(defun codec-mp3-length (b1 b2)
  "the bytes of the MPEG audio layer III frame whose header's second and third bytes are B1 B2, or 0"
  (declare (type (unsigned-byte 32) b1 b2))
  (let* ((version (ldb (byte 2 3) b1)) (layer (ldb (byte 2 1) b1))
         (bi (ldb (byte 4 4) b2)) (si (ldb (byte 2 2) b2)) (pad (ldb (byte 1 1) b2))
         (mpeg1 (if (= version 3) 1 0)))
    (if (or (/= (logand b1 #xE0) #xE0) (= version 1) (/= layer 1) (= bi 0) (= bi 15) (= si 3))
        0
        (let ((kbps (if (= mpeg1 1)
                        (case bi (1 32) (2 40) (3 48) (4 56) (5 64) (6 80) (7 96) (8 112) (9 128) (10 160)
                          (11 192) (12 224) (13 256) (t 320))
                        (case bi (1 8) (2 16) (3 24) (4 32) (5 40) (6 48) (7 56) (8 64) (9 80) (10 96)
                          (11 112) (12 128) (13 144) (t 160))))
              (hz (case si (0 44100) (1 48000) (t 32000))))
          (declare (type (unsigned-byte 32) kbps hz))
          (cond ((= version 2) (setq hz (floor hz 2)))         ; MPEG-2
                ((= version 0) (setq hz (floor hz 4))))        ; MPEG-2.5
          (+ (floor (* (if (= mpeg1 1) 144000 72000) kbps) hz) pad)))))

(defun codec-ls-byte (slot a)
  (declare (type (unsigned-byte 32) slot a))
  (aref (isa.spu:spu-ls (spu-cpu slot)) (logand a #x3FFFF)))

(defun codec-ls-put16 (slot a v)
  "the 16-bit V at local store address A of SLOT, big-endian"
  (declare (type (unsigned-byte 32) slot a v))
  (let ((ls (isa.spu:spu-ls (spu-cpu slot))))
    (setf (aref ls (logand a #x3FFFF)) (ldb (byte 8 8) v)
          (aref ls (logand (+ a 1) #x3FFFF)) (ldb (byte 8 0) v))))

(defun codec-refuse (slot what code)
  "the frame of SLOT is not decoded: say why (the media layer's refusal once), r3 -1"
  (declare (type (unsigned-byte 32) slot what) (type (signed-byte 32) code))
  (cond ((= what 0)
         (when (= *codec-said* 0)
           (setq *codec-said* 1)
           (if (= code lib:host-media-unbuilt)
               (lib:say 0 "codec: flashMP3.pic decodes nothing: this build has no FFmpeg (media " (dec code) ")")
               (lib:say 0 "codec: flashMP3.pic decodes nothing: the media layer refused an MP3 decoder ("
                        (dec code) ")"))))
        (t (lib:say 1 "codec: the frame at local store " (hex (spu-reg-word slot 3) 5) " of SPU " (udec slot)
                    " is not MP3 audio (" (hex (codec-ls-byte slot (spu-reg-word slot 3)) 2)
                    (hex (codec-ls-byte slot (+ (spu-reg-word slot 3) 1)) 2)
                    (hex (codec-ls-byte slot (+ (spu-reg-word slot 3) 2)) 2) ", media " (dec code) ")")))
  (spu-set-reg-word slot 3 #xFFFFFFFF))

(defun codec-call (slot code)
  "SPU SLOT stopped at the entry of the flash codec CODE: decode the frame its call names"
  (declare (type (unsigned-byte 32) slot code) (ignore code))
  (let* ((in (spu-reg-word slot 3)) (consumed (spu-reg-word slot 4)) (out-bytes (spu-reg-word slot 5))
         (pcm (spu-reg-word slot 6)) (h (codec-decoder slot (spu-reg-word slot 9)))
         (len (codec-mp3-length (codec-ls-byte slot (+ in 1)) (codec-ls-byte slot (+ in 2)))))
    (declare (type (unsigned-byte 32) len))
    (cond ((< h 0) (codec-refuse slot 0 h))
          ((or (/= (codec-ls-byte slot in) #xFF) (= len 0)) (codec-refuse slot 1 0))
          (t
           (dotimes (i len) (lib:host-media-put h i (codec-ls-byte slot (+ in i))))
           (let ((n (lib:host-media-decode h len)))
             (cond ((< n 0) (codec-refuse slot 1 n))
                   (t
                    (spu-ls-put32 slot consumed len)
                    (let ((samples (min n (floor codec-channel-stride 2))) (channels (lib:host-media-channels h)))
                      (declare (type (unsigned-byte 32) samples channels))
                      (dotimes (ch channels)
                        (dotimes (i samples)
                          (codec-ls-put16 slot (+ pcm (* ch codec-channel-stride) (* 2 i))
                                          (logand (lib:host-media-sample h ch i) #xFFFF))))
                      (spu-ls-put32 slot out-bytes (* 2 samples))
                      (spu-set-reg-word slot 3 (if (= samples 0) 0 pcm))))))))))
