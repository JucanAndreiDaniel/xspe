;; The firmware's fonts (flash.lisp): each font file of /dev_flash/data/font opens as the open
;; stand-in of its script, read-only, through cellFs. The stand-ins here are four short files
;; of the test's, put where the build keeps the real ones (FLASH-FONT-PATH).
(in-package :sys.ps3.lv2)

(hle-reset)
(defparameter *m* #x00200000)

(defun stand-in-path (which)
  (peek-string (+ *m* #x2000) (flash-font-path which (+ *m* #x2000))))

(defparameter *stand-ins* '("Latin face" "Japanese face, longer" "Simplified Chinese face" "Korean"))

(check "four stand-ins, each a file of its own"
       (let ((paths (loop for w below 4 collect (stand-in-path w))))
         (list (count 0 paths :key #'length) (length (remove-duplicates paths :test #'string=))
               (stand-in-path 4)))
       (list 0 4 ""))
(loop for w below 4 for text in *stand-ins*
      do (lib:ref-host-file-put (stand-in-path w) (map 'list #'char-code text)))

(defparameter *fonts*
  '((0 "RD-R-LATIN" "RD-L-LATIN" "RD-B-LATIN" "RD-R-LATIN2" "RD-L-LATIN2" "RD-B-LATIN2" "MT-R-LATIN"
       "SR-R-LATIN" "SR-R-LATIN2" "VR-R-LATIN" "VR-R-LATIN2")
    (1 "NR-R-JPN" "NR-L-JPN" "NR-B-JPN" "SR-R-JPN")
    (2 "DH-R-CGB")
    (3 "YG-R-KOR")))

(defun font-path (name) (concatenate 'string "/dev_flash/data/font/SCE-PS3-" name ".TTF"))

(let ((cpu (make-cpu)) (fs (hle-module "sys_fs")) (path (+ *m* #x100)) (fdp (+ *m* #x200)) (nread (+ *m* #x300))
      (sb (+ *m* #x400)) (pos (+ *m* #x500)) (buf (+ *m* #x1000)))
  ;; every font file of the firmware: its script's stand-in, whole
  (loop for (which . names) in *fonts*
        do (let ((text (nth which *stand-ins*)))
             (dolist (name names)
               (poke-string path (font-path name))
               (call cpu fs (nid "cellFsStat") path sb)
               (check (concatenate 'string name ": stat, a read-only file of the stand-in's size")
                      (list (r3 cpu) (guest-ref cell-fs-stat size sb) (guest-ref cell-fs-stat mode sb))
                      (list cell_ok (length text) (logior cell_fs_s_ifreg #o444)))
               (call cpu fs (nid "cellFsOpen") path cell_fs_o_rdonly fdp 0 0)
               (let ((fd (mem-read 32 fdp)))
                 (call cpu fs (nid "cellFsRead") fd buf #x100 nread)
                 (check (concatenate 'string name ": the stand-in's bytes")
                        (list (r3 cpu) (peek-string buf (mem-read 64 nread))) (list cell_ok text))
                 (call cpu fs (nid "cellFsClose") fd)))))
  ;; one descriptor: reads in parts, the end, a seek, fstat, no writing
  (poke-string path (font-path "SR-R-JPN"))
  (call cpu fs (nid "cellFsOpen") path cell_fs_o_rdonly fdp 0 0)
  (let ((fd (mem-read 32 fdp)))
    (call cpu fs (nid "cellFsRead") fd buf 8 nread)
    (check "read 8" (list (r3 cpu) (peek-string buf (mem-read 64 nread))) (list cell_ok "Japanese"))
    (call cpu fs (nid "cellFsRead") fd buf 6 nread)
    (check "read on" (list (r3 cpu) (peek-string buf (mem-read 64 nread))) (list cell_ok " face,"))
    (call cpu fs (nid "cellFsRead") fd buf #x100 nread)
    (check "read to the end" (list (r3 cpu) (peek-string buf (mem-read 64 nread))) (list cell_ok " longer"))
    (call cpu fs (nid "cellFsRead") fd buf #x100 nread)
    (check "read at the end" (list (r3 cpu) (mem-read 64 nread)) (list cell_ok 0))
    (call cpu fs (nid "cellFsLseek") fd -6 cell_fs_seek_end pos)
    (call cpu fs (nid "cellFsRead") fd buf 4 nread)
    (check "seek from the end, read" (list (mem-read 64 pos) (peek-string buf (mem-read 64 nread))) (list 15 "long"))
    (call cpu fs (nid "cellFsFstat") fd sb)
    (check "fstat" (list (r3 cpu) (guest-ref cell-fs-stat size sb)) (list cell_ok 21))
    (call cpu fs (nid "cellFsWrite") fd buf 4 nread)
    (check "write: no such descriptor for writing" (r3 cpu) cell_ebadf)
    ;; a descriptor holds no host file: more reads than the host has handles
    (dotimes (i 40)
      (call cpu fs (nid "cellFsLseek") fd 0 cell_fs_seek_set pos)
      (call cpu fs (nid "cellFsRead") fd buf 8 nread))
    (check "the 40th read" (list (r3 cpu) (peek-string buf (mem-read 64 nread))) (list cell_ok "Japanese"))
    (call cpu fs (nid "cellFsClose") fd)
    (check "close" (r3 cpu) cell_ok))
  (call cpu fs (nid "cellFsOpen") path (logior cell_fs_o_wronly cell_fs_o_creat) fdp 0 0)
  (check "open for writing: read-only" (r3 cpu) cell_erofs)
  ;; names the firmware does not have: on no mount, as any other file of the flash
  (dolist (name '("/dev_flash/data/font/SCE-PS3-XX-R-LATIN.TTF" "/dev_flash/data/font/SCE-PS3-SR-R-JPN.TTFx"
                  "/dev_flash/data/font/sce-ps3-sr-r-jpn.ttf" "/dev_flash/data/font" "/dev_flash/data/font/"
                  "/dev_flash/data/fonts/SCE-PS3-SR-R-JPN.TTF"))
    (poke-string path name)
    (call cpu fs (nid "cellFsOpen") path cell_fs_o_rdonly fdp 0 0)
    (check (concatenate 'string "no font: " name) (r3 cpu) cell_enotmounted))
  ;; "." and ".." are resolved before the name is looked at
  (poke-string path "/dev_flash/data/./font/x/../SCE-PS3-YG-R-KOR.TTF")
  (call cpu fs (nid "cellFsStat") path sb)
  (check "a path with dots" (list (r3 cpu) (guest-ref cell-fs-stat size sb)) (list cell_ok 6))
  ;; a stand-in the build could not fetch: its fonts refused by name, the others there
  (remhash (stand-in-path 2) lib::*ref-host-files*)
  (poke-string path (font-path "DH-R-CGB"))
  (call cpu fs (nid "cellFsOpen") path cell_fs_o_rdonly fdp 0 0)
  (check "open with no stand-in" (r3 cpu) cell_enoent)
  (call cpu fs (nid "cellFsStat") path sb)
  (check "stat with no stand-in" (r3 cpu) cell_enoent)
  (poke-string path (font-path "YG-R-KOR"))
  (call cpu fs (nid "cellFsStat") path sb)
  (check "another script's is there" (r3 cpu) cell_ok))
