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
;;;;                                            10^6, 10^9)
;;;;   (:setting "--name" "SETTING" "X" "what") the next argument becomes the
;;;;                                            platform setting SETTING
;;;;                                            (host-arg-setting: unix's
;;;;                                            environment variable KIT_SETTING)
;;;;   (:path "--name" var "X" "what")          VAR becomes the index of the next
;;;;                                            argument (a host path the machine
;;;;                                            reads with host-arg), arg-none
;;;;                                            when the option is not given
;;;;   (:arg var "X" "what")                    VAR becomes the index of an
;;;;                                            argument that is not an option
;;;;                                            (the last one given wins)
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

(defun usage-line (option meta what)
  "the usage line of an option, at build time"
  (let ((left (if meta (format nil "~A ~A" option meta) option)))
    (format nil "  ~22A ~A~%" left what)))

(defmacro define-options (parse usage &rest options)
  (let ((i (intern "I")) (text ""))
    (dolist (o options)
      (setq text (concatenate 'string text
                              (ecase (first o)
                                (:flag (usage-line (second o) nil (fourth o)))
                                (:number (usage-line (second o) (fourth o) (fifth o)))
                                (:setting (usage-line (second o) (fourth o) (fifth o)))
                                (:path (usage-line (second o) (fourth o) (fifth o)))
                                (:arg (usage-line (third o) nil (fourth o)))))))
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
                 ,@(loop for o in options
                         unless (eq (first o) :arg)
                           collect
                           (ecase (first o)
                             (:flag `((arg-is ,i ,(second o)) (setq ,(third o) 1 ,i (+ ,i 1))))
                             (:number
                              `((arg-is ,i ,(second o))
                                (let ((n (arg-number (+ ,i 1))))
                                  (when (= n arg-bad-number)
                                    (host-write-string ,(format nil "~A needs a number: " (second o)))
                                    (say-arg (+ ,i 1))
                                    (host-newline)
                                    (return -1))
                                  (setq ,(third o) n ,i (+ ,i 2)))))
                             (:path
                              `((arg-is ,i ,(second o))
                                (when (= (host-arg-byte (+ ,i 1) 0) -2)
                                  (host-write-string ,(format nil "~A needs a value~%" (second o)))
                                  (return -1))
                                (setq ,(third o) (+ ,i 1) ,i (+ ,i 2))))
                             (:setting
                              `((arg-is ,i ,(second o))
                                (when (/= (host-arg-setting ,(third o) (+ ,i 1)) 0)
                                  (host-write-string ,(format nil "~A needs a value~%" (second o)))
                                  (return -1))
                                (setq ,i (+ ,i 2))))))
                 ((= (host-arg-byte ,i 0) 45)                 ; "-": an option nobody declared
                  (host-write-string "unknown option ")
                  (say-arg ,i)
                  (host-newline)
                  (return -1))
                 (t
                  ,(if positional
                       `(setq ,(second positional) ,i ,i (+ ,i 1))
                       `(progn (host-write-string "unexpected argument ")
                               (say-arg ,i)
                               (host-newline)
                               (return -1))))))))))))
