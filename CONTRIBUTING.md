# Contributing to Cyrius

## Development Process

1. **Bootstrap**: `sh bootstrap/bootstrap.sh`
2. **Build compiler**: `cat src/main.cyr | ./build/cycc > /tmp/cycc && chmod +x /tmp/cycc`
3. **Make one change** to the compiler or a library
4. **Self-host verify**: the new compiler compiles its own source byte-identical (`cycc == cycc`)
5. **Seed verify**, for any change under `src/` or `bootstrap/`: `sh scripts/seed-derive-cycc.sh`
6. **Test**: `sh scripts/check.sh`, every gate green

## Rules

- One change at a time. Test after each change, not after the feature is "done"
- Self-hosting must remain byte-identical, and the chain from the seed must hold
- No external dependencies — the entire toolchain bootstraps from a 29KB binary
- If a change breaks something: revert it, apply one change, test, repeat
- If you are stuck, stop and ask. Do not defer the work, split it or leave out the hard half: a bug is fixed whole
- When the compiler cannot compile valid Cyrius, fix the compiler, not the program
- A bug, a miscompile included, is a public issue. A vulnerability is not: see [SECURITY.md](SECURITY.md) for which is which

## Code Style

- Functions: `PascalCase` for compiler internals, `snake_case` for libraries
- Comments: `#` prefix, explain *why* not *what*
- No unnecessary abstractions — three similar lines > one premature helper

## License

All contributions are licensed under GPL-3.0-only.
