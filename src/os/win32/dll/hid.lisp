;;;; hid.lisp - hid.dll, a virtual DLL: its exports, the stubs made from Wine's spec (tools/winspec).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Patched by tools/winspec (XSPE_REGEN, cmake/win32.cmake): the header and the stubs after the line
;;;; STUBS are made again from Wine 957ac7cfa dlls/hid/hid.spec ([WINESRC]: names, ordinals, argument
;;;; kinds, forwards; facts only), the forms between them are kept. Filling a function: its form moved
;;;; above STUBS with its :ret and :args from the documentation and a body (src/os/win32/README.md).

(in-package :os.win32)

(defwin32-dll "hid.dll" :path "C:\\Windows\\System32\\hid.dll")

;;; ---- HID user-mode API ([WINESRC] dlls/hid/, include/hidsdi.h, hidpi.h; [MSDOCS-HID]) ----

(defconstant +hidp-status-success+ #x00110000)
(defconstant +hidp-status-invalid-preparsed+ #xC0110001)
(defconstant +hidp-status-invalid-report-type+ #xC0110002)
(defconstant +hidp-status-buffer-too-small+ #xC0110007)
(defconstant +hidp-magic+ #x50444948) ; "HIDP"

(declaim (type u32 *hid-num-buffers*))
(defparameter *hid-num-buffers* 32)

(defmacro hid-write-wide (buf buflen lit)
  (let ((b (gensym "B")) (bl (gensym "BL")) (n (length lit)))
    `(let ((,b ,buf) (,bl ,buflen))
       (declare (type u64 ,b ,bl))
       (if (or (= ,b 0) (< ,bl 2))
           0
           (let ((maxc (- (ash ,bl -1) 1)))
             (declare (type u64 maxc))
             ,@(loop for c across lit for i from 0
                     collect `(when (< ,i maxc) (mem-write 16 (+ ,b ,(* 2 i)) ,(char-code c) :le)))
             (mem-write 16 (+ ,b (* 2 (min ,n maxc))) 0 :le)
             1)))))

(defun hid-valid-ppd-p (ppd)
  (declare (type u64 ppd))
  (and (/= ppd 0) (= (mem-read 32 ppd :le) +hidp-magic+)))

;; [WINESRC] dlls/hid/hidd.c, HidD_GetHidGuid: GUID_DEVINTERFACE_HID {4D1E55B2-F16F-11CF-88CB-001111000030}
(defwin32-stdcall "HidD_GetHidGuid" :ret :void :args ((guid :addr)) :win-ret win-void :win-args (win-guid*)
  (when (/= guid 0)
    (mem-write 32 guid #x4D1E55B2 :le)
    (mem-write 32 (+ guid 4) #x11CFF16F :le)
    (mem-write 32 (+ guid 8) #x1100CB88 :le)
    (mem-write 32 (+ guid 12) #x30000011 :le))
  nil)

;; [WINESRC] dlls/hid/hidd.c, HidD_GetAttributes: HIDD_ATTRIBUTES (Size 12, VendorID, ProductID, VersionNumber)
(defwin32-stdcall "HidD_GetAttributes" :ret :u8 :args ((file :addr) (attributes :addr)) :win-ret win-boolean :win-args (win-handle win-phidd_attributes)
  (cond ((or (= file 0) (= attributes 0) (< (mem-read 32 attributes :le) 12)) 0)
        (t (mem-write 32 attributes 12 :le)
           (mem-write 16 (+ attributes 4) #x045E :le)
           (mem-write 16 (+ attributes 6) #x028E :le)
           (mem-write 16 (+ attributes 8) #x0114 :le)
           1)))

;; [WINESRC] dlls/hid/hidd.c, HidD_GetPreparsedData / HidD_FreePreparsedData
(defwin32-stdcall "HidD_GetPreparsedData" :ret :u8 :args ((file :addr) (preparsed-data :addr)) :win-ret win-boolean :win-args (win-handle win-phidp_preparsed_data*)
  (cond ((or (= file 0) (= preparsed-data 0)) 0)
        (t (let ((p (d3-alloc 64)))
             (declare (type u64 p))
             (if (= p 0)
                 0
                 (progn (mem-write 32 p +hidp-magic+ :le)
                        (mem-write 64 (+ p 8) file :le)
                        (mem-write 64 preparsed-data p :le)
                        1))))))

(defwin32-stdcall "HidD_FreePreparsedData" :ret :u8 :args ((preparsed-data :addr)) :win-ret win-boolean :win-args (win-phidp_preparsed_data)
  (if (hid-valid-ppd-p preparsed-data)
      (progn (mem-write 32 preparsed-data 0 :le) 1)
      0))

(defwin32-stdcall "HidD_GetManufacturerString" :ret :u8 :args ((file :addr) (buffer :addr) (buffer-len :u32)) :win-ret win-boolean :win-args (win-handle win-void* win-ulong)
  (if (= file 0) 0 (hid-write-wide buffer buffer-len "xspe")))

(defwin32-stdcall "HidD_GetProductString" :ret :u8 :args ((file :addr) (buffer :addr) (buffer-len :u32)) :win-ret win-boolean :win-args (win-handle win-void* win-ulong)
  (if (= file 0) 0 (hid-write-wide buffer buffer-len "xspe HID Gamepad")))

(defwin32-stdcall "HidD_GetSerialNumberString" :ret :u8 :args ((file :addr) (buffer :addr) (buffer-len :u32)) :win-ret win-boolean :win-args (win-handle win-void* win-ulong)
  (if (= file 0) 0 (hid-write-wide buffer buffer-len "00000001")))

(defwin32-stdcall "HidD_GetFeature" :ret :u8 :args ((file :addr) (report-buf :addr) (report-len :u32)) :win-ret win-boolean :win-args (win-handle win-void* win-ulong)
  (cond ((or (= file 0) (= report-buf 0) (= report-len 0)) 0)
        (t (when (> report-len 1) (guest-zero (+ report-buf 1) (- report-len 1))) 1)))

(defwin32-stdcall "HidD_SetFeature" :ret :u8 :args ((file :addr) (report-buf :addr) (report-len :u32)) :win-ret win-boolean :win-args (win-handle win-void* win-ulong)
  (if (or (= file 0) (= report-buf 0) (= report-len 0)) 0 1))

(defwin32-stdcall "HidD_FlushQueue" :ret :u8 :args ((file :addr)) :win-ret win-boolean :win-args (win-handle)
  (if (= file 0) 0 1))

(defwin32-stdcall "HidD_GetNumInputBuffers" :ret :u8 :args ((file :addr) (num-buffer :addr)) :win-ret win-boolean :win-args (win-handle win-ulong*)
  (if (or (= file 0) (= num-buffer 0)) 0 (progn (mem-write 32 num-buffer *hid-num-buffers* :le) 1)))

(defwin32-stdcall "HidD_SetNumInputBuffers" :ret :u8 :args ((file :addr) (num-buffer :u32)) :win-ret win-boolean :win-args (win-handle win-ulong)
  (if (or (= file 0) (< num-buffer 2)) 0 (progn (setq *hid-num-buffers* (wrap 32 num-buffer)) 1)))

(defwin32-stdcall "HidD_GetInputReport" :ret :u8 :args ((file :addr) (report-buf :addr) (report-len :u32)) :win-ret win-boolean :win-args (win-handle win-void* win-ulong)
  (cond ((or (= file 0) (= report-buf 0) (= report-len 0)) 0)
        (t (when (> report-len 1) (guest-zero (+ report-buf 1) (- report-len 1))) 1)))

(defwin32-stdcall "HidD_SetOutputReport" :ret :u8 :args ((file :addr) (report-buf :addr) (report-len :u32)) :win-ret win-boolean :win-args (win-handle win-void* win-ulong)
  (if (or (= file 0) (= report-buf 0) (= report-len 0)) 0 1))

;; [WINESRC] dlls/hid/hidp.c, HidP_GetCaps: HIDP_CAPS (64 bytes)
(defwin32-stdcall "HidP_GetCaps" :ret :i32 :args ((preparsed-data :addr) (caps :addr)) :win-ret win-ntstatus :win-args (win-phidp_preparsed_data win-hidp_caps*)
  (cond ((not (hid-valid-ppd-p preparsed-data)) +hidp-status-invalid-preparsed+)
        ((= caps 0) +hidp-status-invalid-preparsed+)
        (t (guest-zero caps 64)
           (mem-write 16 caps 5 :le)            ; Usage = HID_USAGE_GENERIC_GAMEPAD
           (mem-write 16 (+ caps 2) 1 :le)      ; UsagePage = HID_USAGE_PAGE_GENERIC
           (mem-write 16 (+ caps 4) 16 :le)     ; InputReportByteLength
           (mem-write 16 (+ caps 6) 8 :le)      ; OutputReportByteLength
           (mem-write 16 (+ caps 8) 8 :le)      ; FeatureReportByteLength
           (mem-write 16 (+ caps 44) 1 :le)     ; NumberLinkCollectionNodes
           (mem-write 16 (+ caps 46) 1 :le)     ; NumberInputButtonCaps
           (mem-write 16 (+ caps 48) 6 :le)     ; NumberInputValueCaps
           (mem-write 16 (+ caps 50) 22 :le)    ; NumberInputDataIndices
           +hidp-status-success+)))

;; [WINESRC] dlls/hid/hidp.c, HidP_GetButtonCaps: HIDP_BUTTON_CAPS (72 bytes)
(defwin32-stdcall "HidP_GetButtonCaps" :ret :i32 :args ((report-type :i32) (caps :addr) (caps-count :addr) (preparsed-data :addr)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-hidp_button_caps* win-ushort* win-phidp_preparsed_data)
  (let ((rt (wrap 32 report-type)))
    (declare (type u32 rt))
    (cond ((not (hid-valid-ppd-p preparsed-data)) +hidp-status-invalid-preparsed+)
          ((or (= caps-count 0) (> rt 2)) +hidp-status-invalid-report-type+)
          ((/= rt 0)
           (mem-write 16 caps-count 0 :le)
           +hidp-status-success+)
          (t (let ((want (mem-read 16 caps-count :le)))
               (declare (type u32 want))
               (cond ((or (= caps 0) (< want 1))
                      (mem-write 16 caps-count 1 :le)
                      +hidp-status-buffer-too-small+)
                     (t (guest-zero caps 72)
                        (mem-write 16 caps 9 :le)          ; UsagePage = Button
                        (mem-write 8 (+ caps 2) 0)         ; ReportID
                        (mem-write 8 (+ caps 3) 0)         ; IsAlias
                        (mem-write 16 (+ caps 4) 2 :le)    ; BitField = Data|Var|Abs
                        (mem-write 16 (+ caps 6) 0 :le)    ; LinkCollection
                        (mem-write 16 (+ caps 8) 5 :le)    ; LinkUsage = Gamepad
                        (mem-write 16 (+ caps 10) 1 :le)   ; LinkUsagePage = Generic
                        (mem-write 8 (+ caps 12) 1)        ; IsRange = TRUE
                        (mem-write 16 (+ caps 56) 1 :le)   ; Range.UsageMin = 1
                        (mem-write 16 (+ caps 58) 16 :le)  ; Range.UsageMax = 16
                        (mem-write 16 (+ caps 68) 0 :le)   ; Range.DataIndexMin = 0
                        (mem-write 16 (+ caps 70) 15 :le)  ; Range.DataIndexMax = 15
                        (mem-write 16 caps-count 1 :le)
                        +hidp-status-success+)))))))

;; [WINESRC] dlls/hid/hidp.c, HidP_GetValueCaps: 6 axes (X, Y, Z, Rx, Ry, Rz), 72 bytes each
(defwin32-stdcall "HidP_GetValueCaps" :ret :i32 :args ((report-type :i32) (caps :addr) (caps-count :addr) (preparsed-data :addr)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-hidp_value_caps* win-ushort* win-phidp_preparsed_data)
  (let ((rt (wrap 32 report-type)))
    (declare (type u32 rt))
    (cond ((not (hid-valid-ppd-p preparsed-data)) +hidp-status-invalid-preparsed+)
          ((or (= caps-count 0) (> rt 2)) +hidp-status-invalid-report-type+)
          ((/= rt 0)
           (mem-write 16 caps-count 0 :le)
           +hidp-status-success+)
          (t (let ((want (mem-read 16 caps-count :le)))
               (declare (type u32 want))
               (cond ((= caps 0) (mem-write 16 caps-count 6 :le) +hidp-status-buffer-too-small+)
                     (t (let ((n (min want 6)))
                          (declare (type u32 n))
                          (dotimes (i n)
                            (let ((c (+ caps (* 72 i))))
                              (declare (type u64 c))
                              (guest-zero c 72)
                              (mem-write 16 c 1 :le)                  ; UsagePage = Generic Desktop
                              (mem-write 16 (+ c 4) 2 :le)            ; BitField
                              (mem-write 16 (+ c 8) 5 :le)            ; LinkUsage = Gamepad
                              (mem-write 16 (+ c 10) 1 :le)           ; LinkUsagePage = Generic
                              (mem-write 16 (+ c 26) 16 :le)          ; BitSize = 16
                              (mem-write 16 (+ c 28) 1 :le)           ; ReportCount = 1
                              (mem-write 32 (+ c 40) (wrap 32 -32768) :le) ; LogicalMin
                              (mem-write 32 (+ c 44) 32767 :le)       ; LogicalMax
                              (mem-write 16 (+ c 56) (+ #x30 i) :le)  ; NotRange.Usage (X..Rz)
                              (mem-write 16 (+ c 68) (+ 16 i) :le)))  ; NotRange.DataIndex
                          (mem-write 16 caps-count n :le)
                          +hidp-status-success+))))))))

;;; STUBS (tools/winspec): 27. A stub says its name at its first call and returns 0.
(defwin32-stub "HidD_GetConfiguration")
(defwin32-stdcall "HidD_GetIndexedString" :ret :u8 :args ((file :addr) (index :u32) (buffer :addr) (length :u32)) :win-ret win-boolean :win-args (win-handle win-ulong win-void* win-ulong))
(defwin32-stub "HidD_GetMsGenreDescriptor")
(defwin32-stdcall "HidD_GetPhysicalDescriptor" :ret :u8 :args ((file :addr) (buffer :addr) (buffer-len :u32)) :win-ret win-boolean :win-args (win-handle win-void* win-ulong))
(defwin32-stub "HidD_Hello")
(defwin32-stub "HidD_SetConfiguration")
(defwin32-stdcall "HidP_GetData" :ret :i32 :args ((report-type :i32) (data :addr) (data-len :addr) (preparsed-data :addr) (report-buf :addr) (report-len :u32)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-hidp_data* win-ulong* win-phidp_preparsed_data win-char* win-ulong))
(defwin32-stub "HidP_GetExtendedAttributes")
(defwin32-stdcall "HidP_GetLinkCollectionNodes" :ret :i32 :args ((nodes :addr) (nodes-len :addr) (preparsed-data :addr)) :win-ret win-ntstatus :win-args (win-hidp_link_collection_node* win-ulong* win-phidp_preparsed_data))
(defwin32-stdcall "HidP_GetScaledUsageValue" :ret :i32 :args ((report-type :i32) (usage-page :u16) (collection :u16) (usage :u16) (value :addr) (preparsed-data :addr) (report-buf :addr) (report-len :u32)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-usage win-ushort win-usage win-long* win-phidp_preparsed_data win-char* win-ulong))
(defwin32-stdcall "HidP_GetSpecificButtonCaps" :ret :i32 :args ((report-type :i32) (usage-page :u16) (collection :u16) (usage :u16) (caps :addr) (caps-count :addr) (preparsed-data :addr)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-usage win-ushort win-usage win-hidp_button_caps* win-ushort* win-phidp_preparsed_data))
(defwin32-stdcall "HidP_GetSpecificValueCaps" :ret :i32 :args ((report-type :i32) (usage-page :u16) (collection :u16) (usage :u16) (caps :addr) (caps-count :addr) (preparsed-data :addr)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-usage win-ushort win-usage win-hidp_value_caps* win-ushort* win-phidp_preparsed_data))
(defwin32-stdcall "HidP_GetUsageValue" :ret :i32 :args ((report-type :i32) (usage-page :u16) (collection :u16) (usage :u16) (value :addr) (preparsed-data :addr) (report-buf :addr) (report-len :u32)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-usage win-ushort win-usage win-ulong* win-phidp_preparsed_data win-char* win-ulong))
(defwin32-stdcall "HidP_GetUsageValueArray" :ret :i32 :args ((report-type :i32) (usage-page :u16) (collection :u16) (usage :u16) (value-buf :addr) (value-len :u16) (preparsed-data :addr) (report-buf :addr) (report-len :u32)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-usage win-ushort win-usage win-char* win-ushort win-phidp_preparsed_data win-char* win-ulong))
(defwin32-stdcall "HidP_GetUsages" :ret :i32 :args ((report-type :i32) (usage-page :u16) (collection :u16) (usages :addr) (usages-len :addr) (preparsed-data :addr) (report-buf :addr) (report-len :u32)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-usage win-ushort win-usage* win-ulong* win-phidp_preparsed_data win-char* win-ulong))
(defwin32-stdcall "HidP_GetUsagesEx" :ret :i32 :args ((report-type :i32) (collection :u16) (usages :addr) (usages-len :addr) (preparsed-data :addr) (report-buf :addr) (report-len :u32)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-ushort win-usage_and_page* win-ulong* win-phidp_preparsed_data win-char* win-ulong))
(defwin32-stdcall "HidP_InitializeReportForID" :ret :i32 :args ((report-type :i32) (report-id :u8) (preparsed-data :addr) (report-buf :addr) (report-len :u32)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-uchar win-phidp_preparsed_data win-char* win-ulong))
(defwin32-stdcall "HidP_MaxDataListLength" :ret :u32 :args ((report-type :i32) (preparsed-data :addr)) :win-ret win-ulong :win-args (win-hidp_report_type win-phidp_preparsed_data))
(defwin32-stdcall "HidP_MaxUsageListLength" :ret :u32 :args ((report-type :i32) (usage-page :u16) (preparsed-data :addr)) :win-ret win-ulong :win-args (win-hidp_report_type win-usage win-phidp_preparsed_data))
(defwin32-stdcall "HidP_SetData" :ret :i32 :args ((report-type :i32) (data :addr) (data-len :addr) (preparsed-data :addr) (report-buf :addr) (report-len :u32)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-hidp_data* win-ulong* win-phidp_preparsed_data win-char* win-ulong))
(defwin32-stdcall "HidP_SetScaledUsageValue" :ret :i32 :args ((report-type :i32) (usage-page :u16) (collection :u16) (usage :u16) (value :i32) (preparsed-data :addr) (report-buf :addr) (report-len :u32)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-usage win-ushort win-usage win-long win-phidp_preparsed_data win-char* win-ulong))
(defwin32-stdcall "HidP_SetUsageValue" :ret :i32 :args ((report-type :i32) (usage-page :u16) (collection :u16) (usage :u16) (value :u32) (preparsed-data :addr) (report-buf :addr) (report-len :u32)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-usage win-ushort win-usage win-ulong win-phidp_preparsed_data win-char* win-ulong))
(defwin32-stdcall "HidP_SetUsageValueArray" :ret :i32 :args ((report-type :i32) (usage-page :u16) (collection :u16) (usage :u16) (value-buf :addr) (value-len :u16) (preparsed-data :addr) (report-buf :addr) (report-len :u32)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-usage win-ushort win-usage win-char* win-ushort win-phidp_preparsed_data win-char* win-ulong))
(defwin32-stdcall "HidP_SetUsages" :ret :i32 :args ((report-type :i32) (usage-page :u16) (collection :u16) (usages :addr) (usage-count :addr) (preparsed-data :addr) (report-buf :addr) (report-len :u32)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-usage win-ushort win-usage* win-ulong* win-phidp_preparsed_data win-char* win-ulong))
(defwin32-stdcall "HidP_TranslateUsagesToI8042ScanCodes" :ret :i32 :args ((changed-usage-list :addr) (usage-list-length :u32) (key-action :i32) (modifier-state :addr) (insert-codes-procedure :addr) (insert-codes-context :addr)) :win-ret win-ntstatus :win-args (win-usage* win-ulong win-hidp_keyboard_direction win-hidp_keyboard_modifier_state* win-phidp_insert_scancodes win-void*))
(defwin32-stdcall "HidP_UnsetUsages" :ret :i32 :args ((report-type :i32) (usage-page :u16) (collection :u16) (usages :addr) (usage-count :addr) (preparsed-data :addr) (report-buf :addr) (report-len :u32)) :win-ret win-ntstatus :win-args (win-hidp_report_type win-usage win-ushort win-usage* win-ulong* win-phidp_preparsed_data win-char* win-ulong))
(defwin32-stub "HidP_UsageListDifference")
