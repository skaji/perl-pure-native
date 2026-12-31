# Developing the native bridge

See [Refresh the bundled bridge](refresh-bridge.md) to regenerate the
images on GitHub Actions and [Release checklist](release.md) to rehearse
a CPAN release.

## Run the example and tests

Run from the repository root. The example uses the checked-in
[bridge images](../lib/Perl/Standalone/Native/Bridge/).

```sh
cc -O3 -shared -fPIC eg/reverse.c -o reverse.so
perl -Ilib eg/reverse.pl hello
prove -lr t xt
```

On Windows use `gcc -O3 -std=c11 -shared eg/reverse.c -o reverse.dll` instead
of the first command. See [Windows AMD64](windows.md) for the DLL lifetime
and the Strawberry Perl requirements.

The tests under `t/` need no compiler. On supported Perls,
[`t/reverse.t`](../t/reverse.t) loads the prebuilt [example images](../t/lib/My/App/Images/)
and calls `reverse` through the bundled bridge. Other Perls skip this test
before loading the images. The bridge test under `xt/`
builds a temporary library with two symbols and exercises both file
and embedded loading, including nested calls to different functions.
The CLI test compiles a source file, repackages the resulting library
and runs a single-file Perl application. Set `PSN_REQUIRE_BRIDGE=1` to
fail if the current target is unsupported.

## Refresh the reverse test images

After changing [reverse.c](../eg/reverse.c), rebuild all target libraries
from the same revision. Run these commands from the repository root.

On macOS, build both bundles with Apple Clang.

```sh
mkdir -p native-build
for target in arm64 amd64; do
  cpu=$target
  if [ "$target" = amd64 ]; then cpu=x86_64; fi
  cc -Os -std=c11 -ffreestanding -fno-stack-protector -bundle \
    -arch "$cpu" -mmacosx-version-min=11.0 eg/reverse.c -o "native-build/reverse-darwin_$target"
done
```

On each FreeBSD architecture, build the native library with Clang.

```sh
mkdir -p native-build
target=$(perl -Ilib -MPerl::Standalone::Native -e 'print Perl::Standalone::Native::target()')
cc -Os -std=c11 -ffreestanding -fno-stack-protector -fPIC -shared -nostdlib \
  -Wl,-z,defs,-z,now,-z,relro,-z,noexecstack,--build-id=none,-s \
  eg/reverse.c -o "native-build/reverse-$target"
```

On Linux, use the GNU and MinGW-w64 toolchains to build the Linux and
Windows libraries without a dependency on a particular C runtime.

```sh
mkdir -p native-build
for arch in amd64 arm arm64 i686; do
  case "$arch" in
    amd64) cc=x86_64-linux-gnu-gcc ;;
    arm)   cc=arm-linux-gnueabihf-gcc ;;
    arm64) cc=aarch64-linux-gnu-gcc ;;
    i686)  cc=i686-linux-gnu-gcc ;;
  esac
  "$cc" -Os -std=c11 -ffreestanding -fno-stack-protector -fPIC -shared -nostdlib \
    -Wl,-z,defs,-z,now,-z,relro,-z,noexecstack,--build-id=none,-s \
    eg/reverse.c -o "native-build/reverse-linux_$arch"
done
x86_64-w64-mingw32-gcc -Os -std=c11 -ffreestanding -fno-stack-protector -shared -nostdlib \
  -Wl,--entry,0,--no-insert-timestamp,--disable-auto-image-base,--dynamicbase,--nxcompat,-s \
  eg/reverse.c -o native-build/reverse-windows_amd64.dll
```

Collect all files in `native-build/` and regenerate the example modules
in a single invocation. Keep these fixtures under `t/lib` so it stays out of
the installed library.

```sh
perl -Ilib script/perl-standalone-native --module My::App::Images --output-dir t/lib \
  --image darwin_amd64=native-build/reverse-darwin_amd64 \
  --image darwin_arm64=native-build/reverse-darwin_arm64 \
  --image freebsd_amd64=native-build/reverse-freebsd_amd64 \
  --image freebsd_arm64=native-build/reverse-freebsd_arm64 \
  --image linux_amd64=native-build/reverse-linux_amd64 \
  --image linux_arm=native-build/reverse-linux_arm \
  --image linux_arm64=native-build/reverse-linux_arm64 \
  --image linux_i686=native-build/reverse-linux_i686 \
  --image windows_amd64=native-build/reverse-windows_amd64.dll
prove -lv t/reverse.t
```

## Call a library

[reverse.c](../eg/reverse.c) needs only standard C headers. Each
exported function takes one or two input pointer and length pairs followed by an
output pointer and capacity. Return the output length or `SIZE_MAX`
on failure. Do not retain any buffer pointers. The output buffer lives
on the C stack and holds 16,401 bytes. A check after the call cannot
protect against a write past its end.

```perl
my $library = Perl::Standalone::Native->load_file('./reverse.so');
my $reverse = $library->function('reverse');
```

The loader resolves paths relative to the current directory. It keeps
libraries mapped. Save each function reference for repeated calls. Only use trusted
symbol names with the exact signature. Dynamic symbol lookup can also
find functions in dependencies and cannot check their types.

Use [perl-standalone-native](../script/perl-standalone-native) to distribute a
library as Perl data. Each target module defines an `image()` function
that returns a hash reference. The encoder uses this representation:

```perl
use Compress::Zlib qw(compress);
use MIME::Base64 qw(encode_base64);

my $image = { target => $target, data => encode_base64(compress($bytes, 9)) };
my $lib = Perl::Standalone::Native->load_image($image);
```

Verify the binaries before packaging. At runtime, `load('My::App::Images')`
selects the module using `Perl::Standalone::Native::target()` and checks
the target declared in the image.

## Make a single-file application

In a clean staging directory, put your generated image module and the
runtime under `lib/`. App::FatPacker includes every Perl module in that
directory. For example, from a checkout on Unix, with `fatpack` installed,
run the following commands. The staging directory must be empty to avoid
including unrelated modules.

```sh
stage=$(mktemp -d)
perl -Ilib script/perl-standalone-native --module My::App::Images --output-dir "$stage/lib" eg/reverse.c
target=$(perl -Ilib -MPerl::Standalone::Native -e 'print Perl::Standalone::Native::target()')
mkdir -p "$stage/lib/Perl/Standalone/Native/Bridge"
cp "lib/Perl/Standalone/Native/Bridge/$target.pm" "$stage/lib/Perl/Standalone/Native/Bridge/"
cp lib/Perl/Standalone/Native.pm "$stage/lib/Perl/Standalone/"
cp lib/Perl/Standalone/Native/Memfd.pm lib/Perl/Standalone/Native/Windows.pm "$stage/lib/Perl/Standalone/Native/"
cp eg/embedded.pl "$stage/"
(cd "$stage" && fatpack file embedded.pl > reverse.pl)
perl "$stage/reverse.pl" hello
```

For a portable script, replace the C source argument with one `--image`
per target and copy the matching bridge files. The fatpacked script still needs a compatible Perl and any
shared libraries required by the application code.

## Debug a bridge build locally

Use [Update bridge](refresh-bridge.md) for distribution. To debug a single
target, use a C11 compiler and GNU binutils on FreeBSD or Linux, Xcode
command line tools on macOS or Strawberry Perl's GCC and binutils on
Windows. On FreeBSD, install Perl and binutils with `pkg install perl5 binutils`.

```sh
perl develop/build-bridge.pl
perl develop/embed-bridge.pl
perl -Inative-build/lib -Ilib xt/bridge.t
```

The build checks the exported entry points and imported symbols. On
Unix the only Perl imports are `Perl_call_pv`, `Perl_get_sv`,
`Perl_sv_2pv_flags` and `Perl_sv_setpvn`. Windows resolves those names
at runtime. The build script accepts an optional architecture on macOS
(`amd64`, `arm64`) and Linux (`amd64`, `arm`, `arm64`, `i686`). Linux
cross-builds require the matching GNU cross compiler and binutils. Pass
the full target name to `develop/embed-bridge.pl` after a cross-build and
test the result on that target. Leave local images under `native-build/`.

## Calling convention

[bridge.c](../native/bridge.c) exports four XSUB entry points shared by
all user libraries. The loader selects one using Perl's multiplicity
setting and the change in the return type of `Perl_call_pv` in Perl 5.40.
The module requires Perl 5.24 or later. Development releases and newer
stable releases use the same [ABI checks](../lib/Perl/Standalone/Native.pm).
Taint mode is excluded.

The binding assumes that `DynaLoader::dl_find_symbol` returns the numeric
address of the function on these platforms. Perl packs the address at
pointer width, then appends one byte for the input count (1 or 2). On
32-bit Linux, a Perl built with 64-bit integers still needs a four-byte
function pointer.

Perl localizes the binding, both inputs and the output for nested calls.
The XSUB reuses the caller's stack mark to invoke `_collect`, then uses
the input count in the binding to select the C function type and pass
the validated inputs. On builds with `-DPERL_RC_STACK`, Perl wraps the
ordinary XSUB installed by `DynaLoader::dl_install_xsub`. The wrapper
copies the argument pointers and adjusts the mark, so the same bridge
can pass them to `_collect` on either stack.

To test this path, build Perl with `-Accflags=-DPERL_RC_STACK` and run
`PSN_REQUIRE_BRIDGE=1 prove -lr t xt` with that Perl first on `PATH`.

The bridge does not dereference interpreter structures.
Passing the checks does not guarantee compatibility with a new Perl
release. A crash cannot be caught with `eval`.

## Loading embedded libraries

On Linux amd64 and arm64 the loader first tries a sealed memfd and keeps
its descriptor open because the dynamic linker can cache its pathname.
Worker threads skip this path. FreeBSD, macOS, 32-bit Linux and the Linux
fallback use a private file under `/tmp` and remove it after loading.
This requires a filesystem that permits executable mappings. Select
`file` before the first load if a sandbox terminates processes that
attempt the memfd syscall.

See [the ABI experiments](abi/README.md) for three alternative ways to
invoke the same C transform and compare the dependencies and overhead.

## Related work

See [related CPAN modules](prior-art.md) for earlier Perl interfaces to C
and tools for distributing native libraries.
