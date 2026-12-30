# Perl::Standalone::Native

Call a C function from Perl with one or two byte strings in and one byte string out.
Write ordinary C using standard headers. You can ship the compiled code in
a Perl module so your users need no compiler or separate copy of your library.

Perl::Standalone::Native requires Perl 5.24 or later and core modules. It includes
prebuilt bridges for the following platforms.

| Platform | Architectures |
| --- | --- |
| FreeBSD | amd64, arm64 |
| Linux | amd64, arm64, i686, ARMv7 hard-float |
| macOS | amd64, arm64 |
| Windows (Strawberry Perl) | amd64 |

## Package a C function

Start with [reverse.c](eg/reverse.c). After installing Perl::Standalone::Native,
run this command from the example directory.

```sh
perl-standalone-native --module My::App::Images reverse.c
```

This compiles for the current platform and writes `lib/My/App/Images.pm`.
Run [embedded.pl](eg/embedded.pl) with `perl -Ilib embedded.pl hello`.

```perl
use v5.24;
use My::App::Images;
use Perl::Standalone::Native;

my $lib = Perl::Standalone::Native->load(My::App::Images::images());
my $reverse = $lib->function('reverse');
say $reverse->('hello');  # olleh
```

To try the command from a checkout, use
`perl -Ilib script/perl-standalone-native --module My::App::Images eg/reverse.c`
from the repository root. If a Windows installer supplies only the
extensionless script, use `perl -S perl-standalone-native` with the installation's
`bin` directory on `PATH`.

## Ship to multiple platforms

Build one shared library per target with your own toolchain. Package all
the targets you want to ship in a single invocation. Each run replaces
the generated module.

```sh
perl-standalone-native --module My::App::Images \
  --image darwin-arm64=out/mac/reverse.dylib \
  --image linux-amd64=out/linux/reverse.so \
  --image windows-amd64=out/windows/reverse.dll
```

The loader chooses the matching image at runtime. Any external libraries
your code links against must also be available. See the
[command documentation](script/perl-standalone-native) for all target names.

## Load a library directly

For local development, you can also load a file. On FreeBSD, Linux or
macOS, run the example from the repository root.

```sh
cc -O3 -shared -fPIC eg/reverse.c -o reverse.so
perl -Ilib eg/reverse.pl hello
# olleh
```

On Windows, use `gcc -O3 -std=c11 -shared eg/reverse.c -o reverse.dll` and the same
Perl command. In your application, pass the path to `load`.

```perl
my $lib = Perl::Standalone::Native->load('./reverse.so');
```

## Calling convention

Use `function` for a single input.

```c
size_t reverse(const unsigned char *in, size_t len,
               unsigned char *out, size_t capacity);
```

Use `function2` to pass two inputs separately. For example, you can reuse
a large index without concatenating it with each query.

```perl
my $search = $lib->function2('search');
my $result = $search->($index, $query);
```

```c
size_t search(const unsigned char *index, size_t index_len,
              const unsigned char *query, size_t query_len,
              unsigned char *out, size_t capacity);
```

Read each input within its length and write at most `capacity` bytes (currently 16,401).
Return the number of bytes written or `SIZE_MAX` for failure (`undef` in
Perl). Empty output is valid. All buffers expire on return.
The bridge does not clear the output buffer after the call.

**Experimental.** Only bind trusted functions with the exact signature.
An incompatible library or a buffer overrun can crash Perl.
See the [development notes](develop/README.md) for compatibility,
tests and bridge rebuilds.

## See also

- [FFI::Platypus](https://metacpan.org/pod/FFI::Platypus) and
  [Affix](https://metacpan.org/pod/Affix) let you specify argument and
  return types for C functions with other signatures.
- [P5NCI](https://metacpan.org/pod/P5NCI) is an earlier example of a
  shared bridge that calls functions by address.

See [related CPAN modules](develop/prior-art.md) for a comparison of
calling conventions and distribution options.
