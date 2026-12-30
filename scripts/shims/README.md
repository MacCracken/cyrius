# scripts/shims/

Shell scripts that the `cyrius` command starts. They are not for use by hand.

| Script | Command | What it is |
|---|---|---|
| `cyrius-repl.sh` | `cyrius repl` | The whole of the command. No Cyrius program does this yet. |

**Where the command looks.** `cmd_repl` in `cbt/quality.cyr` takes `./scripts/shims/cyrius-repl.sh` in a cyrius checkout
and `~/.cyrius/bin/cyrius-repl.sh` in an install.

**How it ships.** `cyrius.cyml` lists it under `[release] scripts`. The installer and the release builders look for each
name of that list here first, then in `scripts/`.

**When it goes.** When a Cyrius program does the same, the script is deleted and `cmd_repl` starts the program, as `cyrius
init` and `cyrius port` start `programs/cyrius-init.cyr`.
