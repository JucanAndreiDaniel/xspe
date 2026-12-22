;;;; sndtab.lisp - the HLE sound driver's tables and state: the SDK's volume, pitch and modulation tables, its sixteen channels, sixteen sequences, thirty-two tracks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2016-2022 melonDS team
;;;; Copyright 2026 the ScarletNX contributors
;;;;
;;;; [SCARLETNX-NDS] src/nds/hle/sound.c, which ports melonDS's
;;;; HLE_Retail/Sound_Nitro.cpp (melonHLE at b42e2f4, GPL-3.0-or-later): its
;;;; tables, the SDK's, are worked out from their formulas as the program is
;;;; built: the volume in decibel steps and a quarter of the LFO's sine here,
;;;; the pitch's and the volume's steps in bios/bios7tab.lisp, for the BIOS's
;;;; calls too. The C structures are
;;;; arrays by field, one element per channel, sequence or track; a link (a
;;;; channel's track, the next channel of a track's list, a track's first
;;;; channel) is an index, -1 for none. Each field keeps its C type's width
;;;; where it is stored (S8!, S16!, U8!, U16!).

(in-package :sys.nds)

(defmacro u8! (x) `(ldb (byte 8 0) ,x))
(defmacro u16! (x) `(ldb (byte 16 0) ,x))
(defmacro s8! (x) `(sext 8 (ldb (byte 8 0) ,x)))
(defmacro s16! (x) `(sext 16 (ldb (byte 16 0) ,x)))

;; a note's volume and velocity (0 to 127) in tenths of a decibel: round(400 log10(i / 127)), but for silence and for 1,
;; which is the end of GetVolumeTable's steps; the LFO's quarter sine: round(127 sin(i pi / 64))
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun snd-base-volume-entry (i)
    (case i (0 -32768) (1 -722) (t (round (* 400 (log (/ i 127d0) 10d0))))))
  (defun snd-modulation-entry (i) (round (* 127 (sin (/ (* i 3.141592653589793d0) 64d0))))))

(defmacro def-snd-table (name n entry)
  "NAME: the N entries that ENTRY gives for 0 on, worked out as the program is built"
  `(progn
     (declaim (type (simple-array s32 (,n)) ,name))
     (defparameter ,name
       (make-array ,n :element-type '(signed-byte 32)
                      :initial-contents ',(loop for i below n collect (funcall entry i))))))

(def-snd-table *snd-base-volume-table* 128 snd-base-volume-entry)
(def-snd-table *snd-modulation-table* 33 snd-modulation-entry)

;;; ---- the state ------------------------------------------------------------------------------------------

(defmacro snd-u (name n init)
  `(progn (declaim (type (simple-array u32 (,n)) ,name))
          (defparameter ,name (make-array ,n :element-type 'u32 :initial-element ,init))))
(defmacro snd-s (name n init)
  `(progn (declaim (type (simple-array s32 (,n)) ,name))
          (defparameter ,name (make-array ,n :element-type 's32 :initial-element ,init))))

;; the channels (SndChannel)
(snd-u *c-type* 16 0)                    ; 0 wave, 1 PSG, 2 noise
(snd-u *c-phase* 16 0)                   ; the envelope: 0 attack, 1 decay, 2 sustain, 3 release
(snd-u *c-flags* 16 0)                   ; 0 on, 1 started, 2 the sweep by tick, 3 set up, 4 stop, 5 frequency, 6 volume, 7 pan
(snd-u *c-panb1* 16 0)
(snd-u *c-freqb1* 16 0)
(snd-s *c-volb1* 16 0)
(snd-u *c-freqb2* 16 0)
(snd-u *c-volb2* 16 0)
(snd-s *c-panb2* 16 0)
(snd-s *c-panb3* 16 0)
(snd-s *c-volb3* 16 0)
(snd-s *c-freqb3* 16 0)
(snd-s *c-basevol* 16 0)
(snd-s *c-frpos* 16 0)
(snd-s *c-frlen* 16 0)
(snd-u *c-attack* 16 0)
(snd-u *c-sustain* 16 0)
(snd-u *c-decay* 16 0)
(snd-u *c-release* 16 0)
(snd-u *c-prio* 16 0)
(snd-u *c-pan* 16 0)
(snd-u *c-vol* 16 0)
(snd-u *c-voldiv* 16 0)
(snd-u *c-freq* 16 0)
(snd-u *c-modtype* 16 0)
(snd-u *c-modspeed* 16 0)
(snd-u *c-moddepth* 16 0)
(snd-u *c-modrange* 16 0)
(snd-u *c-moddelay* 16 0)
(snd-u *c-modc1* 16 0)
(snd-u *c-modc2* 16 0)
(snd-s *c-frtarget* 16 0)
(snd-s *c-notelen* 16 0)
(snd-u *c-format* 16 0)
(snd-u *c-repeat* 16 0)
(snd-u *c-swavfreq* 16 0)
(snd-u *c-looppos* 16 0)
(snd-u *c-length* 16 0)
(snd-u *c-addr* 16 0)
(snd-u *c-linked* 16 0)
(snd-s *c-track* 16 -1)
(snd-s *c-next* 16 -1)
(snd-u *chan-volume* 16 0)               ; the volume and pan last set up, before the surround and the master pan
(snd-u *chan-pan* 16 0)

;; the sequences (SndSequence): their tracks 16 a sequence, FFh none
(snd-u *q-flags* 16 0)                   ; 0 on, 1 started, 2 paused
(snd-u *q-pan* 16 0)
(snd-u *q-vol* 16 0)
(snd-s *q-unk06* 16 0)
(snd-u *q-tracks* 256 #xFF)
(snd-u *q-tempo* 16 0)
(snd-u *q-unk1a* 16 0)
(snd-u *q-tick* 16 0)
(snd-u *q-sbnk* 16 0)

;; the tracks (SndTrack)
(snd-u *t-flags* 32 0)                   ; 0 in use, 1 note-wait, 2 muted, 3 tie, 4 ended, 5 portamento, 6 the condition, 7 its channel mask set
(snd-u *t-unk01* 32 0)
(snd-u *t-instr* 32 0)
(snd-u *t-vol* 32 0)
(snd-u *t-expr* 32 0)
(snd-s *t-bend* 32 0)
(snd-u *t-bendrange* 32 0)
(snd-s *t-pan* 32 0)
(snd-s *t-unk09* 32 0)
(snd-s *t-unk0a* 32 0)
(snd-s *t-freq* 32 0)
(snd-u *t-attack* 32 0)
(snd-u *t-decay* 32 0)
(snd-u *t-sustain* 32 0)
(snd-u *t-release* 32 0)
(snd-u *t-prio* 32 0)
(snd-s *t-transpose* 32 0)
(snd-s *t-unk14* 32 0)
(snd-u *t-porta* 32 0)
(snd-s *t-sweep* 32 0)
(snd-u *t-modtype* 32 0)
(snd-u *t-modspeed* 32 0)
(snd-u *t-moddepth* 32 0)
(snd-u *t-modrange* 32 0)
(snd-u *t-moddelay* 32 0)
(snd-u *t-chanmask* 32 0)
(snd-s *t-rest* 32 0)
(snd-u *t-notebuf* 32 0)
(snd-u *t-addr* 32 0)
(snd-u *t-loopaddr* 96 0)                ; 3 a track
(snd-u *t-loopcount* 96 0)
(snd-u *t-looplevel* 32 0)
(snd-s *t-chans* 32 -1)

(declaim (type u32 *snd-shared* *snd-counter*) (type s32 *master-pan* *surround-decay*) (type u8 *snd-version*))
(defparameter *snd-shared* 0)            ; the block shared with the game's library
(defparameter *snd-counter* 0)           ; the driver's random numbers
(defparameter *master-pan* -1)
(defparameter *surround-decay* 0)
(defparameter *snd-version* 0)           ; 0 regular, 1 early (SM64DS's), 2 three short, 3 two short

(defun snd-state-reset ()
  (dotimes (i 16)
    (setf (aref *c-type* i) 0 (aref *c-phase* i) 0 (aref *c-flags* i) 0 (aref *c-panb1* i) 0 (aref *c-freqb1* i) 0
          (aref *c-volb1* i) 0 (aref *c-freqb2* i) 0 (aref *c-volb2* i) 0 (aref *c-panb2* i) 0 (aref *c-panb3* i) 0
          (aref *c-volb3* i) 0 (aref *c-freqb3* i) 0 (aref *c-basevol* i) 0 (aref *c-frpos* i) 0 (aref *c-frlen* i) 0
          (aref *c-attack* i) 0 (aref *c-sustain* i) 0 (aref *c-decay* i) 0 (aref *c-release* i) 0 (aref *c-prio* i) 0
          (aref *c-pan* i) 0 (aref *c-vol* i) 0 (aref *c-voldiv* i) 0 (aref *c-freq* i) 0 (aref *c-modtype* i) 0
          (aref *c-modspeed* i) 0 (aref *c-moddepth* i) 0 (aref *c-modrange* i) 0 (aref *c-moddelay* i) 0
          (aref *c-modc1* i) 0 (aref *c-modc2* i) 0 (aref *c-frtarget* i) 0 (aref *c-notelen* i) 0
          (aref *c-format* i) 0 (aref *c-repeat* i) 0 (aref *c-swavfreq* i) 0 (aref *c-looppos* i) 0
          (aref *c-length* i) 0 (aref *c-addr* i) 0 (aref *c-linked* i) 0 (aref *c-track* i) -1 (aref *c-next* i) -1
          (aref *chan-volume* i) 0 (aref *chan-pan* i) 0)
    (setf (aref *q-flags* i) 0 (aref *q-pan* i) 0 (aref *q-vol* i) 0 (aref *q-unk06* i) 0 (aref *q-tempo* i) 0
          (aref *q-unk1a* i) 0 (aref *q-tick* i) 0 (aref *q-sbnk* i) 0)
    (dotimes (k 16) (setf (aref *q-tracks* (+ (* i 16) k)) #xFF)))
  (dotimes (i 32)
    (setf (aref *t-flags* i) 0 (aref *t-addr* i) 0 (aref *t-notebuf* i) 0 (aref *t-chans* i) -1 (aref *t-looplevel* i) 0
          (aref *t-rest* i) 0))
  (setq *snd-shared* 0 *snd-counter* 0 *master-pan* -1 *surround-decay* 0)
  nil)
