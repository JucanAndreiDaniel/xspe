;; hidpad.lisp - the PS2 DualShock 2's solve onto the abstract HID state (src/os/ps2/iop/iop.lisp PS2-PAD),
;; and its button transform proved against its rule and against the mapping before the state: tests/lib/hidprove.lisp
(in-package :sys.ps2)

(lib::hid-check-pad 'ps2-pad '(logand b #xFFFF))
