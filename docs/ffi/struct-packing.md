# Struct-packing pattern for C FFI

A C function that takes a struct by value, a float, a variable number of arguments, or more arguments than the two
conventions agree on cannot be called with `fncallN` or `callptr` ([fncall-abi.md](fncall-abi.md) has the exact
conditions). The way around it is a small C function, a **shim**, that takes the address of a flat struct with the
arguments in it. This page shows the pattern. Its examples are from mabda, the GPU library: the C side is its
`deps/wgpu_main.c`, the cyrius side the folded `lib/mabda.cyr`.

## The pattern

```
cyrius                        the shim, in C                the C API
──────                        ──────────────                ─────────
fill an Args struct     →     take an Args*           →     the real function,
fncall2(shim_fp,              build its descriptors         called as C calls it
        handle,               call the function
        &args)                return the result
```

The cyrius side is always one call with two arguments, a handle and an address, which is right on every target.

## Example 1: a struct by value

```c
void wgpuBufferMapAsync(
    WGPUBuffer buffer,
    WGPUMapMode mode,
    size_t offset,
    size_t size,
    WGPUBufferMapCallbackInfo cb   // a struct by value: needs a shim
);
```

The shim makes that struct itself:

```c
typedef struct {
    WGPUBuffer buffer;
    uint32_t   mode;
    size_t     offset;
    size_t     size;
    long*      status_ptr;
} MapArgs;

void shim_buffer_map(WGPUDevice device, MapArgs* args) {
    WGPUBufferMapCallbackInfo cb = {
        .mode = WGPUCallbackMode_AllowSpontaneous,
        .callback = c_on_buffer_mapped,
        .userdata1 = args->status_ptr,
    };
    wgpuBufferMapAsync(args->buffer, (WGPUMapMode)args->mode,
                       args->offset, args->size, cb);
    wgpuDevicePoll(device, true, NULL);
}
```

The cyrius side, with a struct:

```cyrius
struct MapArgs { buffer; mode; offset; size; status_ptr; }   # sizeof 40

fn map_sync(shim_fp, device, buffer, mode, offset, size): i64 {
    var status = 0;
    var args = MapArgs { buffer, mode, offset, size, &status };
    fncall2(shim_fp, device, &args);
    return status;
}
```

or with an address and offsets, which is the same to C:

```cyrius
var args = alloc(40);
store64(args, buffer);
store64(args + 8, mode);
store64(args + 16, offset);
store64(args + 24, size);
store64(args + 32, &status);
fncall2(shim_fp, device, args);
```

**A shim need not pack.** mabda's own (`wgpu_shim_buffer_map`) takes `(device, buffer, mode, offset, size, status_ptr)`,
six plain words, and `wgpu_buffer_map_sync` calls it with `fncall6`. And a C function that takes six plain words needs
no shim: `wgpuCommandEncoderCopyBufferToBuffer` is called directly. Pack when the words are too many, or when a
descriptor has to be built, as in the next example.

## Example 2: a descriptor with structs in it

```c
WGPURenderPassEncoder wgpuCommandEncoderBeginRenderPass(
    WGPUCommandEncoder encoder,
    const WGPURenderPassDescriptor* descriptor
);
```

The descriptor goes by address, so the call itself would be right. But it holds an array, two pointers to structs and a
string view, and its layout changes with wgpu's version. Written with `store64` from cyrius it would break without a
word. The shim owns it:

```c
typedef struct {
    const WGPURenderPassColorAttachment*        color_attachments;
    uint64_t                                    color_attachment_count;
    const WGPURenderPassDepthStencilAttachment* depth_stencil;     // or NULL
    const WGPUPassTimestampWrites*              timestamp_writes;  // or NULL
    const char*                                 label;             // or NULL
} WgpuBeginPassArgs;

WGPURenderPassEncoder wgpu_shim_command_encoder_begin_render_pass(
    WGPUCommandEncoder encoder, const WgpuBeginPassArgs* args) {
    WGPURenderPassDescriptor desc = {0};
    if (args->label) {
        desc.label.data = args->label;
        desc.label.length = mabda_label_len(args->label);
    }
    desc.colorAttachmentCount = (size_t)args->color_attachment_count;
    desc.colorAttachments = args->color_attachments;
    desc.depthStencilAttachment = args->depth_stencil;
    desc.timestampWrites = args->timestamp_writes;
    return wgpuCommandEncoderBeginRenderPass(encoder, &desc);
}
```

cyrius fills the five words and calls `fncall2(shim_fp, encoder, args)`.

## Design notes

### Layout

Keep the struct flat. The simplest rule is that every field is 8 bytes: a pointer, or an integer made wide. Then the
cyrius struct, the C struct and `store64(args + 8 * n, v)` agree.

Narrow fields work too, with one rule: **a cyrius struct has no padding**. Its fields lie one behind the other in the
order of their declaration, and it ends with the last one. So it is the C struct when C needs no padding either: every
field at a multiple of its own size, and the whole a multiple of the largest. Where C pads, write the padding as a field:

```cyrius
# C: struct Info { bool flag; enum Kind kind; float gain; double time; const char* name; };
struct Info { flag: u8; pad0: u8[3]; kind: i32; gain: f32; pad1: u32; time: f64; name: cstring; }   # 32 bytes too
```

| C | cyrius field |
|---|---|
| `int8_t` to `int32_t`, `uint8_t` to `uint32_t` | `i8` to `i32`, `u8` to `u32` |
| `int`, an `enum` | `i32` |
| `float`, `double` | `f32`, `f64` |
| `bool` | `u8` |
| `size_t`, `int64_t`, a pointer | no type, `i64`, `*T`, `cstring` |

⚠ A cyrius field of type `bool` or of an enum's type is 8 bytes. `struct { kind: i32; time: f64; }` is 12 bytes with
`time` at 4; C's has 16, with `time` at 8. (`u8`, `u16`, `u32` and `f32` fields are narrow since 6.7.10.) The widths of
all field types: [guide](../guides/cyrius-guide.md#field-types-v6610).

### Lifetime

The args struct has to live until the call returns, and no longer. A C API that keeps the address, for a callback that
reads it later, needs a copy that the shim makes. ⚠ A pointer inside the struct has its own lifetime: in example 1 the
callback writes through `status_ptr`, so the shim waits for it with `wgpuDevicePoll` before it returns.

### Errors

Give a shim an `int64_t` or a pointer as its result: 0 for success and a negative number for an error, as cyrius's system
calls have it. ⚠ Not an `int`: C leaves the upper half of the register undefined, so on x86_64 and aarch64 a -1 arrives
as 4294967295 and `r < 0` is false.

### Build

`cyrius build` compiles cyrius alone. No key of `cyrius.cyml` names a C source (`cyrius help manifest` lists the keys).
The shims are built by the C compiler with the rest of the C side, which gives cyrius their addresses: in mabda that
is the launcher, `deps/wgpu_main.c` ([fncall-abi.md](fncall-abi.md#c-code-of-glibc-needs-glibcs-fs) says what a launcher
is for). `object;` as the first line of the entry file makes cyrius's side an object for the C linker.

## See also

- [fncall-abi.md](fncall-abi.md): the calling conventions, and when a call can be direct.
- `lib/fnptr.cyr`: `fncall0` to `fncall8`.
