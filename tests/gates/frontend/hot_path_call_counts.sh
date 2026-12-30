#!/bin/sh
# hot_path_call_counts.sh — 6.7.18 (the optimization review). The compiler's hottest paths make the calls they
# should, COUNTED rather than timed: the tree's compiler is built in the execution-coverage mode (CYRIUS_COVERAGE=1,
# every fn body counts its entries) and run on fixed generated programs, and each row bounds one count against the
# size of its input. A count is deterministic — no box load, no best-of-N — so a row reads the same on every run.
#
# HOW THE ROWS WERE FOUND (the field note `a_per_name_check_must_ask_its_cheap_question_first_v6717`): a sampling
# profile of a self-compile (gdb, the frame chain at every 2 ms, mapped through CYRIUS_SYMS) and the coverage counts
# of the same compile at two input sizes. 6.7.17's self-compile spent a quarter of its samples inside one-line
# accessors.
#
# ROWS
#   A  the token-stream and state accessors read their cells directly (load64 / store64), not through L64 / S64:
#      PEEKT made eight calls (GTI twice, GTCNT, TOKTYP, and an L64 under each) and each L64 frame saves five
#      registers. A self-compile made 108 M L64 calls (25 M after); this row's 3,000-statement fn, 141 per lexed
#      token (10.8 after). Bound: under 24 L64 calls per token (ADDTOK). src/common/util.cyr, backend/common/tokens.cyr.
#   A2 (6.7.20) the token writer (ADDTOK) stores its cells with store64 / load64, not through STLINE / STCNT /
#      GCLINE / GTCNT / two S64, and LEXID no longer re-asks `_cc_tab_init` per identifier (LEX fills the table):
#      row A's program — the parent 18,028 STLINE + 18,029 STCNT + 6,010 `_cc_tab_init` calls for 18,028 tokens; the
#      tree 0 + 1 + 1. Bound: the three under one per 100 tokens. And LEX / PP_LEXST_AT ask LEXATTRWORD only for a
#      `#` followed by a-z (its own first test, inline): row N's 4,001 lines of `# ...` comments — the parent 24,002
#      calls, the tree 0. Bound: under one per 10 lines. src/frontend/lex/lex.cyr, pp/directive.cyr.
#   EM (6.7.20) the emit hot path makes no accessor calls: EB / E2 / E3 / E8 (src/backend/x86/emit.cyr; aarch64's EB /
#      EW, cx's EB / CX_EMIT) read and write the code cursor's cell with one grow check, not a GCP + SCP pair per
#      byte; `_IR_REC0` / `_IR_REC1` / `_IR_REC` and the emitters that ask the IR mode read `_ir_enabled`
#      (src/common/ir.cyr), not an IR_ENABLED call each; and every fn in src/common/util.cyr reads and writes its
#      cells with load64 / store64, not L64 / S64. Row A's program: the parent 77,858 SCP calls for 74,869
#      byte-emitter calls, 27,041 IR_ENABLED for 15,018 IR records, 156,526 L64 + S64 for 18,028 tokens; the tree
#      9,007 for 56,818, 3, and 36,383. Bound: SCP under a quarter of the byte-emitter calls, IR_ENABLED under a
#      tenth of the IR records, L64 + S64 under 4 per token.
#   R  (6.7.20) an entry with no `#ref "` skips PP_REF_PASS's walk (`_pp_ref_any`, src/frontend/lex/pp/pass.cyr):
#      the pass stepped the whole entry — PP_LEXST and PP_LEXST_INSTR per byte, ISREF per line — into a copy it then
#      discarded. Row N's entry (148,696 bytes, 4,001 lines): the parent 4,002 ISREF and 178,698 PP_LEXST_INSTR
#      calls; the tree 1 and 30,002. Bound: ISREF under one per 10 lines, PP_LEXST_INSTR under one per 4 bytes.
#   R2 (6.7.20) an entry that holds a `#ref "` is walked as the line passes walk theirs: the machine skipped for a
#      byte that cannot move it, a run inside a line copied whole (`_pp_run` / `_pp_copy`). Row N's entry with a
#      `#ref "r.toml"` line in front, against row N's: the parent added 148,696 PP_LEXST_INSTR calls (one per byte)
#      and 3 `_pp_copy`; the tree 8,000 and 6,004. Bound: under one PP_LEXST_INSTR per 10 bytes, at least one
#      `_pp_copy` per line. src/frontend/lex/pp/pass.cyr.
#   M  (6.7.20) `_pp_mod_scan` (src/frontend/lex/pp/include.cyr), which looks for the cbt prelude's `#@module` /
#      `#@srcline` lines and on a raw entry walks every line of it on every compile, walks a line the same way.
#      Row N's entry against itself with a `#@srcline` line in front (the scan stops there): the parent's
#      difference was 148,692 PP_LEXST calls and no `_pp_run`; the tree's 7,996 and 6,000. Bound: under one
#      PP_LEXST per 10 bytes, at least one `_pp_run` per line.
#   B, X, H, V, Y, Z (6.7.20) the other text walks with the same per-byte machine, met fixing R2 / M — each skips the
#      machine for a byte that cannot move it, and steps a run where nothing else is asked per byte:
#      B  `_bnd_scan` (src/frontend/lex/pp/preprocess.cyr), on an entry that holds `#bounds`: row N's entry with
#         `#bounds` in front (CYRIUS_BOUNDS=0) against row N's — with `_bnd_entry_start`'s `_pp_mod_scan` — the parent
#         156,708 PP_LEXST calls and 6,005 `_pp_run`, the tree 16,004 and 12,007. Bound: under one PP_LEXST per 8
#         bytes, at least two `_pp_run` per line.
#      X  PP_MACRO_PASS (pass.cyr), on a unit with a function-like `#define`: the machine (guarded only — no run: a
#         macro's name may start at any byte), and PP_MACRO_START asked only for an A-Z byte (its own first test).
#         Row N's entry, which has no capital letter, with `#define F(a) a` in front: the parent 148,721 PP_LEXST and
#         148,717 PP_MACRO_START calls, the tree 8,006 and 0. Bound: under one PP_LEXST per 10 bytes, under one
#         PP_MACRO_START per 10 lines.
#      H  PP_IS_HOST_ONLY (include.cyr), the first 4,096 bytes of each file the entry includes: row P's file included
#         by the entry against the same file through a one-line file — the parent 4,059 PP_LEXST calls, the tree 163.
#         Bound: under 1,024.
#      V  PP_PARSE_STRUCT_DEF's copy of a `#derive`d struct (derive.cyr; guarded only — a brace is counted at its
#         byte): a struct of 2,000 comment lines with and without `#derive(accessors)` — the parent 101,028, the
#         tree 115. Bound: under one PP_LEXST per 10 bytes.
#      Y  `_esx_rg_scan` (src/backend/aarch64/emit.cyr), the aarch64 compiler's walk to each syscall site: the cross
#         compiler in the coverage mode on row N's entry against the x86 compiler — the parent 148,713 PP_LEXST and
#         0 `_pp_run`, the tree 8,002 and 6,002.
#      Z  PP_A64_NATIVE_AT (directive.cyr), asked from 0 for a raw syscall literal the aarch64 table renumbers: row
#         N's entry with `syscall(102)` before its exit — the parent 148,731 and 3, the tree 8,002 and 6,006.
#         Y and Z: under one PP_LEXST per 10 bytes, at least one `_pp_run` per line.
#   P  the preprocessor's walks over included text: PP_IFDEF_PASS skips blanks (PP_SKIP_WS) only at a line start,
#      not from every byte, and it and PP_NEUT_FMARK advance the lexical machine (PP_LEXST) only for a byte that can
#      move it (`"` `#` `'` in code, the newline in a comment — directive.cyr above PP_LEXST_INSTR). A self-compile
#      called PP_SKIP_WS 7.6 M and PP_LEXST 13.6 M times for its 7.5 M walked bytes. This row's included file of
#      4,000 lines of code and comments: under 2 PP_SKIP_WS calls per line and under 1 PP_LEXST call per 4 bytes
#      (the parent: one PP_SKIP_WS per byte, two PP_LEXST per byte). src/frontend/lex/pp/pass.cyr, directive.cyr.
#   P2 (6.7.20) the same file: inside a line, PP_IFDEF_PASS and PP_PASS copy the run of bytes that cannot move the
#      machine as one `_pp_copy` (`_pp_run`: in code to the next LF / `"` / `#` / `'`, in a comment to the LF), and
#      PP_NEUT_FMARK steps over a comment to its LF or next `#` in one `_pp_eol_hash` — not a trip round the byte
#      loop per byte (6.7.18 declined this fast path for want of a count: this is it). The parent: 2 `_pp_copy`
#      calls (the pass's buffer copies) and no `_pp_eol_hash`; the tree 6,007 and 4,000. Bound: `_pp_copy` at least
#      one call per included line and under four, `_pp_eol_hash` at least one per comment (one per line here).
#   P3 (6.7.20) the same file: a line start runs the directive chain (ISDEFINE, `_bnd_inc_line`, the conditionals,
#      `#derive`, ISREF, the include) only when its first bytes can start a directive (`_pp_dir_gate`,
#      src/frontend/lex/pp/pass.cyr: `include` at column 0, or `#` then d / b / i / e / r / @) — a comment or a
#      line of code made ~15 predicate calls. The parent: 4,006 ISDEFINE + 4,004 `_bnd_inc_line` + 4,006 ISREF
#      calls for the 4,000 lines; the tree 4 + 3 + 5. Bound: the three under one per 10 lines — and on row N's entry
#      of 4,001 lines, PP_PASS's chain and PP_IFDEF_PASS's over the same lines (ISDEFINE + ISIFDEF): the parent
#      16,006, the tree 2.
#   S  a struct name is looked up through FINDSTRUCT's name index (FNV-1a chains, parse/types/struct.cyr), not
#      compared with every registered struct: N struct declarations and a fn of each (`p: *SK`, `p.a`) cost STREQ
#      calls O(N^2) — the parent: 1,836,928 at 450 structs, 7,319,002 at 900 (3.98x). Bound: 900 structs under
#      3x the STREQ calls of 450 (the tree: 17,753 -> 38,117, 2.14x; 6.7.20, row K's interned test: 8,278 ->
#      19,190, 2.31x); the 900-struct program exits 42. A count ratio, not a timing one: under the 1,024-struct
#      cap the quadratic part hides under the linear work in wall time (44 -> 119 ms, 2.7x).
#   L  FINDLOCAL's backward walk over a fn's local slots compares a masked first word, not a STREQ call per slot:
#      a slot holding the offset asked for is the name (identifiers are interned), a differing masked word is not,
#      and a matching one is the name when it is under 8 bytes (its NUL was compared). 2,000 locals in one fn
#      (each `var` asks whether its name is taken): the parent 1,999,011 STREQ calls, the tree 9. Bound: under 10
#      STREQ calls per local. src/frontend/parse/fn/table.cyr. (6.7.20: the walk is `_fl_walk`, the fallback; row L2.)
#   L2 (6.7.20) FINDLOCAL reads one chain of an index of the slots' names (FNV-1a, `_lnx_*`, kept by SLNAME — every
#      write of a slot's name goes through it), not every slot below GFLC: the walk was O(locals) per lookup, so N
#      locals in one fn cost O(N^2) — each `var`'s duplicate check walks them all, each read of an old name walks
#      past the newer ones. N struct-literal locals `local_value_K` (names sharing their first 8 bytes, so the walk
#      paid a STREQ at every live slot) and a read of each: the parent 506,510 STREQ calls at 1,000, 2,013,010 at
#      2,000 (3.97x; 4,000 typed locals 692 ms, 4,000 struct literals 474 ms); the tree 7,018 -> 14,178 (2.02x; 57 and
#      57 ms). Bound: 2,000 under 3x the STREQ calls of 1,000; the fixture takes the path — at least one SLNAME
#      call per local (each is a slot named in the one fn) and 4 FINDLOCAL calls per local (the lookups its line is
#      made of: the `var`'s duplicate check and the reads of `local_total`, twice, and `local_value_K`); the
#      program exits 152. (The floor was 23 FINDLOCAL calls per local, the count pdecl measured, until 6.7.20's
#      w3cx lane: pexpr's S-TPAIR stopped the pair-callee lookahead before every factor — one FINDLOCAL per local —
#      so the merged tree's 44,003 read RED as "no longer takes the path" while the index answered every lookup.
#      What the old floor did catch, a fixture of one local read 2,000 times (30,003 FINDLOCAL calls) or of 2,000
#      globals (42,003), SLNAME's count catches: 1 each.)
#   SP (6.7.20) SCOPE_POP (util.cyr) kills a scope's locals from a bitmap of the slots it can change (`_ldx_*`,
#      parse/fn/table.cyr: a name other than -1 and a depth other than 0, kept by SLNAME and SLDEP), not a walk over
#      every slot below GFLC per `}`: N blocks in a fn of N locals cost O(N^2) GLDEP calls. `var aK = K; { var bK =
#      aK; s = s + bK; }` x N: the parent 1,002,000 GLDEP calls at 1,000, 4,004,000 at 2,000 (4.00x; 4,000 blocks
#      350 ms over the name index, 177 ms after); the tree 1,000 -> 2,000 (one per pop). Bound: 2,000 under 3x the
#      GLDEP calls of 1,000; the program exits 152.
#   G  a closure or generic instance parsed inside a fn snapshots the fn's n local slots (four tables) and puts
#      them back after (`_cl_save_locals` / `_cl_restore_locals`, parse/expr/closure.cyr) with word loops, not an
#      L64 and an S64 call per word: 100 struct instances of `id<T>` in a fn of 1,000 locals made 1,918,276 L64 +
#      S64 calls (the tree 156,376). Bound: under 600,000; the program exits 86.
#   T  a trait impl is found by its type name through an index (FNV-1a chains, parse/fn/traits.cyr), not a walk of
#      every impl: `_tr_providers` (each impl method's prefix) and FINDFN's miss path (`_tr_fb_qual` / `_tr_fb_ambig`,
#      every name that is not a fn) each walked all N impls, testing a prefix (`_tr_pfx`) per impl — the parent:
#      160,800 `_tr_pfx` calls at 200 impls, 641,600 at 400 (3.99x). Bound: 400 impls under 3x the `_tr_pfx` calls
#      of 200 (the tree: 2,000 -> 4,096, 2.05x); the 400-impl program exits 72.
#   T2 the same programs: pass 1's re-read of a signature named a struct declared after it by scanning every struct
#      slot from its own (`_psig_late_name`, parse/fn/def.cyr); FINDSTRUCT's index answers it. The parent: 87,211
#      STREQ calls at 200 impls, 334,603 at 400 (3.84x; the gate reads 383%). Bound: under 3x (the tree: 8,208 ->
#      16,624, 2.03x; 6.7.20, row K's interned test: 5,601 -> 11,393, 2.03x).
#   F  a fn looked up by a C-string name (`_FINDFN_CSTR`: every slice index's `_slice_bounds_trap`, every `&x` first
#      argument's `<name>_ptr` sibling, every `await`, every closure's `alloc`) goes through the fn name hash, not a
#      walk of the whole fn table: 2,000 fns each called once as `fK(&p)` cost O(N^2) — the walk read each fn's name
#      through L64, so the parent made 5,305,335 L64 calls (80 per lexed token), the tree 1,301,335 (19). Bound:
#      under 40 L64 calls per token; the program exits 8. util.cyr.
#   C  the lexer classifies a byte by table (`_cc_tab`, filled once from CCLASS), not a CCLASS call per byte
#      stepped over and an ISALNUM -> CCLASS pair per identifier byte: row A's program (52,965 bytes) made 57,093
#      CCLASS + 12,040 ISALNUM calls; the tree 258 (the table's fill and the odd caller). Bound: under one call
#      per 10 source bytes. src/frontend/lex/lex.cyr.
#   T3 row T's program at 800 impls: each impl looks its record up by its `impl` token twice (`_ti_by_ti`: its
#      prescan, its parse), and that was a scan of every impl reading each token through L64 — O(N^2). It bisects
#      the tokens, which `_tr_prepass` records ascending (checked there). The parent: 1,290,255 L64 calls against
#      1,041,571 TOKTYP calls (1.24x); the tree 649,455 (0.62x). Bound: L64 under 0.9x TOKTYP.
#   D  a generic fn's T-typed stores are each checked for a big struct value (`_gs_sval_big`, 6.7.17's D106): it
#      found the stored name's declaration by walking back over the unit (`_tok_name_decl`) and then walked forward
#      for a rebinding (`_gs_rebound`), so a body of N such stores cost O(N^2) token reads. `_tok_name_decl` reuses
#      its last walk (parse/pair_scan.cyr) and the rebinding walk runs only for a name the fn rebinds (`_rbn_has`).
#      `fn g<T>(x: T): T { var vK: T = x; .. }`: the parent read 4,417,792 tokens at 500 stores, 17,334,792 at
#      1,000 (3.92x; 1,866 ms at 4,000); the tree 162,813 -> 324,813 (1.99x). Bound: 1,000 stores under 3x the
#      TOKTYP calls of 500; the program exits 7.
#   W  `_arr_fn_tparam` (parse/decl/array.cyr) — is a name no scope resolves a type parameter of the enclosing
#      generic fn? — walked back to the nearest `fn` and scanned that fn's body to its end, per call: N such names
#      in one body read O(N x body) tokens. Row T's program past the 1,024-struct cap (each later `Q` unresolved,
#      in `main` and in each impl): the parent read 18,812,533 TOKTYP at 1,200 impls, 72,744,133 at 1,600 (3.87x;
#      5,000: 8 s); the tree 1,776,717 -> 2,354,317 (1.33x; 5,000: 1.3 s) — one forward walk whose cursor the next
#      query advances. Bound: 1,600 under 2x the TOKTYP calls of 1,200; both refused with the cap's error and the
#      same diagnostics as the walk gives (the corpus and the cap programs, byte-identical at the change).
#   TE (6.7.20) `_tok_enclosing_fn` (parse/types/tuple.cyr) — the fn whose signature or body holds a tuple type, an
#      un-annotated tuple literal, a tuple return or a `dyn` (refused in a generic fn, R4 / T11) — walked back to the
#      nearest `fn` and over that fn's whole body per question: N of them in one body read O(N x body) tokens, and a
#      tuple global after the fn walked back to it and over its body too. One fn of N `var tK: (i64, i64) = (K, 2);
#      var wK = (K, 3); var oK: dyn Sh = &q;` with N tuple globals after it: the parent read 84,344,204 TOKTYP at
#      500, 334,936,454 at 1,000 (3.97x; 4,000 tuple locals alone: 3.6 s); the tree 1,173,501 -> 2,345,001 (2.00x) —
#      one region memo (the fn token, its signature's end, its body's `}`) that the next question extends. Bound:
#      1,000 under 3x the TOKTYP calls of 500, at least 4 questions per K; the program exits 204.
#   DG a `#deprecated` global warns once per site (`_dep_seen`, parse/fn/call.cyr), and every reference of it asks —
#      re-resolutions included: the memory was a list scanned whole per question, so N reads cost O(N^2) — the
#      parent: 499,511 vec_get calls at 1,000 reads, 1,999,011 at 2,000 (4.00x; a const read 20,000 times compiled in
#      2.7 s against 0.4 s for its twin); the tree 11 -> 11. It is a per-token mark now (a second key at one token
#      takes the list). One
#      `#deprecated var DQ` read N times in one fn: bound 2,000 reads under 3x the vec_get calls of 1,000, one
#      warning per read; the program exits 208.
#   E  (6.7.20) READFILE reads its include-policy switches (CYRIUS_ALLOW_PARENT_INCLUDES / _ABSOLUTE_INCLUDES) once
#      per compile, not on every include: each `_read_env` scans the whole environment, and a self-compile made 240
#      of them, 198 for READFILE's two per include. One include against 40: the parent 40 -> 118 `_read_env` calls
#      (two per include); the tree 40 -> 40. Bound: 40 includes under 4 calls more than 1. src/frontend/lex/readfile.cyr.
#   E2 (6.7.20) `_read_env` scans the environment inline, not through a `_re_step` call per byte: every name asked
#      cost a call per environ byte. One include compiled under `env -i` with and without a 30,000-byte variable:
#      the parent's fn entries grew by 1,200,202 (40 per added byte — 39 scans and the store-slot home scan's one);
#      the tree's by 30,007. Bound: under 2 entries per added byte (the home scan, `_env_scan_homes`, keeps its
#      one). src/backend/common/env.cyr.
#   N  (6.7.20) a comment and a line are stepped over a word at a time (`_lex_eol`, src/frontend/lex/filemap.cyr: an
#      LF found by a has-zero test over 8 bytes), not a byte at a time: LEX's comment arm, and FM_BUILD's marker
#      walk, which goes from line start to line start, so FM_ATBOL (the marker's line-start test) is asked once per
#      line that starts with `#`, not at every `#` byte. 4,000 lines, each with four `#` (half are comments): the
#      parent 14,001 FM_ATBOL calls and no `_lex_eol`; the tree 2,001 and 8,003. Bound: FM_ATBOL under one per
#      line, `_lex_eol` at least one per line.
#   I  (6.7.20) PARSE_INTRIN (src/frontend/parse/expr/intrin.cyr), asked for every term and every factor, returns
#      before `_PARSE_INTRIN_IMPL`'s ~50 token tests (and its `_bx_factor_tok` call) for a token below 62, the first
#      token that chain dispatches: a self-compile made 411,476 `_PARSE_INTRIN_IMPL` calls and dispatched none; the
#      tree 0. Row A's program (no intrinsic): bound 0 `_PARSE_INTRIN_IMPL` calls, at least 3,000 PARSE_INTRIN. And
#      the floor holds by construction, read from the source: every `ptyp` comparison in `_PARSE_INTRIN_IMPL` and
#      every `t` comparison in `_bx_factor_tok` names a token at or above PARSE_INTRIN's `if (ptyp < N)` floor — a
#      new intrinsic below it would be skipped silently, so the row goes RED on it instead.
#   Q  (6.7.20) a term asks whether its call returns a `: stack` pair (`_callee_returns_pair_at`: `_pair_unwrap`,
#      `_pair_call_fn`, `_mcall_open`, `_mco_hgate`, ...) only when a postfix `?` follows the factor, the one arm that
#      reads the answer (src/frontend/parse/expr/term.cyr): a self-compile made 247,925 calls, 42,811 after; fn
#      entries 126,437,252 -> 121,353,726. Row A's program (6,006 terms, no `?`; each statement's assignment asks
#      once, `_refuse_lossy_pair`): the parent 9,008 calls, the tree 3,002. Bound: under 0.75 per PARSE_TERM.
#   K  (6.7.20) a hash probe whose slot holds the very name offset it asks for answers without STREQ (identifiers are
#      interned): FINDFN, `_findfn_scoped`, FINDSTRUCT's chain, `_nm_probe` (src/frontend/parse/types/lookup.cyr above
#      STREQ). A self-compile made 387,217 STREQ calls, 89,863 after. 3,000 statements `s = s + g(G) + sizeof(P);`
#      (48,019 probes: FINDFN, `_nm_probe` for G, FINDSTRUCT for P): the parent 36,009 STREQ calls, the tree 3,003.
#      Bound: under three for two statements, for each site without its test makes one more a statement; the program exits 96. (It was one
#      for 10 probes: 6.8.7 asks 18,000 probes less, a scalar's assignment no longer what its source points at, and the 3,003 went over.)
#   PS (6.7.20) pass 1's signature prescan (`_prescan_fn_sig`, src/frontend/parse/fn/sig.cyr) finds each fn's body
#      once and walks it once: `_prescan_ret_single` and `_prescan_ret_arity` each found the body (`_tok_body_open`,
#      `_tok_skip_block`) and walked it, and `_prescan_skip_fn` then stepped the same tokens again with PEEKT / STI to
#      put pass 1's cursor past the body. One walk answers both (`_prescan_ret_walk`), and the skip lands past the body
#      found when its walk provably would (`_psk_lands`). A self-compile's fn entries 120,627,146 -> 117,559,989. 1,000
#      fns of 13 statements: the parent 3,003 `_tok_body_open` + 2,002 `_tok_skip_block` calls for 1,001 prescans and
#      305,097 STI calls for 99,028 tokens (3.08 per token); the tree 2,002 + 1,001 and 214,084 (2.16). Bound: the two
#      under 4 per prescan, STI under 2.6 per token; the program exits 91.
#   BT (6.7.20) a fn definition reads its body's `asm` and `defer` / `secret var` tokens in one walk (`_body_toks`,
#      src/frontend/parse/fn/impl.cyr, from `_fn_has_inline_asm`; `_fn_body_defer` hands the defer bit to the body's
#      `{`), not one walk each (`_body_has_tok`, twice per fn); and pass 1's `_dl_inner_fill` asks `_dl_kind` only for a
#      token at or above 40 (every kind token is). A self-compile: 10,820 body walks -> 5,410, `_dl_kind` 553,708 ->
#      94,246; fn entries 117,559,933 -> 116,412,645. Row PS's program: the parent 2,002 `_body_has_tok` calls for
#      1,001 definitions and 94,019 `_dl_kind` calls for 99,028 tokens; the tree 1,001 `_body_toks` and 13,005. Bound:
#      body walks under 1.5 per definition, `_dl_kind` under 0.3 per token.
#   DL (6.7.20) the x86 length decoder (src/backend/x86/decode.cyr) answers a one-byte opcode after at most one REX
#      from its class table (`_dlt`, filled once) and sends the rest to `_DECODE_LEN_SLOW`; its class tells
#      RA_SCAN_LOOPS whether `_cf_jump_target` need be asked. 200 fns with a loop over three locals (each fn's
#      register picker scans its loops): the parent 12,614 DECODE_LEN calls, every one the ~80-compare chain,
#      and 10,000 `_cf_jump_target` calls; the tree 602 `_DECODE_LEN_SLOW` and 800 `_cf_jump_target`. Bound:
#      each under a quarter of DECODE_LEN, the table filled once; the program exits 184.
#   JF (6.8.5) CYRIUS_IR=3 finds where a forward jump lands from the jump's own basic block on (`ir_build_edges`,
#      src/common/ir.cyr): it searched from the fn's first block, so N jumps in one fn walked the ones before them. N calls
#      of an #inline fn with two branches: the parent 2,041,588 IR_NODE_A1 calls at 500, 8,083,088 at 1,000 (3.96x;
#      5,000 calls compiled in 1.3 s, the tree 53 ms); the tree 43,587 -> 87,087 (2.00x). Bound: 1,000 under 3x the
#      calls of 500, at least one for each jump; the program exits 114.
#   IN (6.8.2) the 47 accessors with `#inline` (IN_FNS below) are replayed at the call, not called. The counts above
#      cannot see it: a replay adds one to its fn's counter as a call does, so each count is the same with the marks and
#      without. The row reads the compiler's own image: every direct call or jump (opcode e8 or e9) whose target is the
#      first byte of a marked fn. Without the marks 12,219 of them (TOKTYP 2,720, GTI 2,217); the tree 65 (S64 27,
#      TOKTYP 7: an argument that a replay does not take, or a replay nested too deep). The source without the marks
#      went from 6,088 M instructions to 5,200 M, for 6 % more bytes (with them, a self-compile, 5,675 M). Bound: each marked fn under 64 calls, and each fn of the list
#      marked, since most of them never had 64 call sites. To earn a mark a fn must save over 1 M instructions of a
#      self-compile and over 900 for each byte of .text that it adds; one that no longer does loses the mark and its
#      place in the list. PEEKT is kept under that bar: 810 a byte, but 76 M instructions in all.
#
# MUTATION PROOF (6.7.18, on a scratch copy of src/ with CYCC= its cycc): TOKTYP and PEEKT through L64 / GTI again
# -> RED on A (64 per token); the compiler before the fix (6.7.17's accessors) -> RED on A (141 per token).
# P: the parent of its fix -> RED (180,782 PP_SKIP_WS calls for the 4,000 lines); PP_IFDEF_PASS's `dip` from every
# byte again -> RED (the same count); PP_NEUT_FMARK's skip removed -> RED on the PP_LEXST bound (192,886 calls for
# 180,670 bytes, bound 45,167; the tree reads 4,031 and 20,181).
# S: the parent of its fix -> RED (398%); FINDSTRUCT scanning the table before its chain (same answer) -> RED (397%).
# L: the parent of its fix -> RED (1,999,011 STREQ calls); FINDLOCAL's word test skipped (every non-identical slot
# to STREQ, same answer) -> RED.
# L2 (6.7.20): the parent of its fix -> RED (397%); FINDLOCAL taking the walk every time (`_fl_walk` first, the same
# answers) -> RED (397%). Its floor (6.7.20, w3cx): the 2,000 fixture as one local read 2,000 times -> RED (1 SLNAME,
# 30,003 FINDLOCAL calls); as 2,000 globals -> RED (1 SLNAME, 42,003); the wave-2 integration's tree (f1864725b, 44,003
# FINDLOCAL calls after pexpr's S-TPAIR) -> GREEN, which the 23-per-local floor read RED.
# SP (6.7.20): the parent of its fix -> RED (399%); `_ldx_pop` asking every slot again (each word read as all ones,
# the same kills) -> RED (399%).
# G: the parent of its fix -> RED (1,918,276 calls); `_cl_save_locals` copying through L64 / S64 again -> RED.
# T: the parent of its fix -> RED (399%); `_tix_cands` handing back every impl below `_ti_n` (the walk's list, the
# same answers) -> RED.
# T2: the parent of its fix -> RED (383%); `_tr_providers` walking every impl again (same answer) -> RED.
# F: the parent of its fix -> RED (80 per token); `_FINDFN_CSTR` taking its walk again (the hash skipped) -> RED.
# C: the parent of its fix -> RED (69,133 calls); LEX asking CCLASS per byte again (LEXID by table) -> RED.
# T3: the parent of its fix -> RED (1.24x); `_tr_prepass` leaving `_ti_asc` 0 (the scan always) -> RED.
# W: the parent of its fix -> RED (386%); the cursor restarted on every query (`_aft_p = 0 - 1` first, the same
# answers) -> RED.
# D: the parent of its fix -> RED (392%); `_tok_name_decl` never reusing its walk -> RED; `_gs_sval_big` without
# the `_rbn_has` filter -> RED.
# TE (6.7.20): the parent of its fix -> RED (397%); `_tef_near` walking from `ti` every time (the memo's extent
# never used, the same answers) -> RED (397%).
# DG (6.7.20): the parent of its fix -> RED (400%); `_dep_seen` straight to its list (the mark skipped, the same
# answers) -> RED (400%).
# E (6.7.20): the parent of its fix (READFILE reading both switches per include) -> RED (40 -> 118).
# E2 (6.7.20): the parent of its fix (`_read_env` calling `_re_step` per byte) -> RED (40 per byte).
# P2 (6.7.20): the parent of its fix -> RED (2 `_pp_copy` calls for 4,000 lines); the runs cut to one byte (a
# `_pp_copy` per byte) -> RED on the upper bound.
# P3 (6.7.20): the parent of its fix -> RED (12,016 calls for the included 4,000 lines; 16,006 for the entry).
# R (6.7.20): the parent of its fix -> RED (4,002 ISREF, 178,698 PP_LEXST_INSTR).
# A2 (6.7.20): the parent of its fix -> RED (42,067 calls for 18,028 tokens; 24,002 LEXATTRWORD calls on row N's).
# N (6.7.20): the parent of its fix -> RED (14,001 FM_ATBOL calls for 4,001 lines; no `_lex_eol`).
# I (6.7.20): the parent of its fix -> RED (3,000+ `_PARSE_INTRIN_IMPL` calls on row A's program); an arm
# `if (ptyp == 61)` added to `_PARSE_INTRIN_IMPL` -> RED (the source floor).
# Q (6.7.20): the parent of its fix -> RED (9,008 `_callee_returns_pair_at` calls for 6,006 terms).
# K (6.7.20): the parent of its fix -> RED (36,009 STREQ calls for 48,019 probes); each probe site's `a == b` test
# removed alone -> RED (FINDFN, `_nm_probe`, FINDSTRUCT).
# mutant: global_probe_compares src/frontend/parse/types/lookup.cyr _nm_probe "en == noff || " => "" -> "[K]"
# mutant: struct_probe_compares src/frontend/parse/types/struct.cyr FINDSTRUCT "en == noff || " => "" -> "[K]"
# PS (6.7.20): the parent of its fix -> RED (5 per prescan; its 3.08 STI per token is over that bound too); `_psk_lands` 0
# (the skip walks again, same cursor) -> RED on STI.
# BT (6.7.20): the parent of its fix -> RED (2 body walks per definition; 0.95 `_dl_kind` per token); the defer site
# scanning again (`_fn_body_defer` never taking the bit) -> RED; the `k >= 40` test removed -> RED.
# R2 / M (6.7.20, the lane review): the parent of the fix -> RED on both (148,696 PP_LEXST_INSTR and 3 `_pp_copy`;
# 148,692 PP_LEXST and -1 `_pp_run`); PP_REF_PASS's run copy removed (the guard kept) -> RED on R2 (`_pp_copy`);
# `_pp_mod_scan`'s run step removed (the guard kept) -> RED on M (`_pp_run`).
# B / X / H / V / Y / Z (6.7.20): the parent of the fix -> RED on all six (the counts in the rows above); each run
# step removed with its guard kept -> RED on its row's `_pp_run` bound (B 6,005, Y 0, Z 4); PP_MACRO_START asked at
# every byte again -> RED on X (148,717 calls).
# EM (6.7.20): the parent of its fix -> RED (77,858 SCP / 74,869; 27,041 IR_ENABLED / 15,018; 156,526 L64 + S64);
# EB through GCP / SCP again -> RED; `_IR_REC*` through IR_ENABLED again -> RED; util.cyr through L64 / S64 again ->
# RED.
# DL (6.7.20): the parent of its fix -> RED (the table filled 0 times, 10,000 `_cf_jump_target` calls); DECODE_LEN
# straight to `_DECODE_LEN_SLOW` (the table filled, never read) -> RED (12,614 slow calls).
# JF (6.8.5), re-run too: the search from the fn's first block again, of a conditional jump and of the other kind.
# mutant: cond_from_fn_start src/common/ir.cyr ir_build_edges "                    var target_bb = _ir_find_bb_for_patch_at(S, patch_off, bi);\n                    if (target_bb >= 0) {\n                        var fall_bb" => "                    var target_bb = _ir_find_bb_for_patch_at(S, patch_off, fn_lo);\n                    if (target_bb >= 0) {\n                        var fall_bb" -> "[JF]: 1,000 calls"
# mutant: jump_from_fn_start src/common/ir.cyr ir_build_edges "                    var target_bb = _ir_find_bb_for_patch_at(S, patch_off, bi);\n                    if (target_bb >= 0) {\n                        ir_bb_set_succ" => "                    var target_bb = _ir_find_bb_for_patch_at(S, patch_off, fn_lo);\n                    if (target_bb >= 0) {\n                        ir_bb_set_succ" -> "[JF]: 1,000 calls"
# IN (6.8.2), re-run by programs/dev/mutate.cyr: the mark of the most-called fn removed (its calls), and the mark of
# one with five call sites (the list).
# mutant: toktyp_called src/backend/common/tokens.cyr - "#inline\nfn TOKTYP(" => "fn TOKTYP(" -> "[IN]: TOKTYP is called"
# mutant: small_mark_lost src/common/util.cyr - "#inline\nfn _rd_exit(" => "fn _rd_exit(" -> "[IN]: _rd_exit has no `#inline`"
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CC=${CYCC:-"$ROOT/build/cycc"}
G=hot_path_call_counts
[ -x "$CC" ] || { echo "FAIL: $G: $CC missing"; exit 1; }
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
unset CYRIUS_BOUNDS CYRIUS_POISON CYRIUS_DCE
FAIL=0

# The instrumented compiler appends one block per run to the file named when IT was compiled.
(cd "$ROOT" && CYRIUS_COVERAGE=1 CYRIUS_COVERAGE_FILE="$D/cov.txt" "$CC" < src/main.cyr > "$D/cc_cov" 2> "$D/cc_cov.err")
if [ ! -s "$D/cc_cov" ]; then
    echo "FAIL: $G: the coverage-mode build of src/main.cyr produced nothing"; sed -n 1,5p "$D/cc_cov.err"; exit 1
fi
chmod +x "$D/cc_cov"

# run <program>: compile it with the instrumented compiler; the counts land in $D/cov.txt (one run's block only).
run() {
    rm -f "$D/cov.txt"
    crc=0; "$D/cc_cov" < "$1" > "$D/prog" 2> "$D/prog.err" || crc=$?
    if [ ! -s "$D/cov.txt" ]; then echo "FAIL: $G: no coverage block for $1"; sed -n 1,5p "$D/prog.err"; FAIL=1; return 1; fi
    if [ "$crc" -ne 0 ]; then echo "FAIL: $G: $1 did not compile (rc $crc)"; sed -n 1,5p "$D/prog.err"; FAIL=1; return 1; fi
    return 0
}
# count <fn name>: its entries in the last run.
count() { awk -v n="$1" '$3 == n { s += $1 } END { print s + 0 }' "$D/cov.txt"; }

# ── A: the accessors make no calls ───────────────────────────────────────────────────────────────────────────
awk 'BEGIN { print "fn main(): i64 {"; print "    var s = 0;"
             for (i = 0; i < 3000; i++) printf "    s = s + %d;\n", i
             print "    return s & 255;"; print "}"; print "syscall(60, main());" }' > "$D/a.cyr"
if run "$D/a.cyr"; then
    L=$(count L64); T=$(count ADDTOK)
    if [ "$T" -lt 15000 ]; then echo "FAIL: $G [A]: only $T tokens counted (ADDTOK) — the fixture or the count broke"; FAIL=1
    elif [ "$L" -ge $((T * 24)) ]; then echo "FAIL: $G [A]: $L L64 calls for $T tokens ($((L / T)) per token; bound 24, 6.7.17 read 141)"; FAIL=1
    else echo "  ok [A] $L L64 calls for $T tokens ($((L / T)) per token, bound 24)"; fi
    K=$(( $(count CCLASS) + $(count ISALNUM) )); AB=$(wc -c < "$D/a.cyr" | tr -d ' ')
    if [ "$K" -ge $((AB / 10)) ]; then echo "FAIL: $G [C]: $K CCLASS + ISALNUM calls for $AB source bytes (bound $((AB / 10)))"; FAIL=1
    else echo "  ok [C] $K CCLASS + ISALNUM calls for $AB source bytes (bound $((AB / 10)))"; fi
    K2=$(( $(count STLINE) + $(count STCNT) + $(count _cc_tab_init) ))
    if [ "$K2" -ge $((T / 100)) ]; then echo "FAIL: $G [A2]: $K2 STLINE + STCNT + _cc_tab_init calls for $T tokens (bound $((T / 100)))"; FAIL=1
    else echo "  ok [A2] $K2 STLINE + STCNT + _cc_tab_init calls for $T tokens (bound $((T / 100)))"; fi
    PI=$(count PARSE_INTRIN); PII=$(count _PARSE_INTRIN_IMPL)   # I
    if [ "$PI" -lt 3000 ]; then echo "FAIL: $G [I]: only $PI PARSE_INTRIN calls — the fixture no longer takes the path"; FAIL=1
    elif [ "$PII" -ne 0 ]; then echo "FAIL: $G [I]: $PII _PARSE_INTRIN_IMPL calls for $PI PARSE_INTRIN calls on a program with no intrinsic (bound 0)"; FAIL=1
    else echo "  ok [I] $PII _PARSE_INTRIN_IMPL calls for $PI PARSE_INTRIN calls (no intrinsic; bound 0)"; fi
    QP=$(count _callee_returns_pair_at); QT=$(count PARSE_TERM)   # Q
    if [ "$QT" -lt 6000 ]; then echo "FAIL: $G [Q]: only $QT PARSE_TERM calls — the fixture no longer takes the path"; FAIL=1
    elif [ $((QP * 4)) -ge $((QT * 3)) ]; then echo "FAIL: $G [Q]: $QP _callee_returns_pair_at calls for $QT terms with no \`?\` (bound 0.75 per term)"; FAIL=1
    else echo "  ok [Q] $QP _callee_returns_pair_at calls for $QT terms with no \`?\` (bound 0.75 per term)"; fi
    EE=$(( $(count EB) + $(count E2) + $(count E3) + $(count E8) )); ES=$(count SCP)   # EM
    ER=$(( $(count _IR_REC0) + $(count _IR_REC1) + $(count _IR_REC) )); EI=$(count IR_ENABLED)
    EL=$(( L + $(count S64) ))
    if [ "$EE" -lt 10000 ] || [ "$ER" -lt 1000 ]; then echo "FAIL: $G [EM]: $EE byte-emitter / $ER IR-record calls — the fixture or the count broke"; FAIL=1
    elif [ "$ES" -ge $((EE / 4)) ] || [ "$EI" -ge $((ER / 10)) ] || [ "$EL" -ge $((T * 4)) ]; then
        echo "FAIL: $G [EM]: $ES SCP calls for $EE EB / E2 / E3 / E8 calls (bound $((EE / 4))), $EI IR_ENABLED calls for $ER _IR_REC* calls (bound $((ER / 10))), $EL L64 + S64 calls for $T tokens (bound $((T * 4)))"; FAIL=1
    else echo "  ok [EM] $ES SCP calls for $EE byte-emitter calls, $EI IR_ENABLED for $ER IR records, $EL L64 + S64 for $T tokens"; fi
fi

# ── I (source): every token the intrinsic chain dispatches is at or above PARSE_INTRIN's floor ───────────────
IS="$ROOT/src/frontend/parse/expr/intrin.cyr"
IFL=$(awk '/^fn PARSE_INTRIN\(/ { f = 1; next } /^fn / { f = 0 }
           f && match($0, /if \(ptyp < [0-9]+\) \{ return 0; \}/) { s = substr($0, RSTART, RLENGTH); sub(/\).*/, "", s); gsub(/[^0-9]/, "", s); print s; exit }' "$IS")
IMN=$(awk '/^fn _PARSE_INTRIN_IMPL\(/ { f = 1; v = "ptyp"; next } /^fn _bx_factor_tok\(/ { f = 1; v = "t"; next } /^fn / { f = 0 }
           f { l = $0; sub(/#.*/, "", l)
               while (match(l, "[^a-z_]" v " *(==|!=|>=|<=|<|>) *[0-9]+")) {
                   s = substr(l, RSTART, RLENGTH); gsub(/[^0-9]/, "", s)
                   n++; if (m == "" || s + 0 < m) m = s + 0; l = substr(l, RSTART + RLENGTH) } }
           END { print n + 0, m }' "$IS")
INN=${IMN%% *}; IMIN=${IMN#* }
if [ -z "$IFL" ]; then echo "FAIL: $G [I]: PARSE_INTRIN has no \`if (ptyp < N) { return 0; }\` floor"; FAIL=1
elif [ "$INN" -lt 40 ] || [ -z "$IMIN" ]; then echo "FAIL: $G [I]: read only $INN token tests from _PARSE_INTRIN_IMPL / _bx_factor_tok — the reader broke"; FAIL=1
elif [ "$IMIN" -lt "$IFL" ]; then echo "FAIL: $G [I]: _PARSE_INTRIN_IMPL / _bx_factor_tok test token $IMIN, below PARSE_INTRIN's floor $IFL (that intrinsic is never dispatched)"; FAIL=1
else echo "  ok [I] $INN token tests in _PARSE_INTRIN_IMPL / _bx_factor_tok, the lowest $IMIN, at or above the floor $IFL"; fi

# ── N: comments and lines stepped over a word at a time ──────────────────────────────────────────────────────
awk 'BEGIN { for (i = 0; i < 2000; i++) { printf "# note %d # with # four # hashes\n", i
                                          printf "var m%d = %d;   # a # trailing # one\n", i, i }
             print "syscall(60, m1999 & 255);" }' > "$D/n.cyr"
if run "$D/n.cyr"; then
    chmod +x "$D/prog"; nrc=0; "$D/prog" || nrc=$?
    NL=$(wc -l < "$D/n.cyr" | tr -d ' '); NA=$(count FM_ATBOL); NE=$(count _lex_eol)
    if [ "$nrc" -ne $((1999 & 255)) ]; then echo "FAIL: $G [N]: the program exits $nrc, not $((1999 & 255))"; FAIL=1
    elif [ "$NA" -lt 1 ] || [ "$NA" -ge "$NL" ]; then echo "FAIL: $G [N]: $NA FM_ATBOL calls for $NL lines (bound: under one per line, at least 1)"; FAIL=1
    elif [ "$NE" -lt "$NL" ]; then echo "FAIL: $G [N]: $NE _lex_eol calls for $NL lines (bound: at least one per line)"; FAIL=1
    else echo "  ok [N] $NA FM_ATBOL calls and $NE _lex_eol calls for $NL lines"; fi
    NR=$(count ISREF); NI=$(count PP_LEXST_INSTR); NB=$(wc -c < "$D/n.cyr" | tr -d ' ')   # R
    if [ "$NR" -ge $((NL / 10)) ] || [ "$NI" -ge $((NB / 4)) ]; then echo "FAIL: $G [R]: $NR ISREF calls for $NL lines (bound $((NL / 10))), $NI PP_LEXST_INSTR calls for $NB bytes (bound $((NB / 4))) — an entry with no #ref is walked"; FAIL=1
    else echo "  ok [R] $NR ISREF calls for $NL lines, $NI PP_LEXST_INSTR calls for $NB bytes of an entry with no #ref"; fi
    NW=$(count LEXATTRWORD)   # A2: a `#` not followed by a-z never asks the attribute list
    if [ "$NW" -ge $((NL / 10)) ]; then echo "FAIL: $G [A2]: $NW LEXATTRWORD calls for $NL lines of \`# ...\` comments (bound $((NL / 10)))"; FAIL=1
    else echo "  ok [A2] $NW LEXATTRWORD calls for $NL lines of comments (bound $((NL / 10)))"; fi
    ND=$(( $(count ISDEFINE) + $(count ISIFDEF) ))   # P3 for the entry's own lines (PP_PASS, then PP_IFDEF_PASS)
    if [ "$ND" -ge $((NL / 10)) ]; then echo "FAIL: $G [P3]: $ND ISDEFINE + ISIFDEF calls for an entry of $NL lines (bound $((NL / 10)))"; FAIL=1
    else echo "  ok [P3] $ND ISDEFINE + ISIFDEF calls for an entry of $NL lines (bound $((NL / 10)))"; fi
fi

# ── R2 / M: the entry's other whole-text walks step runs, not bytes ──────────────────────────────────────────
# Row N's entry with one line in front, against row N's own: `#ref "r.toml"` makes PP_REF_PASS walk the entry (row
# R's early return no longer applies) and `#@srcline` stops `_pp_mod_scan` at line 1 (on a raw entry it walks every
# line). Each difference is the one walk's calls.
printf 'K = 7\n' > "$D/r.toml"
{ printf '#ref "r.toml"\n'; cat "$D/n.cyr"; } > "$D/nr.cyr"
{ printf '#@srcline\n'; cat "$D/n.cyr"; } > "$D/ns.cyr"
pcount() {  # pcount <file in $D>: "PP_LEXST PP_LEXST_INSTR _pp_copy _pp_run" compiling it from $D, or x
    rm -f "$D/cov.txt"
    prc=0; (cd "$D" && "$D/cc_cov" < "$1" > prog 2> prog.err) || prc=$?
    if [ ! -s "$D/cov.txt" ] || [ "$prc" -ne 0 ]; then echo x; return; fi
    chmod +x "$D/prog"; xrc=0; "$D/prog" || xrc=$?
    if [ "$xrc" -ne $((1999 & 255)) ]; then echo x; return; fi
    echo "$(count PP_LEXST) $(count PP_LEXST_INSTR) $(count _pp_copy) $(count _pp_run)"
}
CN=$(pcount n.cyr); CR=$(pcount nr.cyr); CS=$(pcount ns.cyr)
if [ "$CN" = x ] || [ "$CR" = x ] || [ "$CS" = x ]; then
    echo "FAIL: $G [R2/M]: row N's entry with a #ref or #@srcline line did not compile to its exit $((1999 & 255)) ($CN / $CR / $CS)"; FAIL=1
else
    NB=$(wc -c < "$D/n.cyr" | tr -d ' '); NL=$(wc -l < "$D/n.cyr" | tr -d ' ')
    set -- $CN; nL=$1; nI=$2; nC=$3; nR=$4
    set -- $CR; dI=$(($2 - nI)); dC=$(($3 - nC))
    if [ "$dI" -ge $((NB / 10)) ] || [ "$dC" -lt "$NL" ]; then echo "FAIL: $G [R2]: PP_REF_PASS over a $NB-byte entry: $dI PP_LEXST_INSTR calls (bound $((NB / 10))), $dC _pp_copy calls (bound: at least $NL, one per line)"; FAIL=1
    else echo "  ok [R2] PP_REF_PASS over a $NB-byte entry: $dI PP_LEXST_INSTR calls, $dC run copies for $NL lines"; fi
    set -- $CS; dL=$((nL - $1)); dR=$((nR - $4))
    if [ "$dL" -ge $((NB / 10)) ] || [ "$dR" -lt "$NL" ]; then echo "FAIL: $G [M]: _pp_mod_scan over a $NB-byte entry: $dL PP_LEXST calls (bound $((NB / 10))), $dR _pp_run calls (bound: at least $NL, one per line)"; FAIL=1
    else echo "  ok [M] _pp_mod_scan over a $NB-byte entry: $dL PP_LEXST calls, $dR runs stepped for $NL lines"; fi
    # B / X: row N's entry with `#bounds` (`_bnd_scan`, and `_bnd_entry_start`'s `_pp_mod_scan`; the mode turned off
    # by CYRIUS_BOUNDS=0 so the program is the same) or a function-like `#define` (PP_MACRO_PASS) in front.
    { printf '#bounds\n'; cat "$D/n.cyr"; } > "$D/nb.cyr"
    { printf '#define F(a) a\n'; cat "$D/n.cyr"; } > "$D/nx.cyr"
    export CYRIUS_BOUNDS=0; CB=$(pcount nb.cyr); unset CYRIUS_BOUNDS
    CX=$(pcount nx.cyr); XS=$(count PP_MACRO_START)
    if [ "$CB" = x ] || [ "$CX" = x ]; then echo "FAIL: $G [B/X]: row N's entry with #bounds or a #define did not compile to its exit ($CB / $CX)"; FAIL=1
    else
        set -- $CB; dL=$(($1 - nL)); dR=$(($4 - nR))
        if [ "$dL" -ge $((NB / 8)) ] || [ "$dR" -lt $((NL * 2)) ]; then echo "FAIL: $G [B]: _bnd_scan + _pp_mod_scan over a $NB-byte entry: $dL PP_LEXST calls (bound $((NB / 8))), $dR _pp_run calls (bound: at least $((NL * 2)), one per line each)"; FAIL=1
        else echo "  ok [B] _bnd_scan + _pp_mod_scan over a $NB-byte entry: $dL PP_LEXST calls, $dR runs stepped"; fi
        set -- $CX; dL=$(($1 - nL))
        if [ "$dL" -ge $((NB / 10)) ] || [ "$XS" -ge $((NL / 10)) ]; then echo "FAIL: $G [X]: PP_MACRO_PASS over a $NB-byte entry with no capital letter: $dL PP_LEXST calls (bound $((NB / 10))), $XS PP_MACRO_START calls (bound $((NL / 10)))"; FAIL=1
        else echo "  ok [X] PP_MACRO_PASS over a $NB-byte entry: $dL PP_LEXST calls, $XS PP_MACRO_START calls"; fi
    fi
fi

# ── H: PP_IS_HOST_ONLY reads the first 4,096 bytes of each file the entry includes ───────────────────────────
# Row P's 4,000-line file included by the entry (the scan runs) against the same file included through a one-line
# file (the scan reads that file instead). The other walks over the file's bytes are the same in both.
mkdir -p "$D/h"
awk 'BEGIN { for (i = 0; i < 2000; i++) { printf "# the note on g%d, a comment the walks pass over\n", i
                                          printf "var g%d = %d;   # and a trailing one\n", i, i } }' > "$D/h/inc.cyr"
printf 'include "inc.cyr"\n' > "$D/h/mid.cyr"
printf 'include "inc.cyr"\nsyscall(60, g1999 & 255);\n' > "$D/h/d.cyr"
printf 'include "mid.cyr"\nsyscall(60, g1999 & 255);\n' > "$D/h/i.cyr"
hcount() {  # hcount <file in $D/h>: its PP_LEXST calls, or x
    rm -f "$D/cov.txt"
    hrc=0; (cd "$D/h" && "$D/cc_cov" < "$1" > prog 2> prog.err) || hrc=$?
    if [ ! -s "$D/cov.txt" ] || [ "$hrc" -ne 0 ]; then echo x; return; fi
    chmod +x "$D/h/prog"; xrc=0; "$D/h/prog" || xrc=$?
    if [ "$xrc" -ne $((1999 & 255)) ]; then echo x; return; fi
    count PP_LEXST
}
HD=$(hcount d.cyr); HI=$(hcount i.cyr)
if [ "$HD" = x ] || [ "$HI" = x ]; then echo "FAIL: $G [H]: the direct / indirect include programs did not compile to their exit ($HD / $HI)"; FAIL=1
elif [ $((HD - HI)) -ge 1024 ]; then echo "FAIL: $G [H]: PP_IS_HOST_ONLY over 4,096 bytes: $((HD - HI)) PP_LEXST calls (bound 1,024)"; FAIL=1
else echo "  ok [H] PP_IS_HOST_ONLY over 4,096 bytes: $((HD - HI)) PP_LEXST calls (bound 1,024)"; fi

# ── V: a `#derive` copies its struct's text with the machine skipped for a byte that cannot move it ──────────────
for v in 0 1; do
    awk -v d=$v 'BEGIN { if (d) print "#derive(accessors)"; else print "# no derive"; print "struct P {"
                         for (i = 0; i < 2000; i++) printf "    # field note %d: a comment the copy walks over\n", i
                         print "    a: i64;"; print "}"; print "syscall(60, 7);" }' > "$D/v$v.cyr"
done
V0=x; V1=x
if run "$D/v0.cyr"; then V0=$(count PP_LEXST); fi
if run "$D/v1.cyr"; then V1=$(count PP_LEXST); chmod +x "$D/prog"; vrc=0; "$D/prog" || vrc=$?; [ "$vrc" -eq 7 ] || V1=x; fi
VB=$(wc -c < "$D/v1.cyr" | tr -d ' ')
if [ "$V0" = x ] || [ "$V1" = x ]; then echo "FAIL: $G [V]: the derive programs did not compile to exit 7"; FAIL=1
elif [ $((V1 - V0)) -ge $((VB / 10)) ]; then echo "FAIL: $G [V]: PP_PARSE_STRUCT_DEF over a $VB-byte struct: $((V1 - V0)) PP_LEXST calls (bound $((VB / 10)))"; FAIL=1
else echo "  ok [V] PP_PARSE_STRUCT_DEF over a $VB-byte struct: $((V1 - V0)) PP_LEXST calls (bound $((VB / 10)))"; fi

# ── Y / Z: the aarch64 backend's region scans (`_esx_rg_scan`, PP_A64_NATIVE_AT) ─────────────────────────────────
# The cross compiler in the coverage mode, on row N's entry: the preprocessor is the x86 compiler's, so the extra
# PP_LEXST calls are `_esx_rg_scan`'s walk to the closing syscall (Y); a raw `syscall(102)` (x86 getuid) before it
# asks PP_A64_NATIVE_AT, which walks the entry from 0 (Z).
(cd "$ROOT" && CYRIUS_COVERAGE=1 CYRIUS_COVERAGE_FILE="$D/cov.txt" "$CC" < src/main_aarch64.cyr > "$D/cc_a64" 2> "$D/cc_a64.err") || true
{ sed '$d' "$D/n.cyr"; printf 'var u = syscall(102);\nsyscall(60, m1999 & 255);\n'; } > "$D/nw.cyr"
acount() {  # acount <file in $D>: "PP_LEXST _pp_run" compiling it for aarch64, or x
    rm -f "$D/cov.txt"
    arc=0; (cd "$D" && "$D/cc_a64" < "$1" > aprog 2> aprog.err) || arc=$?
    if [ ! -s "$D/cov.txt" ] || [ "$arc" -ne 0 ] || [ ! -s "$D/aprog" ]; then echo x; return; fi
    echo "$(count PP_LEXST) $(count _pp_run)"
}
if [ ! -s "$D/cc_a64" ]; then echo "FAIL: $G [Y/Z]: the coverage-mode build of src/main_aarch64.cyr produced nothing"; sed -n 1,5p "$D/cc_a64.err"; FAIL=1
else
    chmod +x "$D/cc_a64"
    AN=$(acount n.cyr); AW=$(acount nw.cyr)
    if [ "$AN" = x ] || [ "$AW" = x ] || [ "$CN" = x ]; then echo "FAIL: $G [Y/Z]: row N's entry did not compile for aarch64 ($AN / $AW)"; FAIL=1
    else
        set -- $CN; xL=$1; xR=$4
        set -- $AN; aL=$1; aR=$2; dL=$((aL - xL)); dR=$((aR - xR))
        if [ "$dL" -ge $((NB / 10)) ] || [ "$dR" -lt "$NL" ]; then echo "FAIL: $G [Y]: _esx_rg_scan over a $NB-byte entry: $dL PP_LEXST calls (bound $((NB / 10))), $dR _pp_run calls (bound: at least $NL)"; FAIL=1
        else echo "  ok [Y] _esx_rg_scan over a $NB-byte entry: $dL PP_LEXST calls, $dR runs stepped"; fi
        set -- $AW; dL=$(($1 - aL)); dR=$(($2 - aR))
        if [ "$dL" -ge $((NB / 10)) ] || [ "$dR" -lt "$NL" ]; then echo "FAIL: $G [Z]: PP_A64_NATIVE_AT over a $NB-byte entry: $dL PP_LEXST calls (bound $((NB / 10))), $dR _pp_run calls (bound: at least $NL)"; FAIL=1
        else echo "  ok [Z] PP_A64_NATIVE_AT over a $NB-byte entry: $dL PP_LEXST calls, $dR runs stepped"; fi
    fi
fi

# ── P: the preprocessor's per-byte walks ─────────────────────────────────────────────────────────────────────
mkdir -p "$D/p"
awk 'BEGIN { for (i = 0; i < 2000; i++) { printf "# the note on g%d, a comment the walks pass over\n", i
                                          printf "var g%d = %d;   # and a trailing one\n", i, i } }' > "$D/p/inc.cyr"
printf 'include "inc.cyr"\nsyscall(60, g1999 & 255);\n' > "$D/p/main.cyr"
rm -f "$D/cov.txt"
(cd "$D/p" && "$D/cc_cov" < main.cyr > prog 2> prog.err)
if [ ! -s "$D/cov.txt" ]; then echo "FAIL: $G [P]: no coverage block"; sed -n 1,5p "$D/p/prog.err"; FAIL=1
else
    chmod +x "$D/p/prog"; prc=0; "$D/p/prog" || prc=$?
    B=$(wc -c < "$D/p/inc.cyr" | tr -d ' '); N=$(wc -l < "$D/p/inc.cyr" | tr -d ' ')
    W=$(count PP_SKIP_WS); X=$(count PP_LEXST)
    if [ "$prc" -ne $((1999 & 255)) ]; then echo "FAIL: $G [P]: the program exits $prc, not $((1999 & 255))"; FAIL=1
    elif [ "$W" -ge $((N * 2)) ]; then echo "FAIL: $G [P]: $W PP_SKIP_WS calls for $N included lines ($B bytes; bound $((N * 2)))"; FAIL=1
    elif [ "$X" -ge $((B / 4)) ]; then echo "FAIL: $G [P]: $X PP_LEXST calls for $B included bytes (bound $((B / 4)))"; FAIL=1
    else echo "  ok [P] $W PP_SKIP_WS calls for $N lines, $X PP_LEXST calls for $B bytes"; fi
    PC=$(count _pp_copy); PH=$(count _pp_eol_hash)
    if [ "$PC" -lt "$N" ] || [ "$PC" -ge $((N * 4)) ]; then echo "FAIL: $G [P2]: $PC _pp_copy calls for $N included lines (bound: at least one per line, under four)"; FAIL=1
    elif [ "$PH" -lt "$N" ]; then echo "FAIL: $G [P2]: $PH _pp_eol_hash calls for $N comments (bound: at least one per comment)"; FAIL=1
    else echo "  ok [P2] $PC _pp_copy calls, $PH _pp_eol_hash calls for $N included lines"; fi
    PD=$(( $(count ISDEFINE) + $(count _bnd_inc_line) + $(count ISREF) ))
    if [ "$PD" -ge $((N / 10)) ]; then echo "FAIL: $G [P3]: $PD ISDEFINE + _bnd_inc_line + ISREF calls for $N included lines (bound $((N / 10)))"; FAIL=1
    else echo "  ok [P3] $PD ISDEFINE + _bnd_inc_line + ISREF calls for $N included lines (bound $((N / 10)))"; fi
fi

# ── E: READFILE's switches, read once per compile ───────────────────────────────────────────────────────────
mkdir -p "$D/e"
i=0; while [ $i -lt 40 ]; do printf 'var e%d = %d;\n' $i $i > "$D/e/i$i.cyr"; i=$((i + 1)); done
printf 'include "i0.cyr"\nsyscall(60, e0 + 1);\n' > "$D/e/one.cyr"
awk 'BEGIN { for (i = 0; i < 40; i++) printf "include \"i%d.cyr\"\n", i; print "syscall(60, e39 + 1);" }' > "$D/e/forty.cyr"
ecount() {  # ecount <file>: `_read_env` calls compiling it, from its own directory (the includes are relative)
    rm -f "$D/cov.txt"
    erc=0; (cd "$D/e" && "$D/cc_cov" < "$1" > prog 2> prog.err) || erc=$?
    if [ ! -s "$D/cov.txt" ] || [ "$erc" -ne 0 ]; then echo "FAIL: $G [E]: $1 did not compile (rc $erc)" >&2; echo x; return; fi
    count _read_env
}
E1=$(ecount one.cyr); E40=$(ecount forty.cyr)
if [ "$E1" = x ] || [ "$E40" = x ]; then FAIL=1
else
    chmod +x "$D/e/prog"; erc=0; "$D/e/prog" || erc=$?
    if [ "$erc" -ne 40 ]; then echo "FAIL: $G [E]: the 40-include program exits $erc, not 40"; FAIL=1
    elif [ "$E1" -lt 1 ]; then echo "FAIL: $G [E]: no _read_env call counted — the count broke"; FAIL=1
    elif [ "$E40" -ge $((E1 + 4)) ]; then echo "FAIL: $G [E]: _read_env calls $E1 (1 include) -> $E40 (40 includes): READFILE reads the environment per include (bound $((E1 + 3)))"; FAIL=1
    else echo "  ok [E] _read_env calls $E1 (1 include) -> $E40 (40 includes; bound $((E1 + 3)))"; fi
fi
# E2: the same one-include compile under `env -i`, with and without a 30,000-byte variable: every fn entry counted.
etotal() {  # etotal [NAME=value]: all fn entries compiling one.cyr in an environment of just that
    rm -f "$D/cov.txt"
    erc=0; (cd "$D/e" && env -i "$@" "$D/cc_cov" < one.cyr > prog 2> prog.err) || erc=$?
    if [ ! -s "$D/cov.txt" ] || [ "$erc" -ne 0 ]; then echo "FAIL: $G [E2]: one.cyr did not compile (rc $erc)" >&2; echo x; return; fi
    awk '{ s += $1 } END { print s + 0 }' "$D/cov.txt"
}
EB=$(head -c 30000 /dev/zero | tr '\0' x)
T0=$(etotal); T1=$(etotal PAD="$EB")
if [ "$T0" = x ] || [ "$T1" = x ]; then FAIL=1
elif [ "$T1" -le "$T0" ]; then echo "FAIL: $G [E2]: $T0 -> $T1 fn entries — the 30,000-byte variable cost nothing, the count broke"; FAIL=1
elif [ $((T1 - T0)) -ge 60000 ]; then echo "FAIL: $G [E2]: a 30,000-byte variable adds $((T1 - T0)) fn entries ($(((T1 - T0) / 30000)) per byte; bound 2) — the environment is read through a call per byte"; FAIL=1
else echo "  ok [E2] a 30,000-byte variable adds $((T1 - T0)) fn entries to a compile (bound 60,000)"; fi

# ── S: struct names by index ─────────────────────────────────────────────────────────────────────────────────
sgen() {  # sgen n > file: n structs, a fn taking a pointer to each, the last one called
    awk -v n="$1" 'BEGIN { for (i = 0; i < n; i++) printf "struct S%d { a: i64; b: i64; }\n", i
                           for (i = 0; i < n; i++) printf "fn f%d(p: *S%d): i64 { return p.a + p.b; }\n", i, i
                           printf "fn main(): i64 { var g: S%d; g.a = 40; g.b = 2; return f%d(&g); }\n", n - 1, n - 1
                           print "syscall(60, main());" }'
}
sgen 450 > "$D/s1.cyr"; sgen 900 > "$D/s2.cyr"
if run "$D/s1.cyr"; then
    S1=$(count STREQ)
    if run "$D/s2.cyr"; then
        S2=$(count STREQ)
        chmod +x "$D/prog"; src=0; "$D/prog" || src=$?
        if [ "$src" -ne 42 ]; then echo "FAIL: $G [S]: the 900-struct program exits $src, not 42"; FAIL=1
        elif [ "$S1" -lt 1 ] || [ "$S2" -ge $((S1 * 3)) ]; then
            echo "FAIL: $G [S]: STREQ calls $S1 (450 structs) -> $S2 (900): $((S2 * 100 / (S1 + 1)))% (bound 300%)"; FAIL=1
        else echo "  ok [S] STREQ calls $S1 (450 structs) -> $S2 (900), $((S2 * 100 / S1))% (bound 300%)"; fi
    fi
fi

# ── L: FINDLOCAL's walk ──────────────────────────────────────────────────────────────────────────────────────
awk 'BEGIN { print "fn main(): i64 {"; for (i = 0; i < 2000; i++) printf "    var v%d = %d;\n", i, i
             print "    return v1999 & 255;"; print "}"; print "syscall(60, main());" }' > "$D/l.cyr"
if run "$D/l.cyr"; then
    chmod +x "$D/prog"; lrc=0; "$D/prog" || lrc=$?
    Q=$(count STREQ); F=$(count FINDLOCAL)
    if [ "$lrc" -ne $((1999 & 255)) ]; then echo "FAIL: $G [L]: the 2,000-local program exits $lrc, not $((1999 & 255))"; FAIL=1
    elif [ "$F" -lt 2000 ]; then echo "FAIL: $G [L]: only $F FINDLOCAL calls — the fixture no longer exercises the walk"; FAIL=1
    elif [ "$Q" -ge 20000 ]; then echo "FAIL: $G [L]: $Q STREQ calls for 2,000 locals (bound 20,000; 6.7.17 read 1,999,011)"; FAIL=1
    else echo "  ok [L] $Q STREQ calls for 2,000 locals ($F FINDLOCAL calls; bound 20,000)"; fi
fi

# ── L2: FINDLOCAL by its index ───────────────────────────────────────────────────────────────────────────────
l2gen() {  # l2gen n > file: n struct-literal locals whose names share their first 8 bytes, each read once
    awk -v n="$1" 'BEGIN { print "struct P { x: i64; y: i64; }"; print "fn main(): i64 {"; print "    var local_total = 0;"
                           for (i = 0; i < n; i++) printf "    var local_value_%d = P { %d, 2 }; local_total = local_total + local_value_%d.x;\n", i, i, i
                           print "    return local_total & 255;"; print "}"; print "syscall(60, main());" }'
}
l2gen 1000 > "$D/l21.cyr"; l2gen 2000 > "$D/l22.cyr"
if run "$D/l21.cyr"; then
    LQ1=$(count STREQ)
    if run "$D/l22.cyr"; then
        LQ2=$(count STREQ); LF=$(count FINDLOCAL); LS=$(count SLNAME)
        chmod +x "$D/prog"; lrc=0; "$D/prog" || lrc=$?
        if [ "$lrc" -ne 152 ]; then echo "FAIL: $G [L2]: the 2,000-local program exits $lrc, not 152"; FAIL=1
        elif [ "$LS" -lt 2000 ] || [ "$LF" -lt 8000 ]; then
            echo "FAIL: $G [L2]: $LS SLNAME and $LF FINDLOCAL calls at 2,000 locals (bound: a slot named and 4 lookups per local) — the fixture no longer takes the path"; FAIL=1
        elif [ "$LQ1" -lt 1 ] || [ "$LQ2" -ge $((LQ1 * 3)) ]; then
            echo "FAIL: $G [L2]: STREQ calls $LQ1 (1,000 locals) -> $LQ2 (2,000): $((LQ2 * 100 / (LQ1 + 1)))% (bound 300%)"; FAIL=1
        else echo "  ok [L2] STREQ calls $LQ1 (1,000 locals) -> $LQ2 (2,000), $((LQ2 * 100 / LQ1))% (bound 300%; $LS SLNAME, $LF FINDLOCAL calls)"; fi
    fi
fi

# ── SP: SCOPE_POP's kills ────────────────────────────────────────────────────────────────────────────────────
spgen() {  # spgen n > file: n locals, each followed by a block with a local of its own
    awk -v n="$1" 'BEGIN { print "fn main(): i64 {"; print "    var s = 0;"
                           for (i = 0; i < n; i++) printf "    var a%d = %d; { var b%d = a%d; s = s + b%d; }\n", i, i, i, i, i
                           print "    return s & 255;"; print "}"; print "syscall(60, main());" }'
}
spgen 1000 > "$D/sp1.cyr"; spgen 2000 > "$D/sp2.cyr"
if run "$D/sp1.cyr"; then
    SG1=$(count GLDEP)
    if run "$D/sp2.cyr"; then
        SG2=$(count GLDEP); SPN=$(count SCOPE_POP)
        chmod +x "$D/prog"; src=0; "$D/prog" || src=$?
        if [ "$src" -ne 152 ]; then echo "FAIL: $G [SP]: the 2,000-block program exits $src, not 152"; FAIL=1
        elif [ "$SPN" -lt 2000 ]; then echo "FAIL: $G [SP]: only $SPN SCOPE_POP calls at 2,000 blocks — the fixture no longer takes the path"; FAIL=1
        elif [ "$SG1" -lt 1 ] || [ "$SG2" -ge $((SG1 * 3)) ]; then
            echo "FAIL: $G [SP]: GLDEP calls $SG1 (1,000 blocks) -> $SG2 (2,000): $((SG2 * 100 / (SG1 + 1)))% (bound 300%)"; FAIL=1
        else echo "  ok [SP] GLDEP calls $SG1 (1,000 blocks) -> $SG2 (2,000), $((SG2 * 100 / SG1))% (bound 300%; $SPN pops)"; fi
    fi
fi

# ── G: the local-slot snapshot around an instance ────────────────────────────────────────────────────────────
awk 'BEGIN { print "fn id<T>(x: T): T { return x; }"; for (k = 0; k < 100; k++) printf "struct T%d { a: i64; }\n", k
             print "fn main(): i64 {"; for (i = 0; i < 1000; i++) printf "    var v%d = %d;\n", i, i
             print "    var s = 0;"
             for (k = 0; k < 100; k++) printf "    var p%d: T%d; p%d.a = %d; var q%d = id<T%d>(p%d); s = s + q%d.a;\n", k, k, k, k, k, k, k, k
             print "    return s & 255;"; print "}"; print "syscall(60, main());" }' > "$D/g.cyr"
if run "$D/g.cyr"; then
    chmod +x "$D/prog"; grc=0; "$D/prog" || grc=$?
    GL=$(count L64); GS=$(count S64); GN=$(count _cl_save_locals)
    if [ "$grc" -ne 86 ]; then echo "FAIL: $G [G]: the instance program exits $grc, not 86"; FAIL=1
    elif [ "$GN" -lt 100 ]; then echo "FAIL: $G [G]: only $GN snapshots (_cl_save_locals) — the fixture no longer takes the path"; FAIL=1
    elif [ $((GL + GS)) -ge 600000 ]; then echo "FAIL: $G [G]: $((GL + GS)) L64 + S64 calls for $GN snapshots of 1,000+ slots (bound 600,000)"; FAIL=1
    else echo "  ok [G] $((GL + GS)) L64 + S64 calls for $GN snapshots of 1,000+ slots (bound 600,000)"; fi
fi

# ── T: trait impls by type name ──────────────────────────────────────────────────────────────────────────────
tgen() {  # tgen n > file: one trait, n structs each with its impl, a fn calling every method
    awk -v n="$1" 'BEGIN { print "trait Sh { fn area(self): i64; }"
                           for (i = 0; i < n; i++) { printf "struct Q%d { a: i64; }\n", i
                                                     printf "impl Sh for Q%d { fn area(self): i64 { return self.a + %d; } }\n", i, i }
                           print "fn main(): i64 { var s = 0;"
                           for (i = 0; i < n; i++) printf "    var q%d: Q%d; q%d.a = 1; s = s + q%d.area();\n", i, i, i, i
                           print "    return s & 255; }"; print "syscall(60, main());" }'
}
tgen 200 > "$D/t1.cyr"; tgen 400 > "$D/t2.cyr"
if run "$D/t1.cyr"; then
    P1=$(count _tr_pfx); Q1=$(count STREQ)
    if run "$D/t2.cyr"; then
        P2=$(count _tr_pfx); Q2=$(count STREQ)
        chmod +x "$D/prog"; trc=0; "$D/prog" || trc=$?
        if [ "$trc" -ne 72 ]; then echo "FAIL: $G [T]: the 400-impl program exits $trc, not 72"; FAIL=1
        elif [ "$P1" -lt 1 ] || [ "$P2" -ge $((P1 * 3)) ]; then
            echo "FAIL: $G [T]: _tr_pfx calls $P1 (200 impls) -> $P2 (400): $((P2 * 100 / (P1 + 1)))% (bound 300%)"; FAIL=1
        else echo "  ok [T] _tr_pfx calls $P1 (200 impls) -> $P2 (400), $((P2 * 100 / P1))% (bound 300%)"; fi
        if [ "$trc" -eq 72 ]; then
            if [ "$Q1" -lt 1 ] || [ "$Q2" -ge $((Q1 * 3)) ]; then
                echo "FAIL: $G [T2]: STREQ calls $Q1 (200 impls) -> $Q2 (400): $((Q2 * 100 / (Q1 + 1)))% (bound 300%)"; FAIL=1
            else echo "  ok [T2] STREQ calls $Q1 (200 impls) -> $Q2 (400), $((Q2 * 100 / Q1))% (bound 300%)"; fi
        fi
    fi
fi

# ── T3: an impl's record by its token ─────────────────────────────────────────────────────────────────────────
tgen 800 > "$D/t3.cyr"
if run "$D/t3.cyr"; then
    T3L=$(count L64); T3T=$(count TOKTYP)
    if [ "$T3T" -lt 1 ] || [ $((T3L * 10)) -ge $((T3T * 9)) ]; then
        echo "FAIL: $G [T3]: $T3L L64 calls against $T3T TOKTYP calls at 800 impls (bound 0.9x)"; FAIL=1
    else echo "  ok [T3] $T3L L64 calls against $T3T TOKTYP calls at 800 impls ($((T3L * 100 / T3T))%, bound 90%)"; fi
fi

# ── W: a name no scope resolves, past the struct cap ─────────────────────────────────────────────────────────
# run_refused <program>: as run, but the program must be REFUSED with the struct cap's error (rc 1).
run_refused() {
    rm -f "$D/cov.txt"
    crc=0; "$D/cc_cov" < "$1" > "$D/prog" 2> "$D/prog.err" || crc=$?
    if [ ! -s "$D/cov.txt" ]; then echo "FAIL: $G: no coverage block for $1"; sed -n 1,5p "$D/prog.err"; FAIL=1; return 1; fi
    if [ "$crc" -ne 1 ] || ! grep -q 'too many struct definitions (max 1024)' "$D/prog.err"; then
        echo "FAIL: $G: $1 was not refused at the struct cap (rc $crc)"; sed -n 1,5p "$D/prog.err"; FAIL=1; return 1
    fi
    return 0
}
tgen 1200 > "$D/w1.cyr"; tgen 1600 > "$D/w2.cyr"
if run_refused "$D/w1.cyr"; then
    W1=$(count TOKTYP)
    if run_refused "$D/w2.cyr"; then
        W2=$(count TOKTYP); WA=$(count _arr_fn_tparam)
        if [ "$WA" -lt 1000 ]; then echo "FAIL: $G [W]: only $WA _arr_fn_tparam calls at 1,600 impls — the fixture no longer takes the path"; FAIL=1
        elif [ "$W1" -lt 1 ] || [ "$W2" -ge $((W1 * 2)) ]; then
            echo "FAIL: $G [W]: TOKTYP calls $W1 (1,200 impls) -> $W2 (1,600): $((W2 * 100 / (W1 + 1)))% (bound 200%)"; FAIL=1
        else echo "  ok [W] TOKTYP calls $W1 (1,200 impls) -> $W2 (1,600), $((W2 * 100 / W1))% (bound 200%; $WA _arr_fn_tparam calls)"; fi
    fi
fi

# ── TE: the fn enclosing a tuple or dyn type ─────────────────────────────────────────────────────────────────
tegen() {  # tegen n > file: a fn of n tuple locals, tuple literals and dyn locals; n tuple globals after it
    awk -v n="$1" 'BEGIN { print "trait Sh { fn area(self): i64; }"; print "struct Q { a: i64; }"
                           print "impl Sh for Q { fn area(self): i64 { return self.a; } }"
                           print "fn main(): i64 {"; print "    var q: Q; q.a = 1; var s = 0;"
                           for (i = 0; i < n; i++) { printf "    var t%d: (i64, i64) = (%d, 2); var w%d = (%d, 3); var o%d: dyn Sh = &q;\n", i, i, i, i, i
                                                     printf "    s = s + t%d.0 + w%d.1 + o%d.area();\n", i, i, i }
                           print "    return s & 255;"; print "}"
                           for (i = 0; i < n; i++) printf "var g%d: (i64, i64) = (%d, 1);\n", i, i
                           print "syscall(60, main());" }'
}
tegen 500 > "$D/te1.cyr"; tegen 1000 > "$D/te2.cyr"
if run "$D/te1.cyr"; then
    E1=$(count TOKTYP)
    if run "$D/te2.cyr"; then
        E2=$(count TOKTYP); EF=$(count _tok_enclosing_fn)
        chmod +x "$D/prog"; erc=0; "$D/prog" || erc=$?
        if [ "$erc" -ne 204 ]; then echo "FAIL: $G [TE]: the 1,000-tuple program exits $erc, not 204"; FAIL=1
        elif [ "$EF" -lt 4000 ]; then echo "FAIL: $G [TE]: only $EF _tok_enclosing_fn questions at 1,000 — the fixture no longer takes the path"; FAIL=1
        elif [ "$E1" -lt 1 ] || [ "$E2" -ge $((E1 * 3)) ]; then
            echo "FAIL: $G [TE]: TOKTYP calls $E1 (500 of each) -> $E2 (1,000): $((E2 * 100 / (E1 + 1)))% (bound 300%)"; FAIL=1
        else echo "  ok [TE] TOKTYP calls $E1 (500 of each) -> $E2 (1,000), $((E2 * 100 / E1))% (bound 300%; $EF questions)"; fi
    fi
fi

# ── D: a generic body's T-typed stores ───────────────────────────────────────────────────────────────────────
dgen() {  # dgen n > file: a generic fn of n `var vK: T = x;`, called at i64
    awk -v n="$1" 'BEGIN { print "fn g<T>(x: T): T {"; for (i = 0; i < n; i++) printf "    var v%d: T = x;\n", i
                           print "    return x;"; print "}"; print "syscall(60, g<i64>(7) & 255);" }'
}
dgen 500 > "$D/d1.cyr"; dgen 1000 > "$D/d2.cyr"
if run "$D/d1.cyr"; then
    D1=$(count TOKTYP)
    if run "$D/d2.cyr"; then
        D2=$(count TOKTYP)
        chmod +x "$D/prog"; drc=0; "$D/prog" || drc=$?
        if [ "$drc" -ne 7 ]; then echo "FAIL: $G [D]: the generic program exits $drc, not 7"; FAIL=1
        elif [ "$D1" -lt 1 ] || [ "$D2" -ge $((D1 * 3)) ]; then
            echo "FAIL: $G [D]: TOKTYP calls $D1 (500 stores) -> $D2 (1,000): $((D2 * 100 / (D1 + 1)))% (bound 300%)"; FAIL=1
        else echo "  ok [D] TOKTYP calls $D1 (500 stores) -> $D2 (1,000), $((D2 * 100 / D1))% (bound 300%)"; fi
    fi
fi

# ── F: a fn by C-string name ───────────────────────────────────────────────────────────────────────────────
awk 'BEGIN { print "struct P { a: i64; b: i64; }"
             for (i = 0; i < 2000; i++) printf "fn f%d(p: *P): i64 { return p.a + p.b + %d; }\n", i, i
             print "fn main(): i64 { var p: P; p.a = 1; p.b = 2; var s = 0;"
             for (i = 0; i < 2000; i++) printf "    s = s + f%d(&p);\n", i
             print "    return s & 255; }"; print "syscall(60, main());" }' > "$D/f.cyr"
if run "$D/f.cyr"; then
    chmod +x "$D/prog"; frc=0; "$D/prog" || frc=$?
    FL=$(count L64); FT=$(count ADDTOK); FC=$(count _FINDFN_CSTR)
    if [ "$frc" -ne 8 ]; then echo "FAIL: $G [F]: the 2,000-fn program exits $frc, not 8"; FAIL=1
    elif [ "$FC" -lt 2000 ] || [ "$FT" -lt 1 ]; then echo "FAIL: $G [F]: $FC _FINDFN_CSTR calls — the fixture no longer takes the path"; FAIL=1
    elif [ "$FL" -ge $((FT * 40)) ]; then echo "FAIL: $G [F]: $FL L64 calls for $FT tokens ($((FL / FT)) per token, bound 40)"; FAIL=1
    else echo "  ok [F] $FL L64 calls for $FT tokens ($((FL / FT)) per token, bound 40; $FC _FINDFN_CSTR lookups)"; fi
fi

# ── K: a hash probe's interned hit skips STREQ ───────────────────────────────────────────────────────────────
awk 'BEGIN { print "struct P { a: i64; b: i64; }"; print "var G = 3;"; print "fn g(k): i64 { return k + 1; }"
             print "fn main(): i64 {"; print "    var s = 0;"
             for (i = 0; i < 3000; i++) print "    s = s + g(G) + sizeof(P);"
             print "    return s & 255;"; print "}"; print "syscall(60, main());" }' > "$D/k.cyr"
if run "$D/k.cyr"; then
    chmod +x "$D/prog"; krc=0; "$D/prog" || krc=$?
    KQ=$(count STREQ); KP=$(( $(count FINDFN) + $(count _nm_probe) + $(count FINDSTRUCT) ))
    if [ "$krc" -ne 96 ]; then echo "FAIL: $G [K]: the probe program exits $krc, not 96"; FAIL=1
    elif [ "$KP" -lt 9000 ]; then echo "FAIL: $G [K]: only $KP FINDFN + _nm_probe + FINDSTRUCT calls — the fixture no longer takes the path"; FAIL=1
    elif [ "$KQ" -ge 4500 ]; then echo "FAIL: $G [K]: $KQ STREQ calls for 3000 statements, $KP hash probes (bound 4500; the parent read 36,009)"; FAIL=1
    else echo "  ok [K] $KQ STREQ calls for 3000 statements, $KP hash probes (bound 4500)"; fi
fi

# ── PS: pass 1 finds and walks each fn body once ────────────────────────────────────────────────────────────
awk 'BEGIN { for (k = 0; k < 1000; k++) { printf "fn f%d(a, b): i64 {\n    var s = a;\n", k
                                           for (j = 0; j < 10; j++) printf "    s = s + b * %d;\n", j
                                           print "    return s;"; print "}" }
             print "fn main(): i64 { return f999(1, 2) & 255; }"; print "syscall(60, main());" }' > "$D/ps.cyr"
if run "$D/ps.cyr"; then
    chmod +x "$D/prog"; psrc=0; "$D/prog" || psrc=$?
    PSN=$(count _prescan_fn_sig); PSB=$(( $(count _tok_body_open) + $(count _tok_skip_block) ))
    PSS=$(count STI); PST=$(count ADDTOK)
    if [ "$psrc" -ne 91 ]; then echo "FAIL: $G [PS]: the 1,000-fn program exits $psrc, not 91"; FAIL=1
    elif [ "$PSN" -lt 1000 ] || [ "$PST" -lt 90000 ]; then echo "FAIL: $G [PS]: $PSN prescans, $PST tokens — the fixture no longer takes the path"; FAIL=1
    elif [ "$PSB" -ge $((PSN * 4)) ]; then echo "FAIL: $G [PS]: $PSB _tok_body_open + _tok_skip_block calls for $PSN prescans (bound $((PSN * 4)); the parent read 5 per prescan)"; FAIL=1
    elif [ $((PSS * 10)) -ge $((PST * 26)) ]; then echo "FAIL: $G [PS]: $PSS STI calls for $PST tokens (bound 2.6 per token; the parent read 3.08)"; FAIL=1
    else echo "  ok [PS] $PSB _tok_body_open + _tok_skip_block calls for $PSN prescans (bound $((PSN * 4))), $PSS STI calls for $PST tokens (bound 2.6 per token)"; fi
    # BT: the same compile. `_body_has_tok` is the parent's reader (one walk per question), counted so the parent reads RED.
    BTW=$(( $(count _body_toks) + $(count _body_has_tok) )); BTF=$(count _PARSE_FN_DEF_IMPL); BTK=$(count _dl_kind)
    if [ "$BTF" -lt 1000 ]; then echo "FAIL: $G [BT]: only $BTF definitions — the fixture no longer takes the path"; FAIL=1
    elif [ $((BTW * 2)) -ge $((BTF * 3)) ]; then echo "FAIL: $G [BT]: $BTW body walks for $BTF fn definitions (bound 1.5 per definition; the parent read 2)"; FAIL=1
    elif [ $((BTK * 10)) -ge $((PST * 3)) ]; then echo "FAIL: $G [BT]: $BTK _dl_kind calls for $PST tokens (bound 0.3 per token; the parent read 0.95)"; FAIL=1
    else echo "  ok [BT] $BTW body walks for $BTF fn definitions (bound 1.5 per definition), $BTK _dl_kind calls for $PST tokens (bound 0.3 per token)"; fi
fi

# ── DG: a #deprecated global's once-per-site memory ────────────────────────────────────────────────────────────
dggen() {  # dggen n > file: one #deprecated var read n times in one fn (each read warns once)
    awk -v n="$1" 'BEGIN { print "#deprecated(\"q\")"; print "var DQ = 1;"; print "fn main(): i64 {"; print "    var s = 0;"
                           for (i = 0; i < n; i++) print "    s = s + DQ;"
                           print "    return s & 255;"; print "}"; print "syscall(60, main());" }'
}
dggen 1000 > "$D/dg1.cyr"; dggen 2000 > "$D/dg2.cyr"
if run "$D/dg1.cyr"; then
    V1=$(count vec_get); N1=$(grep -c "'DQ' is deprecated" "$D/prog.err")
    if run "$D/dg2.cyr"; then
        V2=$(count vec_get); N2=$(grep -c "'DQ' is deprecated" "$D/prog.err")
        chmod +x "$D/prog"; grc=0; "$D/prog" || grc=$?
        if [ "$grc" -ne $((2000 & 255)) ]; then echo "FAIL: $G [DG]: the program exits $grc, not $((2000 & 255))"; FAIL=1
        elif [ "$N1" -ne 1000 ] || [ "$N2" -ne 2000 ]; then echo "FAIL: $G [DG]: $N1 / $N2 warnings for 1,000 / 2,000 reads (one per read)"; FAIL=1
        elif [ "$V1" -lt 1 ] || [ "$V2" -ge $((V1 * 3)) ]; then
            echo "FAIL: $G [DG]: vec_get calls $V1 (1,000 reads) -> $V2 (2,000): $((V2 * 100 / (V1 + 1)))% (bound 300%)"; FAIL=1
        else echo "  ok [DG] vec_get calls $V1 (1,000 reads) -> $V2 (2,000), $((V2 * 100 / V1))% (bound 300%)"; fi
    fi
fi

# ── DL: the length decoder answers a one-byte opcode from its class table ────────────────────────────────────
awk 'BEGIN { for (k = 0; k < 200; k++) printf "fn f%d(n): i64 {\n    var a = %d; var b = 1; var i = 0;\n    while (i < n) { a = a + b * i; b = b + a %% 7; i = i + 1; }\n    return a + b;\n}\n", k, k
             print "var t = 0;"; for (k = 0; k < 200; k++) printf "t = t + f%d(%d);\n", k, k % 9
             print "syscall(60, t & 255);" }' > "$D/dl.cyr"
if run "$D/dl.cyr"; then
    chmod +x "$D/prog"; lrc=0; "$D/prog" || lrc=$?
    LN=$(count DECODE_LEN); LS=$(count _DECODE_LEN_SLOW); LJ=$(count _cf_jump_target); LR=$(count RA_SCAN_LOOPS); LI=$(count _dlt_init)
    if [ "$lrc" -ne 184 ]; then echo "FAIL: $G [DL]: the program exits $lrc, not 184"; FAIL=1
    elif [ "$LR" -lt 200 ] || [ "$LN" -lt 2000 ]; then echo "FAIL: $G [DL]: $LR RA_SCAN_LOOPS / $LN DECODE_LEN calls for 200 looping fns — the fixture or the count broke"; FAIL=1
    elif [ "$LI" -ne 1 ] || [ "$LS" -ge $((LN / 4)) ] || [ "$LJ" -ge $((LN / 4)) ]; then
        echo "FAIL: $G [DL]: $LN DECODE_LEN calls: $LS reached _DECODE_LEN_SLOW and $LJ asked _cf_jump_target (bound $((LN / 4)) each), the table filled $LI times (bound 1)"; FAIL=1
    else echo "  ok [DL] $LN DECODE_LEN calls: $LS to _DECODE_LEN_SLOW, $LJ to _cf_jump_target (bound $((LN / 4)) each)"; fi
fi

# ── JF: a forward jump's landing is looked for from the jump on ───────────────────────────────────────────────
jfgen() {
    awk -v n="$1" 'BEGIN {
        print "#inline\nfn clamp(x, lo, hi) { if (x < lo) { return lo; } if (x > hi) { return hi; } return x; }"
        print "fn f(k) {"; print "    var s = 0;"
        for (i = 0; i < n; i++) printf "    s = s + clamp(k + %d, 2, 8);\n", i % 7
        print "    return s;"; print "}"; print "var e = f(5);"; print "syscall(60, e % 251);" }'
}
jfgen 500 > "$D/jf1.cyr"; jfgen 1000 > "$D/jf2.cyr"
export CYRIUS_IR=3
if run "$D/jf1.cyr"; then
    JF1=$(count IR_NODE_A1)
    if run "$D/jf2.cyr"; then
        JF2=$(count IR_NODE_A1); chmod +x "$D/prog"; jrc=0; "$D/prog" || jrc=$?
        if [ "$jrc" -ne 114 ]; then echo "FAIL: $G [JF]: the program exits $jrc, not 114"; FAIL=1
        elif [ "$JF1" -lt 1500 ]; then echo "FAIL: $G [JF]: only $JF1 IR_NODE_A1 calls for 500 calls of an #inline fn with two branches — the fixture or the count broke"; FAIL=1
        elif [ "$JF2" -ge $((JF1 * 3)) ]; then echo "FAIL: $G [JF]: 1,000 calls of an #inline fn that branches made $JF2 IR_NODE_A1 calls under CYRIUS_IR=3, 500 made $JF1 (bound 3x)"; FAIL=1
        else echo "  ok [JF] IR_NODE_A1 calls under CYRIUS_IR=3, 500 -> 1,000 inlined calls that branch: $JF1 -> $JF2 (bound 3x)"; fi
    fi
fi
unset CYRIUS_IR

# ── IN: a marked accessor is replayed, not called ──────────────────────────────────────────────────────────────
IN_FNS="TOKTYP TOKVAL PEEKT PEEKV S64 L64 GCP SCP GTCNT GTI STI GINFN GNPOS SNPOS SPSC GPSC GLTYPE GBL GFLG GESTYPE
SESTYPE SESVAR SEXW GFDS GFLC GLPTRP GLSPAN GLW128 GLBOOL GCLINE SCLINE GIDEP GSDEP _rd_exit _W128_IS _w128_lchk _PK_IS
_pk_word _ps_step _lt_spsc _pm_bit _pd_label_at _pexpr_bit_ps _pexpr_ovf_name _TYPE_CHECK_ENABLED _IS_FN_KW
PP_LEXST_INSTR"
(cd "$ROOT" && CYRIUS_SYMS="$D/in.syms" "$CC" < src/main.cyr > "$D/in.img" 2> "$D/in.err") || true
awk 'p == "#inline" && /^fn / { sub(/^fn /, ""); sub(/\(.*/, ""); print } { p = $0 }' \
    $(find "$ROOT/src" -name '*.cyr') > "$D/in.marked"
if [ ! -s "$D/in.img" ] || [ ! -s "$D/in.syms" ]; then
    echo "FAIL: $G [IN]: src/main.cyr under CYRIUS_SYMS wrote no image or no symbols"; sed -n 1,5p "$D/in.err"; FAIL=1
else
    # The image is loaded at 0x400000 from its first byte, so a byte's address is that and its place in the file.
    od -An -v -t u1 "$D/in.img" | awk -v list="$IN_FNS" '
        function hex(s,   i, v) { v = 0; for (i = 1; i <= length(s); i++) v = v * 16 + index("0123456789abcdef", substr(s, i, 1)) - 1; return v }
        FILENAME == ARGV[1] { at[hex($1)] = $2; there[$2] = 1; next }
        FILENAME == ARGV[2] { marked[$1] = 1; want[$1] = 1; next }
        {
            for (i = 1; i <= NF; i++) {
                n++; op = b1; b1 = b2; b2 = b3; b3 = b4; b4 = $i
                if (op != 232 && op != 233) continue
                to = b1 + 256 * b2 + 65536 * b3 + 16777216 * b4
                if (to >= 2147483648) to -= 4294967296
                to += 4194304 + n
                if (to in at) { calls[at[to]]++; all++ }
            }
        }
        END {
            k = split(list, l, /[ \n]+/)
            for (i = 1; i <= k; i++) {
                want[l[i]] = 1
                if (!(l[i] in there)) { print "FAIL", l[i] " is not a fn of the image (IN_FNS names it)"; continue }
                if (!(l[i] in marked)) print "FAIL", l[i] " has no `#inline` on the line above it"
            }
            for (f in want) { sum += calls[f]; fns++; if (calls[f] >= 64) print "FAIL", f " is called at " calls[f] " places (bound 64): its `#inline` is lost or not replayed" }
            if (all < 10000) print "FAIL", "only " all + 0 " calls between the fns of the image were read: the image or the reader changed"
            print "SUM", sum + 0, fns, all + 0
        }' "$D/in.syms" "$D/in.marked" - > "$D/in.out"
    if grep -q '^FAIL ' "$D/in.out"; then sed -n "s/^FAIL /FAIL: $G [IN]: /p" "$D/in.out" | sort; FAIL=1
    elif ! grep -q '^SUM ' "$D/in.out"; then echo "FAIL: $G [IN]: the image was not read"; FAIL=1
    else echo "  ok [IN] $(awk '$1 == "SUM" { print $2 " calls to the " $3 " fns marked #inline, of " $4 " calls in the image" }' "$D/in.out") (bound 64 each)"; fi
fi

if [ "$FAIL" -ne 0 ]; then exit 1; fi
echo "PASS: $G"
exit 0
