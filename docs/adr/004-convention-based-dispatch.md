# ADR-004: Convention-Based Method and Trait Dispatch

**Status**: Accepted, amended by [ADR-007](007-traits.md) (6.7.0). The convention below, static dispatch by name, stands
**Date**: 2026-04-05
**Context**: Need OOP-like method calls without a type system or vtable infrastructure.

## Decision

Method dispatch uses naming conventions: `point.scale(2)` resolves to `Point_scale(&point, 2)`. No vtables, no dynamic dispatch, no runtime type checks.

## Rationale

- **Zero overhead**: Direct function call, no indirection
- **No type system needed**: The compiler just mangles names at compile time
- **Extensible**: Trait impls will add trait name to mangling: `Point_Display_format`
- **Already proven**: 5 crate rewrites use this pattern successfully

## Convention

```
struct Point { x; y; }
fn Point_scale(self, factor) { ... }    # Define
point.scale(2);                          # Call → Point_scale(&point, 2)
```

- `self` is always the first parameter (pointer to struct)
- The compiler builds the name `StructName_method` while it reads the call and looks it up as any function's
- Statement context: parser peeks ahead after `ident.name` to distinguish method call from field store

## Consequences

- Method names must be unique per struct (no overloading)
- No dynamic dispatch — caller must know the concrete type
- Trait objects (fat pointers) remain a library pattern (`lib/trait.cyr`), not compiler-native
- Future `impl` blocks will be syntactic sugar over this convention

## What changed since

*Read against the tree on 2026-12-30, 6.8.7.*

- **`impl` blocks, and traits that are checked** (6.7.0, [ADR-007](007-traits.md)). A method that is written in one has
  the same name, `Point_scale`, and the same direct call. A trait's method is reachable as `Point_Display_format` too,
  and has to be called so when two traits give `Point` a method of one name.
- **An untyped `self` in an `impl` is a `*Point`** and reads fields. In a function that is only named `Point_scale`, as
  above, it is a bare address, and `self.x` is refused.
- **Trait objects are part of the language as `dyn`** (6.7.8, ADR-007 §7): dispatch at run time, only where a
  destination asks for it. Every other call is static. `lib/trait.cyr` stays, unchecked.
