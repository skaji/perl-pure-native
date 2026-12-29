# Building and testing the byte bridge

Run commands from the repository root. The example needs a C11 compiler
and binutils on Linux or the Xcode command line tools on macOS. It uses
neither Perl headers nor a link-time dependency on libperl.

```sh
perl develop/build-native.pl
perl develop/embed-native.pl
perl -Ilib -Inative-build/lib eg/reverse.pl hello
prove -lr t xt
```

The build writes `native-build/reverse-<os>-<arch>`. The embedding step checks the
object format, CPU and entry point names, then writes a compressed image
and its SHA-256 digest to `native-build/lib/Perl/Pure/Native/Reverse.pm`.
The bridge tests skip if that module is absent. Generated files stay
under `native-build/` and are excluded from Git.

To run the example elsewhere, copy `lib/`, `native-build/lib/` and
`eg/reverse.pl`. The target needs only Perl and its core modules.
To package multiple targets, collect the corresponding binaries in
`native-build/` and list all desired targets in one invocation.

```sh
perl develop/embed-native.pl darwin-arm64 darwin-amd64 linux-arm64 linux-amd64
```

The build script accepts an optional architecture (`amd64` or `arm64`).
Linux cross-builds require the matching GNU cross compiler and binutils.
Build each OS on its own toolchain.

## Calling convention

[reverse.c](../native/reverse.c) implements [transform](../native/bridge.h).
It must stay within the supplied output capacity (16,385 bytes in this
example). Return the output length on success or `SIZE_MAX` on failure.
The buffer lives on the stack. A length check after the call cannot
protect against a C function that writes past its end.

[bridge.c](../native/bridge.c) exports four XSUB entry points per operation.
The loader selects one using Perl's multiplicity setting and the change
in the return type of `Perl_call_pv` in Perl 5.40. It accepts stable Perl
5.24 through 5.44 on little-endian 64-bit Linux and macOS, subject to
the checks in [target](../lib/Perl/Pure/Native.pm). Taint mode and builds
advertising `-DPERL_RC_STACK` are excluded.

The XSUB reuses the caller's stack mark to invoke the Perl callback
`_collect`. Two localized package variables hold the input and output
so nested calls restore their caller's values. This avoids dereferencing
Perl structures but still depends on the Perl ABI. Test new Perl releases
before extending the version range. A crash cannot be caught with `eval`.

## Loading

Linux first tries a sealed memfd and keeps its descriptor open because
the dynamic linker can cache its pathname. Worker threads skip this
path. macOS and the Linux fallback use a private file under `/tmp` and
remove it after loading. Select `file` before the first load if a sandbox
terminates processes that attempt the memfd syscall.

## ABI experiments

See [the ABI experiments](abi/README.md) for three alternative ways to
invoke the same C transform and compare the dependencies and overhead.
