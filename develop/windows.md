# Proposed Windows support

Start with 64-bit Strawberry Perl on AMD64. The goal is to ship one
`windows-amd64` bridge DLL across supported Perl releases and keep the
runtime dependencies limited to Perl core modules and Windows system
libraries. This design has not been implemented or tested on Windows.

## Intended usage

A library author would compile only [reverse.c](../eg/reverse.c) with
MinGW GCC and verify that the DLL exports the name `reverse`. Use
`__declspec(dllexport)` or a module definition file if needed.

```sh
gcc -O3 -shared eg/reverse.c -o reverse.dll
```

```perl
use v5.24;
use Perl::Pure::Native;

my $lib = Perl::Pure::Native->load('./reverse.dll');
my $reverse = $lib->function('reverse');
say $reverse->('hello');  # olleh
```

Keep the [byte-buffer signature](README.md#call-a-library) and support
both a DLL path and an embedded image. End users would need no compiler,
Win32::API or FFI::Platypus.

## Resolve the Perl API at runtime

Perl's [Windows DynaLoader](https://github.com/Perl/perl5/blob/v5.44.0/ext/DynaLoader/dl_win32.xs)
already implements `dl_load_file`, `dl_find_symbol` and `dl_install_xsub`.
The application DLL can therefore use the same symbol lookup path as
on Unix. The bridge itself also needs four functions from the running
Perl interpreter.

Linking the bridge against a versioned import library would tie it to
a particular DLL name, such as `perl544.dll`. Instead, try the following
during bridge initialization.

1. Identify the Perl DLL already loaded by the interpreter. Verify how
   Strawberry Perl reports its name across releases. Use
   [GetModuleHandle](https://learn.microsoft.com/en-us/windows/win32/api/libloaderapi/nf-libloaderapi-getmodulehandlea)
   with an unambiguous module identity. Avoid searching for another Perl
   DLL on disk.
2. Resolve `Perl_call_pv`, `Perl_get_sv`, `Perl_sv_2pv_flags` and
   `Perl_sv_setpvn` with
   [GetProcAddress](https://learn.microsoft.com/en-us/windows/win32/api/libloaderapi/nf-libloaderapi-getprocaddress).
   Fail the load if any required export is missing.
3. Export the bridge entry points by name and keep the existing
   multiplicity and Perl 5.40 return-width checks. Verify the Windows
   calling convention and integer widths before enabling each ABI.

## Packaging and DLL lifetime

Extend target detection for `MSWin32` and validate the PE machine type,
bridge exports and imports before adding the fifth image to
[Bridge.pm](../lib/Perl/Pure/Native/Bridge.pm). Check that the import
table contains no version-specific Perl DLL.

Extract embedded DLLs into a private directory and load them by absolute
path. Windows can [prevent deletion of a mapped file](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-deletefilew).
Keep the DLL available while any callable can reference it. Test cleanup
after process exit, including interrupted runs, before choosing a cache
or temporary-file policy.

## First verification

Build the bridge once and run the same binary on multiple Strawberry
Perl releases spanning the 5.40 boundary. Start with the standalone
`reverse.dll` example. Then exercise embedded loading, missing symbols,
binary input, nested calls and cloned interpreters in Windows CI.
Keep support limited to the configurations verified with that image.
