;;;; np.lisp - sceNp and sceNpCommerce2: signed out of PSN.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; With no network there is no PSN: sceNp initialises with the game's
;;;; memory pool and its manager reports SCE_NP_MANAGER_STATUS_OFFLINE;
;;;; sceNpCommerce2 (the store) initialises over it. Checks and codes as
;;;; RPCS3's sceNp.cpp, sceNp.h, sceNpCommerce2.cpp and sceNpCommerce2.h
;;;; read them [RPCS3] (facts only).

(in-package :sys.ps3.lv2)

(defconstant sce_np_error_not_initialized #x8002AA01)
(defconstant sce_np_error_already_initialized #x8002AA02)
(defconstant sce_np_error_invalid_argument #x8002AA03)
(defconstant sce_np_error_insufficient_buffer #x8002AA0F)
(defconstant sce_np_basic_error_not_initialized #x8002A662)
(defconstant sce_np_basic_error_invalid_argument #x8002A665)
(defconstant sce_np_basic_error_exceeds_max #x8002A66B)
(defconstant sce_np_basic_error_not_registered #x8002A66D)
(defconstant sce_np_community_error_already_initialized #x8002A101)
(defconstant sce_np_community_error_not_initialized #x8002A102)
(defconstant sce_np_community_error_invalid_id #x8002A1A3)
(defconstant sce_np_drm_error_invalid_param #x80029502)
(defconstant sce_np_drm_error_license_not_found #x80029521)
(defconstant sce_np_min_pool_size (* 128 1024))
(defconstant sce_np_manager_status_offline -1)
(defconstant sce_np_commerce2_error_already_initialized #x80023002)

(declaim (type (unsigned-byte 32) *np-init* *np-commerce2-init* *np-manager-cb* *np-manager-cb-arg*
               *np-score-init* *np-basic-handler* *np-basic-context* *np-basic-arg* *np-upgrade-said*))
(defparameter *np-init* 0)
(defparameter *np-commerce2-init* 0)
(defparameter *np-manager-cb* 0)        ; sceNpManagerRegisterCallback's function (an OPD), 0 for none
(defparameter *np-manager-cb-arg* 0)

(defparameter *np-score-init* 0)
(defparameter *np-basic-handler* 0)     ; sceNpBasicRegisterHandler's function (an OPD), 0 for none
(defparameter *np-basic-context* 0)     ; its communication id's address
(defparameter *np-basic-arg* 0)
(defparameter *np-upgrade-said* 0)

(defun np-reset ()
  (setq *np-init* 0 *np-commerce2-init* 0 *np-manager-cb* 0 *np-manager-cb-arg* 0 *np-score-init* 0
        *np-basic-handler* 0 *np-basic-context* 0 *np-basic-arg* 0 *np-upgrade-said* 0))

(defhle "sceNp" "sceNpInit" ((poolsize u32) (pool u32))
  (cond ((= *np-init* 1) sce_np_error_already_initialized)
        ((or (= poolsize 0) (= pool 0)) sce_np_error_invalid_argument)
        ((< poolsize sce_np_min_pool_size) sce_np_error_insufficient_buffer)
        (t (setq *np-init* 1) cell_ok)))

;; the end of sceNp drops the handlers the game gave it (RPCS3's
;; rpcs3/Emu/NP/np_handler.cpp, terminate_NP [RPCS3], facts only)
(defhle "sceNp" "sceNpTerm" ()
  (cond ((= *np-init* 0) sce_np_error_not_initialized)
        (t (setq *np-init* 0 *np-manager-cb* 0 *np-manager-cb-arg* 0
                 *np-basic-handler* 0 *np-basic-context* 0 *np-basic-arg* 0)
           cell_ok)))

(defhle "sceNp" "sceNpManagerGetStatus" ((status u32))
  (cond ((= *np-init* 0) sce_np_error_not_initialized)
        ((= status 0) sce_np_error_invalid_argument)
        (t (mem-write 32 status (wrap 32 sce_np_manager_status_offline)) cell_ok)))

;; The manager calls the game back when the connection to PSN changes its
;; state or a ticket comes. Signed out for good, neither happens: the
;; callback is kept and never called.
(defhle "sceNp" "sceNpManagerRegisterCallback" ((callback u32) (arg u32))
  (cond ((= *np-init* 0) sce_np_error_not_initialized)
        ((= callback 0) sce_np_error_invalid_argument)
        (t (setq *np-manager-cb* callback *np-manager-cb-arg* arg) cell_ok)))

(defhle "sceNp" "sceNpManagerUnregisterCallback" ()
  (cond ((= *np-init* 0) sce_np_error_not_initialized)
        (t (setq *np-manager-cb* 0 *np-manager-cb-arg* 0) cell_ok)))

;; The basic handler gets the events of friends, messages and invitations.
;; Signed out, none comes: it is kept (one at a time) and never called.
(defhle "sceNp" "sceNpBasicRegisterHandler" ((context u32) (handler u32) (arg u32))
  (cond ((= *np-init* 0) sce_np_basic_error_not_initialized)
        ((/= *np-basic-handler* 0) sce_np_basic_error_exceeds_max)
        ((or (= context 0) (= handler 0)) sce_np_basic_error_invalid_argument)
        (t (setq *np-basic-handler* handler *np-basic-context* context *np-basic-arg* arg) cell_ok)))

(defhle "sceNp" "sceNpBasicUnregisterHandler" ()
  (cond ((= *np-init* 0) sce_np_basic_error_not_initialized)
        ((= *np-basic-handler* 0) sce_np_basic_error_not_registered)
        (t (setq *np-basic-handler* 0 *np-basic-context* 0 *np-basic-arg* 0) cell_ok)))

;; The score board (rankings). Its start and end are state of the library;
;; nothing makes a title context here (sceNpScoreCreateTitleCtx has no
;; body), so no id names one.
(defhle "sceNp" "sceNpScoreInit" ()
  (cond ((= *np-score-init* 1) sce_np_community_error_already_initialized)
        ((= *np-init* 0) sce_np_error_not_initialized)
        (t (setq *np-score-init* 1) cell_ok)))

(defhle "sceNp" "sceNpScoreTerm" ()
  (cond ((= *np-score-init* 0) sce_np_community_error_not_initialized)
        ((= *np-init* 0) sce_np_error_not_initialized)
        (t (setq *np-score-init* 0) cell_ok)))

(defhle "sceNp" "sceNpScoreDestroyTitleCtx" ((id s32))
  (cond ((= *np-score-init* 0) sce_np_community_error_not_initialized)
        (t sce_np_community_error_invalid_id)))

(defhle-todo "sceNp" "sceNpScoreCreateTitleCtx")

;; A game sold as a trial asks whether the user has the licence that makes
;; it the full game (an .edat of the content id in the user's exdata). The
;; kit reads no such licence: the answer is always that there is none, said
;; once with the content id asked for, and the game runs as its trial.
(defun np-verify-upgrade (content-id)
  (declare (type (unsigned-byte 32) content-id))
  (cond ((= content-id 0) sce_np_drm_error_invalid_param)
        (t (when (= *np-upgrade-said* 0)
             (setq *np-upgrade-said* 1)
             (lib:say 0 "np: the upgrade licence of " (text content-id (lib:cstr-len content-id 48))
                      " is not looked for (the kit reads no upgrade licence): the game runs as its trial"))
           sce_np_drm_error_license_not_found)))

(defhle "sceNp" "sceNpDrmVerifyUpgradeLicense" ((content-id u32))
  (np-verify-upgrade content-id))

(defhle "sceNp" "sceNpDrmVerifyUpgradeLicense2" ((content-id u32))
  (np-verify-upgrade content-id))

(defhle "sceNpCommerce2" "sceNpCommerce2Init" ()
  (cond ((= *np-commerce2-init* 1) sce_np_commerce2_error_already_initialized)
        ((= *np-init* 0) sce_np_error_not_initialized)
        (t (setq *np-commerce2-init* 1) cell_ok)))

(defhle "sceNpCommerce2" "sceNpCommerce2Term" ()
  (setq *np-commerce2-init* 0)
  cell_ok)
