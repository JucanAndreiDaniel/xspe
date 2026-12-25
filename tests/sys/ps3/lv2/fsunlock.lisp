;;;; fsunlock.lisp - verify LV2 sys_fs releases sched_lock across blocking host I/O and defers concurrent close safely.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ps3.lv2)

;; Mock sched_lock tracking for ctil --eval so we can assert lock state inside host FS callbacks.
(defvar *test-sched-held* 1)
(defvar *test-unlock-count* 0)
(defvar *test-relock-count* 0)
(defvar *test-seen-unlocked* nil)
(defvar *test-on-read* nil)
(defvar *test-on-dirent* nil)
(defvar *test-force-read-err* nil)

(defun record-cb (tag)
  (push (list tag *test-sched-held* sched::*sched-unlocked* *fs-disc-busy* *fs-write-busy*)
        *test-seen-unlocked*))

(let ((orig-read (symbol-function 'host-fs-read))
      (orig-write (symbol-function 'host-fs-write))
      (orig-size (symbol-function 'host-fs-size))
      (orig-ftrunc (symbol-function 'host-fs-ftruncate))
      (orig-dirent (symbol-function 'host-fs-dirent)))
  (setf (symbol-function 'sched:host-sched-lock)
        (lambda ()
          (setq *test-sched-held* 1
                *test-relock-count* (+ *test-relock-count* 1))
          nil))
  (setf (symbol-function 'sched:host-sched-unlock)
        (lambda ()
          (setq *test-sched-held* 0
                *test-unlock-count* (+ *test-unlock-count* 1))
          nil))
  (setf (symbol-function 'sched:host-sched-held)
        (lambda () *test-sched-held*))

  (setf (symbol-function 'host-fs-read)
        (lambda (h ea n)
          (record-cb :read)
          (when *test-on-read*
            (let ((fn *test-on-read*))
              (setq *test-on-read* nil)
              (funcall fn h)))
          (if *test-force-read-err*
              (prog1 *test-force-read-err* (setq *test-force-read-err* nil))
              (funcall orig-read h ea n))))

  (setf (symbol-function 'host-fs-write)
        (lambda (h ea n)
          (record-cb :write)
          (funcall orig-write h ea n)))

  (setf (symbol-function 'host-fs-size)
        (lambda (h)
          (record-cb :size)
          (funcall orig-size h)))

  (setf (symbol-function 'host-fs-ftruncate)
        (lambda (h size)
          (record-cb :ftruncate)
          (funcall orig-ftrunc h size)))

  (setf (symbol-function 'host-fs-dirent)
        (lambda (path len index name max)
          (record-cb :dirent)
          (when *test-on-dirent*
            (let ((fn *test-on-dirent*))
              (setq *test-on-dirent* nil)
              (funcall fn)))
          (funcall orig-dirent path len index name max)))

  (setf (symbol-function 'disc-read)
        (lambda (lba off n ea)
          (declare (ignore lba))
          (record-cb :disc-read)
          (dotimes (j n)
            (mem-write 8 (+ ea j) (+ 65 (mod (+ off j) 26))))
          n)))

(hle-reset)
(ref-fs-reset)
(ref-fs-put "/dev_hdd0/stream.bin" "0123456789ABCDEF")
(ref-fs-put "/dev_hdd0/other.bin" "XYZ")

(let* ((cpu (make-cpu))
       (fs (hle-module "sys_fs"))
       (m (arena-alloc *user-arena* #x4000 #x1000))
       (path (+ m #x100))
       (path2 (+ m #x200))
       (fdp (+ m #x300))
       (fdp2 (+ m #x304))
       (buf (+ m #x400))
       (n (+ m #x500))
       (sb (+ m #x600))
       (de (+ m #x700)))
  (sched-host-set 1)
  (setq *test-sched-held* 1 *thr-current* 5 *test-unlock-count* 0 *test-relock-count* 0)

  ;; 1. sys_fs_read releases sched_lock during host-fs-read, bumps *sched-unlocked*, restores *thr-current*
  (poke-string path "/dev_hdd0/stream.bin")
  (call cpu fs (nid "cellFsOpen") path cell_fs_o_rdonly fdp 0 0)
  (check "open stream" (list (r3 cpu) (mem-read 32 fdp)) (list cell_ok 3))
  (setq *test-seen-unlocked* nil)
  (call cpu fs (nid "cellFsRead") 3 buf 6 n)
  (check "read result" (list (r3 cpu) (mem-read 64 n) (peek-string buf 6)) (list cell_ok 6 "012345"))
  (check "read unlocked cb" (first *test-seen-unlocked*) '(:read 0 1 0 0))
  (check "read relocked" (list *test-sched-held* sched::*sched-unlocked* *thr-current* (aref *fs-fd-busy* 0))
         (list 1 0 5 0))

  ;; 2. Error path from host-fs-read still re-acquires sched_lock and unpins fd cleanly
  (setq *test-seen-unlocked* nil *test-force-read-err* host-fs-eio)
  (call cpu fs (nid "cellFsRead") 3 buf 4 n)
  (check "read error code" (r3 cpu) cell_eio)
  (check "read error relocked" (list *test-sched-held* sched::*sched-unlocked* *thr-current* (aref *fs-fd-busy* 0))
         (list 1 0 5 0))

  ;; 3. Concurrent sys_fs_close while sys_fs_read is in-flight defers host-fs-close until read finishes
  (poke-string path2 "/dev_hdd0/other.bin")
  (let ((close-res 999) (second-close 999) (second-read 999) (open2-res 999) (open2-fd 0)
        (handle-still-open-during-read nil))
    (setq *test-on-read*
          (lambda (h)
            ;; Simulate another PPU thread acquiring sched_lock while Thread A is blocked in read(2)
            (setq *test-sched-held* 1 *thr-current* 9)
            (call cpu fs (nid "cellFsClose") 3)
            (setq close-res (r3 cpu))
            ;; Host handle h must STILL be open while Thread A's read is in flight!
            (setq handle-still-open-during-read (not (null (ref-fs-handle h))))
            ;; A second close or read on fd 3 must immediately fail with CELL_EBADF
            (call cpu fs (nid "cellFsClose") 3)
            (setq second-close (r3 cpu))
            (call cpu fs (nid "cellFsRead") 3 buf 2 n)
            (setq second-read (r3 cpu))
            ;; Opening another file must NOT reuse fd 3's slot or host handle h while read is in flight
            (call cpu fs (nid "cellFsOpen") path2 cell_fs_o_rdonly fdp2 0 0)
            (setq open2-res (r3 cpu) open2-fd (mem-read 32 fdp2))
            ;; Simulate Thread B releasing sched_lock before Thread A's read returns
            (setq *test-sched-held* 0)))
    (call cpu fs (nid "cellFsRead") 3 buf 4 n)
    (check "inflight read completed" (list (r3 cpu) (mem-read 64 n) (peek-string buf 4)) (list cell_ok 4 "6789"))
    (check "concurrent close returned ok" close-res cell_ok)
    (check "host handle kept alive during read" handle-still-open-during-read t)
    (check "second close ebadf" second-close cell_ebadf)
    (check "concurrent read on closing fd ebadf" second-read cell_ebadf)
    (check "concurrent open got distinct fd" (list open2-res open2-fd) (list cell_ok 4))
    ;; After read returned, deferred close ran: slot 0 & host handle 0 are now cleanly freed!
    (check "deferred close freed slot and host handle"
           (list (aref *fs-fd-host* 0) (aref *fs-fd-busy* 0) (aref *fs-fd-closing* 0) (null (ref-fs-handle 0)))
           (list -1 0 0 t))
    (check "thr-current restored after concurrent thread" *thr-current* 5)
    ;; Close fd 4 and re-open to prove slot 0 (fd 3) is reusable with zero leak
    (call cpu fs (nid "cellFsClose") 4)
    (call cpu fs (nid "cellFsOpen") path2 cell_fs_o_rdonly fdp 0 0)
    (check "slot 0 reused after deferred close" (list (r3 cpu) (mem-read 32 fdp)) (list cell_ok 3))
    (call cpu fs (nid "cellFsClose") 3))

  ;; 4. sys_fs_write, sys_fs_fstat, sys_fs_ftruncate, and cellFsReadWithOffset/WriteWithOffset unlock sched_lock
  (poke-string path "/dev_hdd0/rw.bin")
  (call cpu fs (nid "cellFsOpen") path (logior cell_fs_o_rdwr cell_fs_o_creat cell_fs_o_trunc) fdp 0 0)
  (let ((fd (mem-read 32 fdp)))
    (poke-string buf "ABCDEFGH")
    (setq *test-seen-unlocked* nil)
    (call cpu fs (nid "cellFsWrite") fd buf 8 n)
    (check "write unlocked" (list (r3 cpu) (mem-read 64 n) (first *test-seen-unlocked*) *fs-write-busy*)
           (list cell_ok 8 '(:write 0 1 0 1) 0))

    (setq *test-seen-unlocked* nil)
    (call cpu fs (nid "cellFsFstat") fd sb)
    (check "fstat unlocked" (list (r3 cpu) (mem-read 64 (+ sb 36)) (first *test-seen-unlocked*))
           (list cell_ok 8 '(:size 0 1 0 0)))

    ;; cellFsReadWithOffset keeps file position at 8 while reading at offset 2 unlocked
    (setq *test-seen-unlocked* nil)
    (call cpu fs (nid "cellFsReadWithOffset") fd 2 buf 4 n)
    (check "read-with-offset unlocked" (list (r3 cpu) (mem-read 64 n) (peek-string buf 4) (first *test-seen-unlocked*))
           (list cell_ok 4 "CDEF" '(:read 0 1 0 0)))
    (call cpu fs (nid "cellFsLseek") fd 0 cell_fs_seek_cur n)
    (check "read-with-offset preserved pos" (mem-read 64 n) 8)

    (setq *test-seen-unlocked* nil)
    (call cpu fs (nid "cellFsFtruncate") fd 4)
    (check "ftruncate unlocked" (list (r3 cpu) (first *test-seen-unlocked*) *fs-write-busy*)
           (list cell_ok '(:ftruncate 0 1 0 1) 0))
    (call cpu fs (nid "cellFsClose") fd))

  ;; 5. disc-read unlocks sched_lock while holding *fs-disc-busy* = 1
  (setf (aref *fs-fd-host* 2) fs-disc-handle
        (aref *fs-fd-disc* 2) 1
        (aref *fs-fd-lba* 2) 10
        (aref *fs-fd-size* 2) 16
        (aref *fs-fd-pos* 2) 0
        (aref *fs-fd-closing* 2) 0)
  (setq *test-seen-unlocked* nil)
  (call cpu fs (nid "cellFsRead") (+ fs-fd-base 2) buf 5 n)
  (check "disc-read unlocked" (list (r3 cpu) (mem-read 64 n) (peek-string buf 5) (first *test-seen-unlocked*) *fs-disc-busy*)
         (list cell_ok 5 "ABCDE" '(:disc-read 0 1 1 0) 0))
  (call cpu fs (nid "cellFsClose") (+ fs-fd-base 2))

  ;; 6. sys_fs_readdir unlocks sched_lock and defers concurrent sys_fs_closedir safely
  (poke-string path "/dev_hdd0")
  (call cpu fs (nid "cellFsOpendir") path fdp)
  (let ((dfd (mem-read 32 fdp)) (cdir-res 999) (cdir2-res 999))
    (call cpu fs (nid "cellFsReaddir") dfd de n) ; "."
    (call cpu fs (nid "cellFsReaddir") dfd de n) ; ".."
    (setq *test-seen-unlocked* nil
          *test-on-dirent*
          (lambda ()
            (setq *test-sched-held* 1)
            (call cpu fs (nid "cellFsClosedir") dfd)
            (setq cdir-res (r3 cpu))
            (call cpu fs (nid "cellFsClosedir") dfd)
            (setq cdir2-res (r3 cpu))
            (setq *test-sched-held* 0)))
    (call cpu fs (nid "cellFsReaddir") dfd de n)
    (check "readdir unlocked" (list (r3 cpu) (first *test-seen-unlocked*))
           (list cell_ok '(:dirent 0 1 0 0)))
    (check "deferred closedir" (list cdir-res cdir2-res (aref *fs-dir-open* 0) (aref *fs-dir-busy* 0) (aref *fs-dir-closing* 0))
           (list cell_ok cell_ebadf 0 0 0)))

  ;; 7. Deterministic mode does NOT touch sched_lock
  (sched-host-set 0)
  (let ((u0 *test-unlock-count*) (r0 *test-relock-count*))
    (poke-string path "/dev_hdd0/stream.bin")
    (call cpu fs (nid "cellFsOpen") path cell_fs_o_rdonly fdp 0 0)
    (call cpu fs (nid "cellFsRead") (mem-read 32 fdp) buf 4 n)
    (call cpu fs (nid "cellFsClose") (mem-read 32 fdp))
    (check "deterministic no unlock" (list (- *test-unlock-count* u0) (- *test-relock-count* r0)) (list 0 0))))
