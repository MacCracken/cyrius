#!/bin/sh
# tests/gates/toolchain/emit_js_rows.sh — 6.8.4
#
# `cycc --emit-js` writes every token of the source that is not a type's, or refuses the file by the line and
# the name of what it does not write.
#
# ⛔ WHAT IT DID BEFORE. A keyword token lost its text in the lexer, so a name spelled like one was written
# as nothing: `p.finally(1)` -> `p.(1)`, exit 0, nothing on stderr. Many places refused such a name instead
# (`import { delete as d }`, `async(1)`, `interface from {}`), and a `/` after one began a regular expression.
# And the parser consumed `static`, `get`, `*`, `extends`, a label, an enum ... without recording them, so the
# emitter left them out: `class C { static foo() {} }` -> `class C { foo() {} }`, exit 0 as well.
# docs/development/issues/archived/2026-12-25-yeo-cy-test-emit-js-drops-keyword-names.md,
# ...-yeo-cy-test-emit-js-drops-constructs-silently.md and ...-yeo-cy-test-emit-js-drops-spaces-in-jsx-text.md
#
#   A  every .ts and .tsx of tests/fixtures/ts_emit with a .js beside it: rc 0, no stderr, the .js byte for byte
#      (what that .js does when it runs is emit_js_runs_under_node.sh's)
#   B  what is refused: rc 1, nothing on stdout, and one line, the whole of it, on stderr
#   C  every word TS_KW_LOOKUP knows, in every place JavaScript takes any name (one file a place)
#   D  every contextual word (the list is this gate's own), in every place JavaScript takes an identifier,
#      and in the places of a type's name, which leave nothing in the output
#   F  the rows of the three filings, word for word: what each comes out as, or the line that refuses it. The
#      ones that are written are run once more as one file
#   N  single shapes, each with its whole output: what decides whether such a word is a name (a line break,
#      `=>`, a second `as`, the file's first byte), and what was met beside them (a line break ends a type,
#      a pattern in `catch`, `for (x in o)`, `c ? (a) : x => x`); and where a type ends or a statement does
#      (type arguments, `as`, a modifier on a line of its own, a type-only statement as a loop's body); and
#      what an enum is: which member has a reverse entry, whose value counts on, which block it belongs to; and
#      what `constructor(private x)` is: a field that stands first, set first in the body or behind `super(...)`
#   J  JSX, which is lowered and not copied: the blanks of a text (a line's edge loses them where the text breaks
#      there, and nowhere else: `Hi {name}` was written `"Hi", name`), character references, an attribute's
#      string, which has no escapes, what else an attribute may be, where the code in `{ }` ends, and which tag is a value (`a.b`, `_a`, `this`) and which a string (`a:b`, `A-b`)
#   T  members of a type that were refused: they leave nothing, and what follows them is written
#   R  a reserved word where a name has to be bound: refused, nothing written; and every word JavaScript
#      reserves (the list is this gate's own), one by one, in each place a variable is named
# Every expected text is this gate's, never the compiler's.
#
# mutant: kw_span_cleared src/frontend/ts/lex.cyr TS_EMIT_IDENT_FINISH "    TS_ADDTOK(ts_base, tok, val);" => "    if (tok != TS_TOK_IDENT) { val = 0; }\n    TS_ADDTOK(ts_base, tok, val);" -> "C member"
# mutant: kw_member_divides src/frontend/ts/lex.cyr TS_ENDS_VALUE "if (prv == TS_TOK_DOT || prv == TS_TOK_Q_DOT) { return 1; }" => "" -> "C divided"
# mutant: word_not_contextual src/frontend/ts/lex.cyr TS_IS_CONTEXTUAL_KW "    if (t == TS_TOK_KW_KEYOF)       { return 1; }\n" => "" -> "D function"
# mutant: loop_of_divides src/frontend/ts/lex.cyr TS_ENDS_VALUE "if (TS_OF_IS_LOOP(ts_base, i) == 1) { return 0; }" => "" -> "N for-of-regex"
# mutant: line_break_unseen src/frontend/ts/lex.cyr TS_ADDTOK "{ lw = lw | TS_TOKF_NL; }" => "{ }" -> "N break-line"
# mutant: async_call_is_arrow src/frontend/ts/parse.cyr TS_PARSE_PRIMARY "if (TS_LOOKAHEAD_IS_ARROW_AT(ts_base, TS_PARSE_IDX(ts_base) + 1) == 1) {" => "if (ahead == TS_TOK_LPAREN) {" -> "N async-call"
# mutant: this_is_a_parameter src/frontend/ts/parse.cyr TS_PARSE_ARROW_PARAMS "if (pname_t != TS_TOK_KW_THIS || is_rest == 1 || TS_CST_TOP() != base) { p_this = 0; TS_CST_PUSH(p); }" => "p_this = 0; TS_CST_PUSH(p);" -> "N this-parameter"
# mutant: type_always_modifier src/frontend/ts/parse.cyr TS_SPEC_TYPE_IS_MODIFIER "if (a1 != TS_TOK_KW_AS) { return 1; }" => "return 1;" -> "N import-type-as"
# mutant: as_past_a_line src/frontend/ts/parse.cyr TS_AT_ASSERTION "return 1 - TS_PARSE_NL(ts_base, 0);" => "return 1;" -> "N as-line"
# mutant: abstract_names_a_type src/frontend/ts/parse.cyr TS_PARSE_TYPE_PRIMARY "if (t == TS_TOK_KW_ABSTRACT && TS_PARSE_PEEK_AHEAD(ts_base, 1) == TS_TOK_KW_NEW) {" => "if (t == 0) {" -> "N abstract-new"
# mutant: type_specifier_kept src/frontend/ts/parse.cyr TS_PARSE_IMPORT "if (sp_type == 1) { TS_AST_SET_FLAG(ts_base, spec, TS_ASTF_ERASED); TS_PARSE_ERASE(ts_base, sp_from); }" => "" -> "N import-type-T"
# mutant: name_at_offset_0 src/backend/js/emit.cyr _TS_JS "if (_span_len(span) == 0) {" => "if (_is_node_ref(p0) == 1) {" -> "N first-byte"
# mutant: readonly_never_a_name src/frontend/ts/parse.cyr TS_PARSE_SKIP_READONLY "    if (TS_IS_NAME_TOK(a) == 1 || a == TS_TOK_STRING || a == TS_TOK_INT || a == TS_TOK_LBRACKET) {" => "    if (a >= 0) {" -> "N type-members"
# mutant: predicate_past_a_line src/frontend/ts/parse.cyr TS_PARSE_TYPE "if (TS_TOK_HAS(ts_base, TS_PARSE_IDX(ts_base), TS_TOKF_IS) == 1 && TS_PARSE_NL(ts_base, 0) == 0) {" => "if (TS_TOK_HAS(ts_base, TS_PARSE_IDX(ts_base), TS_TOKF_IS) == 1) {" -> "N predicate-line"
# mutant: any_word_predicates src/frontend/ts/parse.cyr TS_PARSE_TYPE "if (TS_TOK_HAS(ts_base, TS_PARSE_IDX(ts_base), TS_TOKF_IS) == 1 && TS_PARSE_NL(ts_base, 0) == 0) {" => "if (TS_PARSE_PEEK(ts_base) == TS_TOK_IDENT && TS_PARSE_NL(ts_base, 0) == 0) {" -> "B type-then-call"
# mutant: index_past_a_line src/frontend/ts/parse.cyr TS_PARSE_TYPE_POSTFIX "while (TS_PARSE_PEEK(ts_base) == TS_TOK_LBRACKET && TS_PARSE_NL(ts_base, 0) == 0) {" => "while (TS_PARSE_PEEK(ts_base) == TS_TOK_LBRACKET) {" -> "N array-after-type"
# mutant: no_accessor_signature src/frontend/ts/parse.cyr TS_PARSE_TYPE_MEMBER "if (accessor == 1) { TS_PARSE_CONSUME(ts_base); }" => "accessor = 0;" -> "T accessors"
# mutant: comma_ends_the_body src/frontend/ts/parse.cyr TS_PARSE_TYPE_MEMBERS "if (TS_PARSE_MATCH(ts_base, TS_TOK_COMMA) == 0) { TS_PARSE_MATCH(ts_base, TS_TOK_SEMI); }" => "TS_PARSE_MATCH(ts_base, TS_TOK_SEMI);" -> "T commas"
# mutant: catch_name_only src/frontend/ts/parse.cyr TS_PARSE_TRY "if (pt == TS_TOK_LBRACE || pt == TS_TOK_LBRACKET) {" => "if (pt == 0) {" -> "N catch-pattern"
# mutant: loop_in_operates src/frontend/ts/parse.cyr TS_PARSE_BINARY "if (op == TS_TOK_KW_IN && TS_PARSE_IDX(ts_base) == _ts_for_in) { prec = 0; }" => "" -> "N for-in-name"
# mutant: colon_is_a_type src/frontend/ts/parse.cyr TS_LOOKAHEAD_IS_ARROW_AT "var owner = TS_PAREN_COLON_OWNER(ts_base, start);" => "var owner = 0;" -> "N conditional-arrow"
# mutant: arrow_past_a_line src/frontend/ts/parse.cyr TS_STMT_ENDS_BEFORE "    if (TS_TOK_HAS(ts_base, i, TS_TOKF_NL) == 0) { return 0; }\n" => "    if (i >= 0) { return 0; }\n" -> "N conditional-line"
# mutant: reserved_binds src/frontend/ts/parse.cyr TS_PARSE_IMPORT "{ binds = TS_IS_BINDING_NAME_TOK(ti); }" => "{ }" -> "R import"
# mutant: take_accepts_all src/backend/js/emit.cyr _tk "if (TS_PEEKT(ts_base, i) != kind) { _js_bad = i; return 0; }" => "" -> "B rest-of-line"
# mutant: taken_unwritten src/backend/js/emit.cyr _ej_member_mods "\"static \"" => "\"\"" -> "C field"
# mutant: static_unrecorded src/frontend/ts/parse.cyr TS_PARSE_SKIP_MODIFIERS "flags = flags | TS_ASTF_STATIC;" => "" -> "C static-fn"
# mutant: getter_unrecorded src/frontend/ts/parse.cyr TS_PARSE_CLASS_MEMBER_IN "flags = flags | TS_ASTF_GET;" => "" -> "C getter"
# mutant: generator_unrecorded src/frontend/ts/parse.cyr TS_PARSE_DECL_FUNCTION "if (fn_gen == 1) { TS_AST_SET_FLAG(ts_base, n, TS_ASTF_GEN); }" => "" -> "N yields"
# mutant: label_erased src/frontend/ts/parse.cyr TS_PARSE_STMT_IN "TS_AST_SET_PAYLOAD(ts_base, lb_n, 0, lb_v);" => "" -> "D label"
# mutant: semi_invented src/backend/js/emit.cyr _tk_semi "    _js_bad = end;\n    _js_bad_semi = 1;\n" => "" -> "B two-statements"
# mutant: type_left_behind src/frontend/ts/parse.cyr TS_PARSE_ERASED_END "if (_ts_bad_end < 0) { _ts_bad_end = i; }" => "" -> "B type-then-type"
# mutant: decorator_unnamed src/frontend/ts/parse.cyr TS_PARSE_DECORATOR_LIST "TS_PARSE_UNSUPPORTED(ts_base, \"a decorator\");" => "" -> "B decorator"
# mutant: private_unnamed src/backend/js/emit.cyr TS_JS_REFUSE_PARSE "{ TS_PARSE_UNSUPPORTED(ts_base, \"a private name\"); }" => "{ }" -> "B private-member"
# mutant: static_block_unnamed src/frontend/ts/parse.cyr TS_PARSE_CLASS_MEMBER_IN "{ TS_PARSE_UNSUPPORTED(ts_base, \"a static block\"); }" => "{ }" -> "F class C { static { init(); } }"
# mutant: tag_unnamed src/frontend/ts/parse.cyr TS_PARSE_CALL_MEMBER "TS_PARSE_UNSUPPORTED(ts_base, \"a tagged template\");" => "" -> "B tagged-line"
# mutant: ambient_is_no_value src/frontend/ts/parse.cyr TS_PARSE_DECL_NAMESPACE "if (TS_NS_HAS_VALUE(ts_base, s) == 1) { has_value = 1; }" => "if (TS_STMT_IS_ERASED(ts_base, s) == 0) { has_value = 1; }" -> "B ambient-in-namespace"
# mutant: bigint_is_two_tokens src/frontend/ts/lex.cyr TS_EMIT_INT "if (load8(src + end) == 110) { end = end + 1; }" => "" -> "F const n = 1_000n;"
# mutant: glued_name_splits src/frontend/ts/lex.cyr TS_EMIT_INT "{ TS_SETERR(ts_base, 20); return 0 - 1; }" => "{ }" -> "B glued-name"
# mutant: no_negative_type src/frontend/ts/parse.cyr TS_PARSE_TYPE_PRIMARY "if (t == TS_TOK_MINUS) {" => "if (t < 0) {" -> "N type-args"
# mutant: no_unique_symbol src/frontend/ts/lex.cyr _ts_type_word "{ return TS_TOKF_UNIQUE; }" => "{ return 0; }" -> "N as-of-unique"
# mutant: args_before_a_value src/frontend/ts/parse.cyr TS_AFTER_TYPE_ARGS "return 1 - TS_BEGINS_EXPR(t);" => "return 1;" -> "N comparisons"
# mutant: attempt_left_behind src/frontend/ts/parse.cyr TS_TRY_TYPE_ARGS "while (i >= at) { TS_TOK_RESTORE(ts_base, i); i = i - 1; }" => "" -> "N comparison-gives-back"
# mutant: split_not_undone src/frontend/ts/parse.cyr TS_TOK_RESTORE "if (kind != 0) { store64(ts_base + TS_TOK_TYPES_OFF + i * 8, kind); }" => "" -> "N comparison-gives-back"
# mutant: new_invents_a_call src/backend/js/emit.cyr _TS_JS "if (p1 > 0) { _ej_params(ts_base, src, p1); }" => "if (p1 > 0) { _ej_params(ts_base, src, p1); } else { _ejs(\"()\"); }" -> "N type-args-new"
# mutant: assertion_is_a_name src/frontend/ts/parse.cyr TS_PARSE_BINARY "if (asserts == 1) { prec = 10; }" => "if (asserts == 1) { prec = 0; }" -> "N as-after-operators"
# mutant: modifier_past_a_line src/frontend/ts/parse.cyr TS_PARSE_SKIP_MODIFIERS "if (t != TS_TOK_KW_STATIC && TS_PARSE_NL(ts_base, 1) == 1) { next_ok = 0; }" => "" -> "N modifier-line"
# mutant: async_method_past_a_line src/frontend/ts/parse.cyr TS_PARSE_OBJECT_LITERAL "if (TS_PARSE_NL(ts_base, 1) == 1) { pre_mod = 0; }" => "" -> "B async-line"
# mutant: class_semicolon_kept src/frontend/ts/parse.cyr TS_PARSE_DECL_CLASS "TS_PARSE_CONSUME_ERASED(ts_base);" => "TS_PARSE_CONSUME(ts_base);" -> "N class-semicolons"
# mutant: number_joins_the_dot src/backend/js/emit.cyr _TS_JS "if (_js_last == TS_TOK_INT) { _ej(32); }" => "" -> "N number-member"
# mutant: signs_join src/backend/js/emit.cyr _ej_op "if (load8(_js_buf + _js_len - 1) == sign) { _ej(32); }" => "" -> "N signs"
# mutant: namespace_kept src/backend/js/emit.cyr _type_names_of " || k == TS_AST_DECL_NAMESPACE" => "" -> "N types-namespace"
# mutant: imported_type_kept src/backend/js/emit.cyr _type_names_of "if (k != TS_AST_IMPORT) { return n; }" => "return n;" -> "N types-exported"
# mutant: type_by_default_kept src/backend/js/emit.cyr _TS_JS "{ _js_len = before; }" => "{ }" -> "N type-by-default"
# mutant: value_is_a_type src/backend/js/emit.cyr _is_only_type "if (_value_decl(ts_base, src, span) == 0) { return 1; }" => "return 1;" -> "N type-and-value"
# mutant: type_only_body_dropped src/backend/js/emit.cyr _ej_sub "{ _ej(59); return 0; }" => "{ return 0; }" -> "N type-only-body"
# mutant: loop_head_leaks src/backend/js/emit.cyr _ej_for_head "if (TS_AST_KIND(ts_base, p) == TS_AST_STMT_VAR_DECL) { _js_omit_semi = head; }" => "_js_omit_semi = head;" -> "N loop-head-closure"
# mutant: postfix_past_a_line src/frontend/ts/parse.cyr TS_PARSE_POSTFIX "if (TS_PARSE_NL(ts_base, 0) == 1) { return expr; }" => "" -> "N postfix-line"
# mutant: return_past_a_line src/frontend/ts/parse.cyr TS_PARSE_RETURN " && TS_PARSE_NL(ts_base, 0) == 0" => "" -> "N return-line"
# mutant: one_list_a_token src/frontend/ts/parse.cyr TS_LOOKAHEAD_IS_ARROW_AT "depth2 = depth2 - 2;" => "" -> "N return-types"
# mutant: arrow_makes_the_type src/frontend/ts/parse.cyr TS_TYPE_LOOKAHEAD_IS_FN "&& t != TS_TOK_KW_THIS) { return 0; }" => "&& t != TS_TOK_KW_THIS) { return 1; }" -> "N return-types"
# mutant: number_takes_arguments src/frontend/ts/lex.cyr _ts_type_word "return prim * TS_TOKF_PRIM;" => "return 0;" -> "N as-compared"
# mutant: arguments_past_a_line src/frontend/ts/parse.cyr TS_PARSE_TYPE_REF "if (prim == 1 || TS_PARSE_NL(ts_base, 0) == 1) { return ref; }" => "if (prim == 1) { return ref; }" -> "N as-line-compared"
# mutant: point_needs_a_digit src/frontend/ts/lex.cyr TS_BEGINS_NUMBER "if (load8(src + p) == 46) { return TS_ISDIGIT(TS_PEEK_CHAR(src, src_len, p, 1)); }" => "" -> "N number-point"
# mutant: point_left_behind src/frontend/ts/lex.cyr TS_EMIT_INT "if (end < src_len && load8(src + end) == 46) {" => "if (end < src_len && load8(src + end) == 46 && TS_ISDIGIT(load8(src + end + 1)) == 1) {" -> "N number-point"
# mutant: conditional_chains src/frontend/ts/lex.cyr TS_LEX_OP_QUESTION "if (c1 == 46 && TS_ISDIGIT(TS_PEEK_CHAR(src, src_len, p, 2)) == 0) {" => "if (c1 == 46) {" -> "N number-conditional"
# mutant: any_tag_closes src/backend/js/emit.cyr _ej_jsx "{ _js_bad = _js_ti; }" => "{ }" -> "B jsx-close"
# mutant: division_is_a_regex src/frontend/ts/parse.cyr TS_AFTER_TYPE_ARGS "if (t == TS_TOK_REGEX) {" => "if (t < 0) {" -> "B divided-type-args"
# mutant: static_modifies_twice src/frontend/ts/parse.cyr TS_PARSE_SKIP_MODIFIERS "(flags & TS_ASTF_STATIC) != 0) { next_ok = 0; }" => "(flags & TS_ASTF_STATIC) != 0) { }" -> "N static-twice"
# mutant: semicolon_past_a_type src/frontend/ts/parse.cyr TS_ERASE_STMT "store64(at, load64(at) | TS_TOKF_OWN);" => "" -> "N type-between"
# mutant: string_becomes_directive src/backend/js/emit.cyr _ej_item "{ _ej(59); }" => "{ }" -> "N no-directive"
# mutant: operator_with_no_text src/backend/js/emit.cyr _ej_op "    if (op == TS_TOK_CARET_EQ)    { _ejs(\"^=\"); return 0; }\n" => "" -> "N operators"
# mutant: enum_named_by_a_word src/frontend/ts/parse.cyr TS_PARSE_DECL_ENUM "var name_v = TS_PARSE_BINDING_NAME(ts_base);" => "var name_v = TS_PARSE_EXPECT(ts_base, TS_TOK_IDENT);" -> "D enum"
# mutant: string_member_reversed src/backend/js/emit.cyr _ej_enum_member "if (is != 2) { _ejs(\"] = \"); _ej_member_str(src, nm); }" => "_ejs(\"] = \"); _ej_member_str(src, nm);" -> "N enum-strings"
# mutant: number_not_reversed src/backend/js/emit.cyr _enum_value_is "    if (k == TS_AST_EXPR_FLOAT) { return 1; }\n" => "    if (k == TS_AST_EXPR_FLOAT) { return 2; }\n" -> "N enum-numbers"
# mutant: counts_past_a_string src/backend/js/emit.cyr _ej_enum_member "if (prev > 0) { is = TS_AST_PAYLOAD(ts_base, prev, 2); }" => "" -> "B enum-after-string"
# mutant: count_starts_again src/backend/js/emit.cyr _ej_enum_member "        v = _enum_int(ts_base, src, init);\n" => "" -> "N enum-numbers"
# mutant: member_stays_bare src/backend/js/emit.cyr _ej_ref "{ _ej_span(src, _js_enum); _ej(46); }" => "{ }" -> "N enum-numbers"
# mutant: shorthand_loses_its_key src/backend/js/emit.cyr _TS_JS "{ _ej_span(src, p0); _ejs(\": \"); }" => "{ }" -> "N enum-computed"
# mutant: enum_declared_twice src/backend/js/emit.cyr _ej_enum "if (_enum_find(ts_base, src, _js_scope, en, 0) == idx) {" => "if (idx > 0) {" -> "N enum-merged"
# mutant: inner_enum_is_a_var src/backend/js/emit.cyr _ej_enum "if (_js_scope == _js_top) {" => "if (idx > 0) {" -> "N enum-blocks"
# mutant: block_unseen src/backend/js/emit.cyr _ej_body_of "    _js_scope = off;\n" => "" -> "N enum-blocks"
# mutant: cases_are_blocks src/backend/js/emit.cyr _enum_find "if (TS_AST_KIND(ts_base, c) == TS_AST_STMT_SWITCH_CASE) {" => "if (c < 0) {" -> "N enum-cases"
# mutant: const_enum_stays src/backend/js/emit.cyr _ej_list_nl "if (off == _js_scope) { hoist = 1; }" => "" -> "N const-enum-inner"
# mutant: directive_comes_second src/backend/js/emit.cyr _is_directive "{ return 1; }" => "{ return 0; }" -> "N const-enum-first"
# mutant: const_enum_written_twice src/backend/js/emit.cyr _ej_enum_here "if (TS_TOK_HAS(ts_base, TS_AST_PAYLOAD(ts_base, idx, 2), TS_TOKF_ERASED) == 1) { return 0; }" => "" -> "F const enum E { A }"
# mutant: variable_before_its_value src/backend/js/emit.cyr _enum_name_is " || _js_enum_const == 1" => "" -> "B const-enum-variable"
# mutant: local_is_the_file_s src/backend/js/emit.cyr _enum_name_is "if (_js_scope != _js_top || _js_enum_const == 1) { return 0; }" => "if (_js_enum_const == 1) { return 0; }" -> "B enum-local"
# mutant: import_is_a_number src/backend/js/emit.cyr _enum_property_is "    if (k == TS_AST_IMPORT) { return 0; }\n" => "" -> "B enum-imported-member"
# mutant: typed_const_is_its_value src/backend/js/emit.cyr _enum_const_is "    if (TS_AST_PAYLOAD(ts_base, b, 1) > 0) { return 3; }\n" => "" -> "B enum-after-typed"
# mutant: const_asked_for_ever src/backend/js/emit.cyr _enum_const_is "    TS_AST_SET_PAYLOAD(ts_base, b, 3, 1);\n" => "" -> "B enum-circular"
# mutant: assertion_hides_a_string src/backend/js/emit.cyr _enum_value_is "if (_enum_value_is(ts_base, src, p0) == 2) { return 0; }" => "" -> "B enum-asserted"
# mutant: comparison_is_a_number src/backend/js/emit.cyr _enum_binary_is "if (prec < 6 || prec == 9 || prec == 10) { return 0; }" => "" -> "B enum-compared"
# mutant: slot_not_kept src/backend/js/emit.cyr _ej_enum_member "if (_enum_keeps(src, nm) == 0) {" => "if (en == 0) {" -> "B enum-proto"
# mutant: function_in_a_value src/backend/js/emit.cyr _TS_JS "if (_enum_refuses(k, p0) == 1) {" => "if (k < 0) {" -> "B enum-function"
# mutant: enum_as_a_body src/backend/js/emit.cyr _ej_sub "if (_enum_of(ts_base, s) > 0) {" => "if (s < 0) {" -> "B enum-no-block"
# mutant: reserved_is_a_variable src/backend/js/emit.cyr _ej_var_name "var no = TS_IS_RESERVED_KW(t);" => "var no = 0;" -> "R variable"
# mutant: reserved_is_shorthand src/backend/js/emit.cyr _TS_JS "        if (TS_IS_RESERVED_KW(_tk_peek(ts_base)) == 1) { return _ej_no_parse(ts_base); }\n" => "" -> "R shorthand"
# mutant: class_is_not_strict src/backend/js/emit.cyr _ej_var_name "    if (_js_class > 0) { no = no | _is_strict_word(t); }\n" => "" -> "B param-prop-strict"
# mutant: script_is_strict src/backend/js/emit.cyr _ej_var_name "if (_js_class > 0) {" => "if (span > 0) {" -> "N strict-divided"
# mutant: rest_anywhere src/backend/js/emit.cyr _ej_list "if (rest == 1 && c != 0 - 1) { return _ej_no_parse(ts_base); }" => "" -> "B rest-first"
# mutant: rest_has_a_value src/backend/js/emit.cyr _TS_JS "if (p3 == 1 && p2 > 0) { return _ej_no_parse(ts_base); }" => "" -> "B rest-with-value"
# mutant: const_needs_nothing src/backend/js/emit.cyr _needs_value "if (kind == TS_TOK_KW_CONST || " => "if (" -> "B const-no-value"
# mutant: pattern_needs_nothing src/backend/js/emit.cyr _needs_value " || nk == TS_AST_PATTERN_OBJECT || " => " || " -> "B pattern-no-value"
# mutant: loop_needs_a_value src/backend/js/emit.cyr _TS_JS "if (in_head != 2 && _needs_value(ts_base, p0, p1) == 1) {" => "if (_needs_value(ts_base, p0, p1) == 1) {" -> "N no-value-needed"
# mutant: two_constructors src/backend/js/emit.cyr _props_of "if (n == 2) { _ej_unsupported(ts_base, \"a second constructor\"); }" => "" -> "B second-constructor"
# mutant: anything_is_assigned src/backend/js/emit.cyr _TS_JS "if (_is_target(ts_base, p1, plain) == 0) { return _ej_no_parse(ts_base); }" => "" -> "B assigned-number"
# mutant: types_hide_the_target src/backend/js/emit.cyr _is_target "TS_AST_KIND(ts_base, _bare(ts_base, e))" => "TS_AST_KIND(ts_base, e)" -> "N targets"
# mutant: with_is_a_name src/frontend/ts/lex.cyr TS_KW_LOOKUP "        if (_ts_memeq(name, \"with\", 4) == 1) { return TS_TOK_KW_WITH; }\n" => "" -> "N attributes-line"
# mutant: assert_past_a_line src/frontend/ts/parse.cyr TS_AT_ATTRIBUTES "return 1 - TS_TOK_HAS(ts_base, i, TS_TOKF_NL);" => "return 1;" -> "N attributes-line"
# mutant: attributes_unwritten src/backend/js/emit.cyr _ej_module "if (_js_bad >= 0 || TS_AT_ATTRIBUTES(ts_base, _tk_next(ts_base)) == 0) { return 0; }" => "if (_js_bad < 0) { return 0; }" -> "N attributes-exported"
# mutant: property_undeclared src/backend/js/emit.cyr _ej_class "_ej_body_of(ts_base, src, members, _js_props, 0);" => "_ej_body(ts_base, src, members);" -> "F class C { constructor(private x: number) {} }"
# mutant: property_not_set src/backend/js/emit.cyr _ej_ctor_body "return _ej_body_of(ts_base, src, list, props, 1);" => "return _ej_body(ts_base, src, list);" -> "F class C { constructor(private x: number) {} }"
# mutant: set_before_super src/backend/js/emit.cyr _ej_ctor_body "if (_js_derived == 0) {" => "if (props > 0) {" -> "N param-props-derived"
# mutant: set_at_no_super src/backend/js/emit.cyr _ej_ctor_body "    if (_js_super < 0) { return _ej_no_super(ts_base); }\n" => "" -> "B super-nowhere"
# mutant: first_super_unseen src/backend/js/emit.cyr _TS_JS "if (_js_super >= 0 && TS_AST_KIND(ts_base, p0) == TS_AST_EXPR_SUPER) { return _ej_no_super(ts_base); }" => "" -> "B super-twice"
# mutant: inner_super_is_outer src/backend/js/emit.cyr _ej_fn "    _js_unset = 0;\n    _js_super = 0 - 1;\n" => "    _js_unset = 0;\n" -> "N param-props-nested"
# mutant: inner_class_takes_over src/backend/js/emit.cyr _ej_class "    _js_props = props;\n" => "" -> "N param-props-nested"
# mutant: inner_class_is_the_base src/backend/js/emit.cyr _ej_class "    _js_derived = derived;\n" => "" -> "A param_props"
# mutant: super_in_brackets_unseen src/backend/js/emit.cyr _super_call_of "var e = _bare(ts_base, TS_AST_PAYLOAD(ts_base, c, 0));" => "var e = TS_AST_PAYLOAD(ts_base, c, 0);" -> "N param-props-super-brackets"
# mutant: every_parameter_a_property src/backend/js/emit.cyr _ej_param_props "if (TS_AST_HAS(ts_base, c, TS_ASTF_PARAMPROP) == 1) {" => "if (c >= 0) {" -> "N param-props-beside"
# mutant: read_before_set src/backend/js/emit.cyr _TS_JS "if (_reads_unset(ts_base, src, p0, p1) == 1) {" => "if (p0 < 0) {" -> "B field-reads-it"
# mutant: arrow_reads_at_once src/backend/js/emit.cyr _TS_JS "        _js_unset = 0;                  # it runs later\n" => "" -> "N param-props-read-later"
# mutant: method_reads_at_once src/backend/js/emit.cyr _ej_fn "    _js_unset = 0;\n    _js_super" => "    _js_super" -> "N param-props-read-later"
# mutant: static_reads_a_field src/backend/js/emit.cyr _TS_JS "if ((span & TS_ASTF_STATIC) == 0) { _js_unset = _js_props; }" => "_js_unset = _js_props;" -> "N param-props-read-later"
# mutant: property_anywhere src/frontend/ts/parse.cyr TS_PARSE_PARAM_PROP "if (ctor == 0) { TS_PARSE_UNSUPPORTED(ts_base, \"a parameter property outside a constructor\"); }" => "" -> "B param-prop-method"
# mutant: default_is_the_constructor_s src/frontend/ts/parse.cyr TS_PARSE_ARROW_PARAMS "    _ts_ctor_params = 0; " => "    " -> "B param-prop-default"
# mutant: overload_property_lost src/frontend/ts/parse.cyr TS_PARSE_CLASS_MEMBER_IN "if (TS_HAS_PARAM_PROP(ts_base, cp) == 1 && _ts_unsup == 0) {" => "if (cp < 0) {" -> "B param-prop-overload"
# mutant: pattern_property src/frontend/ts/parse.cyr TS_PARSE_PARAM_PROP "if (t == TS_TOK_LBRACE || t == TS_TOK_LBRACKET || t == TS_TOK_ELLIPSIS) {" => "if (t < 0) {" -> "B param-prop-pattern"
# mutant: field_named_constructor src/frontend/ts/parse.cyr TS_PARSE_PARAM_PROP "    if (t == TS_TOK_KW_CONSTRUCTOR) { TS_PARSE_UNSUPPORTED(ts_base, \"a parameter property named `constructor`\"); }\n" => "" -> "B param-prop-constructor"
# mutant: any_modifier_declares src/frontend/ts/parse.cyr TS_PARSE_PARAM_PROP "if (m == TS_TOK_KW_STATIC || m == TS_TOK_KW_ASYNC || m == TS_TOK_KW_ABSTRACT || m == TS_TOK_KW_DECLARE) {" => "if (m < 0) {" -> "B param-declare"
# mutant: this_in_a_constructor src/frontend/ts/parse.cyr TS_PARSE_ARROW_PARAMS "            if (p_this == 1 && ctor == 1) { TS_PARSE_UNSUPPORTED(ts_base, \"a `this` parameter in a constructor\"); }\n" => "" -> "B param-this"
# mutant: quotes_hide_the_constructor src/frontend/ts/lex.cyr TS_EMIT_STRING "if (content_len == 11) {" => "if (content_len < 0) {" -> "N constructor-in-quotes"
# mutant: edges_trimmed src/backend/js/emit.cyr _ej_jsx_text "    var from = i;  " => "    var from = 0 - 1;  " -> "F f(<p>{n} left</p>);"
# mutant: end_trimmed src/backend/js/emit.cyr _ej_jsx_text "if (i == end) { to = end; }" => "if (i == end) { }" -> "F f(<p>Hi {n}</p>);"
# mutant: blank_first_line_kept src/backend/js/emit.cyr _ej_jsx_text "if (from >= 0 && to > 0) {" => "if (from >= 0) {" -> "F the text of four lines"
# mutant: lines_joined_bare src/backend/js/emit.cyr _ej_jsx_text " else { _ej(32); }" => "" -> "F the text of four lines"
# mutant: line_end_is_a_blank src/backend/js/emit.cyr _jsx_blank "{ return 0 - 1; }" => "{ return 1; }" -> "J blank-lines"
# mutant: only_ascii_blanks src/backend/js/emit.cyr _jsx_blank "if (w == 0xC285 || w == 0xC2A0) { return 2; }" => "" -> "J wide-blanks"
# mutant: separator_is_a_blank src/backend/js/emit.cyr _jsx_blank "if (w == 0xE280A8 || w == 0xE280A9) { return 0 - 3; }" => "" -> "J wide-breaks"
# mutant: references_kept src/backend/js/emit.cyr _ej_jsx_chars "if (c == 38) {" => "if (c < 0) {" -> "F f(<p>a &amp; b &copy; &#65;</p>);"
# mutant: name_left_out src/backend/js/emit.cyr _jsx_names " Pi Rho 931" => " Rho 931" -> "J names"
# mutant: unknown_name_kept src/backend/js/emit.cyr _ej_char_ref "{ _ej_no_char(ts_base, src, i, p + 1 - i); }" => "{ return 0; }" -> "B reference-name"
# mutant: reference_past_the_last src/backend/js/emit.cyr _jsx_number "if (n > 1114111) { return 0 - 1; }" => "" -> "B reference-number"
# mutant: reference_on_the_last_line src/backend/js/emit.cyr _ej_no_char "{ line = line - 1; }" => "{ }" -> "B reference-line"
# mutant: half_a_pair_raw src/backend/js/emit.cyr _ej_char "if (ch >= 0xD800 && ch <= 0xDFFF) { esc = 1; }" => "" -> "J numbers"
# mutant: attribute_verbatim src/backend/js/emit.cyr _ej_jsx_props "{ _ej_jsx_string(ts_base, src, vval); }" => "{ _ej_string(ts_base, src, vval); }" -> "J attribute-quotes"
# mutant: backslash_escapes src/frontend/ts/lex.cyr TS_LEX_JSX_TAG "if (load8(src + p) == 10) { TS_INCLINE(ts_base); }" => "if (load8(src + p) == 10) { TS_INCLINE(ts_base); }\n if (load8(src + p) == 92) { p = p + 1; }" -> "J attribute-backslash"
# mutant: attribute_lines_uncounted src/frontend/ts/lex.cyr TS_LEX_JSX_TAG "if (load8(src + p) == 10) { TS_INCLINE(ts_base); }" => "" -> "B attribute-lines"
# mutant: member_tag_is_a_string src/backend/js/emit.cyr _ej_jsx_tag "    if (head == ln) {" => "    if (ln > 0) {" -> "J tag-member"
# mutant: this_tag_is_a_string src/backend/js/emit.cyr _ej_jsx_tag " && word != TS_TOK_KW_THIS) { marks = 1; }" => ") { marks = 1; }" -> "J tag-this"
# mutant: unusual_tag_is_a_string src/backend/js/emit.cyr _ej_jsx_tag "if (c >= 97 && c <= 122" => "if (c != 65 && c <= 122" -> "J tag-values"
# mutant: dashed_tag_is_a_value src/backend/js/emit.cyr _ej_jsx_tag " || _span_to(src, span, 45) < ln" => "" -> "J tag-strings"
# mutant: tag_of_three_names src/backend/js/emit.cyr _ej_jsx_tag "{ return _ej_no_parse(ts_base); } }" => "{ } }" -> "B tag-two-colons"
# mutant: tag_reserved src/backend/js/emit.cyr _ej_jsx_tag "{ no = no | TS_IS_RESERVED_KW(word); }" => "{ }" -> "B tag-reserved"
# mutant: tag_not_strict src/backend/js/emit.cyr _ej_jsx_tag "{ no = no | _is_strict_word(word); }" => "{ }" -> "B tag-strict"
# mutant: tag_reads_before_set src/backend/js/emit.cyr _ej_jsx_tag "if (_is_unset(ts_base, src, key) == 1) {" => "if (key == 0) {" -> "B tag-reads-it"
# mutant: tag_this_in_an_enum src/backend/js/emit.cyr _ej_jsx_tag "if (_js_enum != 0) {" => "if (st < 0) {" -> "B tag-enum-this"
# mutant: tag_member_bare src/backend/js/emit.cyr _ej_jsx_tag "{ _ej_span(src, _js_enum); _ej(46); }" => "{ }" -> "J tag-enum"
# mutant: braces_are_the_value src/frontend/ts/parse.cyr TS_PARSE_JSX_ATTRS " && TS_PARSE_TOK_VAL(ts_base) != 0" => "" -> "J attribute-spread"
# mutant: equals_stands_tight src/frontend/ts/lex.cyr TS_LEX_JSX_TAG "p = TS_LEX_JSX_SKIP_WS(ts_base, src, src_len, an_e);" => "p = an_e;" -> "J attribute-spaced"
# mutant: no_element_as_a_value src/frontend/ts/lex.cyr TS_LEX_JSX_TAG "if (av == 60) {" => "if (av < 0) {" -> "J attribute-element"
# mutant: child_spread_refused src/frontend/ts/parse.cyr TS_PARSE_JSX_CHILD "TS_PARSE_MATCH(ts_base, TS_TOK_ELLIPSIS)" => "0" -> "J child-spread"
# mutant: brace_in_a_string src/frontend/ts/lex.cyr TS_JSX_CODE "elif (c == 34 || c == 39) {" => "elif (c < 0) {" -> "J braces-in-strings"
# mutant: brace_in_a_template src/frontend/ts/lex.cyr TS_JSX_CODE "elif (c == 96) {" => "elif (c < 0) {" -> "J braces-in-templates"
# mutant: brace_in_a_comment src/frontend/ts/lex.cyr TS_JSX_CODE "if (c == 47) { p = TS_JSX_COMMENT(src, src_len, p); }" => "" -> "J braces-in-comments"
# mutant: slash_in_a_class src/frontend/ts/lex.cyr TS_JSX_REGEX "if (c == 47 && class == 0) {" => "if (c == 47) {" -> "J braces-in-regex"
# mutant: every_slash_a_regex src/frontend/ts/lex.cyr TS_JSX_CODE "elif (c == 47 && was == 0) {" => "elif (c == 47) {" -> "J division"
# mutant: member_is_a_keyword src/frontend/ts/lex.cyr TS_JSX_WORD_ENDS_VALUE "if (load8(src + p - 1) == 46) { return 1; }" => "" -> "J regex-or-division"
# mutant: tag_in_code_unseen src/frontend/ts/lex.cyr TS_JSX_CODE "elif (c == 60 && was == 0" => "elif (c < 0" -> "J braces-in-text"
# mutant: parameters_are_a_tag src/frontend/ts/lex.cyr TS_JSX_IS_GENERIC "== 44) { return 1; }" => "== 44) { }" -> "J generics-in-braces"
# mutant: constraint_is_an_attribute src/frontend/ts/lex.cyr TS_JSX_IS_GENERIC "    if (c == 61 || c == 62 || c == 47) { return 0; }                 # an attribute of that name\n    return 1;" => "    return 0;" -> "J constraint-in-braces"
# mutant: attribute_is_a_constraint src/frontend/ts/lex.cyr TS_JSX_IS_GENERIC "    if (c == 61 || c == 62 || c == 47) { return 0; }  " => "      " -> "J attribute-extends"
# mutant: braces_never_counted src/frontend/ts/lex.cyr TS_JSX_BRACES "    var depth = 1;" => "    return 0 - 1;\n    var depth = 1;" -> "J type-in-braces"
# mutant: attribute_string_unseen src/frontend/ts/lex.cyr TS_JSX_END "elif (t == 34 || t == 39) { p = TS_JSX_STRING(src, src_len, p, 1); }" => "elif (t == 34 || t == 39) { p = p + 1; }" -> "J braces-in-attributes"
# mutant: any_tag_ends_it src/frontend/ts/lex.cyr TS_JSX_END "{ len = 0; }" => "{ len = 0; }\n len = 0;" -> "J generic-before-markup"
# mutant: constraint_is_a_tag src/frontend/ts/lex.cyr TS_LEX_JSX "    if (TS_JSX_IS_GENERIC(src, src_len, start) == 1) { return start; }\n" => "" -> "J constrained-before-markup"
# mutant: last_tag_unseen src/frontend/ts/lex.cyr TS_JSX_FIND_LAST "if (load8(src + p) == 62 && load8(src + p - 1) == 47) { return p; }" => "" -> "J tag-member-word"
# mutant: assertion_lets_go src/backend/js/emit.cyr _was_held "if (prec < TS_BINARY_PREC(op) || op == TS_TOK_STAR_STAR) { groups = 1; }" => "" -> "N as-holds"
# mutant: assertion_always_holds src/backend/js/emit.cyr _was_held "if (prec < TS_BINARY_PREC(op) || op == TS_TOK_STAR_STAR) {" => "if (prec > 0) {" -> "N as-holds-nothing"
# mutant: prefix_before_a_power src/backend/js/emit.cyr _was_held "{ groups = groups | _is_prefixed(ts_base, held); }" => "{ }" -> "B prefix-power"
# mutant: arrow_is_called src/frontend/ts/parse.cyr TS_PARSE_CALL_MEMBER "    if (TS_IS_NO_OPERAND(ts_base, expr) == 1) { return expr; }\n" => "" -> "N arrow-line"
# mutant: arrow_counts src/frontend/ts/parse.cyr TS_PARSE_POSTFIX "    if (TS_IS_NO_OPERAND(ts_base, expr) == 1) { return expr; }\n" => "" -> "B arrow-counted"
# mutant: arrow_operates src/frontend/ts/parse.cyr TS_PARSE_BINARY "    if (TS_IS_NO_OPERAND(ts_base, lhs) == 1) { return lhs; }\n" => "" -> "N arrow-line-sign"
# mutant: arrow_decides src/frontend/ts/parse.cyr TS_PARSE_TERNARY "    if (TS_IS_NO_OPERAND(ts_base, cond) == 1) { return cond; }\n" => "" -> "B arrow-chosen"
# mutant: yield_operates src/frontend/ts/parse.cyr TS_IS_NO_OPERAND "{ return _ts_gen; }" => "{ }" -> "N yield-line"
# mutant: arrow_on_the_right src/frontend/ts/parse.cyr TS_PARSE_BINARY "TS_PARSE_OPERAND(ts_base, TS_PARSE_BINARY(ts_base, next_min), at)" => "TS_PARSE_BINARY(ts_base, next_min)" -> "B arrow-operand"
# mutant: arrow_prefixed src/frontend/ts/parse.cyr TS_PARSE_UNARY "TS_PARSE_OPERAND(ts_base, TS_PARSE_UNARY(ts_base), at)" => "TS_PARSE_UNARY(ts_base)" -> "B arrow-prefixed"
# mutant: arrow_constructed src/frontend/ts/parse.cyr TS_PARSE_NEW "TS_PARSE_OPERAND(ts_base, TS_PARSE_NEW(ts_base), ctor_at)" => "TS_PARSE_NEW(ts_base)" -> "B arrow-constructed"
# mutant: arrow_extended src/frontend/ts/parse.cyr TS_PARSE_DECL_CLASS "TS_PARSE_OPERAND(ts_base, TS_PARSE_CALL_MEMBER(ts_base), base_at)" => "TS_PARSE_CALL_MEMBER(ts_base)" -> "B arrow-extended"
# mutant: for_head_needs_nothing src/backend/js/emit.cyr _TS_JS "if (in_head != 2 && _needs_value(" => "if (in_head == 0 && _needs_value(" -> "B for-no-value"
# mutant: loop_variable_valued src/backend/js/emit.cyr _TS_JS "if (in_head == 2 && TS_AST_PAYLOAD(ts_base, TS_AST_CHILDREN_GET(ts_base, p1), 2) > 0) {" => "if (in_head > 2) {" -> "B for-of-value"
# mutant: let_is_bound src/backend/js/emit.cyr _names_it "{ return _span_is(src, nm, \"let\", 3); }" => "{ return 0; }" -> "B let-let"
# mutant: var_let_refused src/backend/js/emit.cyr _TS_JS "if (p0 != TS_TOK_KW_VAR && _list_binds(" => "if (_list_binds(" -> "N placed"
# mutant: class_takes_let src/backend/js/emit.cyr _is_strict_word "t == TS_TOK_KW_LET || " => "" -> "B class-let"
# mutant: field_is_the_constructor src/backend/js/emit.cyr _is_misplaced "    _ej_unsupported(ts_base, \"a field or an accessor named `constructor`\");\n    return 1;" => "    return 0;" -> "B field-constructor"
# mutant: static_constructor_refused src/backend/js/emit.cyr _is_misplaced "    if (k == TS_AST_DECL_METHOD && stat == 1) { return 0; }\n" => "" -> "N placed"
# mutant: static_prototype_written src/backend/js/emit.cyr _is_misplaced "if (stat == 1 && _key_is(src, key, \"prototype\", 9) == 1) {" => "if (k == 0) {" -> "B static-prototype"
# mutant: any_prototype_refused src/backend/js/emit.cyr _is_misplaced "if (stat == 1 && _key_is(" => "if (_key_is(" -> "N placed"
# mutant: import_in_a_block src/backend/js/emit.cyr _ej_list_nl "if (_is_misplaced(ts_base, src, c) == 0) {" => "if (c >= 0) {" -> "B import-in-block"
# mutant: import_in_an_if src/backend/js/emit.cyr _ej_sub "    if (_is_misplaced(ts_base, src, s) == 1) { return 0; }\n" => "" -> "B import-in-if"
# mutant: lexical_in_an_if src/backend/js/emit.cyr _ej_sub "!= TS_TOK_KW_VAR) { alone = 1; }" => "!= TS_TOK_KW_VAR) { }" -> "B lexical-in-if"
# mutant: class_in_an_if src/backend/js/emit.cyr _ej_sub "if (k == TS_AST_DECL_CLASS) { alone = 1; }" => "" -> "B class-in-if"
# mutant: generator_in_an_if src/backend/js/emit.cyr _ej_sub "TS_ASTF_GEN)) != 0) { alone = 1; }" => "TS_ASTF_GEN)) != 0) { }" -> "B generator-in-if"
# mutant: label_hides_a_function src/backend/js/emit.cyr _ej_loop_body "while (TS_AST_KIND(ts_base, b) == TS_AST_STMT_LABELED) {" => "while (b < 0) {" -> "B function-in-loop"
# mutant: strict_word_is_read src/backend/js/emit.cyr _ej_ref "    if (_js_class > 0 && _is_strict_word(_tk_peek(ts_base)) == 1) { return _ej_no_parse(ts_base); }\n" => "" -> "B class-reads-strict"
# mutant: second_error_wins src/backend/js/emit.cyr _ej_unsupported " && _js_bad < 0" => "" -> "B module"
# mutant: specifiers_run_on src/frontend/ts/parse.cyr TS_PARSE_SPEC_END "return TS_PARSE_EXPECT(ts_base, TS_TOK_COMMA);" => "TS_PARSE_MATCH(ts_base, TS_TOK_COMMA);\n    return 0;" -> "B import-no-comma"
# mutant: default_runs_on src/frontend/ts/parse.cyr TS_PARSE_IMPORT "if (more == 0 && after != TS_TOK_KW_FROM) {" => "if (more < 0) {" -> "B import-default-no-comma"
# mutant: default_comma_alone src/frontend/ts/parse.cyr TS_PARSE_IMPORT "if (more == 1 && after != TS_TOK_STAR && after != TS_TOK_LBRACE) {" => "if (more < 0) {" -> "B import-default-comma"
# mutant: reserved_told_later src/frontend/ts/parse.cyr TS_PARSE_EXPORT "            store64(ts_base + TS_PARSE_STATE_OFF + TS_PS_TOK_IDX, _ts_spec_reserved);\n" => "" -> "B export-reserved"
# mutant: only_a_tight_bracket src/frontend/ts/lex.cyr TS_JSX_END "TS_JSX_BLANKS(src, src_len, p), 0) != 40)" => "p, 0) != 40)" -> "J generic-spaced"
# mutant: variance_in_refused src/frontend/ts/parse.cyr TS_PARSE_TYPE_PARAMS "                TS_PARSE_MATCH(ts_base, TS_TOK_KW_IN);\n" => "" -> "T variance"
# mutant: variance_out_refused src/frontend/ts/parse.cyr TS_PARSE_TYPE_PARAMS "if (TS_IS_BINDING_NAME_TOK(TS_PARSE_PEEK_AHEAD(ts_base, 1)) == 1) {" => "if (n < 0) {" -> "N variance-class"
# mutant: any_word_varies src/frontend/ts/parse.cyr TS_PARSE_TYPE_PARAMS "if (TS_TOK_HAS(ts_base, TS_PARSE_IDX(ts_base), TS_TOKF_OUT) == 1) {" => "if (n >= 0) {" -> "B type-parameter-run-on"
# mutant: unique_ends_with_its_line src/frontend/ts/parse.cyr TS_PARSE_TYPE_PRIMARY "        if (TS_TOK_HAS(ts_base, TS_PARSE_IDX(ts_base) + 1, TS_TOKF_SYMBOL) == 1) { goes_on = 1; }\n" => "" -> "N as-of-unique"
# mutant: unique_takes_any_name src/frontend/ts/parse.cyr TS_PARSE_TYPE_PRIMARY "var goes_on = 1 - TS_PARSE_NL(ts_base, 1);" => "var goes_on = 1;" -> "N as-of-unique"
# mutant: yield_is_never_a_name src/frontend/ts/parse.cyr TS_IS_NO_OPERAND "{ return _ts_gen; }" => "{ return 1; }" -> "N yield-the-name"
# mutant: function_keeps_the_generator src/frontend/ts/parse.cyr TS_PARSE_DECL_FUNCTION "_ts_gen = fn_gen;" => "_ts_gen = fn_gen | gen;" -> "N yield-the-name"
# mutant: object_method_generates src/frontend/ts/parse.cyr TS_PARSE_OBJECT_LITERAL "{ _ts_gen = 1; }" => "{ }" -> "N yield-by-kind"
# mutant: object_method_keeps_the_generator src/frontend/ts/parse.cyr TS_PARSE_OBJECT_LITERAL "_ts_gen = 0;" => "" -> "N yield-the-name"
# mutant: class_method_generates src/frontend/ts/parse.cyr TS_PARSE_CLASS_MEMBER_IN "{ _ts_gen = 1; }" => "{ }" -> "N yield-by-kind"
# mutant: arrow_keeps_the_generator src/frontend/ts/parse.cyr TS_PARSE_ARROW_BODY "    _ts_gen = 0;\n" => "" -> "N yield-the-name"
# mutant: arrow_ends_the_generator src/frontend/ts/parse.cyr TS_PARSE_ARROW_BODY "    _ts_gen = gen;\n" => "" -> "B yield-operand-inner"
set -u
CC=${CYCC:-}
case $CC in ''|/*) ;; *) CC=$PWD/$CC ;; esac
R=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$R" || exit 1
G=emit_js_rows
CC=${CC:-"$R/build/cycc"}
[ -x "$CC" ] || { echo "FAIL $G: no compiler at $CC"; exit 1; }
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT INT TERM
fail=0; pass=0
ok()  { pass=$((pass + 1)); }
bad() { echo "  FAIL: $1"; fail=$((fail + 1)); }

# ── A — the fixtures, byte for byte ─────────────────────────────────────────────────────────
n=0
for f in tests/fixtures/ts_emit/*.ts tests/fixtures/ts_emit/*.tsx; do
    b=$(basename "$f"); b=${b%.*}
    [ -f "tests/fixtures/ts_emit/$b.js" ] || { bad "A $b: no expected .js beside it"; continue; }
    n=$((n + 1))
    rc=0; "$CC" --emit-js "$f" > "$T/a.js" 2> "$T/a.err" || rc=$?
    if [ "$rc" = 0 ] && [ ! -s "$T/a.err" ] && cmp -s "tests/fixtures/ts_emit/$b.js" "$T/a.js"; then ok
    else bad "A $b: rc $rc, $(head -1 "$T/a.err")"; diff "tests/fixtures/ts_emit/$b.js" "$T/a.js" | head -6 | sed 's/^/      /'; fi
done
[ "$n" -ge 8 ] || bad "A: $n fixtures (floor 8)"

# ── B — refused: `label | source | the line on stderr between "error: --emit-js: " and "; nothing written"` ──
_named() {   # _named LABEL 'source' 'line N: ...'
    printf '%b\n' "$2" > "$T/b.ts"
    rc=0; "$CC" --emit-js "$T/b.ts" > "$T/b.js" 2> "$T/b.err" || rc=$?
    want="error: --emit-js: $3; nothing written"
    if [ "$rc" = 1 ] && [ ! -s "$T/b.js" ] && [ "$(cat "$T/b.err")" = "$want" ]; then ok
    else bad "$1: rc $rc, $(wc -c < "$T/b.js") bytes out, stderr '$(head -1 "$T/b.err")' (want rc 1, none, '$want')"; fi
}
nb=0
while IFS='|' read -r l s w; do
    [ -n "$l" ] || continue
    nb=$((nb + 1))
    _named "B $l" "$s" "$w"
done <<'ROWS'
decorator|let a;\n@dec class C {}|line 2: a decorator is not supported
member-decorator|class C {\n  @dec m() {}\n}|line 2: a decorator is not supported
parameter-decorator|class C { m(@dec x) {} }|line 1: a decorator is not supported
namespace|\nnamespace N { export const a = 1; }|line 2: a namespace that holds values is not supported
nested-namespace|namespace A.B { export function f() {} }|line 1: a namespace that holds values is not supported
inner-namespace|namespace A { namespace B { let x; } }|line 1: a namespace that holds values is not supported
ambient-in-namespace|namespace N { export declare const a: 1; }|line 1: a namespace that holds values is not supported
module|module N { export const a = 1; }|line 1: expected ';' before 'N'
enum-after-string|enum E { A = "a", B }|line 1: an enum member with no value after a string or a computed one is not supported
enum-after-computed|enum E {\n  A = f(),\n  B\n}|line 3: an enum member with no value after a string or a computed one is not supported
enum-after-typed|const a: number = 1;\nenum E { A = a, B }|line 2: an enum member with no value after a string or a computed one is not supported
enum-imported|import { a } from "m";\nenum E { A = a }|line 2: an enum member whose value is not known to be a number or a string is not supported
enum-imported-member|import * as a from "m";\nenum E { A = a.b.c }|line 2: an enum member whose value is not known to be a number or a string is not supported
enum-local|const a = 1;\nfunction f(a) { enum E { A = a } }|line 2: an enum member whose value is not known to be a number or a string is not supported
enum-later|enum E { A = B, B = 1 }|line 1: an enum member whose value is not known to be a number or a string is not supported
enum-circular|const a = b, b = a;\nenum E { A = a }|line 2: an enum member whose value is not known to be a number or a string is not supported
enum-compared|enum E { A = 1 < 2 }|line 1: an enum member whose value is not known to be a number or a string is not supported
enum-bigint|enum E { A = 1n }|line 1: an enum member whose value is not known to be a number or a string is not supported
enum-asserted|enum E { A = "a" as any }|line 1: an enum member whose value is not known to be a number or a string is not supported
enum-function|enum E { A = 1, B = f((A) => A) }|line 1: a function, `this`, `await` or `yield` in an enum member's value is not supported
enum-this|enum E { A = f(this) }|line 1: a function, `this`, `await` or `yield` in an enum member's value is not supported
enum-await|enum E { A = 1 + await f() }|line 1: a function, `this`, `await` or `yield` in an enum member's value is not supported
enum-proto|enum E { __proto__, B }|line 1: an enum member named `__proto__`, `NaN` or `Infinity` is not supported
enum-infinity|enum E { "Infinity" = 1, B = 1 / 0 }|line 1: an enum member named `__proto__`, `NaN` or `Infinity` is not supported
enum-no-block|if (a) enum E { A }|line 1: an enum that stands in no block is not supported
enum-labelled|l: export enum E { A }|line 1: an enum that stands in no block is not supported
enum-no-comma|enum E { A = 1 B }|line 1: cannot parse 'B' here
enum-name-in-brackets|enum E { [A] = 1 }|line 1: cannot parse 'A' here
const-enum-variable|const a = 1;\nconst enum E { A = a }|line 2: a `const enum` member whose value is not a constant here is not supported
const-enum-computed|const enum E { A = f() }|line 1: a `const enum` member whose value is not a constant here is not supported
const-enum-case|switch (a) {\n  case 1: const enum E { A }\n}|line 2: a `const enum` in a `case` is not supported
declare-const-enum|declare const enum E { A }|line 1: a `declare const enum` is not supported
param-prop-method|class C {\n  m(private x) {}\n}|line 2: a parameter property outside a constructor is not supported
param-prop-static|class C { static constructor(private x) {} }|line 1: a parameter property outside a constructor is not supported
param-prop-object|o = { constructor(private x) {} };|line 1: a parameter property outside a constructor is not supported
param-prop-function|function f(a, readonly x) {}|line 1: a parameter property outside a constructor is not supported
param-prop-arrow|f = (public x) => 1;|line 1: a parameter property outside a constructor is not supported
param-prop-default|class C {\n  constructor(private f =\n    (private x) => 1) {}\n}|line 3: a parameter property outside a constructor is not supported
param-prop-overload|class C {\n  constructor(private x);\n  constructor(x) {}\n}|line 2: a parameter property of a constructor with no body is not supported
param-prop-pattern|class C { constructor(private { a }) {} }|line 1: a parameter property that is a pattern or a rest parameter is not supported
param-prop-list|class C { constructor(private [a]) {} }|line 1: a parameter property that is a pattern or a rest parameter is not supported
param-prop-rest|class C { constructor(private ...a) {} }|line 1: a parameter property that is a pattern or a rest parameter is not supported
param-prop-constructor|class C { constructor(public constructor) {} }|line 1: a parameter property named `constructor` is not supported
param-static|class C { constructor(static x) {} }|line 1: `static`, `async`, `abstract` or `declare` on a parameter is not supported
param-declare|class C { constructor(private declare x) {} }|line 1: `static`, `async`, `abstract` or `declare` on a parameter is not supported
param-this|class C { constructor(this: C, a) {} }|line 1: a `this` parameter in a constructor is not supported
super-nowhere|class D extends B { constructor(private x) { f(); } }|line 1: a parameter property where `super(...)` is not a statement of the constructor's own is not supported
super-in-if|class D extends B { constructor(private x) { if (x) { super(1); } else { super(2); } } }|line 1: a parameter property where `super(...)` is not a statement of the constructor's own is not supported
super-in-try|class D extends B { constructor(private x) { try { super(x); } finally { } } }|line 1: a parameter property where `super(...)` is not a statement of the constructor's own is not supported
super-in-a-value|class D extends B { constructor(private x) { const a = super(x); } }|line 1: a parameter property where `super(...)` is not a statement of the constructor's own is not supported
super-twice|class D extends B {\n  constructor(private x) {\n    if (x) { super(1); return; }\n    super(2);\n  }\n}|line 3: a parameter property where `super(...)` is not a statement of the constructor's own is not supported
field-reads-it|class C {\n  a = 1;\n  b = f(this.x);\n  constructor(private x) {}\n}|line 3: a field's value that reads a parameter property of its class is not supported
field-reads-by-name|class C { a = this!["x"]; constructor(private x) {} }|line 1: a field's value that reads a parameter property of its class is not supported
field-reads-maybe|class C { a = [(this as any)?.x]; constructor(private x) {} }|line 1: a field's value that reads a parameter property of its class is not supported
attribute-number|import a from "m"\n  with { type: 1 };|line 2: cannot parse '1' here
with-statement|with (a) b;|line 1: cannot parse 'with' here
param-prop-strict|class C { constructor(private static) {} }|line 1: cannot parse 'static' here
param-strict|class C {\n  m() { return (private) => 1; }\n}|line 2: cannot parse 'private' here
rest-first|function f(...a, b) {}|line 1: cannot parse ',' here
rest-first-in-list|let [...a, b] = o;|line 1: cannot parse ',' here
rest-with-value|f = (...a = 1) => 2;|line 1: cannot parse '=' here
const-no-value|let a;\nconst b = 1, c;|line 2: a `const` or a pattern with no value is not supported
pattern-no-value|let a, { b };|line 1: a `const` or a pattern with no value is not supported
second-constructor|class C { constructor() {} constructor(a) {} }|line 1: a second constructor is not supported
assigned-number|a = 5 = b;|line 1: cannot parse '=' here
assigned-call|f() += 1;|line 1: cannot parse '+=' here
assigned-pattern|[a, b] += c;|line 1: cannot parse '+=' here
assigned-maybe|a?.b = 1;|line 1: cannot parse '=' here
counted-call|f()++;|line 1: cannot parse '++' here
counted-first|--5;|line 1: cannot parse '5' here
private-method|class C {\n  static async #m() {}\n}|line 2: a private name is not supported
private-member|class C { m() { return this.#p; } }|line 1: a private name is not supported
private-in|class C { static m(o) { return #p in o; } }|line 1: a private name is not supported
accessor|class C { accessor x = 1; }|line 1: expected ';' before 'x'
type-on-the-line|f() type T = 1;|line 1: expected ';' before 'type'
two-statements|f() g()|line 1: expected ';' before 'g'
using|{\n  using a = f();\n}|line 2: expected ';' before 'a'
tagged|const x = tag`a`;|line 1: a tagged template is not supported
tagged-line|const q = sql\n`x`;|line 2: a tagged template is not supported
tagged-types|styled.div<Props>`x`;|line 1: a tagged template is not supported
divided-type-args|a = f<T>/b/c;|line 1: a division after type arguments is not supported
tagged-argument|f(tag`a${1}b`);|line 1: a tagged template is not supported
rest-of-line|for await (const x in y) { }|line 1: no JavaScript for 'await' here
type-then-value|let a: Foo bar;|line 1: expected ';' before 'bar'
type-then-call|type T = A f(1);|line 1: expected ';' before 'f'
type-then-a-call|let a: 1 f(1);|line 1: expected ';' before 'f'
type-then-type|declare const s: Foo bar;|line 1: expected ';' before 'bar'
shorthand-default|({ a = 1 } = o);|line 1: cannot parse '=' here
jsx-close|a = <b>x</b>;\nc = <b><i/>x</c>;|line 2: no JavaScript for 'c' here
cut-short|f(|line 2: cannot parse the end of the file here
no-operand|let a = ;|line 1: cannot parse ';' here
async-line|o = { async\nm() {} };|line 2: cannot parse 'm' here
tag-dashed|a = <a-b.c/>;|line 1: cannot parse 'a-b.c' here
tag-dashed-member|a = <a.b-c/>;|line 1: cannot parse 'a.b-c' here
tag-both|a = <a:b.c/>;|line 1: cannot parse 'a:b.c' here
tag-two-colons|a = <a:b:c/>;|line 1: cannot parse 'a:b:c' here
tag-reserved|a = <class.x/>;|line 1: cannot parse 'class.x' here
tag-strict|class C { m() { return <static.x/>; } }|line 1: cannot parse 'static.x' here
tag-reads-it|class C {\n  a = <this.x.y/>;\n  constructor(private x) {}\n}|line 2: a field's value that reads a parameter property of its class is not supported
tag-enum-this|enum E { A = f(<this/>) }|line 1: a function, `this`, `await` or `yield` in an enum member's value is not supported
attribute-braces|a = <i b {c}/>;|line 1: no JavaScript for 'c' here
reference-name|a = <p>AT&T; b</p>;|line 1: the character reference `&T;` is not supported
reference-line|a = <p>\n  a\n  &foo; b\n  c\n</p>;|line 3: the character reference `&foo;` is not supported
reference-attribute|a = <p t="\n&Amp;\n"/>;|line 2: the character reference `&Amp;` is not supported
reference-number|a = <p>&#1114112;</p>;|line 1: the character reference `&#1114112;` is not supported
reference-digits|a = <p>&#6a;</p>;|line 1: the character reference `&#6a;` is not supported
attribute-lines|a = <p t="x\n\n"/>;\nf() g();|line 4: expected ';' before 'g'
glued-name|a = 1abc;|line 1: ts lex error, code 20
glued-suffix|a = 1.5n;|line 1: ts lex error, code 20
glued-member|a = 1.toFixed();|line 1: ts lex error, code 20
unclosed-string|a = 1;\nb = "x|line 2: ts lex error, code 4
prefix-power|a = 1;\na = -b ** 2;|line 2: cannot parse '**' here
arrow-called|const f = () => {} (x);|line 1: expected ';' before '('
arrow-asserted|const f = () => {} as any;|line 1: expected ';' before 'as'
arrow-counted|f = () => {} ++a;|line 1: expected ';' before '++'
arrow-chosen|f = () => {} ? 1 : 2;|line 1: cannot parse '?' here
arrow-joined|f(() => {}\n(x));|line 2: cannot parse '(' here
arrow-operand|a\n  \0174\0174 () => {};|line 2: cannot parse '(' here
arrow-prefixed|!x => x;|line 1: cannot parse 'x' here
arrow-constructed|new () => {};|line 1: cannot parse '(' here
arrow-extended|class A extends x => x {}|line 1: cannot parse 'x' here
yield-operand|function* g() {\n  a + yield b;\n}|line 2: cannot parse 'yield' here
for-no-value|for (const a; ;) {}|line 1: a `const` or a pattern with no value is not supported
for-pattern-no-value|a;\nfor (let { a }; ;) {}|line 2: a `const` or a pattern with no value is not supported
for-of-value|for (var x = 1 of a) ;|line 1: a `for..of` or a `for..in` whose variable has a value is not supported
for-in-value|for (let { x } = 1 in a) ;|line 1: a `for..of` or a `for..in` whose variable has a value is not supported
field-constructor|class C {\n  a;\n  constructor;\n}|line 3: a field or an accessor named `constructor` is not supported
field-constructor-quoted|class C { static 'constructor' = 1 }|line 1: a field or an accessor named `constructor` is not supported
getter-constructor|class C { get constructor() { return 1 } }|line 1: a field or an accessor named `constructor` is not supported
static-prototype|class C {\n  static get prototype() { return 1 }\n}|line 2: a static member named `prototype` is not supported
let-let|let let = 1;|line 1: a `let` or a `const` named `let` is not supported
let-in-pattern|let a, { b: [let] } = c;|line 1: a `let` or a `const` named `let` is not supported
let-in-loop|for (const let of a) ;|line 1: a `let` or a `const` named `let` is not supported
class-let|class C {\n  m(let) {}\n}|line 2: cannot parse 'let' here
lexical-in-if|if (a)\n  let b = 1;|line 2: a declaration that stands in no block is not supported
lexical-labelled|a: const b = 1;|line 1: a declaration that stands in no block is not supported
class-in-if|if (a) b;\nelse class B {}|line 2: a declaration that stands in no block is not supported
generator-in-if|if (a) function* f() {}|line 1: a declaration that stands in no block is not supported
function-in-loop|while (a) l: function f() {}|line 1: a declaration that stands in no block is not supported
import-in-if|if (a) import "m";|line 1: an `import` or an `export` inside a block or another statement is not supported
import-in-block|{\n  import a from "m";\n}|line 2: an `import` or an `export` inside a block or another statement is not supported
export-in-function|function f() { export const a = 1; }|line 1: an `import` or an `export` inside a block or another statement is not supported
export-in-case|switch (a) {\n  default: export { a };\n}|line 2: an `import` or an `export` inside a block or another statement is not supported
class-reads-strict|class C {\n  a = [{ private }];\n}|line 2: cannot parse 'private' here
import-no-comma|import { a, b c } from "m";|line 1: cannot parse 'c' here
import-type-no-comma|import {\n  type A\n  b } from "m";|line 3: cannot parse 'b' here
export-no-comma|export { a, b c } from "m";|line 1: cannot parse 'c' here
import-default-no-comma|import d { type A } from "m";|line 1: cannot parse '{' here
import-default-comma|import d, from "m";|line 1: cannot parse 'from' here
import-reserved|import { a, delete } from "m";|line 1: cannot parse 'delete' here
export-reserved|export { a, delete };\nf();|line 1: cannot parse 'delete' here
type-parameter-run-on|type A<foo T> = T;|line 1: cannot parse 'T' here
variance-order|type A<out in T> = T;|line 1: cannot parse 'in' here
yield-operand-inner|function* g() {\n  f = () => 1;\n  !yield b;\n}|line 3: cannot parse 'yield' here
ROWS
[ "$nb" -ge 154 ] || bad "B: $nb rows (floor 154)"

# ── C, D — a list of words in one place ─────────────────────────────────────────────────────
sed -n '/^fn TS_KW_LOOKUP(/,/^}/p' src/frontend/ts/lex.cyr | grep -o '_ts_memeq(name, "[a-z]*"' | cut -d'"' -f2 > "$T/words"
nw=$(wc -l < "$T/words" | tr -d ' ')
[ "$nw" -ge 64 ] || bad "C: $nw keywords read from TS_KW_LOOKUP (floor 64)"
printf '%s\n' abstract as asserts async constructor declare from get infer keyof namespace of override readonly satisfies \
    set type > "$T/ctx"
nc=$(wc -l < "$T/ctx" | tr -d ' ')
_place() {   # _place AXIS LIST LABEL 'source with @' 'expected with @' — an empty expected text: no output at all
    while IFS= read -r w; do printf '%b\n' "$4" | sed "s/@/$w/g"; done < "$T/$2" > "$T/c.ts"
    if [ -z "$5" ]; then : > "$T/c.want"
    else while IFS= read -r w; do printf '%b\n' "$5" | sed "s/@/$w/g"; done < "$T/$2" > "$T/c.want"; fi
    rc=0; "$CC" --emit-js "$T/c.ts" > "$T/c.js" 2> "$T/c.err" || rc=$?
    if [ "$rc" = 0 ] && [ ! -s "$T/c.err" ] && cmp -s "$T/c.want" "$T/c.js"; then ok
    else bad "$1 $3: rc $rc, $(head -1 "$T/c.err"); $(diff "$T/c.want" "$T/c.js" | grep -c '^<') lines differ, first: $(diff "$T/c.want" "$T/c.js" | grep -m1 '^>')"; fi
}
_place C words member     'p.@(1);'                     'p.@(1);'
_place C words optional   'p?.@;'                       'p?.@;'
_place C words divided    'a = p.@ / 2 / b;'            'a = p.@ / 2 / b;'
_place C words compared   'a = p.@ < b;'                'a = p.@ < b;'
_place C words key        'o = { @: 1 };'               'o = { @: 1 };'
_place C words method-key 'o = { @(a) { } };'           'o = { @(a) {\n} };'
_place C words async-key  'o = { async @(a) { } };'     'o = { async @(a) {\n} };'
_place C words method     'class C { @(a) { } }'        'class C {\n  @(a) {\n  }\n}'
_place C words getter-key 'o = { get @() { } };'        'o = { get @() {\n} };'
_place C words setter-key 'o = { set @(a) { } };'       'o = { set @(a) {\n} };'
_place C words gen-key    'o = { async *@() { } };'     'o = { async *@() {\n} };'
grep -vx constructor "$T/words" > "$T/wordsf"                                # no field and no accessor has that name
_place C wordsf field     'class C { static @ = 1; }'   'class C {\n  static @ = 1;\n}'
_place C wordsf typed     'class C { @: any; }'         'class C {\n  @;\n}'
_place C wordsf getter    'class C { get @() { } }'     'class C {\n  get @() {\n  }\n}'
_place C words static-fn  'class C { static @(k) { } }' 'class C {\n  static @(k) {\n  }\n}'
_place C words declared   'class C { declare static @: any; abstract get @(): any; }' 'class C {\n}'
_place C words enum-member '{ enum E { @ = 1 } }'       '{\n  let E;\n  (function (E) {\n    E[E["@"] = 1] = "@";\n  })(E || (E = {}));\n}'
_place C words renamed    'var { @: q } = o;'           'var { @: q } = o;'
_place C words import     'import { @ as q } from "m";' 'import { @ as q } from "m";'
_place C words export     'export { q as @ };'          'export { q as @ };'
_place C words re-export  'export { @ } from "m";'      'export { @ } from "m";'
_place C words namespace  'export * as @ from "m";'     'export * as @ from "m";'
_place C words type-key   'interface I { @: 1; @?: 2; @(): 3 }\ntype T = { @: 1; @?: 2; @(): 3 };' ''

_place D ctx variable   'let @ = 8;\n@ = @ / 2 / b;\n@++;' 'let @ = 8;\n@ = @ / 2 / b;\n@++;'
_place D ctx called     '@(1);\nnew @();'               '@(1);\nnew @();'
_place D ctx member-of  '@.a[@] = @.b();'               '@.a[@] = @.b();'
_place D ctx shorthand  'o = { @, b: @ };'              'o = { @, b: @ };'
_place D ctx pattern    'var { @, b: [@] } = o, [@, ...@] = p;' 'var { @, b: [@] } = o, [@, ...@] = p;'
_place D ctx rest       'var { a, ...@ } = o;'          'var { a, ...@ } = o;'
_place D ctx function   'function @(@) {\n}'            'function @(@) {\n}'
_place D ctx arrow      'f = @ => @;'                   'f = (@) => @;'
_place D ctx async-one  'f = async @ => @;'             'f = async (@) => @;'
_place D ctx class      'class @ {\n}'                  'class @ {\n}'
_place D ctx caught     'try {\n} catch (@) {\n}'       'try {\n} catch(@) {\n}'
_place D ctx loop       'for (const @ of p) f(@);'      'for (const @ of p) f(@);'
_place D ctx imported   'import @ from "m";\nimport { a as @ } from "m";\nimport * as @ from "m";' \
                        'import @ from "m";\nimport { a as @ } from "m";\nimport * as @ from "m";'
_place D ctx exported   'export { @, a as @ };'         'export { @, a as @ };'
_place D ctx default    'export default @;'             'export default @;'
_place D ctx label      '@: for (;;) { break @; }'      '@: for (; ; ) {\n  break @;\n}'
_place D ctx enum       '{ enum @ { A } }'              '{\n  let @;\n  (function (@) {\n    @[@["A"] = 0] = "A";\n  })(@ || (@ = {}));\n}'
_place D ctx enum-value '{ enum E { @ = 1, B = @ } }'   '{\n  let E;\n  (function (E) {\n    E[E["@"] = 1] = "@";\n    E[E["B"] = E.@] = "B";\n  })(E || (E = {}));\n}'
_place D ctx base       'class A extends @<T> { }'      'class A extends @ {\n}'
_place D ctx alias      'type @ = number;\ntype @<T> = T;\nexport type @ = 1;' ''
_place D ctx interface  'interface @ { a: 1 }\nexport interface @ { a: 1 }' ''
_place D ctx type-param 'function f<@>(a: 1) {\n}'      'function f(a) {\n}'
_place D ctx index-key  'interface I { [@: string]: 1 }\ntype T = { [@: string]: 1 };' ''
_place D ctx inferred   'type T<U> = U extends Array<infer @> ? 1 : 2;' ''
grep -vx constructor "$T/ctx" > "$T/ctxp"                                   # no field has that name
_place D ctxp param-property 'class C { constructor(private readonly @: any) { } }' 'class C {\n  @;\n  constructor(@) {\n    this.@ = @;\n  }\n}'
grep -vx -e asserts -e infer -e keyof -e readonly "$T/ctx" > "$T/ctxt"      # these four begin a type of their own
_place D ctxt type-ref  'let a: @, b: @.X<@>;'          'let a, b;'
_place D ctxt asserted  'a = @ as @;\n@! satisfies @;'  'a = @;\n@;'

# ── F — the filed rows ──────────────────────────────────────────────────────────────────────
_same() {   # _same LABEL FILE.ts FILE.want: what it writes is the wanted text, rc 0, no stderr
    rc=0; "$CC" --emit-js < "$2" > "$T/s.js" 2> "$T/s.err" || rc=$?
    if [ "$rc" = 0 ] && [ ! -s "$T/s.err" ] && cmp -s "$3" "$T/s.js"; then ok
    else bad "$1: rc $rc, $(head -1 "$T/s.err"), wrote '$(tr '\n' ' ' < "$T/s.js")'"; fi
}
: > "$T/all.ts"; : > "$T/all.want"; nf=0
_filed() {   # _filed 'the filed source' 'what it has to come out as'
    nf=$((nf + 1))
    printf '%s\n' "$1" > "$T/f.ts"; printf '%b\n' "$2" > "$T/f.want"
    cat "$T/f.ts" >> "$T/all.ts"; cat "$T/f.want" >> "$T/all.want"
    _same "F $1" "$T/f.ts" "$T/f.want"
}
_filed 'p.finally(1);'                       'p.finally(1);'
_filed 'const a = Array.from(b);'            'const a = Array.from(b);'
_filed 'm.get("k");'                         'm.get("k");'
_filed 'o?.delete;'                          'o?.delete;'
_filed 'const o = { default: 1, x: 2 };'     'const o = { default: 1, x: 2 };'
_filed 'const s = { type };'                 'const s = { type };'
_filed 'const { from, type: t } = s;'        'const { from, type: t } = s;'
_filed 'import { from as f } from "./m.js";' 'import { from as f } from "./m.js";'
_filed 'export { x as default };'            'export { x as default };'
_filed 'class C { delete(k) { return k; } }' 'class C {\n  delete(k) {\n    return k;\n  }\n}'
_filed 'const type = 1; f(type);'            'const type = 1;\nf(type);'
_filed 'p.then(1);'                          'p.then(1);'
_same "F the filed command, whole" "$T/all.ts" "$T/all.want"
: > "$T/all.ts"; : > "$T/all.want"
_refuse() { nf=$((nf + 1)); _named "F $1" "$1" "$2"; }
_filed 'class C { static foo(x) { return x; } }'      'class C {\n  static foo(x) {\n    return x;\n  }\n}'
_filed 'class C { static n = 1; }'                    'class C {\n  static n = 1;\n}'
_filed 'class C { get v() { return 1; } }'            'class C {\n  get v() {\n    return 1;\n  }\n}'
_filed 'class C { set v(x) { this.y = x; } }'         'class C {\n  set v(x) {\n    this.y = x;\n  }\n}'
_filed 'const o = { get v() { return 1; } };'         'const o = { get v() {\n  return 1;\n} };'
_filed 'class C { constructor(private x: number) {} }' 'class C {\n  x;\n  constructor(x) {\n    this.x = x;\n  }\n}'
_filed 'for await (const x of y) { f(x); }'           'for await (const x of y) {\n  f(x);\n}'
_filed 'enum E { A, B = 5 }'                          'var E;\n(function (E) {\n  E[E["A"] = 0] = "A";\n  E[E["B"] = 5] = "B";\n})(E || (E = {}));'
_refuse 'namespace N { export const a = 1; }'         'line 1: a namespace that holds values is not supported'
_refuse '@dec class C {}'                             'line 1: a decorator is not supported'
_filed 'const n = 1_000n;'                            'const n = 1_000n;'
_filed 'class D extends B { m() { super.m(); } }'     'class D extends B {\n  m() {\n    super.m();\n  }\n}'
_filed 'function* g() { yield 1; }'                   'function* g() {\n  yield 1;\n}'
_filed 'class C { *gen() { yield 1; } }'              'class C {\n  *gen() {\n    yield 1;\n  }\n}'
_filed 'class C { [k]() { return 1; } }'              'class C {\n  [k]() {\n    return 1;\n  }\n}'
_filed 'class C { "a b"() { return 1; } }'            'class C {\n  "a b"() {\n    return 1;\n  }\n}'
_filed 'abstract class A { abstract m(): void; n() {} }' 'class A {\n  n() {\n  }\n}'
# alone: it is written first in its file, and the file above has an enum of this name already
printf '%s\n' 'const enum E { A }' > "$T/f.ts"; nf=$((nf + 1))
printf '%s\n' 'var E;' '(function (E) {' '  E[E["A"] = 0] = "A";' '})(E || (E = {}));' > "$T/f.want"
_same 'F const enum E { A }' "$T/f.ts" "$T/f.want"
_filed 'label: for (;;) { break label; }'             'label: for (; ; ) {\n  break label;\n}'
printf '%s\n' 'declare const g: number;' >> "$T/all.ts"; printf '%s\n' 'declare const g: number;' > "$T/f.ts"
: > "$T/f.want"; nf=$((nf + 1)); _same 'F declare const g: number;' "$T/f.ts" "$T/f.want"
_refuse 'class C { #p = 1; }'                         'line 1: a private name is not supported'
_refuse 'class C { static { init(); } }'              'line 1: a static block is not supported'
_same "F the second filing's written rows, as one file" "$T/all.ts" "$T/all.want"
# the third filing: its command as it stands (it reads the last line of the output), and its rows with no `h` of
# the emitter's own in front
: > "$T/all.ts"; : > "$T/all.want"
CYRIUS_JSX_PRAGMA=h; export CYRIUS_JSX_PRAGMA
_filed 'f(<p>Hi {n}</p>);'         'f(h("p", null, "Hi ", n));'
_filed 'f(<p>{n} left</p>);'       'f(h("p", null, n, " left"));'
_filed 'f(<p>{n} of {m}</p>);'     'f(h("p", null, n, " of ", m));'
_filed 'f(<p>{a} {b}</p>);'        'f(h("p", null, a, " ", b));'
_filed 'f(<p>x <b>y</b></p>);'     'f(h("p", null, "x ", h("b", null, "y")));'
_filed 'f(<p><a>x</a> y</p>);'     'f(h("p", null, h("a", null, "x"), " y"));'
printf '<p>\n  one\n  two\n</p>\n' > "$T/f.ts"; printf 'h("p", null, "one two");\n' > "$T/f.want"; nf=$((nf + 1))
_same "F the text of four lines" "$T/f.ts" "$T/f.want"
_filed 'f(<p>a &amp; b &copy; &#65;</p>);' 'f(h("p", null, "a & b © A"));'
_filed 'f(<p title="a &amp; b"/>);' 'f(h("p", { title: "a & b" }));'
_same "F the third filing's rows, as one file" "$T/all.ts" "$T/all.want"
unset CYRIUS_JSX_PRAGMA
rc=0; printf '%s\n' 'f(<p>Hi {n}</p>);' | "$CC" --emit-js > "$T/s.js" 2> "$T/s.err" || rc=$?
if [ "$rc" = 0 ] && [ "$(tail -1 "$T/s.js")" = 'f(h("p", null, "Hi ", n));' ]; then ok
else bad "F the third filing's command: rc $rc, its last line '$(tail -1 "$T/s.js")'"; fi
[ "$nf" -eq 43 ] || bad "F: $nf filed rows (43 were filed)"

# ── N — `label | source | expected` ─────────────────────────────────────────────────────────
nn=0
while IFS='|' read -r l s w; do
    [ -n "$l" ] || continue
    nn=$((nn + 1))
    printf '%b' "$s" > "$T/n.ts"; printf '%b' "$w" > "$T/n.want"
    _same "N $l" "$T/n.ts" "$T/n.want"
done <<'ROWS'
break-line|for (;;) {\n  if (a) break\n  type = 1\n}|for (; ; ) {\n  if (a) break;\n  type = 1;\n}\n
continue-line|for (;;) {\n  if (a) continue\n  type = 1\n}|for (; ; ) {\n  if (a) continue;\n  type = 1;\n}\n
break-label|for (;;) break type;|for (; ; ) break type;\n
type-line|type\nfrom = 1|type;\nfrom = 1;\n
namespace-line|namespace\nfrom = 1|namespace;\nfrom = 1;\n
namespace-operand|namespace as any;\nnamespace of.type {\n  type T = 1\n}|namespace;\n
declare-line|declare\nfrom = 1|declare;\nfrom = 1;\n
declare-operand|declare instanceof C;|declare  instanceof  C;\n
for-of-regex|for (const m of /a,b/g[k](s)) f(m);|for (const m of /a,b/g[k](s)) f(m);\n
for-type-of|for (type of p) f(type);|for (type of p) f(type);\n
async-call|const x = async(1), y = async();|const x = async(1), y = async();\n
async-type-call|const x = async<number>(1);|const x = async(1);\n
async-arrow|f = async (a) => a;\ng = async () => 1;|f = async (a) => a;\ng = async () => 1;\n
async-type-arrow|f = async <T,>(a: T): Promise<T> => a;|f = async (a) => a;\n
async-default|f = async <T = string>(a: T) => a;|f = async (a) => a;\n
async-constraint|f = async <T extends { m(): void }>(a: T) => a;|f = async (a) => a;\n
async-line|async\nfrom = 1\nasync\nfunction f() {\n}|async;\nfrom = 1;\nasync;\nfunction f() {\n}\n
abstract-line|abstract\nclass A {\n}|abstract;\nclass A {\n}\n
as-line|a\nas = 1\nb\nsatisfies = 1|a;\nas = 1;\nb;\nsatisfies = 1;\n
call-after-type|let a: number\nf(1)|let a;\nf(1);\n
predicate-line|let a: B\nis(1)\nlet c: B\nis\n(2)|let a;\nis(1);\nlet c;\nis(2);\n
predicates|function f(a: any): a is B<C> {}\nf = (a): a is [B] => a;\nfunction g(a): asserts a is { b: 1 } {}\nclass C { m(): this is D {} }|function f(a) {\n}\nf = (a) => a;\nfunction g(a) {\n}\nclass C {\n  m() {\n  }\n}\n
array-after-type|let a: B\n[1].map(f)|let a;\n[1].map(f);\n
catch-pattern|try {\n} catch ({ type, m: [a = 1] }: any) {\n}\ntry {\n} catch ([b, ...c]) {\n}|try {\n} catch({ type, m: [a = 1] }) {\n}\ntry {\n} catch([b, ...c]) {\n}\n
for-in-name|for (x in o) f(x);\nfor (o.in in o) f(o);\nfor (o["a" in o] in "b" in o) f(o);|for (x in o) f(x);\nfor (o.in in o) f(o);\nfor (o["a"  in  o] in "b"  in  o) f(o);\n
for-in-of|for (of in o) f(of);\nfor (p.of in o) f(p);\nfor (x of "a" in o ? p : q) f(x);\nfor (p.default of /a/.x) f(p);|for (of in o) f(of);\nfor (p.of in o) f(p);\nfor (x of "a"  in  o ? p : q) f(x);\nfor (p.default of /a/.x) f(p);\n
for-in-nested|for (o[(() => {\n  for (x in p) f(x);\n})()] in o) f(o);|for (o[(() => {\n  for (x in p) f(x);\n})()] in o) f(o);\n
for-in-operand|for (x = ("a" in o); "b" in o; "c" in o) for (y in o) f(x in y);|for (x = ("a"  in  o); "b"  in  o; "c"  in  o) for (y in o) f(x  in  y);\n
conditional-arrow|f = c ? (a) : x => x;\nf = c ? (a): T => a : x;\nf = c ? (a): T => a ? 1 : 2 : x => x;\nf = c ? async(1) : x => x;|f = c ? (a) : (x) => x;\nf = c ? (a) => a : x;\nf = c ? (a) => a ? 1 : 2 : (x) => x;\nf = c ? async(1) : (x) => x;\n
conditional-line|a = c ? (b) : d\nconst f = x => x\nlet n: number = 1|a = c ? (b) : d;\nconst f = (x) => x;\nlet n = 1;\n
case-arrow|switch (v) {\n  case (1):\n    f = x => x\n  case 2:\n}|switch (v) {\n  case (1):\n    f = (x) => x;\n  case 2:\n}\n
typed-arrow|o = { k: (a): T => a, m: c ? 1 : 2 };\nlet g: F = (a): T => a;\nh = { x: 1 }.case ? 1 : (a): T => a;|o = { k: (a) => a, m: c ? 1 : 2 };\nlet g = (a) => a;\nh = { x: 1 }.case ? 1 : (a) => a;\n
abstract-new|type F = abstract new (a: 1) => void;\nlet b: abstract;|let b;\n
undefined-arrow|f = undefined => 1;|f = (undefined) => 1;\n
first-byte|x => x;|(x) => x;\n
first-byte-word|type => type;|(type) => type;\n
strict-divided|class C {}\nvar public = 8;\na = public / 2 / b;|class C {\n}\nvar public = 8;\na = public / 2 / b;\n
this-parameter|function f(this: any, a) {\n}|function f(a) {\n}\n
this-alone|function f(this: any) {\n}|function f() {\n}\n
import-type-T|import { type T, a } from "m";|import { a } from "m";\n
import-type-name|import { type, a } from "m";|import { type, a } from "m";\n
import-type-as|import { type as q } from "m";|import { type as q } from "m";\n
import-type-as-as|import { type as as } from "m";|import { type as as } from "m";\n
import-type-as-as-q|import { type as as q, a } from "m";|import { a } from "m";\n
import-type-of-as|import { type as, a } from "m";|import { a } from "m";\n
import-type-type|import { type type as from, a } from "m";|import { a } from "m";\n
import-type-default|import type from "m";\nimport type, { a } from "m";|import type from "m";\nimport type, { a } from "m";\n
import-type-from|import type from from "m";\nimport type of from "m";|
export-type-T|export { type T, a };|export { a };\n
export-type-as|export { type as q, type as as, type };|export { type as q, type as as, type };\n
export-type-reserved|export { type default as T, a } from "m";|export { a } from "m";\n
type-members|interface I { readonly: 1; readonly readonly: 2; readonly [k: string]: 3; new: 4; new(): I }\ntype T = { readonly: 1; readonly readonly: 2; readonly [k: string]: 3; new: 4 };|
type-args|const [s, set] = useState<-1 \0174 0 \0174 1>(0);|const [s, set] = useState(0);\n
type-args-nested|f<A<B<C>>>(x);\nf<A<B<C>>, D>(x);\nf<<T>(a: T) => any>(b);\no?.<T>(1);|f(x);\nf(x);\nf(b);\no?.(1);\n
type-args-alone|const g = f<string>, m = new Map<K, V>;\nf<T>\nx = 1;\na = f<T> as any;|const g = f, m = new Map;\nf;\nx = 1;\na = f;\n
type-args-new|new Map<K, V>();\nnew ns.C<T>(1);\nnew ns.C(1);\nnew C;|new Map();\nnew ns.C(1);\nnew ns.C(1);\nnew C;\n
comparisons|a = b < c;\nf(a < b, c > d);\na = b < c > d;\na = b < c >= d;\na = b < (c - 1) > d;\na = b < c >> d;\nif (a < b && c > (d)) f();|a = b < c;\nf(a < b, c > d);\na = b < c > d;\na = b < c >= d;\na = b < (c - 1) > d;\na = b < c >> d;\nif (a < b && c > (d)) f();\n
comparison-gives-back|a = b < { x: c<d>>e };|a = b < { x: c < d >> e };\n
as-then-paren|const el = b as any\n(w as any).x = el;\na satisfies T\n[b] = c|const el = b;\n(w).x = el;\na;\n[b] = c;\n
as-after-operators|a = b++ as T;\na = b + c as T + d;\na = -b as T as U;|a = b++;\na = b + c + d;\na = -b;\n
as-of-unique|a = b as unique symbol;\nlet c: unique symbol, d: unique, e: typeof f;\nlet g: unique\nsymbol\nlet h: unique\nf()|a = b;\nlet c, d, e;\nlet g;\nlet h;\nf();\n
modifier-line|class C {\n  async\n  a() {}\n  readonly\n  b = 1\n  declare\n  c\n  private\n  static\n  d = 1\n}|class C {\n  async;\n  a() {\n  }\n  readonly;\n  b = 1;\n  declare;\n  c;\n  private;\n  static d = 1;\n}\n
static-twice|class C {\n  static static\n  a\n  static static() {}\n  static 1.5 = 2\n}|class C {\n  static static;\n  a;\n  static static() {\n  }\n  static 1.5 = 2;\n}\n
class-semicolons|class C { ; a = 1;; m() {}; ; n() {} ; }|class C {\n  a = 1;\n  m() {\n  }\n  n() {\n  }\n}\n
number-member|a = 1 .toString();\nb = 1.5.toFixed();\nc = 1!.toString();\nd = a[1].b;|a = 1 .toString();\nb = 1.5.toFixed();\nc = 1 .toString();\nd = a[1].b;\n
number-point|a = [.5, -.5e-3, 1., 1.e3, 0.];\nb = 1..toFixed();\nc = a[0] ? .5 : 1.;\nd = b.c / .5 / 2;|a = [.5, -.5e-3, 1., 1.e3, 0.];\nb = 1..toFixed();\nc = a[0] ? .5 : 1.;\nd = b.c / .5 / 2;\n
number-conditional|a = b?.5:c?.d;|a = b ? .5 : c?.d;\n
types-namespace|namespace N { export type T = 1 }\nnamespace M {}\nnamespace O { namespace P { interface Q {} } ; }\nconst a = 1;\nexport { N, a, M, O };|const a = 1;\nexport { a };\n
types-exported|import type { A, B as C } from "m";\nimport { type D, e } from "m";\nimport type F from "m";\nimport type * as G from "m";\nexport { A, C, D, e, F, G };|import { e } from "m";\nexport { e };\n
types-imported-alone|import { type A } from "m";\nimport d, { type B } from "m";\nimport {} from "m";\nexport {};\nexport { A };\nexport { type C } from "m";|import "m";\nimport d from "m";\nimport "m";\nexport {};\nexport {} from "m";\n
type-by-default|interface P {}\nexport default P;\nf();|f();\n
interface-by-default|export default interface P { a: 1 }\nf();|f();\n
type-and-value|const T = 1;\ntype T = 2;\nexport { T };\nexport default T;|const T = 1;\nexport { T };\nexport default T;\n
type-and-pattern|const { a: [T], ...U } = o;\ntype T = 2;\ntype U = 3;\nexport { T, U };|const { a: [T], ...U } = o;\nexport { T, U };\n
type-only-body|if (a) type T = 1;\nelse interface I {}\nfor (;;) type T = 1;\nwhile (a) type T = 1;\nl: type T = 1;\nf();|if (a) ; else ;\nfor (; ; ) ;\nwhile (a) ;\nl: ;\nf();\n
type-between|f()\ntype T = 1\n;[1].map(g)\nlet a = b as T\ninterface I {};\ndo {} while (a)\ntype U = 1;\n;(b)|f();\n[1].map(g);\nlet a = b;\ndo {\n} while (a);\n(b);\n
type-between-members|class C {\n  a = 1\n  declare b: 1\n  ;["c"] = 2\n}|class C {\n  a = 1;\n  ["c"] = 2;\n}\n
type-lines|let a = b as\n  T\n  ;\nlet c: T\n  ;|let a = b;\nlet c;\n
default-semicolon|export default function f() {};\nexport default class {};\nexport default async function () {}\ntype T = 1\n;[1]|export default function f() {\n}\nexport default class {\n}\nexport default async function () {\n}\n[1];\n
no-directive|;"use strict";\nf();|;\n"use strict";\nf();\n
empty-body|while (f());\nfor (;;);\nif (a); else;\n;;g();|while (f()) ;\nfor (; ; ) ;\nif (a) ; else ;\ng();\n
loop-head-closure|for (a = () => { var x = 1; f(x) };;) {}|for (a = () => {\n  var x = 1;\n  f(x);\n}; ; ) {\n}\n
abstract-default|export default abstract\nclass A {}|export default abstract;\nclass A {\n}\n
abstract-class|export default abstract class A { abstract a: 1; abstract get b(): 2; c = 3 }|export default class A {\n  c = 3;\n}\n
overloads|function f(a: 1): 2\nfunction f(a: 3): 4;\nfunction f(a) {}\nclass C { constructor(a: 1); constructor(a) {} m(): 1; m() {} }|function f(a) {\n}\nclass C {\n  constructor(a) {\n  }\n  m() {\n  }\n}\n
return-line|function f() {\n  return\n  a\n}|function f() {\n  return;\n  a;\n}\n
postfix-line|a\n++b\nc\n--d|a;\n++b;\nc;\n--d;\n
operators|a = b ** c % d / e;\na **= b;\na %= b;\na /= b;\na >>>= b >>> c;\na <<= b << c;\na >>= b >> c;\na \0174= b \0174 c;\na &= b & c;\na ^= b ^ c;\na ??= b ?? c;\na \0174\0174= b \0174\0174 c;\na &&= b && !c;\na = ~b != c !== d == e === f;\na -= typeof b * void c;\na += b <= c;|a = b ** c % d / e;\na **= b;\na %= b;\na /= b;\na >>>= b >>> c;\na <<= b << c;\na >>= b >> c;\na \0174= b \0174 c;\na &= b & c;\na ^= b ^ c;\na ??= b ?? c;\na \0174\0174= b \0174\0174 c;\na &&= b && !c;\na = ~b != c !== d == e === f;\na -= typeof b * void c;\na += b <= c;\n
targets|(a as any) = 1;\na! += 2;\n(a.b as any)++;\n--a![1];\n[a, b.c] = d;\n({ a } = b);\na = b = c;\nlet undefined;\nundefined = 2;|(a) = 1;\na += 2;\n(a.b)++;\n--a[1];\n[a, b.c] = d;\n({ a } = b);\na = b = c;\nlet undefined;\nundefined = 2;\n
no-value-needed|for (const a of b) for (const [c] in d) f();\nlet a, b: number;\nvar c;\nfunction f(a, ...[b]) {}|for (const a of b) for (const [c] in d) f();\nlet a, b;\nvar c;\nfunction f(a, ...[b]) {\n}\n
signs|a = - -b;\na = + +b;\na = - --b;\na = b - -c;|a = - -b;\na = + +b;\na = - --b;\na = b - -c;\n
yields|function* g() {\n  yield\n  a\n  b = [yield, yield* c];\n}|function* g() {\n  yield;\n  a;\n  b = [yield, yield* c];\n}\n
meta|a = import.meta.url;\nb = import("m");\nfunction f() { return new.target }|a = import.meta.url;\nb = import("m");\nfunction f() {\n  return new.target;\n}\n
attributes|import a from "m" with { type: "json" };\nimport "m" with { "a": "b", };|import a from "m" with { type: "json" };\nimport "m" with { "a": "b", };\n
attributes-exported|export { a } from "m" with { type: "json" };\nexport * from "m" with { type: "json" }\nexport * as b from "m" assert { type: "json" }\nexport type { c } from "m" with { type: "json" };|export { a } from "m" with { type: "json" };\nexport * from "m" with { type: "json" };\nexport * as b from "m" assert { type: "json" };\n
attributes-line|import "m"\nwith { type: "json" }\nimport "m"\nf\n{ }|import "m" with { type: "json" };\nimport "m";\nf;\n{\n}\n
continue-label|a: for (;;) { continue a }|a: for (; ; ) {\n  continue a;\n}\n
pattern-keys|const { "a": b, [c]: d = 1, 2: e } = o, [, f, , ] = p;|const { "a": b, [c]: d = 1, 2: e } = o, [, f, ,] = p;\n
return-types|f = (a): P<Q<number>> => a;\nf = (a): P<Q<R<S>>> => a;\nf = (): (string \0174 null) => a;\nf = (): (true extends A ? B : C) => a;\nf = (): ((b: 1) => 2) => a;\nf = (): (b: 1) => 2 => a;\nf = c ? (a): P<Q<R>> => a : b >> d;|f = (a) => a;\nf = (a) => a;\nf = () => a;\nf = () => a;\nf = () => a;\nf = () => a;\nf = c ? (a) => a : b >> d;\n
function-types|let a: (a) => 1, b: ({ a, b: [c] }: T) => 1, c: (...a) => 1, d: () => 1, e: (this: A) => 1, f: ([a]) => 1, g: (a?) => 1, h: (public: 1) => 2, i: (A \0174 B)[], j: (A);|let a, b, c, d, e, f, g, h, i, j;\n
as-compared|f(a as number < 3, b as any as unknown <= 4);\nif (a as string < b) f();|f(a < 3, b <= 4);\nif (a < b) f();\n
as-line-compared|let a: Foo\n<T>(x) => x;\nc = a as Foo\n< b;|let a;\n(x) => x;\nc = a < b;\n
bases|class A extends b.C<T> {}\nclass B extends f(C) implements I, J<K> {}\nclass D extends (E as any) {}\nx = class extends null {}|class A extends b.C {\n}\nclass B extends f(C) {\n}\nclass D extends (E) {\n}\nx = class extends null {\n};\n
param-props|class C {\n  a = 1;\n  static b = 2;\n  constructor(private x: number, y, public readonly z?: string, protected w = x, override v?) { f(x); }\n}|class C {\n  x;\n  z;\n  w;\n  v;\n  a = 1;\n  static b = 2;\n  constructor(x, y, z, w = x, v) {\n    this.x = x;\n    this.z = z;\n    this.w = w;\n    this.v = v;\n    f(x);\n  }\n}\n
param-props-beside|class C { constructor({ a, b: [c] }: T, private x, [d] = [], ...e) {} }|class C {\n  x;\n  constructor({ a, b: [c] }, x, [d] = [], ...e) {\n    this.x = x;\n  }\n}\n
param-props-derived|class D extends B {\n  a = this.b;\n  constructor(private x) {\n    f(x)\n    super(x)\n    g(this.x)\n  }\n}|class D extends B {\n  x;\n  a = this.b;\n  constructor(x) {\n    f(x);\n    super(x);\n    this.x = x;\n    g(this.x);\n  }\n}\n
param-props-super-brackets|class D extends B { constructor(private x) { ;(super(x)); } }|class D extends B {\n  x;\n  constructor(x) {\n    (super(x));\n    this.x = x;\n  }\n}\n
param-props-nested|class D extends B {\n  constructor(private x) {\n    class E extends F { constructor(private y) { super(y); } }\n    f(class extends F { constructor() { super(); } });\n    super(class { constructor(private z) {} });\n    f();\n  }\n  c = 1;\n}|class D extends B {\n  x;\n  constructor(x) {\n    class E extends F {\n      y;\n      constructor(y) {\n        super(y);\n        this.y = y;\n      }\n    }\n    f(class extends F {\n      constructor() {\n        super();\n      }\n    });\n    super(class {\n      z;\n      constructor(z) {\n        this.z = z;\n      }\n    });\n    this.x = x;\n    f();\n  }\n  c = 1;\n}\n
param-props-read-later|class C {\n  a = () => this.x;\n  b = { m() { return this.x; }, n: function () { return this.x; } };\n  c = class { d = this.x; constructor(private y) {} };\n  static e = this.x;\n  f = this.g() + o.x;\n  constructor(private x) {}\n}|class C {\n  x;\n  a = () => this.x;\n  b = { m() {\n    return this.x;\n  }, n: function () {\n    return this.x;\n  } };\n  c = class {\n    y;\n    d = this.x;\n    constructor(y) {\n      this.y = y;\n    }\n  };\n  static e = this.x;\n  f = this.g() + o.x;\n  constructor(x) {\n    this.x = x;\n  }\n}\n
param-props-overloads|class C { constructor(a: 1); constructor(private a) {} }\nclass D { constructor(a) {} }|class C {\n  a;\n  constructor(a) {\n    this.a = a;\n  }\n}\nclass D {\n  constructor(a) {\n  }\n}\n
param-props-ambient|declare class C { constructor(private a); }\nf();|f();\n
constructor-in-quotes|class C { 'constructor'(private a) {} }\nclass D { "constructor"(a); "constructor"(a) {} static "constructor"() {} }|class C {\n  a;\n  'constructor'(a) {\n    this.a = a;\n  }\n}\nclass D {\n  "constructor"(a) {\n  }\n  static "constructor"() {\n  }\n}\n
enum-numbers|enum E { A, B, C = 5, D, "e f" = -2, G, H = 1_0, I, J = 1.5, K = A \0174 E.C, L = -(B + ~K), M = E["e f"], N = NaN }|var E;\n(function (E) {\n  E[E["A"] = 0] = "A";\n  E[E["B"] = 1] = "B";\n  E[E["C"] = 5] = "C";\n  E[E["D"] = 6] = "D";\n  E[E["e f"] = -2] = "e f";\n  E[E["G"] = -1] = "G";\n  E[E["H"] = 1_0] = "H";\n  E[E["I"] = E["H"] + 1] = "I";\n  E[E["J"] = 1.5] = "J";\n  E[E["K"] = E.A \0174 E.C] = "K";\n  E[E["L"] = -(E.B + ~E.K)] = "L";\n  E[E["M"] = E["e f"]] = "M";\n  E[E["N"] = NaN] = "N";\n})(E \0174\0174 (E = {}));\n
enum-strings|enum E { A = "a", B = 'b', C = `c`, D = `${A}${1}`, F = 1 + A, G = (B), H = 3, I }|var E;\n(function (E) {\n  E["A"] = "a";\n  E["B"] = 'b';\n  E["C"] = `c`;\n  E["D"] = `${E.A}${1}`;\n  E["F"] = 1 + E.A;\n  E["G"] = (E.B);\n  E[E["H"] = 3] = "H";\n  E[E["I"] = 4] = "I";\n})(E \0174\0174 (E = {}));\n
enum-names|enum E { default, 'a b' = 2, ["c"], [`d`] = "x", }|var E;\n(function (E) {\n  E[E["default"] = 0] = "default";\n  E[E['a b'] = 2] = 'a b';\n  E[E["c"] = 3] = "c";\n  E[`d`] = "x";\n})(E \0174\0174 (E = {}));\n
enum-computed|enum E { A = 1, B = f(A, { A, C: A, D }), C = "ab".length, D = c ? A : 2, F = g() as any, G = c \0174\0174 1, H = [A][0], I = c++, J = +"1", K = A! }|var E;\n(function (E) {\n  E[E["A"] = 1] = "A";\n  E[E["B"] = f(E.A, { A: E.A, C: E.A, D: E.D })] = "B";\n  E[E["C"] = "ab".length] = "C";\n  E[E["D"] = c ? E.A : 2] = "D";\n  E[E["F"] = g()] = "F";\n  E[E["G"] = c \0174\0174 1] = "G";\n  E[E["H"] = [E.A][0]] = "H";\n  E[E["I"] = c++] = "I";\n  E[E["J"] = +"1"] = "J";\n  E[E["K"] = E.A] = "K";\n})(E \0174\0174 (E = {}));\n
enum-of-the-file|const n = 4, m = n * 2, s = "s", { p } = o;\nlet l = 6, o;\nexport enum O { P = 1, Q = "q" }\nenum E { A = n, B, C = m, D, F = s, G = p, H = l, I = O.P, J, K = O["Q"], L = Math.PI, M = o.a.b }|const n = 4, m = n * 2, s = "s", { p } = o;\nlet l = 6, o;\nexport var O;\n(function (O) {\n  O[O["P"] = 1] = "P";\n  O["Q"] = "q";\n})(O \0174\0174 (O = {}));\nvar E;\n(function (E) {\n  E[E["A"] = n] = "A";\n  E[E["B"] = E["A"] + 1] = "B";\n  E[E["C"] = m] = "C";\n  E[E["D"] = E["C"] + 1] = "D";\n  E["F"] = s;\n  E[E["G"] = p] = "G";\n  E[E["H"] = l] = "H";\n  E[E["I"] = O.P] = "I";\n  E[E["J"] = E["I"] + 1] = "J";\n  E["K"] = O["Q"];\n  E[E["L"] = Math.PI] = "L";\n  E[E["M"] = o.a.b] = "M";\n})(E \0174\0174 (E = {}));\n
enum-imported-number|import { a } from "m";\nenum E { A = a * 2, B }|import { a } from "m";\nvar E;\n(function (E) {\n  E[E["A"] = a * 2] = "A";\n  E[E["B"] = E["A"] + 1] = "B";\n})(E \0174\0174 (E = {}));\n
enum-merged|export enum E { A = "a" }\nf();\nexport enum E { B = A, C = 1, D }|export var E;\n(function (E) {\n  E["A"] = "a";\n})(E \0174\0174 (E = {}));\nf();\n(function (E) {\n  E["B"] = E.A;\n  E[E["C"] = 1] = "C";\n  E[E["D"] = 2] = "D";\n})(E \0174\0174 (E = {}));\n
enum-blocks|enum E { A }\nfunction f() {\n  enum E { B = 1 }\n  {\n    enum E { C }\n  }\n  enum E { D = B }\n}|var E;\n(function (E) {\n  E[E["A"] = 0] = "A";\n})(E \0174\0174 (E = {}));\nfunction f() {\n  let E;\n  (function (E) {\n    E[E["B"] = 1] = "B";\n  })(E \0174\0174 (E = {}));\n  {\n    let E;\n    (function (E) {\n      E[E["C"] = 0] = "C";\n    })(E \0174\0174 (E = {}));\n  }\n  (function (E) {\n    E[E["D"] = E.B] = "D";\n  })(E \0174\0174 (E = {}));\n}\n
enum-cases|switch (a) {\n  case 1: enum E { A }\n  default: enum E { B = A }\n}|switch (a) {\n  case 1:\n    let E;\n    (function (E) {\n      E[E["A"] = 0] = "A";\n    })(E \0174\0174 (E = {}));\n  default:\n    (function (E) {\n      E[E["B"] = E.A] = "B";\n    })(E \0174\0174 (E = {}));\n}\n
enum-exported|enum E {}\nnamespace E { export type T = 1 }\nexport { E };\nexport default E;|var E;\n(function (E) {\n})(E \0174\0174 (E = {}));\nexport { E };\nexport default E;\n
enum-ambient|declare enum E { A = f() }\nexport declare enum F { B }\nf();|f();\n
enum-lines|f()\nenum E { A }\n(1)\nenum F\n{ B = E.A };|f();\nvar E;\n(function (E) {\n  E[E["A"] = 0] = "A";\n})(E \0174\0174 (E = {}));\n(1);\nvar F;\n(function (F) {\n  F[F["B"] = E.A] = "B";\n})(F \0174\0174 (F = {}));\n
const-enum-first|"use strict"\nf(K.A)\nexport const enum K { A = 1 }\ng()\nconst enum L { B = K.A, C }\nenum E { D = L.B }|"use strict";\nexport var K;\n(function (K) {\n  K[K["A"] = 1] = "A";\n})(K \0174\0174 (K = {}));\nvar L;\n(function (L) {\n  L[L["B"] = K.A] = "B";\n  L[L["C"] = L["B"] + 1] = "C";\n})(L \0174\0174 (L = {}));\nf(K.A);\ng();\nvar E;\n(function (E) {\n  E[E["D"] = L.B] = "D";\n})(E \0174\0174 (E = {}));\n
const-enum-inner|function f() {\n  "use strict";\n  g(K.A);\n  const enum K { A }\n  if (a) { g(K.B); const enum K { B } }\n  const enum K { C = 2 }\n}|function f() {\n  "use strict";\n  let K;\n  (function (K) {\n    K[K["A"] = 0] = "A";\n  })(K \0174\0174 (K = {}));\n  (function (K) {\n    K[K["C"] = 2] = "C";\n  })(K \0174\0174 (K = {}));\n  g(K.A);\n  if (a) {\n    let K;\n    (function (K) {\n      K[K["B"] = 0] = "B";\n    })(K \0174\0174 (K = {}));\n    g(K.B);\n  }\n}\n
as-holds|a = 1 + 2 as number * 2;\na = b < c as any + d;\na = b ** c as any ** d;\na = b << c as any + d;\na = b + c satisfies number * 2;\na = b + c as T as U % d as V ** e;\na = -b as number ** 2;\na = await b as number ** 2;\na = f(b == c + d as T * e);\nenum E { A = 1 + 2 as number * 3 }\n|a = (1 + 2) * 2;\na = (b < c) + d;\na = (b ** c) ** d;\na = (b << c) + d;\na = (b + c) * 2;\na = ((b + c) % d) ** e;\na = (-b) ** 2;\na = (await b) ** 2;\na = f(b == (c + d) * e);\nvar E;\n(function (E) {\n  E[E["A"] = (1 + 2) * 3] = "A";\n})(E \0174\0174 (E = {}));\n
as-holds-nothing|a = b - c as T - d;\na = b as T * c;\na = b! as T ** c;\na = ++b as T ** 2 ** c;\na = b * c as T + d;\na = b == c as number < d;\n|a = b - c - d;\na = b * c;\na = b ** c;\na = ++b ** 2 ** c;\na = b * c + d;\na = b == c < d;\n
arrow-line|const g = () => ({}) as any\n(console.log("second"))\nconst f = () => {}\n(x)\nconst h = async () => { return 1 }\n[1, 2].forEach(h)\nf = c ? b : x => {}\n`x`\nf = <T,>(a: T) => b satisfies T\n(x)\n|const g = () => ({});\n(console.log("second"));\nconst f = () => {\n};\n(x);\nconst h = async () => {\n  return 1;\n};\n[1, 2].forEach(h);\nf = c ? b : (x) => {\n};\n`x`;\nf = (a) => b;\n(x);\n
arrow-line-member|class A {\n  f = () => a as any\n  [b] = 1\n  g = () => {}\n  *h() {}\n  i = x => {}\n  in = 2\n}\n|class A {\n  f = () => a;\n  [b] = 1;\n  g = () => {\n  };\n  *h() {\n  }\n  i = (x) => {\n  };\n  in = 2;\n}\n
arrow-line-default|export default () => {}\n(x)|export default () => {\n};\n(x);\n
arrow-line-sign|f = () => {}\n+1\nf = () => {}\n--a|f = () => {\n};\n+1;\nf = () => {\n};\n--a;\n
arrow-in-brackets|(() => {})\n(x);\na = (x => x) \0174\0174 (() => {});\nf(() => {}, x => x);|(() => {\n})(x);\na = ((x) => x) \0174\0174 (() => {\n});\nf(() => {\n}, (x) => x);\n
yield-line|function* g() {\n  yield\n  +1\n  a = yield () => {}\n  (b)\n  c = 1 + (yield) + (yield a) + 1\n}|function* g() {\n  yield;\n  +1;\n  a = yield () => {\n  };\n  (b);\n  c = 1 + (yield) + (yield a) + 1;\n}\n
placed|if (a) function f() {}\nl: function g() {}\nif (a) type T = 1;\n{ export type T = 1; import type { U } from "m"; }\nfor (let a;;) ;\nfor (const { x = 1 } of a) ;\nvar let = 1;\nf = (let) => 1;\nclass C { static constructor() {} static get constructor() { return 1 } prototype = 1; prototype() {} declare constructor: any; ['constructor'] = 2; a = { get constructor() { return 1 } } }\n|if (a) function f() {\n}\nl: function g() {\n}\nif (a) ;\n{\n}\nfor (let a; ; ) ;\nfor (const { x = 1 } of a) ;\nvar let = 1;\nf = (let) => 1;\nclass C {\n  static constructor() {\n  }\n  static get constructor() {\n    return 1;\n  }\n  prototype = 1;\n  prototype() {\n  }\n  ['constructor'] = 2;\n  a = { get constructor() {\n    return 1;\n  } };\n}\n
specifiers|import d, { a\n, b as c, } from "m";\nimport e, * as f from "m";\nimport { default as g, delete as h, type T, } from "m";\nexport { a, c, };\nexport { delete, default as i } from "m";|import d, { a, b as c } from "m";\nimport e, * as f from "m";\nimport { default as g, delete as h } from "m";\nexport { a, c };\nexport { delete, default as i } from "m";\n
variance-class|class A<in T, out U extends V = W> {}\nf = <out T>(a: T) => a;\nf = <out,>(a: out) => a;|class A {\n}\nf = (a) => a;\nf = (a) => a;\n
yield-by-kind|class C {\n  *a() {\n    yield\n    -1\n  }\n}\no = { *b(c = yield) {\n  yield\n  -1\n} }\n|class C {\n  *a() {\n    yield;\n    -1;\n  }\n}\no = { *b(c = yield) {\n  yield;\n  -1;\n} };\n
yield-the-name|a = b ** yield;\nfunction* g() {\n  function f() { return !yield }\n  o = { m() { return typeof yield } };\n  h = () => 1 + yield;\n  yield\n  +1\n}\n|a = b ** yield;\nfunction* g() {\n  function f() {\n    return !yield;\n  }\n  o = { m() {\n    return typeof yield;\n  } };\n  h = () => 1 + yield;\n  yield;\n  +1;\n}\n
ROWS
[ "$nn" -ge 139 ] || bad "N: $nn rows (floor 139)"

# ── J — JSX: `label | what stands in f(..) | what it is written as`; a source that begins with @ is a whole file ──
nj=0
CYRIUS_JSX_PRAGMA=h; export CYRIUS_JSX_PRAGMA
while IFS='|' read -r l s w; do
    [ -n "$l" ] || continue
    nj=$((nj + 1))
    case $s in
    @*) printf '%b' "${s#@}\n" > "$T/j.ts"; printf '%b' "$w\n" > "$T/j.want" ;;
    *)  printf '%b' "f($s);\n" > "$T/j.ts"; printf '%b' "f($w);\n" > "$T/j.want" ;;
    esac
    _same "J $l" "$T/j.ts" "$T/j.want"
done <<'ROWS'
blank-kept|<p>   </p>|h("p", null, "   ")
blank-lines|<p> \n \n </p>|h("p", null)
blank-line-between|<p>a \n\n b</p>|h("p", null, "a b")
edges|<p> a \n b </p>|h("p", null, " a b ")
line-after-tag|<p>{a} \n b {c} \n</p>|h("p", null, a, "b ", c)
return-and-line|<p>a\r\n  b\rc</p>|h("p", null, "a b c")
tabs|<p>\ta\tb\t\n</p>|h("p", null, "\\ta\\tb")
wide-blanks|<p>\0302\0240a\0302\0240\n\0343\0200\0200b\0342\0200\0213\n\0357\0273\0277</p>|h("p", null, "\0302\0240a b")
wide-breaks|<p>a \0342\0200\0250 b \0342\0200\0251</p>|h("p", null, "a b")
no-blank|<p>\n\0342\0200\0246é日\n</p>|h("p", null, "…é日")
quotes|<p>"a" it's \\n `b`</p>|h("p", null, "\\"a\\" it's \\\\n `b`")
fragment|<>a <i/> b {c} </>|h(null, null, "a ", h("i", null), " b ", c, " ")
nothing-between|<p>a{b}{c}<i/>{ }d</p>|h("p", null, "a", b, c, h("i", null), "d")
edge-references|<p>\n&nbsp;a&#32;\n&#x20;b&nbsp;\n</p>|h("p", null, "\\u00a0a   b\\u00a0")
numbers|<p>&#65;&#x42;&#x1F600;&#x1f600;&#10;&#9;&#13;&#0;1&#xD83D;&#8232;</p>|h("p", null, "AB😀😀\\n\\t\\r\\u00001\\ud83d\\u2028")
marks|<p>&quot;&apos;&#92;&lt;b&gt;&amp;amp;&#123;</p>|h("p", null, "\\"'\\\\<b>&amp;{")
no-reference|<p>a & b &; &#; &#x; &a b; &a$; &&amp;</p>|h("p", null, "a & b &; &#; &#x; &a b; &a$; &&")
names|<p>&iexcl;&reg;&iquest;&Agrave;&Iuml;&ETH;&szlig;&agrave;&iuml;&eth;&yuml;&oelig;&scaron;&Yuml;&fnof;&circ;&tilde;&Alpha;&Rho;&Omega;&alpha;&omega;&upsih;&piv;</p>|h("p", null, "¡®¿ÀÏÐßàïðÿœšŸƒˆ˜ΑΡΩαωϒϖ")
names-of-signs|<p>&mdash;&sbquo;&bdquo;&bull;&hellip;&permil;&Prime;&rsaquo;&oline;&frasl;&euro;&image;&weierp;&real;&trade;&alefsym;&harr;&crarr;&hArr;</p>|h("p", null, "—‚„•…‰″›‾⁄€ℑ℘ℜ™ℵ↔↵⇔")
names-of-operators|<p>&forall;&exist;&empty;&notin;&ni;&prod;&minus;&lowast;&radic;&infin;&ang;&int;&there4;&sim;&cong;&asymp;&equiv;&ge;&nsub;&supe;&oplus;&otimes;&perp;&sdot;&rfloor;&rang;&loz;&spades;&clubs;&diams;</p>|h("p", null, "∀∃∅∉∋∏−∗√∞∠∫∴∼≅≈≡≥⊄⊇⊕⊗⊥⋅⌋\0342\0214\0252◊♠♣♦")
names-unseen|<p>&macr;&shy;&emsp;&thinsp;&zwnj;&rlm;</p>|h("p", null, "¯\\u00ad\\u2003\\u2009\\u200c\\u200f")
attribute-quotes|<p a="&quot;'" b='&apos;"' c="" d='&#39;'/>|h("p", { a: "\\"'", b: '\\'"', c: "", d: '\\'' })
attribute-backslash|<p a="\\" b='\\n'/>|h("p", { a: "\\\\", b: '\\\\n' })
attribute-lines|<p a=" x\n  y\tz "/>|h("p", { a: " x\\n  y\\tz " })
braces-in-strings|<b>{"}"}{'{'} it's</b>|h("b", null, "}", '{', " it's")
braces-in-templates|<b>{`}`}{`${a ? `}` : "{"}\\``}</b>|h("b", null, `}`, `${a ? `}` : "{"}\\``)
braces-in-comments|<b>{/* } ' */ a}{b // it's }\n}</b>|h("b", null, a, b)
braces-in-regex|<b>{s.replace(/[/}']/g, "")} it's</b>|h("b", null, s.replace(/[/}']/g, ""), " it's")
regex-or-division|<b>{a / b}{a++ / 2}{x! / 3}{(a) / 5}{/}/ / 6}{o.return / 4 + "}"}</b>|h("b", null, a / b, a++ / 2, x / 3, (a) / 5, /}/ / 6, o.return / 4 + "}")
division|<b>{a / 4 + "}"}</b>|h("b", null, a / 4 + "}")
braces-in-text|<b>{f(<i>it's</i>, "}")}</b>|h("b", null, f(h("i", null, "it's"), "}"))
braces-in-attributes|<b a={"}"} c='>}' // it's >\n d={/* > */ 1}/>|h("b", { a: "}", c: '>}', d: 1 })
less-than-in-braces|<b>{a <b}{a < b \0174\0174 "}"}</b>|h("b", null, a < b, a < b \0174\0174 "}")
generics-in-braces|<b>{f(<T,>(x: T) => "}", <T,U>(x) => x)}</b>|h("b", null, f((x) => "}", (x) => x))
constraint-in-braces|<b>{f(<T extends "}">(x: T) => x, <T extends {}>(x) => x)}</b>|h("b", null, f((x) => x, (x) => x))
attribute-extends|<b>{f(<i extends>'</i>, <i extends="}"/>, "}")}</b>|h("b", null, f(h("i", { extends: true }, "'"), h("i", { extends: "}" }), "}"))
type-in-braces|<b>{(f: <T>(x: T) => T) => { f(1); }}</b>|h("b", null, (f) => {\n  f(1);\n})
generic-before-markup|@f = <T>(x: T) => x;\ns = "</b>" + g(<b>(1)</b>);|f = (x) => x;\ns = "</b>" + g(h("b", null, "(1)"));
constrained-before-markup|@f = <T extends U>(x: T) => x;\ns = "</T>";|f = (x) => x;\ns = "</T>";
attribute-spread|<i a {...p} b {...q} c={1}/>|h("i", { a: true, ...p, b: true, ...q, c: 1 })
attribute-spaced|<i a =\n "x" b= {1} c ='y'\n d\n/>|h("i", { a: "x", b: 1, c: 'y', d: true })
attribute-element|<i a=<b/> c=<b d="1">x{2}</b> e=<> y </>>z</i>|h("i", { a: h("b", null), c: h("b", { d: "1" }, "x", 2), e: h(null, null, " y ") }, "z")
child-spread|<i>a{...b}{...c.d()}</i>|h("i", null, "a", ...b, ...c.d())
tag-member|<a.b x={1}>t<c.d.e/></a.b>|h(a.b, { x: 1 }, "t", h(c.d.e, null))
tag-member-word|<a.class.this/>|h(a.class.this, null)
tag-this|<this.x><this/></this.x>|h(this.x, null, h(this, null))
tag-values|<><A/><Ab1/><_a/><$/></>|h(null, null, h(A, null), h(Ab1, null), h(_a, null), h($, null))
tag-strings|<><a/><a-b/><A-b/><a:b/><A:b/><a:b-c/></>|h(null, null, h("a", null), h("a-b", null), h("A-b", null), h("a:b", null), h("A:b", null), h("a:b-c", null))
tag-later|@class C { a = () => <this.x/>; b = <this.z.x/>; constructor(private x) {} }|class C {\n  x;\n  a = () => h(this.x, null);\n  b = h(this.z.x, null);\n  constructor(x) {\n    this.x = x;\n  }\n}
tag-enum|@enum E { A = 1, B = f(<A/>, <A.b/>, <c.A/>, <C/>) }|var E;\n(function (E) {\n  E[E["A"] = 1] = "A";\n  E[E["B"] = f(h(E.A, null), h(E.A.b, null), h(c.A, null), h(C, null))] = "B";\n})(E \0174\0174 (E = {}));
generic-spaced|@f = <T> (x: T) => x;\ng = <T>\n  (x: T) => x;\nh = <T> /* a */ (x: T) => x;\ns = "</b>";|f = (x) => x;\ng = (x) => x;\nh = (x) => x;\ns = "</b>";
brackets-after-tag|<b> (1)<i>\n (2)</i></b>|h("b", null, " (1)", h("i", null, "(2)"))
ROWS
unset CYRIUS_JSX_PRAGMA
[ "$nj" -ge 52 ] || bad "J: $nj rows (floor 52)"

# ── T — types: `label | a body, or a whole file when it holds no @`. A body goes into an interface and into an
#    object type; each has to leave `f(1);` alone.
nt=0
printf 'f(1);\n' > "$T/t.want"
while IFS='|' read -r l s; do
    [ -n "$l" ] || continue
    nt=$((nt + 1))
    case $s in
    @*) printf '%b' "interface M { ${s#@} }\nf(1)" > "$T/t.ts";  _same "T $l, an interface" "$T/t.ts" "$T/t.want"
        printf '%b' "type M = { ${s#@} };\nf(1)" > "$T/t.ts"; _same "T $l, an object type" "$T/t.ts" "$T/t.want" ;;
    *)  printf '%b' "$s" > "$T/t.ts"; _same "T $l" "$T/t.ts" "$T/t.want" ;;
    esac
done <<'ROWS'
accessors|@get x(): 1; set x(v: 2); get type(): 3; get "a"(): 4; get [k](): 5; set [k](v: 6)
call|@(a: 1): 2; <T>(a: T): T
construct|@new (a: 1): 2; new <T>(a: T): T
untyped|@x; y?; z
untyped-line|@x\n y\n m(a)
commas|@x: 1, y: 2, m(a: 1): 3,
line-breaks|@x: 1\n y: 2\n z(): 3\n w?: 4\n [k: string]: 5
computed|@[Symbol.iterator](): 1; [k]: 2; [k]?: 3; readonly [k]: 4
literal-names|@1: 2; 1.5: 3; "a b": 4; "c d"?(): 5; readonly "e": 6
nested|@a: { b: { c: 1 } }; d: [1, 2]; f: (a, b?) => new () => 1
mapped|type M = { -readonly [K in keyof T as `x${K}`]+?: T[K] };\ntype N = { [K in T] };\nf(1);
function-type|type F = (a, { b }: 1, [c]: 2, ...d: 3) => (this: 4, e?: 5,) => 6;\nf(1);
constructor-type|type F = new <T>(a: T) => T;\ntype G = abstract new () => 1;\nf(1);
variance|type A<in T> = T;\ninterface B<out T, in out U extends T = 1> { a: T }\ntype C<out> = out;\ntype D<out out, const in out T> = out;\nf(1);
ROWS
[ "$nt" -ge 14 ] || bad "T: $nt rows (floor 14)"

# ── R — a reserved word binds no name ───────────────────────────────────────────────────────
_refused() {
    printf '%s\n' "$2" > "$T/r.ts"
    rc=0; "$CC" --emit-js "$T/r.ts" > "$T/r.js" 2> "$T/r.err" || rc=$?
    if [ "$rc" = 1 ] && [ ! -s "$T/r.js" ] && [ -s "$T/r.err" ]; then ok
    else bad "R $1: rc $rc, $(wc -c < "$T/r.js") bytes out, stderr '$(head -1 "$T/r.err")' (want rc 1, none, a message)"; fi
}
_refused import   'import { delete } from "m";'
_refused renamed  'import { a as delete } from "m";'
_refused default  'import delete from "m";'
_refused export   'export { delete };'
_refused function 'function delete() { }'
_refused caught   'try { } catch (delete) { }'
nr=0
_no_name() {   # _no_name LABEL 'source with @': refused with each reserved word for the @, whatever is said
    nr=$((nr + 1)); took=
    for w in break case catch class const continue debugger default delete do else enum export extends false finally for \
        function if import in instanceof new null return super switch this throw true try typeof var void while with; do
        printf '%s\n' "$2" | sed "s/@/$w/g" > "$T/r.ts"
        rc=0; "$CC" --emit-js "$T/r.ts" > "$T/r.js" 2> "$T/r.err" || rc=$?
        if [ "$rc" != 1 ] || [ -s "$T/r.js" ] || [ ! -s "$T/r.err" ]; then took="$took $w"; fi
    done
    if [ -z "$took" ]; then ok; else bad "R $1: not refused:$took"; fi
}
_no_name variable  'let a, @ = 1;'
_no_name parameter 'function f(a, @) { }'
_no_name arrow     'f = (a, @: any) => 1;'
_no_name method    'class C { m(a, @ = 1) { } }'
_no_name pattern   'const { @ } = o;'
_no_name renamed-to 'const { a: @ } = o;'
_no_name listed    'const [@] = o;'
_no_name rest      'const { a, ...@ } = o;'
_no_name rest-of   'function f(...@) { }'
_no_name loop      'for (const @ of a) { }'
_no_name shorthand 'o = { @ };'
_no_name label     '@: for (;;) { }'
_no_name property  'class C { constructor(private @) { } }'
[ "$nr" -eq 13 ] || bad "R: $nr places (13)"

if [ "$fail" -ne 0 ]; then echo "FAIL $G ($fail failed, $pass passed)"; exit 1; fi
echo "PASS $G: $pass rows — $n fixture(s) byte for byte; $nb refusals by their line; $nw keywords in 23 places, $nc contextual words in 27; $nf filed rows; $nn single shapes, $nj of JSX, reserved words in $nr places, $nt of the members of a type"
exit 0
