;; HID's shared memory layout (src/sys/horizon/service/hidlay.lisp): each
;; size and offset with its name in ScarletNX's hid_layout.h, one a line.
;; hidlay.cmake compares this test's golden file with that header's #define
;; lines (the test horizon_hid_layout_scarletnx).
(in-package :sys.horizon.service)

(dolist (c *hid-layout*)
  (format t "~A 0x~(~X~)~%" (car c) (symbol-value (cdr c))))
(format t "~D values~%" (length *hid-layout*))
