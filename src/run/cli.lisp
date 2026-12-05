;;;; cli.lisp - the command line: options declared once, parsed and explained.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (define-options parse usage OPTION...) defines two functions: (PARSE)
;;;; reads the command line into the options' variables -> 0, or -1 after
;;;; saying what is wrong; (USAGE) prints a line per option. An option is
;;;;
;;;;   (:flag "--name" var "what")              VAR becomes 1
;;;;   (:number "--name" var "N" "what")        VAR becomes the next argument, a
;;;;                                            number (decimal or #x hex; a k,
;;;;                                            M or G suffix multiplies by 10^3,
;;;;                                            10^6, 10^9). After "what",
;;;;                                            :range (LO HI), :range (LO nil) for
;;;;                                            LO or more, or :one-of (A B ...)
;;;;                                            names the values it takes: any
;;;;                                            other is refused
;;;;   (:setting "--name" "SETTING" "X" "what") the next argument becomes the
;;;;                                            platform setting SETTING
;;;;                                            (host-arg-setting: unix's
;;;;                                            environment variable KIT_SETTING)
;;;;   (:path "--name" var "X" "what")          VAR becomes the index of the next
;;;;                                            argument (a host path the machine
;;;;                                            reads with host-arg), arg-none
;;;;                                            when the option is not given
;;;;   (:arg var "X" "what")                    VAR becomes the index of the one
;;;;                                            argument that is not an option (a
;;;;                                            second one is refused)
;;;;   (:env "SETTING" "X" "what")              a platform setting with no option:
;;;;                                            a line of the usage text only
;;;;   (:group "text")                          a line of the usage text: a title
;;;;                                            for the options after it
;;;;
;;;; Nothing wrong is taken silently: an option nobody declared, a value that
;;;; is missing, not a number or outside the option's values, and a second
;;;; argument are each refused in one line, the last the binary writes, on the
;;;; platform's error output (OPTION-ERROR), with the value given and, for an
;;;; unknown option, the declared one it is near.
;;;;
;;;; Everything is expanded at build time: an option's name is compared byte
;;;; by byte with the argument (ARG-IS), the usage text is one literal.

(in-package :run)

(defconstant arg-none #xFFFFFFFF)

(defmacro arg-is (i literal)
  "T when command-line argument I is the string LITERAL"
  (let ((v (gensym "I")))
    `(let ((,v ,i))
       (and ,@(loop for c across literal for k from 0
                    collect `(= (host-arg-byte ,v ,k) ,(char-code c)))
            (= (host-arg-byte ,v ,(length literal)) -1)))))

(defun arg-length (i)
  "the length of command-line argument I, or -1 when there is none"
  (declare (type u32 i))
  (if (= (host-arg-byte i 0) -2)
      -1
      (let ((n 0))
        (declare (type u32 n))
        (loop while (>= (host-arg-byte i n) 0) do (setq n (+ n 1)))
        n)))

(defun digit-value (c base)
  "the value of character code C as a digit of BASE, or 255"
  (declare (type s32 c) (type u8 base))
  (let ((d (cond ((and (>= c 48) (<= c 57)) (- c 48))
                 ((and (>= c 97) (<= c 102)) (- c 87))
                 ((and (>= c 65) (<= c 70)) (- c 55))
                 (t 255))))
    (if (< d base) d 255)))

(defconstant arg-bad-number #xFFFFFFFFFFFFFFFF)

(defun arg-number (i)
  "command-line argument I as a number (decimal, or hex after #x or 0x;
   a k, M or G suffix multiplies by 10^3, 10^6, 10^9) -> ARG-BAD-NUMBER
   when it is not one"
  (declare (type u32 i))
  (let ((k 0) (base 10) (v 0) (digits 0))
    (declare (type u32 k digits) (type u8 base) (type u64 v))
    (when (and (or (= (host-arg-byte i 0) 35) (= (host-arg-byte i 0) 48))   ; "#x", "0x"
               (= (host-arg-byte i 1) 120))
      (setq k 2 base 16))
    (loop
      (let ((d (digit-value (host-arg-byte i k) base)))
        (when (= d 255) (return))
        (when (> v (floor (- arg-bad-number 16) base)) (return-from arg-number arg-bad-number))
        (setq v (+ (* v base) d) k (+ k 1) digits (+ digits 1))))
    (let* ((c (host-arg-byte i k))
           (scale (cond ((= c 107) 1000) ((= c 77) 1000000) ((= c 71) 1000000000) (t 1))))
      (declare (type u64 scale))
      (when (> scale 1) (setq k (+ k 1)))
      (if (or (= digits 0) (/= (host-arg-byte i k) -1) (> v (floor (- arg-bad-number 1) scale)))
          arg-bad-number
          (* v scale)))))

(defun say-arg (i)
  "print command-line argument I"
  (declare (type u32 i))
  (let ((k 0))
    (declare (type u32 k))
    (loop
      (let ((c (host-arg-byte i k)))
        (when (< c 0) (return))
        (host-write-char c)
        (setq k (+ k 1))))))

(defmacro option-error (&rest body)
  "say an error of the command line: BODY writes it, between the binary's name and where the options are listed,
   as one line of the platform's error output"
  `(progn
     (host-console-error 1)
     (host-write-string "kit: ")
     ,@body
     (host-write-string "; kit --help lists the options")
     (host-newline)
     (host-console-error 0)
     nil))

(defmacro arg-near (i length literal)
  "how near command-line argument I, of LENGTH bytes, is to the string LITERAL: the bytes they share at their
   starts and at their ends when the rest of the longer one is at most 2 bytes and they share more than the
   two dashes, else 0"
  (let ((v (gensym "I")) (a (gensym "A")) (head (gensym "HEAD")) (tail (gensym "TAIL"))
        (n (length literal)))
    (let ((heads n) (tails n))
      (loop for k from (- n 1) downto 0
            do (setq heads `(if (= (host-arg-byte ,v ,k) ,(char-code (char literal k))) ,heads ,k)))
      ;; J bytes agree at the ends so far: the next one back
      (loop for j from (- n 1) downto 0
            do (setq tails `(if (and (> ,a ,j)
                                     (= (host-arg-byte ,v (- ,a ,(+ j 1))) ,(char-code (char literal (- n 1 j)))))
                                ,tails
                                ,j)))
      `(let* ((,v ,i) (,a ,length) (,head ,heads) (,tail ,tails))
         (declare (type u32 ,v ,a ,head ,tail))
         (if (and (> ,head 2) (>= (+ ,head ,tail 2) (max ,a ,n)))
             (+ ,head ,tail)
             0)))))

(defun usage-line (option meta what)
  "the usage line of an option, at build time"
  (let ((left (if meta (format nil "~A ~A" option meta) option)))
    (format nil "  ~22A ~A~%" left what)))

(defun number-values (o)
  "what a :number option's declaration says of its values, at build time -> (TEST TEXT): TEST a form over N
   that is true when N is not one of them, TEXT the words for them; nil when it takes any number"
  (let ((range (getf (nthcdr 5 o) :range)) (one-of (getf (nthcdr 5 o) :one-of)))
    (cond ((and range (null (second range)))
           (list `(< n ,(first range)) (format nil "~D or more" (first range))))
          (range
           (list `(or (< n ,(first range)) (> n ,(second range)))
                 (format nil "~D to ~D" (first range) (second range))))
          (one-of
           (list `(not (or ,@(mapcar (lambda (v) `(= n ,v)) one-of)))
                 (format nil "~{~D~^ or ~}" one-of)))
          (t nil))))

(defmacro define-options (parse usage &rest options)
  (let ((i (intern "I")) (text "")
        (named (remove-if (lambda (o) (member (first o) '(:arg :env :group))) options)))
    (dolist (o options)
      (setq text (concatenate 'string text
                              (ecase (first o)
                                (:flag (usage-line (second o) nil (fourth o)))
                                (:number (usage-line (second o) (fourth o) (fifth o)))
                                ;; a setting's line names its variable too: either sets it
                                (:setting (usage-line (second o) (fourth o)
                                                      (format nil "~A [KIT_~A]" (fifth o) (third o))))
                                (:path (usage-line (second o) (fourth o) (fifth o)))
                                ;; "IMAGE: what it is" in a declaration: the name is the line's start already
                                (:arg (let* ((what (fourth o)) (name (format nil "~A: " (third o)))
                                             (at (mismatch name what)))
                                        (usage-line (third o) nil
                                                    (if (or (null at) (= at (length name))) (subseq what (length name)) what))))
                                (:env (usage-line (format nil "KIT_~A" (second o)) (third o) (fourth o)))
                                (:group (format nil "~A~%" (second o)))))))
    (let ((positional (find :arg options :key #'first)))
      `(progn
         (defun ,usage ()
           (host-write-string ,text)
           nil)
         (defun ,parse ()
           (let ((,i 0))
             (declare (type u32 ,i))
             (loop
               (when (= (host-arg-byte ,i 0) -2) (return 0))
               (cond
                 ,@(loop for o in named
                         collect
                         (ecase (first o)
                           (:flag `((arg-is ,i ,(second o)) (setq ,(third o) 1 ,i (+ ,i 1))))
                           (:number
                            (let* ((limits (number-values o)) (outside (first limits)) (values (second limits)))
                              `((arg-is ,i ,(second o))
                                (when (= (host-arg-byte (+ ,i 1) 0) -2)
                                  (option-error
                                    (host-write-string ,(format nil "~A needs a number, and the command line ends after it"
                                                                (second o))))
                                  (return -1))
                                (let ((n (arg-number (+ ,i 1))))
                                  (declare (type u64 n))
                                  (when (= n arg-bad-number)
                                    (option-error
                                      (host-write-string ,(format nil "~A needs a number, and was given '" (second o)))
                                      (say-arg (+ ,i 1))
                                      (host-write-string "'"))
                                    (return -1))
                                  ,@(when outside
                                      `((when ,outside
                                          (option-error
                                            (host-write-string ,(format nil "~A takes ~A, and was given " (second o) values))
                                            (say-arg (+ ,i 1)))
                                          (return -1))))
                                  (setq ,(third o) n ,i (+ ,i 2))))))
                           (:path
                            `((arg-is ,i ,(second o))
                              (when (= (host-arg-byte (+ ,i 1) 0) -2)
                                (option-error
                                  (host-write-string ,(format nil "~A needs a value (~A), and the command line ends after it"
                                                              (second o) (fourth o))))
                                (return -1))
                              (setq ,(third o) (+ ,i 1) ,i (+ ,i 2))))
                           (:setting
                            `((arg-is ,i ,(second o))
                              (when (/= (host-arg-setting ,(third o) (+ ,i 1)) 0)
                                (option-error
                                  (host-write-string ,(format nil "~A needs a value (~A), and the command line ends after it"
                                                              (second o) (fourth o))))
                                (return -1))
                              (setq ,i (+ ,i 2))))))
                 ((= (host-arg-byte ,i 0) 45)                 ; "-": an option nobody declared
                  (let ((best 0) (which 0) (len (arg-length ,i)))
                    (declare (type u32 best which len))
                    ,@(loop for o in named for k from 1
                            collect `(let ((near (arg-near ,i len ,(second o))))
                                       (declare (type u32 near))
                                       (when (> near best) (setq best near which ,k))))
                    (option-error
                      (host-write-string "unknown option ")
                      (say-arg ,i)
                      (case which
                        ,@(loop for o in named for k from 1
                                collect `(,k (host-write-string ,(format nil " (did you mean ~A?)" (second o)))))
                        (otherwise nil))))
                  (return -1))
                 (t
                  ,(if positional
                       `(progn
                          (when (/= ,(second positional) arg-none)
                            (option-error
                              (host-write-string ,(format nil "a second ~A, '" (third positional)))
                              (say-arg ,i)
                              (host-write-string "', after '")
                              (say-arg ,(second positional))
                              (host-write-string ,(format nil "': one ~A is taken, and an option's value goes right after the option"
                                                          (third positional))))
                            (return -1))
                          (setq ,(second positional) ,i ,i (+ ,i 1)))
                       `(progn (option-error
                                 (host-write-string "unexpected argument '")
                                 (say-arg ,i)
                                 (host-write-string "'"))
                               (return -1))))))))))))
