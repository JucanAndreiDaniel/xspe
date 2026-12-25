;;;; gram.lisp - the grammar of C++23 with GNU extensions, after [N4950] annex A and [GCC16]
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; LL(1) on the generator of tools/xcc/ebnf. A predicate (? p ?) and an action (< a >) are functions of
;;;; sema.lisp and tree.lisp. Where the standard wants trial parsing, the choice is ordered (/), and the
;;;; failed alternative is taken back whole: statements ([stmt.ambig]), type-ids against expressions
;;;; ([dcl.ambig.res]) in template arguments, casts, sizeof, typeid, alignas and new, and a parameter
;;;; list against an initializer. README.md lists them.

(in-package :xcc.cxx)

(defmacro cxx-grammar (&rest texts)
  `(defgrammar cxx
     (:prefix g) (:k 1) (:start unit) (:peek cx-peek) (:next cx-next) (:fail cx-fail)
     (:mark cx-mark) (:reset cx-reset) (:commit cx-commit)
     (:tokens ,@(loop for c in *classes* collect `(,c ,(kname c))))
     (:literals ,@(loop for w in *words* collect `(,(second w) ,(kname (first w)))))
     (:text ,(apply #'concatenate 'string texts))))

(cxx-grammar "
(* ---- the unit and declarations ([N4950] A.7) --------------------------------------------------- *)
unit        = <o> { ? more ? declaration <top-prune> } EOF <n-unit> ;

declaration = ? at-semi ? ';' <o-prev> <n-empty>
            | ? at-extension-declaration ? '__extension__' declaration
            | ? at-inline-namespace ? 'inline' <f-inline> namespace-def
            | namespace-def
            | using-decl
            | static-assert-decl
            | ? at-explicit-instantiation ? <o> ['extern'] 'template' declaration <n-instantiation>
            | ? at-template ? template-decl
            | ? at-linkage ? linkage
            | ? at-asm-label ? asm-decl
            | concept-def
            | 'export' <refuse-modules>
            | ? at-module ? IDENT <refuse-modules>
            | '__label__' <o-prev> name { ',' name } ';' <n-simple>
            | simple-declaration ;

namespace-def = 'namespace' <o-prev> attrs
              ( ? at-ns-alias ? IDENT <leaf> <ns-name> '=' qual-id <ns-alias> ';' <n-ns-alias>
              | ns-head attrs '{' <ns-enter> { ? more-member ? declaration <top-prune> } '}' <ns-leave> <n-namespace> ) ;
ns-head     = <ns-begin> [ ? at-ident ? IDENT <leaf> <ns-step> { '::' ['inline' <ns-inline>] IDENT <leaf> <ns-step> } ] ;

linkage     = 'extern' <o-prev> STRING <leaf>
              ( ? at-lbrace ? '{' { ? more-member ? declaration <top-prune> } '}' | declaration ) <n-linkage> ;

using-decl  = 'using' <o-prev> using-rest ;
using-rest  = 'namespace' qual-id <using-dir> attrs ';' <n-using-directive>
            | 'enum' qual-id <using-enum> ';' <n-using-enum>
            | ? at-alias ? IDENT <leaf> <alias-name> attrs '=' <alias-typeonly> type-id <declare-alias> ';' <n-alias>
            | using-item { ',' using-item } ';' <n-using> ;
using-item  = ['typename' <f-typename>] qual-id <using-import> ['...'] ;

static-assert-decl = 'static_assert' <o-prev> '(' <cx-free> assign-expr [ ',' assign-expr ] <cx-pop> ')' ';' <n-static-assert> ;

concept-def = 'concept' <o-prev> IDENT <leaf> <declare-concept> attrs '=' <cx-free> expr <cx-pop> ';' <n-concept> ;

asm-decl    = 'asm' <o-prev> { asm-qual } '(' <skip-group> ')' ';' <n-asm> ;
asm-qual    = 'volatile' | 'inline' | 'goto' ;

template-decl = 'template' <o-prev>
                ( ? at-specialization ? '<' '>' <tmpl-none> declaration <n-specialization>
                | '<' <tparams-enter> tparam-list '>' <cx-pop> <tmpl-head> [ requires-clause ]!
                  declaration <tparams-leave> <n-template> ) ;
tparam-list = <tparam-next> tparam { ',' <tparam-next> tparam } ;
tparam      = ? at-type-param ? <o> ('class' | 'typename') tparam-name
                [ '=' type-id ] <n-tparam>
            | ? at-template ? 'template' <o-prev> '<' <tparams-enter> tparam-list '>' <cx-pop> <tparams-leave>
                [ requires-clause ] ('class' | 'typename') tparam-name-tmpl [ '=' qual-id ] <n-tparam>
            | ? at-constrained-param ? <o> qual-id tparam-name [ '=' type-id ] <n-tparam>
            | param ;
tparam-name = [ '...' ] [ ? at-ident ? IDENT <leaf> <declare-tparam> ] ;
tparam-name-tmpl = [ '...' ] [ ? at-ident ? IDENT <leaf> <declare-ttparam> ] ;

(* ---- simple declarations and functions ------------------------------------------------------- *)
simple-declaration = <o> <ds-open> spec-seq simple-rest <ds-close> ;
simple-rest = ? at-semi ? ';' <n-simple>
            | ? at-binding ? binding ';' <n-simple>
            | ? spec-ok ? <d-open> declarator [ ? at-asm-label ? asm-label ] attrs [ requires-clause ]!
              ( ? at-fn-body ? <declare> function-body <d-close> <n-function>
              | declarator-tail <d-close> { ',' more-declarator } ';' <n-simple> ) ;
more-declarator = <d-open> attrs declarator [ ? at-asm-label ? asm-label ] attrs declarator-tail <d-close> ;
declarator-tail = <declare> [ requires-clause ]! [ ? at-initializer ? initializer ] ;
asm-label   = 'asm' <o-prev> '(' <skip-group> ')' <n-asm> ;
binding     = <o> { ref-qual } '[' [ binding-item { ',' binding-item } ] ']' attrs initializer <n-binding> ;
binding-item = [ '...' <o-prev> <n-pack> ] name ;
ref-qual    = '&' | '&&' ;
name        = IDENT <leaf> <declare-name> attrs ;

initializer = '=' <o-prev> init-value <n-init>
            | braced
            | ':' <o-prev> cond-expr [ '=' init-clause | braced ] <n-bitfield>
            | '(' <o-prev> <cx-free> expr-list <cx-pop> ')' <n-init> ;
init-value  = ? at-defaulted ? ('default' <leaf> | 'delete' <leaf> [ ? at-lparen ? delete-msg ]) | init-clause ;
delete-msg  = '(' <o-prev> STRING <leaf> { STRING <leaf> } ')' <n-delete-msg> ;
init-clause = braced | assign-expr ;
braced      = '{' <o-prev> <cx-free> <try-raw-braced> [ binit { ? comma-more ? ',' binit } [ ',' ] ] <cx-pop> '}' <n-braced> ;
binit       = ? at-designator ? <o> designator [ '=' ] init-clause <n-designated>
            | init-clause [ '...' <o1> <n-expand> ] ;
designator  = '.' IDENT <leaf> | '[' <cx-free> expr [ '...' expr ] <cx-pop> ']' | IDENT <leaf> ':' ;
expr-list   = expr-item { ',' expr-item } ;
expr-item   = init-clause [ '...' <o1> <n-expand> ] ;

function-body = ? defer-here ? <o> ('{' | ':' | 'try') <defer-body> <defer-close>
              | fn-body-now ;
fn-body-now = <o> <body-enter> fn-body-form <body-leave> <n-body> ;
fn-body-form = '=' ('default' <leaf> | 'delete' <leaf> [ ? at-lparen ? delete-msg ]) ';'
             | [ ctor-init ] compound
             | 'try' <o-prev> [ ctor-init ] compound handler { ? at-catch ? handler } <n-try> ;
ctor-init   = ':' <o-prev> mem-init { ',' mem-init } <n-ctor-init> ;
mem-init    = <o> qual-id ( '(' <cx-free> [ expr-list ] <cx-pop> ')' | braced ) [ '...' ] <n-mem-init> ;
handler     = 'catch' <o-prev> '(' <block-enter> ( '...' | param ) ')' compound <block-leave> <n-handler> ;

(* ---- specifiers ([dcl.spec]) ------------------------------------------------------------------- *)
spec-seq    = { ? at-spec ? spec } ;
spec        = attr
            | '__extension__'

            | 'typedef' <f-typedef> <l-spec>
            | 'friend' <f-friend> <l-spec>
            | storage <l-spec>
            | 'explicit' <o-prev> [ ? at-lparen ? '(' <cx-free> expr <cx-pop> ')' ] <n-explicit>
            | cv <l-spec>
            | simple-type <l-spec> <f-seen>
            | ? at-decltype-spec ? 'decltype' <o-prev> '(' <cx-free> decltype-body <cx-pop> ')' <f-seen> <n-decltype>
              [ ? at-pack-index ? <o1> '...' '[' <cx-free> expr <cx-pop> ']' <n-pack-index> ]
            | '__typeof__' <o-prev> '(' <cx-free> type-or-expr <cx-pop> ')' <f-seen> <n-typeof>
            | XFORM <o-prev> <f-seen> xform-args <n-xform>
            | 'typename' <o-prev> <f-typeonly> qual-id <named-type> <n-typename>
            | class-specifier <f-seen>
            | enum-specifier <f-seen>
            | named-spec ;
storage     = 'static' | 'thread_local' | 'extern' | 'mutable' | 'register' | 'inline' | 'virtual'
            | 'constexpr' | 'consteval' | 'constinit' ;
cv          = 'const' | 'volatile' | '__restrict' ;
simple-type = 'void' | 'bool' | 'char' | 'char8_t' | 'char16_t' | 'char32_t' | 'wchar_t' | 'short' | 'int'
            | 'long' | 'signed' | 'unsigned' | 'float' | 'double' | 'auto' | '__int128' | '__complex__'
            | BFLOAT ;
named-spec  = <o> qual-id <named-type>
              [ ? at-pack-index ? <o1> '...' '[' <cx-free> expr <cx-pop> ']' <n-pack-index> ]
              [ ? at-placeholder ? ('auto' <l-spec> | 'decltype' <l-spec> '(' 'auto' <l-spec> ')') ] <n-named> ;
decltype-body = ? at-decltype-auto ? 'auto' <leaf> | expr ;
type-or-expr = ? starts-type-here ? type-id ? at-rparen ? / expr ;
xform-args  = '(' <cx-free> type-arg { ',' type-arg } <cx-pop> ')'
            | '<' <cx-targs> targ { ',' targ } <cx-pop> '>' ;
type-arg    = type-id [ '...' <o1> <n-expand> ] ;

attrs       = { ? at-attr ? attr } ;
attr        = <o> attr-body <n-attr> ;
attr-body   = '[' <skip-group> ']'
            | '__attribute__' '(' <skip-group> ')'
            | 'alignas' '(' <skip-group> ')' ;

type-id     = <o> <ds-open> <f-abstract> type-spec type-spec-seq <d-open> declarator <d-close> <ds-close> <n-type-id> ;
type-spec   = ? at-spec ? spec ;
type-spec-seq = { ? at-spec ? spec } ;

(* ---- classes and enums ([class], [dcl.enum]) --------------------------------------------------- *)
class-specifier = <o> class-key attrs <class-head> [ ? at-class-name ? class-name ] class-rest ;
class-key   = 'class' | 'struct' | 'union' ;
class-name  = qual-id <class-named> [ ? at-final ? IDENT <leaf> ] ;
class-rest  = ? at-class-body ? <class-enter> [ base-clause ] '{' { ? more-member ? member } '}' <class-leave> <n-class>
              attrs <class-done>
            | <class-elab> <n-elab> ;
base-clause = ':' base { ',' base } ;
base        = <o> attrs { base-mod } base-type [ '...' ] <n-base> ;
base-mod    = 'virtual' <l-spec> | 'public' <l-spec> | 'private' <l-spec> | 'protected' <l-spec> ;
base-type   = ? at-decltype-spec ? 'decltype' '(' <cx-free> expr <cx-pop> ')'
              [ ? at-pack-index ? <o1> '...' '[' <cx-free> expr <cx-pop> ']' <n-pack-index> ]
            | ['typename'] <f-typeonly> qual-id
              [ ? at-pack-index ? <o1> '...' '[' <cx-free> expr <cx-pop> ']' <n-pack-index> ] <add-base> ;
member      = ? at-access ? <o> access ':' <n-access>
            | declaration ;
access      = 'public' <leaf> | 'private' <leaf> | 'protected' <leaf> ;

enum-specifier = 'enum' <o-prev> <f-unscoped> ['class' <f-scoped> | 'struct' <f-scoped>]! attrs <class-head>

              [ ? at-class-name ? qual-id <class-named> ]
              [ ? at-enum-base ? ':' type-id ]
              ( ? at-lbrace ? '{' <enum-enter> [ enumerator { ? comma-more ? ',' enumerator } [ ',' ] ] '}'
                <enum-leave> <n-enum> attrs
              | <enum-elab> <n-elab> ) ;
enumerator  = <o> IDENT <leaf> <declare-enumerator> attrs [ '=' <cx-free> cond-expr <cx-pop> ] <n-enumerator> ;

(* ---- declarators ([dcl.decl]) ------------------------------------------------------------------- *)
declarator  = <o> { ? at-ptr-op ? ptr-op } noptr <n-declarator> ;
ptr-op      = '*' <o-prev> <f-ptr> ptr-quals <n-ptr>
            | '&' <o-prev> <f-ptr> ptr-quals <n-lref>
            | '&&' <o-prev> <f-ptr> ptr-quals <n-rref>
            | <o> <f-ptr> memptr-qual ptr-quals <n-memptr> ;
ptr-quals   = { ? at-ptr-qual ? ptr-qual } ;
ptr-qual    = attr | cv <l-spec> ;
memptr-qual = [ '::' <q-global> ] memptr-part { ? at-memptr-part ? memptr-part } '*' ;
memptr-part = IDENT <q-name> [ ? at-targs ? targs ] '::' <q-enter> ;
noptr       = [ ? at-pack ? '...' <o-prev> <n-pack> ]
              [ ? at-noptr-name ? noptr-name ]
              { ? at-suffix ? suffix } ;
noptr-name  = ? at-nested ? '(' <o-prev> <nest-enter> attrs declarator ')' <nest-leave> <n-paren>
            | declarator-id ;
declarator-id = qual-id <d-name> attrs ;
suffix      = '[' <o-prev> <cx-free> [ expr ] <cx-pop> ']' <array-suffix> attrs <n-array>
            | params ;
params      = '(' <o-prev> <params-enter> param-clause ')' <cx-pop> fn-quals <scope-pop> <n-params> ;
param-clause = [ ? not-rparen ? param-items ] ;
param-items = '...' <o-prev> <n-variadic> | param { ',' param-or-ellipsis } [ '...' <o-prev> <n-variadic> ] ;
param-or-ellipsis = '...' <o-prev> <n-variadic> | param ;
param       = <o> <ds-open> <f-param> [ 'this' <l-spec> ] type-spec spec-seq <d-open> declarator
              [ '=' <o-prev> <cx-keep> init-clause <cx-pop> <n-init> ] <declare> <d-close> <ds-close> <n-param> ;
fn-quals    = { ? at-fn-qual ? fn-qual } [ '->' <o-prev> <cx-typeonly> type-id <cx-pop> <n-trailing> ]!
              { ? at-virt ? virt } ;
fn-qual     = cv <l-spec>
            | '&' <l-spec> | '&&' <l-spec>
            | 'noexcept' <o-prev> [ ? at-lparen ? '(' <cx-free> expr <cx-pop> ')' ] <n-noexcept>
            | 'throw' <o-prev> '(' <skip-group> ')' <n-noexcept>
            | attr ;
virt        = IDENT <o-prev> <leaf> <n-virt> | attr ;

requires-clause = 'requires' <o-prev> <cx-free> constraint <cx-pop> <n-requires-clause> ;
constraint  = <bin-begin> primary { ? at-conjunction ? <op-start> ('&&' | '||') <bin-op> primary } <bin-end> ;

(* ---- statements ([stmt]) ------------------------------------------------------------------------ *)
compound    = '{' <o-prev> <block-enter> <cx-free> { ? more-member ? statement } <cx-pop> <block-leave> '}' <n-compound> ;
statement   = attrs stmt-body ;
stmt-body   = ? at-label ? <o> IDENT <leaf> ':' attrs [ ? more-member ? statement ] <n-label>
            | 'case' <o-prev> <cx-free> cond-expr [ '...' cond-expr ] <cx-pop> ':' statement <n-case>
            | 'default' <o-prev> ':' statement <n-default>
            | ? at-lbrace ? compound
            | 'if' <o-prev> if-rest <n-if>
            | 'switch' <o-prev> '(' <block-enter> <cx-free> head <cx-pop> ')' statement <block-leave> <n-switch>
            | 'while' <o-prev> '(' <block-enter> <cx-free> condition <cx-pop> ')' statement <block-leave> <n-while>
            | 'do' <o-prev> statement 'while' '(' <cx-free> expr <cx-pop> ')' ';' <n-do>
            | 'for' <o-prev> ['co_await'] '(' <block-enter> <cx-free> for-head
            | 'break' <o-prev> ';' <n-break>
            | 'continue' <o-prev> ';' <n-continue>
            | 'return' <o-prev> [ ? not-semi ? <cx-free> return-value <cx-pop> ] ';' <n-return>
            | 'co_return' <o-prev> [ ? not-semi ? <cx-free> return-value <cx-pop> ] ';' <n-co-return>
            | 'goto' <o-prev> goto-target ';' <n-goto>
            | ? at-try ? 'try' <o-prev> compound handler { ? at-catch ? handler } <n-try>
            | ? at-semi ? ';' <o-prev> <n-empty>
            | ? at-ambiguous ? decl-or-expr
            | ? at-block-declaration ? <o> declaration <n-decl-stmt>
            | expr-statement ;
return-value = braced | expr ;
goto-target = IDENT <leaf> | '*' expr ;
decl-or-expr = <o> simple-declaration <n-decl-stmt> / expr-statement ;
expr-statement = <o> <cx-free> expr <cx-pop> ';' <n-expr-stmt> ;
if-rest     = ? at-consteval ? ['!' <l-spec>] 'consteval' <l-spec> compound [ 'else' statement ]!
            | [ 'constexpr' <l-spec> ] '(' <block-enter> <cx-free> head <cx-pop> ')' statement
              [ 'else' statement ]! <block-leave> ;
head        = ? at-init-statement ? init-statement condition
            | condition ;
init-statement = ? at-semi ? ';' <o-prev> <n-empty>
            | ? at-ambiguous ? decl-or-expr
            | ? at-block-declaration ? <o> declaration <n-decl-stmt>
            | expr-statement ;
condition   = ? at-cond-declaration ? (cond-decl / expr) | expr ;
cond-decl   = <o> <ds-open> type-spec spec-seq
              ( ? at-binding ? binding
              | <d-open> declarator ? is-named ? <declare> cond-init <d-close> ) <ds-close>
              ? at-cond-end ? <n-cond-decl> ;
cond-init   = '=' <o-prev> init-clause <n-init> | braced ;
for-head    = ? at-range-for ? range-decl ':' return-value ')' statement <cx-pop> <block-leave> <n-range-for>
            | ? at-range-init ? init-statement range-decl ':' return-value ')' statement <cx-pop> <block-leave>
              <n-range-for>
            | init-statement [ ? not-semi ? condition ] ';' [ ? not-rparen ? expr ] ')' statement
              <cx-pop> <block-leave> <n-for> ;
range-decl  = <o> <ds-open> type-spec spec-seq range-declarator <ds-close> <n-decl-stmt> ;
range-declarator = ? at-binding ? <o> { ref-qual } '[' [ binding-item { ',' binding-item } ] ']' attrs <n-binding>
            | <d-open> declarator <declare> <d-close> ;

(* ---- expressions ([expr]) ----------------------------------------------------------------------- *)
expr        = assign-expr { ? at-comma ? <o1> ',' <op> assign-expr <n-comma> } ;
assign-expr = 'throw' <o-prev> [ ? at-operand ? assign-expr ] <n-throw>
            | 'co_yield' <o-prev> init-clause <n-co-yield>
            | cond-expr [ ? at-assign ? <o1> <op-next> assign-op init-clause <n-assign> ] ;
assign-op   = '=' | compound-op | '>' '>' '=' ;
compound-op = ASSIGNOP | '&=' | '|=' | '^=' ;
cond-expr   = binary [ ? at-question ? <o1> '?' <cx-free> [ ? not-colon ? expr ] <cx-pop> ':' assign-expr <n-cond> ] ;
binary      = <bin-begin> unary { ? at-binop ? <op-start> binop <bin-op> unary } <bin-end> ;
binop       = '||' | '&&' | '|' | '^' | '&' | '==' | '!=' | '<=>' | '<' | '<=' | '<<' | '+' | '-' | '*'
            | '/' | '%' | '.*' | '->*' | '>' [ ? at-joint-gt ? '>' | ? at-joint-eq ? '=' ] ;

unary       = ? at-unary-op ? <o> unary-op <op> unary <n-unary>
            | ? at-label-address ? <o> '&&' IDENT <leaf> <n-label-addr>
            | '__extension__' unary
            | 'sizeof' <o-prev> sizeof-rest <n-sizeof>
            | 'alignof' <o-prev> alignof-rest <n-alignof>
            | 'noexcept' <o-prev> '(' <cx-free> expr <cx-pop> ')' <n-noexcept-expr>
            | ? at-new ? new-expr
            | ? at-delete ? delete-expr
            | ? at-cast ? cast-or-paren
            | postfix ;
unary-op    = '++' | '--' | '*' | '&' | '+' | '-' | '!' | '~' | '__real__' | '__imag__' | 'co_await' ;
sizeof-rest = '...' '(' IDENT <leaf> ')'
            | ? at-paren-type ? ( '(' <cx-free> type-id <cx-pop> ')' ? at-not-operand ? / unary )
            | unary ;
alignof-rest = ? at-paren-type ? ( '(' <cx-free> type-id <cx-pop> ')' / unary )
            | unary ;
cast-or-paren = cast-expr / postfix ;
cast-expr   = <o> '(' <cx-free> type-id <cx-pop> ')' cast-operand ;
cast-operand = ? at-lbrace ? braced <n-compound-literal> { ? at-postfix ? postfix-op }
            | ? at-cast-operand ? unary <n-cast> ;

new-expr    = <o> [ '::' ] 'new' attrs new-rest <n-new> ;
new-rest    = ? at-lparen ? (new-placed / new-paren) | new-type new-init ;
new-placed  = '(' <cx-free> expr-list <cx-pop> ')' new-placed-type new-init ;
new-placed-type = ? at-lparen ? '(' <cx-free> type-id <cx-pop> ')' | new-type ;
new-paren   = '(' <cx-free> type-id <cx-pop> ')' new-init ;
new-type    = <o> <ds-open> <f-abstract> type-spec type-spec-seq { ? at-ptr-op ? ptr-op }
              { ? at-array ? '[' <cx-free> [ expr ] <cx-pop> ']' attrs } <ds-close> <n-type-id> ;
new-init    = [ '(' <o-prev> <cx-free> [ expr-list ] <cx-pop> ')' <n-init> | braced ]! ;
delete-expr = <o> [ '::' ] 'delete' [ ? at-delete-array ? '[' <l-spec> ']' ] unary <n-delete> ;

postfix     = primary { ? at-postfix ? postfix-op } ;
postfix-op  = <o1> '[' <cx-free> [ expr-list ] <cx-pop> ']' <n-index>
            | <o1> '...' '[' <cx-free> expr <cx-pop> ']' <n-pack-index>
            | <o1> '(' <cx-free> [ expr-list ] <cx-pop> ')' <n-call>
            | <o1> member-op member-name <n-member>
            | <o1> ('++' | '--') <op> <n-postfix> ;
member-op   = '.' <op> <q-member> | '->' <op> <q-member> ;
member-name = qual-id ;

primary     = NUMBER <leaf>
            | <o> STRING <leaf> { STRING <leaf> } <n-string-list>
            | CHARLIT <leaf>
            | 'true' <leaf> | 'false' <leaf> | 'nullptr' <leaf> | 'this' <leaf>
            | paren-expr
            | lambda
            | requires-expr
            | named-cast
            | 'typeid' <o-prev> '(' <cx-free> type-or-expr <cx-pop> ')' <n-typeid>
            | ? at-decltype-spec ? simple-conv
            | 'typename' <o-prev> <f-typeonly> qual-id conv-args <n-conv>
            | TRAIT <o-prev> '(' <cx-free> [ type-arg { ',' type-arg } ] <cx-pop> ')' <n-trait>
            | builtin
            | id-expr ;
id-expr     = qual-id ? id-ok ? [ ? at-type-brace ? <o1> braced <n-conv> ] ;
conv-args   = '(' <cx-free> [ expr-list ] <cx-pop> ')' | braced ;
simple-conv = <o> conv-type conv-args <n-conv> ;
conv-type   = simple-type <l-spec>
            | 'decltype' <o-prev> '(' <cx-free> decltype-body <cx-pop> ')' <n-decltype> ;
named-cast  = <o> cast-word '<' <cx-targs-typeonly> type-id <cx-pop> '>' '(' <cx-free> expr <cx-pop> ')' <n-cast-named> ;
cast-word   = 'static_cast' <leaf> | 'dynamic_cast' <leaf> | 'reinterpret_cast' <leaf> | 'const_cast' <leaf> ;
builtin     = <o> builtin-args <n-builtin> ;
builtin-args = '__builtin_va_arg' <leaf> '(' <cx-free> assign-expr ',' type-id <cx-pop> ')'
            | '__builtin_bit_cast' <leaf> '(' <cx-free> type-id ',' assign-expr <cx-pop> ')'
            | '__builtin_convertvector' <leaf> '(' <cx-free> assign-expr ',' type-id <cx-pop> ')'
            | '__builtin_offsetof' <leaf> '(' <cx-free> type-id ',' offset-path <cx-pop> ')' ;
offset-path = IDENT <leaf> { '.' IDENT <leaf> | '[' expr ']' } ;

paren-expr  = '(' <o-prev> <cx-free> paren-body <cx-pop> ')' ;
paren-body  = ? at-lbrace ? compound <n-stmt-expr>
            | '...' fold-op <op> assign-expr <fold-check> <n-fold>
            | expr paren-rest ;
paren-rest  = ? at-fold ? <fold-check> fold-op <op> '...' [ fold-op assign-expr <fold-check> ] <n-fold-right>
            | <n-paren-expr> ;
fold-op     = binop | '=' | compound-op | ? at-comma-op ? ',' ;


lambda      = <o> '[' <block-enter> <cx-free> [ ? not-rbracket ? captures ] ']' lambda-rest <cx-pop> <block-leave>
              <n-lambda> ;
captures    = <o> capture { ',' capture } <n-captures> ;
capture     = <o> capture-form [ '...' ] <n-capture> ;
capture-form = '&' [ '...' ]! [ IDENT <leaf> <declare-capture> [ capture-init ] ]
            | '=' <leaf>
            | 'this' <leaf>
            | '*' 'this' <leaf>
            | '...' IDENT <leaf> <declare-capture> capture-init
            | IDENT <leaf> <declare-capture> [ capture-init ] ;
capture-init = '=' <cx-free> assign-expr <cx-pop> | braced
            | '(' <cx-free> expr <cx-pop> ')' ;
lambda-rest = [ '<' <tparams-enter> tparam-list '>' <cx-pop> [ requires-clause ]! <params-keep> ]
              attrs
              [ '(' <params-enter> param-clause ')' <params-keep> ]
              { ? at-lambda-spec ? lambda-spec }
              [ '->' <o-prev> <cx-typeonly> type-id <cx-pop> <n-trailing> ]
              [ requires-clause ]
              <body-enter> compound <body-leave> ;
lambda-spec = 'mutable' <l-spec> | 'constexpr' <l-spec> | 'consteval' <l-spec> | 'static' <l-spec>
            | 'noexcept' <o-prev> [ ? at-lparen ? '(' <cx-free> expr <cx-pop> ')' ] <n-noexcept>
            | attr ;

requires-expr = 'requires' <o-prev> <block-enter> <cx-free>
              [ '(' <params-enter> param-clause ')' <params-keep> ]
              '{' requirement { ? more-member ? requirement } '}' <cx-pop> <block-leave>
              <n-requires-expr> ;
requirement = <o> requirement-body <n-req> ;
requirement-body = ? at-type-requirement ? 'typename' <f-typeonly> qual-id ';'
            | '{' <cx-free> expr <cx-pop> '}' ['noexcept' <l-spec>]
              [ '->' <f-typeonly> qual-id ] ';'
            | ? at-nested-requirement ? 'requires' <o-prev> <cx-free> assign-expr <cx-pop> <n-requires-clause> ';'
            | expr ';' ;

(* ---- names ([expr.prim.id], [temp.names]) ------------------------------------------------------- *)
qual-id     = <o> <q-start> [ '::' <q-global> ] { ? at-nns ? nns-part '::' <q-enter> } unqual-id <n-qid> ;
nns-part    = [ 'template' <q-template> ] nns-name ;
nns-name    = IDENT <q-nns-name> <leaf> [ ? at-targs ? targs ]
              [ ? at-pack-index ? <o1> '...' '[' <cx-free> expr <cx-pop> ']' <q-decltype> <n-pack-index> ]
            | 'decltype' <q-decltype> '(' <cx-free> expr <cx-pop> ')'
              [ ? at-pack-index ? <o1> '...' '[' <cx-free> expr <cx-pop> ']' <n-pack-index> ] ;
unqual-id   = [ 'template' <q-template> ] unqual-name ;
unqual-name = IDENT <q-name> <leaf> [ ? at-targs ? targs ]
            | operator-id [ ? at-operator-targs ? targs ]
            | <o> '~' <q-dtor> dtor-type <n-dtor-name> ;
dtor-type   = IDENT <q-name> <leaf> [ ? at-targs ? targs ]
            | 'decltype' '(' <cx-free> expr <cx-pop> ')' ;
operator-id = <o> 'operator' <q-operator> operator-name <n-operator-name> ;
operator-name = ? at-overloadable ? overloadable
            | <o> <cx-free> <f-typeonly> conversion-type <cx-pop> <n-conversion> ;
overloadable = 'new' [ ? at-delete-array ? '[' ']' ] | 'delete' [ ? at-delete-array ? '[' ']' ]
            | 'co_await' | '(' ')' | '[' ']' | '->' | '->*' | '~' | '!' | '+' | '-' | '*' | '/' | '%' | '^'
            | '&' | '|' | '=' | compound-op | '==' | '!=' | '<' | '<=' | '<=>' | '&&' | '||' | '<<' | '++'
            | '--' | ','
            | '>' [ ? at-joint-gt ? '>' [ ? at-joint-eq ? '=' ]! | ? at-joint-eq ? '=' ]!
            | STRING <leaf> [ ? at-literal-suffix ? IDENT <leaf> ] ;
conversion-type = <o> <ds-open> <f-abstract> type-spec type-spec-seq { ? at-conversion-ptr ? ptr-op }
              <ds-close> <n-type-id> ;
targs       = '<' <o-prev> <cx-targs> [ ? not-gt ? targ { ',' targ } ] <cx-pop> '>' <n-targs> ;
targ        = ? starts-type-here ? (targ-type / targ-expr) | targ-expr ;
targ-type   = type-id ? at-targ-end ? [ '...' <o1> <n-expand> ] ;
targ-expr   = assign-expr ? at-targ-end ? [ '...' <o1> <n-expand> ] ;
")
