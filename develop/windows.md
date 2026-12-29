# Windows AMD64

The Windows bridge targets 64-bit Strawberry Perl. Compile the example
with the GCC supplied by Strawberry Perl.

```sh
gcc -O3 -std=c11 -shared eg/reverse.c -o reverse.dll
perl -Ilib eg/reverse.pl hello
```

Alternatively, run
`perl-standalone-native --module My::App::Images eg/reverse.c` with the
installed command. MinGW exports the example function automatically.
If your project controls exports, explicitly export each symbol by name.

## Finding the running interpreter

Strawberry's `perl.exe` imports `RunPerl` from a DLL whose name varies with
the Perl version. The bridge imports only KERNEL32.dll. During process
attachment, [windows.c](../native/windows.c) walks the executable's
resolved import table. It asks `GetModuleHandleExA` which module owns
the first imported address for each dependency, then checks for
`RunPerl`. This requires a compatible executable and excludes many
custom embeddings of Perl.

The bridge resolves `Perl_call_pv`, `Perl_get_sv`, `Perl_sv_2pv_flags`
and `Perl_sv_setpvn` with `GetProcAddress`. Initialization fails if any
function is missing. No Perl import library or Perl headers are used.
The loader selects the multiplicity entry point and the appropriate
return type for `Perl_call_pv` on each side of Perl 5.40.

## DLL lifetime

[Windows.pm](../lib/Perl/Standalone/Native/Windows.pm) writes each embedded
image into a fresh temporary directory. It loads the DLL by absolute
path and retains it until interpreter teardown. Use a private, trusted
temporary directory. Windows locks mapped DLLs, so each cloned Perl
interpreter acquires its own reference using the core Win32 module.
Calling DynaLoader while its own clone hook is still pending can crash
the process. During global destruction, calls are disabled, each
interpreter releases its references and the last one can remove the
DLL and directory. Forced termination may leave temporary files behind.
A DLL supplied by path remains mapped for the life of the process.

[xt/bridge.t](../xt/bridge.t) exercises standalone DLLs, embedded images,
nested calls and cloned interpreters. [xt/windows.t](../xt/windows.t)
checks the temporary files from a separate process after normal exit.
