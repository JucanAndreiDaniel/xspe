;;;; busmap.lisp - a machine's bus, declared once (DEFBUSMAP): memory and devices in one table, the bus functions made from it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (defbusmap PREFIX (OPTION...)
;;;;     (NAME BASE SIZE PROPERTY...)           ; SIZE bytes from BASE
;;;;     (NAME (:decode MASK VALUE) PROPERTY...) ; every address whose bits under MASK are VALUE (an I/O port). An access of
;;;;                                             ; more bytes is the port's at its first one, whole: :width 8 for a byte's
;;;;     ...)
;;;;
;;;; gives PREFIX-READn (a), PREFIX-WRITEn (a v) and PREFIX-PEEKn (a). PREFIX is a CPU's bus (DEFBUS: isa.z80::z80-bus,
;;;; isa.mcs48::mcs48-io), whose functions the map defines again, or a name of the machine's own with the CPU's bus
;;;; under :for. The FIRST line answers that covers the address, holds, and has the access's direction. What stands
;;;; first therefore lies over what stands after it.
;;;;
;;;; A line is memory, a register kept in a place, or a device:
;;;;
;;;;   :ram PLACE       guest memory from PLACE on; :rom PLACE the same, never written. A package with a MEM-WRITE of
;;;;                    its own (one that tells a recompiler of stores into code) has its own called here too
;;;;   :wide t          (with :ram or :rom) PLACE is one of the wide space (WMEM-READ, mem.lisp), not of the flat 4 GiB
;;;;   :value PLACE     a place (a variable, an array's element): the read gives it, the write stores V there,
;;;;                    under :store-mask M when only those bits are kept. (ldb (byte W LOW) PLACE) is a part of a
;;;;                    wider place, W and LOW numbers
;;;;   :read FORM       the device's answer, with OFF (from the line's first byte), A (the address) and BYTES; a
;;;;                    symbol FN is (FN off bytes). GIVEN is the address as the access gave it, where A has lost bits
;;;;                    to :aligned :own or :even, or to :part (a chip of 8 bits that a word reads at its odd address);
;;;;                    an access made in halves gives each half's
;;;;   :write FORM      the same with V; a symbol FN is (FN off bytes v); :ignored drops the write here. LINES is the word
;;;;                    on the CPU's 32 data lines: what it drives there, where its narrow write gives them (DEFBUS :lanes,
;;;;                    the MIPS's SB and SH: the map's functions for it, its own bus's or under :for, take them and V is
;;;;                    the access's part), else V in the access's lanes and 0 beside it
;;;;
;;;;   :map PREFIX      another map, declared before this one, that has the address too: an access goes to its function of the
;;;;                    same size and direction, and what no line of it has is its own open bus. For lines that two
;;;;                    processors share, and for a bus behind a bus. A :peek, :flat, :rom-p or :fetch asks the same of
;;;;                    that map: with memory in it, it must have the word too
;;;;
;;;; (:lines MAP NAME ...) takes those lines of a map declared before, as they are written there: for another master on the
;;;; same bus (an engine's DMA), which reaches some of its chips and has its own answer where none is.
;;;;
;;;; A line with a :read and no :write has the read's direction alone, and a write goes on to the next line: so does a
;;;; ROM. :access :ro or :wo takes a direction from a line that has both.
;;;;
;;;; Where in the memory: OFF counts from BASE;
;;;;
;;;;   :mirror N        the line shows N bytes again and again (N a power of two: address bits that nobody decodes)
;;;;   :from FORM       the bank: what is added to OFF, after :mirror
;;;;   :wraps FORM      the chip is so many bytes long and begins again past them
;;;;   :limit FORM      the memory has so many bytes from PLACE: an access that passes them is the next line's, whole
;;;;
;;;;   :window (BASE BYTES)   the line lies where a register says (a TCM, a base address register): BYTES from BASE now,
;;;;                    both forms of the state. OFF counts from there. The line's own BASE and SIZE are all the places
;;;;                    where it can fall; outside the window the next line answers
;;;;
;;;; A row of like lines is one, with the number of each as I in its forms:
;;;;
;;;;   :count N [:stride S]   N lines, S bytes from one to the next (SIZE when not said)
;;;;
;;;; When and how it answers:
;;;;
;;;;   :when FORM       the line is there only while FORM holds (an overlay, a cartridge). FORM reads the machine's
;;;;                    state, never the address: an address is decoded by lines
;;;;   :also t          a write goes on to the lines after this one too (two chips selected at once)
;;;;   :width W         the device has W bits: a wider access is two of half the size, each decoded again
;;;;   :part t          (with :width W) and it knows whole words alone: a narrower read takes its bytes of the word, a
;;;;                    narrower write reads the word, puts its bytes in and writes it. OFF, A, BYTES and V are the
;;;;                    word's in :read and :write. :part :read: a narrower write goes to :write as it is. :part :lines:
;;;;                    the device latches the whole word, V is LINES. A device whose read has an effect, or whose bits
;;;;                    react to a 1, wants the lanes instead (DEFDEVICE :parts)
;;;;   :lane (K N)      a chip of 8 bits on byte K of each N bytes of the bus (0 the lowest address), a device or a memory:
;;;;                    OFF counts its own bytes (:mirror, :from and the others too), the other bytes go on to the next
;;;;                    line, and a wider access is taken byte by byte. In a :window BASE is a multiple of N
;;;;   :sizes (8 ...)   the line answers these accesses alone, the others go on to the next line
;;;;   :before-read F, :before-write F, :before F (both)  what comes first: a copy elsewhere that is written back
;;;;   :after-read F, :after-write F, :after F (both)   what follows the access: an interrupt line, a code watch. V is
;;;;                    the value, read or written. No peek does any of these. A :ram line over memory that a
;;;;                    recompiler reads code from (DEFINE-CODE-WATCH, mem.lisp, before the map) must have one for the
;;;;                    writes, or say :after-write nil: somebody else tells the recompiler. Where the package has a
;;;;                    MEM-WRITE of its own, that one does
;;;;   :quiet t         reading the device changes nothing, so a peek may; :peek FORM another answer for the peek
;;;;   :flat FORM       a device through which memory is read (a DRAM controller with its rows): where in the guest memory
;;;;                    the byte at A lies, for the map's :flat
;;;;   :fetch t         a device that instructions are read from; :fetch nil a memory that they are not (the map's :fetch)
;;;;   :share S         accesses in a million, to put the busy lines nearest the root of the decode
;;;;
;;;; Options:
;;;;
;;;;   :bits N          how wide the address is, at most 60 (:mask M where the bits that count are not the lowest ones).
;;;;                    Over 32 A is a u64 in every function and form, OFF too
;;;;   :sizes (8 ...)   the accesses there are; :order :be or :le, needed where one has more than a byte; :width W the
;;;;                    whole bus's
;;;;   :aligned t       no access crosses its own size (the CPU sees to it; one that it lets through is a :part line's word
;;;;                    or half at the address below). Else an access that crosses the end of a
;;;;                    line, or of its mirror, is two of half the size. :aligned :even: the bus has no address bit 0,
;;;;                    so an access of more than a byte drops it. :aligned :own: each access drops the address bits
;;;;                    below its own size (below :width's when it is wider)
;;;;   :lanes t         a write has a mask of the bits written, as DEFDEVICE's: (PREFIX-WRITEn a v mask), and what a line
;;;;                    or the :default does with a write has MASK. A :ram line and a :value keep the bits beside it.
;;;;                    A name in a line's :read or :write is called as (FN off) and (FN off v mask). It takes one size
;;;;                    of access, the bus's word, so that no mask is ever cut
;;;;   :open BYTE       what the bus gives where no line answers, in every byte; a write there is lost
;;;;   :default (:read FORM :write FORM :peek FORM)   or this instead (a bus error), with A, BYTES, GIVEN and V; what the read
;;;;                    gives has BYTES bytes and no more: the evaluator stops at a wider value
;;;;   :stop FORM       between the halves of an access: when it holds the second is not made, and a read gives 0
;;;;   :access :ro      there are no writes (a program space)
;;;;   :peek (8 (16 FN) ...)   the peeks to make, PREFIX-PEEKn or FN. A peek has no effect; a device without :quiet or
;;;;                    :peek answers it as the open bus does
;;;;   :rom-p FN        makes (FN a): does ROM answer a read here now? (a recompiler asks)
;;;;   :there FN        makes (FN a): does a line answer a read here now? (an engine that stops, or says so, where nothing does)
;;;;   :flat (FN MISS)  makes (FN a): where in the guest memory the byte lies that a read here gives now, or MISS for a
;;;;                    device without a :flat and where no line answers (an HLE that copies, a DMA)
;;;;   :fetch (FN BITS :default FORM :before FORM :after FORM)   makes (FN a), the instruction of BITS at A, a multiple of
;;;;                    its size: by the memory and the lines with :fetch t, :default FORM where none is (a bus error of
;;;;                    its own; else as a read). FORM has A and GIVEN, :after V too
;;;;   :for ((PREFIX :bits N :sizes (8 ..) :width W :before FORM :after FORM) ...)
;;;;                    CPU buses that reach this map: how many address lines each brings, :width as a line's, and
;;;;                    what comes with each of its accesses, what it costs or a chip that sees them all: :before,
;;;;                    :before-read, :before-write, :after, :after-read, :after-write, forms with A, BYTES, GIVEN and V
;;;;                    :none ((N ..) FORM): the accesses of N bits, that the CPU's code names and the CPU has not: they
;;;;                    reach no line, FORM is what one does (a bus error), and a read gives its value
;;;;                    :translate (FORM [MISS]): the CPU's address goes through FORM first (an MMU, the PowerPC's BATs),
;;;;                    with the CPU's as A. The map and the forms beside it have the answer as A, and GIVEN is the CPU's.
;;;;                    Where FORM gives MISS, a constant, there is no access: a read gives 0, nothing comes before or after
;;;;
;;;; :read and :write hold no IF, COND or CASE: a decision about the address is a line, one about the state a :when,
;;;; one about the device the device's (DEFDEVICE, devreg.lisp). What does not fit stays by hand with its reason
;;;; rather than going into a function that hides it.
;;;;
;;;; :state STATE instead, for a CPU whose accesses compare the devices' window in place ("The window inline",
;;;; bus.lisp): the lines are then (NAME BASE SIZE :read FN :write FN [:share S]) or (NAME BASE SIZE :ram t), the
;;;; flat memory under its own address, and where no line answers, that memory (or :default).
;;;;
;;;; The functions are made in PREFIX's own package. A name that CORE has already (S16, a type) is refused: call it S16-MAP.
;;;;
;;;; This file is no plan search's: a machine that has a map loads XSPE_CORE_BUSMAP before it (src/files.cmake).

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(defbusmap find-busmap busmap-edges))

  (defparameter *bus-top* #xFFFFFFFF "the last address of the map that is being made")
  (defparameter *bus-masked* nil "does a write of the map that is being made have a mask (:lanes t)?")

  (defun bus-address-type (&optional (top *bus-top*)) (if (> top #xFFFFFFFF) 'u64 'u32))

  (defparameter *busmaps* nil "(PREFIX OPTIONS LINES) of each map, the last declared first")

  (defun find-busmap (prefix)
    (or (find prefix *busmaps* :key #'first) (error "no bus map ~S (DEFBUSMAP)" prefix)))

  (defun busmap-declare (prefix options lines)
    (let ((old (assoc prefix *busmaps*)))
      (when (and old (not (equal (rest old) (list options lines))))
        (error "DEFBUSMAP ~S: declared already, with ~D lines and not alike: the later one would take its functions' names" prefix (length (third old))))
      (unless old (push (list prefix options lines) *busmaps*))
      prefix))

  ;; a line: LO and HI bound it, TEST is (MASK . VALUE) for the bits that the bounds leave open or nil
  (defstruct (bus-line (:conc-name bl-)) name lo hi test props)

  (defun bl (line key &optional default) (getf (bl-props line) key default))

  (defparameter *bus-line-words*
    '(:ram :rom :map :value :store-mask :read :write :access :mirror :from :wraps :limit :when :also :width :part
      :before-read :before-write :before :after-read :after-write :after :quiet :peek :share :lane :sizes
      :window :count :stride :wide :flat :fetch))

  ;; the words of a decision: a line says it, a form must not
  (defparameter *bus-deciding* '(if cond case ecase when unless and or typecase lambda loop dolist dotimes let let* progn))

  (defun bus-named-in (form names)
    "the first symbol in FORM whose name is one of NAMES"
    (cond ((null form) nil)
          ((symbolp form) (and (not (keywordp form)) (find (symbol-name form) names :test #'string=) form))
          ((consp form) (or (bus-named-in (car form) names) (bus-named-in (cdr form) names)))))

  (defun bus-form-check (prefix name key form)
    (when (and form (symbolp form) (char= (char (symbol-name form) 0) #\*))
      (error "DEFBUSMAP ~S: ~S's ~S is the variable ~S: that is :value" prefix name key form))
    (let ((word (and (consp form) (bus-named-in form (mapcar #'symbol-name *bus-deciding*)))))
      (when word
        (error "DEFBUSMAP ~S: ~S's ~S decides with ~A: write a line, a :when, or the device's own function"
               prefix name key word))))

  (defun bus-top-run (mask bits)
    "how many of the highest of BITS address bits MASK tests without a gap"
    (loop for i from (1- bits) downto 0 while (logbitp i mask) count t))

  (defun parse-bus-line (prefix bits line)
    (let* ((decode (and (consp (second line)) (eq (first (second line)) :decode) (rest (second line))))
           (props (if decode (cddr line) (cdddr line)))
           (name (first line)) (space (ash 1 bits)) (lo (second line)) (hi nil) (test nil))
      (cond (decode
             (destructuring-bind (mask value) decode
               (unless (and (< 0 mask space) (= (logand value mask) value))
                 (error "DEFBUSMAP ~S: ~S decodes ~S under ~S, in ~D address bits" prefix name value mask bits))
               ;; the unbroken run of high bits is a range, the rest a test inside it
               (let ((size (ash 1 (- bits (bus-top-run mask bits)))))
                 (setq lo (logandc2 value (1- size)) hi (+ lo size))
                 (unless (= 0 (logand mask (1- size)))
                   (setq test (cons (logand mask (1- size)) (logand value (1- size))))))))
            (t (unless (and (integerp lo) (integerp (third line)) (<= 0 lo) (< 0 (third line)) (<= (+ lo (third line)) space))
                 (error "DEFBUSMAP ~S: ~S lies at ~S, ~S bytes, in ~D address bits" prefix name lo (third line) bits))
               (setq hi (+ lo (third line)))))
      (loop for (key) on props by #'cddr
            do (unless (member key *bus-line-words*)
                 (error "DEFBUSMAP ~S: ~S has no word ~S (~{~S~^ ~})" prefix name key *bus-line-words*)))
      (let ((kinds (append (and (getf props :ram) '(:ram)) (and (getf props :rom) '(:rom))
                           (and (getf props :map) '(:map))
                           (and (or (getf props :value) (getf props :read) (getf props :write)) '(:device))))
            (mirror (getf props :mirror)))
        (unless (= (length kinds) 1)
          (error "DEFBUSMAP ~S: ~S is one of :ram, :rom, :map, and a :value with :read and :write, not ~S" prefix name kinds))
        (when (eq (first kinds) :map)
          (setf (first kinds) :device)
          (dolist (key '(:mirror :lane :part :peek :count :quiet))
            (when (getf props key) (error "DEFBUSMAP ~S: ~S gives the access as it is to another map, and has a ~S" prefix name key))))
        (when (eq (first kinds) :device)
          (dolist (key '(:from :wraps :limit))
            (when (getf props key) (error "DEFBUSMAP ~S: ~S is a device and has a memory's ~S" prefix name key))))
        (when (and (getf props :flat) (not (eq (first kinds) :device)))
          (error "DEFBUSMAP ~S: ~S is memory, and the map knows where its bytes lie: no :flat" prefix name))
        (when (and (getf props :wide) (eq (first kinds) :device)) (error "DEFBUSMAP ~S: ~S is :wide and no memory" prefix name))
        (when (and (not (eq (first kinds) :device)) (not (or (getf props :wide) mirror (getf props :window))) (> (- hi lo) #x100000000))
          (error "DEFBUSMAP ~S: ~S has ~X bytes, more than the flat 4 GiB: :wide" prefix name (- hi lo)))
        (when (and mirror (not (and (integerp mirror) (= 0 (logand mirror (1- mirror))))))
          (error "DEFBUSMAP ~S: ~S mirrors ~S bytes, no power of two" prefix name mirror)))
      (let ((lane (getf props :lane)) (sizes (getf props :sizes)))
        (when lane
          (unless (and (consp lane) (= (length lane) 2) (every #'integerp lane) (< -1 (first lane) (second lane)) (= (logcount (second lane)) 1))
            (error "DEFBUSMAP ~S: ~S's :lane ~S is not (K N), byte K of each N, a power of two" prefix name lane))
          (when (or decode (/= 0 (mod lo (second lane))) (/= 0 (mod hi (second lane))) (getf props :width))
            (error "DEFBUSMAP ~S: ~S has a :lane: from a multiple of ~D to another, with no :width" prefix name (second lane)))
          (setq test (cons (1- (second lane)) (first lane))))
        (let ((part (getf props :part)) (width (getf props :width)))
          (when part
            (unless (and (member part '(t :read :lines)) (member width '(16 32 64)) (or (getf props :value) (getf props :read) (eq part :lines)))
              (error "DEFBUSMAP ~S: ~S :part ~S is t, :read or :lines, of a device with :width 16, 32 or 64 and a :read or :value" prefix name part))
            (when (and (eq part :lines) (/= width 32))
              (error "DEFBUSMAP ~S: ~S :part :lines and :width ~S: the data lines (LINES) are 32" prefix name width))
            (unless (or (getf props :window) (= 0 (mod lo (floor width 8)) (mod hi (floor width 8))))
              (error "DEFBUSMAP ~S: ~S has words of ~D bits and does not begin and end at one" prefix name width))))
        (let ((window (getf props :window)))
          (when window
            (unless (and (consp window) (= (length window) 2)) (error "DEFBUSMAP ~S: ~S's :window ~S is not (BASE BYTES)" prefix name window))
            (when (or decode (getf props :also))
              (error "DEFBUSMAP ~S: ~S lies where a :window says: no :decode or :also" prefix name))
            (let ((sym (bus-named-in window '("A" "OFF" "V" "BYTES" "GIVEN"))))
              (when sym (error "DEFBUSMAP ~S: ~S's :window reads the access's ~A" prefix name sym)))))
        (unless (and (listp sizes) (null (set-difference sizes '(8 16 32 64 128))))
          (error "DEFBUSMAP ~S: ~S's :sizes ~S are no sizes of an access" prefix name sizes))
        ;; an access that is wider than its line crosses the end and is taken in halves, before any line is asked its size
        (when (and sizes (every (lambda (n) (> n (* 8 (- hi lo)))) sizes))
          (error "DEFBUSMAP ~S: ~S has ~D bytes and answers :sizes ~S alone, which cross its end: no access reaches it" prefix name (- hi lo) sizes)))
      (dolist (key '(:read :write :peek :flat)) (bus-form-check prefix name key (getf props key)))
      (dolist (key '(:read :peek :flat :before-read :after-read))
        (when (bus-named-in (getf props key) '("LINES")) (error "DEFBUSMAP ~S: ~S's ~S has LINES, and only a write has them" prefix name key)))
      (dolist (key '(:before :before-read :flat))
        (when (bus-named-in (getf props key) '("V")) (error "DEFBUSMAP ~S: ~S's ~S has V, and nothing is read yet" prefix name key)))
      (let ((sym (bus-named-in (getf props :when) '("A" "OFF" "V" "BYTES" "GIVEN" "LINES"))))
        (when sym (error "DEFBUSMAP ~S: ~S's :when reads the access's ~A: an address is decoded by lines" prefix name sym)))
      (make-bus-line :name name :lo lo :hi hi :test test :props props)))

  (defun bus-taken-lines (prefix options lines)
    "LINES with each (:lines MAP NAME ...) written out: those lines of MAP"
    (loop for line in lines
          if (not (eq (first line) :lines)) collect line
          else append (destructuring-bind (map &rest names) (rest line)
                        (destructuring-bind (name its-options its-lines) (find-busmap map)
                          (declare (ignore name))
                          (loop for key in '(:state :lanes :order)
                                unless (eq (getf options key) (getf its-options key))
                                  do (error "DEFBUSMAP ~S: (:lines ~S): ~S is ~S here and ~S there" prefix map key (getf options key) (getf its-options key)))
                          (unless names (error "DEFBUSMAP ~S: (:lines ~S) names no line" prefix map))
                          (loop for name in names
                                collect (or (find name its-lines :key #'first)
                                            (error "DEFBUSMAP ~S: (:lines ~S): ~S has no line ~S" prefix map map name)))))))

  (defun bus-rows (prefix lines)
    "LINES with each one of a :count written out, I its number"
    (loop for line in lines
          for n = (and (integerp (second line)) (getf (cdddr line) :count))
          if (null n) collect line
          else append (destructuring-bind (name base size &rest props) line
                        (let ((stride (getf props :stride size)))
                          (unless (and (integerp n) (< 1 n) (integerp stride) (>= stride size))
                            (error "DEFBUSMAP ~S: ~S :count ~S :stride ~S: two or more, each past the one before" prefix name n stride))
                          (loop for i below n
                                collect (list* name (+ base (* i stride)) size
                                               (loop for (k v) on props by #'cddr
                                                     unless (member k '(:count :stride)) append (list k (bus-put v `(("I" . ,i)))))))))))

  (defun bl-memory (line) (or (bl line :ram) (bl line :rom)))

  (defun busmap-has-p (map words)
    "has a line of MAP, or of a map that it goes on to, one of WORDS?"
    (some (lambda (l) (or (intersection words l) (let ((on (second (member :map l)))) (and on (busmap-has-p on words)))))
          (third (find-busmap map))))

  (defun bus-map-answer (line key words)
    "what LINE's :map says to the map's question KEY (:flat, :rom-p, :fetch, :peek); nil where it has nothing with WORDS in it"
    (or (getf (second (find-busmap (bl line :map))) key)
        (when (busmap-has-p (bl line :map) words)
          (error "DEFBUSMAP: ~S goes on to the map ~S, which has a line with ~{~S~^ or ~} and no ~S of its own to ask" (bl-name line) (bl line :map) words key))))

  (defun bus-map-flat (line miss)
    "where in the guest memory LINE's :map has the byte at A"
    (let ((flat (bus-map-answer line :flat '(:ram :rom :flat))))
      (cond ((null flat) miss)
            ((equal (second flat) miss) `(,(first flat) a))
            (t (error "DEFBUSMAP: ~S goes on to the map ~S, whose :flat says ~S where there is no memory, and here it is ~S"
                      (bl-name line) (bl line :map) (second flat) miss)))))

  (defun bus-map-there (line)
    "does LINE's :map answer a read of the byte at A?"
    `(,(or (getf (second (find-busmap (bl line :map))) :there)
           (error "DEFBUSMAP: ~S goes on to the map ~S, which has no :there of its own to ask" (bl-name line) (bl line :map)))
      a))

  (defparameter *bus-fetch* nil "the bits of the instruction, while a map's :fetch is made")

  (defun bus-map-fetch (line)
    "the function of LINE's :map that fetches an instruction, nil where it has none to give"
    (let ((fetch (bus-map-answer line :fetch '(:ram :rom :fetch))))
      (when (and fetch (not (eql (second fetch) *bus-fetch*)))
        (error "DEFBUSMAP: ~S goes on to the map ~S, whose :fetch has ~S bits, and here it has ~S" (bl-name line) (bl line :map) (second fetch) *bus-fetch*))
      (first fetch)))

  (defun bus-map-fn (line dir n)
    "the function of LINE's :map for an access of N bits; nil for a peek when that map makes none"
    (destructuring-bind (map options lines) (find-busmap (bl line :map))
      (declare (ignore lines))
      (let* ((peeks (if (eq dir :peek) (bus-map-answer line :peek '(:ram :rom :peek :quiet)) (getf options :peek))) (peek (find n peeks :key (lambda (p) (if (consp p) (first p) p)))))
        (cond ((and (eq dir :peek) (or peek (null peeks))) (if (consp peek) (second peek) (and peek (bus-fn map "PEEK" n))))
              ((or (eq dir :peek) (not (member n (getf options :sizes '(8 16 32 64)))))
               (error "DEFBUSMAP: ~S goes on to the map ~S, and that has no ~(~A~) of ~D bits" (bl-name line) map dir n))
              (t (bus-fn map (symbol-name dir) n))))))

  (defun bus-map-check (prefix line order masked)
    "LINE's :map gives an access the same bytes and the same mask as PREFIX does"
    (destructuring-bind (map options lines) (find-busmap (bl line :map))
      (declare (ignore lines))
      (cond ((getf options :state) (error "DEFBUSMAP ~S: ~S: ~S is a CPU's window (:state), no map that has a function a size" prefix (bl-name line) map))
            ((bus-data-lanes map) (error "DEFBUSMAP ~S: ~S: ~S is a CPU's own bus, and its writes take the data lines" prefix (bl-name line) map))
            ((not (eq (not masked) (not (getf options :lanes)))) (error "DEFBUSMAP ~S: ~S: one of ~S and ~S has :lanes t, and a mask of the bits written" prefix (bl-name line) prefix map))
            ((not (eq order (getf options :order order))) (error "DEFBUSMAP ~S: ~S: ~S is ~S and ~S is ~S" prefix (bl-name line) prefix order map (getf options :order))))))

  (defun bl-answers-p (line dir)
    "has LINE the direction DIR, :read or :write?"
    (and (not (eq (bl line :access) (if (eq dir :read) :wo :ro)))
         (cond ((bl line :ram) t)
               ((bl line :rom) (eq dir :read))
               ((bl line :map) (or (eq dir :read) (not (eq (getf (second (find-busmap (bl line :map))) :access) :ro))))
               (t (or (bl line :value) (bl line dir))))
         t))

  (defun bl-always-p (line dir)
    "does LINE end the search in its range: no condition, and no write that goes on?"
    (not (or (bl line :when) (bl line :window) (bl line :sizes) (bl line :limit) (bl-test line) (and (eq dir :write) (bl line :also)))))

  (defun bus-lines-of (lines n)
    "the lines that answer an access of N bits"
    (loop for l in lines
          when (or (null (bl l :sizes)) (member n (bl l :sizes)))
            collect (if (bl l :sizes)
                        (make-bus-line :name (bl-name l) :lo (bl-lo l) :hi (bl-hi l) :test (bl-test l)
                                       :props (loop for (k v) on (bl-props l) by #'cddr unless (eq k :sizes) append (list k v)))
                        l)))

  (defun bus-chain (lines at dir)
    "the lines that can answer the address AT, in order, up to the first that always does"
    (loop for l in lines
          when (and (<= (bl-lo l) at) (< at (bl-hi l)) (bl-answers-p l dir))
            collect l into chain and do (when (bl-always-p l dir) (return chain))
          finally (return chain)))

  (defun bus-segments (lines space dir)
    "((LO HI CHAIN) ...) over the whole space, neighbours with the same chain made one"
    (let ((edges (sort (remove-duplicates (append (list 0 space) (mapcar #'bl-lo lines) (mapcar #'bl-hi lines))) #'<))
          (out nil))
      (loop for (lo hi) on edges while hi
            do (let ((chain (bus-chain lines lo dir)))
                 (if (and out (equal (third (first out)) chain))
                     (setf (second (first out)) hi)
                     (push (list lo hi chain) out))))
      (reverse out)))

  (defun bus-shadowed (prefix lines space)
    "a line that no address reaches in any direction is a slip"
    (let ((seen (append (mapcan (lambda (s) (copy-list (third s))) (bus-segments lines space :read))
                        (mapcan (lambda (s) (copy-list (third s))) (bus-segments lines space :write)))))
      (dolist (l lines)
        (unless (member l seen)
          (error "DEFBUSMAP ~S: ~S never answers: the lines before it cover it" prefix (bl-name l))))))

  (defun bus-crossings (segments bytes)
    "SEGMENTS, and before each edge the last BYTES-1 addresses, from which an access crosses it: :split. The end of
the space is one too: the access goes on at 0"
    (loop for (lo hi chain) in segments
          for from = (max lo (- hi (1- bytes)))
          when (< lo from) collect (list lo from chain)
          when (< from hi) collect (list from hi :split)))

  (defun bus-line-weight (l)
    (or (bl l :share)
        (if (or (bl-memory l)
                (and (consp (bl l :value))
                     (eq (first (bl l :value)) 'aref)
                     (>= (- (bl-hi l) (bl-lo l)) 4096)))
            100000
            1000)))

  (defun bus-seg-weights (segments)
    "per-segment weights: max over each segment's chain, splitting any line's weight across its fragments
     so a background region with MMIO holes does not outvote contiguous memory"
    (let ((counts (make-hash-table :test 'eq)))
      (dolist (s segments)
        (let ((c (third s)))
          (when (consp c)
            (dolist (l c) (incf (gethash l counts 0))))))
      (map 'vector
           (lambda (s)
             (let ((c (third s)))
               (cond ((eq c :split) 0)
                     ((null c) 1)
                     (t (reduce #'max c :key (lambda (l) (max 1 (floor (bus-line-weight l) (gethash l counts 1)))))))))
           segments)))

  (defun bus-tree (segments leaf)
    "the decode: optimal weighted binary search tree minimizing sum(weight * depth),
     breaking ties by balanced weight split; (funcall LEAF SEGMENT) at the ends"
    (let ((m (length segments)))
      (cond ((= m 1) (funcall leaf (first segments)))
            ((<= m 64)
             (let* ((segs (coerce segments 'vector))
                    (sw (bus-seg-weights segments))
                    (w (make-array (1+ m) :initial-element 0))
                    (dp (make-array (* (1+ m) (1+ m)) :initial-element 0))
                    (cut (make-array (* (1+ m) (1+ m)) :initial-element 0))
                    (stride (1+ m)))
               (dotimes (i m) (setf (aref w (1+ i)) (+ (aref w i) (aref sw i))))
               (loop for len from 2 to m do
                 (loop for i from 0 to (- m len)
                       for j = (+ i len)
                       for wt = (- (aref w j) (aref w i))
                       for best-c = nil
                       for best-imb = nil
                       for best-k = (+ i (floor len 2))
                       for mid = (+ i (floor len 2))
                       do (if (= wt 0)
                              (setf (aref dp (+ (* i stride) j)) 0
                                    (aref cut (+ (* i stride) j)) best-k)
                              (progn
                                (loop for k from (1+ i) below j
                                      for c = (+ wt (aref dp (+ (* i stride) k)) (aref dp (+ (* k stride) j)))
                                      for lw = (- (aref w k) (aref w i))
                                      for imb = (abs (- lw (- wt lw)))
                                      do (when (or (null best-c) (< c best-c)
                                                   (and (= c best-c) (< imb best-imb))
                                                   (and (= c best-c) (= imb best-imb) (< (abs (- k mid)) (abs (- best-k mid)))))
                                           (setq best-c c best-imb imb best-k k)))
                                (setf (aref dp (+ (* i stride) j)) best-c
                                      (aref cut (+ (* i stride) j)) best-k)))))
               (labels ((emit (i j)
                          (if (= (- j i) 1)
                              (funcall leaf (aref segs i))
                              (let ((k (aref cut (+ (* i stride) j))))
                                `(if (< a ,(first (aref segs k)))
                                     ,(emit i k)
                                     ,(emit k j))))))
                 (emit 0 m))))
            (t
             (let* ((sw (bus-seg-weights segments))
                    (total (reduce #'+ sw))
                    (best-i (let ((best nil) (cost nil) (sum 0))
                              (loop for i from 1 below m
                                    do (incf sum (aref sw (1- i)))
                                       (let ((c (max sum (- total sum))))
                                         (when (or (null cost) (< c cost)) (setq cost c best i))))
                              best)))
               `(if (< a ,(first (nth best-i segments)))
                    ,(bus-tree (subseq segments 0 best-i) leaf)
                    ,(bus-tree (nthcdr best-i segments) leaf)))))))

  (defun bus-put (form alist)
    "FORM with each symbol that has a name of ALIST replaced"
    (cond ((null form) nil)
          ((symbolp form) (let ((e (and (not (keywordp form)) (assoc (symbol-name form) alist :test #'string=))))
                            (if e (cdr e) form)))
          ((consp form) (cons (bus-put (car form) alist) (bus-put (cdr form) alist)))
          (t form)))

  (defun bl-off (line)
    "the access's offset in LINE, under a mask of the line's size: ctil then knows that it is no negative number"
    (let ((off (cond ((and (bl line :window) (bl line :lane)) `(ash win ,(- (integer-length (1- (second (bl line :lane)))))))
                     ((bl line :window) 'win)
                     ((bl line :lane)
                      `(ash (logand (- a ,(bl-lo line)) ,(1- (ash 1 (integer-length (1- (- (bl-hi line) (bl-lo line)))))))
                            ,(- (integer-length (1- (second (bl line :lane)))))))
                     ((bl-test line) `(logand a ,(logandc2 (1- (- (bl-hi line) (bl-lo line))) (car (bl-test line)))))
                     (t (let ((low (1- (ash 1 (integer-length (1- (- (bl-hi line) (bl-lo line))))))))
                          (cond ((= 0 (logand (bl-lo line) low)) `(logand a ,low))
                                (t `(logand (- a ,(bl-lo line)) ,low)))))))
          (n (bl line :mirror)))
      (cond ((not n) off)
            ((bl line :lane) `(logand ,off ,(1- n)))
            ;; the base is a multiple of the mirror: the address's own low bits
            ((and (not (bl-test line)) (not (bl line :window)) (= 0 (logand (bl-lo line) (1- n)))) `(logand a ,(1- n)))
            (t `(logand ,off ,(1- n))))))

  (defun bus-part (line dir n)
    "the bits of the device's word when an access of N bits is to be made of a part of it, or nil"
    (let ((part (bl line :part)))
      (and part (< n (bl line :width)) (or (member part '(t :lines)) (not (eq dir :write))) (bl line :width))))

  (defun bus-access-names (line n value &optional word)
    "what the names in a line's forms stand for: the access of N bits, or the WORD (its bits) that it is a part of"
    (let ((low (if word (1- (floor word 8)) 0)) (off (bl-off line)))
      `(("OFF" . ,(if word `(logand ,off ,(logxor low (max *bus-top* #xFFFFFFFF))) off))
        ("A" . ,(cond ((not word) 'a)
                      ((bl line :window) `(- a (logand ,off ,low)))
                      (t `(logand a ,(logxor low (max *bus-top* #xFFFFFFFF))))))
        ("BYTES" . ,(floor (or word n) 8)) ("V" . ,value) ("GIVEN" . given) ("LINES" . lines)
        ,@(when *bus-masked* '(("MASK" . mask))))))

  (defun bus-device-form (names key form)
    "FORM, a line's :read or another, with NAMES (BUS-ACCESS-NAMES) put in"
    (flet ((is (name) (cdr (assoc name names :test #'string=))))
      (cond ((eq form :ignored) nil)
            ((and form (symbolp form) (not (assoc (symbol-name form) names :test #'string=)))
             (if *bus-masked*
                 `(,form ,(is "OFF") ,@(when (eq key :write) (list (is "V") 'mask)))
                 `(,form ,(is "OFF") ,(is "BYTES") ,@(when (eq key :write) (list (is "V"))))))
            (t (bus-put form names)))))

  (defun bus-memory-name (name)
    "MEM-READ or MEM-WRITE as the map's own package sees it"
    (or (find-symbol name *package*) (find-symbol name (find-package :core))))

  (defun bus-watch-check (prefix line)
    "an error when LINE writes memory that a recompiler reads code from and nobody hears of it"
    (let ((watch (cdr (assoc (package-name *package*) *code-watches* :test #'string=)))
          (props (bl-props line)))
      (when (and watch (getf props :ram) (bl-answers-p line :write)
                 (eq (bus-memory-name (if (getf props :wide) "WMEM-WRITE" "MEM-WRITE")) (if (getf props :wide) 'wmem-write 'mem-write))
                 (null (getf props :after)) (eq (getf props :after-write 'unsaid) 'unsaid)
                 (some (lambda (view)
                         (let ((base (+ view (getf watch :base))))
                           (and (< (bl-lo line) (+ base (getf watch :bytes))) (< base (bl-hi line)))))
                       (cons 0 (getf watch :views))))
        (error "DEFBUSMAP ~S: ~S writes memory that a recompiler reads code from (DEFINE-CODE-WATCH): :after-write (code-line-check ...), or :after-write nil where another tells it"
               prefix (bl-name line)))))

  (defun bus-store-form (place value)
    "VALUE stored into PLACE; into some bits of a wider one when it is (ldb (byte WIDTH LOW) WIDER)"
    (if (and (consp place) (symbolp (first place)) (string= (symbol-name (first place)) "LDB"))
        (destructuring-bind (width low) (rest (second place))
          (unless (and (integerp width) (integerp low)) (error "DEFBUSMAP: the :value ~S is at bits that are no numbers" place))
          (let ((wider (third place)) (ones (1- (ash 1 width))))
            `(setf ,wider (logior (logand ,wider (lognot ,(ash ones low))) (ash (logand ,value ,ones) ,low)))))
        `(setf ,place ,value)))

  (defun bus-identity-mem-p (line)
    "T when LINE's guest-memory address equals the bus address A directly (lo == memory base, no mirror/from/wraps/window/test/lane)."
    (let ((mem (bl-memory line)))
      (and mem (not (bl-test line)) (not (bl line :window)) (not (bl line :mirror))
           (not (bl line :from)) (not (bl line :wraps)) (not (bl line :lane))
           (or (integerp mem) (and (symbolp mem) (constantp mem)))
           (= (eval mem) (bl-lo line)))))

  (defun bus-line-form (line dir n order aligned)
    "LINE's own access; memory's position is POS, bound by BUS-CHAIN-FORM"
    (let* ((word (bus-part line dir n)) (names (bus-access-names line n 'v word)) (peek (eq dir :peek)) (write (eq dir :write))
           (id-mem (bus-identity-mem-p line))
           (shift (when word
                    ;; on an aligned bus the access is the one at a multiple of its size, whatever the address says
                    (let ((at `(logand ,(bl-off line) ,(if aligned (floor (- word n) 8) (1- (floor word 8))))))
                      `(* 8 ,(if (eq order :be) `(- ,(floor (- word n) 8) ,at) at)))))
           (place (when (bl line :value) (bus-put (bl line :value) names))))
      (labels ((around (once each value)
                 (unless peek
                   (loop for form in (list (bl line once) (bl line each))
                         when form collect (bus-device-form (bus-access-names line n value) nil form))))
               (device (bits)
                 (let ((form (cond ((bl line :map) (list (if *bus-fetch* (bus-map-fetch line) (bus-map-fn line (if peek :peek :read) bits)) 'a))
                                   (t (or (and peek (bl line :peek)) (bl line :read))))))
                   `(ldb (byte ,bits 0) ,(if form (bus-device-form names :read form) place))))
               (store ()
                 (cond ((bl line :map) `(,(bus-map-fn line :write n) a v ,@(when *bus-masked* '(mask))))
                       ((bl line :write) (bus-device-form names :write (bl line :write)))
                       (t (let ((m (bl line :store-mask)) (new (merged place))) (bus-store-form place (if m `(logand ,new ,m) new))))))
               (merged (old)
                 (if *bus-masked* `(logior (logand ,old (logxor mask ,(1- (ash 1 n)))) (logand v mask)) 'v)))
        (if write
            `(progn ,@(around :before-write :before 'v)
                    ,(cond ((bl line :ram)
                            (flet ((mem (name &rest value)
                                     `(,(bus-memory-name (format nil "~A~A" (if (bl line :wide) "WMEM-" "MEM-") name))
                                       ,n ,(if id-mem 'a `(+ ,(bl line :ram) pos)) ,@value ,order)))
                              (mem "WRITE" (merged (mem "READ")))))
                           ((eq (bl line :write) :ignored) nil)
                           ;; the device latches the whole word that is on the data lines
                           ((and word (eq (bl line :part) :lines)) `(let ((v lines)) (declare (type u32 v)) ,(store)))
                           (word
                            `(let* ((shift ,shift) (old ,(device word))
                                    (v (logior (logand old (lognot (ash ,(1- (ash 1 n)) shift))) (ash v shift))))
                               (declare (type (integer 0 ,(- word n)) shift) (type ,(bus-size-type word) old v))
                               ,(store)))
                           (t (store)))
                    ,@(around :after-write :after 'v)
                    nil)
            (let ((read (cond ((bl-memory line)
                               `(,(bus-memory-name (if (bl line :wide) "WMEM-READ" "MEM-READ"))
                                 ,n ,(if id-mem 'a `(+ ,(bl-memory line) pos)) ,order))
                              (word `(let ((shift ,shift) (word ,(device word)))
                                       (declare (type (integer 0 ,(- word n)) shift) (type ,(bus-size-type word) word))
                                       (ldb (byte ,n 0) (ash word (- shift)))))
                              (t (device n))))
                  (before (around :before-read :before 0)) (after (around :after-read :after 'r)))
              (when after
                (setq read `(let ((r ,read)) (declare (type ,(bus-size-type n) r)) ,@after r)))
              (if before `(progn ,@before ,read) read))))))

  (defun bus-peeks-p (line n)
    (or (bl-memory line) (and (bl line :map) (bus-map-fn line :peek n)) (bl line :quiet) (bl line :peek) (and (bl line :value) (not (bl line :read)))))

  (defun bus-chain-form (chain dir n order width aligned split miss)
    "the access of N bits by the lines of CHAIN, then MISS; SPLIT is the access in two halves"
    (if (null chain)
        miss
        (let* ((l (first chain)) (bytes (floor n 8)) (memory (bl-memory l))
               (id-mem (and memory (bus-identity-mem-p l)))
               (mirror (bl l :mirror)) (from (bl l :from)) (wraps (bl l :wraps)) (limit (bl l :limit))
               (next (if (bl-always-p l dir) nil (bus-chain-form (rest chain) dir n order width aligned split miss)))
               (bytewise (and (bl l :lane) (> n 8)))
               (body (cond ((< (min (if (bl l :lane) 8 (or (bl l :width) n)) (or width n)) n) split)
                           ((and (eq dir :peek) (not (bus-peeks-p l n))) miss)
                           ((eq dir :rom-p) (if (bl l :map)
                                                (let ((fn (bus-map-answer l :rom-p '(:rom)))) (and fn `(,fn a)))
                                                (and (bl l :rom) t)))
                           ((eq dir :there) (if (bl l :map) (bus-map-there l) t))
                           ((eq dir :flat) (cond (id-mem 'a)
                                                 (memory `(+ ,memory pos))
                                                 ((bl l :map) (bus-map-flat l miss))
                                                 ((bl l :flat) (bus-put (bl l :flat) (bus-access-names l n 'v nil)))
                                                 (t miss)))
                           (t (bus-line-form l dir n order aligned))))
               (tests (remove nil (list (bl l :when)
                                        (and (bl-test l) (not bytewise) `(= (logand a ,(car (bl-test l))) ,(cdr (bl-test l))))))))
          (when (and mirror (> bytes 1) (not aligned) (not (eq body split)))
            (setq body `(if (> ,(bl-off l) ,(- mirror bytes)) ,split ,body)))
          (let ((word (bus-part l dir n)))
            (when (and word (> bytes 1) (not aligned))
              (setq body `(if (> (logand ,(bl-off l) ,(1- (floor word 8))) ,(floor (- word n) 8)) ,split ,body))))
          ;; each byte of an access that a chip on one lane has a part in is decoded again, and finds its own place
          (when (and limit (not bytewise)) (setq body `(if (<= (+ pos ,bytes) ,limit) ,body ,(if (eq dir :write) `(progn ,next nil) next))))
          (when (and memory (not bytewise) (or (not id-mem) limit))
            (let ((pos (if from `(+ ,from ,(bl-off l)) (bl-off l)))
                  (ty (if (bl l :wide) 'u64 'u32)))
              (setq body
                    (cond ((not wraps)
                           `(let ((pos ,pos)) (declare (type ,ty pos)) ,body))
                          ((and (integerp wraps) (> wraps 0) (= (logand wraps (1- wraps)) 0))
                           `(let ((pos (logand ,pos ,(1- wraps)))) (declare (type ,ty pos)) ,body))
                          (t
                           `(let* ((w ,wraps) (p ,pos)
                                   (pos (cond ((< p w) p)
                                              ((and (> w 0) (= (logand w (- w 1)) 0)) (logand p (- w 1)))
                                              (t (mod p w)))))
                              (declare (type ,ty p pos))
                              ,body))))))
          (cond ((bl l :window)
                 ;; WIN is the place in the window, far above LEN for an address before it
                 (destructuring-bind (base len) (bl l :window)
                   (let ((cross (and (> bytes 1) (not aligned))))
                     `(let ((win (logand (- a ,base) ,(max *bus-top* #xFFFFFFFF))) (len ,len))
                        (declare (type ,(bus-address-type) win) (type u64 len))
                        (if (and ,@tests ,(if cross
                                              `(or (< win len) (and (>= win ,(- (+ (max *bus-top* #xFFFFFFFF) 2) bytes)) (/= len 0)))
                                              '(< win len)))
                            ,(if cross `(if (<= (+ win ,bytes) len) ,body ,split) body)
                            ,next)))))
                ((and (eq dir :write) (bl l :also))
                 `(progn ,(if tests `(when (and ,@tests) ,body) body) ,next nil))
                (tests `(if ,(if (rest tests) `(and ,@tests) (first tests)) ,body ,next))
                (t body)))))

  (defun bus-open-form (n open) (loop for i below (floor n 8) sum (ash open (* 8 i))))

  (defun bus-data-lanes (prefix)
    "the sizes in bits of the writes that give PREFIX the CPU's 32 data lines, not the value (DEFBUS :lanes, bus.lisp)"
    ;; PREFIX may be written in a package that has the CPU's functions imported and not the prefix: the functions say whose it is
    (let ((sizes nil) (home (symbol-package (bus-fn prefix "WRITE" 8))))
      (maphash (lambda (state mem)
                 (when (eq (symbol-package state) home) (setq sizes (getf (getf mem :busflat) :lanes))))
               *mems*)
      sizes))

  (defun bus-lane-shift (n order)
    "where in the 32 data lines an access of N bits at A lies"
    (let ((m (- 4 (floor n 8))))
      `(* 8 ,(if (eq order :be) `(- ,m (logand a ,m)) `(logand a ,m)))))

  (defun bus-split-form (fn n order dir mask stop &optional lanes)
    "FN, the function of half of N bits, at A and past it, the lower address first. LANES are the sizes in bits of the
functions that take the data lines: both halves are on the same ones"
    (let* ((h (/ n 2)) (next `(logand (+ a ,(floor h 8)) ,mask)) (be (eq order :be))
           (whole (and (member h lanes) (if (member n lanes) 'lines 'v))))
      (if (eq dir :write)
          `(progn (,fn a ,(or whole (if be `(ldb (byte ,h ,h) v) `(ldb (byte ,h 0) v))))
                  ,(let ((second `(,fn ,next ,(or whole (if be `(ldb (byte ,h 0) v) `(ldb (byte ,h ,h) v))))))
                     (if stop `(unless ,stop ,second) second))
                  nil)
          (let ((join `(let ((s (,fn ,next)))
                         (declare (type ,(bus-size-type h) s))
                         ,(if be `(logior (ash r ,h) s) `(logior r (ash s ,h))))))
            `(let ((r (,fn a)))
               (declare (type ,(bus-size-type h) r))
               ,(if (and stop (not (eq dir :peek))) `(if ,stop 0 ,join) join))))))

  (defun bus-access-defun (name dir n body mask order &key (drop 0) lanes)
    "NAME: BODY with the address under MASK, without its bits DROP (GIVEN has them). With LANES its second argument is
the 32 data lines, LINES, and V the access's part of them; without, LINES is V in its lanes and 0 beside it. In a map with
:lanes t a write has a third, the MASK of the bits written. DIR is :read, :write or :peek, or what gives no data: :rom-p, :there, :flat"
    (let ((write (eq dir :write)) (masked (and *bus-masked* (eq dir :write))) (given (bus-named-in body '("GIVEN"))) (lines (and (not lanes) (bus-named-in body '("LINES")))))
      (when (and lines (not write)) (error "DEFBUSMAP: ~S: a form has LINES, and only a write has them" name))
      (flet ((masked (m) (if (= m #xFFFFFFFF) 'a `(logand a ,m))) (type () (bus-address-type (logandc2 mask drop))))
        `(defun ,name (a ,@(when write (if lanes '(lines) '(v))) ,@(when masked '(mask)))
           (declare (type ,(type) a) ,@(when write (if lanes '((type u32 lines)) `((type ,(bus-size-type n) v ,@(when masked '(mask)))))))
           (let (,@(when given `((given ,(masked mask))))
                 ,@(when lanes `((v (ldb (byte ,n ,(bus-lane-shift n order)) lines))))
                 ,@(when lines `((lines ,(if (< n 32) `(wrap 32 (ash v ,(bus-lane-shift n order))) 'v))))
                 (a ,(masked (logandc2 mask drop))))
             (declare (type ,(type) a ,@(when given '(given))) (ignorable a ,@(when lanes '(v)))
                      ,@(when lanes `((type ,(bus-size-type n) v)))
                      ,@(when lines `((type ,(if (< n 32) 'u32 (bus-size-type n)) lines))))
             ;; ctil's evaluator stops at a value that is wider than the access, and a kit cuts it
             ,(if (member dir '(:read :peek)) `(the ,(bus-size-type n) ,body) body))
           ,@(when write '(nil))))))

  (defun busmap-edges (prefix)
    "each address where one of PREFIX's lines begins or ends, for a sweep"
    (destructuring-bind (name options lines) (find-busmap prefix)
      (let ((bits (getf options :bits 32)))
        (sort (remove-duplicates (loop for l in (mapcar (lambda (l) (parse-bus-line name bits l)) (bus-rows name lines))
                                       collect (bl-lo l) collect (bl-hi l)
                                       when (bl l :map) append (remove-if-not (lambda (a) (< (bl-lo l) a (bl-hi l))) (busmap-edges (bl l :map)))))
              #'<))))

  (defun bus-order (prefix order sizes)
    "ORDER, which a map says where one of its accesses has more than a byte"
    (cond (order order)
          ((every (lambda (n) (eql n 8)) sizes) :be)
          (t (error "DEFBUSMAP ~S: say :order :be or :le: it has accesses of more than a byte" prefix))))

  (defun bus-window-map (prefix state order sizes mask-given default devices)
    "the bus functions with the window of DEVICES in every access (bus.lisp)"
    (dolist (d devices)
      (unless (if (bus-ram-p d)
                  (not (or (getf (cdddr d) :read) (getf (cdddr d) :write)))
                  (and (getf (cdddr d) :read) (getf (cdddr d) :write)))
        (error "DEFBUSMAP ~S: ~S is a device with :read and :write, or RAM (:ram t) with neither" prefix d)))
    (when (zerop (count-if-not #'bus-ram-p devices))
      (error "DEFBUSMAP ~S: a map with :state needs at least one non-RAM device" prefix))
    (when mask-given
      (unless (and (integerp mask-given) (plusp mask-given) (<= mask-given #xFFFFFFFF))
        (error "DEFBUSMAP ~S: :addr-mask ~S must be an integer in 1..#xFFFFFFFF" prefix mask-given)))
    (when default
      (unless (and (listp default) (getf default :read) (getf default :write))
        (error "DEFBUSMAP ~S: :default ~S needs :read and :write" prefix default)))
    (let* ((share (reduce #'+ devices :key (lambda (d) (getf (cdddr d) :share 0))))
           (mech (bus-mmio-mechanism state :share share :ndevices (count-if-not #'bus-ram-p devices)))
           (flat (getf (find-mem state) :busflat))
           (mask (or mask-given (getf flat :addr-mask)))
           (flat-spec (if (and mask (eql mask (getf flat :addr-mask)))
                          (let ((copy (copy-list flat))) (remf copy :addr-mask) copy)
                          flat))
           (av (if mask 'ma 'a)))
      (unless (eq mech :call)
        (error "DEFBUSMAP ~S: the ~S mechanism has no host side yet (src/core/bus.lisp)" prefix mech))
      (when (intersection sizes (getf flat :lanes))
        (error "DEFBUSMAP ~S: no map under the writes' data lanes ~S (DEFBUS :lanes)" prefix (getf flat :lanes)))
      (flet ((wrap-mask (body)
               (if mask
                   `(let ((ma (logand a ,mask)))
                      (declare (type u32 ma))
                      ,body)
                   body)))
        `(progn
           (eval-when (:compile-toplevel :load-toplevel :execute)
             (setf (getf (gethash ',state *mems*) :busmap)
                   '(:prefix ,prefix :mechanism ,mech :devices ,devices
                     ,@(when mask `(:addr-mask ,mask))
                     ,@(when default `(:default ,default)))))
           ,@(loop for n in sizes
                   collect `(defun ,(bus-fn prefix "READ" n) (a)
                              (declare (type u32 a))
                              ,(wrap-mask
                                (bus-dispatch-form devices av n
                                                   `(with-isa (,state) ,(bus-flat-form flat-spec n av order))
                                                   nil nil default mask))))
           ,@(loop for n in sizes
                   collect `(defun ,(bus-fn prefix "WRITE" n) (a v)
                              (declare (type u32 a) (type ,(bus-size-type n) v))
                              ,(wrap-mask
                                (bus-dispatch-form devices av n
                                                   `(with-isa (,state) ,(bus-flat-form flat-spec n av order 'v))
                                                   t 'v default mask))
                              nil))))))

  (defun bus-table-map (prefix lines &key for bits mask order sizes width aligned open default stop access peek rom-p there flat fetch masked)
    "the bus functions of a whole table"
    (let* ((space (ash 1 bits)) (*bus-top* (1- space)) (*bus-masked* masked) (mask (or mask (1- space)))
           (all (mapcar (lambda (l) (parse-bus-line prefix bits l)) (bus-rows prefix lines)))
           (lanes (bus-data-lanes prefix)) (forms nil))
      (unless (<= 1 bits 60) (error "DEFBUSMAP ~S: ~S address bits, and 1 to 60 are built" prefix bits))
      (unless lines (error "DEFBUSMAP ~S: no line" prefix))
      (when (and (eq (symbol-package prefix) (find-package :core)) (not (eq *package* (find-package :core))))
        (error "DEFBUSMAP ~S: the name is CORE's, so its functions would be: call it ~A-MAP" prefix prefix))
      (unless (member aligned '(nil t :even :own)) (error "DEFBUSMAP ~S: :aligned ~S is not t, :even or :own" prefix aligned))
      (unless (member order '(:be :le)) (error "DEFBUSMAP ~S: :order ~S is not :be or :le" prefix order))
      (unless (or open default) (error "DEFBUSMAP ~S: say what an address gives that no line has: :open or :default" prefix))
      (when (and open default) (error "DEFBUSMAP ~S: :open and :default both" prefix))
      (when open (unless (<= 0 open 255) (error "DEFBUSMAP ~S: :open ~S is no byte" prefix open)))
      (when (and lanes (not aligned))
        (error "DEFBUSMAP ~S: say :aligned: a write of ~D bits gives the data lines (DEFBUS :lanes), and one that crosses them has none" prefix (first lanes)))
      (dolist (f for)
        (loop for (key) on (if (consp f) (rest f)) by #'cddr
              unless (member key '(:bits :sizes :width :none :before :before-read :before-write :after :after-read :after-write :translate))
                do (error "DEFBUSMAP ~S: :for ~S has no word ~S" prefix (first f) key))
        (let ((none (and (consp f) (getf (rest f) :none))) (own (and (consp f) (getf (rest f) :sizes sizes))))
          (when (and none (not (and (= (length none) 2) (consp (first none)) (subsetp (first none) '(8 16 32 64 128)))))
            (error "DEFBUSMAP ~S: :for ~S's :none ~S is not ((BITS ..) FORM)" prefix (first f) none))
          (let ((translate (and (consp f) (getf (rest f) :translate))))
            (when (and translate (not (and (consp translate) (consp (first translate)) (<= 1 (length translate) 2))))
              (error "DEFBUSMAP ~S: :for ~S's :translate ~S is not (FORM [MISS])" prefix (first f) translate)))
          (when (intersection (first none) own)
            (error "DEFBUSMAP ~S: :for ~S has accesses of ~D bits and has none (:none)" prefix (first f) (first (intersection (first none) own))))))
      (when masked
        (unless (= (length sizes) 1) (error "DEFBUSMAP ~S: :lanes t with :sizes ~S: a mask goes with one size, the bus's word" prefix sizes))
        (when (or for lanes) (error "DEFBUSMAP ~S: :lanes t, and a CPU's bus (~S) gives no mask" prefix (if for (first (first for)) prefix)))
        (let ((l (find-if (lambda (l) (or (bl l :part) (bl l :lane))) all)))
          (when l (error "DEFBUSMAP ~S: ~S: :lanes t gives a line the whole word and its mask, :part and :lane a part of it" prefix (bl-name l)))))
      (dolist (l all) (bus-watch-check prefix l) (when (bl l :map) (bus-map-check prefix l order masked)))
      (let ((l (and (not fetch) (find-if (lambda (l) (bl l :fetch)) all))))
        (when l (error "DEFBUSMAP ~S: ~S has a :fetch, and the map makes no function of it" prefix (bl-name l))))
      (let ((l (and (not flat) (find-if (lambda (l) (bl l :flat)) all))))
        (when l (error "DEFBUSMAP ~S: ~S has a :flat, and the map makes no function of it" prefix (bl-name l))))
      (bus-shadowed prefix all space)
      (labels ((miss (dir n)
                 (cond (open (if (eq dir :write) nil (bus-open-form n open)))
                       (t (bus-put (if (eq dir :peek) (getf default :peek 0) (getf default dir))
                                   `(("A" . a) ("V" . v) ("BYTES" . ,(floor n 8)) ("GIVEN" . given) ("LINES" . lines)
                                     ,@(when *bus-masked* '(("MASK" . mask))))))))
               (make-access (name dir n half)
                 (let* ((segments (bus-segments (bus-lines-of all n) space (if (eq dir :write) :write :read)))
                        (split (when (> n 8) (if half (bus-split-form half n order dir mask stop lanes) '(no-half))))
                        (drop (dropped n))
                        ;; an access that begins at a multiple of its size crosses nothing where every edge is one
                        (aligned (if (member aligned '(:even :own))
                                     (and (= drop (1- (floor n 8))) (every (lambda (s) (= 0 (logand (first s) drop))) segments))
                                     aligned))
                        (cuts (if (or aligned (= n 8)) segments (bus-crossings segments (floor n 8)))))
                   (let ((body (bus-tree cuts (lambda (s)
                                                (if (eq (third s) :split)
                                                    split
                                                    (bus-chain-form (third s) dir n order width aligned split (miss dir n)))))))
                     (when (bus-named-in body '("NO-HALF"))
                       (error "DEFBUSMAP ~S: an access of ~D bits is made in halves somewhere (an edge, a narrower device), and there is none of ~D" prefix n (/ n 2)))
                     (push (bus-access-defun name dir n body mask order :drop drop :lanes (and (eq dir :write) (member n lanes))) forms))))
               (fetch-access (name n &key default before after)
                 ;; memory, and the devices that say so; an instruction begins at a multiple of its size
                 (let* ((*bus-fetch* n)
                        (lines (remove-if-not (lambda (l) (cond ((bl-memory l) (bl l :fetch t)) ((bl l :map) (bus-map-fetch l)) (t (bl l :fetch))))
                                              (bus-lines-of all n)))
                        (names `(("A" . a) ("V" . r) ("BYTES" . ,(floor n 8)) ("GIVEN" . given)))
                        (body (bus-tree (bus-segments lines space :read)
                                        (lambda (s) (bus-chain-form (third s) :read n order width t '(no-half)
                                                                    (if default (bus-put default names) (miss :read n)))))))
                   (when (bus-named-in body '("NO-HALF")) (error "DEFBUSMAP ~S: a fetch of ~D bits from a narrower device" prefix n))
                   (when after
                     (setq body `(let ((r ,body)) (declare (type ,(bus-size-type n) r)) ,(bus-put after names) r)))
                   (push (bus-access-defun name :read n (if before `(progn ,(bus-put before names) ,body) body) mask order) forms)))
               (dropped (n) (case aligned (:even (if (> n 8) 1 0)) (:own (1- (floor (min n (or width n)) 8))) (t 0)))
               (forms-of (how first then names-of)
                 (loop for key in (list first then) when (getf how key) collect (bus-put (getf how key) names-of)))
               (half-of (names n) (cdr (assoc (/ n 2) names))))
        (let ((sorted (sort (copy-list sizes) #'<)))
          (dolist (dir (if (eq access :ro) '(:read) '(:read :write)))
            (let ((names (mapcar (lambda (n) (cons n (bus-fn prefix (symbol-name dir) n))) sorted)))
              (dolist (e names) (make-access (cdr e) dir (car e) (half-of names (car e))))
              ;; the CPUs' buses over this map
              (dolist (f for)
                (destructuring-bind (cpu . how) f
                  (let* ((mask (logand mask (1- (ash 1 (getf how :bits bits)))))
                         (cpu-width (getf how :width 128)) (lanes (bus-data-lanes cpu)) (write (eq dir :write))
                         (own (mapcar (lambda (n) (cons n (bus-fn cpu (symbol-name dir) n)))
                                      (sort (copy-list (getf how :sizes sizes)) #'<))))
                    (dolist (n (first (getf how :none)))
                      (push (bus-access-defun
                             (bus-fn cpu (symbol-name dir) n) dir n
                             (bus-put (second (getf how :none)) `(("A" . a) ("BYTES" . ,(floor n 8)) ("GIVEN" . given)))
                             mask order :lanes (and write (member n lanes)))
                            forms))
                    (dolist (e own)
                      (let* ((n (car e))
                             (translate (getf how :translate))
                             (names-of `(("A" . ,(if (= 0 (dropped n)) 'a `(logand a ,(logandc2 (if translate *bus-top* mask) (dropped n)))))
                                         ("BYTES" . ,(floor n 8)) ("GIVEN" . ,(if translate 'given 'a))
                                         ("V" . ,(if write 'v 'r)) ("LINES" . lines)))
                             (once (forms-of how :before (if write :before-write :before-read) names-of))
                             (each (forms-of how (if write :after-write :after-read) :after names-of))
                             (call `(,(cdr (assoc n names)) a ,@(when write (list 'v)))))
                        (when (and (not write) (bus-named-in once '("R")))
                          (error "DEFBUSMAP ~S: what ~S does before a read has V, and nothing is read yet" prefix cpu))
                        (push (bus-access-defun
                               (cdr e) dir n
                               (cond ((> n cpu-width)
                                      (bus-split-form (or (half-of own n) (error "DEFBUSMAP ~S: ~S has ~D bits, :width ~D and no access of ~D" prefix cpu n cpu-width (/ n 2)))
                                                      n order dir mask stop lanes))
                                     (t (let ((access (cond (write `(progn ,@once ,call ,@each))
                                                            (each `(let ((r (progn ,@once ,call))) (declare (type ,(bus-size-type n) r)) ,@each r))
                                                            (t `(progn ,@once ,call)))))
                                          (if translate
                                              `(let ((a ,(bus-put (first translate) `(("A" . a) ("BYTES" . ,(floor n 8))))))
                                                 (declare (type ,(bus-address-type) a))
                                                 ,(if (rest translate) `(if (= a ,(second translate)) ,(if write nil 0) ,access) access))
                                              access))))
                               mask order :lanes (and write (member n lanes)))
                              forms))))))))
          (let ((names (mapcar (lambda (p) (if (consp p) (cons (first p) (second p)) (cons p (bus-fn prefix "PEEK" p)))) peek)))
            (dolist (e names) (make-access (cdr e) :peek (car e) (half-of names (car e)))))
          (when fetch
            (unless (and (consp fetch) (member (second fetch) '(8 16 32 64)))
              (error "DEFBUSMAP ~S: :fetch ~S is not (FN BITS :default FORM :before FORM :after FORM)" prefix fetch))
            (apply #'fetch-access fetch))
          (loop for (dir fn) on (list :rom-p rom-p :there there) by #'cddr
                when fn do (push (bus-access-defun
                                  fn dir 8
                                  (bus-tree (bus-segments (bus-lines-of all 8) space :read)
                                            (lambda (s) (bus-chain-form (third s) dir 8 order nil t nil nil)))
                                  mask order)
                                 forms))
          (when flat
            (unless (and (consp flat) (= (length flat) 2)) (error "DEFBUSMAP ~S: :flat ~S is not (FN MISS)" prefix flat))
            (push (bus-access-defun
                   (first flat) :flat 8
                   (bus-tree (bus-segments (bus-lines-of all 8) space :read)
                             (lambda (s) (bus-chain-form (third s) :flat 8 order nil t nil (second flat))))
                   mask order)
                  forms))))
      (reverse forms))))

(defmacro defbusmap (prefix (&rest options &key state for bits mask order (sizes '(8 16 32 64)) width aligned open
                                            default stop access peek rom-p there flat fetch lanes)
                     &body taken)
  "the bus functions of PREFIX from the machine's table (this file's head)"
  (let ((lines (bus-taken-lines prefix options taken)))
    `(progn (eval-when (:compile-toplevel :load-toplevel :execute) (busmap-declare ',prefix ',options ',lines))
            ,@(if state
                  (list (bus-window-map prefix state (bus-order prefix order sizes) sizes (or mask (and bits (1- (ash 1 bits)))) default lines))
                  (bus-table-map prefix lines :for for :bits (or bits 32) :mask mask
                                              :order (bus-order prefix order (append sizes (mapcar (lambda (p) (if (consp p) (first p) p)) peek)))
                                              :sizes sizes :width width
                                              :aligned aligned :open open :default default :stop stop :access access
                                              :peek peek :rom-p rom-p :there there :flat flat :fetch fetch :masked lanes)))))
