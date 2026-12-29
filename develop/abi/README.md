# How much of the Perl ABI does reverse need?

The C function [reverse](../../eg/reverse.c) already takes plain buffers.
The question is how to get those buffers and transfer control to C.
These experiments leave the library unchanged. Run each script in a
fresh process from the repository root. Use only locally built images.

| Path | Imported Perl functions | XSUB | Execution | Data transfer |
| --- | ---: | --- | --- | --- |
| Original | 4 | Yes | Caller | Two localized scalars and a Perl callback |
| Direct | 2 | Yes | Caller | One localized scalar |
| Sync | 0 | Yes | Caller | Unix socket pair |
| Worker | 0 | No | Native thread | Unix socket pair |

## Reproduce

```sh
sh develop/abi/build.sh
perl -Ilib develop/abi/check.pl
cc -O3 -shared -fPIC eg/reverse.c -o reverse.so
perl -Ilib develop/abi/bench.pl
```

The build prints undefined symbols for direct, worker and sync in that
order. The last two use system libraries. To try the worker independently
of the Perl::Standalone::Native loader and its ABI checks, run

```sh
perl -e 'require "./develop/abi/channel.pl"; my $r = Channel::connect_local("worker"); print $r->("hello"), "\\n"'
```

These experiments load files directly. They do not test embedding or
startup costs. The checks passed on macOS arm64 using the same binaries
with threaded and unthreaded Perl in every stable series from 5.24 to
5.44, and on Linux arm64 with threaded Perl 5.42.3. Only direct was
tested with concurrent Perl interpreters. No amd64 runs were performed.

## Which dependencies changed?

The [original bridge](https://github.com/skaji/perl-standalone-native/blob/b33e0e2/native/bridge.c) uses Perl_call_pv to pass
the incoming arguments to a Perl callback and consume their stack mark.
Perl_get_sv finds the localized input and output. Perl_sv_2pv_flags reads
the input and Perl_sv_setpvn copies the result into the output.

[Direct](bridge.c) keeps Perl_get_sv and uses
[Perl_sv_pvn_force_flags](https://perldoc.perl.org/perlapi#sv_pvn_force_flags)
to get a writable byte string. Perl allocates a private frame containing
a native 64-bit input length, the input and space for the output. C
replaces the length with the result size. The scalar length stays fixed.
The test exercises a 256 KiB input. This avoids a fixed C stack buffer
but requires allocating and copying the frame.

Dropping Perl_call_pv removes the Perl 5.40 return-width distinction.
Two XSUB signatures remain for interpreters with and without multiplicity.
There is a subtle cost. A normal XSUB consumes its mark via
[dAXMARK](https://github.com/Perl/perl5/blob/v5.44.0/XSUB.h#L154-L161).
Even a no-op XSUB can break the enclosing list if it leaves a mark behind.
In a separate test, a list containing 0, a bare no-op call and 2 yielded
only 2. Both direct and sync put the zero-argument XSUB alone in a Perl
sub called in void context. In the tested versions,
[pp_leavesub](https://github.com/Perl/perl5/blob/v5.44.0/pp_hot.c#L6220-L6249)
calls [cx_popblock](https://github.com/Perl/perl5/blob/v5.44.0/inline.h#L4046-L4055)
which restores the saved mark position. This depends on implementation
details. A smaller import table can hide a stronger ABI assumption.

[Sync and worker](channel.c) create a socket pair at load time. Sync
uses a no-argument XSUB to process a queued request on the calling
thread. It requires the request and response to fit in the respective
socket buffers and uses nonblocking I/O to avoid deadlock. Worker starts
a pthread in the library constructor. It needs no Perl headers, symbols,
interpreter pointer, stack convention or version selection. It runs
inside the Perl process and can still crash it.

Both use [DynaLoader](https://perldoc.perl.org/DynaLoader) and assume
dl_find_symbol returns the address of an exported 32-bit descriptor,
as in [dl_dlopen.xs](https://github.com/Perl/perl5/blob/v5.44.0/ext/DynaLoader/dl_dlopen.xs#L248-L256).
The [Perl client](channel.pl) reads that integer with unpack P4. This
representation is platform-specific. An invalid pointer could crash Perl.
Neither protocol transmits pointers.

Use one client per image, one outstanding request and no reentry, fork,
unloading or concurrent callers. Exit on I/O error. The experiments leave
the mappings resident until process exit. The Linux worker build imported
pthread_create and pthread_detach at GLIBC_2.34. Its portability across
libc versions and implementations would need separate work.

## Warm measurements

The original measurements used a statically linked transform. The current
benchmark labels the separately loaded implementation `bundled`.

Median microseconds per call across nine batches of 5,000 reversals.
The benchmark rotates the order and checks results outside each batch.

| Host and Perl | Bytes | Original | Direct | Sync | Worker |
| --- | ---: | ---: | ---: | ---: | ---: |
| macOS arm64 5.44.0 | 5 | 0.87 | 0.56 | 2.97 | 9.83 |
| macOS arm64 5.44.0 | 16384 | 1.37 | 1.88 | 6.08 | 34.29 |
| Linux arm64 container 5.42.3 | 5 | 0.86 | 0.55 | 2.37 | 24.35 |
| Linux arm64 container 5.42.3 | 16384 | 1.44 | 2.25 | 5.00 | 24.98 |

These compare whole implementations. Only the original wipes a fixed
16,385-byte buffer after each call. Allocation, validation and copying
also differ. These measurements cannot isolate the cost of a Perl API.

## Other approaches explored separately

* A separate shared object exporting only transform had no undefined
  symbols. A common bridge can resolve its address once and call it for
  each request. This isolates the payload from Perl version changes.
  Treat function addresses as trusted internal state.
* A one-import experiment used the list count returned by Perl_call_pv
  to communicate a buffer address a byte at a time during setup. It
  retained the callback ABI and required stable, private Perl string
  storage across calls. The pointer lifetime and reentrancy risks make
  this a poor trade for the smaller symbol table.

Keep the original as the reference. For fast calls, a reusable bridge
with a documented C buffer interface gives payload authors independence
from Perl. For complete separation from the Perl calling convention, the
worker is a useful baseline for larger, batched operations.
