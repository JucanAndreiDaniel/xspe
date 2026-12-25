;;;; wsock32.lisp - wsock32.dll, a virtual DLL: its exports, the stubs made from Wine's spec (tools/winspec).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Patched by tools/winspec (XSPE_REGEN, cmake/win32.cmake): the header and the stubs after the line
;;;; STUBS are made again from Wine 957ac7cfa dlls/wsock32/wsock32.spec ([WINESRC]: names, ordinals, argument
;;;; kinds, forwards; facts only), the forms between them are kept. Filling a function: its form moved
;;;; above STUBS with its :ret and :args from the documentation and a body (src/os/win32/README.md).

(in-package :os.win32)

(defwin32-dll "wsock32.dll" :path "C:\\Windows\\System32\\wsock32.dll")

;;; ---- Winsock 1.1 option translation wrappers (wired to ws2_32.lisp) -----------------------------
;;; Facts from [WINESRC] dlls/wsock32/socket.c (WS1 -> WS2 IPPROTO_IP option remapping).

(defun ws1-map-ip-opt (level optname)
  (declare (type u32 level optname))
  (if (/= level 0)
      optname
      (cond ((= optname 2) 9)    ; IP_MULTICAST_IF
            ((= optname 3) 10)   ; IP_MULTICAST_TTL
            ((= optname 4) 11)   ; IP_MULTICAST_LOOP
            ((= optname 5) 12)   ; IP_ADD_MEMBERSHIP
            ((= optname 6) 13)   ; IP_DROP_MEMBERSHIP
            ((= optname 7) 4)    ; IP_TTL
            ((= optname 8) 3)    ; IP_TOS
            ((= optname 9) 14)   ; IP_DONTFRAGMENT
            (t optname))))

(defwin32-stdcall "getsockopt" :ordinal 7 :ret :i32 :args ((s :u64) (level :i32) (optname :i32) (optval :addr) (optlen :addr)) :win-ret win-int :win-args (win-socket win-int win-int win-char* win-int*)
  (let ((lvl (wrap 32 level)))
    (declare (type u32 lvl))
    (ws-getsockopt s lvl (ws1-map-ip-opt lvl (wrap 32 optname)) optval optlen)))

(defwin32-stdcall "setsockopt" :ordinal 21 :ret :i32 :args ((s :u64) (level :i32) (optname :i32) (optval :addr) (optlen :i32)) :win-ret win-int :win-args (win-socket win-int win-int win-char* win-int)
  (let ((lvl (wrap 32 level)))
    (declare (type u32 lvl))
    (ws-setsockopt s lvl (ws1-map-ip-opt lvl (wrap 32 optname)) optval (wrap 32 optlen))))

;;; STUBS (tools/winspec): 66. A stub says its name at its first call and returns 0.
(defwin32-stdcall "accept" :ordinal 1 :ret :u64 :args ((s :u64) (addr :addr) (len :addr)) :win-ret win-socket :win-args (win-socket win-struct-sockaddr* win-int*) :forward "ws2_32.accept")
(defwin32-stdcall "bind" :ordinal 2 :ret :i32 :args ((s :u64) (addr :addr) (len :i32)) :win-ret win-int :win-args (win-socket win-struct-sockaddr* win-int) :forward "ws2_32.bind")
(defwin32-stdcall "closesocket" :ordinal 3 :ret :i32 :args ((s :u64)) :win-ret win-int :win-args (win-socket) :forward "ws2_32.closesocket")
(defwin32-stdcall "connect" :ordinal 4 :ret :i32 :args ((s :u64) (addr :addr) (len :i32)) :win-ret win-int :win-args (win-socket win-struct-sockaddr* win-int) :forward "ws2_32.connect")
(defwin32-stdcall "getpeername" :ordinal 5 :ret :i32 :args ((s :u64) (addr :addr) (len :addr)) :win-ret win-int :win-args (win-socket win-struct-sockaddr* win-int*) :forward "ws2_32.getpeername")
(defwin32-stdcall "getsockname" :ordinal 6 :ret :i32 :args ((s :u64) (addr :addr) (len :addr)) :win-ret win-int :win-args (win-socket win-struct-sockaddr* win-int*) :forward "ws2_32.getsockname")
(defwin32-stdcall "htonl" :ordinal 8 :ret :u32 :args ((hostlong :u32)) :win-ret win-u_long :win-args (win-u_long) :forward "ws2_32.htonl")
(defwin32-stdcall "htons" :ordinal 9 :ret :u16 :args ((hostshort :u16)) :win-ret win-u_short :win-args (win-u_short) :forward "ws2_32.htons")
(defwin32-stdcall "inet_addr" :ordinal 10 :ret :u32 :args ((str :addr)) :win-ret win-u_long :win-args (win-char*) :forward "ws2_32.inet_addr")
(defwin32-stdcall "inet_ntoa" :ordinal 11 :ret :addr :args ((in :addr)) :win-ret win-char* :win-args (win-struct-in_addr) :forward "ws2_32.inet_ntoa")
(defwin32-stdcall "ioctlsocket" :ordinal 12 :ret :i32 :args ((s :u64) (cmd :i32) (argp :addr)) :win-ret win-int :win-args (win-socket win-long win-u_long*) :forward "ws2_32.ioctlsocket")
(defwin32-stdcall "listen" :ordinal 13 :ret :i32 :args ((s :u64) (backlog :i32)) :win-ret win-int :win-args (win-socket win-int) :forward "ws2_32.listen")
(defwin32-stdcall "ntohl" :ordinal 14 :ret :u32 :args ((netlong :u32)) :win-ret win-u_long :win-args (win-u_long) :forward "ws2_32.ntohl")
(defwin32-stdcall "ntohs" :ordinal 15 :ret :u16 :args ((netshort :u16)) :win-ret win-u_short :win-args (win-u_short) :forward "ws2_32.ntohs")
(defwin32-stdcall "recv" :ordinal 16 :ret :i32 :args ((s :u64) (buf :addr) (len :i32) (flags :i32)) :win-ret win-int :win-args (win-socket win-char* win-int win-int) :forward "ws2_32.recv")
(defwin32-stdcall "recvfrom" :ordinal 17 :ret :i32 :args ((s :u64) (buf :addr) (len :i32) (flags :i32) (from :addr) (fromlen :addr)) :win-ret win-int :win-args (win-socket win-char* win-int win-int win-struct-sockaddr* win-int*) :forward "ws2_32.recvfrom")
(defwin32-stdcall "select" :ordinal 18 :ret :i32 :args ((count :i32) (read-ptr :addr) (write-ptr :addr) (except-ptr :addr) (timeout :addr)) :win-ret win-int :win-args (win-int win-fd_set* win-fd_set* win-fd_set* win-struct-timeval*) :forward "ws2_32.select")
(defwin32-stdcall "send" :ordinal 19 :ret :i32 :args ((s :u64) (buf :addr) (len :i32) (flags :i32)) :win-ret win-int :win-args (win-socket win-char* win-int win-int) :forward "ws2_32.send")
(defwin32-stdcall "sendto" :ordinal 20 :ret :i32 :args ((s :u64) (buf :addr) (len :i32) (flags :i32) (to :addr) (tolen :i32)) :win-ret win-int :win-args (win-socket win-char* win-int win-int win-struct-sockaddr* win-int) :forward "ws2_32.sendto")
(defwin32-stdcall "shutdown" :ordinal 22 :ret :i32 :args ((s :u64) (how :i32)) :win-ret win-int :win-args (win-socket win-int) :forward "ws2_32.shutdown")
(defwin32-stdcall "socket" :ordinal 23 :ret :u64 :args ((af :i32) (type :i32) (protocol :i32)) :win-ret win-socket :win-args (win-int win-int win-int) :forward "ws2_32.socket")
(defwin32-stdcall "gethostbyaddr" :ordinal 51 :ret :addr :args ((addr :addr) (len :i32) (family :i32)) :win-ret win-struct-hostent* :win-args (win-char* win-int win-int) :forward "ws2_32.gethostbyaddr")
(defwin32-stdcall "gethostbyname" :ordinal 52 :ret :addr :args ((name :addr)) :win-ret win-struct-hostent* :win-args (win-char*) :forward "ws2_32.gethostbyname")
(defwin32-stdcall "getprotobyname" :ordinal 53 :ret :addr :args ((name :addr)) :win-ret win-struct-protoent* :win-args (win-char*) :forward "ws2_32.getprotobyname")
(defwin32-stdcall "getprotobynumber" :ordinal 54 :ret :addr :args ((number :i32)) :win-ret win-struct-protoent* :win-args (win-int) :forward "ws2_32.getprotobynumber")
(defwin32-stdcall "getservbyname" :ordinal 55 :ret :addr :args ((name :addr) (proto :addr)) :win-ret win-struct-servent* :win-args (win-char* win-char*) :forward "ws2_32.getservbyname")
(defwin32-stdcall "getservbyport" :ordinal 56 :ret :addr :args ((port :i32) (proto :addr)) :win-ret win-struct-servent* :win-args (win-int win-char*) :forward "ws2_32.getservbyport")
(defwin32-stdcall "gethostname" :ordinal 57 :ret :i32 :args ((name :addr) (namelen :i32)) :win-ret win-int :win-args (win-char* win-int) :forward "ws2_32.gethostname")
(defwin32-stdcall "WSAAsyncSelect" :ordinal 101 :ret :i32 :args ((s :u64) (window :addr) (message :u32) (mask :i32)) :win-ret win-int :win-args (win-socket win-hwnd win-uint win-long) :forward "ws2_32.WSAAsyncSelect")
(defwin32-stdcall "WSAAsyncGetHostByAddr" :ordinal 102 :ret :addr :args ((h-wnd :addr) (u-msg :u32) (addr :addr) (len :i32) (type :i32) (sbuf :addr) (buflen :i32)) :win-ret win-handle :win-args (win-hwnd win-uint win-lpcstr win-int win-int win-lpstr win-int) :forward "ws2_32.WSAAsyncGetHostByAddr")
(defwin32-stdcall "WSAAsyncGetHostByName" :ordinal 103 :ret :addr :args ((h-wnd :addr) (u-msg :u32) (name :addr) (sbuf :addr) (buflen :i32)) :win-ret win-handle :win-args (win-hwnd win-uint win-lpcstr win-lpstr win-int) :forward "ws2_32.WSAAsyncGetHostByName")
(defwin32-stdcall "WSAAsyncGetProtoByNumber" :ordinal 104 :ret :addr :args ((h-wnd :addr) (u-msg :u32) (number :i32) (sbuf :addr) (buflen :i32)) :win-ret win-handle :win-args (win-hwnd win-uint win-int win-lpstr win-int) :forward "ws2_32.WSAAsyncGetProtoByNumber")
(defwin32-stdcall "WSAAsyncGetProtoByName" :ordinal 105 :ret :addr :args ((h-wnd :addr) (u-msg :u32) (name :addr) (sbuf :addr) (buflen :i32)) :win-ret win-handle :win-args (win-hwnd win-uint win-lpcstr win-lpstr win-int) :forward "ws2_32.WSAAsyncGetProtoByName")
(defwin32-stdcall "WSAAsyncGetServByPort" :ordinal 106 :ret :addr :args ((h-wnd :addr) (u-msg :u32) (port :i32) (proto :addr) (sbuf :addr) (buflen :i32)) :win-ret win-handle :win-args (win-hwnd win-uint win-int win-lpcstr win-lpstr win-int) :forward "ws2_32.WSAAsyncGetServByPort")
(defwin32-stdcall "WSAAsyncGetServByName" :ordinal 107 :ret :addr :args ((h-wnd :addr) (u-msg :u32) (name :addr) (proto :addr) (sbuf :addr) (buflen :i32)) :win-ret win-handle :win-args (win-hwnd win-uint win-lpcstr win-lpcstr win-lpstr win-int) :forward "ws2_32.WSAAsyncGetServByName")
(defwin32-stdcall "WSACancelAsyncRequest" :ordinal 108 :ret :i32 :args ((h-async-task-handle :addr)) :win-ret win-int :win-args (win-handle) :forward "ws2_32.WSACancelAsyncRequest")
(defwin32-stdcall "WSASetBlockingHook" :ordinal 109 :ret :addr :args ((lp-block-func :addr)) :win-ret win-farproc :win-args (win-farproc) :forward "ws2_32.WSASetBlockingHook")
(defwin32-stdcall "WSAUnhookBlockingHook" :ordinal 110 :ret :i32 :args () :win-ret win-int :win-args () :forward "ws2_32.WSAUnhookBlockingHook")
(defwin32-stdcall "WSAGetLastError" :ordinal 111 :ret :i32 :args () :win-ret win-int :win-args () :forward "ws2_32.WSAGetLastError")
(defwin32-stdcall "WSASetLastError" :ordinal 112 :ret :void :args ((i-error :i32)) :win-ret win-void :win-args (win-int) :forward "ws2_32.WSASetLastError")
(defwin32-stdcall "WSACancelBlockingCall" :ordinal 113 :ret :i32 :args () :win-ret win-int :win-args () :forward "ws2_32.WSACancelBlockingCall")
(defwin32-stdcall "WSAIsBlocking" :ordinal 114 :ret :i32 :args () :win-ret win-bool :win-args () :forward "ws2_32.WSAIsBlocking")
(defwin32-stdcall "WSAStartup" :ordinal 115 :ret :i32 :args ((version :u16) (data :addr)) :win-ret win-int :win-args (win-word win-wsadata*) :forward "ws2_32.WSAStartup")
(defwin32-stdcall "WSACleanup" :ordinal 116 :ret :i32 :args () :win-ret win-int :win-args () :forward "ws2_32.WSACleanup")
(defwin32-stdcall "__WSAFDIsSet" :ordinal 151 :ret :i32 :args ((s :u64) (set :addr)) :win-ret win-int :win-args (win-socket win-fd_set*) :forward "ws2_32.__WSAFDIsSet")
(defwin32-stdcall "WEP" :ordinal 500 :ret :u64 :args () :forward "ws2_32.WEP")
(defwin32-stdcall "WsControl" :ordinal 1001 :ret :u32 :args ((protocol :u32) (action :u32) (p-request-info :addr) (pcb-request-info-len :addr) (p-response-info :addr) (pcb-response-info-len :addr)) :win-ret win-dword :win-args (win-dword win-dword win-lpvoid win-lpdword win-lpvoid win-lpdword))
(defwin32-stdcall "inet_network" :ordinal 1100 :ret :u32 :args ((cp :addr)) :win-ret win-uint :win-args (win-char*))
(defwin32-stdcall "getnetbyname" :ordinal 1101 :ret :addr :args ((name :addr)) :win-ret win-struct-netent* :win-args (win-char*))
(defwin32-stdcall "WSARecvEx" :ordinal 1107 :ret :i32 :args ((s :u64) (buf :addr) (len :i32) (flags :addr)) :win-ret win-int :win-args (win-socket win-char* win-int win-int*))
(defwin32-stdcall "s_perror" :ordinal 1108 :ret :void :args ((message :addr)) :win-ret win-void :win-args (win-lpcstr))
(defwin32-stdcall "GetAddressByNameA" :ordinal 1109 :ret :i32 :args ((dw-name-space :u32) (lp-service-type :addr) (lp-service-name :addr) (lpi-protocols :addr) (dw-resolution :u32) (lp-service-async-info :addr) (lp-csaddr-buffer :addr) (lpdw-buffer-length :addr) (lp-alias-buffer :addr) (lpdw-alias-buffer-length :addr)) :win-ret win-int :win-args (win-dword win-lpguid win-lpstr win-lpint win-dword win-lpservice_async_info win-lpvoid win-lpdword win-lpstr win-lpdword))
(defwin32-stdcall "GetAddressByNameW" :ordinal 1110 :ret :i32 :args ((dw-name-space :u32) (lp-service-type :addr) (lp-service-name :addr) (lpi-protocols :addr) (dw-resolution :u32) (lp-service-async-info :addr) (lp-csaddr-buffer :addr) (lpdw-buffer-length :addr) (lp-alias-buffer :addr) (lpdw-alias-buffer-length :addr)) :win-ret win-int :win-args (win-dword win-lpguid win-lpwstr win-lpint win-dword win-lpservice_async_info win-lpvoid win-lpdword win-lpwstr win-lpdword))
(defwin32-stdcall "EnumProtocolsA" :ordinal 1111 :ret :i32 :args ((protocols :addr) (buffer :addr) (buflen :addr)) :win-ret win-int :win-args (win-lpint win-lpvoid win-lpdword))
(defwin32-stdcall "EnumProtocolsW" :ordinal 1112 :ret :i32 :args ((protocols :addr) (buffer :addr) (buflen :addr)) :win-ret win-int :win-args (win-lpint win-lpvoid win-lpdword))
(defwin32-stdcall "GetTypeByNameA" :ordinal 1113 :ret :i32 :args ((lp-service-name :addr) (lp-service-type :addr)) :win-ret win-int :win-args (win-lpstr win-lpguid))
(defwin32-stdcall "GetTypeByNameW" :ordinal 1114 :ret :i32 :args ((lp-service-name :addr) (lp-service-type :addr)) :win-ret win-int :win-args (win-lpwstr win-lpguid))
(defwin32-stdcall "SetServiceA" :ordinal 1117 :ret :i32 :args ((dw-name-space :u32) (dw-operation :u32) (dw-flags :u32) (lp-service-info :addr) (lp-service-async-info :addr) (lpdw-status-flags :addr)) :win-ret win-int :win-args (win-dword win-dword win-dword win-lpservice_infoa win-lpservice_async_info win-lpdword))
(defwin32-stdcall "SetServiceW" :ordinal 1118 :ret :i32 :args ((dw-name-space :u32) (dw-operation :u32) (dw-flags :u32) (lp-service-info :addr) (lp-service-async-info :addr) (lpdw-status-flags :addr)) :win-ret win-int :win-args (win-dword win-dword win-dword win-lpservice_infow win-lpservice_async_info win-lpdword))
(defwin32-stdcall "GetServiceA" :ordinal 1119 :ret :i32 :args ((dw-name-space :u32) (lp-guid :addr) (lp-service-name :addr) (dw-properties :u32) (lp-buffer :addr) (lpdw-buffer-size :addr) (lp-service-async-info :addr)) :win-ret win-int :win-args (win-dword win-lpguid win-lpstr win-dword win-lpvoid win-lpdword win-lpservice_async_info))
(defwin32-stdcall "GetServiceW" :ordinal 1120 :ret :i32 :args ((dw-name-space :u32) (lp-guid :addr) (lp-service-name :addr) (dw-properties :u32) (lp-buffer :addr) (lpdw-buffer-size :addr) (lp-service-async-info :addr)) :win-ret win-int :win-args (win-dword win-lpguid win-lpstr win-dword win-lpvoid win-lpdword win-lpservice_async_info))
(defwin32-stdcall "TransmitFile" :ordinal 1140 :ret :u64 :args ((long1 :i64) (ptr2 :addr) (long3 :i64) (long4 :i64) (ptr5 :addr) (long6 :i64)) :forward "mswsock.TransmitFile")
(defwin32-stdcall "AcceptEx" :ordinal 1141 :ret :i32 :args ((listener :u64) (acceptor :u64) (dest :addr) (dest-len :u32) (local-addr-len :u32) (rem-addr-len :u32) (received :addr) (overlapped :addr)) :win-ret win-bool :win-args (win-socket win-socket win-pvoid win-dword win-dword win-dword win-lpdword win-lpoverlapped) :forward "mswsock.AcceptEx")
(defwin32-stdcall "GetAcceptExSockaddrs" :ordinal 1142 :ret :void :args ((data :addr) (data-len :u32) (local-len :u32) (rem-len :u32) (local-addr :addr) (local-addr-len :addr) (rem-addr :addr) (rem-addr-len :addr)) :win-ret win-void :win-args (win-pvoid win-dword win-dword win-dword win-struct-sockaddr** win-lpint win-struct-sockaddr** win-lpint) :forward "mswsock.GetAcceptExSockaddrs")
