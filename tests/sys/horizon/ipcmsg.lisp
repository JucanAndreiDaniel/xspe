;; ipcmsg.lisp - the IPC tests' messages: requests written into guest
;; memory as a client writes them (libnx's cmifMakeRequest; Switchbrew "IPC
;; Marshalling"), sent, and the reply's words shown. ipc.lisp and fs.lisp
;; load it first.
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

;; svcConnectToNamedPort(S) on thread 0 -> the session's handle
(defun connect (s)
  (let ((cpu (aref *k-cpu* 0)))
    (dotimes (i 16) (ww8 (+ +name+ i) (if (< i (length s)) (char-code (char s i)) 0)))
    (setf (aref (a64-x cpu) 1) +name+ (aref (a64-x cpu) 0) 0)
    (svc-connect-to-named-port cpu)
    (format t "ConnectToNamedPort ~S: ~X, handle ~X~%" s (aref (a64-x cpu) 0) (aref (a64-x cpu) 1))
    (aref (a64-x cpu) 1)))
