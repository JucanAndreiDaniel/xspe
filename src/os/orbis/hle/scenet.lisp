;;;; scenet.lisp - libSceNet's sockets, resolver, pools and epoll; libSceNetCtl's state, offline.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; libSceNet's sockets are libkernel's (net.lisp): the same descriptors
;;;; and calls, the numbers FreeBSD's. Its errors are its own: an errno e
;;;; is answered as #x80410100 + e (SCE_NET_ERROR_EPERM #x80410101 and so
;;;; on) and kept in the thread's net errno, whose address
;;;; sceNetErrnoLoc gives (thread.lisp's +thr-net-errno+). The resolver's
;;;; errors are the same base and its own numbers (ENOSPACE #xDE, ENOHOST
;;;; #xE6). [ANYPS5] core/libs/prx/libSceNet/Export.cpp and [KYTYPS5]
;;;; src/libs/network.cpp give the codes, the arguments and the checks.
;;;;
;;;; There is no DNS here: a host name does not resolve (RESOLVER_ENOHOST);
;;;; a numeric IPv4 address is its own answer. The state has no IPv6:
;;;; an AF_INET6 socket is EAFNOSUPPORT (inet_pton reads IPv6 text all the
;;;; same). A resolver's work is done when it starts, so an asynchronous
;;;; start (flag 1) is complete at once: its answer is ResolverGetError's,
;;;; and an epoll that holds the resolver reports it ready to read once.
;;;; Pools hold nothing: the sockets' memory is the state's.
;;;;
;;;; libSceNetCtl answers as a console whose cable is out: the device is
;;;; wired, its link down; what needs an address is NOT_CONNECTED.

(in-package :os.orbis)

(defconstant +snet-error-base+ #x80410100)
(defconstant +snet-ebadf+ 9)
(defconstant +snet-enomem+ 12)
(defconstant +snet-efault+ 14)
(defconstant +snet-eexist+ 17)
(defconstant +snet-einval+ 22)
(defconstant +snet-enfile+ 23)
(defconstant +snet-enoent+ 2)
(defconstant +snet-eafnosupport+ 47)
(defconstant +snet-resolver-enospace+ #xDE)
(defconstant +snet-resolver-enohost+ #xE6)

(defun snet-fail (e)
  "libSceNet's error of errno E: it kept as the thread's net errno"
  (declare (type u64 e))
  (mem-write 32 (net-errno-ea) e :le)
  (+ +snet-error-base+ e))

(defun snet-ret (r)
  "a kernel call's result R as libSceNet's: a SCE_KERNEL_ERROR_ becomes the same errno's net error"
  (declare (type u64 r))
  (if (and (>= r #x80020000) (< r #x80030000)) (snet-fail (- r #x80020000)) r))

(defhle "libSceNet" "sceNetErrnoLoc" :ret :addr :args () (net-errno-ea))
(defhle "libSceNet" "sceNetGetErrno" :ret :i32 :args () (mem-read 32 (net-errno-ea) :le))

;; sceNetHtons (its name not in the NID lists: the 16-bit byte swap it is, [KYTYPS5] src/libs/libNet.cpp)
(defhle "libSceNet" "#iWQWrwiSt8A" :ret :u16 :args ((x :u16)) (bswap 16 (wrap 16 x)))
;; sceNetNtohs (the same: its name not in the NID lists either, [KYTYPS5] src/libs/libNet.cpp)
(defhle "libSceNet" "#Rbvt+5Y2iEw" :ret :u16 :args ((x :u16)) (bswap 16 (wrap 16 x)))

;;; ---- sockets ------------------------------------------------------------------------------------
;;; (name family type protocol): TYPE SOCK_DGRAM_P2P 6 and SOCK_STREAM_P2P 10 are UDP and TCP sockets here

(defhle "libSceNet" "sceNetSocket" :ret :i32 :args ((name :addr) (family :i32) (type :i32) (protocol :i32))
  (if (= family 28)
      (snet-fail +snet-eafnosupport+)
      (snet-ret (sock-open family (case type (6 2) (10 1) (t type)) protocol))))
(defhle "libSceNet" "sceNetSocketClose" :ret :i32 :args ((fd :i32))
  (if (= (sock-of fd) +net-sockets+) (snet-ret (sock-bad fd)) (snet-ret (fd-close fd))))
(defhle "libSceNet" "sceNetBind" :ret :i32 :args ((fd :i32) (at :addr) (len :u32)) (snet-ret (sock-bind fd at len)))
(defhle "libSceNet" "sceNetListen" :ret :i32 :args ((fd :i32) (backlog :i32)) (snet-ret (sock-listen fd backlog)))
(defhle "libSceNet" "sceNetAccept" :ret :i32 :args ((fd :i32) (at :addr) (len-at :addr)) (snet-ret (sock-accept fd at len-at)))
(defhle "libSceNet" "sceNetConnect" :ret :i32 :args ((fd :i32) (at :addr) (len :u32)) (snet-ret (sock-connect fd at len)))
(defhle "libSceNet" "sceNetGetsockname" :ret :i32 :args ((fd :i32) (at :addr) (len-at :addr)) (snet-ret (sock-name fd at len-at)))
(defhle "libSceNet" "sceNetSend" :ret :i64 :args ((fd :i32) (data :addr) (size :usize) (flags :i32)) (snet-ret (sock-send fd data size flags)))
(defhle "libSceNet" "sceNetSendto" :ret :i64 :args ((fd :i32) (data :addr) (size :usize) (flags :i32) (at :addr) (len :u32))
  (snet-ret (sock-sendto fd data size flags at len)))
(defhle "libSceNet" "sceNetRecv" :ret :i64 :args ((fd :i32) (data :addr) (size :usize) (flags :i32)) (snet-ret (sock-recv fd data size flags)))
(defhle "libSceNet" "sceNetRecvfrom" :ret :i64 :args ((fd :i32) (data :addr) (size :usize) (flags :i32) (at :addr) (len-at :addr))
  (snet-ret (sock-recvfrom fd data size flags at len-at)))
(defhle "libSceNet" "sceNetRecvmsg" :ret :i64 :args ((fd :i32) (msg :addr) (flags :i32))
  (snet-ret (sock-recvmsg fd msg flags)))
(defhle "libSceNet" "sceNetSetsockopt" :ret :i32 :args ((fd :i32) (level :i32) (name :i32) (val :addr) (len :u32)) (snet-ret (sock-setopt fd level name val len)))
(defhle "libSceNet" "sceNetGetsockopt" :ret :i32 :args ((fd :i32) (level :i32) (name :i32) (val :addr) (lenp :addr)) (snet-ret (sock-getopt fd level name val lenp)))

;; (s flags): a call that waits on socket S stops: both ways are shut ([ANYPS5]: EBADF for no socket; a
;; socket that is not connected is still aborted)
(defhle "libSceNet" "sceNetSocketAbort" :ret :i32 :args ((fd :i32) (flags :i32))
  (let ((s (sock-of fd)))
    (if (= s +net-sockets+)
        (snet-fail +snet-ebadf+)
        (progn (net-shutdown s 2) (onet-woken) 0))))

;;; (s info n flags): struct SceNetSockInfo (160 bytes) of socket S, or with S negative of each IPv4
;;; socket, N at most -> the records written; with INFO NULL and S negative, the sockets' count. FLAGS
;;; past TIME_WAIT (#x40) EINVAL. A record: name[32], pid #x20, s #x24, socket_type #x28 (i8), priority
;;; #x2A (#x10), recv_queue_length #x2C, local_adr #x34 and remote_adr #x38 (network order), local_port
;;; #x3C, remote_port #x3E, flags #x48 (SELF 1, NONBLOCK #x200000), recv_buffer_size #x64,
;;; send_buffer_size #x68 ([ANYPS5] core/libs/prx/libSceNet/Export.cpp: the layout and the checks).

(defun sockinfo-put (fd rec)
  "the record of descriptor FD's IPv4 socket at REC -> 0, or the net errno (EBADF, EAFNOSUPPORT)"
  (declare (type u64 fd rec))
  (let ((s (sock-of fd)))
    (cond ((= s +net-sockets+) +snet-ebadf+)
          ((/= (net-domain s) 2) +snet-eafnosupport+)
          (t (let* ((top *stage-top*) (opt (stage-alloc 8)))
               (guest-zero (wrap 32 rec) 160)
               (mem-write 32 (+ rec #x24) fd :le)
               (mem-write 8 (+ rec #x28) (net-type s))
               (mem-write 8 (+ rec #x2A) #x10)
               (let ((q (net-pending s))) (unless (= q +net-fail+) (mem-write 32 (+ rec #x2C) q :le)))
               (unless (= (net-name s) +net-fail+)
                 (mem-write 32 (+ rec #x34) (net-v4) :be) (mem-write 16 (+ rec #x3C) *net-port* :be))
               (unless (= (net-peer-name s) +net-fail+)
                 (mem-write 32 (+ rec #x38) (net-v4) :be) (mem-write 16 (+ rec #x3E) *net-port* :be))
               (mem-write 32 (+ rec #x48) (if (= (net-nonblock s) 0) 1 #x200001) :le)
               (mem-write 32 (+ opt 4) 4 :le)
               (when (= (sock-getopt fd #xFFFF #x1002 opt (+ opt 4)) 0) (mem-write 32 (+ rec #x64) (mem-read 32 opt :le) :le))
               (mem-write 32 (+ opt 4) 4 :le)
               (when (= (sock-getopt fd #xFFFF #x1001 opt (+ opt 4)) 0) (mem-write 32 (+ rec #x68) (mem-read 32 opt :le) :le))
               (setq *stage-top* top)
               0)))))

(defhle "libSceNet" "sceNetGetSockInfo" :ret :i32 :args ((fd :i32) (info :addr) (n :i32) (flags :i32))
  (let ((one (not (logbitp 31 fd))) (cnt (if (logbitp 31 n) 0 (wrap 32 n))))
    (declare (type u64 cnt))
    (cond ((/= (logand (wrap 32 flags) (lognot #x40)) 0) (snet-fail +snet-einval+))
          ((and one (or (= info 0) (logbitp 31 n))) (snet-fail +snet-einval+))
          (one (let* ((top *stage-top*) (tmp (stage-alloc 160))
                      (e (sockinfo-put (wrap 32 fd) (if (= cnt 0) tmp info))))
                 (declare (type u64 e))
                 (setq *stage-top* top)
                 (cond ((/= e 0) (snet-fail e)) ((= cnt 0) 0) (t 1))))
          ((and (/= info 0) (< cnt 1)) (snet-fail +snet-einval+))
          (t (let ((w 0) (top *stage-top*) (tmp (stage-alloc 160)))
               (declare (type u64 w))
               (dotimes (i +max-fds+)
                 (when (and (or (= info 0) (< w cnt)) (= (sockinfo-put i (if (= info 0) tmp (+ info (* 160 w)))) 0))
                   (setq w (+ w 1))))
               (setq *stage-top* top)
               w)))))

;; (af src dst): inet_pton's (net.lisp) with libSceNet's error
(defhle "libSceNet" "sceNetInetPton" :ret :i32 :args ((af :i32) (src :addr) (dst :addr))
  (case (wrap 32 af)
    (2 (inet4-parse src dst))
    (28 (inet6-parse src dst))
    (t (snet-fail +snet-eafnosupport+))))

;;; (af src dst size) -> DST, the address at SRC as text; NULL and the net errno on a failure: SRC or
;;; DST NULL EINVAL, another AF EAFNOSUPPORT, SIZE too small for the text and its NUL ENOSPC ([ANYPS5]
;;; core/libs/prx/libSceNet/Export.cpp: the checks; the text is inet_ntop's, BSD's: an IPv6 address's
;;; longest run of two or more zero groups, the first of equal runs, is "::"; groups in lower-case hex
;;; without leading zeros; an IPv4-mapped (::ffff:a.b.c.d) or -compatible (::a.b.c.d) one ends dotted).

(defconstant +snet-enospc+ 28)

(defun ntop-dec (ea v)
  "the decimal digits of byte V at EA -> their count"
  (declare (type u64 ea v))
  (cond ((>= v 100) (mem-write 8 ea (+ 48 (floor v 100))) (mem-write 8 (+ ea 1) (+ 48 (mod (floor v 10) 10)))
                    (mem-write 8 (+ ea 2) (+ 48 (mod v 10))) 3)
        ((>= v 10) (mem-write 8 ea (+ 48 (floor v 10))) (mem-write 8 (+ ea 1) (+ 48 (mod v 10))) 2)
        (t (mem-write 8 ea (+ 48 v)) 1)))

(defun ntop-v4 (ea src)
  "the dotted text of the 4 bytes at SRC at EA -> its length"
  (declare (type u64 ea src))
  (let ((n 0))
    (declare (type u64 n))
    (dotimes (i 4)
      (when (> i 0) (mem-write 8 (+ ea n) 46) (setq n (+ n 1)))
      (setq n (+ n (ntop-dec (+ ea n) (mem-read 8 (+ src i))))))
    n))

(defun ntop-hex (ea v)
  "16-bit V in lower-case hex, no leading zeros, at EA -> the digits' count"
  (declare (type u64 ea v))
  (let ((n 0) (on 0))
    (declare (type u64 n on))
    (dotimes (k 4)
      (let ((d (logand (ash v (- (* 4 (- 3 k)))) 15)))
        (when (or (/= d 0) (= k 3) (= on 1))
          (setq on 1)
          (mem-write 8 (+ ea n) (if (< d 10) (+ 48 d) (+ 87 d)))
          (setq n (+ n 1)))))
    n))

(defun ntop-v6 (ea src)
  "the text of the 16-byte IPv6 address at SRC at EA -> its length"
  (declare (type u64 ea src))
  (let ((best -1) (blen 0) (cur -1) (clen 0) (n 0))
    (declare (type (signed-byte 64) best cur) (type u64 blen clen n))
    (dotimes (i 8)
      (if (= (mem-read 16 (+ src (* 2 i)) :be) 0)
          (progn (when (< cur 0) (setq cur i clen 0)) (setq clen (+ clen 1))
                 (when (and (>= clen 2) (> clen blen)) (setq best cur blen clen)))
          (setq cur -1 clen 0)))
    (let ((dotted (and (= best 0) (or (= blen 6) (and (= blen 7) (/= (mem-read 16 (+ src 14) :be) 1))
                                      (and (= blen 5) (= (mem-read 16 (+ src 10) :be) #xFFFF))))))
      (dotimes (i 8)
        (cond ((and (>= best 0) (>= i best) (< i (+ best blen)))
               (when (= i best) (mem-write 8 (+ ea n) 58) (setq n (+ n 1))))
              ((and dotted (= i 6))
               (mem-write 8 (+ ea n) 58)
               (setq n (+ n 1 (ntop-v4 (+ ea n 1) (+ src 12)))))
              ((and dotted (= i 7)) nil)
              (t (when (> i 0) (mem-write 8 (+ ea n) 58) (setq n (+ n 1)))
                 (setq n (+ n (ntop-hex (+ ea n) (mem-read 16 (+ src (* 2 i)) :be)))))))
      ;; a run that reaches the end needs its second colon
      (when (and (>= best 0) (= (+ best blen) 8)) (mem-write 8 (+ ea n) 58) (setq n (+ n 1)))
      n)))

(defhle "libSceNet" "sceNetInetNtop" :ret :addr :args ((af :i32) (src :addr) (dst :addr) (size :u32))
  (let ((a (wrap 32 af)))
    (declare (type u64 a))
    (cond ((or (= src 0) (= dst 0)) (snet-fail +snet-einval+) 0)
          ((and (/= a 2) (/= a 28)) (snet-fail +snet-eafnosupport+) 0)
          (t (let* ((top *stage-top*) (buf (stage-alloc 64))
                    (n (if (= a 2) (ntop-v4 buf src) (ntop-v6 buf src))))
               (declare (type u64 n))
               (mem-write 8 (+ buf n) 0)
               (let ((r (if (> (+ n 1) (wrap 32 size))
                            (progn (snet-fail +snet-enospc+) 0)
                            (progn (guest-move (wrap 32 dst) (wrap 32 buf) (+ n 1)) dst))))
                 (setq *stage-top* top)
                 r))))))

;;; ---- memory pools -----------------------------------------------------------------------------
;;; (name size flags) -> an id from 1; a size not above 0 EINVAL; 32 at most (ENFILE)

(defconstant +snet-pools+ 32)
(declaim (type (simple-array u64 (32)) *snet-pool-size*))
(defparameter *snet-pool-size* (make-array 32 :element-type 'u64 :initial-element 0))

(defhle "libSceNet" "sceNetPoolCreate" :ret :i32 :args ((name :addr) (size :i32) (flags :i32))
  (let ((free +snet-pools+))
    (declare (type u64 free))
    (dotimes (i +snet-pools+) (when (and (= free +snet-pools+) (= (aref *snet-pool-size* i) 0)) (setq free i)))
    (cond ((or (= (wrap 32 size) 0) (logbitp 31 size)) (snet-fail +snet-einval+))
          ((= free +snet-pools+) (snet-fail +snet-enfile+))
          (t (setf (aref *snet-pool-size* free) (wrap 32 size)) (+ free 1)))))
(defhle "libSceNet" "sceNetPoolDestroy" :ret :i32 :args ((id :i32))
  (if (or (< id 1) (> id +snet-pools+) (= (aref *snet-pool-size* (- id 1)) 0))
      (snet-fail +snet-ebadf+)
      (progn (setf (aref *snet-pool-size* (- id 1)) 0) 0)))

;;; ---- the resolver -----------------------------------------------------------------------------
;;; A resolver's id is +snet-resolver-id+ + its slot (above every descriptor: an epoll tells them apart).
;;; (name memid flags): NAME NULL or FLAGS not 0 EINVAL; 16 at most (RESOLVER_ENOSPACE).
;;; (rid hostname *addr timeout retry flags): TIMEOUT in microseconds, 0 or at least 1 s; RETRY not
;;; negative; FLAGS only #x1 (asynchronous) and #x10000; else EINVAL.

(defconstant +snet-resolvers+ 16)
(defconstant +snet-resolver-id+ 1024)
(declaim (type (simple-array u64 (16)) *snet-res-used* *snet-res-error* *snet-res-ready*))
(defparameter *snet-res-used* (make-array 16 :element-type 'u64 :initial-element 0))
(defparameter *snet-res-error* (make-array 16 :element-type 'u64 :initial-element 0))
(defparameter *snet-res-ready* (make-array 16 :element-type 'u64 :initial-element 0))   ; an epoll may report it

(defun snet-resolver (rid)
  "resolver RID's slot, or +snet-resolvers+ when there is none"
  (declare (type u64 rid))
  (if (and (>= rid +snet-resolver-id+) (< rid (+ +snet-resolver-id+ +snet-resolvers+))
           (= (aref *snet-res-used* (- rid +snet-resolver-id+)) 1))
      (- rid +snet-resolver-id+)
      +snet-resolvers+))

(defhle "libSceNet" "sceNetResolverCreate" :ret :i32 :args ((name :addr) (memid :i32) (flags :i32))
  (let ((free +snet-resolvers+))
    (declare (type u64 free))
    (dotimes (i +snet-resolvers+) (when (and (= free +snet-resolvers+) (= (aref *snet-res-used* i) 0)) (setq free i)))
    (cond ((or (= name 0) (/= (wrap 32 flags) 0)) (snet-fail +snet-einval+))
          ((= free +snet-resolvers+) (snet-fail +snet-resolver-enospace+))
          (t (setf (aref *snet-res-used* free) 1 (aref *snet-res-error* free) 0 (aref *snet-res-ready* free) 0)
             (+ +snet-resolver-id+ free)))))
(defhle "libSceNet" "sceNetResolverDestroy" :ret :i32 :args ((rid :i32))
  (let ((r (snet-resolver rid)))
    (if (= r +snet-resolvers+)
        (snet-fail +snet-ebadf+)
        (progn (setf (aref *snet-res-used* r) 0) 0))))
(defhle "libSceNet" "sceNetResolverGetError" :ret :i32 :args ((rid :i32) (status :addr))
  (let ((r (snet-resolver rid)))
    (cond ((= status 0) (snet-fail +snet-einval+))
          ((= r +snet-resolvers+) (snet-fail +snet-ebadf+))
          (t (mem-write 32 status (aref *snet-res-error* r) :le) 0))))
(defhle "libSceNet" "sceNetResolverStartNtoa" :ret :i32 :args ((rid :i32) (hostname :addr) (addr :addr) (timeout :i32) (retry :i32) (flags :i32))
  (let ((r (snet-resolver rid)) (to (wrap 32 timeout)))
    (declare (type u64 r to))
    (cond ((or (logbitp 31 to) (and (/= to 0) (< to 1000000)) (logbitp 31 retry)
               (/= (logand (wrap 32 flags) #xFFFEFFFE) 0) (= hostname 0) (= addr 0))
           (snet-fail +snet-einval+))
          ((= r +snet-resolvers+) (snet-fail +snet-ebadf+))
          (t (let* ((top *stage-top*) (buf (stage-alloc 4))
                    (e (if (= (inet4-parse hostname buf) 1)
                           (progn (mem-write 32 addr (mem-read 32 buf) :be) 0)
                           (+ +snet-error-base+ +snet-resolver-enohost+))))
               (declare (type u64 e))
               (setq *stage-top* top)
               (if (= e 0)
                   (say 1 "net: resolve " (text (wrap 32 hostname) (cstr-len (wrap 32 hostname) 255)) ": an address")
                   (say 1 "net: resolve " (text (wrap 32 hostname) (cstr-len (wrap 32 hostname) 255))
                        ": no host, there is no DNS"))
               (setf (aref *snet-res-error* r) e (aref *snet-res-ready* r) 1)
               (cond ((logbitp 0 flags) 0)
                     ((= e 0) 0)
                     (t (snet-fail +snet-resolver-enohost+))))))))
;; (rid *addr hostname len timeout retry flags): the name of IPv4 address *ADDR; with no DNS there is none
;; (RESOLVER_ENOHOST), as for a name. ADDR or HOSTNAME NULL, LEN not above 0 EINVAL ([ANYPS5]).
(defhle "libSceNet" "sceNetResolverStartAton" :ret :i32 :args ((rid :i32) (addr :addr) (hostname :addr) (len :i32) (timeout :i32) (retry :i32) (flags-arg :i32))
  (let ((r (snet-resolver rid)) (flags (stack-arg 0)))
    (declare (type u64 r flags))
    (cond ((or (= addr 0) (= hostname 0) (= (wrap 32 len) 0) (logbitp 31 len)) (snet-fail +snet-einval+))
          ((= r +snet-resolvers+) (snet-fail +snet-ebadf+))
          (t (say 1 "net: the name of an address: none, there is no DNS")
             (setf (aref *snet-res-error* r) (+ +snet-error-base+ +snet-resolver-enohost+) (aref *snet-res-ready* r) 1)
             (if (logbitp 0 flags) 0 (snet-fail +snet-resolver-enohost+))))))

;;; ---- epoll -------------------------------------------------------------------------------------
;;; struct SceNetEpollEvent {events u32, reserved u32, ident u64, data u64}: 24 bytes. Events IN 1, OUT
;;; 2, ERR 8, HUP #x10. (name flags) -> an id from 1: NAME NULL or FLAGS not 0 EINVAL, 16 at most ENFILE.
;;; (eid op id *event): op ADD 1, MOD 2, DEL 3; ID a socket or a resolver; ADD of one held EEXIST, MOD
;;; or DEL of one not held ENOENT; 32 held at most (ENOMEM). (eid *events maxevents timeout): TIMEOUT
;;; microseconds, -1 for ever, 0 a look; ERR and HUP are reported whether asked for or not, as epoll's are.

(defconstant +snet-epolls+ 16)
(defconstant +snet-epoll-held+ 32)
(declaim (type (simple-array u64 (16)) *snet-ep-used* *snet-ep-abort*)
         (type (simple-array u64 (512)) *snet-ep-id* *snet-ep-events* *snet-ep-data*))
(defparameter *snet-ep-used* (make-array 16 :element-type 'u64 :initial-element 0))
(defparameter *snet-ep-abort* (make-array 16 :element-type 'u64 :initial-element 0))  ; sceNetEpollAbort's, for the next wait
(defparameter *snet-ep-id* (make-array 512 :element-type 'u64 :initial-element 0))     ; id + 1, 0 free
(defparameter *snet-ep-events* (make-array 512 :element-type 'u64 :initial-element 0))
(defparameter *snet-ep-data* (make-array 512 :element-type 'u64 :initial-element 0))

(defun snet-epoll (eid)
  "epoll EID's slot, or +snet-epolls+"
  (declare (type u64 eid))
  (if (and (>= eid 1) (<= eid +snet-epolls+) (= (aref *snet-ep-used* (- eid 1)) 1)) (- eid 1) +snet-epolls+))

(defun snet-ep-find (e v)
  "the first entry of epoll slot E whose id field (the id + 1, 0 when free) is V, or +snet-epoll-held+"
  (declare (type u64 e v))
  (let ((r +snet-epoll-held+))
    (declare (type u64 r))
    (dotimes (i +snet-epoll-held+ r)
      (when (and (= r +snet-epoll-held+) (= (aref *snet-ep-id* (+ (* e +snet-epoll-held+) i)) v))
        (setq r i)))))

(defhle "libSceNet" "sceNetEpollCreate" :ret :i32 :args ((name :addr) (flags :i32))
  (let ((free +snet-epolls+))
    (declare (type u64 free))
    (dotimes (i +snet-epolls+) (when (and (= free +snet-epolls+) (= (aref *snet-ep-used* i) 0)) (setq free i)))
    (cond ((or (= name 0) (/= (wrap 32 flags) 0)) (snet-fail +snet-einval+))
          ((= free +snet-epolls+) (snet-fail +snet-enfile+))
          (t (setf (aref *snet-ep-used* free) 1 (aref *snet-ep-abort* free) 0)
             (dotimes (i +snet-epoll-held+) (setf (aref *snet-ep-id* (+ (* free +snet-epoll-held+) i)) 0))
             (+ free 1)))))
(defhle "libSceNet" "sceNetEpollDestroy" :ret :i32 :args ((eid :i32))
  (let ((e (snet-epoll eid)))
    (if (= e +snet-epolls+) (snet-fail +snet-ebadf+) (progn (setf (aref *snet-ep-used* e) 0) 0))))

(defhle "libSceNet" "sceNetEpollControl" :ret :i32 :args ((eid :i32) (op :i32) (id :i32) (event :addr))
  (let* ((e (snet-epoll eid)) (o (wrap 32 op)) (i (wrap 32 id)) (at (if (= e +snet-epolls+) 0 (snet-ep-find e (+ i 1)))))
    (declare (type u64 e o i at))
    (cond ((or (< o 1) (> o 3)) (snet-fail +snet-einval+))
          ((and (/= o 3) (or (= event 0) (= (mem-read 32 event :le) 0))) (snet-fail +snet-einval+))
          ((= e +snet-epolls+) (snet-fail +snet-ebadf+))
          ((and (= (sock-of i) +net-sockets+) (= (snet-resolver i) +snet-resolvers+)) (snet-fail +snet-ebadf+))
          ((= o 3)
           (if (= at +snet-epoll-held+)
               (snet-fail +snet-enoent+)
               (progn (setf (aref *snet-ep-id* (+ (* e +snet-epoll-held+) at)) 0) 0)))
          ((and (= o 1) (< at +snet-epoll-held+)) (snet-fail +snet-eexist+))
          ((and (= o 2) (= at +snet-epoll-held+)) (snet-fail +snet-enoent+))
          (t (let ((k (if (= o 2) at (snet-ep-find e 0))))                        ; ADD: a free entry
               (declare (type u64 k))
               (if (= k +snet-epoll-held+)
                   (snet-fail +snet-enomem+)
                   (let ((x (+ (* e +snet-epoll-held+) k)))
                     (setf (aref *snet-ep-id* x) (+ i 1)
                           (aref *snet-ep-events* x) (mem-read 32 event :le)
                           (aref *snet-ep-data* x) (mem-read 64 (+ event 16) :le))
                     0)))))))

(defun snet-ep-ready (x)
  "the events entry X has now"
  (declare (type u64 x))
  (let* ((id (- (aref *snet-ep-id* x) 1)) (want (logior (aref *snet-ep-events* x) #x18)) (s (sock-of id)))
    (declare (type u64 id want s))
    (if (< s +net-sockets+)
        (let ((ev (net-events s)))
          (declare (type u32 ev))
          (logand want (logior (if (/= (logand ev +net-pollin+) 0) 1 0) (if (/= (logand ev +net-pollout+) 0) 2 0)
                               (if (/= (logand ev +net-pollerr+) 0) 8 0) (if (/= (logand ev +net-pollhup+) 0) #x10 0))))
        (let ((r (snet-resolver id)))
          (declare (type u64 r))
          (if (and (< r +snet-resolvers+) (= (aref *snet-res-ready* r) 1)) (logand want 1) 0)))))

(defhle "libSceNet" "sceNetEpollWait" :ret :i32 :args ((eid :i32) (events :addr) (maxevents :i32) (timeout :i32))
  (let ((e (snet-epoll eid)) (n 0) (max (wrap 32 maxevents)) (to (wrap 32 timeout)))
    (declare (type u64 e n max to))
    (cond
      ((or (= events 0) (= max 0) (logbitp 31 max)) (snet-fail +snet-einval+))
      ((= e +snet-epolls+) (snet-fail +snet-ebadf+))
      ;; an abort ends the wait it finds, or the next one: ECONNABORTED ([ANYPS5])
      ((= (aref *snet-ep-abort* e) 1) (setf (aref *snet-ep-abort* e) 0) (onet-woken) (snet-fail 53))
      (t
        (dotimes (k +snet-epoll-held+)
          (let ((x (+ (* e +snet-epoll-held+) k)))
            (declare (type u64 x))
            (when (and (< n max) (/= (aref *snet-ep-id* x) 0))
              (let ((ev (snet-ep-ready x)) (at (+ events (* 24 n))))
                (declare (type u64 ev at))
                (unless (= ev 0)
                  (mem-write 32 at ev :le)
                  (mem-write 32 (+ at 4) 0 :le)
                  (mem-write 64 (+ at 8) (- (aref *snet-ep-id* x) 1) :le)
                  (mem-write 64 (+ at 16) (aref *snet-ep-data* x) :le)
                  (let ((r (snet-resolver (- (aref *snet-ep-id* x) 1))))
                    (declare (type u64 r))
                    (when (< r +snet-resolvers+) (setf (aref *snet-res-ready* r) 0)))
                  (setq n (+ n 1)))))))
        (cond ((or (> n 0) (= to 0) (= (thread-timed-out-p) 1)) (onet-woken) n)
              ((= (thread-block +wait-net+ 0 (if (logbitp 31 to) 0 to)) 1) 0)
              (t n))))))

;;; ---- libSceNetCtl ---------------------------------------------------------------------------------
;;; (code info): union SceNetCtlInfo, 256 bytes. CODE 1..21: 1 the device (wired, 0), 2 the Ethernet
;;; address (a locally administered one, 02:00:00:00:00:01), 3 the MTU (1500), 4 the link (0, down);
;;; the others need a connection: NOT_CONNECTED. INFO NULL INVALID_ADDR, another code INVALID_CODE.
;;; [KYTYPS5] src/libs/network.cpp (the codes, the union, the errors)

(defconstant +netctl-error-invalid-code+ #x80412106)
(defconstant +netctl-error-invalid-addr+ #x80412107)
(defconstant +netctl-error-not-connected+ #x80412108)

(defun netctl-info (code info)
  (declare (type u64 code info))
  (let ((c (wrap 32 code)))
    (declare (type u64 c))
    (cond ((= info 0) +netctl-error-invalid-addr+)
          ((or (< c 1) (> c 21)) +netctl-error-invalid-code+)
          ((> c 4) +netctl-error-not-connected+)
          (t (guest-zero (wrap 32 info) 256)
             (case c
               (2 (mem-write 8 info 2) (mem-write 8 (+ info 5) 1))
               (3 (mem-write 32 info 1500 :le)))
             0))))

;; the callbacks and the calls that need an Init check it (netctl.lisp); Term returns nothing
;; ([KYTYPS5], [ANYPS5]: void sceNetCtlTerm)
(defhle "libSceNetCtl" "sceNetCtlGetInfo" :ret :i32 :args ((code :i32) (info :addr)) (netctl-info code info))
(defparameter *netctl-inited* 0)
(declaim (type u64 *netctl-inited*))
(defhle "libSceNetCtl" "sceNetCtlInit" :ret :i32 :args () (setq *netctl-inited* 1) 0)
(defhle "libSceNetCtl" "sceNetCtlTerm" :ret :void :args () (setq *netctl-inited* 0) 0)

;; (*info): SceNetCtlNatInfo {u32 size (16), int stun_status, int nat_type, in_addr mapped_addr}. INFO
;; NULL INVALID_ADDR, a size not 16 INVALID_SIZE; the NAT type needs a connection (STUN): NOT_CONNECTED
;; ([ANYPS5] core/libs/prx/libSceNetCtl/Export.cpp)
(defconstant +netctl-error-invalid-size+ #x80412111)
(defun netctl-nat-info (info)
  (declare (type u64 info))
  (cond ((= info 0) +netctl-error-invalid-addr+)
        ((/= (mem-read 32 info :le) 16) +netctl-error-invalid-size+)
        (t +netctl-error-not-connected+)))
(defhle "libSceNetCtl" "sceNetCtlGetNatInfo" :ret :i32 :args ((info :addr)) (netctl-nat-info info))
