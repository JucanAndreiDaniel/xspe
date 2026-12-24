;;;; dexpar.lisp - tools/dexpar on Java sources the test writes, and its short forms against the long ones
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; After src/core, src/lib, src/os/android/{package,defjava}.lisp, tools/dexpar/diff.lisp and the generator's files.

(in-package :dexpar)

(defvar *failures* 0)

(defun check (ok what)
  (unless ok
    (incf *failures*)
    (format t "FAIL ~A~%" what)))

(defun squeeze (text)
  "TEXT on one line: each run of white space one space, and none inside a parenthesis."
  (with-output-to-string (o)
    (let ((space nil)
          (last #\())
      (dotimes (i (length text))
        (let ((c (char text i)))
          (if (member c '(#\Space #\Newline))
              (setq space t)
              (progn
                (when (and space (char/= c #\)) (char/= last #\()) (write-char #\Space o))
                (setq space nil last c)
                (write-char c o))))))))

(defun read-all (text)
  "The forms of TEXT, read by ctil in the package os.android."
  (let ((*package* (find-package :os.android)))
    (read-from-string (concatenate 'string "(" text (string #\Newline) ")"))))

(defun expanded (forms)
  "The forms of the JAVA-CLASS forms of FORMS, their macros expanded."
  (let ((out nil))
    (setq os.android::*java-imports* nil)
    (dolist (f forms (nreverse out))
      (case (car f)
        (os.android::java-imports (eval f))
        (os.android::java-class (dolist (x (os.android::java-expanded f)) (push x out)))))))

(defun differences (a b)
  "How many of the expanded forms of A and B differ."
  (let ((x (expanded a))
        (y (expanded b)))
    (+ (abs (- (length x) (length y)))
       (loop for p in x for q in y count (os.android::java-difference p q)))))

(defun same-meaning (long short what)
  (check (zerop (differences long short)) (format nil "~A: the short forms mean something else" what)))

;;;; ---- sources that compile ----

(defparameter *shapes*
  "package p;
public class Shapes {
    static final int K = 3;
    int count;
    public Shapes(int c) { count = c; }
    public int sum(int[] xs) {
        int s = 0;
        for (int x : xs) { if (x < 0) continue; s += x; }
        return s;
    }
    public String label(int k) {
        switch (k) { case 1: return \"one\"; case 2: return \"two\"; default: return \"many\"; }
    }
    public Runnable task(int n) { return () -> count = n; }
    public native long open(String path);
    class Inner { int get() { return count; } }
    enum Mode { A, B }
    long widen(int a) { return a + 1L; }
    Shapes next;
    Shapes last() { return next == null ? this : next.last(); }
    abstract static class Named { abstract String name(); void clear() { } }
    int pairs(int n) {
        int k = 0;
        for (int i = 0; i < n; ++i) { if (i == 7) break; k++; }
        outer:
        for (int i = 0; i < n; ++i) { while (k > i) { if (k == 9) continue outer; k--; } }
        return k;
    }
    String text(java.util.ArrayList<String> names, Object o) {
        String s = \"n=\" + count + '.';
        for (String x : names) s += x;
        if (o instanceof String t) return String.format(\"%s\", t, new byte[] {1, 2});
        return s;
    }
    long total(java.util.Collection<? extends Integer> c, java.util.List<Object> l) {
        long t = 0;
        for (long x : c) t += x;
        for (Object o : l) t++;
        return t;
    }
}
")

(defparameter *extra*
  "package p;
import java.util.ArrayList;
public class Extra {
    interface Shape { int sides(); default String kind() { return \"shape\"; } }
    record Point(int x, int y) implements Shape { public int sides() { return x + y; } }
    enum Op {
        ADD(\"+\") { int apply(int a, int b) { return a + b; } };
        final String sign;
        Op(String s) { sign = s; }
        abstract int apply(int a, int b);
    }
    static final int[] TABLE;
    static { TABLE = new int[] { 1, 2, 3 }; }
    final ArrayList<Integer> seen;
    { seen = new ArrayList<>(); }
    Object lock;
    int pick(int k) {
        return switch (k) { case 1, 2 -> 10; case 3 -> { int v = k * 2; yield v; } default -> 0; };
    }
    void set(int k) { switch (k) { case 1 -> lock = null; default -> {} } }
    String folded(int n) { return \"a\" + \"b\" + n + \"c\" + \"d\"; }
    Integer maybe(boolean b) { return b ? 1 : null; }
    int[] copy() { return TABLE.clone(); }
    static int count(Object... a) { return a.length; }
    int counts() { return count() + count(1, \"two\"); }
    void close(java.io.InputStream in) throws java.io.IOException {
        try (java.io.InputStream s = in) { s.read(); } finally { lock = null; }
    }
    void guard() { synchronized (lock) { seen.add(1); } }
    void sort(ArrayList<String> l) { java.util.Collections.sort(l, (a, b) -> a.length() - b.length()); }
    Object list() { return new ArrayList<String>(4) { int extra; }; }
}
")

;; what the long forms of *SHAPES* say, each a fact of its source
(defparameter *expect*
  '("(java-class \"Lp/Shapes;\" (:super \"Ljava/lang/Object;\" :access (:public) :source \"p/Shapes.java\") "
    "(:field \"K\" \"I\" (:static :final) 3)"
    "(:field \"count\" \"I\")"
    "(:todo \"open\" \"(Ljava/lang/String;)J\" (path) (:public :native))"
    "(:method \"<init>\" \"(I)V\" (c) (:public :constructor) (dex-invoke-direct this \"Ljava/lang/Object;\" \"<init>\" \"()V\") (java-set-field \"count\" \"I\" c))"
    "(java-for-each (x \"[I\" xs) (when (dex-if-ltz x) (return-from continue)) (setq s (dex-add-int s x)))"
    "(dex-sparse-switch %switch-2 ((1) case-3) ((2) case-4) (:default case-5))"
    "(java-return (dex-invoke-custom \"Ljava/lang/Runnable;\" \"run\" \"()V\" (:invoke-direct :self \"lambda$task$0\" \"(I)V\") this n))"
    "(:method \"lambda$task$0\" \"(I)V\" (n) (:private :synthetic)"
    "(java-return (dex-add-long (dex-int-to-long a) 1))"
    "(java-class \"Lp/Shapes$Inner;\" (:super \"Ljava/lang/Object;\" :source \"p/Shapes.java\" :outer \"Lp/Shapes;\") (:field \"this$0\" \"Lp/Shapes;\" (:final :synthetic))"
    "(:method \"<init>\" \"(Lp/Shapes;)V\" (%outer) (:constructor) (java-set-field \"this$0\" \"Lp/Shapes;\" %outer)"
    "(dex-iget (java-field \"this$0\" \"Lp/Shapes;\") \"Lp/Shapes;\" \"count\" \"I\")"
    "(:method \"values\" \"()[Lp/Shapes$Mode;\" () (:public :static) :form (dex-check-cast \"[Lp/Shapes$Mode;\""
    "(dex-sput-object :self \"B\" :self (java-new :self \"(Ljava/lang/String;I)V\" (dex-const-string \"B\") 1))"
    "(:method \"<init>\" \"(Ljava/lang/String;I)V\" (%name %ordinal)"
    "(java-class \"Ljava/lang/Object;\" (:foreign 1) (:todo \"<init>\" \"()V\" () ()))"
    "(if (dex-if-eqz (java-field \"next\" :self)) this (dex-invoke-virtual (java-field \"next\" :self) :self \"last\" \"()Lp/Shapes;\"))"
    "(:method \"name\" \"()Ljava/lang/String;\" () (:abstract))"
    "(:method \"clear\" \"()V\" () ())"
    "(let* ((i 0)) (java-loop ((dex-if-lt i n) (setq i (dex-add-int i 1))) (when (dex-if-eq i 7) (return-from break)) (setq k (dex-add-int k 1))))"
    "(let* ((i-2 0)) (block break-5 (loop (unless (dex-if-lt i-2 n) (return-from break-5)) (block continue-6 (java-loop ((dex-if-gt k i-2)) (when (dex-if-eq k 9) (return-from continue-6)) (setq k (dex-sub-int k 1))))"
    "(java-string \"n=\" (\"I\" (java-field \"count\" \"I\")) (\"C\" 46))"
    "(java-for-each (x \"Ljava/util/ArrayList;\" names :as \"Ljava/lang/String;\" :by dex-invoke-virtual) (setq s (java-string (\"Ljava/lang/String;\" s) (\"Ljava/lang/String;\" x))))"
    "(java-array \"[Ljava/lang/Object;\" t% (java-array \"[B\" 1 2))"
    "(names o) () :form (let ((t% 0)) (block method "
    "(setq x (dex-int-to-long (dex-invoke-virtual (dex-check-cast \"Ljava/lang/Integer;\" (dex-invoke-interface %iterator-3 \"Ljava/util/Iterator;\" \"next\" \"()Ljava/lang/Object;\")) \"Ljava/lang/Integer;\" \"intValue\" \"()I\")))"
    "(java-for-each (o \"Ljava/util/List;\" l) (setq t%"
    "(when (java-instance t% \"Ljava/lang/String;\" o) (java-return (dex-invoke-static \"Ljava/lang/String;\" \"format\""))

(defun compile-test ()
  (load-jdk)
  (let ((classes (compile-units (list (cons "p/Extra.java" (parse-string *extra* "p/Extra.java"))
                                      (cons "p/Shapes.java" (parse-string *shapes* "p/Shapes.java"))))))
    (let ((libs (lower-classes classes))
          (long ""))
      (dolist (lib libs)
        (let ((a (library-text (car lib) (cdr lib) "a test" t))
              (b (library-text (car lib) (cdr lib) "a test" nil)))
          (write-string a)
          (setq long (concatenate 'string long a))
          ;; ctil reads each file, long and short, and the short one means the long one
          (same-meaning (read-all a) (read-all b) (car lib))))
      (let ((flat (squeeze long)))
        (dolist (e *expect*)
          (check (search e flat) (format nil "no ~A" e)))
        (check (not (search "dex-todo" flat)) "a dex-todo"))
      (check (zerop (hash-table-count *todo*)) "something was not translated"))))

;;;; ---- records [JLS21] 8.10 ----

(defparameter *records*
  "package r;
public record Span(int from, long[] marks) {
    Span() { this(0, null); }
    record Own(int n) { Own(int n) { this.n = n + 1; } public int n() { return 7; } }
    record Empty() {}
    record Box<T>(T item) {}
}
")

;; the canonical constructor, implicit beside another one too, assigns each field; each component has an accessor
;; unless one is written
(defparameter *records-say*
  '("(:method \"<init>\" \"(I[J)V\" (from marks) (:public :constructor) (dex-invoke-direct this \"Ljava/lang/Record;\" \"<init>\" \"()V\") (java-set-field \"from\" \"I\" from) (java-set-field \"marks\" \"[J\" marks))"
    "(:method \"from\" \"()I\" () (:public) (java-return (java-field \"from\" \"I\")))"
    "(:method \"marks\" \"()[J\" () (:public) (java-return (java-field \"marks\" \"[J\")))"
    "(java-set-field \"n\" \"I\" (dex-add-int n 1))"
    "(:method \"n\" \"()I\" () (:public) (java-return 7))"
    "(java-set-field \"item\" \"Ljava/lang/Object;\" item))"
    "(:method \"item\" \"()Ljava/lang/Object;\" () (:public) (java-return (java-field \"item\" \"Ljava/lang/Object;\")))"))

;;;; ---- enum constructors [JLS21] 8.9 ----

(defparameter *enums*
  "package e;
public enum Unit {
    ONE,
    TWO(2) { int twice() { return 4; } },
    THREE;
    final int size;
    Unit() { this(1); }
    Unit(int size) { this.size = size; }
}
")

(defparameter *plain*
  "package e2;
public enum Bare { X { int f() { return 1; } }, Y }
")

;; every constructor passes the constant's name and ordinal up to Enum's, a constant's class body's too
(defparameter *enums-say*
  '("(:method \"<init>\" \"(Ljava/lang/String;II)V\" (%name %ordinal size) (:private :constructor) (dex-invoke-direct this \"Ljava/lang/Enum;\" \"<init>\" \"(Ljava/lang/String;I)V\" %name %ordinal)"
    "(:method \"<init>\" \"(Ljava/lang/String;II)V\" (%name %ordinal size) (:constructor) (dex-invoke-direct this \"Le/Unit;\" \"<init>\" \"(Ljava/lang/String;II)V\" %name %ordinal size))"
    "(:method \"<init>\" \"(Ljava/lang/String;I)V\" (%name %ordinal) (:constructor) (dex-invoke-direct this \"Le2/Bare;\" \"<init>\" \"(Ljava/lang/String;I)V\" %name %ordinal))"
    "(:method \"<init>\" \"(Ljava/lang/String;I)V\" (%name %ordinal) (:private :constructor) (dex-invoke-direct this \"Ljava/lang/Enum;\" \"<init>\" \"(Ljava/lang/String;I)V\" %name %ordinal))"))

;; a conditional of two of one box is that box, and unboxes none: either may be null [JLS21] 15.25.2; of two boxes, or
;; of a box and a primitive, it is a number; of a primitive and null it is the box, and so with a call whose type is the
;; method's own type parameter; a final local with a constant value is a constant (4.12.4)
(defparameter *conditionals*
  "package c;
class Boxes {
    Integer same(boolean z, Integer a, Integer b) { return z ? a : b; }
    Object truth(boolean z, Boolean a, Boolean b) { return z ? a : b; }
    long wide(boolean z, Integer a, Long b) { return z ? a : b; }
    int none(boolean z) { return z ? 1 : null; }
    static <X> X id(X x) { return x; }
    Object generic(boolean z, Integer n) { return z ? id(n) : 0; }
    Object constant(boolean z, byte b) { final int k = 5; return z ? b : k; }
    Object variable(boolean z, byte b) { int k = 5; return z ? b : k; }
}
")
(defparameter *conditionals-say*
  '("(:method \"same\" \"(ZLjava/lang/Integer;Ljava/lang/Integer;)Ljava/lang/Integer;\" (z a b) () (java-return (if (dex-if-nez z) a b)))"
    "(:method \"truth\" \"(ZLjava/lang/Boolean;Ljava/lang/Boolean;)Ljava/lang/Object;\" (z a b) () (java-return (if (dex-if-nez z) a b)))"
    "(java-return (if (dex-if-nez z) (dex-int-to-long (dex-invoke-virtual a \"Ljava/lang/Integer;\" \"intValue\" \"()I\")) (dex-invoke-virtual b \"Ljava/lang/Long;\" \"longValue\" \"()J\")))"
    "(:method \"none\" \"(Z)I\" (z) () (java-return (dex-invoke-virtual (if (dex-if-nez z) (dex-invoke-static \"Ljava/lang/Integer;\" \"valueOf\" \"(I)Ljava/lang/Integer;\" 1) 0) \"Ljava/lang/Integer;\" \"intValue\" \"()I\")))"
    "(java-return (if (dex-if-nez z) (dex-check-cast \"Ljava/lang/Integer;\" (dex-invoke-static :self \"id\" \"(Ljava/lang/Object;)Ljava/lang/Object;\" n)) (dex-invoke-static \"Ljava/lang/Integer;\" \"valueOf\" \"(I)Ljava/lang/Integer;\" 0)))"
    "(let ((k 5)) (java-return (dex-invoke-static \"Ljava/lang/Byte;\" \"valueOf\" \"(B)Ljava/lang/Byte;\" (if (dex-if-nez z) b k))))"
    "(let ((k 5)) (java-return (dex-invoke-static \"Ljava/lang/Integer;\" \"valueOf\" \"(I)Ljava/lang/Integer;\" (if (dex-if-nez z) b k))))"))

;; a Boolean that is a condition is unboxed, for Boolean.FALSE is an object [JLS21] 5.1.8
(defparameter *truths*
  "package t;
class Truths {
    Boolean own;
    int name(Boolean a) { if (a) return 1; return 0; }
    int not(Boolean a) { return !a ? 1 : 0; }
    boolean both(Object[] o) { return (Boolean) o[0] && own; }
    int call(String s) { while (Boolean.valueOf(s)) s = null; return 0; }
    boolean set(Boolean a) { return (own = a) || a != null; }
}
")
(defparameter *truths-say*
  '("(when (dex-if-nez (dex-invoke-virtual a \"Ljava/lang/Boolean;\" \"booleanValue\" \"()Z\")) (java-return 1)) (java-return 0)"
    "(java-return (if (not (dex-if-nez (dex-invoke-virtual a \"Ljava/lang/Boolean;\" \"booleanValue\" \"()Z\"))) 1 0))"
    "(java-return (b2i (and (dex-if-nez (dex-invoke-virtual (dex-check-cast \"Ljava/lang/Boolean;\" (dex-aget-object o 0)) \"Ljava/lang/Boolean;\" \"booleanValue\" \"()Z\")) (dex-if-nez (dex-invoke-virtual (java-field \"own\" \"Ljava/lang/Boolean;\") \"Ljava/lang/Boolean;\" \"booleanValue\" \"()Z\")))))"
    "(java-loop ((dex-if-nez (dex-invoke-virtual (dex-invoke-static \"Ljava/lang/Boolean;\" \"valueOf\" \"(Ljava/lang/String;)Ljava/lang/Boolean;\" s) \"Ljava/lang/Boolean;\" \"booleanValue\" \"()Z\")))"
    "(java-return (b2i (or (dex-if-nez (dex-invoke-virtual (let ((%value-1 a)) (java-set-field \"own\" \"Ljava/lang/Boolean;\" %value-1) %value-1) \"Ljava/lang/Boolean;\" \"booleanValue\" \"()Z\")) (dex-if-nez a))))"))

;; a reference that is no box, cast to a primitive type, is cast to its box and unboxed [JLS21] 5.5; each value of a
;; switch expression is made its type (15.28.1)
(defparameter *made*
  "package d;
class Made {
    static long unboxed(Object o) { return (long) o; }
    static <T> int first(T x) { return (int) x; }
    static double pick(int k) { return switch (k) { case 1 -> 5; case 2 -> { yield k; } default -> 6.5; }; }
    static Integer box(int k) { return switch (k) { case 1 -> k; default -> null; }; }
}
")
(defparameter *made-say*
  '("(java-return (dex-invoke-virtual (dex-check-cast \"Ljava/lang/Long;\" o) \"Ljava/lang/Long;\" \"longValue\" \"()J\"))"
    "(java-return (dex-invoke-virtual (dex-check-cast \"Ljava/lang/Integer;\" x) \"Ljava/lang/Integer;\" \"intValue\" \"()I\"))"
    "case-3 (return-from switch-1 (dex-int-to-double 5)) case-4 (return-from switch-1 (dex-int-to-double k))"
    "case-3 (return-from switch-1 (dex-invoke-static \"Ljava/lang/Integer;\" \"valueOf\" \"(I)Ljava/lang/Integer;\" k)) case-4 (return-from switch-1 0)"))

;; field initializers and initializer blocks run in the order of the text [JLS21] 12.4.2, 12.5
(defparameter *order*
  "package o;
class Order {
    static int a = 1; static { b = 2; } static int b = 3;
    int x = 1; { y = 2; } int y = x;
}
")
(defparameter *order-say*
  '("(dex-sput :self \"a\" \"I\" 1) (dex-sput :self \"b\" \"I\" 2) (dex-sput :self \"b\" \"I\" 3)"
    "(java-set-field \"x\" \"I\" 1) (java-set-field \"y\" \"I\" 2) (java-set-field \"y\" \"I\" (java-field \"x\" \"I\"))"))

;; a local of one case group is in scope in the next ones (6.3), a case label is a constant expression (15.29)
(defparameter *cases*
  "package k;
class Cases {
    static final int A = 4;
    static final String S = \"s\";
    int shared(int k) { switch (k) { case 1: int v = 5; int w = 1; return v + w; case 2: v = 7; return v; } return 0; }
    int folded(int k) { final int l = 9; switch (k) { case A + 1: return 1; case (A << 2) | 1: return 2; case l: return 3; } return 0; }
    int strings(String s) { switch (s) { case S + \"x\": return 1; case S: return 2; } return 0; }
    int locals(char k, String s) {
        final char c = 'c'; final byte b = 3; final String t = \"t\";
        switch (s) { case t: return 1; case t + \"u\": return 2; }
        return switch (k) { case c -> 1; case b, 4 -> 5; default -> 2; };
    }
}
")
(defparameter *cases-say*
  '("(let ((%switch-2 k) (v 0)) (tagbody (dex-sparse-switch %switch-2 ((1) case-3) ((2) case-4) (:default end-5)) case-3 (setq v 5) (let ((w 1)) (java-return (dex-add-int v w))) case-4 (setq v 7) (java-return v)"
    "((5) case-3) ((17) case-4) ((9) case-5)"
    "(dex-string-switch %switch-2 ((\"sx\") case-3) ((\"s\") case-4)"
    "((\"t\") case-3) ((\"tu\") case-4)" "((99) case-8) ((3 4) case-9)"))

;; a local class is made with what it, its local superclass and the local classes that it makes capture (8.1.3); a
;; local enum or record is static (8.9, 8.10)
(defparameter *captures*
  "package q;
class Locals {
    interface Make { Object get(); }
    Object f(int a) {
        class L { int v() { return a; } L again() { return new L(); } }
        class M extends L { }
        class N { Object o() { int in = 1; class P { int q() { return in; } } new P(); return new M(); } }
        Make m = () -> new M();
        return new N();
    }
    Object g(int a) { enum E { X } record R(int n) { } return new Object[] { E.X, new R(a) }; }
}
")
(defparameter *captures-say*
  '("\"lambda$f$0\" \"(I)Ljava/lang/Object;\") this a)"
    "(:method \"lambda$f$0\" \"(I)Ljava/lang/Object;\" (a) (:private :synthetic) (java-return (java-new \"Lq/Locals$1M;\" \"(Lq/Locals;I)V\" this a)))"
    "(java-return (java-new \"Lq/Locals$1N;\" \"(Lq/Locals;I)V\" this a))"
    "(dex-invoke-direct this \"Lq/Locals$1L;\" \"<init>\" \"(Lq/Locals;I)V\" (java-field \"this$0\" \"Lq/Locals;\") (java-field \"val$a\" \"I\"))"
    "(java-return (java-new \"Lq/Locals$1M;\" \"(Lq/Locals;I)V\" (java-field \"this$0\" \"Lq/Locals;\") (java-field \"val$a\" \"I\")))"
    "(java-class \"Lq/Locals$1E;\" (:super \"Ljava/lang/Enum;\" :access (:static :final :enum)"
    "(java-new :self \"(Ljava/lang/String;I)V\" (dex-const-string \"X\") 0)"
    "(java-new \"Lq/Locals$1R;\" \"(I)V\" a)"))

;; a member of package access is inherited in its package alone (8.2), a protected constructor is for super(...) and
;; new C(...) { } anywhere (6.6.2.2)
(defparameter *packages*
  '(("pa/P.java" . "package pa;
public class P {
    int x = 1; static final int K = 1; static class Foo { }
    void m(String s) { }
    public void m(Object s) { }
    protected P(int x) { }
    public P(Object o) { }
    protected P() { }
}
")
    ("pa/Q.java" . "package pa;
class Q { void f(P p, pb.U u) { p.m(\"x\"); u.m(\"x\"); } }
")
    ("pb/Foo.java" . "package pb;
class Foo { }
")
    ("pb/V.java" . "package pb;
class V { Object made() { return new pa.P(3) { }; } Object plain() { return new pa.P(3); } }
")
    ("pb/U.java" . "package pb;
public class U extends pa.P {
    int x = 5; static final int K = 9;
    static class In extends pa.P {
        Object foo() { return Foo.class; }
        int k(int k) { switch (k) { case K: return 1; } return 0; }
        int local() { int x = 3; class L extends pa.P { int g() { return x; } } return new L().g(); }
    }
}
")))
(defparameter *protected*
  '(("pa/One.java" . "package pa;
public class One { protected One(int x) { } }
")
    ("pb/Two.java" . "package pb;
class Two { Object only() { return new pa.One(4) { }; } }
")))
(defparameter *packages-say*
  '("(dex-invoke-virtual p \"Lpa/P;\" \"m\" \"(Ljava/lang/String;)V\" (dex-const-string \"x\")) (dex-invoke-virtual u \"Lpb/U;\" \"m\" \"(Ljava/lang/Object;)V\" (dex-const-string \"x\"))"
    "(dex-invoke-direct this \"Lpa/P;\" \"<init>\" \"(I)V\" x)"
    "(java-return (java-new \"Lpa/P;\" \"(Ljava/lang/Object;)V\" (dex-invoke-static \"Ljava/lang/Integer;\" \"valueOf\" \"(I)Ljava/lang/Integer;\" 3)))"
    "(java-return (dex-const-class \"Lpb/Foo;\"))"
    "(dex-sparse-switch %switch-2 ((9) case-3)"
    "(java-return (java-field \"val$x\" \"I\"))"))

;; ? super X says what X is a subtype of (18.2.3), which counts when no argument gives X, and the target of the call
;; counts before a lambda is typed (18.5.2.1); a value of ? super T is an Object; a switch expression of numbers is a
;; numeric operand of ?: (15.25)
(defparameter *infer*
  "package u;
import java.util.*;
import java.util.function.*;
class Infer {
    static <X> X max(List<? extends X> l, Comparator<? super X> c) { return null; }
    static <X> X least(Comparator<? super X> c, Function<X, Integer> f) { return null; }
    static <X> X first(List<X> l) { return null; }
    static <X> List<X> all(Function<X, Integer> f) { return null; }
    static <X> List<X> with(X x, Function<X, Integer> f) { return null; }
    static void a(Object o) { } static void a(String s) { }
    static void b(Object o) { } static void b(Integer s) { }
    void f(List<String> l, Comparator<Object> c, List<? super Integer> li) {
        a(max(l, c));
        b(first(li));
        String r = least(c, x -> x.hashCode());
        Collection<? super String> s = all(x -> x.hashCode());
        List<Object> o = with(\"\", x -> x.hashCode());
    }
    Object g(boolean z, int k) { return z ? switch (k) { case 1 -> 1; default -> 2; } : 3.5; }
}
")
(defparameter *infer-say*
  '("(dex-invoke-static :self \"a\" \"(Ljava/lang/String;)V\" (dex-check-cast \"Ljava/lang/String;\" (dex-invoke-static :self \"max\""
    "(dex-invoke-static :self \"b\" \"(Ljava/lang/Object;)V\" (dex-invoke-static :self \"first\""
    "(:method \"lambda$f$0\" \"(Ljava/lang/String;)Ljava/lang/Integer;\" (x)"
    "(:method \"lambda$f$1\" \"(Ljava/lang/String;)Ljava/lang/Integer;\" (x)"
    "(:method \"lambda$f$2\" \"(Ljava/lang/Object;)Ljava/lang/Integer;\" (x)"
    "(dex-invoke-static \"Ljava/lang/Double;\" \"valueOf\" \"(D)Ljava/lang/Double;\" (if (dex-if-nez z) (dex-int-to-double (block switch-1"))

;; what a value's type is, seen by the method that it chooses: a static member is not raw [JLS21] 4.8; a wildcard has
;; its variable's bounds (5.1.10); a lambda's type counts each of its returns (18.2.1), a switch expression's each yield,
;; in a switch statement in it too; a generic call that is an argument has the parameter for a target (18.5.2.2)
(defparameter *kinds*
  "package j;
import java.util.*;
import java.util.function.*;
class Kinds {
    static class Raw<T> { static List<String> l; List<String> own; static List<String> get() { return null; } }
    static class Box<V> { V get() { return null; } }
    static class Num<V extends Number> extends Box<V> { }
    static class Two<S extends CharSequence & Comparable<S>> { S s; }
    static <X> X sup(Supplier<X> s) { return null; }
    static <X> X id(X x) { return x; }
    static <X> List<X> with(X x, Function<X, Integer> f) { return null; }
    static void take(List<Object> l) { }
    static void a(Object o) { } static void a(String s) { } static void a(Number n) { } static void a(Integer n) { }
    static void c(Object o) { } static void c(Comparable<?> s) { }
    void raw(Raw h) { a(Raw.l.get(0)); a(Raw.get().get(1)); a(h.own.get(2)); }
    void wild(Num<?> n, Two<?> t) { a(n.get()); c(t.s); }
    void returns(boolean z, CharSequence cs) { a(sup(() -> { if (z) return cs; return \"r\"; })); }
    void yields(int k, Object o) {
        a(switch (k) { case 1 -> { switch (k) { case 1: yield o; default: yield \"y\"; } } default -> \"z\"; });
    }
    void asks(boolean z) {
        take(with(\"p\", x -> 1));
        take(id(with(\"q\", x -> 2)));
        a(with(\"r\", x -> 3));
    }
    static <X> X pick(X a, X b) { return a; }
    void operands(boolean z, Integer i, Number n) { a(pick(i, z ? n : sup(() -> i))); }
}
")
(defparameter *kinds-say*
  '("(dex-invoke-static :self \"a\" \"(Ljava/lang/String;)V\" (dex-check-cast \"Ljava/lang/String;\" (dex-invoke-interface (dex-sget-object \"Lj/Kinds$Raw;\" \"l\""
    "(dex-invoke-static :self \"a\" \"(Ljava/lang/String;)V\" (dex-check-cast \"Ljava/lang/String;\" (dex-invoke-interface (dex-invoke-static \"Lj/Kinds$Raw;\" \"get\""
    "(dex-invoke-static :self \"a\" \"(Ljava/lang/Object;)V\" (dex-invoke-interface (dex-iget-object h \"Lj/Kinds$Raw;\" \"own\""
    "(dex-invoke-static :self \"a\" \"(Ljava/lang/Number;)V\" (dex-check-cast \"Ljava/lang/Number;\" (dex-invoke-virtual n \"Lj/Kinds$Num;\""
    "(dex-invoke-static :self \"c\" \"(Ljava/lang/Comparable;)V\" (dex-iget-object t% \"Lj/Kinds$Two;\" \"s\""
    "(dex-invoke-static :self \"a\" \"(Ljava/lang/Object;)V\" (dex-check-cast \"Ljava/lang/CharSequence;\" (dex-invoke-static :self \"sup\""
    "(:method \"lambda$returns$0\" \"(ZLjava/lang/CharSequence;)Ljava/lang/CharSequence;\" (z cs)"
    "(dex-invoke-static :self \"a\" \"(Ljava/lang/Object;)V\" (block switch-1"
    "(:method \"lambda$asks$1\" \"(Ljava/lang/Object;)Ljava/lang/Integer;\" (x)"
    "(:method \"lambda$asks$2\" \"(Ljava/lang/Object;)Ljava/lang/Integer;\" (x)"
    "(:method \"lambda$asks$3\" \"(Ljava/lang/String;)Ljava/lang/Integer;\" (x)"
    "(dex-invoke-static :self \"a\" \"(Ljava/lang/Number;)V\" (dex-check-cast \"Ljava/lang/Number;\" (dex-invoke-static :self \"pick\""))

;; a generic method's own type into a primitive is its box, unboxed [JLS21] 18.5.2.1, in a condition too; < of two boxes
;; is one of numbers (15.20.1)
(defparameter *numbers*
  "package l;
class Numbers {
    int i;
    static <X> X none() { return null; }
    int own() { return none(); }
    void set() { i = none(); }
    void test() { if (none()) i = 1; }
    long yielded(int k) { return switch (k) { case 1: yield none(); default: yield 2; }; }
    boolean less(Integer a, Long b) { return a < b; }
    boolean same(Integer a, Integer b) { return a == b; }
    static <R> R sup(java.util.function.Supplier<R> s) { return s.get(); }
    long wider(java.util.List<Integer> l) { return sup(() -> l.get(0)); }
}
")
(defparameter *numbers-say*
  '("(java-return (dex-invoke-virtual (dex-check-cast \"Ljava/lang/Integer;\" (dex-invoke-static :self \"none\" \"()Ljava/lang/Object;\")) \"Ljava/lang/Integer;\" \"intValue\" \"()I\"))"
    "(java-set-field \"i\" \"I\" (dex-invoke-virtual (dex-check-cast \"Ljava/lang/Integer;\" (dex-invoke-static :self \"none\" \"()Ljava/lang/Object;\")) \"Ljava/lang/Integer;\" \"intValue\" \"()I\"))"
    "(when (dex-if-nez (dex-invoke-virtual (dex-check-cast \"Ljava/lang/Boolean;\" (dex-invoke-static :self \"none\" \"()Ljava/lang/Object;\")) \"Ljava/lang/Boolean;\" \"booleanValue\" \"()Z\"))"
    "(return-from switch-1 (dex-invoke-virtual (dex-check-cast \"Ljava/lang/Long;\" (dex-invoke-static :self \"none\" \"()Ljava/lang/Object;\")) \"Ljava/lang/Long;\" \"longValue\" \"()J\"))"
    "(dex-if-ltz (dex-cmp-long (dex-int-to-long (dex-invoke-virtual a \"Ljava/lang/Integer;\" \"intValue\" \"()I\")) (dex-invoke-virtual b \"Ljava/lang/Long;\" \"longValue\" \"()J\")))"
    "(java-return (b2i (dex-if-eq a b)))"
    ;; what a lambda returns says it first
    "(java-return (dex-int-to-long (dex-invoke-virtual (dex-check-cast \"Ljava/lang/Integer;\" (dex-invoke-static :self \"sup\""))

;; what one group of a switch introduces and is no local of its own, a pattern variable or a class, the next groups do
;; not have [JLS21] 6.3; an enum's constant may have its enum's name before it (14.11.1)
(defparameter *groups*
  "package w;
class Groups {
    enum E { A, B }
    static class L { }
    String s;
    String text(int k, Object o) {
        switch (k) { case 0: if (!(o instanceof String s)) return null; o = s; case 1: return s; default: return null; }
    }
    Object made(int k) {
        switch (k) { case 0: class L { } if (k == 0) return new L(); case 1: return new L(); default: return null; }
    }
    int label(E e) { switch (e) { case E.B: return 7; default: return 8; } }
}
")
(defparameter *groups-say*
  '("case-4 (java-return (java-field \"s\" \"Ljava/lang/String;\"))"
    "(java-return (java-new \"Lw/Groups$1L;\" \"(Lw/Groups;)V\" this))"
    "case-4 (java-return (java-new \"Lw/Groups$L;\" \"()V\"))"
    "(dex-sparse-switch %switch-2 ((1) case-3) (:default case-4)) case-3 (java-return 7)"))

;; a call of a signature polymorphic method has the types of its arguments, and of the cast around it [JLS21] 15.12.3
(defparameter *handles*
  "package z;
import java.lang.invoke.MethodHandle;
class Handles {
    static String text(MethodHandle m, double d) throws Throwable { return (String) m.invokeExact(d); }
    static int count(MethodHandle m, String s, Integer n) throws Throwable { return (int) (m.invokeExact(s, n, null)); }
    static void call(MethodHandle m) throws Throwable { m.invokeExact('c'); }
    static Object plain(MethodHandle m) throws Throwable { return m.invokeExact(); }
}
")
(defparameter *handles-say*
  '("\"([Ljava/lang/Object;)Ljava/lang/Object;\" \"(D)Ljava/lang/String;\" d)"
    "\"([Ljava/lang/Object;)Ljava/lang/Object;\" \"(Ljava/lang/String;Ljava/lang/Integer;Ljava/lang/Void;)I\" s n 0)"
    "(dex-invoke-polymorphic m \"Ljava/lang/invoke/MethodHandle;\" \"invokeExact\" \"([Ljava/lang/Object;)Ljava/lang/Object;\" \"(C)V\" 99)"
    "\"([Ljava/lang/Object;)Ljava/lang/Object;\" \"()Ljava/lang/Object;\")"))

;; an array in a string is what its toString gives (5.1.11); the expression that a static member is named through is
;; evaluated (15.11.1, 15.12.4.1); super.x is this one's; an enum with an abstract method is abstract (8.9.1)
(defparameter *members*
  "package n;
class Members {
    static int s;
    int x;
    static int sm() { return 1; }
    Members it() { return this; }
    String text(char[] c) { return \"x\" + c; }
    int call(Members m) { return it().sm() + m.sm(); }
    int read() { return it().s; }
    void write() { it().s = 1; }
    static class Sub extends Members { int up() { return super.x; } }
    enum Op { ADD { int f() { return 1; } }; abstract int f(); }
    enum Run implements Runnable { X { public void run() { } } }
}
")
(defparameter *members-say*
  '("(java-return (java-string \"x\" (\"Ljava/lang/Object;\" c)))"
    "(dex-add-int (progn (dex-invoke-virtual this :self \"it\" \"()Ln/Members;\") (dex-invoke-static :self \"sm\" \"()I\")) (dex-invoke-static :self \"sm\" \"()I\"))"
    "(java-return (progn (dex-invoke-virtual this :self \"it\" \"()Ln/Members;\") (dex-sget :self \"s\" \"I\")))"
    "(let* ((%target-1 (dex-invoke-virtual this :self \"it\" \"()Ln/Members;\"))) (dex-sput :self \"s\" \"I\" 1))"
    "(java-return (dex-iget this \"Ln/Members;\" \"x\" \"I\"))"
    "(java-class \"Ln/Members$Op;\" (:super \"Ljava/lang/Enum;\" :access (:static :abstract :enum)"
    "(java-class \"Ln/Members$Run;\" (:super \"Ljava/lang/Enum;\" :interfaces (\"Ljava/lang/Runnable;\") :access (:static :abstract :enum)"))

;; a class's own and inherited fields and member classes hide the locals of the method around it [JLS21] 6.4.1
(defparameter *hidden*
  "package h;
class Out {
    static class Base { int count = 7; static class N {} }
    Object own(int count) { return new Object() { int count = 5; int get() { return count; } }; }
    Object inherited(int count) { return new Base() { void up() { count++; } }; }
    Object captured(int size) { return new Base() { int sum() { return count + size; } }; }
    Object parameter(int count) { return new Base() { int first(int count) { return count; } }; }
    Object type() { class N {} return new Base() { Object made() { return new N(); } }; }
}
")
(defparameter *hidden-say*
  '("(:method \"get\" \"()I\" () () (java-return (java-field \"count\" \"I\")))"
    "(:method \"up\" \"()V\" () () (dex-iput this \"Lh/Out$Base;\" \"count\" \"I\" (dex-add-int (dex-iget this \"Lh/Out$Base;\" \"count\" \"I\") 1)))"
    "(java-return (dex-add-int (dex-iget this \"Lh/Out$Base;\" \"count\" \"I\") (java-field \"val$size\" \"I\")))"
    "(:method \"first\" \"(I)I\" (count) () (java-return count))"
    "(java-return (java-new \"Lh/Out$Base$N;\" \"()V\"))"))

;; a pattern variable is in scope where its pattern matched, and past a statement that ends when it did not [JLS21] 6.3
(defparameter *patterns*
  "package v;
class Match {
    String s;
    String then(Object o) { if (o instanceof String s) return s; return s; }
    String past(Object o) { if (!(o instanceof String s)) { while (true) s.length(); } return s; }
    String broken(Object o) { if (!(o instanceof String s)) { while (true) { if (o == this) break; } } return s; }
    String either(Object o) { return !(o instanceof String s) || s.isEmpty() ? s : s.trim(); }
    String until(Object o) { while (!(o instanceof String s)) o = o.toString(); return s; }
    String out(Object o) { out: while (!(o instanceof String s)) { if (o == this) break out; } return s; }
}
")
(defparameter *patterns-say*
  '("(when (java-instance s \"Ljava/lang/String;\" o) (java-return s)) (java-return (java-field \"s\" \"Ljava/lang/String;\"))"
    "(dex-invoke-virtual (java-field \"s\" \"Ljava/lang/String;\") \"Ljava/lang/String;\" \"length\" \"()I\"))) (java-return s)"
    "(when (dex-if-eq o this) (return-from break)))) (java-return (java-field \"s\" \"Ljava/lang/String;\"))"
    "(java-field \"s\" \"Ljava/lang/String;\") (dex-invoke-virtual s \"Ljava/lang/String;\" \"trim\" \"()Ljava/lang/String;\"))"
    "(setq o (dex-invoke-virtual o \"Ljava/lang/Object;\" \"toString\" \"()Ljava/lang/String;\"))) (java-return s)"
    "(java-loop ((not (java-instance s \"Ljava/lang/String;\" o))) (when (dex-if-eq o this) (return-from break))) (java-return (java-field \"s\" \"Ljava/lang/String;\"))"))

;; a constructor with no call of another begins with super(): the superclass's constructor that takes no arguments, with
;; the instance around it, and an empty array for its variable ones [JLS21] 8.8.7
(defparameter *supers*
  "package u;
class Out {
    class In { In() {} }
    class Sub extends In { Sub(int x) {} }
    static class Many { Many(String s, int... a) {} Many(int... a) {} }
    static class Few extends Many { Few(long x) {} }
}
")
(defparameter *supers-say*
  '("(:method \"<init>\" \"(Lu/Out;I)V\" (%outer x) (:constructor) (java-set-field \"this$0\" \"Lu/Out;\" %outer) (dex-invoke-direct this \"Lu/Out$In;\" \"<init>\" \"(Lu/Out;)V\" (java-field \"this$0\" \"Lu/Out;\"))"
    "(:method \"<init>\" \"(J)V\" (x) (:constructor) (dex-invoke-direct this \"Lu/Out$Many;\" \"<init>\" \"([I)V\" (java-array \"[I\"))"))

;; a method that the code may not name is no candidate [JLS21] 15.12.2.1, 6.6
(defparameter *private*
  "package a;
public class Own {
    private Own(String s) {}
    public Own(Object o) {}
    private int of(String s) { return 1; }
    public int of(Object o) { return 2; }
    protected int to(String s) { return 1; }
    public int to(Object o) { return 2; }
    static class In { int own(Own p) { return p.of(\"in\"); } }
}
")
(defparameter *other*
  "package b;
import a.Own;
class Use extends Own {
    Use() { super(\"up\"); }
    int use(Own p) { return new Own(\"new\").of(\"out\"); }
    int through(Own p, Use u) { return p.to(\"own\") + u.to(\"use\"); }
}
")
(defparameter *access-say*
  '("\"La/Own;\" \"of\" \"(Ljava/lang/String;)I\" (dex-const-string \"in\"))"
    "(dex-invoke-direct this \"La/Own;\" \"<init>\" \"(Ljava/lang/Object;)V\" (dex-const-string \"up\"))"
    "(java-new \"La/Own;\" \"(Ljava/lang/Object;)V\" (dex-const-string \"new\")) \"La/Own;\" \"of\" \"(Ljava/lang/Object;)I\" (dex-const-string \"out\"))"
    "\"to\" \"(Ljava/lang/Object;)I\" (dex-const-string \"own\"))"
    "\"to\" \"(Ljava/lang/String;)I\" (dex-const-string \"use\"))"))

;; a method of the JDK that a call names in a class of the sources is a stub in the class that has it
(defparameter *stubs*
  "package w;
class Stubs {
    static class Own { }
    int f(Own o) { class L { } return o.hashCode() + new L().hashCode() + new Object() { }.hashCode(); }
}
")
(defparameter *stubs-say*
  '("(java-class \"Ljava/lang/Object;\" (:foreign 1) (:todo \"<init>\" \"()V\" () ()) (:todo \"hashCode\" \"()I\" () ()))"))

;; the least int and long, written in hexadecimal, are their own negatives [JLS21] 15.15.4
(defparameter *least*
  "package m;
class Least {
    int i() { return -0x80000000; }
    long l() { return -0x8000000000000000L; }
    int k(int k) { switch (k) { case -0x80000000: return 1; default: return -2147483648; } }
}
")
(defparameter *least-say*
  '("(:method \"i\" \"()I\" () () (java-return -2147483648))"
    "(:method \"l\" \"()J\" () () (java-return -9223372036854775808))"
    "((-2147483648) case-3)"))

(defun fix-test (name sources says)
  "lower SOURCES, each (path . text), and see each of SAYS in the long forms, and no class twice"
  (let ((libs (lower-classes (compile-units (mapcar (lambda (s) (cons (car s) (parse-string (cdr s) (car s))))
                                                    sources))))
        (long "")
        (seen nil))
    (dolist (lib libs)
      (dolist (form (cdr lib))
        (check (not (member (cadr form) seen :test #'equal)) (format nil "~A: ~A twice" name (cadr form)))
        (push (cadr form) seen))
      (setq long (concatenate 'string long (library-text (car lib) (cdr lib) "a test" t))))
    (let ((flat (squeeze long)))
      (dolist (e says)
        (check (search e flat) (format nil "~A: no ~A" name e))))))

;; an anonymous class's constructor has the type arguments of its superclass put in, and new calls that one
(defparameter *passed*
  "package y;
class Passed { static class G<X> { G(X x) { } } Object f(String s) { return new G<>(s) { }; } }
")
(defparameter *passed-say*
  '("(java-return (java-new \"Ly/Passed$1;\" \"(Ly/Passed;Ljava/lang/String;)V\" this s))"
    "(:method \"<init>\" \"(Ly/Passed;Ljava/lang/String;)V\" (%outer x) (:constructor)"))

;;;; ---- bridge methods [JLS21] 15.12.4.5: javac's own for these sources, no more and no fewer ----

(defparameter *base*
  "package a;
class Hidden { public int shown() { return 1; } public final int last() { return 2; } int own() { return 3; } }
public class Base<T> extends Hidden {
    protected T val(T t) { return t; }
    T pack(T t) { return t; }
    public Object made(long l, T[] t) { return null; }
}
")
(defparameter *sub*
  "package b;
import java.util.function.Supplier;
class Sub extends a.Base<String> implements Comparable<Sub> {
    protected String val(String t) { return t; }
    String pack(String t) { return t; }
    public String made(long l, String[] t) { return null; }
    public int compareTo(Sub o) { return 0; }
    static class Inner extends Sub { public int compareTo(Sub o) { return 1; } }
    interface Num extends Supplier<Number> { Number get(); }
    static class Word { public int compareTo(Word o) { return 0; } }
    static class Late extends Word implements Comparable<Word> { }
    enum Unit implements Supplier<String> { ONE; public String get() { return \"one\"; } }
    java.util.Comparator<String> diamond() {
        return new java.util.Comparator<>() { public int compare(String a, String b) { return 0; } };
    }
}
class Far extends Sub { public int compareTo(Sub o) { return 2; } }
")
;; the class, the name with its descriptor, the access, the call, the class called and the descriptor there. Sub has none
;; of pack, whose access is a's package. Inner, which stands in its superclass, has val and made again, and Far has not
(defparameter *bridges-say*
  '("La/Base; shown()I public super La/Hidden;()I"
    "Lb/Far; compareTo(Ljava/lang/Object;)I public virtual :self(Lb/Sub;)I"
    "Lb/Sub$1; compare(Ljava/lang/Object;Ljava/lang/Object;)I public virtual :self(Ljava/lang/String;Ljava/lang/String;)I"
    "Lb/Sub$Inner; compareTo(Ljava/lang/Object;)I public virtual :self(Lb/Sub;)I"
    "Lb/Sub$Inner; made(J[Ljava/lang/Object;)Ljava/lang/Object; public super Lb/Sub;(J[Ljava/lang/String;)Ljava/lang/String;"
    "Lb/Sub$Inner; val(Ljava/lang/Object;)Ljava/lang/Object; protected super Lb/Sub;(Ljava/lang/String;)Ljava/lang/String;"
    "Lb/Sub$Late; compareTo(Ljava/lang/Object;)I public super Lb/Sub$Word;(Lb/Sub$Word;)I"
    "Lb/Sub$Num; get()Ljava/lang/Object; public interface :self()Ljava/lang/Number;"
    "Lb/Sub$Unit; get()Ljava/lang/Object; public virtual :self()Ljava/lang/String;"
    "Lb/Sub; compareTo(Ljava/lang/Object;)I public virtual :self(Lb/Sub;)I"
    "Lb/Sub; made(J[Ljava/lang/Object;)Ljava/lang/Object; public virtual :self(J[Ljava/lang/String;)Ljava/lang/String;"
    "Lb/Sub; val(Ljava/lang/Object;)Ljava/lang/Object; protected virtual :self(Ljava/lang/String;)Ljava/lang/String;"))

(defun bridges-test ()
  (let ((out nil)
        (libs (lower-classes (compile-units (list (cons "a/Base.java" (parse-string *base* "a/Base.java"))
                                                  (cons "b/Sub.java" (parse-string *sub* "b/Sub.java")))))))
    (dolist (lib libs)
      (dolist (form (cdr lib))
        (dolist (m (cdddr form))
          (when (bridge-p m)
            (let* ((body (nth 5 m)) (call (if (equal (car body) "java-return") (cadr body) body)))
              (when (equal (car call) "dex-check-cast") (setq call (caddr call)))
              (check (equal (cdr (nth 4 m)) '(":bridge" ":synthetic")) (format nil "the flags of ~A" (cadr m)))
              (push (format nil "~A ~A~A ~A ~A ~A~A" (unq (cadr form)) (unq (cadr m)) (unq (caddr m))
                            (subseq (car (nth 4 m)) 1) (subseq (car call) (length "dex-invoke-"))
                            (if (equal (caddr call) ":self") ":self" (unq (caddr call))) (unq (nth 4 call)))
                    out))))))
    (setq out (sort out #'string<))
    (check (equal out *bridges-say*) (format nil "bridges: ~{~%  ~A~}" out))))

;;;; ---- the shapes: a class with each in it ----

(defparameter *long*
  "(java-class \"Lp/q/Box;\"
  (:super \"Lp/q/Base;\" :access (:public) :source \"p/q/Box.java\")
  (:field \"A\" \"I\" (:public :static :final) 1)
  (:field \"B\" \"I\" (:public :static :final) 2)
  (:field \"NAME\" \"Ljava/lang/String;\" (:public :static :final) \"Lp/q/Box;\")
  (:field \"OTHER\" \"Ljava/lang/String;\" (:public :static :final) \"o\")
  (:field \"x\" \"I\" (:private))
  (:field \"y\" \"I\" (:private))
  (:field \"count\" \"I\" (:private :static))
  (:field \"that\" \"Lp/q/Box;\" (:private))
  (:method \"<init>\" \"(Lp/q/Box;)V\" (that) (:public :constructor)
    (dex-invoke-direct this \"Lp/q/Base;\" \"<init>\" \"(Lp/q/Box;)V\" that))
  (:method \"getX\" \"()I\" () (:public) (java-return (java-field \"x\" \"I\")))
  (:method \"getThat\" \"()Lp/q/Box;\" () (:protected) (java-return (java-field \"that\" :self)))
  (:method \"setX\" \"(I)V\" (v) (:public) (java-set-field \"x\" \"I\" v))
  (:method \"size\" \"(I)I\" (n) (:public)
    (java-return (dex-invoke-virtual (java-field \"that\" \"Lp/q/Box;\") \"Lp/q/Box;\" \"size\" \"(I)I\" n)))
  (:method \"run\" \"()V\" () (:public)
    (dex-invoke-interface (java-field \"that\" \"Lp/q/Box;\") \"Lp/q/Box;\" \"run\" \"()V\"))
  (:method \"size\" \"(J)Ljava/lang/Object;\" (a0) (:public :bridge :synthetic)
    (java-return (dex-invoke-virtual this :self \"size\" \"(J)Ljava/lang/String;\" a0)))
  (:method \"take\" \"(Ljava/lang/Object;J[Ljava/lang/Object;)V\" (a0 a1 a2) (:protected :bridge :synthetic)
    (dex-invoke-virtual this :self \"take\" \"(Lp/q/Box;J[Lp/q/Box;)V\" (dex-check-cast \"Lp/q/Box;\" a0) a1
      (dex-check-cast \"[Lp/q/Box;\" a2)))
  (:method \"get\" \"()Ljava/lang/Object;\" () (:public :bridge :synthetic)
    (java-return (dex-invoke-interface this :self \"get\" \"()Lp/q/Box;\")))
  (:method \"far\" \"(Ljava/lang/Object;)I\" (a0) (:public :bridge :synthetic)
    (java-return (dex-invoke-super this \"Lp/q/Base;\" \"far\" \"(Lp/q/Box;)I\" (dex-check-cast \"Lp/q/Box;\" a0))))
  (:method \"use\" \"(Ljava/lang/Object;)V\" (o) (:public :static)
    (let ((c (dex-sget :self \"count\" \"I\")))
      (dex-sput :self \"count\" \"I\" (dex-add-int c 1))
      (dex-invoke-static :self \"hide\" \"(I)V\" c)
      (dex-invoke-virtual o :self \"getX\" \"()I\")
      (dex-invoke-virtual o \"Lp/q/Base;\" \"getX\" \"()I\")))
  (:method \"hide\" \"(I)V\" (v) (:private :static))
  (:method \"again\" \"()V\" () (:private))
  (:method \"both\" \"()V\" () (:public) (dex-invoke-direct this :self \"again\" \"()V\"))
  (:todo \"open\" \"(Ljava/lang/String;J)V\" (a0 a1) (:public :native))
  (:todo \"shut\" \"()V\" () ()))
(java-class \"Lp/q/Color;\"
  (:super \"Ljava/lang/Enum;\" :access (:public :final :enum) :source \"p/q/Color.java\")
  (:field \"RED\" \"Lp/q/Color;\" (:public :static :final :enum))
  (:field \"GREEN\" \"Lp/q/Color;\" (:public :static :final :enum))
  (:method \"values\" \"()[Lp/q/Color;\" () (:public :static)
    :form
    (dex-check-cast \"[Lp/q/Color;\"
      (dex-invoke-virtual (dex-sget-object :self \"$VALUES\" \"[Lp/q/Color;\") \"[Lp/q/Color;\" \"clone\"
        \"()Ljava/lang/Object;\")))
  (:method \"valueOf\" \"(Ljava/lang/String;)Lp/q/Color;\" (name) (:public :static)
    :form
    (dex-check-cast :self
      (dex-invoke-static \"Ljava/lang/Enum;\" \"valueOf\" \"(Ljava/lang/Class;Ljava/lang/String;)Ljava/lang/Enum;\"
        (dex-const-class :self) name))))
")

;; what the short text of *LONG* says
(defparameter *short-says*
  '("(java-imports" ":source t" "(:consts" "(:sconsts" "(:fields" "(:super-init" "(:get " "(:set " "(:delegate "
    "(:delegate-i " "(java-sget " "(java-sput " "(java-static " "(java-self " "(:stub " "(:enums" "(:enum-methods"
    "(:bridge " "(:bridge-i "
    "~Box;"))

(defun replace-once (text old new)
  (let ((i (search old text)))
    (concatenate 'string (subseq text 0 i) new (subseq text (+ i (length old))))))

(defun shapes-test ()
  (let* ((classes (read-forms *long*))
         (short (lib-text "" classes)))
    (write-string short)
    (dolist (s *short-says*)
      (check (search s short) (format nil "no ~A in the short text" s)))
    (same-meaning (read-all *long*) (read-all short) "the shapes")
    ;; the comparison sees one changed fact
    (check (= (differences (read-all *long*) (read-all (replace-once short "\"A\" 1" "\"A\" 3"))) 1)
           "a changed constant is not seen")))

;;;; ---- what is refused, by name ----

;; a package for each, and a source that is refused
(defparameter *bad*
  '(("block" . "class B { String s = \"\"\"
    x\"\"\"; }")
    ("ident" . "class B { int café; }")
    ("under" . "class B { void f(int _) {} }")
    ("record" . "class B { boolean f(Object o) { return o instanceof R(int x); } }")
    ("isect" . "class B { Object f(Object o) { return (Runnable & Cloneable) o; } }")
    ("paren" . "class B { int f( { return 0; } }")
    ("name" . "class B { int f() { return undefined; } }")
    ("field" . "class B { void f() { nowhere.length(); } }")
    ("method" . "class B { void f() { toString().nothing(); } }")
    ("type" . "class B { Missing m; }")
    ;; the line is B's, though Thread's and List's own are read from jdk.lisp to look for the member
    ("line" . "class B {
    int f() { return Thread.NOWHERE; } }")
    ("lines" . "class B {
    int f(java.util.List<String> l) { return l.nothing(); } }")
    ("upper" . "class B { class C { int f() { return B.super.hashCode(); } } }")
    ("iface" . "class B { interface I { default int g() { return 1; } } class C implements I { int f() { return I.super.g(); } } }")
    ("label" . "class B { int f(int k, int j) { switch (k) { case j: return 1; } return 0; } }")
    ("empty" . "")
    ("open" . "class B { static <X> X none() { return null; } static void a(Object o) { } static void a(String o) { }
void f() { a(none()); } }")
    ;; the same through a variable, a lambda's result, a member's type
    ("var" . "class B { static void a(Object o) { } static void a(String o) { }
void f(boolean z) { var o = z ? \"s\" : 1; a(o); } }")
    ("result" . "class B { static <X> X sup(java.util.function.Supplier<X> s) { return null; }
static void a(Object o) { } static void a(String o) { } void f(boolean z) { a(sup(() -> z ? \"s\" : 1)); } }")
    ("part" . "class B { static class C<V> { V v; C(V v) { } } static void a(Object o) { } static void a(String o) { }
void f(boolean z) { a(new C<>(z ? \"s\" : 1).v); } }")
    ("lists" . "import java.util.List; class B { static void a(Object o) { } static void a(Integer o) { }
void f(boolean z, List<String> s, List<Integer> i) { a((z ? s : i).get(0)); } }")
    ("returns" . "class B { static <X> X sup(java.util.function.Supplier<X> s) { return null; }
Object f(boolean z) { return sup(() -> { if (z) return 1; return 2.5; }); } }")
    ("hangs" . "import java.util.List; class B { static <X> List<X> with(X x, java.util.function.Function<X, Integer> f) { return null; }
static <Q> void two(List<Q> a, List<Q> b) { } void f() { two(with(\"\", x -> 1), with(new Object(), y -> 2)); } }")
    ("several" . "class B { Object f(boolean z, int k) { return z ? switch (k) { case 1 -> 1; default -> 2.5; } : 3; } }")
    ("infer" . "class B { static <X> X or(X a, X b) { return b; } Object f() { return or(1, \"a\"); } }")
    ("member" . "class B { Object f() { return new Object() { class M {} }; } }")
    ("mixed" . "class B { long f(int k) { return 1 + switch (k) { case 1 -> 2; default -> { yield 3L; } }; } }")))

(defun refusals-test ()
  (dolist (b *bad*)
    (setq *keep* 0)
    (let ((path (concatenate 'string (car b) "/B.java")))
      (catch 'class
        (let* ((*file* path)
               (tree (one-class (parse-string (concatenate 'string "package " (car b) "; " (cdr b)) path))))
          (compile-units (list (cons path tree))))))
    (check (> *keep* 0) (format nil "~A is not refused" (car b))))
  ;; what the lowering refuses is said for each class, and the others are lowered
  (setq *keep* 0)
  (let ((libs (lower-classes
                (compile-units
                  (mapcar (lambda (c)
                            (let ((path (concatenate 'string "low/" (car c) ".java")))
                              (cons path (parse-string (concatenate 'string "package low;
class " (car c) " { " (cdr c) " }") path))))
                          '(("Bad" . "class In { In(int i) { } } java.util.function.Function<Integer, Object> f() { return In::new; }")
                            ("Good" . "int f(int k) { return k; }")
                            ("Worse" . "int f(String s) { return s; }")))))))
    (check (= *keep* 2) (format nil "~D of 2 refusals of the lowering" *keep*))
    (check (search "low/Good" (library-text "low" (cdr (assoc "low" libs :test #'string=)) "a test" t))
           "Good is not lowered"))
  (setq *keep* nil))

(compile-test)
(fix-test "records" (list (cons "r/Span.java" *records*)) *records-say*)
(fix-test "enums" (list (cons "e/Unit.java" *enums*) (cons "e2/Bare.java" *plain*)) *enums-say*)
(fix-test "conditionals" (list (cons "c/Boxes.java" *conditionals*)) *conditionals-say*)
(fix-test "truths" (list (cons "t/Truths.java" *truths*)) *truths-say*)
(fix-test "made" (list (cons "d/Made.java" *made*)) *made-say*)
(fix-test "order" (list (cons "o/Order.java" *order*)) *order-say*)
(fix-test "cases" (list (cons "k/Cases.java" *cases*)) *cases-say*)
(fix-test "captures" (list (cons "q/Locals.java" *captures*)) *captures-say*)
(fix-test "infer" (list (cons "u/Infer.java" *infer*)) *infer-say*)
(fix-test "kinds" (list (cons "j/Kinds.java" *kinds*)) *kinds-say*)
(fix-test "numbers" (list (cons "l/Numbers.java" *numbers*)) *numbers-say*)
(fix-test "groups" (list (cons "w/Groups.java" *groups*)) *groups-say*)
(fix-test "handles" (list (cons "z/Handles.java" *handles*)) *handles-say*)
(fix-test "packages" *packages* *packages-say*)
(fix-test "members" (list (cons "n/Members.java" *members*)) *members-say*)
(fix-test "protected" *protected* '("(dex-invoke-direct this \"Lpa/One;\" \"<init>\" \"(I)V\" x)"))
(fix-test "stubs" (list (cons "w/Stubs.java" *stubs*)) *stubs-say*)
(fix-test "passed" (list (cons "y/Passed.java" *passed*)) *passed-say*)
(fix-test "hidden" (list (cons "h/Out.java" *hidden*)) *hidden-say*)
(fix-test "patterns" (list (cons "v/Match.java" *patterns*)) *patterns-say*)
(fix-test "supers" (list (cons "u/Out.java" *supers*)) *supers-say*)
(fix-test "access" (list (cons "a/Own.java" *private*) (cons "b/Use.java" *other*)) *access-say*)
(fix-test "least" (list (cons "m/Least.java" *least*)) *least-say*)
(bridges-test)
(shapes-test)
(refusals-test)
(format t "dexpar: ~D failures~%" *failures*)
