# Perl::Pure::Native

Call a C function that transforms bytes using a prebuilt Perl bridge.
The module bundles bridges for Linux and macOS on amd64 and arm64.

Compile just [reverse.c](eg/reverse.c) with a C compiler. It uses
standard C headers and exports a single function named `reverse`.

```sh
cc -O3 -shared -fPIC eg/reverse.c -o reverse.so
perl -Ilib eg/reverse.pl hello
# olleh
```

```perl
use v5.24;
use Perl::Pure::Native;

my $lib = Perl::Pure::Native->load('./reverse.so');
my $reverse = $lib->function('reverse');
say $reverse->('hello');
```

Every bound function must have this signature, with any exported name.

```c
size_t reverse(const unsigned char *in, size_t len,
               unsigned char *out, size_t capacity);
```

Return the number of bytes written or `SIZE_MAX` for failure (`undef` in
Perl). Empty output is valid. The bridge provides 16,385 bytes of output
space. Compile the library once for each target you distribute to.
Running it requires only the library, this module and core Perl modules.

**Experimental.** Only bind trusted functions with the exact signature.
An incompatible library or a buffer overrun can crash Perl.
See the [development notes](develop/README.md) for compatibility,
embedded libraries, tests and bridge rebuilds.

## See also

- [FFI::Platypus](https://metacpan.org/pod/FFI::Platypus) and
  [Affix](https://metacpan.org/pod/Affix) let you specify argument and
  return types for C functions with other signatures.
- [P5NCI](https://metacpan.org/pod/P5NCI) is an earlier example of a
  shared bridge that calls functions by address.

See [related CPAN modules](develop/prior-art.md) for a comparison of
calling conventions and distribution options.
