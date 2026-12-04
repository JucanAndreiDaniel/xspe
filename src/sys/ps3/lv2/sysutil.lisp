;;;; sysutil.lisp - cellSysutil (callbacks, system parameters) and cellSysmodule.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.ps3.lv2)

(defconstant cell_sysutil_error_type #x8002B101)
(defconstant cell_sysutil_error_value #x8002B102)
(defconstant cell_sysutil_error_size #x8002B103)
(defconstant cell_sysutil_error_num #x8002B104)
(defconstant cell_sysutil_error_busy #x8002B105)
(defconstant cell_sysutil_error_status #x8002B106)
(defconstant cell_sysutil_error_memory #x8002B107)

;; event status values passed to the callbacks
(defconstant cell_sysutil_request_exitgame #x0101)
(defconstant cell_sysutil_drawing_begin #x0121)
(defconstant cell_sysutil_drawing_end #x0122)
(defconstant cell_sysutil_system_menu_open #x0131)
(defconstant cell_sysutil_system_menu_close #x0132)

;;; ---- callbacks ---------------------------------------------------------------------
;;;; Four slots of (callback OPD, userdata). The platform posts events with
;;;; sysutil-post-event; cellSysutilCheckCallback delivers each pending
;;;; event to every registered slot. It calls a guest callback
;;;; f(status, param, userdata) by a tail call whose return address is
;;;; cellSysutilCheckCallback's own thunk, so the callback's return
;;;; re-enters it to deliver the rest; when nothing is left it returns
;;;; CELL_OK to its original caller.

(defconstant sysutil-queue-size 16)

(declaim (type (simple-array (unsigned-byte 32) (4)) *sysutil-cb-func* *sysutil-cb-data*)
         (type (simple-array (unsigned-byte 64) (16)) *sysutil-ev-status* *sysutil-ev-param*)
         (type (unsigned-byte 32) *sysutil-ev-head* *sysutil-ev-count* *sysutil-next-slot* *sysutil-in-check*)
         (type (unsigned-byte 64) *sysutil-cur-status* *sysutil-cur-param* *sysutil-ret-lr*))
(defparameter *sysutil-cb-func* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *sysutil-cb-data* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *sysutil-ev-status* (make-array 16 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *sysutil-ev-param* (make-array 16 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *sysutil-ev-head* 0)
(defparameter *sysutil-ev-count* 0)
(defparameter *sysutil-next-slot* 4)  ; next slot to receive the current event; 4 = none
(defparameter *sysutil-in-check* 0)   ; 1 while delivering
(defparameter *sysutil-cur-status* 0)
(defparameter *sysutil-cur-param* 0)
(defparameter *sysutil-ret-lr* 0)

;; 1 once the game lets the system's background music play over its own
;; sound (cellSysutilEnableBgmPlayback)
(declaim (type (unsigned-byte 32) *sysutil-bgm-enabled*))
(defparameter *sysutil-bgm-enabled* 0)

(defun sysutil-reset ()
  (dotimes (i 4) (setf (aref *sysutil-cb-func* i) 0 (aref *sysutil-cb-data* i) 0))
  (setq *sysutil-ev-head* 0 *sysutil-ev-count* 0 *sysutil-next-slot* 4 *sysutil-in-check* 0
        *sysutil-cur-status* 0 *sysutil-cur-param* 0 *sysutil-ret-lr* 0
        *sysutil-bgm-enabled* 0))

;; the platform's way in: queue an event (e.g. CELL_SYSUTIL_REQUEST_EXITGAME
;; when the window closes); -> 1, or 0 when the queue is full
(define-entry sysutil-post-event "sysutil_post_event" (status param)
  (declare (type (unsigned-byte 64) status param))
  (if (>= *sysutil-ev-count* sysutil-queue-size)
      0
      (let ((i (mod (+ *sysutil-ev-head* *sysutil-ev-count*) sysutil-queue-size)))
        (setf (aref *sysutil-ev-status* i) status
              (aref *sysutil-ev-param* i) param)
        (setq *sysutil-ev-count* (+ *sysutil-ev-count* 1))
        1)))

(defhle "cellSysutil" "cellSysutilRegisterCallback" ((slot u32) (func u32) (userdata u32))
  (if (>= slot 4)
      cell_sysutil_error_value
      (progn (setf (aref *sysutil-cb-func* slot) func
                   (aref *sysutil-cb-data* slot) userdata)
             cell_ok)))

(defhle "cellSysutil" "cellSysutilUnregisterCallback" ((slot u32))
  (if (>= slot 4)
      cell_sysutil_error_value
      (progn (setf (aref *sysutil-cb-func* slot) 0
                   (aref *sysutil-cb-data* slot) 0)
             cell_ok)))

(defhle "cellSysutil" "cellSysutilCheckCallback" ()
  (:returns void)
  (when (= *sysutil-in-check* 0)
    (setq *sysutil-in-check* 1
          *sysutil-ret-lr* (ppu-lr cpu)))
  (loop
    (loop while (< *sysutil-next-slot* 4) do
      (let ((s *sysutil-next-slot*))
        (setq *sysutil-next-slot* (+ s 1))
        (when (/= (aref *sysutil-cb-func* s) 0)
          (hle-tail-call cpu (aref *sysutil-cb-func* s)
                         (hle-thunk-address (hle-index "cellSysutil" "cellSysutilCheckCallback"))
                         *sysutil-cur-status* *sysutil-cur-param* (aref *sysutil-cb-data* s))
          (return-from hle nil))))
    ;; a message dialog that ended (msgdlg.lisp) is told after the events
    (when (and (= *sysutil-ev-count* 0) (msgdlg-deliver cpu))
      (return-from hle nil))
    (when (= *sysutil-ev-count* 0) (return))
    (setq *sysutil-cur-status* (aref *sysutil-ev-status* *sysutil-ev-head*)
          *sysutil-cur-param* (aref *sysutil-ev-param* *sysutil-ev-head*)
          *sysutil-ev-head* (mod (+ *sysutil-ev-head* 1) sysutil-queue-size)
          *sysutil-ev-count* (- *sysutil-ev-count* 1)
          *sysutil-next-slot* 0))
  (setq *sysutil-in-check* 0)
  (setf (ppu-npc cpu) *sysutil-ret-lr*
        (hle-gpr cpu 3) cell_ok))

;;; ---- system parameters ---------------------------------------------------------------
;;;; The console's settings, as the user configured them (defaults: US
;;;; English, cross to enter, YYYYMMDD, 24-hour clock, UTC).

(defconstant cell_sysutil_systemparam_id_lang #x0111)
(defconstant cell_sysutil_systemparam_id_enter_button_assign #x0112)
(defconstant cell_sysutil_systemparam_id_nickname #x0113)
(defconstant cell_sysutil_systemparam_id_date_format #x0114)
(defconstant cell_sysutil_systemparam_id_time_format #x0115)
(defconstant cell_sysutil_systemparam_id_timezone #x0116)
(defconstant cell_sysutil_systemparam_id_summertime #x0117)
(defconstant cell_sysutil_systemparam_id_game_parental_level #x0121)
(defconstant cell_sysutil_systemparam_id_license_area #x0122)
(defconstant cell_sysutil_systemparam_id_game_parental_level0_restrict #x0123)
(defconstant cell_sysutil_systemparam_id_current_username #x0131)
(defconstant cell_sysutil_systemparam_id_current_user_has_np_account #x0141)
(defconstant cell_sysutil_systemparam_id_camera_plfreq #x0151)
(defconstant cell_sysutil_systemparam_id_pad_rumble #x0152)
(defconstant cell_sysutil_systemparam_id_keyboard_type #x0153)
(defconstant cell_sysutil_systemparam_id_japanese_keyboard_entry_method #x0154)
(defconstant cell_sysutil_systemparam_id_chinese_keyboard_entry_method #x0155)
(defconstant cell_sysutil_systemparam_id_pad_autooff #x0156)
(defconstant cell_sysutil_systemparam_id_magnetometer #x0157)

(defconstant cell_sysutil_systemparam_nickname_size #x80)
(defconstant cell_sysutil_systemparam_current_username_size #x40)

(declaim (type (signed-byte 32) *sys-lang* *sys-enter-button* *sys-date-format* *sys-time-format*
               *sys-timezone* *sys-summertime* *sys-parental-level* *sys-license-area*
               *sys-pad-rumble*))
(defparameter *sys-lang* 1)              ; CELL_SYSUTIL_LANG_ENGLISH_US
(defparameter *sys-enter-button* 1)      ; CELL_SYSUTIL_ENTER_BUTTON_ASSIGN_CROSS
(defparameter *sys-date-format* 0)       ; CELL_SYSUTIL_DATE_FMT_YYYYMMDD
(defparameter *sys-time-format* 1)       ; CELL_SYSUTIL_TIME_FMT_CLOCK24
(defparameter *sys-timezone* 0)          ; minutes from UTC
(defparameter *sys-summertime* 0)
(defparameter *sys-parental-level* 0)    ; no restriction
(defparameter *sys-license-area* 1)      ; TODO: confirm the default area code
(defparameter *sys-pad-rumble* 1)

(defhle "cellSysutil" "cellSysutilGetSystemParamInt" ((id s32) (value u32))
  (let ((v 0) (known 1))
    (declare (type (signed-byte 32) v) (type (unsigned-byte 1) known))
    (case id
      (#x0111 (setq v *sys-lang*))
      (#x0112 (setq v *sys-enter-button*))
      (#x0114 (setq v *sys-date-format*))
      (#x0115 (setq v *sys-time-format*))
      (#x0116 (setq v *sys-timezone*))
      (#x0117 (setq v *sys-summertime*))
      (#x0121 (setq v *sys-parental-level*))
      (#x0122 (setq v *sys-license-area*))
      (#x0123 (setq v 0))
      (#x0141 (setq v 0))
      (#x0151 (setq v 0))
      (#x0152 (setq v *sys-pad-rumble*))
      ((#x0153 #x0154 #x0155 #x0156 #x0157) (setq v 0))
      (otherwise (setq known 0)))
    (cond ((= value 0) cell_sysutil_error_value)
          ((= known 0) cell_einval)
          (t (mem-write 32 value v) cell_ok))))

(defhle "cellSysutil" "cellSysutilGetSystemParamString" ((id s32) (buf u32) (bufsize u32))
  (cond ((= buf 0) cell_sysutil_error_value)
        ((= id cell_sysutil_systemparam_id_nickname)
         (if (< bufsize cell_sysutil_systemparam_nickname_size)
             cell_sysutil_error_size
             (progn (guest-fill buf bufsize 0) (guest-write-literal buf "User") cell_ok)))
        ((= id cell_sysutil_systemparam_id_current_username)
         (if (< bufsize cell_sysutil_systemparam_current_username_size)
             cell_sysutil_error_size
             (progn (guest-fill buf bufsize 0) (guest-write-literal buf "User") cell_ok)))
        (t cell_einval)))

;;; ---- the system's background music ------------------------------------------------
;;;; A game may let the music the user chose in the system menu play in
;;;; place of its own (enable), and asks what the player does. There is no
;;;; system menu here, so nothing ever plays: the player's state is always
;;;; STOP, and the enable state is what the game set last (disabled at the
;;;; start). The status layout, the two state codes and the error follow
;;;; RPCS3's Modules/cellSysutil.cpp and cellSysutil.h [RPCS3] (facts only).

(defconstant cell_sysutil_bgmplayback_error_param #x8002B101)
(defconstant cell_sysutil_bgmplayback_status_stop 1)
(defconstant cell_sysutil_bgmplayback_status_enable 0)
(defconstant cell_sysutil_bgmplayback_status_disable 1)

(define-guest-struct cell-sysutil-bgm-playback-status
  (player-state u8) (enable-state u8) (content-id u8 16) (current-fade-ratio u8) (reserved u8 13))

(defhle "cellSysutil" "cellSysutilEnableBgmPlayback" ()
  (setq *sysutil-bgm-enabled* 1)
  cell_ok)

(defhle "cellSysutil" "cellSysutilDisableBgmPlayback" ()
  (setq *sysutil-bgm-enabled* 0)
  cell_ok)

(defhle "cellSysutil" "cellSysutilGetBgmPlaybackStatus" ((status u32))
  (cond ((= status 0) cell_sysutil_bgmplayback_error_param)
        (t (guest-fill status (guest-sizeof cell-sysutil-bgm-playback-status) 0)
           (guest-set cell-sysutil-bgm-playback-status player-state status cell_sysutil_bgmplayback_status_stop)
           (guest-set cell-sysutil-bgm-playback-status enable-state status
                      (if (= *sysutil-bgm-enabled* 1)
                          cell_sysutil_bgmplayback_status_enable
                          cell_sysutil_bgmplayback_status_disable))
           cell_ok)))

;; cellSysCache: game.lisp; cellSaveData: savedata.lisp; cellAudioOut: avconf.lisp; cellMsgDialog: msgdlg.lisp
(defhle-todo "cellSysutil"
  "cellSysutilEnableBgmPlaybackEx" "cellSysutilDisableBgmPlaybackEx" "cellSysutilGetBgmPlaybackStatus2"
  "cellSysutilSetBgmPlaybackExtraParam"
  "cellOskDialogLoadAsync" "cellOskDialogUnloadAsync")

;;; ---- cellSysmodule: every library is HLE and always present -------------------------------

(defhle "cellSysmodule" "cellSysmoduleInitialize" () cell_ok)
(defhle "cellSysmodule" "cellSysmoduleFinalize" () cell_ok)
(defhle "cellSysmodule" "cellSysmoduleLoadModule" ((id u16)) cell_ok)
(defhle "cellSysmodule" "cellSysmoduleUnloadModule" ((id u16)) cell_ok)
(defhle "cellSysmodule" "cellSysmoduleIsLoaded" ((id u16)) cell_ok) ; CELL_SYSMODULE_LOADED
