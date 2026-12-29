# Developing the native bridge

See the [CPAN release roadmap](roadmap.md) for planned CLI, bridge CI,
Windows and packaging work.

## Run the example and tests

Run from the repository root. The example uses the checked-in
[bridge images](../lib/Perl/Pure/Native/Bridge.pm).

```sh
cc -O3 -shared -fPIC eg/reverse.c -o reverse.so
perl -Ilib eg/reverse.pl hello
prove -lr t xt
```

The tests under `t/` need no compiler. The bridge test under `xt/`
builds a temporary library with two symbols and exercises both file
and embedded loading, including nested calls to different functions.

## Call a library

[reverse.c](../eg/reverse.c) needs only standard C headers. Each
exported function takes an input pointer and length followed by an
output pointer and capacity. Return the output length or `SIZE_MAX`
on failure. Neither pointer may be retained. The output buffer lives
on the C stack and holds 16,385 bytes. A check after the call cannot
protect against a write past its end.

```perl
my $library = Perl::Pure::Native->load('./reverse.so');
my $reverse = $library->function('reverse');
```

The loader resolves paths relative to the current directory. It keeps
libraries mapped and caches functions per library. Only use trusted
symbol names with the exact signature. Dynamic symbol lookup can also
find functions in dependencies and cannot check their types.

To distribute a library as Perl data, prepare one entry per target at
packaging time. Here `$bytes` holds the raw user library for `$target`.

```perl
use Compress::Zlib qw(compress);
use Digest::SHA qw(sha256_hex);
use MIME::Base64 qw(encode_base64);

$images->{$target} = [sha256_hex($bytes), encode_base64(compress($bytes, 9))];
```

At runtime call `Perl::Pure::Native->load($images)->function('reverse')`.
The digest detects packaging errors. Trust must come from the distribution.
Earlier images that linked the transform into a private bridge must be
rebuilt as standalone libraries.

## Rebuild the bridge

Only maintainers updating the bridge need this step. Use a C11 compiler
and binutils on Linux or Xcode command line tools on macOS. The build
checks that the only Perl imports are `Perl_call_pv`, `Perl_get_sv`,
`Perl_sv_2pv_flags` and `Perl_sv_setpvn`.

```sh
perl develop/build-bridge.pl
perl develop/embed-bridge.pl
perl -Inative-build/lib -Ilib xt/bridge.t
```

The build script accepts an optional architecture (`amd64` or `arm64`).
Linux cross-builds require the matching GNU cross compiler and binutils.
Build each OS on its own toolchain. Collect all four verified
`native-build/bridge-<os>-<arch>` files before updating the tracked module.

```sh
perl develop/embed-bridge.pl darwin-arm64 darwin-amd64 linux-arm64 linux-amd64
perl -Inative-build/lib -Ilib xt/bridge.t
cp native-build/lib/Perl/Pure/Native/Bridge.pm lib/Perl/Pure/Native/
prove -lr t xt
```

## Calling convention

[bridge.c](../native/bridge.c) exports four XSUB entry points shared by
all user libraries. The loader selects one using Perl's multiplicity
setting and the change in the return type of `Perl_call_pv` in Perl 5.40.
The module requires Perl 5.24 or later. Development releases and newer
stable releases use the same [ABI checks](../lib/Perl/Pure/Native.pm).
Taint mode and builds advertising `-DPERL_RC_STACK` are excluded.

The binding assumes that `DynaLoader::dl_find_symbol` returns the numeric
address of the function on these platforms. Perl packs this address once
per symbol. Three dynamically localized variables hold the binding, input
and output so nested calls restore all three. The XSUB reuses the caller's
stack mark to invoke `_collect`, then copies the address into a function
pointer and calls it with the validated input. No interpreter structures
are dereferenced. Passing the checks does not guarantee compatibility
with a new Perl release. A crash cannot be caught with `eval`.

## Loading embedded libraries

Linux first tries a sealed memfd and keeps its descriptor open because
the dynamic linker can cache its pathname. Worker threads skip this
path. macOS and the Linux fallback use a private file under `/tmp` and
remove it after loading. Select `file` before the first load if a sandbox
terminates processes that attempt the memfd syscall.

See [the ABI experiments](abi/README.md) for three alternative ways to
invoke the same C transform and compare the dependencies and overhead.

## Future platforms

The [Windows design notes](windows.md) outline a proposed bridge DLL
for Strawberry Perl on AMD64 and the compatibility checks still needed.

## Related work

See [related CPAN modules](prior-art.md) for earlier Perl interfaces to C
and tools for distributing native libraries.
