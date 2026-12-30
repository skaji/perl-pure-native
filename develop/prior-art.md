# Related CPAN modules

[P5NCI](https://metacpan.org/pod/P5NCI) is the closest match we found
for the way Perl::Standalone::Native calls C functions. The main difference
is how the bridge reaches the user. P5NCI builds its bridge when the
module is installed. Perl::Standalone::Native ships a prebuilt bridge for
each supported OS and CPU pair.

This survey covered the CPAN package index, MetaCPAN documentation and
selected distribution sources. The versions below identify the code
reviewed. We found no other module in this sample that combined a
prebuilt bridge shared across Perl releases, a core-only runtime and
support for embedding the caller's library in Perl source.

## P5NCI and the shared bridge

In [P5NCI 0.31](https://metacpan.org/release/CHROMATIC/P5NCI-0.31/source/lib/P5NCI.pm),
`load_func` looks up two addresses with `DynaLoader::dl_find_symbol`.
One belongs to the requested C function in the user's library. The
other belongs to a wrapper in P5NCI's own library that knows how to
call a function with that signature. P5NCI registers the wrapper with
`dl_install_xsub` and returns a Perl closure that passes it the target
address and arguments.

The [XS generator](https://metacpan.org/release/CHROMATIC/P5NCI-0.31/source/build_lib/P5NCI/GenerateXS.pm)
produces wrappers for combinations of argument and return types. Each
additional argument multiplies the number of combinations. The
[0.31 release notes](https://metacpan.org/release/CHROMATIC/P5NCI-0.31/source/Changes)
record a reduction from four arguments to three to save compilation time.

[Perl::Standalone::Native](../lib/Perl/Standalone/Native.pm) also keeps the target
address in a closure. It selects one XSUB per interpreter and uses it
for every function. The four entry points in the
[bridge](../native/bridge.c) cover differences in the Perl calling
convention. User functions take one or two input buffers and one output buffer.
This keeps the bridge small and leaves data encoding to the caller.

## Calling other C signatures

| Module | How it calls native code |
| --- | --- |
| [C::DynaLib 0.61](https://metacpan.org/release/RURBAN/C-DynaLib-0.61/source/lib/C/DynaLib.pm) | `DeclareSub` resolves a symbol with DynaLoader, packs the arguments using Perl templates and passes them to [XS code](https://metacpan.org/release/RURBAN/C-DynaLib-0.61/source/DynaLib.xs). |
| [FFI::Platypus 2.17](https://metacpan.org/pod/FFI::Platypus) | Callers declare types in Perl. [Platypus itself](https://metacpan.org/release/PLICEASE/FFI-Platypus-2.17/source/lib/FFI/Platypus.pm) loads an XS extension and uses libffi. |
| [Affix v1.5.0](https://metacpan.org/pod/Affix) | [Affix](https://metacpan.org/release/SANKO/Affix-v1.5.0/source/lib/Affix.pm) loads a native extension and uses the bundled infix engine. Its [Linux JIT allocator](https://metacpan.org/release/SANKO/Affix-v1.5.0/source/infix/src/jit/executor.c) uses `memfd_create` for generated code. Our loader uses it to load a prebuilt library. |
| [FFI::Raw 0.32](https://metacpan.org/pod/FFI::Raw) | Provides an XS binding to libffi. |
| [NativeCall 0.006](https://metacpan.org/release/ETJ/NativeCall-0.006/source/lib/NativeCall.pm) | Turns Perl subroutine attributes into FFI::Platypus bindings. |
| [Inline::C 0.82](https://metacpan.org/pod/Inline::C) | Generates and compiles XS glue from C source supplied by the caller. |
| [DynaLoader::Functions 0.004](https://metacpan.org/pod/DynaLoader::Functions) | Exposes library loading and symbol lookup. Calling the resolved address still requires a bridge. |

An interface that lets application authors avoid writing XS can still
require an XS extension on the target machine. Our bridge uses the XSUB
calling convention too. Building it without Perl headers and limiting
it to four Perl API functions lets us reuse a binary across the Perl
builds we have tested. The [ABI checks](README.md#calling-convention)
cannot guarantee compatibility with every build.

## Distributing native code

- [FFI::Platypus::Bundle](https://metacpan.org/pod/FFI::Platypus::Bundle)
  packages a private native library with a Perl distribution. This lets
  the library expose a C interface independent of Perl while Platypus
  handles the calls.
- [PAR::Packer](https://metacpan.org/pod/PAR::Packer) can distribute
  an application with its interpreter and XS dependencies. Our intended
  deployment uses the target machine's existing Perl.
- [Acme::Win32::PEPM 0.02](https://metacpan.org/release/BULKDD/Acme-Win32-PEPM-0.02/source/lib/Win32/PEPM.pm)
  combines a Perl module and a Windows XS DLL in a file that both loaders
  can read directly. This avoids a temporary file while retaining the
  embedded DLL's dependency on a compatible Perl build. See also our
  [Windows design notes](windows.md).

## Other uses of dl_install_xsub

The [Linux example in CPU::x86_64::InstructionWriter 0.005](https://metacpan.org/release/NERDVANA/CPU-x86_64-InstructionWriter-0.005/source/example/linux-xsub-hello-world.pl)
registers generated machine code as an XSUB. It demonstrates the
registration step without a general interface for passing arguments.

[Sjis 1.22](https://metacpan.org/release/INA/Sjis-1.22/source/lib/Esjis.pm#L5222)
contains an experiment calling the Windows function `SetCurrentDirectoryA`
through an XSUB. The author explicitly disabled that branch with
`elsif (0)`, so it is only a historical example.
