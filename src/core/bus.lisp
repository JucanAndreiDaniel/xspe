;;;; bus.lisp - a machine's memory map under an ISA's loads, stores and fetches: one layer for every ISA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An ISA whose machines may have devices in the address space has a build
;;;; switch, XSPE_<ISA>_BUS (cmake/switch.cmake: mips-bus, hexagon-bus ...).
;;;; With it on, the ISA's files load its src/isa/<isa>/bus.lisp, which is
;;;; one DEFBUS form: the bus functions with the flat memory as their
;;;; default, and the ISA's memory declared again with that bus (core's MEM
;;;; and SET-MEM then call them, mem.lisp DEFMEM :bus). A build with the
;;;; switch off loads no such file: its accesses are the flat memory's,
;;;; inline, and pay nothing for the bus.
;;;;
;;;;   (defbus PREFIX STATE &key order addr-width sizes fetch peek lanes pairs
;;;;                             addr-mask space args addr-arg defmem bus)
;;;;
;;;;   PREFIX-readN (a) -> the N-bit value in ORDER     N in SIZES
;;;;   PREFIX-writeN (a v) -> nil
;;;;   PREFIX-fetchF (a) -> the instruction word         F = FETCH, when given: the F-bit read
;;;;                                                     until the machine tells them apart
;;;;   PREFIX-peekP (a) -> the P-bit value               P = PEEK, when given: the flat memory,
;;;;                                                     no bus cycle and no effect (a decoder's
;;;;                                                     look-ahead: the 6502's, the 680x0's)
;;;;
;;;; ORDER is the ISA's byte order, a keyword or a model form (expanded with
;;;; STATE's ISA in scope); ADDR-WIDTH the address's width as DEFMEM's;
;;;; LANES (:sizes (8 16) :shift MACRO) makes the writes of those sizes take
;;;; the CPU's data lines, a 32-bit word, of which memory takes the access's
;;;; lanes, (ldb (byte N (MACRO N/8 a)) lines) (the MIPS models' SB and SH,
;;;; src/isa/mips/state.lisp SET-MEM-LANES); BUS is DEFMEM's :bus value
;;;; (default PREFIX; a model form when the prefix depends on the model, as
;;;; the VR4300's data cache). The functions are declared notinline: the
;;;; machine's own definitions, loaded later, are the ones ECL calls and
;;;; ctil lowers (docs/lisp.md, "Packages"). The flat path's variants:
;;;;
;;;;   :pairs (N ..)    an N-bit access is two N/2-bit ones through the bus,
;;;;                    the low half at A in a little-endian ORDER (IA-32's
;;;;                    128-bit SSE and FXSAVE accesses): a machine defines
;;;;                    the halves only
;;;;   :addr-mask M     the flat memory at (logand a M) (the Z80's and the
;;;;                    GBSM83's 16-bit space)
;;;;   :space BITS      the core's wide space at A's low BITS bits (the A57's
;;;;                    39-bit physical space)
;;;;   :args ((x type) ..) parameters after the address that the flat memory
;;;;                    does not read (A64's Security attribute NS); :addr-arg
;;;;                    names the address's parameter (default A)
;;;;   :defmem nil      no DEFMEM: the ISA's memory calls these itself (A64's
;;;;                    translation, mmu.lisp)
;;;;
;;;; Each ISA keeps the rest of its machine interface beside the DEFBUS
;;;; form, by hand (an internal cycle, an interrupt acknowledge, I/O ports).
;;;;
;;;; A machine defines the functions again, by hand (the PS1's
;;;; src/sys/ps1/bus.lisp: mirrors, bus errors, lanes, a cost a word) or
;;;; from its map, declared once, DEFBUSMAP (src/core/busmap.lisp: a file of
;;;; its own, so that no plan search reads it),
;;;;
;;;; and the build decides how a device access reaches the device: the
;;;; MMIO mechanism (below), per guest/host pair.
;;;;
;;;; ---- the window inline ------------------------------------------------------------------
;;;;
;;;; A kit is built for one machine (src/sys/<machine>/machine.cmake), so
;;;; its map is a build-time constant. ctil lowers a function after every
;;;; file of the build is loaded, and expands its macros then (docs/ctil.md):
;;;; the ISA's MEM and SET-MEM, though written before the machine's files,
;;;; expand with the machine's DEFBUSMAP known. Through a bus whose map is
;;;; known an access is (mem.lisp BUS-ACCESS-FORM)
;;;;
;;;;   (let ((a (wrap 32 A)))
;;;;     (if (< (wrap 32 (- a LO)) SPAN)      ; the window of all the devices
;;;;         (PREFIX-readN a)                ; the bus function: the devices' decode
;;;;         (mem-read N a ORDER)))          ; RAM: the flat memory, no call
;;;;
;;;; and the solver (BUS-DECODE-STRATEGY) chooses between keeping the decode
;;;; in the bus function (:window) and inlining the whole device dispatch
;;;; (:inline) by pricing both under the build's CPU cost model (*COST-CPU*,
;;;; else GENERIC-CPU): one device always inlines (its range is the window,
;;;; adding no compare), while a larger map inlines when the expected bus-call
;;;; savings over its devices' :share outweigh the per-site decode footprint
;;;; on the host's frontend. The result is the same as the call's: the bus
;;;; function compares the same window. An expansion before the map is known
;;;; (ECL compiles each file as it loads) is the call, with the same result;
;;;; a bus whose machine defines its functions by hand has no map, and its
;;;; accesses stay calls.
;;;;
;;;; ---- the MMIO mechanism: a call an access, or a host fault -----------------------------
;;;;
;;;; Two ways for a guest's access to reach a device:
;;;;
;;;;   :call   every load and store compares the address with the window of
;;;;           the map's devices in place ("The window inline"), and inside
;;;;           it calls the bus function, which compares each device's
;;;;           range and calls the device. Every access pays the window's
;;;;           compare, a device access the call too.
;;;;   :fault  the bus functions are the flat memory's, inline; the device
;;;;           pages are host memory mapped with no access (PROT_NONE), so
;;;;           an access to one faults on the host, and the fault handler
;;;;           decodes the faulting host instruction, calls the device
;;;;           through the map and resumes after the instruction. RAM pays
;;;;           nothing; a device access pays the fault.
;;;;
;;;; Which one a build uses is not the machine's choice: the machine
;;;; declares its map once (DEFBUSMAP), and BUS-MMIO-MECHANISM chooses at
;;;; build time from the pair's costs:
;;;;
;;;;   :fault when the pair can fault (DEFBUS-FAULT-HOST) and
;;;;          fault-units * share < call-units * 1000000
;;;;   :call  otherwise
;;;;
;;;; SHARE is the devices' accesses per million of the guest's memory
;;;; accesses (DEFBUSMAP's :share, summed; a machine's estimate from its
;;;; runs), CALL-UNITS the bus call's price on the host (a call, a return
;;;; and the window's compare: BUS-CALL-UNITS), FAULT-UNITS the pair's
;;;; measured fault round trip in the same units.
;;;;
;;;; No host of this tree can fault yet: no resolute installs a SIGSEGV or
;;;; SIGBUS handler, none maps guest pages PROT_NONE, and no recompiler or
;;;; interpreter can resume a guest access after a host fault. A pair that
;;;; could would declare (DEFBUS-FAULT-HOST guest host :units N) and need:
;;;;   1. the resolute: device pages of the flat memory mapped PROT_NONE at
;;;;      start (the map's ranges, a table the handler reads), a
;;;;      sigaction(SIGSEGV/SIGBUS, SA_SIGINFO) handler;
;;;;   2. the handler: the faulting address (si_addr) minus the memory's
;;;;      base to the guest physical address, the device found in the map's
;;;;      table, the host instruction at the context's pc decoded (its
;;;;      width, direction and register: the handful of load and store forms
;;;;      the interpreter's or the recompiler's tiles emit for MEM and
;;;;      SET-MEM, known at build time), the device's RFN or WFN called, the
;;;;      register written, the pc stepped past the instruction;
;;;;   3. the order of the guest's effects: a device write that raises an
;;;;      interrupt is seen at the next packet as with :call, as the
;;;;      handler returns before the guest's next instruction.
;;;; Until then every pair is :call (bus-mmio-mechanism).
;;;;
;;;; Measured on the build machine (an i5-9400, FreeBSD 15.1, clang 19, 2026-12-09):
;;;; a load from a PROT_NONE page answered by a SIGSEGV handler that sets
;;;; the register and steps rip, 1135 ns the round trip; a call of a bus
;;;; function that compares the window and returns, 0.9 ns more than the
;;;; flat load. So :fault pays when the devices take fewer than about 800
;;;; of a million accesses: a recompiler's pair whose devices are rare. In
;;;; the Hexagon interpreter (src/sys/adsp, 227 ns a packet) the bus with
;;;; the DSPs' map cost 3.9% on a loop of loads and stores with every
;;;; access a call (about 7 ns an access, far more than the call alone: the
;;;; C compiler's code around the call); with the window inline it costs
;;;; nothing measurable (2.80 s with the bus and without it, 12 million
;;;; packets, docs/bus.md "Measurements"). The devices' share is near 0, so
;;;; the fault would win only by the window's compare once a host can take
;;;; it.

(in-package :core)

;;; ---- an ISA's bus: DEFBUS ---------------------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun bus-size-type (n) (ecase n (8 'u8) (16 'u16) (32 'u32) (64 'u64) (128 'u128)))

  (defun bus-names (prefix dir sizes)
    (mapcar (lambda (n) (bus-fn prefix dir n)) sizes)))

(defmacro defbus (prefix state &key (order :be) (addr-width 32) (sizes '(8 16 32 64)) fetch peek lanes pairs
                                    addr-mask space args addr-arg (defmem t) (bus nil bus-p))
  "the bus functions of the ISA of state type STATE, PREFIX-readN, PREFIX-writeN (N in SIZES),
   PREFIX-fetchF (F = FETCH) and PREFIX-peekP (P = PEEK), with the flat memory in ORDER as their
   default, and the ISA's memory declared again with the bus (DEFMEM :bus BUS, default PREFIX;
   none with :defmem nil)"
  (let* ((atype (if (> addr-width 32) 'u64 'u32))
         ;; the parameters in the ISA's package, as its hand-written functions had them
         (pkg (symbol-package prefix))
         (a (or addr-arg (intern "A" pkg))) (v (intern "V" pkg)) (lines (intern "LINES" pkg))
         (lane-sizes (getf lanes :sizes)) (shift (getf lanes :shift))
         (fetch-fn (when fetch (bus-fn prefix "FETCH" fetch)))
         (peek-fn (when peek (bus-fn prefix "PEEK" peek)))
         (single (remove-if (lambda (n) (member n pairs)) sizes))
         (flat (append (when space (list :space space)) (when addr-mask (list :addr-mask addr-mask))
                       (when lane-sizes (list :lanes lane-sizes))))
         (arg-names (mapcar #'first args))
         (arg-decls (append (mapcar (lambda (x) `(type ,(second x) ,(first x))) args)
                            (when args `((ignore ,@arg-names))))))
    (when (and lane-sizes (not shift)) (error "DEFBUS ~S: :lanes ~S needs a :shift" prefix lanes))
    (when (and space addr-mask) (error "DEFBUS ~S: :space and :addr-mask both" prefix))
    (dolist (n pairs)
      (unless (and (member n sizes) (member (/ n 2) sizes) (not (member n lane-sizes)))
        (error "DEFBUS ~S: the pair ~D needs ~D and ~D in :sizes ~S, and no lanes" prefix n n (/ n 2) sizes))
      (unless (keywordp order) (error "DEFBUS ~S: :pairs needs a keyword :order, not ~S" prefix order)))
    (when (and args (or fetch peek lanes pairs))
      (error "DEFBUS ~S: :args ~S with :fetch, :peek, :lanes or :pairs" prefix args))
    `(progn
       (declaim (notinline ,@(when fetch-fn (list fetch-fn))
                           ,@(bus-names prefix "READ" single) ,@(bus-names prefix "WRITE" single)
                           ,@(when peek-fn (list peek-fn))))
       ,@(loop for n in single
               collect `(defun ,(bus-fn prefix "READ" n) (,a ,@arg-names)
                          (declare (type ,atype ,a) ,@arg-decls)
                          (with-isa (,state) ,(bus-flat-form flat n a order))))
       ,@(when fetch-fn
           `((defun ,fetch-fn (,a) (declare (type ,atype ,a)) (,(bus-fn prefix "READ" fetch) ,a))))
       ;; a peek: the flat memory itself, not the read (a machine's read has effects, a peek none)
       ,@(when peek-fn
           `((defun ,peek-fn (,a) (declare (type ,atype ,a)) (with-isa (,state) ,(bus-flat-form flat peek a order)))))
       ,@(loop for n in single
               collect (if (member n lane-sizes)
                           `(defun ,(bus-fn prefix "WRITE" n) (,a ,lines)
                              (declare (type ,atype ,a ,lines))
                              (with-isa (,state)
                                ,(bus-flat-form flat n a order `(ldb (byte ,n (,shift ,(floor n 8) ,a)) ,lines)))
                              nil)
                           `(defun ,(bus-fn prefix "WRITE" n) (,a ,@arg-names ,v)
                              (declare (type ,atype ,a) ,@arg-decls (type ,(bus-size-type n) ,v))
                              (with-isa (,state) ,(bus-flat-form flat n a order v))
                              nil)))
       ;; a pair: two accesses of half the size through the bus (a machine defines the halves only),
       ;; the low half at the lower address in a little-endian ORDER, the high half there in a big-endian one
       ,@(loop for n in pairs
               for h = (/ n 2)
               for le = (eq (mem-order-key order nil) :le)
               for next = `(wrap ,(max 32 addr-width) (+ ,a ,(floor h 8)))
               for lo-at = (if le a next) for hi-at = (if le next a)
               append `((defun ,(bus-fn prefix "READ" n) (,a)
                          (declare (type ,atype ,a))
                          (logior (,(bus-fn prefix "READ" h) ,lo-at) (ash (,(bus-fn prefix "READ" h) ,hi-at) ,h)))
                        (defun ,(bus-fn prefix "WRITE" n) (,a ,v)
                          (declare (type ,atype ,a) (type (unsigned-byte ,n) ,v))
                          ,@(if le
                                `((,(bus-fn prefix "WRITE" h) ,a (wrap ,h ,v))
                                  (,(bus-fn prefix "WRITE" h) ,next (bit-field ,v ,h ,h)))
                                `((,(bus-fn prefix "WRITE" h) ,a (bit-field ,v ,h ,h))
                                  (,(bus-fn prefix "WRITE" h) ,next (wrap ,h ,v))))
                          nil)))
       ,@(when defmem
           `((defmem ,state :order ,order :addr-width ,addr-width :bus ,(if bus-p bus prefix))))
       ;; each read's width, on its name: a machine defines the function again, the width stays (isel's
       ;; UWIDTH reads it: DECLARED-CALL-WIDTH, analysis.lisp)
       (eval-when (:compile-toplevel :load-toplevel :execute)
         ,@(loop for n in (append single pairs)
                 collect `(setf (get ',(bus-fn prefix "READ" n) :bus-read-bits) ,n))
         ,@(when fetch-fn `((setf (get ',fetch-fn :bus-read-bits) ,fetch))))
       ;; the flat path, for a machine's map (DEFBUSMAP) and the accesses' inline window
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (when (gethash ',state *mems*)
           (setf (getf (gethash ',state *mems*) :busflat) ',flat))))))

;;; ---- the MMIO mechanism and inline-decode pricing -----------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(bus-decode-cost bus-decode-strategy))

  (defvar *bus-fault-hosts* nil
    "the (guest host units) of the pairs that can take a device access as a host fault (DEFBUS-FAULT-HOST)")

  (defun bus-build-host ()
    "the build's CPU host (its build model's :rec-host), else the active CPU cost
     model's :isa (cost-model key namespace), or the first registered host ABI key
     from ABI-HOSTS (recompiler :host-key namespace, which may differ from a cost
     model's :isa key) when no build model or non-generic CPU cost model is loaded"
    (or (getf (find-model 'build nil) :rec-host)
        (and *cost-cpu*
             (let ((m (find-cost-model *cost-cpu* nil)))
               (and m (not (eq (costm-isa m) :generic)) (costm-isa m))))
        (and (fboundp 'abi-hosts) (first (abi-hosts)))))

  (defun bus-cost-model (&optional model)
    "the CPU cost model used to price bus dispatch: MODEL, the build's *COST-CPU*, or GENERIC-CPU"
    (find-cost-model (or model *cost-cpu* 'generic-cpu)))

  (defun bus-class-units (model class &optional alt-class)
    "cost units (docs/cost.md: 1000 per cycle of reciprocal throughput + latency) of CLASS
     (or ALT-CLASS) on MODEL, falling back to GENERIC-CPU when MODEL lacks the class"
    (let* ((m (bus-cost-model model))
           (e (or (cost-class-entry m class)
                  (and alt-class (cost-class-entry m alt-class))
                  (let ((g (find-cost-model 'generic-cpu nil)))
                    (and g (or (cost-class-entry g class)
                               (and alt-class (cost-class-entry g alt-class))))))))
      (or (cost-units e) 1000)))

  (defun bus-range-check-units (model base)
    "cost units of one range test (bus-in-range-form a BASE size) on MODEL:
     subtract (omitted when BASE is 0), compare, and conditional branch (macro-fused when MODEL supports it)"
    (let* ((m (bus-cost-model model))
           (alu (bus-class-units m :alu))
           (br (bus-class-units m :branch :br))
           (fused (getf (costm-props m) :macro-fusion nil)))
      (+ (if (= base 0) 0 alu)
         (if fused br (+ alu br)))))

  (defun bus-frontend-capacity (model)
    "effective decoded-stream / uop capacity of MODEL's frontend in uops, derived from its
     declarative microarchitectural properties (:uop-cache-size, :rob-entries/:rob, :l1i-size)"
    (let* ((m (bus-cost-model model))
           (props (costm-props m))
           (uop-cache (getf props :uop-cache-size nil))
           (rob (or (getf props :rob-entries nil) (getf props :rob nil)))
           (l1i (getf props :l1i-size nil)))
      (cond ((and (numberp uop-cache) (plusp uop-cache)) (round uop-cache))
            ((and (numberp rob) (plusp rob)) (* 8 (round rob)))
            ((and (numberp l1i) (plusp l1i)) (max 1 (floor (round l1i) 16)))
            (t 1024))))

  (defun bus-refill-units (model)
    "frontend / cache refill penalty of MODEL in cost units (1000 per cycle), from :load-use-latency
     or the :load class latency"
    (let* ((m (bus-cost-model model))
           (lu (getf (costm-props m) :load-use-latency nil))
           (le (or (cost-class-entry m :load)
                   (let ((g (find-cost-model 'generic-cpu nil)))
                     (and g (cost-class-entry g :load))))))
      (* 1000 (max 1 (round (or (and (numberp lu) (plusp lu) lu)
                                (and le (cost-lat le))
                                4))))))

  (defun bus-call-overhead-units (&optional model)
    "cost units of calling and returning from a non-inline bus function on MODEL:
     push return address (:store), taken call branch (:branch + :taken-branch-penalty),
     pop return address (:load), taken return branch (:branch + :taken-branch-penalty)"
    (let* ((m (bus-cost-model model))
           (store (bus-class-units m :store))
           (load (bus-class-units m :load))
           (br (bus-class-units m :branch :br))
           (taken (* 1000 (or (getf (costm-props m) :taken-branch-penalty nil) 0))))
      (+ store load (* 2 (+ br taken)))))

  (defun bus-decode-cost (devices strategy &key model addr-mask)
    "price STRATEGY (:window or :inline) for a DEFBUSMAP's DEVICES under CPU cost model MODEL
     (default *COST-CPU*, else GENERIC-CPU), in cost units per 1,000,000 memory accesses.
     :window keeps only the device-window check inline and calls the bus function on a hit
     (paying call/return overhead plus the bus function's window re-check on each device access).
     :inline emits the full device dispatch inline at each access site (avoiding the bus call on
     device accesses, while adding D>1 cold compare+call clauses to the frontend footprint at
     every access site)."
    (let* ((m (bus-cost-model model))
           (props (costm-props m))
           (devs (remove-if #'bus-ram-p devices))
           (ndevs (length devs)))
      (when (zerop ndevs)
        (return-from bus-decode-cost 0))
      (multiple-value-bind (lo span) (bus-window devices)
        (let* ((hi (+ lo span))
               (full-win (bus-full-window-p devices addr-mask))
               (rams (remove-if-not (lambda (d)
                                      (and (bus-ram-p d) (< (second d) hi) (> (+ (second d) (third d)) lo)))
                                    devices))
               (share (min 1000000
                           (max 0 (reduce #'+ devs :key (lambda (d) (getf (cdddr d) :share 0))))))
               (win-outer (if full-win 0 (bus-range-check-units m lo)))
               (win-rams (reduce #'+ rams :key (lambda (r) (bus-range-check-units m (second r)))
                                 :initial-value 0))
               (win-full (+ win-outer win-rams))
               (decode-walk
                 (if (<= ndevs 1)
                     0
                     (let ((cum 0) (weighted 0) (unweighted 0))
                       (dolist (d devs)
                         (incf cum (bus-range-check-units m (second d)))
                         (incf unweighted cum)
                         (incf weighted (* (max 0 (getf (cdddr d) :share 0)) cum)))
                       (if (plusp share)
                           (round weighted share)
                           (round unweighted ndevs))))))
          (ecase strategy
            (:window
             (+ (* 1000000 win-outer)
                (* share (+ win-rams (bus-call-overhead-units m) win-full decode-walk))))
            (:inline
             (let* ((fused (getf props :macro-fusion nil))
                    ;; for 1 device, bus-dispatch-form emits no cond (0 extra uops over :window's call);
                    ;; for D > 1 devices, each clause adds its range test + offset/call uops, minus
                    ;; :window's single bus call (2 uops), plus the duplicated flat fallback (2 uops)
                    (extra-uops
                      (if (<= ndevs 1)
                          0
                          (let ((clause-uops 0))
                            (dolist (d devs)
                              (incf clause-uops
                                    (+ (if (= (second d) 0) 0 1)
                                       (if fused 1 2)
                                       2)))
                            clause-uops)))
                    (site-units (if (zerop extra-uops)
                                    0
                                    (round (* 1000000 extra-uops (bus-refill-units m))
                                           (bus-frontend-capacity m)))))
               (+ (* 1000000 win-outer)
                  site-units
                  (* share (+ win-rams decode-walk))))))))))

  (defun bus-decode-strategy (devices &key model addr-mask)
    "choose :inline or :window for DEVICES under CPU cost model MODEL (default *COST-CPU*, else
     GENERIC-CPU) by pricing both with BUS-DECODE-COST. Returns (values strategy window-cost inline-cost)."
    (let* ((win (bus-decode-cost devices :window :model model :addr-mask addr-mask))
           (inl (bus-decode-cost devices :inline :model model :addr-mask addr-mask)))
      (values (if (<= inl win) :inline :window) win inl)))

  (defun bus-call-units (ndevices)
    "a RAM access's price through the bus in cost units (docs/cost.md: 1000 a cycle of
     throughput): the window's subtract, compare and branch, a cycle each, in place (\"The
     window inline\"); the call and the devices' compares (NDEVICES) only device accesses pay"
    (declare (ignore ndevices))
    (* 3 1000))

  (defun bus-mmio-mechanism (guest &key (host (bus-build-host)) (share 0) (ndevices 1))
    "the MMIO mechanism of GUEST's accesses on HOST: :fault when the pair can fault and the faults of
     SHARE device accesses a million cost less than a million bus calls, else :call"
    (let ((f (find-if (lambda (e) (and (eq (first e) guest) (eq (second e) host))) *bus-fault-hosts*)))
      (if (and f (< (* (third f) share) (* (bus-call-units ndevices) 1000000)))
          :fault
          :call))))

(defmacro defbus-fault-host (guest host &key units)
  "declare that GUEST's accesses on HOST can reach a device through a host fault (bus.lisp, \"The
   MMIO mechanism\"), a round trip of UNITS"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (push (list ',guest ',host ,units) *bus-fault-hosts*)
     ',guest))
