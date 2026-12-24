;;;; consts.lisp - the Xbox 360 kernel's libraries, status codes and the addresses of its data and thunks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :os.x360krnl)

(defconstant +lib-xboxkrnl+ 1)
(defconstant +lib-xam+      2)

;; NTSTATUS codes
(defconstant +status-success+           #x00000000)
(defconstant +status-unsuccessful+      #xC0000001)
(defconstant +status-not-implemented+   #xC0000002)
(defconstant +status-no-memory+         #xC0000017)
(defconstant +status-invalid-parameter+ #xC000000D)
(defconstant +error-device-not-conn+    1167)

;; where a title finds the kernel's memory: the virtual heap, the physical pool's start, the import thunks and the
;; exported variables
(defconstant +virt-heap-base+  #x40000000)
(defconstant +virt-heap-end+   #x6F000000)
(defconstant +phys-alloc-base+ #x01000000) ; physical pool starts at 16 MiB
(defconstant +hle-thunk-base+  #x80010000)
(defconstant +hle-thunk-size+  #x00020000)
(defconstant +xam-thunk-base+  (+ +hle-thunk-base+ #x10000))
(defconstant +kdata-base+      #x80030000)

;; Exported kernel data offsets inside +kdata-base+
(defconstant +kdata-krnl-version+   #x0000)
(defconstant +kdata-hw-info+        #x0010)
(defconstant +kdata-ts-bundle+      #x0030)
(defconstant +kdata-game-region+    #x0050)
(defconstant +kdata-vd-device+      #x0060)
(defconstant +kdata-vd-xam-device+  #x0080)
(defconstant +kdata-unknown-export+ #x0100)

;; xboxkrnl.exe's exported variables ([XENIA], [FREE60]): data, not calls, so svc.lisp does not declare them
(defconstant +ord-ex-console-game-region+     11)
(defconstant +ord-ke-timestamp-bundle+        141)
(defconstant +ord-xbox-krnl-version+          342)
(defconstant +ord-xbox-hardware-info+         344)
(defconstant +ord-vd-global-device+           439)
(defconstant +ord-vd-global-xam-device+       440)
