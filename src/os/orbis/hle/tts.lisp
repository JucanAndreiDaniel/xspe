;;;; tts.lisp - libSceTextToSpeech: the system's speech synthesis, which no game reaches here.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The library's functions talk to a speech server, which an offline console without one does
;;;; not have: each checks its id (0..2 a port; a speech id for pause and resume) and answers
;;;; INVALID_ID or NOT_INITIALIZED; Init answers the server unreachable (#x814900FF, the same code
;;;; as INVALID_ID). Facts from [ANYPS5] core/libs/prx/libSceTextToSpeech/Export.cpp (its error
;;;; codes and checks). No code taken.

(in-package :os.orbis)

(defconstant +tts-error-invalid-id+ #x814900FF)
(defconstant +tts-error-not-initialized+ #x81490020)

(defun tts-check (id)
  (declare (type u64 id))
  (if (> (wrap 32 id) 2) +tts-error-invalid-id+ +tts-error-not-initialized+))
;; a speech's id: 1, 2 or #xFFFFFFFF.. are not ids of one (id - 3 wraps below #xFFFFFFFE)
(defun tts-check-playing (id)
  (declare (type u64 id))
  (if (< (wrap 32 (- (wrap 32 id) 3)) #xFFFFFFFE) +tts-error-invalid-id+ +tts-error-not-initialized+))

(defhle "libSceTextToSpeech" "sceTextToSpeechCancelImpl" :ret :i32 :args ((id :u32)) (tts-check id))
(defhle "libSceTextToSpeech" "sceTextToSpeechCloseImpl" :ret :i32 :args ((id :u32)) (tts-check id))
(defhle "libSceTextToSpeech" "sceTextToSpeechOpenImpl" :ret :i32 :args ((id :u32)) (tts-check id))
(defhle "libSceTextToSpeech" "sceTextToSpeechSpeakImpl" :ret :i32 :args ((id :u32)) (tts-check id))
(defhle "libSceTextToSpeech" "sceTextToSpeechTermImpl" :ret :i32 :args ((id :u32)) (tts-check id))
(defhle "libSceTextToSpeech" "sceTextToSpeechPauseImpl" :ret :i32 :args ((id :u32)) (tts-check-playing id))
(defhle "libSceTextToSpeech" "sceTextToSpeechResumeImpl" :ret :i32 :args ((id :u32)) (tts-check-playing id))

;; (id, parameter)
(defhle "libSceTextToSpeech" "sceTextToSpeechInitImpl" :ret :i32 :args ((id :u32) (param :addr))
  (cond ((> (wrap 32 id) 2) +tts-error-invalid-id+)
        ((= param 0) #x81490010)
        (t #x814900FF)))

;; (int id)
(defhle "libSceTextToSpeech" "sceTextToSpeechSpeakContinuousImpl" :ret :i32 :args ((id :i32))
  (if (or (= (wrap 32 id) 0) (logbitp 31 id)) +tts-error-invalid-id+ +tts-error-not-initialized+))

(defhle "libSceTextToSpeech" "sceTextToSpeechGetStatusImpl" :ret :i32 :args ((id :u32) (status :addr))
  (cond ((> (wrap 32 id) 2) +tts-error-invalid-id+)
        ((= status 0) #x81490010)
        (t (mem-write 32 status 0 :le) +tts-error-not-initialized+)))
(defhle "libSceTextToSpeech" "#6ZLFpZLuqEk" :ret :i32 :args ((id :u32)) (tts-check id))
(defhle "libSceTextToSpeech" "#L-pHC7qtEug" :ret :i32 :args ((id :u32) (status :addr))
  (cond ((> (wrap 32 id) 2) +tts-error-invalid-id+)
        ((= status 0) #x81490010)
        (t (mem-write 32 status 0 :le) +tts-error-not-initialized+)))

;; public libSceTextToSpeech wrappers ([SHADPS4]): offline console has no speech server
(defhle "libSceTextToSpeech" "sceTextToSpeechInitialize" :ret :i32 :args ((param :addr))
  (if (= param 0) #x81490010 0))
(defhle "libSceTextToSpeech" "sceTextToSpeechTerminate" :ret :i32 :args () 0)
(defhle "libSceTextToSpeech" "sceTextToSpeechOpen" :ret :i32 :args ((param :addr)) 0)
(defhle "libSceTextToSpeech" "sceTextToSpeechClose" :ret :i32 :args () 0)
(defhle "libSceTextToSpeech" "sceTextToSpeechSpeak" :ret :i32 :args ((text :addr) (param :addr)) 0)
(defhle "libSceTextToSpeech" "sceTextToSpeechCancel" :ret :i32 :args () 0)
(defhle "libSceTextToSpeech" "sceTextToSpeechPause" :ret :i32 :args () 0)
(defhle "libSceTextToSpeech" "sceTextToSpeechResume" :ret :i32 :args () 0)
(defhle "libSceTextToSpeech" "sceTextToSpeechGetStatus" :ret :i32 :args ((status :addr))
  (when (/= status 0) (mem-write 32 status 0 :le))
  0)
