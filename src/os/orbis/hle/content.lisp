;;;; content.lisp - the console's media library: searching it (libSceContentSearch), exporting to it (libSceContentExport), deleting from it (libSceContentDelete).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The media library is empty and stays so. A search finds nothing (0
;;;; contents of 0 bytes, update id 0) and no content's metadata opens; an
;;;; export is accepted and keeps nothing (its data callback is not called;
;;;; the path it reports is empty), a deletion is accepted. Each library is
;;;; initialized once and terminated.
;;;;
;;;; Search: SceContentSearchInitParam {memorySize} (a multiple of 16 KiB);
;;;; a search's limit 1 to 92; a metadata id 0 to 15. Export:
;;;; SceContentExportInitParam2 (48 bytes: malloc, free, user data, buffer
;;;; size, two reserved); SceContentExportParam (579 bytes): title[257] at 0,
;;;; comment[257] at 257 (empty), contentType[65] at 514 (video/mp4,
;;;; image/jpeg, image/png, image/gif or video/webm); an export is one of 10
;;;; ids from sceContentExportStart, its progress 100 once it exported.
;;;; Delete: SceContentDeleteInitParam: heapSize (#x4000) at 8. Arguments,
;;;; checks and error codes as [ANYPS5] core/libs/prx (libSceContentSearch,
;;;; libSceContentExport, libSceContentDelete: Export.cpp; SceTypes.hpp) and
;;;; [KYTYPS5] src/libs/libs.cpp.

(in-package :os.orbis)

;;; ---- search ----------------------------------------------------------------------------------------

(defconstant +csearch-error-not-initialized+ #x809D1001)
(defconstant +csearch-error-already-initialized+ #x809D1002)
(defconstant +csearch-error-invalid-argument+ #x809D1003)
(defconstant +csearch-error-limit-too-big+ #x809D100A)
(declaim (type u32 *csearch-init*))
(defparameter *csearch-init* 0)

(defmacro both-or-neither (a n)
  "pointer A and its count N: both given or both not"
  `(= (if (= ,a 0) 1 0) (if (= (wrap 32 ,n) 0) 1 0)))

(defmacro define-csearch (name params &body body)
  "a search call: refused before the library is initialized"
  `(defhle "libSceContentSearch" ,name ,params
     (if (= *csearch-init* 0) +csearch-error-not-initialized+ (progn ,@body))))

(defhle "libSceContentSearch" "sceContentSearchInit" :ret :i32 :args ((param :addr))
  (cond ((= *csearch-init* 1) +csearch-error-already-initialized+)
        ((or (= param 0) (= (mem-read 64 param :le) 0) (/= (mod (mem-read 64 param :le) 16384) 0))
         +csearch-error-invalid-argument+)
        (t (setq *csearch-init* 1) 0)))
(define-csearch "sceContentSearchTerm" () (setq *csearch-init* 0) 0)
(define-csearch "sceContentSearchGetContentLastUpdateId" (id)
  (if (= id 0) +csearch-error-invalid-argument+ (progn (mem-write 64 id 0 :le) 0)))
;; (columnSet columnSetLength *num *lastUpdateId) and (... *size *lastUpdateId): a column set and its
;; length both given or both not
(defmacro define-csearch-count (name)
  `(define-csearch ,name (columns ncolumns out update)
     (if (or (not (both-or-neither columns ncolumns)) (= out 0) (= update 0))
         +csearch-error-invalid-argument+
         (progn (mem-write 64 out 0 :le) (mem-write 64 update 0 :le) 0))))
(define-csearch-count "sceContentSearchGetNumOfContent")
(define-csearch-count "sceContentSearchGetTotalContentSize")
;; (columnSet n orderBy n offset limit [stack] *num infos *lastUpdateId)
(define-csearch "sceContentSearchSearchContent" (columns ncolumns order norder offset limit)
  (let ((num (stack-arg 0)) (infos (stack-arg 1)) (update (stack-arg 2)) (limit (wrap 32 limit)))
    (cond ((or (not (both-or-neither columns ncolumns)) (not (both-or-neither order norder))
               (= limit 0))
           +csearch-error-invalid-argument+)
          ((> limit 92) +csearch-error-limit-too-big+)
          ((or (= num 0) (= infos 0) (= update 0)) +csearch-error-invalid-argument+)
          (t (mem-write 64 num 0 :le) (mem-write 64 update 0 :le) 0))))
;; metadata: no content, so none opens
(define-csearch "sceContentSearchOpenMetadata" (path id) +csearch-error-invalid-argument+)
(define-csearch "sceContentSearchOpenMetadataByContentId" (content id) +csearch-error-invalid-argument+)
(define-csearch "sceContentSearchCloseMetadata" (id) +csearch-error-invalid-argument+)
(define-csearch "sceContentSearchGetMetadataFieldInfo" (id field type size) +csearch-error-invalid-argument+)
(define-csearch "sceContentSearchGetMetadataValue" (id field value) +csearch-error-invalid-argument+)

(defhle "libSceContentSearch" "sceContentSearchAddAvContentCreatedEventCondition" :ret :i32
  :args ((first :i32) (second :i32))
  (if (= *csearch-init* 0) +csearch-error-not-initialized+ 0))
(defhle "libSceContentSearch" "sceContentSearchDisableAvContentCreatedEvent" :ret :i32 :args ()
  (if (= *csearch-init* 0) +csearch-error-not-initialized+ 0))
(defhle "libSceContentSearch" "sceContentSearchEnableAvContentCreatedEvent" :ret :i32 :args ()
  (if (= *csearch-init* 0) +csearch-error-not-initialized+ 0))
(defhle "libSceContentSearch" "sceContentSearchGetApplicationLastUpdateId" :ret :i32 :args ((last-update-id :addr))
  (cond ((= *csearch-init* 0) +csearch-error-not-initialized+)
        ((= last-update-id 0) +csearch-error-invalid-argument+)
        (t (mem-write 64 last-update-id 0 :le) 0)))
(defhle "libSceContentSearch" "sceContentSearchGetContentIdByAvContentCreatedEvent" :ret :i32
  :args ((event :addr) (content-id :addr))
  (cond ((= *csearch-init* 0) +csearch-error-not-initialized+)
        ((or (= event 0) (= content-id 0)) +csearch-error-invalid-argument+)
        (t (mem-write 64 content-id 0 :le) 0)))
(defhle "libSceContentSearch" "sceContentSearchGetMyApplicationIndex" :ret :i32 :args ((index :addr))
  (cond ((= *csearch-init* 0) +csearch-error-not-initialized+)
        ((= index 0) +csearch-error-invalid-argument+)
        (t (mem-write 64 index 0 :le) 0)))
(defhle "libSceContentSearch" "sceContentSearchGetNumOfApplication" :ret :i32
  :args ((column-set :addr) (column-set-length :u32) (order-by-conditions :addr) (order-by-conditions-length :u32)
         (num-of-application :addr) (last-update-id :addr))
  (cond ((= *csearch-init* 0) +csearch-error-not-initialized+)
        ((or (not (both-or-neither column-set column-set-length))
             (not (both-or-neither order-by-conditions order-by-conditions-length))
             (= num-of-application 0) (= last-update-id 0))
         +csearch-error-invalid-argument+)
        (t (mem-write 64 num-of-application 0 :le) (mem-write 64 last-update-id 0 :le) 0)))
(defhle "libSceContentSearch" "sceContentSearchSearchApplication" :ret :i32
  :args ((column-set :addr) (column-set-length :u32) (order-by-conditions :addr) (order-by-conditions-length :u32)
         (aggregated-conditions :addr) (aggregated-conditions-length :u32) (offset :u32) (limit :u32)
         (num-of-applications :addr) (infos :addr) (last-update-id :addr))
  (let ((lim (wrap 32 limit)))
    (declare (type u64 lim))
    (cond ((= *csearch-init* 0) +csearch-error-not-initialized+)
          ((or (not (both-or-neither column-set column-set-length))
               (not (both-or-neither order-by-conditions order-by-conditions-length))
               (not (both-or-neither aggregated-conditions aggregated-conditions-length))
               (= lim 0))
           +csearch-error-invalid-argument+)
          ((> lim 92) +csearch-error-limit-too-big+)
          ((or (= num-of-applications 0) (= infos 0) (= last-update-id 0)) +csearch-error-invalid-argument+)
          (t (mem-write 64 num-of-applications 0 :le) (mem-write 64 last-update-id 0 :le) 0))))
(defhle "libSceContentSearch" "sceContentBinderInitialize" :ret :i32 :args () 0)
(defhle "libSceContentSearch" "sceContentBinderTerminate" :ret :i32 :args () 0)
(defhle "libSceContentSearch" "sceContentBinderStart" :ret :i32 :args () 0)
(defhle "libSceContentSearch" "sceContentBinderEnd" :ret :i32 :args () 0)
(defhle "libSceContentSearch" "sceContentBinderReset" :ret :i32 :args () 0)
(defhle "libSceContentSearch" "sceContentBinderIsUpdated" :ret :i32 :args () 0)
(defhle "libSceContentSearch" "sceContentBinderGetNumOfDifference" :ret :i32 :args () 0)
(defhle "libSceContentSearch" "sceContentBinderSearchDifference" :ret :i32 :args () 0)
(defhle "libSceContentSearch" "#Np8cEpyDFRE" :ret :i32 :args () 0)
(defhle "libSceContentSearch" "#X9e+hZfue0U" :ret :i32 :args () 0)

;;; ---- export ----------------------------------------------------------------------------------------

(defconstant +cexport-error-invalid-state+ #x809D3002)
(defconstant +cexport-error-busy+ #x809D3003)
(defconstant +cexport-error-not-initialized+ #x809D3004)
(defconstant +cexport-error-invalid-content-type+ #x809D3012)
(defconstant +cexport-error-invalid-argument+ #x809D3016)
(defconstant +cexport-error-execution-max+ #x809D3018)
(defconstant +cexport-error-thumbnail-type+ #x809D3019)
(defconstant +cexport-max+ 10)
(declaim (type u32 *cexport-init*) (type (simple-array u8 (10)) *cexport-state*))
(defparameter *cexport-init* 0)
(defparameter *cexport-state* (make-array 10 :element-type 'u8 :initial-element 0))   ; 0 free, 1 started, 2 exported

(defmacro cexport-type-is (at s)
  "is the C string at AT the literal S?"
  `(and (bytes= ,at ,s) (= (mem-read 8 (+ ,at ,(length s))) 0)))

(defun cexport-type-p (at)
  "is the content type at AT one the media library takes?"
  (declare (type u64 at))
  (or (cexport-type-is at "video/mp4") (cexport-type-is at "image/jpeg") (cexport-type-is at "image/png")
      (cexport-type-is at "image/gif") (cexport-type-is at "video/webm")))

(defun cexport-session-p (id)
  (declare (type u64 id))
  (and (< id +cexport-max+) (/= (aref *cexport-state* id) 0)))

(defun cexport-done (id path n)
  "export ID done: its reported path (N bytes of room at PATH) empty -> 0"
  (declare (type u64 id path n))
  (when (and (/= path 0) (> n 0)) (mem-write 8 path 0))
  (setf (aref *cexport-state* id) 2)
  (say 1 "contentexport: export " (udec id) " taken, kept nowhere")
  0)

(defhle "libSceContentExport" "sceContentExportInit2" :ret :i32 :args ((param :addr))
  (cond ((or (= param 0) (= (mem-read 64 param :le) 0) (= (mem-read 64 (+ param 8) :le) 0)
             (/= (mem-read 64 (+ param 32) :le) 0) (/= (mem-read 64 (+ param 40) :le) 0))
         +cexport-error-invalid-argument+)
        ((= *cexport-init* 1) +cexport-error-invalid-state+)
        (t (setq *cexport-init* 1) 0)))
(defhle "libSceContentExport" "sceContentExportTerm" :ret :i32 :args ()
  (cond ((= (let ((any 0)) (dotimes (i +cexport-max+) (unless (= (aref *cexport-state* i) 0) (setq any 1))) any) 1)
         +cexport-error-busy+)
        ((= *cexport-init* 0) +cexport-error-not-initialized+)
        (t (setq *cexport-init* 0) 0)))
(defhle "libSceContentExport" "sceContentExportStart" :ret :i32 :args ()
  (if (= *cexport-init* 0)
      +cexport-error-not-initialized+
      (let ((id -1))
        (declare (type (signed-byte 32) id))
        (dotimes (i +cexport-max+) (when (and (< id 0) (= (aref *cexport-state* i) 0)) (setq id i)))
        (if (< id 0) +cexport-error-execution-max+ (progn (setf (aref *cexport-state* id) 1) id)))))
(defhle "libSceContentExport" "sceContentExportFinish" :ret :i32 :args ((id :i32))
  (if (cexport-session-p (wrap 32 id))
      (progn (setf (aref *cexport-state* (wrap 32 id)) 0) 0)
      +cexport-error-invalid-argument+))
(defhle "libSceContentExport" "sceContentExportCancel" :ret :i32 :args ((id :i32))
  (if (cexport-session-p (wrap 32 id)) +cexport-error-invalid-state+ +cexport-error-invalid-argument+))
(defhle "libSceContentExport" "sceContentExportGetProgress" :ret :i32 :args ((id :i32))
  (cond ((= *cexport-init* 0) +cexport-error-not-initialized+)
        ((not (cexport-session-p (wrap 32 id))) +cexport-error-invalid-argument+)
        ((= (aref *cexport-state* (wrap 32 id)) 2) 100)
        (t 0)))
;; (id *param contentLength callback userData *path [stack] pathLength)
(defhle "libSceContentExport" "sceContentExportFromData" :ret :i32 :args ((id :i32) (param :addr) (length :usize) (callback :addr) (data :addr) (path :addr) (path-buffer-length :usize))
  (cond ((= *cexport-init* 0) +cexport-error-not-initialized+)
        ((or (not (cexport-session-p (wrap 32 id))) (= param 0) (= callback 0)) +cexport-error-invalid-argument+)
        ((not (cexport-type-p (+ param 514))) +cexport-error-invalid-content-type+)
        (t (cexport-done (wrap 32 id) path (stack-arg 0)))))
;; (id *param *contentCallback thumbnailType *thumbnailCallback *path [stack] pathLength); the callback
;; parameters {contentLength, func, userData} need both
(defhle "libSceContentExport" "sceContentExportFromDataWithThumbnail" :ret :i32 :args ((id :i32) (param :addr) (content :addr) (type :addr) (thumb :addr) (path :addr) (path-buffer-length :usize))
  (cond ((= *cexport-init* 0) +cexport-error-not-initialized+)
        ((or (not (cexport-session-p (wrap 32 id))) (= param 0) (= content 0) (= thumb 0)
             (= (mem-read 64 content :le) 0) (= (mem-read 64 (+ content 8) :le) 0)
             (= (mem-read 64 thumb :le) 0) (= (mem-read 64 (+ thumb 8) :le) 0))
         +cexport-error-invalid-argument+)
        ((not (cexport-type-p (+ param 514))) +cexport-error-invalid-content-type+)
        ((or (= type 0) (not (cexport-type-is type "image/jpeg"))) +cexport-error-thumbnail-type+)
        (t (cexport-done (wrap 32 id) path (stack-arg 0)))))
;; (id *param sourcePath *path pathLength) and (id *param sourcePath thumbnailPath *path pathLength)
(defhle "libSceContentExport" "sceContentExportFromFile" :ret :i32 :args ((id :i32) (param :addr) (source :addr) (path :addr) (n :usize))
  (cond ((not (cexport-session-p (wrap 32 id))) +cexport-error-invalid-argument+)
        ((or (= param 0) (= source 0)) +cexport-error-invalid-argument+)
        (t (cexport-done (wrap 32 id) path n))))
(defhle "libSceContentExport" "sceContentExportFromFileWithThumbnail" :ret :i32 :args ((id :i32) (param :addr) (source :addr) (thumb :addr) (path :addr) (n :usize))
  (cond ((not (cexport-session-p (wrap 32 id))) +cexport-error-invalid-argument+)
        ((or (= param 0) (= source 0) (= thumb 0)) +cexport-error-invalid-argument+)
        (t (cexport-done (wrap 32 id) path n))))
(defhle "libSceContentExport" "sceContentExportInit" :ret :i32 :args ((param :addr))
  (cond ((= param 0) +cexport-error-invalid-argument+)
        ((= *cexport-init* 1) +cexport-error-invalid-state+)
        (t (setq *cexport-init* 1) 0)))
(defhle "libSceContentExport" "sceContentExportFromFileForSf" :ret :i32
  :args ((exp-id :i32) (param :addr) (sf-param :addr) (source-path :addr) (thumbnail-path :addr)
         (path :addr) (path-buffer-length :usize))
  (cond ((not (cexport-session-p (wrap 32 exp-id))) +cexport-error-invalid-argument+)
        ((or (= param 0) (= source-path 0)) +cexport-error-invalid-argument+)
        (t (cexport-done (wrap 32 exp-id) path path-buffer-length))))
(defhle "libSceContentExport" "sceContentExportFromFileWithContentIdList" :ret :i32
  :args ((exp-id :i32) (param :addr) (source-path :addr) (thumbnail-path :addr) (content-ids :addr)
         (content-count :u32) (path :addr) (path-buffer-length :usize))
  (cond ((not (cexport-session-p (wrap 32 exp-id))) +cexport-error-invalid-argument+)
        ((or (= param 0) (= source-path 0)) +cexport-error-invalid-argument+)
        (t (cexport-done (wrap 32 exp-id) path path-buffer-length))))
(defhle "libSceContentExport" "sceContentExportFromFileWithTitleIdList" :ret :i32
  :args ((exp-id :i32) (param :addr) (source-path :addr) (thumbnail-path :addr) (title-id-list :addr)
         (path :addr) (path-buffer-length :usize))
  (cond ((not (cexport-session-p (wrap 32 exp-id))) +cexport-error-invalid-argument+)
        ((or (= param 0) (= source-path 0)) +cexport-error-invalid-argument+)
        (t (cexport-done (wrap 32 exp-id) path path-buffer-length))))
(defhle "libSceContentExport" "sceContentExportAddToFavorites" :ret :i32 :args ((content-id :i64))
  (if (= *cexport-init* 0) +cexport-error-not-initialized+ 0))
(defhle "libSceContentExport" "sceContentExportRemoveFromFavorites" :ret :i32 :args ((content-id :i64))
  (if (= *cexport-init* 0) +cexport-error-not-initialized+ 0))
(defhle "libSceContentExport" "sceContentExportRenameContent" :ret :i32 :args ((content-id :i64) (name-arg :addr))
  (cond ((= *cexport-init* 0) +cexport-error-not-initialized+)
        ((= name-arg 0) +cexport-error-invalid-argument+)
        (t 0)))
(defhle "libSceContentExport" "sceContentExportValidateContents" :ret :i32 :args ((content-ids :addr) (count :u32))
  (cond ((= *cexport-init* 0) +cexport-error-not-initialized+)
        ((and (/= (wrap 32 count) 0) (= content-ids 0)) +cexport-error-invalid-argument+)
        (t 0)))
(defhle "libSceContentExport" "sceContentExportDataProvideFunction" :ret :i32 :args () 0)
(defhle "libSceContentExport" "sceContentExportFrom" :ret :i32 :args () 0)
(defhle "libSceContentExport" "sceContentExportMalloc" :ret :i32 :args () 0)
(defhle "libSceContentExport" "sceContentExportFree" :ret :i32 :args () 0)

;;; ---- delete ----------------------------------------------------------------------------------------

(defconstant +cdelete-error-invalid-argument+ #x809D5001)
(defconstant +cdelete-error-not-initialized+ #x809D5002)
(defconstant +cdelete-error-already-initialized+ #x809D5003)
(declaim (type u32 *cdelete-init*))
(defparameter *cdelete-init* 0)

(defhle "libSceContentDelete" "sceContentDeleteInitialize" :ret :i32 :args ((param :addr))
  (cond ((or (= param 0) (/= (mem-read 64 (+ param 8) :le) #x4000)) +cdelete-error-invalid-argument+)
        ((= *cdelete-init* 1) +cdelete-error-already-initialized+)
        (t (setq *cdelete-init* 1) 0)))
(defhle "libSceContentDelete" "sceContentDeleteTerminate" :ret :i32 :args ()
  (if (= *cdelete-init* 0) +cdelete-error-not-initialized+ (progn (setq *cdelete-init* 0) 0)))
(defhle "libSceContentDelete" "sceContentDeleteByPath" :ret :i32 :args ((path :addr))
  (cond ((= *cdelete-init* 0) +cdelete-error-not-initialized+)
        ((or (= path 0) (= (mem-read 8 path) 0)) +cdelete-error-invalid-argument+)
        (t 0)))
(defhle "libSceContentDelete" "sceContentDeleteById" :ret :i32 :args ((id :i64))
  (if (= *cdelete-init* 0) +cdelete-error-not-initialized+ 0))
(defhle "libSceContentDelete" "sceContentDeleteByIdListForSf" :ret :i32 :args ((content-ids :addr) (count :usize))
  (cond ((= *cdelete-init* 0) +cdelete-error-not-initialized+)
        ((and (/= count 0) (= content-ids 0)) +cdelete-error-invalid-argument+)
        (t 0)))
(defhle "libSceContentDelete" "sceContentDeleteMemoryInitialize" :ret :i32 :args () 0)
(defhle "libSceContentDelete" "sceContentDeleteMemoryTerminate" :ret :i32 :args () 0)
(defhle "libSceContentDelete" "sceContentDeleteGlobalMstat" :ret :i32 :args () 0)
