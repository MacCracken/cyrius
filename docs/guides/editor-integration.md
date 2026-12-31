# Editor setup

Cyrius has a language server, `cyrius-lsp`. It gives an editor errors and warnings, go to definition, references, hover,
an outline, a search over all symbols and highlighting.

[Is it installed?](#is-it-installed) · [Claude Code](#claude-code) · [VS Code](#vs-code) · [Neovim](#neovim) ·
[Another editor](#another-editor) · [When something is wrong](#when-something-is-wrong) ·
[What the server does](#what-the-server-does) · [How it checks a file](#how-it-checks-a-file)

## Is it installed?

`which cyrius-lsp`. Every Linux and macOS install has it in `~/.cyrius/bin/`. An editor takes its PATH when it starts, so
start it again after the install.

The Windows install has none: the server does not compile for Windows yet.

In a checkout of the cyrius repository, `cyrius lsp` builds the server and installs it as
`$CYRIUS_HOME/bin/cyrius-lsp` (`~/.cyrius` when `CYRIUS_HOME` is not set). `cyriusly setup` installs it with the rest of the
toolchain.

## Claude Code

Install the plugin once, for yourself. Every Cyrius project on the machine then has the server, and no project needs a file
of its own.

```
/plugin marketplace add MacCracken/cyrius-plugins
/plugin install cyrius-lsp@cyrius-plugins
```

It finds the server when `~/.cyrius/bin` is not on Claude Code's PATH, too. The same
[marketplace](https://github.com/MacCracken/cyrius-plugins) has `cyrius-agent`, skills for writing Cyrius.

Do not put an `.lsp.json` into each project: the copies drift apart.

## VS Code

[`editors/vscode/`](../../editors/vscode/) in the cyrius repository is a small extension. It starts `cyrius-lsp` from
`$CYRIUS_HOME/bin/` (`~/.cyrius/bin/`), `~/.local/bin/` or `/usr/local/bin/`, and it has a grammar for highlighting and the
settings for brackets and comments. It knows `.cyr` files only. Run `npm install` in the folder first: it needs
`vscode-languageclient`.

## Neovim

[`editors/neovim.lua`](../../editors/neovim.lua) goes into your `init.lua`. It makes `.cyr` the file type `cyrius` and starts
`cyrius-lsp` from the PATH. The project is the nearest folder above the file that holds a `cyrius.cyml` or a `.git`.

## Another editor

Any editor that speaks the Language Server Protocol can start it:

| Setting | Value |
|---|---|
| Command | `cyrius-lsp`, without arguments. It talks over standard input and output |
| Root of a project | the folder that holds `cyrius.cyml` |
| Comment | `#` |
| Files | `.cyr`, and the five below |

| Extension | What it holds |
|-----------|---------------|
| `.cyr`    | source and library modules |
| `.tcyr`   | tests (`cyrius test`) |
| `.bcyr`   | benchmarks (`cyrius bench`) |
| `.fcyr`   | fuzz harnesses (`cyrius fuzz`) |
| `.scyr`   | soak tests (`cyrius soak`, in `tests/scyr/`) |
| `.smcyr`  | quick checks (`cyrius smoke`, in `tests/smcyr/`) |

A tool that reads an `.lsp.json` takes this one:

```json
{
  "cyrius": {
    "command": "cyrius-lsp",
    "args": [],
    "extensionToLanguage": {
      ".cyr":   "cyrius",
      ".tcyr":  "cyrius",
      ".bcyr":  "cyrius",
      ".fcyr":  "cyrius",
      ".scyr":  "cyrius",
      ".smcyr": "cyrius"
    }
  }
}
```

## When something is wrong

The server writes what it does to standard error. Most editors show that in their LSP log.

- **No errors are shown.** Is `cyrius-lsp` on the PATH that the editor started with? Has the file one of the six
  extensions? The log names the compiler and the `cyrius` command it found (`[cyrius-lsp] found cycc: …`).
- **An error stays although you corrected it.** The server compiles the file on the disk, not the text in the editor.
  Save the file.
- **An error is in another file than you expect.** The log names what was compiled, for example
  `compiling unit src/main.cyr (fragment, x86_64 Linux)`. See [How it checks a file](#how-it-checks-a-file).
- **A `.cyr` file that is not Cyrius is full of errors.** Name it under [`[lsp] skip`](#files-that-are-never-compiled).
- **The editor takes the file for another language.** Set its language to Cyrius by hand.

## What the server does

| Request | Answer |
|---|---|
| `textDocument/didOpen`, `didSave`, `didChange` | the file is compiled, and its errors and warnings are sent |
| `textDocument/definition` | where a name is declared, across included files |
| `textDocument/hover` | what kind of thing it is, and where it is declared |
| `textDocument/references` | every use |
| `textDocument/documentSymbol` | the outline of a file |
| `workspace/symbol` | a search over every indexed file, upper and lower case alike |
| `textDocument/semanticTokens/full` | colors for functions, variables, structs, enums, enum members, keywords and parameters |
| `initialize`, `initialized`, `shutdown`, `exit` | the protocol's own |
| any other request | the protocol's error -32601, *method not found* (6.8.8; until then no answer) |
| any other notification | nothing |

Literals, operators, comments and the names of built-in types get no color from the server. An editor colors them from its
grammar. For VS Code that is
[`cyrius.tmLanguage.json`](../../editors/vscode/syntaxes/cyrius.tmLanguage.json).

### Which compiler it runs

It looks for `cycc` and for the `cyrius` command in this order: `$HOME/.cyrius/bin/`, the folder that `cyrius-lsp` itself is
in, `./build/`, `/usr/local/lib/cyrius/`, `$CYRIUS_HOME/`. (On macOS it knows its own folder only when it was started with a
path.)

In a project, `cyrius` then uses the version that `cyrius.cyml` names, so the errors are the ones `cyrius build` gives.
That version has to be installed. A file outside every project is checked with the version that the server found, whatever
project the server was started in.

## How it checks a file

**A file outside a project** is checked as `cyrius check <file>` checks it from the server's working directory.

**A file in a project** is rarely a whole program. `src/frontend/parse/ctrl.cyr` is an `include` of `src/main.cyr`, and
uses names that the files before it declare. So the server compiles the file's *unit*, the program that includes it, with
`cyrius check --with-deps --no-redirect <entry>` from the project's root. A folder tree with a `cyrius.cyml` is a project.

| The file | What is compiled | What you see |
|---|---|---|
| **itself**: the manifest's `[build] entry`, a `.cyr` that no other file includes, or a test | the file | its errors, and those of each file it includes |
| **fragment**: another file includes it | that entry | its errors, and those of the entry's other files |
| **peer**: an entry includes it only for Windows, AGNOS, Intel macOS or UEFI, and the server runs on x86_64 Linux | that entry, for that target | its errors, and those of the other open files of this kind |
| **note**: only a target includes it that this server cannot compile for (on x86_64 Linux: aarch64, riscv64 and bytecode; on every other machine: any but its own) | nothing | one line that says so |
| **skip**: `[lsp] skip` names it | nothing | nothing |

When several entries include a file, the manifest's entry is taken if it is one of them, then the one with the fewest
includes on the way, then the first by path. A test's includes make nothing a fragment. To know who includes whom, the
server reads every `.cyr` of the project but those in hidden folders, in `build/` and `dist/` at the root, and in a
folder with a `cyrius.cyml` of its own. It follows an `include` that stands at the start of its line.

A fragment or peer without errors of its own whose unit has errors elsewhere gets one line of information: `checked as part
of src/main.cyr, which has 2 errors in other files`. It goes when they are gone.

**Where an error is shown.**

- At the column that the compiler names, up to the end of the line, in the file that the compiler names. An error in an
  included file is shown there. `<source>` is the unit's entry.
- An error without a place is on the first line of the open file, a warning without one on the first line of the entry.
- When a file that had errors has none any more, the server clears its list.

**The library.** A file in `lib/` is checked by itself, as `include "lib/<module>.cyr"`, without the project's
dependencies. A part of a module for one system, such as `lib/syscalls_windows.cyr`, is checked through the module that
includes it, for that system. The server writes this one line into a private folder under `$TMPDIR` and removes it
afterwards.

**What is kept.** The server remembers which file includes which, and what each unit gave, and looks at the times and sizes
of the files before it uses either again. So ten open fragments of one entry cost one compile. The compiler's own
`src/main.cyr` takes about half a second.

### Files that are never compiled

`[lsp] skip` in `cyrius.cyml` lists files by their path from the project's root. It is for a `.cyr` that is not Cyrius
source, or one that only another compiler builds. The cyrius repository has:

```toml
[lsp]
skip = ["bootstrap/cybs.cyr", "src/main_aarch64_native.cyr"]
# bootstrap/cybs.cyr: assembly for the seed
# src/main_aarch64_native.cyr: built only by the aarch64 compiler
```
