;;;; cardstart.lisp - lle: a card's start from its reset: the plain commands, KEY1's, the game's, and the ARM7's DMA from the card.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Only the static subset (docs/lisp.md): ctil evaluates it (nds_card_start,
;;;; with runboot.lisp) and lowers it to C (lower_nds_card_start); both must
;;;; print tests/golden/nds_card_start.out. Nothing is a console's or a
;;;; game's: the table that KEY1 starts from (at 30h of the ARM7 BIOS) and the
;;;; card are numbers counted up here, and no CPU runs. This file takes the
;;;; firmware's part (card.lisp's header lists the commands), encrypting
;;;; KEY1's commands itself.
;;;;
;;;; - the secure area encrypted, then decrypted, is what it was
;;;; - in its reset (ROMCTRL bit 29 never set) the card answers 0
;;;; - plain: 9Fh reads FFh, 00h the header, 90h the chip ID; a game's command
;;;;   (B7h) is none yet
;;;; - KEY1: 1xh the chip ID, 2xh the secure area's block 4 as the card holds
;;;;   it, a block of 4 KiB read round once more
;;;; - the game's: B7h, where below 8000h reads 8000h on
;;;; - DMA 7 in mode 2, 100h words over two blocks of 200h bytes, its
;;;;   interrupt after the second one
;;;; - the same channel from main memory, with repeat: a round a block, and
;;;;   it ends
;;;; - the secure area as an image can have it, put into the slot: its ID
;;;;   destroyed, its ID there, encrypted: the same bytes; zeros: neither

(in-package :sys.nds)

(defconstant +t-code+ #x45505358)        ; "XSPE"

(defun t-hex (name v)
  (declare (type u32 v))
  (host-write-string name)
  (host-write-string " ")
  (host-write-hex v 8)
  (host-newline)
  nil)

(defun t-send (hi lo size)
  "the command HI, LO (its first and last four bytes, big-endian) for a block of ROMCTRL's SIZE"
  (declare (type u32 hi lo size))
  (dotimes (i 4)
    (bus7-write 8 (+ #x040001A8 i) (logand (ash hi (- (* 8 (- 3 i)))) #xFF))
    (bus7-write 8 (+ #x040001AC i) (logand (ash lo (- (* 8 (- 3 i)))) #xFF)))
  (bus7-write 32 #x040001A4 (logior #xA0000000 (ash size 24)))
  nil)

(defun t-send-key1 (hi lo size)
  (declare (type u32 hi lo size))
  (setq *k1-x* lo *k1-y* hi)
  (key1-encrypt)
  (t-send *k1-y* *k1-x* size)
  nil)

(defun t-word () (bus7-read 32 #x04100010))
(defun t-skip (n) (declare (type u32 n)) (dotimes (i n) (t-word)) nil)

(defun t-secure (name w0 w1)
  "a decrypted area with the ID words W0, W1 inserted: what SECURE-INSERT did, and whether it is the card's bytes,
   which are at 02003000h"
  (declare (type u32 w0 w1))
  (let ((area (+ +main-base+ #x4000)) (same 1))
    (declare (type u32 area same))
    (dotimes (i #x200) (mem-write 32 (+ area (* 4 i)) (wrap 32 (+ #xC0004000 (* 4 i))) :le))
    (mem-write 32 area w0 :le)
    (mem-write 32 (+ area 4) w1 :le)
    (t-hex name (secure-insert area))
    (dotimes (i #x200)
      (unless (= (mem-read 32 (+ area (* 4 i)) :le) (mem-read 32 (+ +main-base+ #x3000 (* 4 i)) :le)) (setq same 0)))
    (t-hex "  the card's bytes" same))
  nil)

(define-entry main "main" ()
  (setq *fmt-verbose* 0)
  (board-power-on)
  (dotimes (i +key1-words+)
    (mem-write 32 (+ +bios7-store+ +key1-table-at+ (* 4 i)) (wrap 32 (+ (* i #x9E3779B1) #x1234567)) :le))
  (dotimes (i #x2800) (mem-write 32 (+ +card-base+ (* 4 i)) (wrap 32 (+ #xC0000000 (* 4 i))) :le))
  (setq *arm7-lle* 1 *card-size* #xA000 *gamecode* +t-code+ *chip-id* (chip-id-of #x100000))
  (key1-secure-encrypt (+ +card-base+ #x4000) (+ +bios7-store+ +key1-table-at+) +t-code+)
  (t-hex "the secure area's word 2, encrypted" (mem-read 32 (+ +card-base+ #x4008) :le))
  (guest-move +main-base+ (+ +card-base+ #x4000) #x800)
  (t-hex "decrypted again" (if (key1-secure-decrypt +main-base+ (+ +bios7-store+ +key1-table-at+) +t-code+)
                               (mem-read 32 (+ +main-base+ 8) :le) 0))
  (board-boot)
  (setq *exmemcnt* #xE880)               ; the slot the ARM7's
  (board-cpu-switch 1)
  (bus7-write 16 #x040001A0 #xC000)
  ;; bit 31 alone: the card is still in its reset
  (dotimes (i 8) (bus7-write 8 (+ #x040001A8 i) (if (= i 0) #x90 0)))
  (bus7-write 32 #x040001A4 #x87000000)
  (t-hex "in its reset, 90h" (t-word))
  (t-send #x9F000000 0 1)
  (t-hex "9Fh" (t-word)) (t-skip 127)
  (t-send #x00000000 0 1)
  (t-skip 3)
  (t-hex "00h, the header's word 3" (t-word)) (t-skip 124)
  (t-send #x90000000 0 7)
  (t-hex "90h" (t-word))
  (t-send #xB7000080 0 7)
  (t-hex "B7h, too early" (t-word))
  (t-send #x3C000000 0 0)
  (t-send-key1 #x4ABCDEF0 #x12345678 0)
  (t-send-key1 #x1ABCDEF0 #x12345678 7)
  (t-hex "KEY1 1xh" (t-word))
  (t-send-key1 #x2ABC4EF0 #x12345678 4)
  (t-hex "KEY1 2xh, block 4" (t-word)) (t-word)
  (t-hex "its word 2" (t-word)) (t-skip 1021)
  (t-send-key1 #x2ABC5EF0 #x12345678 5)
  (t-hex "KEY1 2xh, block 5" (t-word)) (t-skip 1023)
  (t-hex "and round again" (t-word)) (t-skip 1023)
  (t-send-key1 #xAABCDEF0 #x12345678 0)
  (t-send #xB7000000 0 1)
  (t-hex "B7h at 0" (t-word)) (t-skip 127)
  (t-send #xB7000090 0 1)
  (t-hex "B7h at 9000h" (t-word)) (t-skip 127)
  (t-send #xB8000000 0 7)
  (t-hex "B8h" (t-word))
  ;; DMA 7 (the ARM7's channel 3): 100h words from the port, whose address stays, to main memory
  (bus7-write 32 #x04000214 #xFFFFFFFF)
  (bus7-write 32 #x040000D4 #x04100010)
  (bus7-write 32 #x040000D8 #x02001000)
  (bus7-write 32 #x040000DC (logior #xE5000000 #x100))
  (t-send #xB7000080 0 1)
  (t-hex "DMA, IF after a block" (logand (bus7-read 32 #x04000214) #x00080800))
  (t-hex "its last word" (mem-read 32 (+ +main-base+ #x11FC) :le))
  (t-hex "the next" (mem-read 32 (+ +main-base+ #x1200) :le))
  (t-send #xB7000090 0 1)
  (t-hex "IF after two" (logand (bus7-read 32 #x04000214) #x00080800))
  (t-hex "the next" (mem-read 32 (+ +main-base+ #x1200) :le))
  (t-hex "DMA 7's control" (bus7-read 32 #x040000DC))
  (bus7-write 32 #x040000DC 0)
  (mem-write 32 (+ +main-base+ #x2000) #x87654321 :le)
  (bus7-write 32 #x040000D4 #x02002000)
  (bus7-write 32 #x040000D8 #x02002100)
  (bus7-write 32 #x040000DC #xA7000001)
  (t-send #xB7000080 0 1)
  (t-hex "DMA from main memory" (mem-read 32 (+ +main-base+ #x2100) :le))
  (t-hex "the card's next word" (t-word))
  (bus7-write 32 #x040000DC 0)
  (guest-move (+ +main-base+ #x3000) (+ +card-base+ #x4000) #x800)
  (t-secure "the ID destroyed" #xE7FFDEFF #xE7FFDEFF)
  (t-secure "the ID there" #x72636E65 #x6A624F79)
  (guest-move (+ +main-base+ #x4000) (+ +card-base+ #x4000) #x800)
  (t-hex "encrypted" (secure-insert (+ +main-base+ #x4000)))
  (t-hex "  its word 2" (mem-read 32 (+ +main-base+ #x4008) :le))
  (guest-zero (+ +main-base+ #x4000) #x800)
  (t-hex "zeros" (secure-insert (+ +main-base+ #x4000)))
  0)
