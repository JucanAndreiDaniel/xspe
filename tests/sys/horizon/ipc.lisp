;; Horizon's IPC (src/sys/horizon/ipc): CMIF and TIPC messages written into
;; guest memory as a client writes them (libnx's cmifMakeRequest; Switchbrew
;; "IPC Marshalling"), served, and the reply's words printed. sm through
;; svcConnectToNamedPort, then its commands; set and set:sys; the kernel's
;; refusals and sf's; the control requests and a domain; Close and
;; CloseHandle. Each line: what was sent, the SVC's result, then the reply's
;; first words (or the buffer's).
(in-package :sys.horizon.ipc)

(defconstant +msg+ #x06000000)      ; the message buffer: thread 0's TLS
(defconstant +buf+ #x06100000)      ; buffers the requests name
(defconstant +name+ #x06200000)     ; a port's name

(defun put32 (a v) (ww32 a v))

;; a request as libnx writes it: the header words, the special header (the
;; pid, copy and move handles), X, A and B descriptors, the data words (16
;; bytes for the alignment, a domain header, the CmifInHeader "SFCI", the
;; raw data), then the receive list (C). RAW is a list of 32-bit words. ->
;; nothing; the message is at +MSG+
(defun request (type cmd raw &key pid copy move x a b c domain (dom-kind 1) (version 0) (token #x1234)
                                  in-objs (ndata-extra 0) (magic #x49434653))
  (dotimes (i 64) (put32 (+ +msg+ (* 4 i)) #xDEADBEEF))
  (let* ((special (or pid copy move))
         (nc (length c))
         (cmode (cond ((= nc 0) 0) ((= nc 1) 2) (t (+ nc 2))))
         (off 8)
         (payload (+ 16 (* 4 (length raw))))
         (data-bytes (+ 16 (if domain 16 0) payload (* 4 (length in-objs))))
         (ndata (+ (ceiling data-bytes 4) ndata-extra)))
    (put32 +msg+ (logior type (ash (length x) 16) (ash (length a) 20) (ash (length b) 24)))
    (put32 (+ +msg+ 4) (logior ndata (ash cmode 10) (if special #x80000000 0)))
    (when special
      (put32 (+ +msg+ 8) (logior (if pid 1 0) (ash (length copy) 1) (ash (length move) 5)))
      (setq off 12)
      (when pid (put32 (+ +msg+ 12) #x77) (put32 (+ +msg+ 16) 0) (setq off 20))
      (dolist (h (append copy move)) (put32 (+ +msg+ off) h) (incf off 4)))
    (dolist (d x)                       ; (address size index)
      (destructuring-bind (addr size &optional (idx 0)) d
        (put32 (+ +msg+ off) (logior (ldb (byte 6 0) idx) (ash (ldb (byte 3 36) addr) 6) (ash (ldb (byte 3 6) idx) 9)
                                     (ash (ldb (byte 4 32) addr) 12) (ash size 16)))
        (put32 (+ +msg+ off 4) (ldb (byte 32 0) addr))
        (incf off 8)))
    (dolist (d (append a b))            ; (address size)
      (destructuring-bind (addr size) d
        (put32 (+ +msg+ off) (ldb (byte 32 0) size))
        (put32 (+ +msg+ off 4) (ldb (byte 32 0) addr))
        (put32 (+ +msg+ off 8) (logior (ash (ldb (byte 22 36) addr) 2) (ash (ldb (byte 4 32) size) 24)
                                       (ash (ldb (byte 4 32) addr) 28)))
        (incf off 12)))
    (let ((d (* 16 (ceiling off 16))) (end (+ off (* 4 ndata))))
      (dotimes (i (- d off)) (ww8 (+ +msg+ off i) 0))
      (when domain                      ; (object-id)
        (put32 (+ +msg+ d) (logior dom-kind (ash (length in-objs) 8) (ash payload 16)))
        (put32 (+ +msg+ d 4) (first domain))
        (put32 (+ +msg+ d 8) 0)
        (put32 (+ +msg+ d 12) token)
        (incf d 16))
      (put32 (+ +msg+ d) magic)
      (put32 (+ +msg+ d 4) version)
      (put32 (+ +msg+ d 8) cmd)
      (put32 (+ +msg+ d 12) token)
      (loop for w in raw for i from 0 do (put32 (+ +msg+ d 16 (* 4 i)) w))
      (loop for o in in-objs for i from 0 do (put32 (+ +msg+ d 16 (* 4 (length raw)) (* 4 i)) o))
      (loop for e in c for i from 0     ; (address size)
            do (put32 (+ +msg+ end (* 8 i)) (ldb (byte 32 0) (first e)))
               (put32 (+ +msg+ end (* 8 i) 4) (logior (ldb (byte 16 32) (first e)) (ash (second e) 16)))))))

;; a TIPC request: the type is 16 + the command, the raw data right after the headers
(defun tipc-request (cmd raw)
  (dotimes (i 64) (put32 (+ +msg+ (* 4 i)) #xDEADBEEF))
  (put32 +msg+ (+ 16 cmd))
  (put32 (+ +msg+ 4) (length raw))
  (loop for w in raw for i from 0 do (put32 (+ +msg+ 8 (* 4 i)) w)))

(defun words (n) (loop for i below n collect (wr32 (+ +msg+ (* 4 i)))))

(defun show (what rc n)
  (format t "~A: ~X~%   ~{~8,'0X~^ ~}~%" what rc (words n)))

(defun send (h what n)
  (show what (ipc-request h +msg+ +msg-size+) n))

;; the handle a reply's special header gives: the first handle
(defun reply-handle () (wr32 (+ +msg+ 12)))

;; an 8-byte name as sm reads it, two words
(defun name-words (s)
  (let ((w 0)) (loop for ch across s for i from 0 do (setq w (logior w (ash (char-code ch) (* 8 i)))))
    (list (ldb (byte 32 0) w) (ldb (byte 32 32) w))))

(kernel-reset)
(ipc-reset)
(setq *thr-current* 0)

;;; ---- svcConnectToNamedPort --------------------------------------------------------------------

(defun connect (s)
  (let ((cpu (aref *k-cpu* 0)))
    (dotimes (i 16) (ww8 (+ +name+ i) (if (< i (length s)) (char-code (char s i)) 0)))
    (setf (aref (a64-x cpu) 1) +name+ (aref (a64-x cpu) 0) 0)
    (svc-connect-to-named-port cpu)
    (format t "ConnectToNamedPort ~S: ~X, handle ~X~%" s (aref (a64-x cpu) 0) (aref (a64-x cpu) 1))
    (aref (a64-x cpu) 1)))

(defparameter *sm* (connect "sm:"))
(connect "nosuch")
(connect "")
(connect "twelve-chars")              ; no NUL in 12 bytes: OutOfRange

;;; ---- sm --------------------------------------------------------------------------------------

(request 4 0 '(0 0) :pid t)
(send *sm* "sm RegisterClient (pid)" 8)
(request 4 1 (name-words "set"))
(send *sm* "sm GetServiceHandle set" 12)
(defparameter *set* (reply-handle))
(request 4 1 (name-words "set:sys"))
(send *sm* "sm GetServiceHandle set:sys" 12)
(defparameter *setsys* (reply-handle))
(request 4 1 (name-words "fsp-srv"))
(send *sm* "sm GetServiceHandle fsp-srv (a stand-in)" 12)
(defparameter *standin* (reply-handle))
(request 4 1 (name-words ""))
(send *sm* "sm GetServiceHandle \"\": InvalidServiceName" 8)
(request 4 1 (list #x00006573 #x74))  ; "se", a NUL, then "t"
(send *sm* "sm GetServiceHandle se\\0\\0\\0\\0t: InvalidServiceName" 8)
(request 4 2 (append (name-words "mine") '(1 4)))
(send *sm* "sm RegisterService mine: NotAllowed" 8)
(request 4 3 (name-words "set"))
(send *sm* "sm UnregisterService set: NotAllowed" 8)
(request 4 3 (name-words "nosuch"))
(send *sm* "sm UnregisterService nosuch: NotRegistered" 8)
(request 4 1 '())
(send *sm* "sm GetServiceHandle, no raw data: InvalidCmifRequest" 8)
(request 4 4 '(0 0) :pid t)
(send *sm* "sm DetachClient (a stub)" 8)

;;; ---- sm over TIPC ----------------------------------------------------------------------------

(tipc-request 1 (name-words "set"))
(send *sm* "sm TIPC GetServiceHandle set" 6)
(handle-close (reply-handle))
(tipc-request 2 (append '(7) (name-words "mine") '(4 1)))
(send *sm* "sm TIPC RegisterService, a service space: NotAllowed" 4)
(tipc-request 2 (append (name-words "") '(4 1)))
(send *sm* "sm TIPC RegisterService \"\": InvalidServiceName" 4)
(tipc-request 3 (append '(7) (name-words "nosuch")))
(send *sm* "sm TIPC UnregisterService nosuch, a service space: NotRegistered" 4)
(tipc-request 3 '(1 2 3))
(send *sm* "sm TIPC UnregisterService, 12 bytes, a bad name: InvalidServiceName" 4)
(tipc-request 2 '(1 2 3))
(send *sm* "sm TIPC RegisterService, 12 bytes: InvalidCmifRequest" 4)

;;; ---- set -------------------------------------------------------------------------------------

(request 4 0 '())
(send *set* "set GetLanguageCode" 12)
(dotimes (i 64) (ww32 (+ +buf+ (* 4 i)) #xAAAAAAAA))
(request 4 1 '() :c (list (list +buf+ #x50)))
(send *set* "set GetAvailableLanguageCodes, 0x50 bytes" 12)
(format t "   buffer ~{~8,'0X~^ ~}~%" (loop for i below 22 collect (wr32 (+ +buf+ (* 4 i)))))
(dotimes (i 64) (ww32 (+ +buf+ (* 4 i)) #xAAAAAAAA))
(request 4 5 '() :b (list (list +buf+ #x100)))
(send *set* "set GetAvailableLanguageCodes2, 0x100 bytes" 12)
(format t "   buffer ~{~8,'0X~^ ~}~%" (loop for i below 38 collect (wr32 (+ +buf+ (* 4 i)))))
(request 4 2 '(13))
(send *set* "set MakeLanguageCode 13" 12)
(request 4 2 '(18))
(send *set* "set MakeLanguageCode 18: LanguageOutOfRange" 8)
(request 4 3 '())
(send *set* "set GetAvailableLanguageCodeCount" 12)
(request 4 6 '())
(send *set* "set GetAvailableLanguageCodeCount2" 12)
(request 4 4 '())
(send *set* "set GetRegionCode" 12)
(request 4 7 '() :b (list (list +buf+ #x1000)))
(send *set* "set GetKeyCodeMap (no body here)" 8)
(dotimes (i 64) (ww32 (+ +buf+ (* 4 i)) #xAAAAAAAA))
(request 4 11 '() :b (list (list +buf+ #x80)))
(send *set* "set GetDeviceNickName" 8)
(format t "   buffer ~{~8,'0X~^ ~}~%" (loop for i below 3 collect (wr32 (+ +buf+ (* 4 i)))))
(request 4 0 '() :pid t)
(send *set* "set GetLanguageCode with a pid: InvalidCmifRequest" 8)
(request 4 1 '())
(send *set* "set GetAvailableLanguageCodes, no buffer (C is not counted)" 12)
(request 4 999 '(1 2))
(send *set* "set cmd 999 (undeclared): success, the message zeroed" 12)
(request 4 0 '())
(send *standin* "fsp-srv (a stand-in) cmd 0" 12)

;;; ---- set:sys ---------------------------------------------------------------------------------

(dotimes (i 64) (ww32 (+ +buf+ (* 4 i)) #xAAAAAAAA))
(request 4 3 '() :c (list (list +buf+ #x100)))
(send *setsys* "set:sys GetFirmwareVersion" 8)
(format t "   buffer 0x00 ~{~8,'0X~^ ~}~%" (loop for i below 4 collect (wr32 (+ +buf+ (* 4 i)))))
(format t "   buffer 0x68 ~{~8,'0X~^ ~}~%" (loop for i below 2 collect (wr32 (+ +buf+ #x68 (* 4 i)))))
(format t "   buffer 0x80 ~{~8,'0X~^ ~}~%" (loop for i below 10 collect (wr32 (+ +buf+ #x80 (* 4 i)))))
(request 4 35 '())
(send *setsys* "set:sys GetVibrationMasterVolume" 12)
(request 4 136 '())
(send *setsys* "set:sys GetKeyboardLayout" 12)
(request 4 137 '(3))
(send *setsys* "set:sys SetKeyboardLayout 3" 8)
(request 4 136 '())
(send *setsys* "set:sys GetKeyboardLayout" 12)
(request 4 24 '(#xFFFFFFFF))
(send *setsys* "set:sys SetColorSetId -1" 8)
(request 4 23 '())
(send *setsys* "set:sys GetColorSetId" 12)
(request 4 37 '() :x (list (list +buf+ #x48 0) (list (+ +buf+ #x48) #x48 1)))
(send *setsys* "set:sys GetSettingsItemValueSize (a stub)" 12)

;;; ---- the kernel's refusals and sf's ----------------------------------------------------------

(request 4 0 '() :move '(#x1234))
(send *set* "a move handle: InvalidCombination, the message as it was" 4)
(request 4 0 '() :ndata-extra 60)
(send *set* "data past the 0x100 bytes of the message: InvalidCombination" 2)
(request 4 0 '() :b (list (list #x8000000000 #x10)))
(send *set* "a buffer outside the space: InvalidCurrentMemory" 2)
(request 4 0 '() :magic #x12345678)
(send *set* "no SFCI: InvalidCmifInHeader" 8)
(request 4 0 '() :version 2)
(send *set* "version 2: InvalidCmifInHeader" 8)
(request 4 0 '() :ndata-extra -5)
(send *set* "a short data region: InvalidCmifHeaderSize" 8)
(request 4 0 '())
(send #x1234 "a handle that is no session: InvalidHandle" 2)

;;; ---- the control requests and a domain ---------------------------------------------------------

(request 5 3 '())
(send *set* "control QueryPointerBufferSize" 12)
(request 5 2 '())
(send *set* "control CloneCurrentObject" 12)
(defparameter *clone* (reply-handle))
(request 5 0 '())
(send *set* "control ConvertCurrentObjectToDomain" 12)
(request 5 0 '())
(send *set* "control ConvertCurrentObjectToDomain again" 12)
(request 4 0 '() :domain '(1))
(send *set* "domain object 1 GetLanguageCode" 16)
(request 4 0 '() :domain '(2))
(send *set* "domain object 2: TargetObjectNotFound" 12)
(request 4 0 '() :domain '(1) :in-objs '(1))
(send *set* "domain object 1 GetLanguageCode with an object: InvalidInObjectCount" 12)
(request 4 0 '() :domain '(1) :dom-kind 3)
(send *set* "domain message kind 3: InvalidCmifInHeader" 12)
(request 5 1 '(1))
(send *set* "control CopyFromCurrentDomain 1" 12)
(defparameter *copy* (reply-handle))
(request 5 1 '(5))
(send *set* "control CopyFromCurrentDomain 5: DomainObjectNotFound" 8)
(request 5 1 '(1))
(send *clone* "control CopyFromCurrentDomain on a plain session: TargetNotDomain" 8)
(request 5 9 '())
(send *set* "control 9: UnknownMethodId" 8)
(request 4 0 '() :domain '(1) :dom-kind 2)
(send *set* "domain Close of object 1" 12)
(request 4 0 '() :domain '(1))
(send *set* "domain object 1 after its Close: TargetObjectNotFound" 12)
(request 4 0 '())
(send *copy* "the copy of object 1 still serves GetLanguageCode" 12)

;;; ---- Close and CloseHandle -------------------------------------------------------------------

(request 2 0 '())
(send *clone* "type 2 (Close): SessionClosed" 2)
(request 4 0 '())
(send *clone* "a request on the closed session: SessionClosed" 2)
(format t "CloseHandle of the closed session: ~X~%" (handle-close *clone*))
(format t "CloseHandle of set:sys: ~X~%" (handle-close *setsys*))
(request 4 3 '() :c (list (list +buf+ #x100)))
(send *setsys* "a request on the closed handle: InvalidHandle" 2)
(format t "requests with no body here: ~D, to undeclared commands: ~D~%" *ipc-todo* *ipc-unknown*)
