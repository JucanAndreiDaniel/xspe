;;;; gram.lisp - the grammar of Rust, edition 2024, after the Rust Reference [RUSTREF]
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The rules follow the Reference's productions, left-factored for LL(k), k at most 2. A predicate
;;;; (? p ?) is in tree.lisp, as is each action (< a >). README.md says how each place that LL(k) cannot
;;;; decide is decided.

(in-package :xcc.rust)

(defmacro rust-grammar (text)
  `(defgrammar rust
     (:prefix g) (:k 2) (:start file) (:peek g-peek) (:next g-next) (:fail g-fail)
     (:tokens ,@(loop for c in *classes* collect `(,c ,(kname c))))
     (:literals ,@(loop for p in *punct* collect `(,(second p) ,(kname (first p))))
                ,@(loop for w in *keywords* collect `(,w ,(kname (if (string= w "Self") "selfty" w))))
                ("_" +k-under+))
     (:text ,text)))

(rust-grammar "
(* ---- the crate, attributes, paths ---------------------------------------------------------- *)
file        = <o> inner-attrs { item } EOF <n-file> ;
inner-attrs = { ? inner-ahead ? inner-attr } ;
inner-attr  = '#' <o-prev> '!' '[' attr-body ']' <n-inner-attr> | IDOC <l-inner-doc> ;
outer-attr  = '#' <o-prev> '[' attr-body ']' <n-attr> | ODOC <l-doc> ;
attr-body   = 'unsafe' <f-unsafe> '(' attr-meta ')' | attr-meta ;
attr-meta   = simple-path [ delim | '=' <cx-none> expr <cx-pop> ] ;
delim       = '(' <tt> ')' | '[' <tt> ']' | '{' <tt> '}' ;

path-ident  = IDENT <l-ident> | 'self' <l-ident> | 'Self' <l-ident> | 'super' <l-ident>
            | 'crate' <l-ident> ;
simple-path = <o> [ '::' <f-global> ] simple-seg { '::' simple-seg } <n-path> ;
simple-seg  = <o> path-ident <n-seg> ;
visibility  = 'pub' <o-prev>
              [ ? pub-restrict ? '(' ( 'crate' <l-ident> | 'self' <l-ident> | 'super' <l-ident>
                                     | 'in' simple-path ) ')' ]
              <n-vis> ;

(* ---- items ------------------------------------------------------------------------------- *)
item        = <o> { outer-attr } item-body <w-attributed> ;
item-body   = <o> [ visibility ] item-kind ;
item-kind   = ? const-trait ? 'const' <refuse-const-trait> nested-kind
            | ? impl-restriction ? 'impl' <refuse-restriction> '(' <tt> ')' nested-kind
            | ? fn-ahead ? fn-item
            | const-item
            | static-item
            | 'unsafe' <f-unsafe> ( trait-item | impl-item | mod-item | 'extern' extern-block )
            | 'extern' ( extern-crate | extern-block )
            | mod-item
            | 'use' use-tree ';' <n-use>
            | type-item
            | struct-item
            | enum-item
            | ? is-union ? union-item
            | ? is-auto ? IDENT <refuse-auto> trait-item
            | trait-item
            | impl-item
            | ? is-macro-rules ? macro-rules
            | item-macro ;
nested-kind = <enter> ? depth-ok ? item-kind <leave> ;

fn-item     = [ 'const' <f-const> ] [ 'async' <f-async> ]
              [ 'unsafe' <f-unsafe> | ? safe-word ? IDENT <f-safe> ]
              [ 'extern' <f-extern> [ abi ] ]
              'fn' IDENT <l-ident> [ generics ] params [ '->' <o-prev> type <n-ret> ] [ where-clause ]
              ( block <f-body> | ';' ) <n-fn> ;
abi         = STR <l-abi> ;
params      = <o> '(' [ param { ',' param } [ ',' ] ] ')' <n-params> ;
param       = <o> { outer-attr } param-core <w-attributed> ;
param-core  = ? self-ahead ? self-param
            | '...' <o-prev> <n-variadic>
            | <o> pattern-na ':' ( type | '...' <o-prev> <n-variadic> ) <n-param> ;
self-param  = <o> [ '&' <f-ref> [ LIFETIME <l-lifetime> ] ] [ 'mut' <f-mut> ] 'self'
              [ ':' <f-body> type ] <n-self-param> ;

generics    = <o> '<' <enter> ? depth-ok ? [ gparam { ',' gparam } [ ',' ] ] <leave> '>' <n-generics> ;
gparam      = <o> { outer-attr } gparam-core <w-attributed> ;
gparam-core = LIFETIME <o-prev> <l-lifetime> [ ':' [ lt-bounds ] ] <n-lt-param>
            | 'const' <o-prev> IDENT <l-ident> ':' type [ '=' const-arg ] <n-const-param>
            | IDENT <o-prev> <l-ident> [ ':' [ bounds ] ] [ '=' <o-prev> type <n-default> ] <n-ty-param> ;
const-arg   = block | IDENT <l-ident> | neg-lit ;
lt-bounds   = LIFETIME <l-lifetime> { '+' LIFETIME <l-lifetime> } [ '+' ] ;
bounds      = <o> bound { ? more-bound ? '+' bound } [ '+' ]! <n-bounds> ;
bound       = LIFETIME <o-prev> <l-lifetime> <n-bound>
            | 'use' <o-prev> '<' [ use-arg { ',' use-arg } [ ',' ] ] '>' <n-use-bound>
            | '(' <o-prev> trait-bound ')' <n-bound>
            | trait-bound ;
use-arg     = LIFETIME <l-lifetime> | IDENT <l-ident> | 'Self' <l-ident> ;
trait-bound = <o> [ '?' <f-maybe> | '~' <refuse-tilde> 'const' | 'const' <refuse-const-bound>
                  | '[' <refuse-const-bound> 'const' ']' ] [ for-lts ] type-path <n-bound> ;
for-lts     = 'for' <o-prev> generics <n-for-lts> ;
where-clause = 'where' <o-prev> <check-where> [ wpred { ',' wpred } [ ',' ] ] <n-where> ;
wpred       = LIFETIME <o-prev> <l-lifetime> ':' [ lt-bounds ] <n-wpred>
            | <o> [ for-lts ]! type ':' [ bounds ] <n-wpred> ;

struct-item = 'struct' IDENT <l-ident> [ generics ]
              ( '(' <f-tuple> [ tfields ] ')' [ where-clause ] ';'
              | [ where-clause ] ( '{' [ fields ] '}' | ';' ) )
              <n-struct> ;
union-item  = IDENT IDENT <l-ident> [ generics ] [ where-clause ] '{' [ fields ] '}' <n-union> ;
fields      = field { ',' field } [ ',' ] ;
field       = <o> { outer-attr } field-core <w-attributed> ;
field-core  = <o> [ visibility ] IDENT <l-ident> ':' type <n-field> ;
tfields     = tfield { ',' tfield } [ ',' ] ;
tfield      = <o> { outer-attr } tfield-core <w-attributed> ;
tfield-core = <o> [ visibility ] type <n-tfield> ;
enum-item   = 'enum' IDENT <l-ident> [ generics ] [ where-clause ]
              '{' [ variant { ',' variant } [ ',' ] ] '}' <n-enum> ;
variant     = <o> { outer-attr } variant-core <w-attributed> ;
variant-core = <o> [ visibility ] IDENT <l-ident>
              [ '(' <f-tuple> [ tfields ] ')' | '{' <f-body> [ fields ] '}' ]
              [ '=' <o-prev> <cx-none> expr <cx-pop> <n-discr> ] <n-variant> ;

trait-item  = 'trait' IDENT <l-ident> [ generics ] [ ':' [ bounds ] ] [ where-clause ]
              ( '{' <cx-trait> inner-attrs { assoc-item } <cx-pop> '}'
              | '=' <refuse-trait-alias> [ bounds ] [ where-clause ] ';' ) <n-trait> ;
impl-item   = 'impl' [ ? impl-generics ? generics ] [ '!' <refuse-neg> ]! type [ 'for' <f-trait> type ]
              [ where-clause ] '{' <cx-impl> inner-attrs { assoc-item } <cx-pop> '}' <n-impl> ;
assoc-item  = <o> { outer-attr } assoc-body <w-attributed> ;
assoc-body  = <o> [ visibility ] assoc-kind ;
assoc-kind  = ? fn-ahead ? fn-item
            | const-item
            | type-item
            | ? is-default ? IDENT <refuse-default> <enter> ? depth-ok ? assoc-kind <leave>
            | item-macro ;
const-item  = 'const' ( IDENT <l-ident> | '_' <l-ident> ) ':' type
              [ '=' <f-body> <cx-none> expr <cx-pop> ] ';' <n-const> ;
static-item = 'static' [ 'mut' <f-mut> ] IDENT <l-ident> ':' type
              [ '=' <f-body> <cx-none> expr <cx-pop> ] ';' <n-static> ;
type-item   = 'type' IDENT <l-ident> [ generics ] [ ':' [ bounds ] ] [ where-clause ]
              [ '=' <f-body> type [ where-clause ] ] ';' <n-type-alias> ;

mod-item    = 'mod' IDENT <l-ident>
              ( ';' | '{' <f-body> <enter> ? depth-ok ? <cx-free> inner-attrs { item } <cx-pop> <leave> '}' )
              <n-mod> ;
extern-crate = 'crate' ( IDENT <l-ident> | 'self' <l-ident> )
              [ 'as' ( IDENT <l-ident> | '_' <l-ident> ) ] ';' <n-extern-crate> ;
extern-block = [ abi ] '{' <cx-extern> inner-attrs { extern-item } <cx-pop> '}' <n-extern-block> ;
extern-item = <o> { outer-attr } extern-body <w-attributed> ;
extern-body = <o> [ visibility ] extern-kind ;
extern-kind = ? fn-ahead ? fn-item
            | 'unsafe' <f-unsafe> static-item
            | ? safe-word ? IDENT <f-safe> static-item
            | static-item
            | type-item
            | item-macro ;

use-tree    = '::' <o-prev> use-tail <n-use-global> | use-tail ;
use-tail    = '*' <o-prev> <n-use-glob>
            | '{' <o-prev> <enter> ? depth-ok ? [ use-tree { ',' use-tree } [ ',' ] ] <leave> '}' <n-use-group>
            | <o> path-ident [ '::' <enter> ? depth-ok ? use-tail <leave> | 'as' ( IDENT <l-ident> | '_' <l-ident> ) <f-body> ]
              <n-use-tree> ;

item-macro  = simple-path '!' <check-macro-path>
              ( '(' <tt> ')' ';' | '[' <tt> ']' ';' | '{' <tt> '}' ) <n-item-macro> ;
macro-rules = IDENT '!' IDENT <l-ident>
              ( '(' mrules ')' ';' | '[' mrules ']' ';' | '{' mrules '}' ) <n-macro-rules> ;
mrules      = mrule { ';' mrule } [ ';' ] ;
mrule       = <o> matcher '=>' delim <n-mrule> ;
matcher     = '(' <tt-matcher> ')' | '[' <tt-matcher> ']' | '{' <tt-matcher> '}' ;

(* ---- types -------------------------------------------------------------------------------- *)
type        = 'impl' <o-prev> bounds <n-ty-impl>
            | 'dyn' <o-prev> bounds <n-ty-dyn>
            | type-other ;
type-nb     = 'impl' <o-prev> trait-bound <n-ty-impl>
            | 'dyn' <o-prev> trait-bound <n-ty-dyn>
            | type-other ;
type-other  = <enter> ? depth-ok ? type-atom <leave> ;
type-atom   = '(' <o-prev> [ type { ',' type } [ ',' <f-comma> ] ] ')' <n-ty-tuple>
            | '[' <o-prev> type [ ';' <f-repeat> <cx-none> expr <cx-pop> ] ']' <n-ty-array>
            | '*' <o-prev> ( 'const' <f-const> | 'mut' <f-mut> ) type-nb <n-ty-ptr>
            | '&' <o-prev> [ LIFETIME <l-lifetime> ] [ 'mut' <f-mut> ] type-nb <n-ty-ref>
            | '!' <o-prev> <n-ty-never>
            | '_' <o-prev> <n-ty-infer>
            | fn-type
            | <o> qself '::' type-seg { '::' type-seg }! <n-path>
            | <o> type-path [ '!' <check-macro-path> delim ]! <w-macro> ;
qself       = <o> '<' type [ 'as' type-path ] '>' <n-qself> ;
fn-type     = <o> [ for-lts ] [ 'unsafe' <f-unsafe> ] [ 'extern' <f-extern> [ abi ] ] 'fn'
              '(' <cx-fnty> [ fnparam { ',' fnparam } [ ',' ] ] <cx-pop> ')'
              [ '->' <f-body> type-nb ] <n-ty-fn> ;
fnparam     = <o> { outer-attr } fnparam-core <w-attributed> ;
fnparam-core = '...' <o-prev> <n-variadic>
            | <o> fnparam-typed <n-param> ;
fnparam-typed = ? named-param ? ( IDENT <l-ident> | '_' <l-ident> ) ':' ( type | '...' <o-prev> <n-variadic> )
            | type ;
type-path   = <o> [ '::' <f-global> ] type-seg { '::' type-seg }! <n-path> ;
type-seg    = <o> path-ident [ ? colon-args ? '::' ( gargs | fn-sugar ) ]!
              [ ? type-args ? ( gargs | fn-sugar ) ]! <n-seg> ;
fn-sugar    = <o> '(' [ type { ',' type } [ ',' ] ] ')' [ '->' <f-body> type-nb ] <n-fn-sugar> ;
gargs       = <o> '<' [ garg { ',' garg } [ ',' ] ] '>' <n-gargs> ;
garg        = LIFETIME <l-lifetime>
            | block
            | neg-lit
            | <o> type ( ? assoc-head ? assoc-tail | <drop> ) ;
assoc-tail  = '=' assoc-value <n-assoc-eq> | ':' [ bounds ] <n-assoc-bound> ;
assoc-value = block | neg-lit | type ;
neg-lit     = <o> [ '-' <f-neg> ] literal <n-neg-lit> ;
literal     = INT <l-lit> | FLOAT <l-lit> | CHAR <l-lit> | STR <l-lit> | BYTE <l-lit>
            | BYTESTR <l-lit> | CSTR <l-lit> | 'true' <l-lit> | 'false' <l-lit> ;

(* ---- statements --------------------------------------------------------------------------- *)
block       = <o> '{' <enter> ? depth-ok ? <cx-free> inner-attrs { stmt } <cx-pop> <leave> '}' <n-block> ;
stmt        = ';' <o-prev> <n-empty>
            | <o> { outer-attr }! stmt-body <w-attributed> ;
stmt-body   = ? item-start ? item-body
            | ? is-let ? let-stmt
            | ? super-let ? 'super' <refuse-super-let> let-stmt
            | <o> <stmt-begin> expr stmt-tail <n-expr-stmt> ;
stmt-tail   = ? stmt-done ? [ ';' <f-semi> ]! <stmt-fin>
            | ';' <f-semi> <stmt-fin> ;
let-stmt    = 'let' <o-prev> pattern-na [ ':' type ]
              [ '=' <f-body> <cx-none> expr <cx-pop> [ 'else' <f-else> block ] ] ';' <n-let> ;

(* ---- expressions, lowest precedence first ------------------------------------------------- *)
expr        = <enter> ? depth-ok ? assign <leave> ;
assign      = range-expr [ ? assign-next ? <o1> <op> assign-op expr <n-assign> ] ;
assign-op   = '=' | '+=' | '-=' | '*=' | '/=' | '%=' | '^=' | '&' '=' | '|' '=' | '<' '<' '='
            | '>' '>' '=' ;
range-expr  = '..' <o-prev> <f-noleft> [ ? expr-start ? lor ] <n-range>
            | '..=' <o-prev> <f-noleft> <f-incl> lor <n-range>
            | lor [ ? cont ? ( <o1> '..' [ ? expr-start ? lor ] <n-range>
                             | <o1> '..=' <f-incl> lor <n-range> ) ] ;
lor         = land { ? oror ? <o1> <op> '|' '|' land <n-or> } ;
land        = operand { ? andand ? <o1> <op> '&' '&' operand <n-and> } ;
operand     = ? let-here ? 'let' <o-prev> pattern '=' <cx-nolet> cmp <cx-pop> <n-let-expr>
            | cmp ;
cmp         = bitor [ ? cmpop ? <o1> <op> cmp-op bitor <n-bin> ] ;
cmp-op      = '==' | '!=' | '<' [ ? eq-joined ? '=' ] | '>' [ ? eq-joined ? '=' ] ;
bitor       = bitxor { ? pipe1 ? <o1> <op> '|' bitxor <n-bin> } ;
bitxor      = bitand { ? cont ? <o1> <op> '^' bitand <n-bin> } ;
bitand      = shift { ? amp1 ? <o1> <op> '&' shift <n-bin> } ;
shift       = add { ? shiftop ? <o1> <op> ( '<' '<' | '>' '>' ) add <n-bin> } ;
add         = mul { ? cont ? <o1> <op> ( '+' | '-' ) mul <n-bin> } ;
mul         = cast { ? cont ? <o1> <op> ( '*' | '/' | '%' ) cast <n-bin> } ;
cast        = unary { ? cont ? <o1> 'as' type-nb <n-cast> } ;
unary       = <enter> ? depth-ok ? <o> { outer-attr }! prefix <w-attributed> <leave> ;
prefix      = '-' <o-prev> unary <n-neg>
            | '!' <o-prev> unary <n-not>
            | '*' <o-prev> unary <n-deref>
            | '&' <o-prev> [ ? raw-ref ? IDENT <f-raw> ( 'const' <f-const> | 'mut' <f-mut> ) ]
              [ 'mut' <f-mut> ] unary <n-addr>
            | postfix ;
postfix     = primary { ? cont ? postfix-op } ;
postfix-op  = '.' dot-tail
            | <o1> '(' <cx-none> [ args ] <cx-pop> ')' <n-call>
            | <o1> '[' <cx-none> expr <cx-pop> ']' <n-index>
            | <o1> '?' <n-try> ;
dot-tail    = <o1> 'await' <n-await>
            | <o1> INT <l-index> <n-tindex>
            | <o1> IDENT <l-ident> [ '::' gargs <check-turbo> ]!
              [ '(' <f-call> <cx-none> [ args ] <cx-pop> ')' ]! <n-field-expr> ;
args        = expr { ',' expr } [ ',' ] ;

primary     = ? const-closure ? 'const' <refuse-const-closure> closure
            | literal
            | path-expr
            | '(' <o-prev> <cx-none> [ expr { ',' expr } [ ',' <f-comma> ] ] <cx-pop> ')' <n-tuple>
            | '[' <o-prev> <cx-none> [ expr ( ';' <f-repeat> expr | { ',' expr } [ ',' ] ) ] <cx-pop> ']'
              <n-array>
            | blocklike
            | 'async' <o-prev> <f-async> [ 'move' <f-move> ] ( block <n-async-block> | closure )
            | 'move' <o-prev> <f-move> closure
            | <o> closure
            | 'return' <o-prev> [ ? expr-start ? expr ] <n-return>
            | 'break' <o-prev> [ LIFETIME <l-lifetime> ]! [ ? expr-start ? expr ] <n-break>
            | 'continue' <o-prev> [ LIFETIME <l-lifetime> ]! <n-continue>
            | '_' <o-prev> <n-underscore> ;
closure     = '|' [ cparam { ',' cparam } [ ',' ] ] '|' ( '->' <f-body> type-nb block | expr )
              <n-closure> ;
cparam      = <o> { outer-attr } cparam-core <w-attributed> ;
cparam-core = <o> pattern-na [ ':' type ] <n-cparam> ;

path-expr   = expr-path
              [ ? struct-ok ? <o1> '{' <cx-none> [ sfield { ',' sfield } [ ',' ] ] <cx-pop> '}'
                <n-struct-expr> ]
              [ ? bang-macro ? <check-macro-path> <o1> '!' delim <n-macro-expr> <ends-macro> ] ;
sfield      = <o> { outer-attr } sfield-core <w-attributed> ;
sfield-core = '..' <o-prev> expr <n-base>
            | <o> INT <l-index> ':' expr <n-field-init>
            | <o> IDENT <l-ident> [ ':' expr ] <n-field-init> ;
expr-path   = <o> expr-head { ? more-seg ? '::' expr-seg } <n-path> ;
expr-head   = qself '::' expr-seg
            | [ '::' <f-global> ] expr-seg ;
expr-seg    = <o> path-ident [ ? turbofish ? '::' gargs ] <n-seg> ;

blocklike   = <enter> ? depth-ok ? block-expr <leave> <ends> ;
block-expr  = block
            | 'unsafe' <o-prev> block <n-unsafe-block>
            | 'const' <o-prev> block <n-const-block>
            | loop-expr
            | if-expr
            | 'match' <o-prev> <cx-scrut> expr <cx-pop> '{' <cx-none> inner-attrs { arm } <cx-pop> '}'
              <n-match>
            | LIFETIME <o-prev> <l-lifetime> ':' labelled <n-label> ;
labelled    = loop-expr | block ;
loop-expr   = 'loop' <o-prev> block <n-loop>
            | 'while' <o-prev> <cx-cond> expr <cx-pop> block <n-while>
            | 'for' <o-prev> pattern 'in' <cx-scrut> expr <cx-pop> block <n-for-loop> ;
if-expr     = 'if' <o-prev> <cx-cond> expr <cx-pop> block [ 'else' else-part ]! <n-if> ;
else-part   = <enter> ? depth-ok ? if-expr <leave> | block ;
arm         = <o> { outer-attr } arm-core <w-attributed> ;
arm-core    = <o> pattern [ 'if' <f-guard> <cx-guard> expr <cx-pop> ] '=>' <arm-begin> expr arm-tail
              <n-arm> ;
arm-tail    = ? ended-block ? [ ',' ]! <stmt-fin>
            | ? at-rbrace ? <stmt-fin>
            | ',' <stmt-fin> ;

(* ---- patterns ------------------------------------------------------------------------------ *)
pattern     = <o> [ '|' ] pattern-na { '|' pattern-na } <w-or> ;
pattern-na  = <enter> ? depth-ok ? pat-atom <leave> ;
pat-atom    = '_' <o-prev> <n-pat-wild>
            | '..' <o-prev> ( ? pat-bound-start ? range-bound <n-pat-range-to> | <n-pat-rest> )
            | '..=' <o-prev> <f-incl> range-bound <n-pat-range-to>
            | <o> neg-lit lit-tail
            | 'ref' <o-prev> <f-ref> [ 'mut' <f-mut> ] IDENT <l-ident> [ '@' pattern-na ] <n-pat-bind>
            | 'mut' <o-prev> <f-mut> IDENT <l-ident> [ '@' pattern-na ] <n-pat-bind>
            | '&' <o-prev> [ 'mut' <f-mut> ]! pattern-na <n-pat-ref>
            | '(' <o-prev> [ pattern { ',' pattern } [ ',' <f-comma> ] ] ')' <n-pat-tuple>
            | '[' <o-prev> [ pattern { ',' pattern } [ ',' ] ] ']' <n-pat-slice>
            | <o> expr-path path-tail ;
range-bound = neg-lit | expr-path ;
lit-tail    = '..=' <f-incl> range-bound <n-pat-range>
            | '..' [ ? pat-bound-start ? range-bound ] <n-pat-range>
            | '...' <refuse-dots> range-bound <n-pat-range>
            | <n-pat-lit> ;
path-tail   = '{' [ pfield { ',' pfield } [ ',' ] ] '}' <n-pat-struct>
            | '(' [ pattern { ',' pattern } [ ',' ] ] ')' <n-pat-tstruct>
            | '!' <check-macro-path> delim <n-pat-macro>
            | '@' pattern-na <n-pat-at>
            | '..=' <f-incl> range-bound <n-pat-range>
            | '..' [ ? pat-bound-start ? range-bound ] <n-pat-range>
            | '...' <refuse-dots> range-bound <n-pat-range>
            | <n-pat-path> ;
pfield      = <o> { outer-attr } pfield-core <w-attributed> ;
pfield-core = '..' <check-rest-attr> <o-prev> <n-pat-rest> <check-rest-last>
            | <o> INT <l-index> ':' <f-body> pattern <n-pat-field>
            | <o> [ 'ref' <f-ref> ] [ 'mut' <f-mut> ] IDENT <l-ident> [ ':' <f-body> pattern ]
              <n-pat-field> ;
")
