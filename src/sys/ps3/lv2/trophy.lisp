;;;; trophy.lisp - sceNpTrophy: the game's trophy set, read from its TROPHY.TRP.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Initialisation, contexts and handles behave as on the PS3. Registering a
;;;; context installs the game's trophy set: TROPDIR/<communication id>/TROPHY.TRP
;;;; in the booted game's folder on the HDD, else on the disc (/dev_bdvd/PS3_GAME),
;;;; read through sys_fs; none there is SCE_NP_TROPHY_ERROR_CONF_DOES_NOT_EXIST.
;;;; Of the package's files the SFM of the system language (TROP_<lang>.SFM), else
;;;; TROP.SFM, else TROPCONF.SFM is kept: each trophy's id, grade, hidden flag and
;;;; platinum link are read once, its name and description from the SFM when asked.
;;;; The status callback then sees the installation's steps (PROCESSING_SETUP 0 to
;;;; 3 of 3, _PROGRESS 0 to n-1 of n-1, _FINALIZE 0 to k of k with k = max(n-1, 9)
;;;; - 5, _COMPLETE 0 of 0). On the PS3 they come later through
;;;; cellSysutilCheckCallback; here they are called in a row from
;;;; sceNpTrophyRegisterContext, which re-enters itself through its thunk after
;;;; each call (as savedata.lisp does). Unlocks last the run: no TROPUSR.DAT is
;;;; written (TODO). ([RPCS3] sceNpTrophy.cpp, TRP.cpp and sceNpTrophy.h; facts only.)

(in-package :sys.ps3.lv2)

(defconstant sce_np_trophy_error_already_initialized #x80022901)
(defconstant sce_np_trophy_error_not_initialized #x80022902)
(defconstant sce_np_trophy_error_not_supported #x80022903)
(defconstant sce_np_trophy_error_context_not_registered #x80022904)
(defconstant sce_np_trophy_error_invalid_argument #x80022906)
(defconstant sce_np_trophy_error_exceeds_max #x80022907)
(defconstant sce_np_trophy_error_unknown_context #x8002290A)
(defconstant sce_np_trophy_error_processing_aborted #x8002290F)
(defconstant sce_np_trophy_error_unknown_handle #x80022911)
(defconstant sce_np_trophy_error_invalid_trophy_id #x80022920)
(defconstant sce_np_trophy_error_hidden #x80022913)
(defconstant sce_np_trophy_error_cannot_unlock_platinum #x80022914)
(defconstant sce_np_trophy_error_already_unlocked #x80022915)
(defconstant sce_np_trophy_error_conf_does_not_exist #x8002291B)
(defconstant sce_np_trophy_error_illegal_update #x8002292A)
(defconstant sce_np_trophy_invalid_trophy_id #xFFFFFFFF)
(defconstant sce_np_trophy_error_invalid_np_comm_id #x80022918)
(defconstant sce_np_trophy_error_busy #x800229FF)   ; SCE_NP_TROPHY_ERROR_UNKNOWN

(defconstant sce_np_trophy_status_not_installed 1)
(defconstant sce_np_trophy_status_processing_setup 5)
(defconstant sce_np_trophy_status_processing_progress 6)
(defconstant sce_np_trophy_status_processing_finalize 7)
(defconstant sce_np_trophy_status_processing_complete 8)
(defconstant np-trophy-comm-sign-magic #xB9DDE13B)

(defconstant trophy-max 4)    ; contexts and handles each (ids 1..4)

;; TROPHY.TRP: a header of 0x40 bytes (magic, version, file size u64, file count, entry size, ...), then an
;; entry of 0x40 bytes a file (name[32], offset u64, size u64, ...), big-endian
(defconstant trp-magic #xDCA24D00)
(defconstant trp-header-size #x40)
(defconstant trp-entry-size #x40)
(defconstant trophy-sfm-max #x40000)   ; the SFM kept, 256 KiB at most
;; the table is read into the SFM's buffer: a file a trophy's icon, a group's, and an SFM a language (122 files in a
;; set of 50 trophies)
(defconstant trp-entries-max (floor trophy-sfm-max trp-entry-size))
(defconstant trophy-id-max 128)        ; a set's trophies, ids 0 to 127

(declaim (type (simple-array (unsigned-byte 8) (64)) *trophy-comm*)
         (type (simple-array (unsigned-byte 8) (128)) *trophy-grade* *trophy-hidden* *trophy-pid* *trophy-unlocked*)
         (type (simple-array (unsigned-byte 64) (128)) *trophy-tick*)
         (type (unsigned-byte 32) *trophy-sfm* *trophy-sfm-size* *trophy-n*))
(defparameter *trophy-comm* (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0)) ; 16 a context
(defparameter *trophy-grade* (make-array 128 :element-type '(unsigned-byte 8) :initial-element 0)) ; 0 none, 1-4
(defparameter *trophy-hidden* (make-array 128 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *trophy-pid* (make-array 128 :element-type '(unsigned-byte 8) :initial-element 0)) ; platinum + 1
(defparameter *trophy-unlocked* (make-array 128 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *trophy-tick* (make-array 128 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *trophy-sfm* 0)          ; HLE memory: the installed set's SFM
(defparameter *trophy-sfm-size* 0)     ; 0: no set installed
(defparameter *trophy-n* 0)            ; the set's trophies, ids 0 to n-1

(declaim (type (simple-array (unsigned-byte 8) (4)) *trophy-context* *trophy-handle*)
         (type (unsigned-byte 32) *trophy-init* *trophy-step* *trophy-reg-context* *trophy-cb*
               *trophy-cb-arg*)
         (type (unsigned-byte 64) *trophy-ret-lr*))
(defparameter *trophy-context* (make-array 4 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *trophy-handle* (make-array 4 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *trophy-init* 0)
(defparameter *trophy-step* 0)         ; registration: status callbacks made so far (0: none running)
(defparameter *trophy-reg-context* 0)
(defparameter *trophy-cb* 0)
(defparameter *trophy-cb-arg* 0)
(defparameter *trophy-ret-lr* 0)

;; context and handle states: 0 free, 1 created, 2 registered (contexts)
(defun trophy-forget-set ()
  (setq *trophy-sfm-size* 0 *trophy-n* 0)
  (dotimes (i trophy-id-max)
    (setf (aref *trophy-grade* i) 0 (aref *trophy-hidden* i) 0 (aref *trophy-pid* i) 0
          (aref *trophy-unlocked* i) 0 (aref *trophy-tick* i) 0)))

(defun trophy-reset ()
  (setq *trophy-init* 0 *trophy-step* 0)
  (dotimes (i trophy-max)
    (setf (aref *trophy-context* i) 0 (aref *trophy-handle* i) 0))
  (trophy-forget-set))

(defun trophy-context-ok (id)
  (declare (type (unsigned-byte 32) id))
  (and (>= id 1) (<= id trophy-max) (/= (aref *trophy-context* (- id 1)) 0)))

(defun trophy-handle-ok (id)
  (declare (type (unsigned-byte 32) id))
  (and (>= id 1) (<= id trophy-max) (/= (aref *trophy-handle* (- id 1)) 0)))

(defun trophy-check (context handle)
  "CELL_OK when CONTEXT and HANDLE are known to an initialised library"
  (declare (type (unsigned-byte 32) context handle))
  (cond ((= *trophy-init* 0) sce_np_trophy_error_not_initialized)
        ((not (trophy-context-ok context)) sce_np_trophy_error_unknown_context)
        ((not (trophy-handle-ok handle)) sce_np_trophy_error_unknown_handle)
        (t cell_ok)))

(defhle "sceNpTrophy" "sceNpTrophyInit" ((pool u32) (pool-size u32) (container u32) (options u64))
  (cond ((/= *trophy-init* 0) sce_np_trophy_error_already_initialized)
        ((/= options 0) sce_np_trophy_error_not_supported)
        (t (setq *trophy-init* 1) cell_ok)))

(defhle "sceNpTrophy" "sceNpTrophyTerm" ()
  (if (= *trophy-init* 0)
      sce_np_trophy_error_not_initialized
      (progn (trophy-reset) cell_ok)))

;; COMM-ID: SceNpCommunicationId {char data[9]; char term; u8 num; char dummy};
;; COMM-SIGN: 160 bytes, a magic, version 1.00 and 6 zero bytes in front
(defhle "sceNpTrophy" "sceNpTrophyCreateContext" ((context u32) (comm-id u32) (comm-sign u32) (options u64))
  (cond
    ((= comm-sign 0) sce_np_trophy_error_invalid_argument)
    ((= *trophy-init* 0) sce_np_trophy_error_not_initialized)
    ((or (= context 0) (= comm-id 0)) sce_np_trophy_error_invalid_argument)
    ((> options 1) sce_np_trophy_error_not_supported)
    ((or (> (mem-read 8 (+ comm-id 10)) 99)
         (/= (mem-read 32 comm-sign) np-trophy-comm-sign-magic)
         (/= (mem-read 16 (+ comm-sign 4)) #x100)
         (/= (mem-read 32 (+ comm-sign 6)) 0)
         (/= (mem-read 16 (+ comm-sign 10)) 0))
     sce_np_trophy_error_invalid_np_comm_id)
    (t
     (let ((slot trophy-max))
       (dotimes (i trophy-max)
         (when (and (= slot trophy-max) (= (aref *trophy-context* i) 0)) (setq slot i)))
       (if (= slot trophy-max)
           sce_np_trophy_error_exceeds_max
           (progn (setf (aref *trophy-context* slot) 1)
                  ;; "NPWR00001_00": the id's nine characters, then its number
                  (dotimes (i 9) (setf (aref *trophy-comm* (+ (* slot 16) i)) (mem-read 8 (+ comm-id i))))
                  (let ((num (mem-read 8 (+ comm-id 10))))
                    (setf (aref *trophy-comm* (+ (* slot 16) 9)) 95
                          (aref *trophy-comm* (+ (* slot 16) 10)) (+ 48 (floor num 10))
                          (aref *trophy-comm* (+ (* slot 16) 11)) (+ 48 (mod num 10))))
                  (mem-write 32 context (+ slot 1))
                  cell_ok))))))

(defhle "sceNpTrophy" "sceNpTrophyDestroyContext" ((context u32))
  (cond ((= *trophy-init* 0) sce_np_trophy_error_not_initialized)
        ((not (trophy-context-ok context)) sce_np_trophy_error_unknown_context)
        (t (setf (aref *trophy-context* (- context 1)) 0) cell_ok)))

(defhle "sceNpTrophy" "sceNpTrophyCreateHandle" ((handle u32))
  (cond
    ((= *trophy-init* 0) sce_np_trophy_error_not_initialized)
    ((= handle 0) sce_np_trophy_error_invalid_argument)
    (t
     (let ((slot trophy-max))
       (dotimes (i trophy-max)
         (when (and (= slot trophy-max) (= (aref *trophy-handle* i) 0)) (setq slot i)))
       (if (= slot trophy-max)
           sce_np_trophy_error_exceeds_max
           (progn (setf (aref *trophy-handle* slot) 1)
                  (mem-write 32 handle (+ slot 1))
                  cell_ok))))))

(defhle "sceNpTrophy" "sceNpTrophyDestroyHandle" ((handle u32))
  (cond ((= *trophy-init* 0) sce_np_trophy_error_not_initialized)
        ((not (trophy-handle-ok handle)) sce_np_trophy_error_unknown_handle)
        (t (setf (aref *trophy-handle* (- handle 1)) 0) cell_ok)))

(defhle "sceNpTrophy" "sceNpTrophyAbortHandle" ((handle u32))
  (cond ((= *trophy-init* 0) sce_np_trophy_error_not_initialized)
        ((not (trophy-handle-ok handle)) sce_np_trophy_error_unknown_handle)
        (t cell_ok)))

;;; ---- the set: the SFM kept and what is read from it ----------------------------------------

;; (trophy-after from end lit): the offset in the SFM just past the first LIT (a string literal) in [FROM,
;; END), or 0 (no offset past a literal is 0)
(defmacro trophy-after (from end lit)
  `(let ((i ,from) (r 0))
     (declare (type (unsigned-byte 32) i r))
     (loop while (and (= r 0) (<= (+ i ,(length lit)) ,end)) do
       (when (guest-bytes= (+ *trophy-sfm* i) ,lit) (setq r (+ i ,(length lit))))
       (setq i (+ i 1)))
     r))

(defun trophy-byte (i)
  (declare (type (unsigned-byte 32) i))
  (mem-read 8 (+ *trophy-sfm* i)))

(defun trophy-number (at end)
  "the decimal number at offset AT of the SFM, a leading - making it negative, 6 digits at most"
  (declare (type (unsigned-byte 32) at end))
  (let ((i at) (neg 0) (v 0) (k 0))
    (declare (type (unsigned-byte 32) i neg k) (type (signed-byte 32) v))
    (when (and (< i end) (= (trophy-byte i) 45)) (setq neg 1 i (+ i 1)))
    (loop while (and (< i end) (< k 6) (>= (trophy-byte i) 48) (<= (trophy-byte i) 57)) do
      (setq v (+ (* v 10) (- (trophy-byte i) 48)) i (+ i 1) k (+ k 1)))
    (if (= neg 1) (- 0 v) v)))

(defun trophy-grade-of (c)
  "SCE_NP_TROPHY_GRADE_ of the ttype letter C: P 1, G 2, S 3, B 4, else 0"
  (declare (type (unsigned-byte 32) c))
  (case c (80 1) (71 2) (83 3) (66 4) (t 0)))

(defun trophy-parse ()
  "read every <trophy> of the SFM: its grade, hidden flag and platinum link -> the set's count (the
   highest id + 1), or -1 when an id is past 127 or missing"
  (let ((p 0) (n 0) (bad 0) (size *trophy-sfm-size*))
    (declare (type (unsigned-byte 32) p n bad size))
    (loop
      (let ((st (trophy-after p size "<trophy ")))
        (declare (type (unsigned-byte 32) st))
        (when (= st 0) (return))
        (let* ((e (trophy-after st size ">")) (end (if (= e 0) size e))
               (ia (trophy-after st end "id=\"")) (ha (trophy-after st end "hidden=\""))
               (ta (trophy-after st end "ttype=\"")) (pa (trophy-after st end "pid=\""))
               (id (if (= ia 0) -1 (trophy-number ia end))))
          (declare (type (unsigned-byte 32) e end ia ha ta pa) (type (signed-byte 32) id))
          (if (or (< id 0) (>= id trophy-id-max))
              (setq bad 1)
              (let ((pid (if (= pa 0) -1 (trophy-number pa end))))
                (declare (type (signed-byte 32) pid))
                (setf (aref *trophy-grade* id) (if (= ta 0) 0 (trophy-grade-of (trophy-byte ta)))
                      (aref *trophy-hidden* id) (if (and (/= ha 0) (= (trophy-byte ha) 121)) 1 0)
                      (aref *trophy-pid* id) (if (or (< pid 0) (>= pid trophy-id-max)) 0 (+ pid 1)))
                (setq n (max n (+ id 1)))))
          (setq p end))))
    (if (= bad 1) -1 n)))

(defun trophy-element (id)
  "the offset just past \"<trophy \" of trophy ID's element in the SFM, or 0"
  (declare (type (unsigned-byte 32) id))
  (let ((p 0) (found 0) (size *trophy-sfm-size*))
    (declare (type (unsigned-byte 32) p found size))
    (loop while (= found 0) do
      (let ((st (trophy-after p size "<trophy ")))
        (declare (type (unsigned-byte 32) st))
        (when (= st 0) (return))
        (let* ((e (trophy-after st size ">")) (end (if (= e 0) size e)) (ia (trophy-after st end "id=\"")))
          (declare (type (unsigned-byte 32) e end ia))
          (when (and (/= ia 0) (= (trophy-number ia end) id)) (setq found st))
          (setq p end))))
    found))

(defun trophy-copy-text (from end dst max)
  "the text at [FROM, END) of the SFM at DST, its XML entities decoded, MAX - 1 bytes at most and a NUL"
  (declare (type (unsigned-byte 32) from end dst max))
  (let ((i from) (o 0))
    (declare (type (unsigned-byte 32) i o))
    (loop while (and (< i end) (< (+ o 1) max)) do
      (let ((c (trophy-byte i)) (a (+ *trophy-sfm* i)))
        (declare (type (unsigned-byte 32) c a))
        (cond ((and (= c 38) (guest-bytes= a "&amp;")) (mem-write 8 (+ dst o) 38) (setq i (+ i 5)))
              ((and (= c 38) (guest-bytes= a "&lt;")) (mem-write 8 (+ dst o) 60) (setq i (+ i 4)))
              ((and (= c 38) (guest-bytes= a "&gt;")) (mem-write 8 (+ dst o) 62) (setq i (+ i 4)))
              ((and (= c 38) (guest-bytes= a "&quot;")) (mem-write 8 (+ dst o) 34) (setq i (+ i 6)))
              ((and (= c 38) (guest-bytes= a "&apos;")) (mem-write 8 (+ dst o) 39) (setq i (+ i 6)))
              (t (mem-write 8 (+ dst o) c) (setq i (+ i 1))))
        (setq o (+ o 1))))
    (mem-write 8 (+ dst o) 0)))

;; (trophy-copy-child from end open close dst max): the text between the first OPEN and CLOSE (string
;; literals) in [FROM, END) of the SFM at DST, as trophy-copy-text; none there is an empty string
(defmacro trophy-copy-child (from end open close dst max)
  `(let ((a (trophy-after ,from ,end ,open)))
     (declare (type (unsigned-byte 32) a))
     (if (= a 0)
         (mem-write 8 ,dst 0)
         (let ((b (trophy-after a ,end ,close)))
           (declare (type (unsigned-byte 32) b))
           (trophy-copy-text a (if (= b 0) ,end (- b ,(length close))) ,dst ,max)))))

;;; ---- installing: the package read through sys_fs ---------------------------------------------

(defun trophy-trp-path (dst context disc)
  "write the path of CONTEXT's TROPHY.TRP at DST, NUL-terminated: in the booted game's folder on the HDD,
   or (DISC 1) on the disc -> its length"
  (declare (type (unsigned-byte 32) dst context disc))
  (let ((n (if (= disc 1)
               (fs-put-literal dst 0 "/dev_bdvd/PS3_GAME/TROPDIR/")
               (let ((k (fs-put-literal dst 0 "/dev_hdd0/game/")))
                 (declare (type (unsigned-byte 32) k))
                 (guest-copy (+ dst k) *boot-dir* *boot-dir-len*)
                 (fs-put-literal dst (+ k *boot-dir-len*) "/TROPDIR/")))))
    (declare (type (unsigned-byte 32) n))
    (dotimes (i 12) (mem-write 8 (+ dst n i) (aref *trophy-comm* (+ (* (- context 1) 16) i))))
    (let ((m (fs-put-literal dst (+ n 12) "/TROPHY.TRP")))
      (declare (type (unsigned-byte 32) m))
      (mem-write 8 (+ dst m) 0)
      m)))

(defun trophy-read (cpu fd off dst n w)
  "N bytes of descriptor FD from OFF into DST, W two words of scratch -> T when all came"
  (declare (type ppu cpu) (type (unsigned-byte 32) fd dst w) (type (unsigned-byte 64) off n))
  (and (= (call-lv2 "sys_fs_lseek" cpu fd off cell_fs_seek_set (+ w 8)) cell_ok)
       (= (call-lv2 "sys_fs_read" cpu fd dst n w) cell_ok)
       (= (mem-read 64 w) n)))

(defun trophy-pick-entry (n)
  "the file to keep among the N entries of the package's table at *TROPHY-SFM* (index + 1): TROP_<the
   system language>.SFM, else TROP.SFM, else TROPCONF.SFM, else 0"
  (declare (type (unsigned-byte 32) n))
  (let ((lang 0) (trop 0) (conf 0)
        (d1 (+ 48 (floor (max 0 (min *sys-lang* 99)) 10))) (d2 (+ 48 (mod (max 0 (min *sys-lang* 99)) 10))))
    (declare (type (unsigned-byte 32) lang trop conf d1 d2))
    (dotimes (i n)
      (let ((e (+ *trophy-sfm* (* i trp-entry-size))))
        (declare (type (unsigned-byte 32) e))
        (cond ((and (guest-bytes= e "TROP_") (= (mem-read 8 (+ e 5)) d1) (= (mem-read 8 (+ e 6)) d2)
                    (guest-bytes= (+ e 7) ".SFM") (= (mem-read 8 (+ e 11)) 0))
               (setq lang (+ i 1)))
              ((and (guest-bytes= e "TROP.SFM") (= (mem-read 8 (+ e 8)) 0)) (setq trop (+ i 1)))
              ((and (guest-bytes= e "TROPCONF.SFM") (= (mem-read 8 (+ e 12)) 0)) (setq conf (+ i 1))))))
    (cond ((/= lang 0) lang) ((/= trop 0) trop) (t conf))))

(defun trophy-load (cpu fd w path len)
  "read the package at descriptor FD (its path the LEN bytes at PATH, for what is said) and keep its set
   -> CELL_OK, or SCE_NP_TROPHY_ERROR_ILLEGAL_UPDATE, said"
  (declare (type ppu cpu) (type (unsigned-byte 32) fd w path len))
  (let ((b *trophy-sfm*))
    (declare (type (unsigned-byte 32) b))
    (unless (and (trophy-read cpu fd 0 b trp-header-size w) (= (mem-read 32 b) trp-magic))
      (lib:say 1 "trophy: " (text path len) " has no package header (magic " (hex (mem-read 32 b) 8)
               ", not DCA24D00): SCE_NP_TROPHY_ERROR_ILLEGAL_UPDATE")
      (return-from trophy-load sce_np_trophy_error_illegal_update))
    (let ((n (mem-read 32 (+ b 16))) (esz (mem-read 32 (+ b 20))))
      (declare (type (unsigned-byte 32) n esz))
      (unless (and (> n 0) (<= n trp-entries-max) (= esz trp-entry-size)
                   (trophy-read cpu fd trp-header-size b (* n trp-entry-size) w))
        (lib:say 1 "trophy: " (text path len) "'s table: " (udec n) " files of " (udec esz) " bytes, not 1 to "
                 (udec trp-entries-max) " of " (udec trp-entry-size) ", or cut short: SCE_NP_TROPHY_ERROR_ILLEGAL_UPDATE")
        (return-from trophy-load sce_np_trophy_error_illegal_update))
      (let ((k (trophy-pick-entry n)))
        (declare (type (unsigned-byte 32) k))
        (when (= k 0)
          (lib:say 1 "trophy: " (text path len) " has none of TROP_XX.SFM, TROP.SFM and TROPCONF.SFM: "
                   "SCE_NP_TROPHY_ERROR_ILLEGAL_UPDATE")
          (return-from trophy-load sce_np_trophy_error_illegal_update))
        (let* ((ent (+ b (* (- k 1) trp-entry-size)))
               (off (mem-read 64 (+ ent 32))) (size (mem-read 64 (+ ent 40))))
          (declare (type (unsigned-byte 32) ent) (type (unsigned-byte 64) off size))
          (unless (and (<= size trophy-sfm-max) (trophy-read cpu fd off b size w))
            (lib:say 1 "trophy: " (text path len) "'s SFM, " (udec size) " bytes at " (udec off)
                     ", is past the kit's " (udec trophy-sfm-max) " or cut short: SCE_NP_TROPHY_ERROR_ILLEGAL_UPDATE")
            (return-from trophy-load sce_np_trophy_error_illegal_update))
          (trophy-forget-set)
          (setq *trophy-sfm-size* (wrap 32 size))
          (let ((c (trophy-parse)))
            (declare (type (signed-byte 32) c))
            (when (< c 0)
              (trophy-forget-set)
              (lib:say 1 "trophy: " (text path len) " has a trophy whose id is missing or past 127: "
                       "SCE_NP_TROPHY_ERROR_ILLEGAL_UPDATE")
              (return-from trophy-load sce_np_trophy_error_illegal_update))
            (setq *trophy-n* c)
            (lib:say 1 "trophy: " (text path len) ": " (udec c) " trophies")
            cell_ok))))))

(defun trophy-install (cpu context)
  "install CONTEXT's trophy set (the header) -> CELL_OK, or the error the registration answers, said"
  (declare (type ppu cpu) (type (unsigned-byte 32) context))
  (fs-disc-wait-idle)
  (fs-with-lock-kept
    (let ((w (+ (fs-scratch) #xBE0)) (path (+ (fs-scratch) #xC00)) (len 0) (e 1))
      (declare (type (unsigned-byte 32) w path len e))
      (when (/= *boot-dir-len* 0)
        (setq len (trophy-trp-path path context 0)
              e (call-lv2 "sys_fs_open" cpu path cell_fs_o_rdonly w 0 0 0)))
      (when (/= e cell_ok)
        (setq len (trophy-trp-path path context 1)
              e (call-lv2 "sys_fs_open" cpu path cell_fs_o_rdonly w 0 0 0)))
      (cond
        ((/= e cell_ok)
         (lib:say 1 "trophy: no TROPHY.TRP in the game's folder or on the disc (" (text path len) ": "
                  (hex e 8) "): SCE_NP_TROPHY_ERROR_CONF_DOES_NOT_EXIST")
         sce_np_trophy_error_conf_does_not_exist)
        (t
         (when (= *trophy-sfm* 0) (setq *trophy-sfm* (hle-alloc trophy-sfm-max 16)))
         (let ((fd (mem-read 32 w)))
           (declare (type (unsigned-byte 32) fd))
           (if (= *trophy-sfm* 0)
               (progn (call-lv2 "sys_fs_close" cpu fd)
                      (lib:say 1 "trophy: no room in HLE memory for the " (udec trophy-sfm-max)
                               " bytes of a trophy set: SCE_NP_TROPHY_ERROR_ILLEGAL_UPDATE")
                      sce_np_trophy_error_illegal_update)
               (let ((r (trophy-load cpu fd w path len)))
                 (declare (type (unsigned-byte 32) r))
                 (call-lv2 "sys_fs_close" cpu fd)
                 r))))))))

;;; ---- registering: the installation's steps ---------------------------------------------------

(defun trophy-finalize-last ()
  "the last count of PROCESSING_FINALIZE: max(n - 1, 9) - 5"
  (- (max (if (= *trophy-n* 0) 0 (- *trophy-n* 1)) 9) 5))

(defun trophy-steps ()
  "the installation's status calls: SETUP 4, PROGRESS n, FINALIZE its last count + 1, COMPLETE 1"
  (+ 4 *trophy-n* (trophy-finalize-last) 1 1))

;; step S of the installation -> its status in bits 0-7, its count done in 8-31, its total in 32-63
(defun trophy-step-of (step)
  (declare (type (unsigned-byte 32) step))
  (let ((n *trophy-n*) (k (trophy-finalize-last)))
    (declare (type (unsigned-byte 32) n k))
    (cond ((< step 4) (logior sce_np_trophy_status_processing_setup (ash step 8) (ash 3 32)))
          ((< step (+ 4 n))
           (logior sce_np_trophy_status_processing_progress (ash (- step 4) 8) (ash (- n 1) 32)))
          ((< step (+ 4 n k 1))
           (logior sce_np_trophy_status_processing_finalize (ash (- step 4 n) 8) (ash k 32)))
          (t sce_np_trophy_status_processing_complete))))

(defun trophy-call-step (cpu thunk step)
  "call the status callback with step STEP of the installation"
  (declare (type ppu cpu) (type (unsigned-byte 32) thunk step))
  (let ((v (trophy-step-of step)))
    (declare (type (unsigned-byte 64) v))
    (hle-tail-call cpu *trophy-cb* thunk *trophy-reg-context* (logand v #xFF) (ldb (byte 24 8) v)
                   (ldb (byte 32 32) v) *trophy-cb-arg*)))

;; statusCb(context, status, completed, total, arg) -> s32 (< 0: stop)
(defhle "sceNpTrophy" "sceNpTrophyRegisterContext"
    ((context u32) (handle u32) (status-cb u32) (arg u32) (options u64))
  (:returns void)
  (let ((thunk (hle-thunk-address (hle-index "sceNpTrophy" "sceNpTrophyRegisterContext")))
        (code cell_ok))
    (declare (type (unsigned-byte 32) code))
    (cond
      ((/= *trophy-step* 0)
       (if (/= (ppu-npc cpu) thunk)
           (setq code sce_np_trophy_error_busy)
           ;; a status callback returned
           (cond
             ((< (sext 32 (ldb (byte 32 0) (hle-gpr cpu 3))) 0)
              (setq *trophy-step* 0 code sce_np_trophy_error_processing_aborted))
             ((>= *trophy-step* (trophy-steps))
              (setf (aref *trophy-context* (- *trophy-reg-context* 1)) 2)
              (setq *trophy-step* 0 code cell_ok))
             (t
              (let ((s *trophy-step*))
                (setq *trophy-step* (+ s 1))
                (trophy-call-step cpu thunk s)
                (return-from hle nil)))))
       (when (= *trophy-step* 0)
         (setf (ppu-npc cpu) *trophy-ret-lr*)))
      (t
       (fs-disc-wait-idle)
       (if (/= *trophy-step* 0)
           (setq code sce_np_trophy_error_busy)
           (progn
             (setq code (trophy-check context handle))
             (cond
               ((/= code cell_ok) nil)
               ((= status-cb 0) (setq code sce_np_trophy_error_invalid_argument))
               ((> options 1) (setq code sce_np_trophy_error_not_supported))
               (t
                (setq code (trophy-install cpu context))
                (when (= code cell_ok)
                  (setq *trophy-step* 1 *trophy-reg-context* context *trophy-cb* status-cb
                        *trophy-cb-arg* arg *trophy-ret-lr* (ppu-lr cpu))
                  (trophy-call-step cpu thunk 0)
                  (return-from hle nil))))))))
    (setf (hle-gpr cpu 3) (wrap 64 (sext 32 code)))))

(defhle "sceNpTrophy" "sceNpTrophyGetRequiredDiskSpace"
    ((context u32) (handle u32) (reqspace u32) (options u64))
  (cond ((= reqspace 0) sce_np_trophy_error_invalid_argument)
        ((/= options 0) sce_np_trophy_error_not_supported)
        (t (let ((e (trophy-check context handle)))
             (if (/= e cell_ok)
                 e
                 (progn (mem-write 64 reqspace 0) cell_ok))))))

;; the platinum trophy ID's unlock completes (+ 1), or 0: every trophy linked to its platinum is unlocked
;; and the platinum is not yet
(defun trophy-platinum-earned (id)
  (declare (type (unsigned-byte 32) id))
  (let ((link (aref *trophy-pid* id)) (all 1))
    (declare (type (unsigned-byte 32) link all))
    (if (or (= link 0) (/= (aref *trophy-unlocked* (- link 1)) 0))
        0
        (progn
          (dotimes (j *trophy-n*)
            (when (and (= (aref *trophy-pid* j) link) (= (aref *trophy-unlocked* j) 0)) (setq all 0)))
          (if (= all 1) link 0)))))

(defun trophy-unlock (id)
  (declare (type (unsigned-byte 32) id))
  (setf (aref *trophy-unlocked* id) 1 (aref *trophy-tick* id) (rtc-now))
  (lib:say 1 "trophy: " (udec id) " unlocked (grade " (udec (aref *trophy-grade* id)) ")"))

(defun trophy-registered (context)
  (declare (type (unsigned-byte 32) context))
  (= (aref *trophy-context* (- context 1)) 2))

;; PLATINUM-ID gets the platinum the unlock completes, else SCE_NP_TROPHY_INVALID_TROPHY_ID
(defhle "sceNpTrophy" "sceNpTrophyUnlockTrophy" ((context u32) (handle u32) (trophy-id s32) (platinum-id u32))
  (let ((e (trophy-check context handle)))
    (cond ((/= e cell_ok) e)
          ((not (trophy-registered context)) sce_np_trophy_error_context_not_registered)
          ((or (< trophy-id 0) (>= trophy-id *trophy-n*) (= (aref *trophy-grade* trophy-id) 0))
           sce_np_trophy_error_invalid_trophy_id)
          ((= (aref *trophy-grade* trophy-id) 1) sce_np_trophy_error_cannot_unlock_platinum)
          ((/= (aref *trophy-unlocked* trophy-id) 0) sce_np_trophy_error_already_unlocked)
          (t (trophy-unlock trophy-id)
             (let ((plat (trophy-platinum-earned trophy-id)))
               (declare (type (unsigned-byte 32) plat))
               (when (/= plat 0) (trophy-unlock (- plat 1)))
               (when (/= platinum-id 0)
                 (mem-write 32 platinum-id (if (= plat 0) sce_np_trophy_invalid_trophy_id (- plat 1))))
               cell_ok)))))

;; SceNpTrophyGameDetails: five counts, title[128], description[1024], reserved[4]; SceNpTrophyGameData:
;; five counts; SceNpTrophyFlagArray: u32 flag_bits[4], trophy i at bit i % 32 of word i / 32;
;; SceNpTrophyDetails: trophyId, trophyGrade, name[128], description[1024], hidden, reserved[3];
;; SceNpTrophyData: timestamp u64, trophyId, unlocked, reserved[3] ([RPCS3] sceNpTrophy.h, facts only)
(defconstant np-trophy-game-details-size (+ 20 128 1024 4))
(defconstant np-trophy-game-data-size 20)
(defconstant np-trophy-flag-array-size 16)
(defconstant np-trophy-details-size (+ 8 128 1024 4))
(defconstant np-trophy-data-size 16)

(defhle "sceNpTrophy" "sceNpTrophyGetGameInfo" ((context u32) (handle u32) (details u32) (data u32))
  (let ((e (trophy-check context handle)))
    (cond ((/= e cell_ok) e)
          ((not (trophy-registered context)) sce_np_trophy_error_context_not_registered)
          ((and (= details 0) (= data 0)) sce_np_trophy_error_invalid_argument)
          (t
           (when (/= details 0) (guest-fill details np-trophy-game-details-size 0))
           (when (/= data 0) (guest-fill data np-trophy-game-data-size 0))
           (dotimes (i *trophy-n*)
             (let ((g (aref *trophy-grade* i)))
               (declare (type (unsigned-byte 32) g))
               (when (/= g 0)
                 (when (/= details 0)
                   (mem-write 32 details (+ (mem-read 32 details) 1))
                   (mem-write 32 (+ details (* 4 g)) (+ (mem-read 32 (+ details (* 4 g))) 1)))
                 (when (and (/= data 0) (/= (aref *trophy-unlocked* i) 0))
                   (mem-write 32 data (+ (mem-read 32 data) 1))
                   (mem-write 32 (+ data (* 4 g)) (+ (mem-read 32 (+ data (* 4 g))) 1))))))
           (when (/= details 0)
             (let ((head (trophy-after 0 *trophy-sfm-size* "<trophy ")))
               (declare (type (unsigned-byte 32) head))
               (when (= head 0) (setq head *trophy-sfm-size*))
               (trophy-copy-child 0 head "<title-name>" "</title-name>" (+ details 20) 128)
               (trophy-copy-child 0 head "<title-detail>" "</title-detail>" (+ details 148) 1024)))
           cell_ok))))

(defhle "sceNpTrophy" "sceNpTrophyGetTrophyUnlockState" ((context u32) (handle u32) (flags u32) (count u32))
  (if (or (= flags 0) (= count 0))
      sce_np_trophy_error_invalid_argument
      (let ((e (trophy-check context handle)))
        (cond ((/= e cell_ok) e)
              ((not (trophy-registered context)) sce_np_trophy_error_context_not_registered)
              (t (guest-fill flags np-trophy-flag-array-size 0)
                 (dotimes (i *trophy-n*)
                   (when (/= (aref *trophy-unlocked* i) 0)
                     (let ((w (+ flags (* 4 (floor i 32)))))
                       (declare (type (unsigned-byte 32) w))
                       (mem-write 32 w (logior (mem-read 32 w) (ash 1 (mod i 32)))))))
                 (mem-write 32 count *trophy-n*)
                 cell_ok)))))

;; a hidden trophy not yet unlocked is SCE_NP_TROPHY_ERROR_HIDDEN
(defhle "sceNpTrophy" "sceNpTrophyGetTrophyInfo"
    ((context u32) (handle u32) (trophy-id s32) (details u32) (data u32))
  (if (or (< trophy-id 0) (>= trophy-id trophy-id-max))
      sce_np_trophy_error_invalid_trophy_id
      (let ((e (trophy-check context handle)))
        (cond ((/= e cell_ok) e)
              ((and (= details 0) (= data 0)) sce_np_trophy_error_invalid_argument)
              ((not (trophy-registered context)) sce_np_trophy_error_context_not_registered)
              ((or (>= trophy-id *trophy-n*) (= (aref *trophy-grade* trophy-id) 0))
               sce_np_trophy_error_invalid_trophy_id)
              ((and (/= (aref *trophy-hidden* trophy-id) 0) (= (aref *trophy-unlocked* trophy-id) 0))
               sce_np_trophy_error_hidden)
              (t
               (when (/= details 0)
                 (guest-fill details np-trophy-details-size 0)
                 (mem-write 32 details trophy-id)
                 (mem-write 32 (+ details 4) (aref *trophy-grade* trophy-id))
                 (mem-write 8 (+ details 1160) (aref *trophy-hidden* trophy-id))
                 (let* ((st (trophy-element trophy-id))
                        (e2 (if (= st 0) 0 (trophy-after st *trophy-sfm-size* "</trophy>")))
                        (end (if (= e2 0) *trophy-sfm-size* e2)))
                   (declare (type (unsigned-byte 32) st e2 end))
                   (when (/= st 0)
                     (trophy-copy-child st end "<name>" "</name>" (+ details 8) 128)
                     (trophy-copy-child st end "<detail>" "</detail>" (+ details 136) 1024))))
               (when (/= data 0)
                 (guest-fill data np-trophy-data-size 0)
                 (mem-write 64 data (aref *trophy-tick* trophy-id))
                 (mem-write 32 (+ data 8) trophy-id)
                 (mem-write 8 (+ data 12) (aref *trophy-unlocked* trophy-id)))
               cell_ok)))))

(defhle-todo "sceNpTrophy"
  "sceNpTrophyGetGameProgress" "sceNpTrophySetSoundLevel"
  "sceNpTrophyGetGameDetails" "sceNpTrophyGetLatestTrophies"
  "sceNpTrophyGetUserInfo" "sceNpTrophyGetTrophyIcon" "sceNpTrophyGetTrophyDetails"
  "sceNpTrophyGetGameIcon" "sceNpTrophyNetworkSync")
