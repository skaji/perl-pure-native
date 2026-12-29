# Perl::Pure::Native

Call a C function that transforms bytes using a prebuilt Perl bridge.
The module bundles bridges for Linux and macOS on amd64 and arm64.

Compile just [reverse.c](native/reverse.c) with a C compiler. It uses
standard C headers and exports a single function named `reverse`.

```sh
cc -O3 -shared -fPIC native/reverse.c -o reverse.so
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
