;;;; devreg.lisp - a device's registers, each declared once: its storage, reset, decode, and a table for who asks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; For registers that a processor reaches at an address. A register that arrives as a word of a command stream
;;;; (GX, the RSX) is an instruction and stays one.
;;;;
;;;;   (defdevice NAME            ; one of a name in a package: a second is refused. Another package may have its own
;;;;     :size BYTES              ; the window, a power of two: an address is taken modulo it
;;;;     :width 32                ; or 8, 16 or 64: what the bus gives in one access, and each register's width (a "word" below)
;;;;     :order :be               ; or :le: which byte of a word is at its lowest address, for :PARTS (below)
;;;;     :lanes t                 ; a write has a mask of the bits written (nil: it is always the whole word); :both: a read
;;;;                              ; too, of the bits asked for, and the reader is (NAME-READ off mask)
;;;;     :ports t                 ; an offset is a port: registers may lie at any byte, and an access of SIZE bytes goes whole
;;;;                              ; to the one at its first byte. The reader is (NAME-READ off size), cut to SIZE bytes, the
;;;;                              ; writer (NAME-WRITE off size word); no :lanes and no :parts. The bodies see SIZE
;;;;     :aligned t               ; a word at an offset inside a word has no register (without it: that word's); an access of
;;;;                              ; a part of a word (:PARTS) goes to the word that it lies in, OFF that word's in the bodies
;;;;     :with ((NAME TYPE) ...)  ; what the reader and the writer take besides, after the instance (a DMA controller, the
;;;;                              ; time): the bodies call it NAME
;;;;     :state (STRUCT VAR)      ; the registers are slots of STRUCT, VAR the instance in the bodies; without it: globals
;;;;                              ; (STRUCT VAR :declared t): a DEFSTRUCT elsewhere has these slots, among others
;;;;     :include DEVICE          ; a derived device (it needs :state): DEVICE's registers and its own
;;;;     :rest FORM               ; what an offset with no register, and a :wo register, read (0); OFF is the offset
;;;;     :rest-write (FORM ...)   ; what a write of V at an offset with no register does (nothing); on a device with
;;;;                              ; :lanes, MASK is the bits that the write names (without :lanes it is refused)
;;;;     :rest-moves t)           ; and that moves with time (:moves, below)
;;;;
;;;;   (defdevreg DEVICE NAME OFFSET     ; or (OFFSET :count N :stride BYTES): NAME takes an index, I in the bodies
;;;;                              ; or (OFFSET :count (N M ...) :stride (S T ...)): the row of N, M times T bytes apart, and so
;;;;                              ; on (the channels of the operators of a sound chip's halves). I counts through all of
;;;;                              ; them, I0 is the number in the row, I1 the row's, I2 ...
;;;;     :reset V
;;;;     :var NAME                ; the global that keeps it, made here as *DEVICE-NAME* is without this
;;;;     :place FORM              ; it is kept in a place that is declared elsewhere: half of a wider counter, an element of
;;;;                              ; an array. Nothing is made for it, and a reset sets it only where :reset is written
;;;;     :when FORM               ; it is at its offset only while FORM holds (a bit of another register that selects two
;;;;                              ; sets); then the next one declared there answers
;;;;     :sizes (BYTES ...)       ; it answers accesses of these sizes alone (:ports); else the next one there, or :rest
;;;;     :keep MASK               ; the bits that a write stores, the others read 0; without it: all, or what :fields says
;;;;     :access :rw              ; or :ro (a write stores nothing, the device does), :wo; a :ro and a :wo register may
;;;;                              ; have the same offset
;;;;     :ones MASK               ; bits that nobody drives and that read 1
;;;;     :slot t                  ; it keeps a value though nothing above says so (a :ro register with a :read of its own)
;;;;     :fields ((NAME LOW [WIDTH [KIND ...]]) ...)
;;;;     :read FORM               ; the value read, in place of the stored one
;;;;     :read-acts t             ; a read changes something (a semaphore, a FIFO). Without it a read is taken to change nothing
;;;;     :moves t                 ; what is read moves with time alone, with no access and no event between (a clock, the bytes
;;;;                              ; left of a sound), computed by :read or stored by the device's own step (a count
;;;;                              ; that goes down). Without it the value stands still until one of the two
;;;;     :write (FORM ...)        ; what a write does, after the value is stored
;;;;     :replaces t)             ; the register of this name that the included device has
;;;;
;;;;   (define-device-access DEVICE      ; after the last register: storage, NAME-REGISTERS-RESET, NAME-READ, NAME-WRITE
;;;;     :read NAME :write NAME :reset NAME       ; other names for them
;;;;     :parts (READ WRITE))                     ; and (READ off bytes), (WRITE off bytes v): an access of a part of a
;;;;                                              ; word, or of a whole one. This is what a line of DEFBUSMAP calls.
;;;;                                              ; One that would pass the word's end is at the last place where it fits;
;;;;                                              ; with :aligned each drops the offset's bits below its own size
;;;;
;;;; A device whose registers are reached through an index register and a data register is two: the inner one is declared as
;;;; any other, its offsets the indices, and the data register's :read and :write call it.
;;;;
;;;; A field's KIND says what is no plain storage:
;;;;
;;;;   none              stored by a write
;;;;   :ro               stored, by the device alone
;;;;   :w1c              stored; a 1 written clears the bit
;;;;   :w1s              stored; a 1 written sets the bit
;;;;   :w1t              stored; a 1 written turns the bit over
;;;;   :w0c              stored; a 0 written clears the bit, a 1 leaves it
;;;;   :clear-by BIT     stored; field bit K is cleared by a 1 at BIT + K
;;;;   :clear-set BIT [BOTH]   stored; field bit K is cleared by a 1 at BIT + 2K and set by a 1 at BIT + 2K + 1. When both are 1
;;;;                     it is set; with BOTH :keep it stays as it was
;;;;   :is FORM          FORM's number, computed at each read; nothing is stored
;;;;   :act (FORM ...)   a 1 written runs the forms; nothing is stored, and the bit reads as another field's or 0
;;;;
;;;; In a body, OFF is the offset as the access gave it, and with :lanes MASK the bits written: a register that a narrow
;;;; processor writes in two halves acts on the one that comes last. V is the word written, the bits outside the mask from the register before; OLD is the register before;
;;;; WRITTEN is the word with the bits outside the mask 0. What a 1 does (:w1c, :w1s, :w1t, :clear-by, :clear-set, :act) goes by WRITTEN: a
;;;; byte written beside a bit that is 1 does not write it. The order is fixed: the store, the :act fields from bit 0 up,
;;;; then :write.
;;;;
;;;;   (devreg DEVICE NAME [INDEX])          the register as a place
;;;;   (devfield DEVICE NAME FIELD [INDEX])  a stored field of it, read
;;;;   (set-devfield DEVICE NAME FIELD VALUE [INDEX])
;;;;
;;;; so that no other code names an offset or a bit's number. A derived device that gives a register a name that its
;;;; included device has must say :REPLACES, and one that says it must find such a register: a slip is an error.
;;;;
;;;; (DEVICE-REGISTERS 'NAME) is the table at compile time, for a test (tests/core/devsweep.lisp), a trace, or a recompiler,
;;;; which stores into a register itself where DEVREG-PLAIN-STORE says that a write does nothing else. DEVREG-READ-CHANGES-P
;;;; says whether a read does something, DEVREG-MOVES-P whether the value moves with time: where neither is so, a loop that only
;;;; waits for a register may wait for the next event, and a copy of it made before stays right until then.
;;;;
;;;;   (define-quiet-reads NAME (DEVICE BASE BYTES) ...)     where each device's window is, repeated over BYTES from BASE:
;;;;                                    (NAME address) -> 1 where a read changes nothing and what it gives stands still
;;;;
;;;; Not built: a register narrower or wider than its device's word.

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(defdevice defdevreg define-device-access define-quiet-reads devreg devfield set-devfield device-registers devreg-plain-store devreg-read-changes-p devreg-moves-p devreg-place))

  (defvar *devices* nil "((NAME . plist) ...): DEFDEVICE's options, :REGS the registers in offset order")

  (defun device-package (entry) (getf (cdr entry) :package))

  (defun device-entry (name)
    "the device NAME; where several packages have one, the one that was declared by this very symbol (*PACKAGE* says nothing:
a function's macros may be expanded when it is first called)"
    (let* ((all (remove-if-not (lambda (d) (same-name-p (car d) name)) *devices*))
           (own (if (rest all) (remove-if-not (lambda (d) (eq (car d) name)) all) all)))
      (cond ((null all) (error "no device ~A is declared (DEFDEVICE); there are ~{~A~^, ~}" name (mapcar #'car *devices*)))
            ((and own (null (rest own))) (first own))
            (t (error "the device ~A is declared in the packages ~{~A~^, ~}, and the name does not say which one" name (mapcar #'device-package all))))))

  (defun device-registers (name)
    "the registers of the device NAME in the order of their offsets, a plist each"
    (getf (cdr (device-entry name)) :regs))

  (defun device-register (device name)
    (or (find name (device-registers device) :key (lambda (r) (getf r :name)) :test #'same-name-p)
        (error "the device ~A has no register ~A; it has ~{~A~^, ~}" device name
               (mapcar (lambda (r) (getf r :name)) (device-registers device)))))

  (defun word-mask (width) (- (ash 1 width) 1))

  (defun word-type (width) (ecase width (8 'u8) (16 'u16) (32 'u32) (64 'u64)))

  (defun device-width (name) (getf (cdr (device-entry name)) :width))

  (defun device-unit (name)
    "the bytes from one offset to the next"
    (getf (cdr (device-entry name)) :unit))

  (defun with-names (form names)
    "FORM with each symbol that is called as one of NAMES, ((\"NAME\" . form) ...), whatever its package, replaced"
    (cond ((consp form) (cons (with-names (car form) names) (with-names (cdr form) names)))
          ((and form (symbolp form)) (let ((n (assoc (symbol-name form) names :test #'string=))) (if n (cdr n) form)))
          (t form)))

  (defun device-names-p (form name)
    "is a symbol called NAME in FORM, whatever its package?"
    (cond ((consp form) (or (device-names-p (car form) name) (device-names-p (cdr form) name)))
          (t (and form (symbolp form) (string= (symbol-name form) name)))))

  (defun device-declare (name options)
    (destructuring-bind (&key size (width 32) (order :be) lanes ports aligned with state include (rest 0) rest-write rest-moves) options
      (unless (and (integerp size) (= (logcount size) 1)) (error "defdevice ~A: :size ~X is no power of two" name size))
      (unless (member width '(8 16 32 64)) (error "defdevice ~A: :width ~S, and 8, 16, 32 and 64 are built" name width))
      (unless (member order '(:be :le)) (error "defdevice ~A: :order ~S is not :be or :le" name order))
      (unless (or (null state) (and (= (length state) 2) (every #'symbolp state)) (equal (cddr state) '(:declared t)))
        (error "defdevice ~A: :state ~S is not (STRUCT VAR) or (STRUCT VAR :declared t)" name state))
      (unless (member lanes '(nil t :both)) (error "defdevice ~A: :lanes ~S is not t or :both" name lanes))
      (when (and ports (or lanes aligned)) (error "defdevice ~A: :ports has no words, so no ~:[:aligned~;:lanes~]" name lanes))
      (dolist (w with)
        (unless (and (consp w) (= (length w) 2) (symbolp (first w))) (error "defdevice ~A: :with ~S is not (NAME TYPE)" name w))
        (when (member (symbol-name (first w)) '("OFF" "V" "OLD" "WRITTEN" "MASK" "SIZE" "I" "WORD" "AT" "BYTES" "SHIFT") :test #'string=)
          (error "defdevice ~A: :with ~A, and that is a name of the access's own" name (first w))))
      (unless (or lanes (not (device-names-p rest-write "MASK")))
        (error "defdevice ~A: :rest-write ~S names MASK, and a device without :lanes writes whole words" name rest-write))
      (when include
        (let ((base (cdr (device-entry include))))
          (unless (and state (getf base :state))
            (error "defdevice ~A :include ~A: both need :state, as one struct holds both devices' registers" name include))
          (unless (same-name-p (second state) (second (getf base :state)))
            (error "defdevice ~A: its bodies call the instance ~A, and ~A's call it ~A" name (second state) include
                   (second (getf base :state))))
          (unless (and (equal with (getf base :with)) (eq lanes (getf base :lanes)) (eq (null ports) (null (getf base :ports))))
            (error "defdevice ~A: :with, :lanes and :ports are not ~A's" name include))
          (unless (= width (getf base :width))
            (error "defdevice ~A: its words have ~D bits, and ~A's ~D" name width include (getf base :width)))))
      (let* ((old (find-if (lambda (d) (and (same-name-p (car d) name) (string= (device-package d) (package-name *package*)))) *devices*))
             (own (count-if (lambda (r) (same-name-p (getf r :owner) name)) (getf (cdr old) :regs))))
        ;; the same form evaluated once more has no register yet
        (when (and old (or (plusp own) (not (equal (getf (cdr old) :given) options))))
          (error "defdevice ~A: the package ~A has a device of this name already, of ~D bytes and with ~D registers of its own: the later one would take its place"
                 name (package-name *package*) (getf (cdr old) :size) own))
        (setq *devices* (remove old *devices*)))
      (setq *devices*
            (cons (list name :package (package-name *package*) :given options :size size :width width :order order :lanes lanes :state state
                        :ports ports :aligned aligned :with with :unit (if ports 1 (floor width 8))
                        :include include :rest rest :rest-write rest-write :rest-moves rest-moves
                        :regs (when include (copy-list (device-registers include))))
                  *devices*))
      name))

  ;; ---- a field: (NAME LOW WIDTH KIND ARGUMENT BOTH) -----------------------------------------------------------------

  (defun field-mask (f) (ash (- (ash 1 (third f)) 1) (second f)))

  (defun field-written (f)
    "the bits of a written word that the field F reads"
    (ecase (fourth f)
      ((nil :w1c :w1s :w1t :w0c :act) (field-mask f))
      ((:ro :is) 0)
      (:clear-by (ash (- (ash 1 (third f)) 1) (fifth f)))
      (:clear-set (ash (- (ash 1 (* 2 (third f))) 1) (fifth f)))))

  (defun fields-mask (r &rest kinds)
    (reduce #'logior (mapcar #'field-mask (remove-if-not (lambda (f) (member (fourth f) kinds)) (getf r :fields)))))

  (defun parse-field (where f word)
    (destructuring-bind (name low &optional (width 1) kind argument (both :set)) f
      (unless (and (integerp low) (integerp width) (< 0 width) (<= 0 low) (<= (+ low width) word))
        (error "~A: the field ~A is at bits ~A, width ~A, of a word of ~D" where name low width word))
      (unless (member kind '(nil :ro :w1c :w1s :w1t :w0c :clear-by :clear-set :is :act))
        (error "~A: the field ~A has the kind ~S; there are :ro, :w1c, :w1s, :w1t, :w0c, :clear-by, :clear-set, :is and :act" where name kind))
      (when (and (member kind '(:clear-by :clear-set))
                 (not (and (integerp argument) (<= 0 argument) (<= (+ argument (if (eq kind :clear-set) (* 2 width) width)) word))))
        (error "~A: the field ~A is changed by the bits from ~S of a word of ~D" where name argument word))
      (unless (or (eq both :set) (and (eq both :keep) (eq kind :clear-set)))
        (error "~A: the field ~A, both bits written: ~S is not :set or :keep of a :clear-set" where name both))
      (when (and (eq kind :act) (/= width 1)) (error "~A: the action ~A has ~D bits; an action is one" where name width))
      (list name low width kind argument both)))

  (defun check-fields (where fields)
    "two fields may share a bit when one of them is for the read and the other for the write"
    (flet ((clash (what mask)
             (loop for (f . more) on fields
                   do (dolist (g more)
                        (unless (= 0 (logand (funcall mask f) (funcall mask g)))
                          (error "~A: the fields ~A and ~A both ~A the bits ~X" where (first f) (first g) what
                                 (logand (funcall mask f) (funcall mask g))))))))
      (clash "read as" (lambda (f) (if (eq (fourth f) :act) 0 (field-mask f))))
      (clash "take" #'field-written)
      (loop for (f . more) on fields
            do (when (find (first f) more :key #'first :test #'same-name-p)
                 (error "~A: two fields are called ~A" where (first f))))))

  ;; ---- a register ---------------------------------------------------------------------------------------------------

  (defun reg-offsets (r)
    "where it is, in the order of its index: DIMS are ((COUNT STRIDE) ...), the row first"
    (loop for i below (getf r :count)
          collect (let ((at (getf r :offset)) (left i))
                    (loop for (n step) in (getf r :dims)
                          do (incf at (* step (mod left n))) (setq left (floor left n)))
                    at)))

  (defun reg-stored (r)
    "the bits that a write stores as they are written"
    (cond ((eq (getf r :access) :ro) 0)
          ((getf r :keep))
          ((getf r :fields) (fields-mask r nil))
          (t (word-mask (getf r :width)))))

  (defun reg-slot-p (r)
    "does the register keep something: a write's bits, or the device's?"
    (or (/= 0 (reg-stored r))
        (/= 0 (fields-mask r :ro :w1c :w1s :w1t :w0c :clear-by :clear-set))
        (getf r :slot)
        (getf r :place)
        (and (eq (getf r :access) :ro) (null (getf r :read)) (null (getf r :fields)))))

  (defun regs-share-p (x r)
    "may the registers X and R have the same offset: one is there only while its :when holds, or one is read and the other written?"
    (or (getf x :when) (getf r :when)
        (equal (sort (list (getf x :access) (getf r :access)) #'string<) '(:ro :wo))))

  (defun device-add-register (device name offset options)
    (destructuring-bind (&key (reset 0 reset-p) var (place nil place-p) when sizes ones keep (access :rw) slot fields (read nil read-p) read-acts moves
                           write replaces)
        options
      (let* ((d (device-entry device)) (where (format nil "defdevreg ~A ~A" device name))
             (regs (getf (cdr d) :regs)) (width (getf (cdr d) :width)) (unit (getf (cdr d) :unit)) (dims nil)
             (at (append (if (consp offset) offset (list offset)) (list :stride unit))))  ; the first :stride counts
        (destructuring-bind (base &key (count 1) stride) at
          (when (consp count)             ; rows of rows: the last count is of the whole
            (unless (and (consp stride) (= (length stride) (length count)) (every #'integerp count) (every #'integerp stride)
                         (every #'plusp count) (every #'plusp stride) (= 0 (mod (first stride) unit))
                         (loop for (n) on count for (s next) on stride
                               always (or (null next) (and (<= (* n s) next) (= 0 (mod next s))))))
              (error "~A: :count ~S :stride ~S are no rows, each a multiple of the one before and no shorter" where count stride))
            (setq dims (mapcar #'list count stride) count (reduce #'* count) stride (first stride)))
          (when (and dims (not (and (integerp base) (<= 0 base)
                                    (< (+ base (loop for (n s) in dims sum (* s (- n 1)))) (getf (cdr d) :size)))))
            (error "~A: its rows from ~S leave a window of ~X bytes" where base (getf (cdr d) :size)))
          (unless (and (integerp base) (<= 0 base) (= 0 (mod base unit)) (integerp count) (< 0 count) (integerp stride)
                       (< 0 stride) (= 0 (mod stride unit)) (or dims (< (+ base (* stride (- count 1))) (getf (cdr d) :size))))
            (error "~A: ~:[~S~;~X~] is no multiple of ~D in a window of ~X bytes" where (integerp offset) offset unit (getf (cdr d) :size)))
          (unless (member access '(:rw :ro :wo)) (error "~A: :access ~S is not :rw, :ro or :wo" where access))
          (when sizes
            (unless (and (getf (cdr d) :ports) (consp sizes) (null (set-difference sizes '(1 2 4 8))) (<= (reduce #'max sizes) (floor width 8)))
              (error "~A: :sizes ~S are some of 1, 2, 4 and 8 bytes, no more than its word, for a device with :ports" where sizes))
            (let* ((size (device-symbol device "SIZE")) (is (mapcar (lambda (n) `(= ,size ,n)) sizes)) (is (if (rest is) `(or ,@is) (first is))))
              (setq when (if when `(and ,is ,when) is))))
          (when (and var (or place-p (getf (cdr d) :state) (not (symbolp var))))
            (error "~A: :var ~S names the global made for it, so it goes with no :place and no :state" where var))
          (when (and place-p (null place)) (error "~A: :place is empty" where))
          (when (and ones (not (and (integerp ones) (<= 0 ones (word-mask width)))))
            (error "~A: :ones ~S is no mask of a word of ~D" where ones width))
          (when (and ones (or read-p (eq access :wo))) (error "~A: :ones is for the stored value and the fields, and :read or :wo is in their place" where))
          (when (and keep fields) (error "~A: :keep and :fields both say what a write stores" where))
          (when (and keep (eq access :ro)) (error "~A: :keep ~X, and a write to a :ro register stores nothing" where keep))
          (when (and read-acts (not read-p)) (error "~A: :read-acts, and no :read says what a read does" where))
          (when (and moves (eq access :wo)) (error "~A: :moves, and a :wo register reads the device's :rest (:rest-moves)" where))
          (when (and read-p (eq access :wo)) (error "~A: a :wo register reads the device's :rest, and here is :read" where))
          (let* ((fs (mapcar (lambda (f) (parse-field where f width)) fields))
                 (r (list :name name :owner (first d) :width width :offset base :count count :indexed (consp offset) :stride stride :dims (or dims (list (list count stride))) :unit unit
                          :var var :place place :when when :ones ones :resets (or reset-p (not place-p)) :reset reset :keep keep :access access :fields fs :read (when read-p (list read)) :read-acts read-acts :moves moves :write write
                          :slot slot
                          :given (list offset options)))
                 (old (find name regs :key (lambda (x) (getf x :name)) :test #'same-name-p)))
            (check-fields where fs)
            (cond ((and old (same-name-p (getf old :owner) (first d)) (not (equal (getf old :given) (getf r :given))))
                   (error "~A: the register is declared twice, and not alike" where))
                  ((and old (not replaces) (not (same-name-p (getf old :owner) (first d))))
                   (error "~A: the included device ~A has a register of this name; to change it say :replaces t" where
                          (getf old :owner)))
                  ((and replaces (null old))
                   (error "~A: :replaces, and the included device ~A has no register of this name" where
                          (or (getf (cdr d) :include) "(none)"))))
            ;; one that replaces another keeps its value in the slot there is
            (when (and old replaces (not (same-name-p (getf old :owner) (first d))) (reg-slot-p old))
              (unless (= (getf old :count) count) (error "~A: ~D registers replace ~D" where count (getf old :count)))
              (setq r (list* :slot-of (or (getf old :slot-of) (getf old :owner)) r)))
            (unless (or (reg-slot-p r) (eql reset 0))
              (error "~A: :reset ~X, and the register keeps nothing" where reset))
            (setq regs (remove old regs))
            (dolist (x regs)
              (let ((both (intersection (reg-offsets x) (reg-offsets r))))
                (when (and both (not (regs-share-p x r)))
                  (error "~A: the register ~A is at offset ~X too" where (getf x :name) (first both)))
                (when (and both (not (equal (reg-offsets x) (reg-offsets r))))
                  (error "~A: the register ~A shares only some of its offsets (~X)" where (getf x :name) (first both)))))
            (setf (getf (cdr d) :regs)
                  (stable-sort (append regs (list r)) #'< :key (lambda (x) (getf x :offset)))))))
      name))

  ;; ---- what is made of it -------------------------------------------------------------------------------------------

  (defun device-symbol (device fmt &rest names)
    "a symbol of the package that declares DEVICE (its name may be another's: PI is Common Lisp's)"
    (intern (apply #'format nil fmt names) (getf (cdr (device-entry device)) :package)))

  (defun reg-variable (device r) (or (getf r :var) (device-symbol device "*~A-~A*" (first (device-entry device)) (getf r :name))))

  (defun devreg-place (device name &optional index)
    "the form that is the register NAME of DEVICE, a place"
    (let* ((d (device-entry device)) (r (device-register device name)) (state (getf (cdr d) :state)))
      (unless (reg-slot-p r) (error "~A's register ~A keeps nothing: it is no place" device name))
      (when (and index (not (getf r :indexed))) (error "~A's register ~A is one, and an index is given: ~S" device name index))
      (when (and (getf r :indexed) (null index)) (error "~A's register ~A is one of ~D: which?" device name (getf r :count)))
      (when (getf r :place)
        (return-from devreg-place
          (with-names (getf r :place)
                      `(("I" . ,index)
                        ;; the decode has these bound itself
                        ,@(unless (or (null (rest (getf r :dims))) (eq index (device-symbol device "I")))
                            (loop with below = 1 for (n) in (getf r :dims) for k from 0
                                  collect (cons (format nil "I~D" k) `(mod (floor ,index ,below) ,n))
                                  do (setq below (* below n))))))))
      (let ((slot (if state
                      (let ((owner (device-entry (or (getf r :slot-of) (getf r :owner)))))
                        (list (device-symbol (first owner) "~A-~A" (first (getf (cdr owner) :state)) (getf r :name))
                              (second state)))
                      (reg-variable device r))))
        (if index `(aref ,slot ,index) slot))))

  (defun stored-field (device name field)
    (let ((f (find field (getf (device-register device name) :fields) :key #'first :test #'same-name-p)))
      (unless f (error "~A's register ~A has no field ~A" device name field))
      (when (member (fourth f) '(:is :act)) (error "~A's ~A ~A is not stored" device name field))
      f))

  (defun device-names (device direction)
    "what the names of an access stand for in DEVICE's bodies"
    (let ((lanes (getf (cdr (device-entry device)) :lanes)))
      `(("OFF" . off) ,@(when (or (eq lanes :both) (and lanes (eq direction :write))) '(("MASK" . mask))))))

  (defun device-rest-form (device) (with-names (getf (cdr (device-entry device)) :rest) (device-names device :read)))

  (defun reg-read-form (device r index)
    (let ((slot (when (reg-slot-p r) (devreg-place device (getf r :name) index))) (ones (getf r :ones)))
      (cond ((eq (getf r :access) :wo) (device-rest-form device))
            ((getf r :read) (with-names (first (getf r :read)) (device-names device :read)))
            (t (let ((made (loop for (nil low width kind form) in (getf r :fields)
                                 when (eq kind :is)
                                   collect `(ash (logand ,form ,(- (ash 1 width) 1)) ,low))))
                 (cond (ones `(logior ,@(when slot (list slot)) ,@made ,ones))
                       ((null made) (or slot 0))
                       ((and (null slot) (null (cdr made))) (first made))
                       (t `(logior ,@(when slot (list slot)) ,@made))))))))

  (defun store-into (place value)
    "VALUE stored into PLACE; into some bits of a wider one when it is (ldb (byte WIDTH LOW) WIDER)"
    (if (and (consp place) (string= (symbol-name (first place)) "LDB"))
        (let ((width (second (second place))) (low (third (second place))) (wider (third place)))
          (unless (and (integerp width) (integerp low)) (error "the place ~S is at bits that are no numbers" place))
          `(setf ,wider (logior (logand ,wider (lognot ,(ash (word-mask width) low))) (ash (logand ,value ,(word-mask width)) ,low))))
        `(setf ,place ,value)))

  (defun reg-store-form (r)
    "the register's value after a write of V over OLD, WRITTEN the bits that are really written"
    (let* ((stored (reg-stored r)) (kept (logandc2 (fields-mask r nil :ro :w1c :w1s :w1t :w0c :clear-by :clear-set) stored))
           (new nil) (clear nil) (set nil))
      (setq new (cond ((= stored (word-mask (getf r :width))) 'v)
                      ((= stored 0) (if (= kept 0) 0 'old))
                      ((= kept 0) `(logand v ,stored))
                      (t `(logior (logand old ,kept) (logand v ,stored)))))
      (let ((w1c (fields-mask r :w1c))) (unless (= w1c 0) (push `(logand written ,w1c) clear)))
      (let ((w0c (fields-mask r :w0c))) (unless (= w0c 0) (push `(logand (lognot v) ,w0c) clear)))
      (let ((w1s (fields-mask r :w1s))) (unless (= w1s 0) (push `(logand written ,w1s) set)))
      (flet ((bit-at (word from to) `(ash (logand ,word ,(ash 1 from)) ,(- to from))))
        (loop for (nil low width kind bit both) in (getf r :fields)
              do (case kind
                   (:clear-by (push `(ash (logand written ,(ash (- (ash 1 width) 1) bit)) ,(- low bit)) clear))
                   (:clear-set
                    ;; both bits of a pair 1, and the field stays: each only where the other is 0
                    (let* ((pairs (loop for k below width sum (ash 1 (+ bit (* 2 k)))))
                           (c (if (eq both :keep) `(logand written (lognot (ash (logand written ,(ash pairs 1)) -1))) 'written))
                           (s (if (eq both :keep) `(logand written (lognot (ash (logand written ,pairs) 1))) 'written)))
                      (dotimes (k width)
                        (push (bit-at c (+ bit (* 2 k)) (+ low k)) clear)
                        (push (bit-at s (+ bit (* 2 k) 1) (+ low k)) set)))))))
      (when clear (setq new `(logand ,new (lognot (logior ,@(reverse clear))))))
      (when set (setq new `(logior ,new ,@(reverse set))))
      (let ((w1t (fields-mask r :w1t))) (unless (= w1t 0) (setq new `(logxor ,new (logand written ,w1t)))))
      new))

  (defun reg-write-forms (device r index)
    "what a write of the word WORD, of its bits MASK for a device with lanes, does"
    (let* ((lanes (getf (cdr (device-entry device)) :lanes))
           (slot (when (reg-slot-p r) (devreg-place device (getf r :name) index)))
           (acts (loop for (nil low nil kind forms) in (sort (copy-list (getf r :fields)) #'< :key #'second)
                       when (eq kind :act) collect `(when (logbitp ,low written) ,@forms)))
           (new (when (and slot (not (eq (getf r :access) :ro))) (reg-store-form r)))
           (width (getf r :width))
           (body (append (when new `(,(store-into slot `(wrap ,width ,new)))) acts (with-names (getf r :write) (device-names device :write)))))
      (when body
        (let ((v (device-symbol device "V")) (old (device-symbol device "OLD")) (written (device-symbol device "WRITTEN")))
          `((let* ((,old ,(or slot 0))
                   (,written ,(if lanes '(logand word mask) 'word))
                   (,v ,(if lanes `(logior (logand ,old (lognot mask)) ,written) written)))
              (declare (type ,(word-type width) ,old ,v ,written) (ignorable ,old ,v ,written))
              ,@(subst written 'written (subst v 'v (subst old 'old body)))))))))

  (defun device-groups (device)
    "the registers of DEVICE by their offsets, a list for each: those with a :when first, as they were declared"
    (let ((groups nil))
      (dolist (r (device-registers device) (mapcar (lambda (g) (stable-sort (reverse g) #'< :key (lambda (r) (if (getf r :when) 0 1)))) (reverse groups)))
        (let ((g (find-if (lambda (g) (= (getf (first g) :offset) (getf r :offset))) groups)))
          (if g (setf groups (substitute (cons r g) g groups)) (push (list r) groups))))))

  (defun group-body (group forms rest)
    "what the registers of one offset do: FORMS gives each one's body, REST is done where none is there"
    (let* ((clauses (loop for r in group collect (list (getf r :when) (funcall forms r))
                          until (null (getf r :when)))))
      (cond ((null (first (first clauses))) (second (first clauses)))
            ((and (every (lambda (c) (null (second c))) clauses) (null rest)) nil)
            (t `((cond ,@(loop for (when body) in clauses collect `(,(or when t) ,@(or body '(nil))))
                       ,@(when (first (car (last clauses))) `((t ,@(or rest '(nil)))))))))))

  (defun reg-clause (device r body)
    "((LOW COUNT) . CLAUSE) for the offsets of R, BODY what is done there: LOW nil where the CASE takes them one by one"
    (let* ((unit (getf r :unit)) (dims (getf r :dims)) (keys (mapcar (lambda (o) (floor o unit)) (reg-offsets r))) (i (device-symbol device "I"))
           (step (floor (getf r :stride) unit)) (count (getf r :count))
           (forms (cond ((rest dims)
                         (let ((names (loop for k below (length dims) collect (device-symbol device "I~D" k))))
                           `((let* (,@(loop for (nil s) in dims for (nil next) in (append (rest dims) '((nil nil))) for name in names
                                            collect `(,name (floor ,(if next `(mod (- at ,(first keys)) ,(floor next unit)) `(- at ,(first keys)))
                                                                   ,(floor s unit))))
                                    (,i ,(let ((sum (car (last names))))
                                           (loop for (n) in (rest (reverse dims)) for name in (rest (reverse names))
                                                 do (setq sum `(+ ,name (* ,n ,sum))))
                                           sum)))
                               (declare (type u32 ,@names ,i) (ignorable ,@names ,i))
                               ,@body))))
                        ((getf r :indexed)
                         `((let ((,i (floor (- at ,(first keys)) ,step)))
                             (declare (type u32 ,i) (ignorable ,i))
                             ,@body)))
                        (t body))))
      (if (and (= step 1) (null (rest dims)) (> count 32)) (cons (list (first keys) count) forms) (list* (list nil 0) keys forms))))

  (defun device-ranges-form (ranges case-form)
    `(cond ,@(loop for ((low count) . forms) in ranges
                   collect `((< (wrap 32 (- at ,low)) ,count) ,@(or forms '(nil))))
           (t ,case-form)))

  (defun device-dispatch (device direction rest)
    "the decode of OFF for a read or a write (DIRECTION); REST, a list of forms, where no register is"
    (let* ((unit (device-unit device)) (words (- (floor (getf (cdr (device-entry device)) :size) unit) 1))
           (i (device-symbol device "I")) (read (eq direction :read))
           (clauses (loop for group in (device-groups device)
                          for there = (or (remove (if read :wo :ro) group :key (lambda (r) (getf r :access))) group)
                          for body = (group-body there
                                                 (lambda (r)
                                                   (let ((index (when (getf r :indexed) i)))
                                                     (if read (list (reg-read-form device r index)) (reg-write-forms device r index))))
                                                 rest)
                          when (or body rest) collect (reg-clause device (first group) body)))
           (ranges (remove nil clauses :key #'caar))
           (case-form `(case at ,@(mapcar #'cdr (remove-if #'caar clauses)) (t ,@(or rest '(nil))))))
      (when (and (getf (cdr (device-entry device)) :aligned) (> unit 1))
        (let ((inside `(/= 0 (logand off ,(- unit 1)))))
          (setq case-form (if ranges
                              `(cond (,inside ,@(or rest '(nil))) ,@(rest (device-ranges-form ranges case-form)))
                              `(if ,inside (progn ,@(or rest '(nil))) ,case-form))
                ranges nil)))
      `(let ((at (logand ,(if (= unit 1) 'off `(ash off ,(- (integer-length (- unit 1))))) ,words)))
         (declare (type u32 at))
         ,(if ranges (device-ranges-form ranges case-form) case-form))))

  (defun device-storage-forms (device)
    (let* ((d (device-entry device)) (state (getf (cdr d) :state)) (include (getf (cdr d) :include))
           (own (remove-if-not (lambda (r) (and (reg-slot-p r) (null (getf r :place)) (null (getf r :slot-of)) (same-name-p (getf r :owner) (first d))))
                               (device-registers device))))
      (flet ((value (r) (if (getf r :indexed)
                            `(make-array ,(getf r :count) :element-type '(unsigned-byte ,(getf r :width)) :initial-element ,(getf r :reset))
                            (getf r :reset)))
             (type-of-reg (r) (let ((type (word-type (getf r :width)))) (if (getf r :indexed) `(simple-array ,type (,(getf r :count))) type))))
        (cond
          ((getf (cddr state) :declared) nil)
          (state
            (let ((struct (first state)))
              `((defstruct (,struct (:conc-name ,(device-symbol device "~A-" struct))
                                    ,@(when include `((:include ,(first (getf (cdr (device-entry include)) :state))))))
                  ,@(mapcar (lambda (r) `(,(getf r :name) ,(value r) :type ,(type-of-reg r))) own)))))
          (t (loop for r in own
                  append `((declaim (type ,(type-of-reg r) ,(reg-variable device r)))
                           (defparameter ,(reg-variable device r) ,(value r)))))))))

  (defun device-reset-forms (device)
    (loop for r in (remove-if-not (lambda (r) (and (reg-slot-p r) (getf r :resets))) (device-registers device))
          collect (if (getf r :indexed)
                      `(dotimes (k ,(getf r :count)) ,(store-into (devreg-place device (getf r :name) 'k) (getf r :reset)))
                      (store-into (devreg-place device (getf r :name)) (getf r :reset)))))

  (defun registers-at (device offset)
    (remove-if-not (lambda (x) (member offset (reg-offsets x))) (device-registers device)))

  (defun devreg-read-changes-p (device offset)
    "does a read at OFFSET change anything (:read-acts)?"
    (and (some (lambda (r) (getf r :read-acts)) (registers-at device offset)) t))

  (defun devreg-moves-p (device offset)
    "does what a read at OFFSET gives move with time alone (:moves, :rest-moves)?"
    (let ((there (remove :wo (registers-at device offset) :key (lambda (r) (getf r :access)))))
      (and (or (some (lambda (r) (or (getf r :moves) (getf r :when))) there)
               (and (null there) (getf (cdr (device-entry device)) :rest-moves)))
           t)))

  (defun devreg-plain-store (device offset)
    "what a write of a whole word at OFFSET does when it does no more than keep bits: the place and the bits, (PLACE MASK);
     nil when it does more, or keeps nothing"
    (let* ((there (remove :ro (registers-at device offset) :key (lambda (r) (getf r :access)))) (r (first there)))
      (when (and r (null (rest there)) (null (getf r :when)) (reg-slot-p r) (null (getf r :write))
                 (every (lambda (f) (member (fourth f) '(nil :is))) (getf r :fields)))
        (list (devreg-place device (getf r :name)
                            (when (getf r :indexed) (position offset (reg-offsets r))))
              (reg-stored r))))))

(defmacro defdevice (name &rest options)
  `(eval-when (:compile-toplevel :load-toplevel :execute) (device-declare ',name ',options)))

(defmacro defdevreg (device name offset &rest options)
  `(eval-when (:compile-toplevel :load-toplevel :execute) (device-add-register ',device ',name ',offset ',options)))

(defmacro devreg (device name &optional index) (devreg-place device name index))

(defmacro devfield (device name field &optional index)
  (let ((f (stored-field device name field)))
    `(ldb (byte ,(third f) ,(second f)) ,(devreg-place device name index))))

(defmacro set-devfield (device name field value &optional index)
  ;; the index once: the register is read and written
  (let* ((f (stored-field device name field)) (mask (field-mask f)) (word (word-mask (device-width device))) (once (when (consp index) (gensym "INDEX")))
         (place (devreg-place device name (or once index)))
         (set (store-into place (cond ((eql value 0) `(logand ,place ,(logxor mask word)))
                                      ((and (integerp value) (= (ash value (second f)) mask)) `(logior ,place ,mask))
                                      (t `(logior (logand ,place ,(logxor mask word)) (logand (ash ,value ,(second f)) ,mask)))))))
    (if once `(let ((,once ,index)) (declare (type u32 ,once)) ,set) set)))

(defmacro define-device-access (device &key read write reset parts)
  (let* ((d (device-entry device)) (name (first d)) (state (getf (cdr d) :state)) (lanes (getf (cdr d) :lanes)) (width (getf (cdr d) :width))
         (word (word-type width)) (rest-write (getf (cdr d) :rest-write)) (order (getf (cdr d) :order))
         (with (getf (cdr d) :with)) (size (when (getf (cdr d) :ports) (device-symbol device "SIZE")))
         (own (when state (list (second state)))) (args (append own (mapcar #'first with)))
         (instance (append (when state `((type ,(first state) ,(second state))))
                           (loop for (name type) in with collect `(type ,type ,name) collect `(ignorable ,name))))
         (sized (when size `((type (integer 1 ,(max 4 (floor width 8))) ,size) (ignorable ,size))))
         (reader (or read (device-symbol device "~A-READ" name))) (writer (or write (device-symbol device "~A-WRITE" name)))
         (written `(,word word ,@(when lanes '(mask)))))
    (when (and parts (not (and (= (length parts) 2) (every #'symbolp parts)))) (error "define-device-access ~A: :parts ~S is not (READ WRITE)" name parts))
    (when (and parts size) (error "define-device-access ~A: :parts, and with :ports the reader and the writer take the size themselves" name))
    (when (and parts (/= width 8) (not lanes))
      (error "define-device-access ~A: :parts writes a part of a word, and the device has no :lanes to say which" name))
    (flet ((typed (more) `(declare ,@instance (type u32 off) ,@more)))
      `(progn
         ,@(device-storage-forms device)
         (defun ,(or reset (device-symbol device "~A-REGISTERS-RESET" name)) ,own
           ,(format nil "the registers of ~(~A~) as a reset leaves them" name)
           ,@(when state `((declare (type ,(first state) ,(second state)))))
           ,@(device-reset-forms device)
           nil)
         (defun ,reader (,@args off ,@(when size (list size)) ,@(when (eq lanes :both) '(mask)))
           ,(format nil "the word that ~(~A~) gives at OFF~:[~;, whose bits MASK are asked for~]" name (eq lanes :both))
           ,(typed (append sized (when (eq lanes :both) `((type ,word mask) (ignorable mask)))))
           ,(let ((read (device-dispatch device :read (list (device-rest-form device)))))
              ;; ctil's evaluator stops at a value that is wider than the word, and a kit cuts it
              (if size `(ldb (byte (* 8 ,size) 0) ,read) `(the ,word ,read))))
         (defun ,writer (,@args off ,@(when size (list size)) word ,@(when lanes '(mask)))
           ,(format nil "WORD~:[~;, its bits MASK,~] written to ~(~A~) at OFF" lanes name)
           ,(typed `(,@sized (type ,@written)))
           ,(device-dispatch device :write (with-names rest-write `(("V" . word) ,@(device-names device :write))))
           nil)
         ,@(when parts
             ;; the part's lowest bit in its word: OFF counts the bytes from the word's first, which holds the high bits when :be
             (let* ((bytes (floor width 8)) (most (max bytes 4))
                    ;; the bits of BYTES bytes; 1 shifted by 64 is no number of 64 bits
                    (part (if (= width 64) `(ash #xFFFFFFFFFFFFFFFF (- (* 8 bytes) 64)) `(- (ash 1 (* 8 bytes)) 1)))
                    (aligned (and (> bytes 1) (getf (cdr d) :aligned)))
                    ;; one that would pass the word's end is at the last place where it fits
                    (at `(min (logand off ,@(when aligned '((lognot (- bytes 1)))) ,(- bytes 1)) (- ,bytes bytes)))
                    ;; the offset of a part's word: the reader and the writer have no register inside one
                    (off (if aligned `(if (< bytes ,bytes) (logand off ,(logxor (- bytes 1) #xFFFFFFFF)) off) 'off))
                    (shift (if (eq order :be) `(* 8 (- ,bytes bytes ,at)) `(* 8 ,at))))
               `((defun ,(first parts) (,@args off bytes)
                   ,(format nil "the BYTES bytes that ~(~A~) gives at OFF, within a word" name)
                   ,(typed `((type (integer 1 ,most) bytes)))
                   ,(if (= width 8)
                        `(progn bytes (,reader ,@args off ,@(when (eq lanes :both) '(255))))
                        `(let ((shift ,shift))
                           (declare (type (integer 0 ,(max 24 (- width 8))) shift))
                           (logand (ash (,reader ,@args ,off ,@(when (eq lanes :both) `((wrap ,width (ash ,part shift))))) (- shift)) ,part))))
                 (defun ,(second parts) (,@args off bytes v)
                   ,(format nil "the BYTES bytes V written to ~(~A~) at OFF, within a word" name)
                   ,(typed `((type (integer 1 ,most) bytes) (type ,(if (= width 64) 'u64 'u32) v)))
                   ,(if (= width 8)
                        `(progn bytes (,writer ,@args off (logand v 255) ,@(when lanes '(255))))
                        `(let ((shift ,shift))
                           (declare (type (integer 0 ,(max 24 (- width 8))) shift))
                           (,writer ,@args ,off (wrap ,width (ash v shift)) (wrap ,width (ash ,part shift)))))
                   nil))))))))

(defmacro define-quiet-reads (name &rest windows)
  `(defun ,name (address)
     "1 where a read of a declared device changes nothing and its value moves only by an access or an event"
     (declare (type u32 address))
     (cond ,@(loop for (device base bytes) in windows
                   for size = (getf (cdr (device-entry device)) :size) for unit = (device-unit device)
                   do (when (> (floor size unit) 64)
                        (error "define-quiet-reads: ~A's window is ~X bytes, and at most ~X are built" device size (* 64 unit)))
                   collect `((< (wrap 32 (- address ,base)) ,bytes)
                             (logand 1 (ash ,(loop for w below (floor size unit)
                                                   unless (or (devreg-read-changes-p device (* unit w)) (devreg-moves-p device (* unit w)))
                                                     sum (ash 1 w))
                                            (- ,(if (= unit 1) `(logand address ,(- size 1)) `(ash (logand address ,(- size 1)) ,(- (integer-length (- unit 1))))))))))
           (t 0))))
