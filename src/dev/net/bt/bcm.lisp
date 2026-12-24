;;;; bcm.lisp - Broadcom's (Cypress's) BCM4356A3 as a kind of the H4 controller: its identity and vendor commands.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The Switch's Wi-Fi and Bluetooth chip is a Broadcom BCM4356 ([SWITCHBREW]
;;;; "Hardware": "Broadcom BCM4356XKUBG" on every motherboard listed), its
;;;; Bluetooth part the BCM4356A3, which Horizon's bluetooth sysmodule (the
;;;; Broadcom BSA stack) drives over H4 on UART-D ([SWITCHBREW] "Bluetooth
;;;; Driver services", "Notes" and "Versions": the config strings
;;;; BCM4356A3_001.004.009.0045.0000 to CYW4356A3_001.004.009.0092.0095;
;;;; "Bus services": UART-D is the Bluetooth port).
;;;;
;;;; Its identity, as a remote device reads it ([SWITCHBREW] "Bluetooth
;;;; Driver services", "Notes": hcitool info of a Switch on 1.0.0-11.0.0):
;;;; LMP version 4.2 (8), LMP subversion 2409h, manufacturer Broadcom (15),
;;;; the LMP features page 0 BF FE CF FE DB FF 7B 87, page 1 (the host's
;;;; features) 0F, page 2 7F 0B. The local Read_Local_Version_Information
;;;; gives the same LMP values; the rest is *unverified*:
;;;;   * the HCI version 8, the LMP's;
;;;;   * the HCI revision: its bits 11:0 the build, 0 in the chip's ROM and
;;;;     the patch's build once a patch is launched, as [LINUXBTBCM]'s
;;;;     btbcm_initialize prints them ("build %4.4u", rev & 0FFFh); 92
;;;;     (005Ch) is the build of the config string 001.004.009.0092 (10.0.0
;;;;     on), read as [LINUXBTBCM] names its parts *(the reading of the
;;;;     string and the ROM's 0 from memory)*;
;;;;   * the buffers: 1021-byte ACL packets, 8 of them, 64-byte SCO
;;;;     packets, 1 of them; LE packets in the ACL buffers (0, 0); 32
;;;;     entries in the LE filter accept list; every LE state of a 4.2
;;;;     controller (bits 40:0); LE features: LE Encryption only;
;;;;   * BD_ADDR 98:B6:E9:00:00:01, Nintendo's OUI ([SWITCHBREW] hcitool:
;;;;     "Nintendo Co.,Ltd (98-B6-E9)") and the model's device part: Horizon
;;;;     writes the console's own with Write BD_ADDR.
;;;;
;;;; The vendor commands (OGF 3Fh), each answered with Command Complete,
;;;; Status 0:
;;;;   FC01h Write BD_ADDR (6 bytes, the address) ([LINUXBTBCM]
;;;;         btbcm_set_bdaddr);
;;;;   FC18h Update UART Baud Rate (a zero u16, the rate u32) ([LINUXHCIBCM]
;;;;         bcm_set_baudrate): the chip answers at the old rate, then
;;;;         takes the new one; no rate is checked on the line (src/dev/io/serial);
;;;;   FC45h Write UART Clock Setting (1 byte) ([LINUXHCIBCM]);
;;;;   FC27h Write Sleep Mode (12 bytes, [LINUXBTBCM] struct
;;;;         bcm_set_sleep_mode): kept; the chip never sleeps in the model;
;;;;   FC1Ch Write PCM Int Params (5 bytes), FC1Dh Read PCM Int Params (the
;;;;         5 bytes back, 0 before a write *(unverified)*) ([LINUXBTBCM]);
;;;;   FC2Eh Download Minidriver, then the patch's own commands, FC4Ch Write
;;;;         RAM (an address u32 and data), and at its end FC4Eh Launch RAM
;;;;         ([LINUXBTBCM] btbcm_patchram sends the .hcd file's commands as
;;;;         they are: the names of FC4Ch and FC4Eh are *unverified*, from
;;;;         memory). The patch is acknowledged and not run: its bytes are
;;;;         counted (BT-PATCH-BYTES) and Launch RAM marks it launched.
;;;;   FD98h (7 bytes; Horizon 23.0.0's bt sends 01 FD FF 00 00 00 02 after
;;;;         its setup and EIR): no public document names it (not in
;;;;         [LINUXBTBCM], [LINUXHCIH] or [WSBTVENDOR]'s Broadcom table). It
;;;;         is acknowledged, Status 0 and no return parameter *(unverified:
;;;;         what the chip returns)*: answered Unknown HCI Command, bt stops
;;;;         at once with the message "getbuf: out of buffers" and asks for
;;;;         fatal:u, so the real chip takes it.
;;;; Any other vendor command is not described: Unknown HCI Command (the
;;;; bt sysmodule goes on past FC16h, FC6Eh, FC79h, FCC3h, FCE9h, FD53h
;;;; answered so).

(in-package :dev.net.bt)

(defun bcm4356a3-identity (bt)
  (declare (type bt-hci bt))
  (setf (bt-hci-ver bt) 8 (bt-hci-rev bt) (if (= (bt-patched bt) 1) #x005C 0) (bt-lmp-ver bt) 8 (bt-company bt) 15
        (bt-lmp-subver bt) #x2409 (bt-max-page bt) 2
        (bt-acl-len bt) 1021 (bt-sco-len bt) 64 (bt-acl-num bt) 8 (bt-sco-num bt) 1
        (bt-le-features bt) 1 (bt-le-acl-len bt) 0 (bt-le-acl-num bt) 0 (bt-accept-size bt) 32
        (bt-le-states bt) #x1FFFFFFFFFF (bt-default-bdaddr bt) #x98B6E9000001)
  (setf (aref (bt-features bt) 0) #x877BFFDBFECFFEBF
        (aref (bt-features bt) 1) #x0F
        (aref (bt-features bt) 2) #x0B7F)
  nil)

(defcommands bcm-hci
  :width 16 :state (bt-hci bt) :with ((l serial-link)) :answers u32 :unknown (0)
  :doc "Broadcom's vendor commands by their HCI opcode: each answers 1, one not described 0")
(definsn bcm-hci write-bd-addr "1111110000000001" (:doc "FC01h Write BD_ADDR")
  (setf (bt-bdaddr bt) (logior (bt-p32 bt 0) (ash (bt-p16 bt 4) 32)))
  (bt-ok bt l insn) 1)
(definsn bcm-hci update-baud-rate "1111110000011000" (:doc "FC18h: answered at the old rate, then the new one")
  (bt-ok bt l insn)
  (setf (bt-baud bt) (bt-p32 bt 2))
  (say 2 "bt: UART rate " (udec (bt-baud bt)) " baud")
  1)
(definsn bcm-hci write-uart-clock "1111110001000101" (:doc "FC45h") (bt-ok bt l insn) 1)
(definsn bcm-hci download-minidriver "1111110000101110" (:doc "FC2Eh") (bt-ok bt l insn) 1)
(definsn bcm-hci write-pcm-params "1111110000011100" (:doc "FC1Ch Write PCM Int Params")
  (setf (bt-pcm bt) (logior (bt-p32 bt 0) (ash (bt-p8 bt 4) 32)))
  (bt-ok bt l insn) 1)
(definsn bcm-hci write-sleep-mode "1111110000100111" (:doc "FC27h: kept")
  (setf (bt-sleep-mode bt) (bt-p8 bt 0))
  (bt-ok bt l insn) 1)
(definsn bcm-hci read-pcm-params "1111110000011101" (:doc "FC1Dh: the 5 bytes back")
  (bt-cc bt insn 0) (bt-rn bt (bt-pcm bt) 5) (bt-ev-send bt l) 1)
(definsn bcm-hci write-ram "1111110001001100" (:doc "FC4Ch: the patch's bytes, counted")
  (setf (bt-patch-bytes bt) (+ (bt-patch-bytes bt) (max 4 (bt-plen bt)) -4))
  (bt-ok bt l insn) 1)
(definsn bcm-hci fd98 "1111110110011000" (:doc "FD98h: named by no public document") (bt-ok bt l insn) 1)
(definsn bcm-hci launch-ram "1111110001001110" (:doc "FC4Eh: the patch marked launched")
  (setf (bt-patched bt) 1 (bt-hci-rev bt) #x005C)
  (say 2 "bt: patch of " (udec (bt-patch-bytes bt)) " bytes launched (acknowledged, not run)")
  (bt-ok bt l insn) 1)
(define-commands bcm-hci :run bcm-vendor)
