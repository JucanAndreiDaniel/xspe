;;;; linux.lisp - Linux /dev/nvidiactl + /dev/nvidia* ioctl ABI, defhosts and Lisp reference kernel.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Struct layouts and _IOWR('F', nr, T) ioctl numbers follow [NVRM-ABI]
;;;; (NVIDIA/open-gpu-kernel-modules 620.85.02 MIT headers: nv-ioctl-numbers.h, nv-ioctl.h,
;;;; nv_escape.h, nv-unix-nvos-params-wrappers.h, nvos.h, ctrl2080mc.h, ctrl0000gpu.h).
;;;; The C resolute is tools/ctil/resolute/nvrm/{nvrm.h,nvrm.c}.

(in-package :hostisa.nvrm)

;;; ---- Linux NVRM wire structs (LP64 via core DEFKMD-STRUCT) ------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *nvrm-linux-structs* nil "ordered list of (kmd-name c-name) for Linux NVRM ioctl structs"))

(defmacro defnvrm-linux-struct (name c-name &rest fields)
  "Declare a Linux NVRM wire struct via core DEFKMD-STRUCT and record its C header type name."
  `(progn
     (defkmd-struct ,name ,@fields)
     (eval-when (:compile-toplevel :load-toplevel :execute)
       (let ((kname (string-downcase (symbol-name ',name))))
         (setq *nvrm-linux-structs*
               (append (remove kname *nvrm-linux-structs* :key #'first :test #'string=)
                       (list (list kname ,c-name))))))))

(defnvrm-linux-struct nv_pci_info "nv_pci_info_t"
  (domain :u32) (bus :u8) (slot :u8) (function :u8) (vendor_id :u16) (device_id :u16))
(defnvrm-linux-struct nv_ioctl_card_info "nv_ioctl_card_info_t"
  (valid :u8) (pci_info nv_pci_info) (gpu_id :u32) (interrupt_line :u16)
  (reg_address :u64) (reg_size :u64) (fb_address :u64) (fb_size :u64)
  (minor_number :u32) (dev_name :u8 10))
(defnvrm-linux-struct nv_ioctl_card_info_table nil
  (cards nv_ioctl_card_info 32))
(defnvrm-linux-struct nv_ioctl_rm_api_version "nv_ioctl_rm_api_version_t"
  (cmd :u32) (reply :u32) (version_string :u8 64))
(defnvrm-linux-struct nv_ioctl_xfer "nv_ioctl_xfer_t"
  (cmd :u32) (size :u32) (ptr :u64))
(defnvrm-linux-struct nv_ioctl_register_fd "nv_ioctl_register_fd_t"
  (ctl_fd :s32))
(defnvrm-linux-struct nv_ioctl_alloc_os_event "nv_ioctl_alloc_os_event_t"
  (h_client :u32) (h_device :u32) (fd :u32) (status :u32))
(defnvrm-linux-struct nv_ioctl_free_os_event "nv_ioctl_free_os_event_t"
  (h_client :u32) (h_device :u32) (fd :u32) (status :u32))
(defnvrm-linux-struct nv_ioctl_status_code "nv_ioctl_status_code_t"
  (domain :u32) (bus :u8) (slot :u8) (status :u32))
(defnvrm-linux-struct nv_ioctl_sys_params "nv_ioctl_sys_params_t"
  (memblock_size :u64))
(defnvrm-linux-struct nv_ioctl_wait_open_complete "nv_ioctl_wait_open_complete_t"
  (rc :s32) (adapter_status :u32))
(defnvrm-linux-struct nvos00_parameters "NVOS00_PARAMETERS"
  (h_root :u32) (h_object_parent :u32) (h_object_old :u32) (status :u32))
(defnvrm-linux-struct nvos02_parameters "NVOS02_PARAMETERS"
  (h_root :u32) (h_object_parent :u32) (h_object_new :u32) (h_class :u32)
  (flags :u32) (p_memory :u64) (limit :u64) (status :u32))
(defnvrm-linux-struct nv_ioctl_nvos02_with_fd "nv_ioctl_nvos02_parameters_with_fd"
  (params nvos02_parameters) (fd :s32))
(defnvrm-linux-struct nvos05_parameters "NVOS05_PARAMETERS"
  (h_root :u32) (h_object_parent :u32) (h_object_new :u32) (h_class :u32) (status :u32))
(defnvrm-linux-struct nvos21_parameters "NVOS21_PARAMETERS"
  (h_root :u32) (h_object_parent :u32) (h_object_new :u32) (h_class :u32)
  (p_alloc_parms :u64) (params_size :u32) (status :u32))
(defnvrm-linux-struct nvos32_parameters "NVOS32_PARAMETERS"
  (h_root :u32) (h_object_parent :u32) (function :u32) (h_vaspace :u32)
  (ivc_heap_number :u16) (status :u32) (total :u64) (free :u64) (data :u8 144))
(defnvrm-linux-struct nvos33_parameters "NVOS33_PARAMETERS"
  (h_client :u32) (h_device :u32) (h_memory :u32) (offset :u64) (length :u64)
  (p_linear_address :u64) (status :u32) (flags :u32))
(defnvrm-linux-struct nv_ioctl_nvos33_with_fd "nv_ioctl_nvos33_parameters_with_fd"
  (params nvos33_parameters) (fd :s32))
(defnvrm-linux-struct nvos34_parameters "NVOS34_PARAMETERS"
  (h_client :u32) (h_device :u32) (h_memory :u32) (p_linear_address :u64) (status :u32) (flags :u32))
(defnvrm-linux-struct nvos39_parameters "NVOS39_PARAMETERS"
  (h_object_parent :u32) (h_sub_device :u32) (h_object_new :u32) (h_class :u32)
  (flags :u32) (selector :u32) (h_memory :u32) (offset :u64) (limit :u64) (status :u32))
(defnvrm-linux-struct nvos46_parameters "NVOS46_PARAMETERS"
  (h_client :u32) (h_device :u32) (h_dma :u32) (h_memory :u32)
  (offset :u64) (length :u64) (flags :u32) (flags2 :u32) (kind_override :u32)
  (dma_offset :u64) (status :u32))
(defnvrm-linux-struct nvos47_parameters "NVOS47_PARAMETERS"
  (h_client :u32) (h_device :u32) (h_dma :u32) (h_memory :u32)
  (flags :u32) (dma_offset :u64) (size :u64) (status :u32))
(defnvrm-linux-struct nvos49_parameters "NVOS49_PARAMETERS"
  (h_client :u32) (h_channel :u32) (h_ctx_dma :u32) (status :u32))
(defnvrm-linux-struct nvos54_parameters "NVOS54_PARAMETERS"
  (h_client :u32) (h_object :u32) (cmd :u32) (flags :u32)
  (params :u64) (params_size :u32) (status :u32))
(defnvrm-linux-struct nvos55_parameters "NVOS55_PARAMETERS"
  (h_client :u32) (h_parent :u32) (h_object :u32) (h_client_src :u32)
  (h_object_src :u32) (flags :u32) (status :u32))
(defnvrm-linux-struct rs_share_policy "RS_SHARE_POLICY"
  (target :u32) (access_mask :u32) (type :u16) (action :u8))
(defnvrm-linux-struct nvos57_parameters "NVOS57_PARAMETERS"
  (h_client :u32) (h_object :u32) (share_policy rs_share_policy) (status :u32))
(defnvrm-linux-struct nvos64_parameters "NVOS64_PARAMETERS"
  (h_root :u32) (h_object_parent :u32) (h_object_new :u32) (h_class :u32)
  (p_alloc_parms :u64) (p_rights_requested :u64) (params_size :u32) (flags :u32) (status :u32))

;;; ---- Linux NVRM escape numbers and ioctl request codes ([NVRM-ABI]) ---------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *nvrm-linux-constants*
    `(("NV_IOCTL_MAGIC" #x46)
      ("NV_IOCTL_BASE" 200)
      ("NV_MAX_DEVICES" 32)
      ("NV_RM_API_VERSION_STRING_LENGTH" 64)
      ("NV_RM_API_VERSION_CMD_STRICT" 0)
      ("NV_RM_API_VERSION_CMD_RELAXED" 49)
      ("NV_RM_API_VERSION_CMD_QUERY" 50)
      ("NV_RM_API_VERSION_REPLY_UNRECOGNIZED" 0)
      ("NV_RM_API_VERSION_REPLY_RECOGNIZED" 1)
      ;; nv-ioctl-numbers.h escape numbers
      ("NV_ESC_CARD_INFO" 200)
      ("NV_ESC_REGISTER_FD" 201)
      ("NV_ESC_ALLOC_OS_EVENT" 206)
      ("NV_ESC_FREE_OS_EVENT" 207)
      ("NV_ESC_STATUS_CODE" 209)
      ("NV_ESC_CHECK_VERSION_STR" 210)
      ("NV_ESC_IOCTL_XFER_CMD" 211)
      ("NV_ESC_ATTACH_GPUS_TO_FD" 212)
      ("NV_ESC_QUERY_DEVICE_INTR" 213)
      ("NV_ESC_SYS_PARAMS" 214)
      ("NV_ESC_EXPORT_TO_DMABUF_FD" 217)
      ("NV_ESC_WAIT_OPEN_COMPLETE" 218)
      ;; nv_escape.h RM escape numbers
      ("NV_ESC_RM_ALLOC_MEMORY" #x27)
      ("NV_ESC_RM_ALLOC_OBJECT" #x28)
      ("NV_ESC_RM_FREE" #x29)
      ("NV_ESC_RM_CONTROL" #x2A)
      ("NV_ESC_RM_ALLOC" #x2B)
      ("NV_ESC_RM_DUP_OBJECT" #x34)
      ("NV_ESC_RM_SHARE" #x35)
      ("NV_ESC_RM_I2C_ACCESS" #x39)
      ("NV_ESC_RM_VID_HEAP_CONTROL" #x4A)
      ("NV_ESC_RM_MAP_MEMORY" #x4E)
      ("NV_ESC_RM_UNMAP_MEMORY" #x4F)
      ("NV_ESC_RM_ALLOC_CONTEXT_DMA2" #x54)
      ("NV_ESC_RM_MAP_MEMORY_DMA" #x57)
      ("NV_ESC_RM_UNMAP_MEMORY_DMA" #x58)
      ("NV_ESC_RM_BIND_CONTEXT_DMA" #x59)
      ;; Precomputed Linux _IOWR('F', nr, struct) ioctl request numbers
      ("NV_IOCTL_CARD_INFO_ONE" ,(kmd-ioc :rw #x46 200 "nv_ioctl_card_info" :linux))
      ("NV_IOCTL_CARD_INFO" ,(kmd-ioc :rw #x46 200 "nv_ioctl_card_info_table" :linux))
      ("NV_IOCTL_REGISTER_FD" ,(kmd-ioc :rw #x46 201 "nv_ioctl_register_fd" :linux))
      ("NV_IOCTL_ALLOC_OS_EVENT" ,(kmd-ioc :rw #x46 206 "nv_ioctl_alloc_os_event" :linux))
      ("NV_IOCTL_FREE_OS_EVENT" ,(kmd-ioc :rw #x46 207 "nv_ioctl_free_os_event" :linux))
      ("NV_IOCTL_STATUS_CODE" ,(kmd-ioc :rw #x46 209 "nv_ioctl_status_code" :linux))
      ("NV_IOCTL_CHECK_VERSION_STR" ,(kmd-ioc :rw #x46 210 "nv_ioctl_rm_api_version" :linux))
      ("NV_IOCTL_XFER_CMD" ,(kmd-ioc :rw #x46 211 "nv_ioctl_xfer" :linux))
      ("NV_IOCTL_SYS_PARAMS" ,(kmd-ioc :rw #x46 214 "nv_ioctl_sys_params" :linux))
      ("NV_IOCTL_WAIT_OPEN_COMPLETE" ,(kmd-ioc :rw #x46 218 "nv_ioctl_wait_open_complete" :linux))
      ("NV_IOCTL_RM_ALLOC_MEMORY" ,(kmd-ioc :rw #x46 #x27 "nv_ioctl_nvos02_with_fd" :linux))
      ("NV_IOCTL_RM_ALLOC_OBJECT" ,(kmd-ioc :rw #x46 #x28 "nvos05_parameters" :linux))
      ("NV_IOCTL_RM_FREE" ,(kmd-ioc :rw #x46 #x29 "nvos00_parameters" :linux))
      ("NV_IOCTL_RM_CONTROL" ,(kmd-ioc :rw #x46 #x2A "nvos54_parameters" :linux))
      ("NV_IOCTL_RM_ALLOC" ,(kmd-ioc :rw #x46 #x2B "nvos64_parameters" :linux))
      ("NV_IOCTL_RM_ALLOC21" ,(kmd-ioc :rw #x46 #x2B "nvos21_parameters" :linux))
      ("NV_IOCTL_RM_DUP_OBJECT" ,(kmd-ioc :rw #x46 #x34 "nvos55_parameters" :linux))
      ("NV_IOCTL_RM_SHARE" ,(kmd-ioc :rw #x46 #x35 "nvos57_parameters" :linux))
      ("NV_IOCTL_RM_VID_HEAP_CONTROL" ,(kmd-ioc :rw #x46 #x4A "nvos32_parameters" :linux))
      ("NV_IOCTL_RM_MAP_MEMORY" ,(kmd-ioc :rw #x46 #x4E "nv_ioctl_nvos33_with_fd" :linux))
      ("NV_IOCTL_RM_UNMAP_MEMORY" ,(kmd-ioc :rw #x46 #x4F "nvos34_parameters" :linux))
      ("NV_IOCTL_RM_ALLOC_CONTEXT_DMA2" ,(kmd-ioc :rw #x46 #x54 "nvos39_parameters" :linux))
      ("NV_IOCTL_RM_MAP_MEMORY_DMA" ,(kmd-ioc :rw #x46 #x57 "nvos46_parameters" :linux))
      ("NV_IOCTL_RM_UNMAP_MEMORY_DMA" ,(kmd-ioc :rw #x46 #x58 "nvos47_parameters" :linux))
      ("NV_IOCTL_RM_BIND_CONTEXT_DMA" ,(kmd-ioc :rw #x46 #x59 "nvos49_parameters" :linux))))

  (defun nvrm-linux-const-value (name)
    (let ((c (assoc name *nvrm-linux-constants* :test #'string=)))
      (if c (second c) (nvrm-const-value name)))))

(defmacro nvrm-linux-const (name) (nvrm-linux-const-value name))
(defmacro nvrm-sizeof (struct) (second (kmd-struct struct)))
(defmacro nvrm-off (struct field) (first (kmd-field struct field)))

;;; ---- Thin Linux NVRM defhosts and Lisp reference kernel (tools/ctil/resolute/nvrm) ------------------

(defconstant +nvrm-ref-arg-bytes+ 16384)
(defconstant +nvrm-ref-arg-base+ #x7D0000000000)

(defvar *nvrm-ref-mode* :none "evaluated reference mode: :none or :linux")
(defvar *nvrm-ref-vendor* #x10DE)
(defvar *nvrm-ref-device* #x2489)
(defvar *nvrm-ref-arch* #x0170)
(defvar *nvrm-ref-impl* #x04)
(defvar *nvrm-ref-rev* #xA1)
(defvar *nvrm-ref-subrev* 1)
(defvar *nvrm-ref-version* "620.85.02")
(defvar *nvrm-ref-gpu-id* #x2600)
(defvar *nvrm-ref-fb-size* #x200000000)
(defvar *nvrm-ref-arg* (make-array +nvrm-ref-arg-bytes+ :element-type '(unsigned-byte 8) :initial-element 0))
(defvar *nvrm-ref-errno* 0)
(defvar *nvrm-ref-ns* 1000000000)
(defvar *nvrm-ref-next-fd* 3)
(defvar *nvrm-ref-ctl-fd* -1)
(defvar *nvrm-ref-dev-fd* -1)
(defvar *nvrm-ref-next-client* #xC1D00001)
(defvar *nvrm-ref-objects* nil "list of (hroot hparent hobj hclass)")
(defvar *nvrm-ref-maps* nil "list of (map-id byte-vec)")

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun nvrm-ref-get (off bytes)
    (let ((v 0))
      (dotimes (i bytes v)
        (setq v (logior v (ash (aref *nvrm-ref-arg* (+ off i)) (* 8 i)))))))
  (defun nvrm-ref-set (off bytes v)
    (dotimes (i bytes)
      (setf (aref *nvrm-ref-arg* (+ off i)) (ldb (byte 8 (* 8 i)) v))))
  (defun nvrm-ref-set-ascii (off text)
    (dotimes (i (length text))
      (setf (aref *nvrm-ref-arg* (+ off i)) (char-code (char text i))))))

(defun nvrm-ref-ptr-off (ptr)
  (when (and (>= ptr +nvrm-ref-arg-base+)
             (< ptr (+ +nvrm-ref-arg-base+ +nvrm-ref-arg-bytes+)))
    (- ptr +nvrm-ref-arg-base+)))

(defun nvrm-ref-enable (&key (vendor #x10DE) (device #x2489) (arch #x0170) (impl #x04)
                             (rev #xA1) (subrev 1) (version "620.85.02")
                             (gpu-id #x2600) (fb-size #x200000000))
  "Enable the evaluated Linux NVRM reference kernel for the given GPU identity."
  (setq *nvrm-ref-mode* :linux
        *nvrm-ref-vendor* vendor
        *nvrm-ref-device* device
        *nvrm-ref-arch* arch
        *nvrm-ref-impl* impl
        *nvrm-ref-rev* rev
        *nvrm-ref-subrev* subrev
        *nvrm-ref-version* version
        *nvrm-ref-gpu-id* gpu-id
        *nvrm-ref-fb-size* fb-size
        *nvrm-ref-errno* 0
        *nvrm-ref-ctl-fd* -1
        *nvrm-ref-dev-fd* -1
        *nvrm-ref-next-client* #xC1D00001
        *nvrm-ref-objects* nil
        *nvrm-ref-maps* nil)
  nil)

(defun nvrm-ref-open (path n)
  (when (eq *nvrm-ref-mode* :none)
    (setq *nvrm-ref-errno* 2)
    (return-from nvrm-ref-open -2))
  (let ((fd (incf *nvrm-ref-next-fd*)))
    (cond
      ((and (< n 0) (string= path "/dev/nvidiactl")) (setq *nvrm-ref-ctl-fd* fd) fd)
      ((and (= n 0) (string= path "/dev/nvidia")) (setq *nvrm-ref-dev-fd* fd) fd)
      (t (setq *nvrm-ref-errno* 2) -2))))

(defun nvrm-ref-ioctl (fd request)
  (declare (ignore fd))
  (when (eq *nvrm-ref-mode* :none)
    (setq *nvrm-ref-errno* 38)
    (return-from nvrm-ref-ioctl -38))
  (cond
    ((= request (nvrm-linux-const "NV_IOCTL_CHECK_VERSION_STR"))
     (nvrm-ref-set (nvrm-off "nv_ioctl_rm_api_version" "reply") 4
                   (nvrm-linux-const "NV_RM_API_VERSION_REPLY_RECOGNIZED"))
     (nvrm-ref-set-ascii (nvrm-off "nv_ioctl_rm_api_version" "version_string") *nvrm-ref-version*)
     0)
    ((= request (nvrm-linux-const "NV_IOCTL_CARD_INFO"))
     (nvrm-ref-set (nvrm-off "nv_ioctl_card_info" "valid") 1 1)
     (nvrm-ref-set (+ (nvrm-off "nv_ioctl_card_info" "pci_info") (nvrm-off "nv_pci_info" "domain")) 4 0)
     (nvrm-ref-set (+ (nvrm-off "nv_ioctl_card_info" "pci_info") (nvrm-off "nv_pci_info" "bus")) 1 #x26)
     (nvrm-ref-set (+ (nvrm-off "nv_ioctl_card_info" "pci_info") (nvrm-off "nv_pci_info" "slot")) 1 0)
     (nvrm-ref-set (+ (nvrm-off "nv_ioctl_card_info" "pci_info") (nvrm-off "nv_pci_info" "function")) 1 0)
     (nvrm-ref-set (+ (nvrm-off "nv_ioctl_card_info" "pci_info") (nvrm-off "nv_pci_info" "vendor_id")) 2 *nvrm-ref-vendor*)
     (nvrm-ref-set (+ (nvrm-off "nv_ioctl_card_info" "pci_info") (nvrm-off "nv_pci_info" "device_id")) 2 *nvrm-ref-device*)
     (nvrm-ref-set (nvrm-off "nv_ioctl_card_info" "gpu_id") 4 *nvrm-ref-gpu-id*)
     (nvrm-ref-set (nvrm-off "nv_ioctl_card_info" "fb_size") 8 *nvrm-ref-fb-size*)
     (nvrm-ref-set (nvrm-off "nv_ioctl_card_info" "minor_number") 4 0)
     0)
    ((= request (nvrm-linux-const "NV_IOCTL_REGISTER_FD"))
     (if (= (nvrm-ref-get 0 4) *nvrm-ref-ctl-fd*) 0 (progn (setq *nvrm-ref-errno* 22) -22)))
    ((= request (nvrm-linux-const "NV_IOCTL_RM_ALLOC"))
     (let* ((hroot (nvrm-ref-get (nvrm-off "nvos64_parameters" "h_root") 4))
            (hpar (nvrm-ref-get (nvrm-off "nvos64_parameters" "h_object_parent") 4))
            (hnew (nvrm-ref-get (nvrm-off "nvos64_parameters" "h_object_new") 4))
            (hcls (nvrm-ref-get (nvrm-off "nvos64_parameters" "h_class") 4)))
       (if (= hcls (nvrm-const "NV01_ROOT_CLIENT"))
           (let ((hc (if (/= hnew 0) hnew (incf *nvrm-ref-next-client*))))
             (push (list hc hc hc hcls) *nvrm-ref-objects*)
             (nvrm-ref-set (nvrm-off "nvos64_parameters" "h_object_new") 4 hc)
             (nvrm-ref-set (nvrm-off "nvos64_parameters" "status") 4 0))
           (progn
             (push (list hroot hpar hnew hcls) *nvrm-ref-objects*)
             (nvrm-ref-set (nvrm-off "nvos64_parameters" "status") 4 0)))
       0))
    ((= request (nvrm-linux-const "NV_IOCTL_RM_CONTROL"))
     (let* ((cmd (nvrm-ref-get (nvrm-off "nvos54_parameters" "cmd") 4))
            (ptr (nvrm-ref-get (nvrm-off "nvos54_parameters" "params") 8))
            (poff (nvrm-ref-ptr-off ptr)))
       (nvrm-ref-set (nvrm-off "nvos54_parameters" "status") 4 0)
       (cond
         ((and poff (= cmd (nvrm-const "NV0000_CTRL_CMD_GPU_GET_ATTACHED_IDS")))
          (dotimes (i 32)
            (nvrm-ref-set (+ poff (* i 4)) 4 #xFFFFFFFF))
          (nvrm-ref-set poff 4 *nvrm-ref-gpu-id*))
         ((and poff (= cmd (nvrm-const "NV2080_CTRL_CMD_MC_GET_ARCH_INFO")))
          (nvrm-ref-set (+ poff (nvrm-off "nv_rm_mc_arch_info" "architecture")) 4 *nvrm-ref-arch*)
          (nvrm-ref-set (+ poff (nvrm-off "nv_rm_mc_arch_info" "implementation")) 4 *nvrm-ref-impl*)
          (nvrm-ref-set (+ poff (nvrm-off "nv_rm_mc_arch_info" "revision")) 4 *nvrm-ref-rev*)
          (nvrm-ref-set (+ poff (nvrm-off "nv_rm_mc_arch_info" "sub_revision")) 1 *nvrm-ref-subrev*)))
       0))
    ((= request (nvrm-linux-const "NV_IOCTL_RM_FREE"))
     (let ((hobj (nvrm-ref-get (nvrm-off "nvos00_parameters" "h_object_old") 4)))
       (setq *nvrm-ref-objects* (remove hobj *nvrm-ref-objects* :key #'third :test #'=))
       (nvrm-ref-set (nvrm-off "nvos00_parameters" "status") 4 0)
       0))
    (t (setq *nvrm-ref-errno* 22) -22)))

(defhost host-nvrm-arg-clear () nil (fill *nvrm-ref-arg* 0) nil)
(defhost host-nvrm-arg-set8 ((off u32) (v u8)) nil (nvrm-ref-set off 1 v) nil)
(defhost host-nvrm-arg-set16 ((off u32) (v u16)) nil (nvrm-ref-set off 2 v) nil)
(defhost host-nvrm-arg-set32 ((off u32) (v u32)) nil (nvrm-ref-set off 4 v) nil)
(defhost host-nvrm-arg-set64 ((off u32) (v u64)) nil (nvrm-ref-set off 8 v) nil)
(defhost host-nvrm-arg-get8 ((off u32)) u8 (nvrm-ref-get off 1))
(defhost host-nvrm-arg-get16 ((off u32)) u16 (nvrm-ref-get off 2))
(defhost host-nvrm-arg-get32 ((off u32)) u32 (nvrm-ref-get off 4))
(defhost host-nvrm-arg-get64 ((off u32)) u64 (nvrm-ref-get off 8))
(defhost host-nvrm-arg-addr ((off u32)) u64 (+ +nvrm-ref-arg-base+ off))
(defhost host-nvrm-arg-is ((off u32) (text string)) u32
  (if (and (loop for k below (length text) always (= (char-code (char text k)) (aref *nvrm-ref-arg* (+ off k))))
           (= (aref *nvrm-ref-arg* (+ off (length text))) 0))
      1 0))
(defhost host-nvrm-say-arg ((off u32) (max-bytes u32)) nil
  (dotimes (i max-bytes)
    (let ((b (aref *nvrm-ref-arg* (+ off i))))
      (when (= b 0) (return))
      (write-char (code-char b))))
  nil)

(defhost host-nvrm-open ((path string) (n s32)) s32 (nvrm-ref-open path n))
(defhost host-nvrm-close ((fd s32)) nil
  (when (= fd *nvrm-ref-ctl-fd*) (setq *nvrm-ref-ctl-fd* -1))
  (when (= fd *nvrm-ref-dev-fd*) (setq *nvrm-ref-dev-fd* -1))
  nil)
(defhost host-nvrm-ioctl ((fd s32) (request u64)) s32 (nvrm-ref-ioctl fd request))
(defhost host-nvrm-map ((fd s32) (offset u64) (size u64)) u32
  (declare (ignore fd offset))
  (if (eq *nvrm-ref-mode* :none)
      (progn (setq *nvrm-ref-errno* 38) 0)
      (let ((id (1+ (length *nvrm-ref-maps*))))
        (push (cons id (make-array size :element-type '(unsigned-byte 8) :initial-element 0)) *nvrm-ref-maps*)
        id)))
(defhost host-nvrm-unmap ((map u32)) nil
  (setq *nvrm-ref-maps* (remove map *nvrm-ref-maps* :key #'car :test #'=))
  nil)
(defhost host-nvrm-map-write32 ((map u32) (off u64) (v u32)) nil
  (let ((b (cdr (assoc map *nvrm-ref-maps* :test #'=))))
    (when b (dotimes (i 4) (setf (aref b (+ off i)) (ldb (byte 8 (* 8 i)) v)))))
  nil)
(defhost host-nvrm-map-write64 ((map u32) (off u64) (v u64)) nil
  (let ((b (cdr (assoc map *nvrm-ref-maps* :test #'=))))
    (when b (dotimes (i 8) (setf (aref b (+ off i)) (ldb (byte 8 (* 8 i)) v)))))
  nil)
(defhost host-nvrm-map-read32 ((map u32) (off u64)) u32
  (let ((b (cdr (assoc map *nvrm-ref-maps* :test #'=))) (v 0))
    (if b (dotimes (i 4 v) (setq v (logior v (ash (aref b (+ off i)) (* 8 i))))) 0)))
(defhost host-nvrm-map-read64 ((map u32) (off u64)) u64
  (let ((b (cdr (assoc map *nvrm-ref-maps* :test #'=))) (v 0))
    (if b (dotimes (i 8 v) (setq v (logior v (ash (aref b (+ off i)) (* 8 i))))) 0)))
(defhost host-nvrm-errno () s32 *nvrm-ref-errno*)
(defhost host-nvrm-say-errno ((e s32)) nil
  (format t "~A" (case e (2 "No such file or directory") (13 "Permission denied")
                         (22 "Invalid argument") (38 "Function not implemented") (t "error")))
  nil)
(defhost host-nvrm-now-ns () u64 (incf *nvrm-ref-ns* 1000000))

;;; ---- Field accessors & Linux NVRM client operations -------------------------------------------------

(defmacro nvrm-put (base struct field value)
  (destructuring-bind (off bytes) (kmd-field struct field)
    (ecase bytes
      (1 `(host-nvrm-arg-set8 (+ ,base ,off) ,value))
      (2 `(host-nvrm-arg-set16 (+ ,base ,off) ,value))
      (4 `(host-nvrm-arg-set32 (+ ,base ,off) ,value))
      (8 `(host-nvrm-arg-set64 (+ ,base ,off) ,value)))))

(defmacro nvrm-get (base struct field)
  (destructuring-bind (off bytes) (kmd-field struct field)
    (ecase bytes
      (1 `(host-nvrm-arg-get8 (+ ,base ,off)))
      (2 `(host-nvrm-arg-get16 (+ ,base ,off)))
      (4 `(host-nvrm-arg-get32 (+ ,base ,off)))
      (8 `(host-nvrm-arg-get64 (+ ,base ,off))))))

(defstruct (nvrm-linux (:conc-name nvrml-))
  (ctl-fd -1 :type s32)
  (dev-fd -1 :type s32)
  (minor 0 :type u32)
  (pci-domain 0 :type u32)
  (pci-bus 0 :type u32)
  (pci-slot 0 :type u32)
  (pci-func 0 :type u32)
  (vendor-id 0 :type u32)
  (device-id 0 :type u32)
  (gpu-id 0 :type u32)
  (fb-size 0 :type u64)
  (ver-reply 0 :type u32)
  (rm-client 0 :type u32)
  (hdevice 0 :type u32)
  (hsubdevice 0 :type u32)
  (arch-id 0 :type u32)
  (impl-id 0 :type u32)
  (rev-id 0 :type u32)
  (subrev-id 0 :type u32)
  (sm 0 :type u32)
  (compute-class 0 :type u32))

(defun nvrm-arg-zero-range (off bytes)
  (declare (type u32 off bytes))
  (let ((i 0))
    (declare (type u32 i))
    (loop while (< i bytes) do
      (host-nvrm-arg-set32 (+ off i) 0)
      (incf i 4)))
  nil)

(defun nvrm-linux-open-ctl (n)
  "Open /dev/nvidiactl into N -> 1 on success, 0 on failure (check HOST-NVRM-ERRNO)."
  (declare (type nvrm-linux n))
  (let ((fd (host-nvrm-open "/dev/nvidiactl" -1)))
    (declare (type s32 fd))
    (if (>= fd 0)
        (progn (setf (nvrml-ctl-fd n) fd) 1)
        0)))

(defun nvrm-linux-check-version (n)
  "Query NV_ESC_CHECK_VERSION_STR; leaves version string at arg offset 8 -> 0 or -errno."
  (declare (type nvrm-linux n))
  (host-nvrm-arg-clear)
  (nvrm-put 0 "nv_ioctl_rm_api_version" "cmd" (nvrm-linux-const "NV_RM_API_VERSION_CMD_QUERY"))
  (let ((rc (host-nvrm-ioctl (nvrml-ctl-fd n) (nvrm-linux-const "NV_IOCTL_CHECK_VERSION_STR"))))
    (declare (type s32 rc))
    (when (= rc 0)
      (setf (nvrml-ver-reply n) (nvrm-get 0 "nv_ioctl_rm_api_version" "reply")))
    rc))

(defun nvrm-linux-query-card-info (n vendor-id)
  "Query NV_ESC_CARD_INFO and populate N with the first valid card matching VENDOR-ID (0 = any) -> 1 or 0."
  (declare (type nvrm-linux n) (type u32 vendor-id))
  (host-nvrm-arg-clear)
  (let ((rc (host-nvrm-ioctl (nvrml-ctl-fd n) (nvrm-linux-const "NV_IOCTL_CARD_INFO"))))
    (declare (type s32 rc))
    (when (/= rc 0) (return-from nvrm-linux-query-card-info 0))
    (let ((stride (nvrm-sizeof "nv_ioctl_card_info"))
          (i 0))
      (declare (type u32 stride i))
      (loop while (< i (nvrm-linux-const "NV_MAX_DEVICES")) do
        (let* ((base (* i stride))
               (valid (nvrm-get base "nv_ioctl_card_info" "valid")))
          (declare (type u32 base valid))
          (when (/= valid 0)
            (let* ((pbase (+ base (nvrm-off "nv_ioctl_card_info" "pci_info")))
                   (vid (wrap 32 (nvrm-get pbase "nv_pci_info" "vendor_id"))))
              (declare (type u32 pbase vid))
              (when (or (= vendor-id 0) (= vid vendor-id))
                (setf (nvrml-pci-domain n) (nvrm-get pbase "nv_pci_info" "domain")
                      (nvrml-pci-bus n) (wrap 32 (nvrm-get pbase "nv_pci_info" "bus"))
                      (nvrml-pci-slot n) (wrap 32 (nvrm-get pbase "nv_pci_info" "slot"))
                      (nvrml-pci-func n) (wrap 32 (nvrm-get pbase "nv_pci_info" "function"))
                      (nvrml-vendor-id n) vid
                      (nvrml-device-id n) (wrap 32 (nvrm-get pbase "nv_pci_info" "device_id"))
                      (nvrml-gpu-id n) (nvrm-get base "nv_ioctl_card_info" "gpu_id")
                      (nvrml-fb-size n) (nvrm-get base "nv_ioctl_card_info" "fb_size")
                      (nvrml-minor n) (nvrm-get base "nv_ioctl_card_info" "minor_number"))
                (return-from nvrm-linux-query-card-info 1)))))
        (incf i)))
    0))

(defun nvrm-linux-open-dev (n minor)
  "Open /dev/nvidia<MINOR> and register ctl_fd via NV_ESC_REGISTER_FD -> 0 or -errno."
  (declare (type nvrm-linux n) (type u32 minor))
  (let ((fd (host-nvrm-open "/dev/nvidia" (sext 32 minor))))
    (declare (type s32 fd))
    (when (< fd 0) (return-from nvrm-linux-open-dev fd))
    (host-nvrm-arg-clear)
    (nvrm-put 0 "nv_ioctl_register_fd" "ctl_fd" (nvrml-ctl-fd n))
    (let ((rc (host-nvrm-ioctl fd (nvrm-linux-const "NV_IOCTL_REGISTER_FD"))))
      (declare (type s32 rc))
      (if (= rc 0)
          (progn (setf (nvrml-dev-fd n) fd (nvrml-minor n) minor) 0)
          (progn (host-nvrm-close fd) rc)))))

(defun nvrm-linux-open (n)
  "Open /dev/nvidiactl, verify version, discover first NVIDIA GPU and open/register /dev/nvidiaN -> 1 or 0."
  (declare (type nvrm-linux n))
  (when (= (nvrm-linux-open-ctl n) 0) (return-from nvrm-linux-open 0))
  (when (/= (nvrm-linux-check-version n) 0)
    (nvrm-linux-close n)
    (return-from nvrm-linux-open 0))
  (when (= (nvrm-linux-query-card-info n (nvrm-const "PCI_VENDOR_NVIDIA")) 0)
    (nvrm-linux-close n)
    (return-from nvrm-linux-open 0))
  (when (/= (nvrm-linux-open-dev n (nvrml-minor n)) 0)
    (nvrm-linux-close n)
    (return-from nvrm-linux-open 0))
  1)

(defun nvrm-linux-rm-free (n hroot hparent hobj)
  "Invoke NV_ESC_RM_FREE (NVOS00_PARAMETERS) -> RM status (0 = OK, -1 on ioctl error)."
  (declare (type nvrm-linux n) (type u32 hroot hparent hobj))
  (nvrm-arg-zero-range 0 (nvrm-sizeof "nvos00_parameters"))
  (nvrm-put 0 "nvos00_parameters" "h_root" hroot)
  (nvrm-put 0 "nvos00_parameters" "h_object_parent" hparent)
  (nvrm-put 0 "nvos00_parameters" "h_object_old" hobj)
  (let ((rc (host-nvrm-ioctl (nvrml-ctl-fd n) (nvrm-linux-const "NV_IOCTL_RM_FREE"))))
    (declare (type s32 rc))
    (if (= rc 0) (sext 32 (nvrm-get 0 "nvos00_parameters" "status")) -1)))

(defun nvrm-linux-close (n)
  "Free active RM subdevice/device/root handles and close /dev/nvidia* fds."
  (declare (type nvrm-linux n))
  (let ((ctl (nvrml-ctl-fd n))
        (hc (nvrml-rm-client n)))
    (declare (type s32 ctl) (type u32 hc))
    (when (and (>= ctl 0) (/= hc 0))
      (when (/= (nvrml-hsubdevice n) 0)
        (nvrm-linux-rm-free n hc (nvrml-hdevice n) (nvrml-hsubdevice n))
        (setf (nvrml-hsubdevice n) 0))
      (when (/= (nvrml-hdevice n) 0)
        (nvrm-linux-rm-free n hc hc (nvrml-hdevice n))
        (setf (nvrml-hdevice n) 0))
      (nvrm-linux-rm-free n hc hc hc)
      (setf (nvrml-rm-client n) 0))
    (when (>= (nvrml-dev-fd n) 0)
      (host-nvrm-close (nvrml-dev-fd n))
      (setf (nvrml-dev-fd n) -1))
    (when (>= ctl 0)
      (host-nvrm-close ctl)
      (setf (nvrml-ctl-fd n) -1)))
  nil)

(defun nvrm-linux-rm-alloc (n hroot hparent hnew hclass params-off params-size)
  "Invoke NV_ESC_RM_ALLOC (NVOS64_PARAMETERS) using params at PARAMS-OFF -> RM status (-1 on ioctl error)."
  (declare (type nvrm-linux n) (type u32 hroot hparent hnew hclass params-off params-size))
  (nvrm-arg-zero-range 0 (nvrm-sizeof "nvos64_parameters"))
  (nvrm-put 0 "nvos64_parameters" "h_root" hroot)
  (nvrm-put 0 "nvos64_parameters" "h_object_parent" hparent)
  (nvrm-put 0 "nvos64_parameters" "h_object_new" hnew)
  (nvrm-put 0 "nvos64_parameters" "h_class" hclass)
  (nvrm-put 0 "nvos64_parameters" "p_alloc_parms" (if (> params-size 0) (host-nvrm-arg-addr params-off) 0))
  (nvrm-put 0 "nvos64_parameters" "params_size" params-size)
  (let ((rc (host-nvrm-ioctl (nvrml-ctl-fd n) (nvrm-linux-const "NV_IOCTL_RM_ALLOC"))))
    (declare (type s32 rc))
    (if (= rc 0) (sext 32 (nvrm-get 0 "nvos64_parameters" "status")) -1)))

(defun nvrm-linux-rm-alloc-root (n)
  "Allocate an NV01_ROOT_CLIENT handle -> hClient or 0."
  (declare (type nvrm-linux n))
  (let ((st (nvrm-linux-rm-alloc n 0 0 0 (nvrm-const "NV01_ROOT_CLIENT") 0 0)))
    (declare (type s32 st))
    (if (= st 0)
        (let ((hc (nvrm-get 0 "nvos64_parameters" "h_object_new")))
          (declare (type u32 hc))
          (setf (nvrml-rm-client n) hc)
          hc)
        0)))

(defun nvrm-linux-rm-alloc-device (n hnew dev-id)
  "Allocate an NV01_DEVICE_0 handle HNEW for DEV-ID under N's RM client -> RM status."
  (declare (type nvrm-linux n) (type u32 hnew dev-id))
  (let ((poff 256)
        (hc (nvrml-rm-client n)))
    (declare (type u32 poff hc))
    (nvrm-arg-zero-range poff (nvrm-sizeof "nv0080_alloc_parameters"))
    (nvrm-put poff "nv0080_alloc_parameters" "device_id" dev-id)
    (let ((st (nvrm-linux-rm-alloc n hc hc hnew (nvrm-const "NV01_DEVICE_0")
                                   poff (nvrm-sizeof "nv0080_alloc_parameters"))))
      (declare (type s32 st))
      (when (= st 0) (setf (nvrml-hdevice n) hnew))
      st)))

(defun nvrm-linux-rm-alloc-subdevice (n hdevice hnew subdev-id)
  "Allocate an NV20_SUBDEVICE_0 handle HNEW under HDEVICE -> RM status."
  (declare (type nvrm-linux n) (type u32 hdevice hnew subdev-id))
  (let ((poff 256))
    (declare (type u32 poff))
    (nvrm-arg-zero-range poff (nvrm-sizeof "nv2080_alloc_parameters"))
    (nvrm-put poff "nv2080_alloc_parameters" "sub_device_id" subdev-id)
    (let ((st (nvrm-linux-rm-alloc n (nvrml-rm-client n) hdevice hnew (nvrm-const "NV20_SUBDEVICE_0")
                                   poff (nvrm-sizeof "nv2080_alloc_parameters"))))
      (declare (type s32 st))
      (when (= st 0) (setf (nvrml-hsubdevice n) hnew))
      st)))

(defun nvrm-linux-rm-alloc-vaspace (n hdevice hnew)
  "Allocate a FERMI_VASPACE_A handle HNEW under HDEVICE -> RM status."
  (declare (type nvrm-linux n) (type u32 hdevice hnew))
  (let ((poff 256))
    (declare (type u32 poff))
    (nvrm-arg-zero-range poff (nvrm-sizeof "nv_vaspace_alloc_params"))
    (nvrm-linux-rm-alloc n (nvrml-rm-client n) hdevice hnew (nvrm-const "FERMI_VASPACE_A")
                         poff (nvrm-sizeof "nv_vaspace_alloc_params"))))

(defun nvrm-linux-rm-control (n hobject cmd params-off params-size)
  "Invoke NV_ESC_RM_CONTROL (NVOS54_PARAMETERS) with params at PARAMS-OFF -> RM status (-1 on ioctl error)."
  (declare (type nvrm-linux n) (type u32 hobject cmd params-off params-size))
  (nvrm-arg-zero-range 0 (nvrm-sizeof "nvos54_parameters"))
  (nvrm-put 0 "nvos54_parameters" "h_client" (nvrml-rm-client n))
  (nvrm-put 0 "nvos54_parameters" "h_object" hobject)
  (nvrm-put 0 "nvos54_parameters" "cmd" cmd)
  (nvrm-put 0 "nvos54_parameters" "params" (if (> params-size 0) (host-nvrm-arg-addr params-off) 0))
  (nvrm-put 0 "nvos54_parameters" "params_size" params-size)
  (let ((rc (host-nvrm-ioctl (nvrml-ctl-fd n) (nvrm-linux-const "NV_IOCTL_RM_CONTROL"))))
    (declare (type s32 rc))
    (if (= rc 0) (sext 32 (nvrm-get 0 "nvos54_parameters" "status")) -1)))

(defun nvrm-linux-rm-get-attached-ids (n params-off)
  "Invoke NV0000_CTRL_CMD_GPU_GET_ATTACHED_IDS storing 32 u32 IDs at PARAMS-OFF -> RM status."
  (declare (type nvrm-linux n) (type u32 params-off))
  (nvrm-arg-zero-range params-off (nvrm-sizeof "nv0000_ctrl_gpu_get_attached_ids_params"))
  (nvrm-linux-rm-control n (nvrml-rm-client n) (nvrm-const "NV0000_CTRL_CMD_GPU_GET_ATTACHED_IDS")
                         params-off (nvrm-sizeof "nv0000_ctrl_gpu_get_attached_ids_params")))

(defun nvrm-linux-rm-get-arch-info (n hsubdev)
  "Query NV2080_CTRL_CMD_MC_GET_ARCH_INFO on HSUBDEV; updates arch, impl, rev, subrev, sm, compute-class."
  (declare (type nvrm-linux n) (type u32 hsubdev))
  (let ((poff 256))
    (declare (type u32 poff))
    (nvrm-arg-zero-range poff (nvrm-sizeof "nv_rm_mc_arch_info"))
    (let ((st (nvrm-linux-rm-control n hsubdev (nvrm-const "NV2080_CTRL_CMD_MC_GET_ARCH_INFO")
                                     poff (nvrm-sizeof "nv_rm_mc_arch_info"))))
      (declare (type s32 st))
      (when (= st 0)
        (let* ((arch (nvrm-get poff "nv_rm_mc_arch_info" "architecture"))
               (impl (nvrm-get poff "nv_rm_mc_arch_info" "implementation"))
               (rev (nvrm-get poff "nv_rm_mc_arch_info" "revision"))
               (subrev (wrap 32 (nvrm-get poff "nv_rm_mc_arch_info" "sub_revision")))
               (sm (nvrm-arch-sm-code arch impl)))
          (declare (type u32 arch impl rev subrev sm))
          (setf (nvrml-arch-id n) arch
                (nvrml-impl-id n) impl
                (nvrml-rev-id n) rev
                (nvrml-subrev-id n) subrev
                (nvrml-sm n) sm
                (nvrml-compute-class n) (nvrm-compute-class-for-sm sm))))
      st)))
