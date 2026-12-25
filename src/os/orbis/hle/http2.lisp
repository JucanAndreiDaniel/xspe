;;;; http2.lisp - the rest of libSceHttp2: settings, cookie boxes, async calls, WebSockets.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The handles are http.lisp's. A template's settings (authentication on, gzip inflation on, gzip
;;;; header stripping off, auto redirect 1, no cookie box) go to each request made of it; a setting is
;;;; taken by a template or a request, anything else is INVALID_ID. A cookie box is a cookie jar of
;;;; http1.lisp (8 at most) with libSceHttp2's rules: no total size, a limit set keeps the cookies, a
;;;; Domain not allowed or not matched REJECTED (#x817B1219). Offline, an async send ends at once with
;;;; TIMEOUT, an async read with the send's error (or 0 bytes), each raising the user event of its
;;;; SceHttp2AsyncOption {equeue, id s32 at 8, data at 16}; WaitAsync gives the last of them as
;;;; SceHttp2AsyncResult {event s32 (0 send, 1 read), request s32, result s32}. A WebSocket request is
;;;; made (ws or wss only, UNSUPPORTED_SCHEME #x817B1061 else) but never connects (NOT_CONNECTED
;;;; #x817B1065). Facts: [ANYPS5] core/libs/prx/libSceHttp2 (Export.cpp, Cookies.cpp, Transport.hpp,
;;;; include/Http2.hpp): the codes, checks, defaults, layouts; [KYTYPS5] src/libs/libHttp2.cpp: the
;;;; async calls.

(in-package :os.orbis)

(defconstant +http2-out-of-size+ #x817B1104)
(defconstant +http2-rejected+ #x817B1219)
(defconstant +http2-not-connected+ #x817B1065)
(defconstant +http2-unsupported-scheme+ #x817B1061)

(defconstant +h2s-auth+ 1)
(defconstant +h2s-inflate+ 2)
(defconstant +h2s-strip+ 4)
(declaim (type (simple-array u64 (128)) *h2-flags* *h2-redirect* *h2-box* *h2-ws* *h2-pool* *h2-aevent* *h2-aresult*)
         (type (simple-array u64 (8)) *h2-jar-box*))
(defparameter *h2-flags* (make-array 128 :element-type 'u64 :initial-element 0))
(defparameter *h2-redirect* (make-array 128 :element-type 'u64 :initial-element 0))
(defparameter *h2-box* (make-array 128 :element-type 'u64 :initial-element 0))
(defparameter *h2-ws* (make-array 128 :element-type 'u64 :initial-element 0))
(defparameter *h2-pool* (make-array 128 :element-type 'u64 :initial-element 0))     ; a context's pool size
(defparameter *h2-aevent* (make-array 128 :element-type 'u64 :initial-element 0))
(defparameter *h2-aresult* (make-array 128 :element-type 'u64 :initial-element 0))
(defparameter *h2-jar-box* (make-array 8 :element-type 'u64 :initial-element 0))   ; a jar's cookie box id, 0 free

(defun h2-made (id parent)
  "the new handle ID's settings: its template's (PARENT a slot), or the defaults"
  (declare (type u64 id parent))
  (when (< id #x80000000)
    (let ((s (- id 1)))
      (if (and (< parent +h2-handles+) (= (aref *h2-kind* parent) +h2-template+))
          (setf (aref *h2-flags* s) (aref *h2-flags* parent) (aref *h2-redirect* s) (aref *h2-redirect* parent)
                (aref *h2-box* s) (aref *h2-box* parent))
          (setf (aref *h2-flags* s) (logior +h2s-auth+ +h2s-inflate+) (aref *h2-redirect* s) 1 (aref *h2-box* s) 0))
      (setf (aref *h2-ws* s) 0 (aref *h2-aevent* s) 0 (aref *h2-aresult* s) 0)))
  id)

;; (memid sslid poolsize maxConcurrentRequest) -> a context id
(defhle "libSceHttp2" "sceHttp2Init" :ret :i32 :args ((memid :i32) (sslid :i32) (poolsize :usize) (maxreq :i32))
  (let ((id (h2-new +h2-context+ 0))) (when (< id #x80000000) (setf (aref *h2-pool* (- id 1)) poolsize)) id))
;; (ctx userAgent httpVer isAutoProxyConf)
(defhle "libSceHttp2" "sceHttp2CreateTemplate" :ret :i32 :args ((ctx :i32) (ua :addr) (ver :i32) (proxy :i32))
  (let ((s (h2-of ctx +h2-context+))) (if (= s +h2-handles+) +http2-error-invalid-id+ (h2-made (h2-new +h2-template+ s) +h2-handles+))))
;; (tmpl method url contentLength)
(defhle "libSceHttp2" "sceHttp2CreateRequestWithURL" :ret :i32 :args ((tmpl :i32) (method :addr) (url :addr) (len :u64))
  (let ((s (h2-of tmpl +h2-template+)))
    (cond ((or (= method 0) (= url 0)) +http2-error-null-pointer+)
          ((= s +h2-handles+) +http2-error-invalid-id+)
          (t (h2-made (h2-new +h2-request+ s) s)))))

;;; ---- settings --------------------------------------------------------------------------------------

(defmacro with-h2 ((id) &body body)
  "BODY with S the slot of template or request ID, else INVALID_ID"
  `(let ((s (h2-of ,id 0))) (declare (type u64 s)) (if (= s +h2-handles+) +http2-error-invalid-id+ (progn ,@body))))
(defun h2-flag (id bit on)
  (declare (type u64 id bit on))
  (with-h2 (id) (setf (aref *h2-flags* s) (if (/= (wrap 32 on) 0) (logior (aref *h2-flags* s) bit) (logand (aref *h2-flags* s) (lognot bit)))) 0))
(defhle "libSceHttp2" "sceHttp2SetAuthEnabled" :ret :i32 :args ((id :i32) (on :i32)) (h2-flag id +h2s-auth+ on))
(defhle "libSceHttp2" "sceHttp2SetInflateGZIPEnabled" :ret :i32 :args ((id :i32) (on :i32)) (h2-flag id +h2s-inflate+ on))
;; a request already sent takes it and keeps nothing
(defhle "libSceHttp2" "sceHttp2SetStripGZIPHeadersEnabled" :ret :i32 :args ((id :i32) (on :i32))
  (let ((r (h2-of id +h2-request+)))
    (if (and (< r +h2-handles+) (/= (aref *h2-result* r) +http2-error-before-send+)) 0 (h2-flag id +h2s-strip+ on))))
(defhle "libSceHttp2" "sceHttp2SetAutoRedirect" :ret :i32 :args ((id :i32) (on :i32)) (with-h2 (id) (setf (aref *h2-redirect* s) (wrap 32 on)) 0))
(defhle "libSceHttp2" "sceHttp2GetAuthEnabled" :ret :i32 :args ((id :i32) (out :addr))
  (with-h2 (id) (if (= out 0) +http2-error-null-pointer+ (progn (mem-write 32 out (if (bits-on (aref *h2-flags* s) +h2s-auth+) 1 0) :le) 0))))
(defhle "libSceHttp2" "sceHttp2GetAutoRedirect" :ret :i32 :args ((id :i32) (out :addr))
  (with-h2 (id) (if (= out 0) +http2-error-invalid-value+ (progn (mem-write 32 out (aref *h2-redirect* s) :le) 0))))
;; (id cookieBoxId): 0 none, else a cookie box
(defhle "libSceHttp2" "sceHttp2SetCookieBox" :ret :i32 :args ((id :i32) (box :i32))
  (if (and (/= box 0) (= (h2-of box +h2-cookies+) +h2-handles+))
      +http2-error-invalid-id+
      (with-h2 (id) (setf (aref *h2-box* s) (wrap 32 box)) 0)))
(defhle "libSceHttp2" "sceHttp2GetCookieBox" :ret :i32 :args ((id :i32) (out :addr))
  (if (= out 0)
      +http2-error-null-pointer+
      (progn (mem-write 32 out 0 :le)
             (with-h2 (id) (if (= (aref *h2-box* s) 0) +http2-error-not-found+ (progn (mem-write 32 out (aref *h2-box* s) :le) 0))))))
;; taken and kept by no one: callbacks, time-outs, retries
(defmacro defh2-take (&rest specs)
  `(progn ,@(mapcar (lambda (sp) `(defhle "libSceHttp2" ,(first sp) ,(second sp) (h2-option ,(first (second sp))))) specs)))
(defh2-take ("sceHttp2SetAuthInfoCallback" (id cb arg)) ("sceHttp2SetCookieRecvCallback" (id cb arg))
  ("sceHttp2SetCookieSendCallback" (id cb arg)) ("sceHttp2SetPreSendCallback" (id cb arg))
  ("sceHttp2SetConnectionWaitTimeOut" (id usec)) ("sceHttp2SetResolveRetry" (id n)) ("sceHttp2SetResolveTimeOut" (id usec))
  ("sceHttp2SetTimeOut" (id usec)))
;; (id name): no header is kept, so none is found
(defhle "libSceHttp2" "sceHttp2RemoveRequestHeader" :ret :i32 :args ((id :i32) (name :addr))
  (if (= name 0) +http2-error-not-found+ (with-h2 (id) +http2-error-not-found+)))
(defhle "libSceHttp2" "sceHttp2AuthCacheFlush" :ret :i32 :args ((ctx :i32)) (if (= (h2-of ctx +h2-context+) +h2-handles+) +http2-error-invalid-id+ 0))
(defhle "libSceHttp2" "sceHttp2RedirectCacheFlush" :ret :i32 :args ((ctx :i32)) 0)
;; (ctx *stats): SceHttp2MemoryPoolStats {pool size, peak, used (u64), reserved s32}, zero for no context
(defhle "libSceHttp2" "sceHttp2GetMemoryPoolStats" :ret :i32 :args ((ctx :i32) (out :addr))
  (if (= out 0)
      +http2-error-null-pointer+
      (let ((s (h2-of ctx +h2-context+)))
        (guest-zero (wrap 32 out) 32)
        (if (= s +h2-handles+) +http2-error-invalid-id+ (progn (mem-write 64 out (aref *h2-pool* s) :le) 0)))))
;; (req **header *size): as sceHttp2GetAllResponseHeaders (http.lisp)
(defhle "libSceHttp2" "sceHttp2GetAllTrailingHeaders" :ret :i32 :args ((req :i32) (hdr :addr) (size :addr))
  (let ((s (h2-of req +h2-request+)))
    (cond ((= s +h2-handles+) +http2-error-invalid-id+)
          ((or (= hdr 0) (= size 0)) +http2-error-null-pointer+)
          (t (mem-write 64 hdr 0 :le) (mem-write 64 size 0 :le) (aref *h2-result* s)))))

;;; ---- async ---------------------------------------------------------------------------------------

(defun h2-async-event (opt)
  "the user event of SceHttp2AsyncOption OPT raised"
  (declare (type u64 opt))
  (unless (= opt 0)
    (let ((q (mem-read 64 opt :le)))
      (unless (= (eq-index q) +eq-max+) (equeue-trigger (mem-read 32 (+ opt 8) :le) +filter-user+ (mem-read 64 (+ opt 16) :le)))))
  nil)
;; (req postData size *asyncOption option)
(defhle "libSceHttp2" "sceHttp2SendRequestAsync" :ret :i32 :args ((req :i32) (data :addr) (size :usize) (aopt :addr) (opt :addr))
  (let ((s (h2-of req +h2-request+)))
    (cond ((and (= data 0) (/= size 0)) +http2-error-null-pointer+)
          ((= s +h2-handles+) +http2-error-invalid-id+)
          (t (say 1 "http2: request " (udec req) " sent: no network, TIMEOUT")
             (setf (aref *h2-result* s) +http2-error-timeout+ (aref *h2-aresult* s) +http2-error-timeout+ (aref *h2-aevent* s) 0)
             (h2-async-event aopt)
             0))))
;; (req data size *asyncOption option): the send's error, or 0 bytes
(defhle "libSceHttp2" "sceHttp2ReadDataAsync" :ret :i32 :args ((req :i32) (data :addr) (size :usize) (aopt :addr) (opt :addr))
  (let ((s (h2-of req +h2-request+)))
    (cond ((and (= data 0) (/= size 0)) +http2-error-null-pointer+)
          ((= s +h2-handles+) +http2-error-invalid-id+)
          (t (setf (aref *h2-aresult* s) (if (= (aref *h2-result* s) +http2-error-before-send+) 0 (aref *h2-result* s))
                   (aref *h2-aevent* s) 1)
             (h2-async-event aopt)
             0))))
;; (req *result *timeout option)
(defhle "libSceHttp2" "sceHttp2WaitAsync" :ret :i32 :args ((req :i32) (out :addr) (to :addr) (opt :addr))
  (let ((s (h2-of req +h2-request+)))
    (cond ((= out 0) +http2-error-null-pointer+)
          ((= s +h2-handles+) +http2-error-invalid-id+)
          (t (guest-zero (wrap 32 out) 24)
             (mem-write 32 out (aref *h2-aevent* s) :le) (mem-write 32 (+ out 4) req :le) (mem-write 32 (+ out 8) (aref *h2-aresult* s) :le)
             0))))

;;; ---- WebSockets --------------------------------------------------------------------------------------

(defun h2-ws-p (id) (declare (type u64 id)) (let ((s (h2-of id +h2-request+))) (and (< s +h2-handles+) (= (aref *h2-ws* s) 1))))
(defun ws-scheme (url)
  "0 for a ws or wss URL, else the error"
  (declare (type u64 url))
  (if (= (uri-split url) 2)
      +http-error-invalid-url+
      (let ((sc (aref *uri-start* +uri-scheme+)) (sl (aref *uri-len* +uri-scheme+)))
        (if (or (and (= sl 2) (bytes-equal-ci-lit sc "ws")) (and (= sl 3) (bytes-equal-ci-lit sc "wss"))) 0 +http2-unsupported-scheme+))))
;; (tmpl url textCb dataCb closeCb errorCb | recvBuffer recvSize userData option): the buffer zeroed
(defhle "libSceHttp2" "sceHttp2WebSocketCreateRequest" :ret :i32 :args ((tmpl :i32) (url :addr) (tcb :addr) (dcb :addr) (ccb :addr) (ecb :addr) (receive-buffer :addr) (receive-buffer-size :usize) (user-data :addr) (option :addr))
  (let ((buf (stack-arg 0)) (n (stack-arg 1)) (opt (stack-arg 3)))
    (if (or (= tcb 0) (= dcb 0) (= ccb 0) (= ecb 0) (= buf 0) (= n 0) (/= opt 0))
        +http2-error-invalid-value+
        (progn
          (guest-zero (wrap 32 buf) (wrap 32 n))
          (let ((s (h2-of tmpl +h2-template+)))
            (if (= s +h2-handles+)
                +http2-error-invalid-id+
                (let ((e (ws-scheme url)))
                  (if (/= e 0)
                      e
                      (let ((id (h2-made (h2-new +h2-request+ s) s)))
                        (when (< id #x80000000) (setf (aref *h2-ws* (- id 1)) 1))
                        id)))))))))
(defun ws-send (req opt)
  (declare (type u64 req opt))
  (cond ((/= opt 0) +http2-error-invalid-value+) ((h2-ws-p req) +http2-not-connected+) (t +http2-error-invalid-id+)))
;; (req *status reason flags *asyncOption option)
(defhle "libSceHttp2" "sceHttp2WebSocketCloseAsync" :ret :i32 :args ((req :i32) (status :addr) (reason :addr) (flags :u8) (aopt :addr) (opt :addr))
  (if (and (/= reason 0) (= status 0)) +http2-error-invalid-value+ (ws-send req opt)))
;; (req data size flags *asyncOption option)
(defhle "libSceHttp2" "sceHttp2WebSocketSendDataMessageAsync" :ret :i32 :args ((req :i32) (data :addr) (size :usize) (flags :u8) (aopt :addr) (opt :addr))
  (if (= data 0) +http2-error-invalid-value+ (ws-send req opt)))
;; (req text flags *asyncOption option)
(defhle "libSceHttp2" "sceHttp2WebSocketSendTextMessageAsync" :ret :i32 :args ((req :i32) (text :addr) (flags :u8) (aopt :addr) (opt :addr))
  (if (= text 0) +http2-error-invalid-value+ (ws-send req opt)))
;; (req usec): 1 s at least (0: no pings)
(defhle "libSceHttp2" "sceHttp2WebSocketSetPingInterval" :ret :i32 :args ((req :i32) (us :u32))
  (cond ((and (/= (wrap 32 us) 0) (< (wrap 32 us) 1000000)) +http2-error-invalid-value+) ((h2-ws-p req) 0) (t +http2-error-invalid-id+)))
(defhle "libSceHttp2" "sceHttp2WebSocketSetPingTimeout" :ret :i32 :args ((req :i32) (us :u32))
  (cond ((< (wrap 32 us) 1000000) +http2-error-invalid-value+) ((h2-ws-p req) 0) (t +http2-error-invalid-id+)))

;;; ---- cookie boxes ----------------------------------------------------------------------------------

(defun h2-code (e)
  "a libSceHttp code of the jar calls as libSceHttp2's"
  (declare (type u64 e))
  (cond ((= e 0) 0)
        ((= e +http-error-invalid-value+) +http2-error-invalid-value+)
        ((= e +http-out-of-size+) +http2-out-of-size+)
        ((= e +http-error-invalid-url+) #x817B3060)
        ((= e +http-parse-value+) +http2-rejected+)
        ((= e +http-not-found+) +http2-error-not-found+)
        ((= e +http-error-out-of-memory+) +http2-error-out-of-memory+)
        (t e)))
(defun box-jar (box)
  "the jar (8..15) of cookie box BOX, or 16"
  (declare (type u64 box))
  (let ((r 16))
    (when (< (h2-of box +h2-cookies+) +h2-handles+)
      (dotimes (i 8) (when (= (aref *h2-jar-box* i) box) (setq r (+ i 8)))))
    r))
(defmacro with-box ((box) &body body)
  `(let ((j (box-jar ,box))) (declare (type u64 j)) (if (= j 16) +http2-error-invalid-id+ (progn (setq *ck-h2* 1) (h2-code (progn ,@body))))))

;; (poolSize) -> a cookie box id; a pool under 64 KiB is refused
(defhle "libSceHttp2" "sceHttp2CreateCookieBox" :ret :i32 :args ((pool :usize))
  (let ((free 8))
    (declare (type u64 free))
    (dotimes (i 8) (when (and (= free 8) (= (aref *h2-jar-box* i) 0)) (setq free i)))
    (cond ((< pool #x10000) +http2-error-cookie-pool-small+)
          ((= free 8) +http2-error-out-of-memory+)
          (t (let ((id (h2-new +h2-cookies+ 0)) (j (+ free 8)))
               (when (< id #x80000000)
                 (setf (aref *h2-jar-box* free) id)
                 (jar-reset j)
                 (setf (aref *jar-max-total* j) #xFFFFFFFFFF))
               id)))))
(defhle "libSceHttp2" "sceHttp2DeleteCookieBox" :ret :i32 :args ((box :i32))
  (let ((s (h2-of box +h2-cookies+)) (j (box-jar box)))
    (if (= s +h2-handles+)
        +http2-error-invalid-id+
        (progn (when (< j 16) (jar-clear j) (setf (aref *h2-jar-box* (- j 8)) 0)) (h2-free s)))))
(defhle "libSceHttp2" "sceHttp2AddCookie" :ret :i32 :args ((box :i32) (url :addr) (cookie :addr) (len :usize)) (with-box (box) (jar-add j url cookie len)))
(defhle "libSceHttp2" "sceHttp2GetCookie" :ret :i32 :args ((box :i32) (url :addr) (out :addr) (req :addr) (prepared :usize)) (with-box (box) (jar-get j url out req prepared)))
(defhle "libSceHttp2" "sceHttp2GetCookieStats" :ret :i32 :args ((box :i32) (out :addr)) (if (= out 0) +http2-error-invalid-value+ (with-box (box) (jar-stats j out))))
(defhle "libSceHttp2" "sceHttp2CookieExport" :ret :i32 :args ((box :i32) (buf :addr) (size :usize) (req :addr)) (with-box (box) (jar-export j buf size req)))
(defhle "libSceHttp2" "sceHttp2CookieImport" :ret :i32 :args ((box :i32) (buf :addr) (size :usize)) (with-box (box) (jar-import j buf size)))
(defhle "libSceHttp2" "sceHttp2CookieFlush" :ret :i32 :args ((box :i32)) (let ((j (box-jar box))) (when (< j 16) (jar-clear j)) 0))
;; a limit set keeps the cookies
(defmacro defbox-limit (name arr)
  `(defhle "libSceHttp2" ,name (box v) (with-box (box) (setf (aref ,arr j) (wrap 32 v)) 0)))
(defbox-limit "sceHttp2SetCookieMaxNum" *jar-max-num*)
(defbox-limit "sceHttp2SetCookieMaxNumPerDomain" *jar-max-dom*)
(defbox-limit "sceHttp2SetCookieMaxSize" *jar-max-size*)

;;; ---- SSL version, proxy, server name and synchronous WebSocket calls ------------------------------

(defhle "libSceHttp2" "sceHttp2SetMinSslVersion" :ret :i32 :args ((id :i32) (ssl-version :u32))
  (let ((v (wrap 32 ssl-version)))
    (with-h2 (id)
      (if (or (< v 2) (> v 5)) +http2-error-invalid-value+ 0))))
(defhle "libSceHttp2" "sceHttp2SetProxyWithURL" :ret :i32 :args ((id :i32) (url :addr))
  (with-h2 (id) (if (= url 0) +http2-error-null-pointer+ 0)))
(defhle "libSceHttp2" "sceHttp2SetRequestServerName" :ret :i32 :args ((id :i32) (server-name :addr))
  (with-h2 (id) (if (= server-name 0) +http2-error-null-pointer+ 0)))
(defhle "libSceHttp2" "sceHttp2WebSocketClose" :ret :i32 :args ((req :i32) (status :addr) (reason :addr) (flags :u8) (opt :addr))
  (if (and (/= reason 0) (= status 0)) +http2-error-invalid-value+ (ws-send req opt)))
(defhle "libSceHttp2" "sceHttp2WebSocketSendDataMessage" :ret :i32 :args ((req :i32) (data :addr) (size :usize) (flags :u8) (opt :addr))
  (if (= data 0) +http2-error-invalid-value+ (ws-send req opt)))
(defhle "libSceHttp2" "sceHttp2WebSocketSendTextMessage" :ret :i32 :args ((req :i32) (text :addr) (flags :u8) (opt :addr))
  (if (= text 0) +http2-error-invalid-value+ (ws-send req opt)))
(defhle "libSceHttp2" "sceHttp2WebSocketSetCloseTimeout" :ret :i32 :args ((req :i32) (usec :u32))
  (cond ((< (wrap 32 usec) 1000000) +http2-error-invalid-value+)
        ((h2-ws-p req) 0)
        (t +http2-error-invalid-id+)))
;; unnamed internal libSceHttp2 export (offline no-op; *unverified*)

;;; ---- unimplemented exports (logged once via hle-todo-call) --------------------------------------
(defhle-todo "libSceHttp2"
  "#oyr1wD0vwLA" :ret :i32 :args ())
