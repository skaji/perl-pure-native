# Roadmap to the first CPAN release

This document records the original proposal. For current instructions,
see [development](README.md), [bridge refresh](refresh-bridge.md),
[Windows](windows.md) and the [release checklist](release.md).

The goal is for an author to turn a C function into a distributable Perl
module. Recipients should be able to call it with Perl::Standalone::Native and
core modules, without a compiler or a separate shared library. Keep the
current byte-buffer signature and the four Perl API functions for this
release.

## 1. Generate application images

Install `script/perl-standalone-native` through Module::Build::Tiny. Move argument
handling into `lib/Perl/Standalone/Native/CLI.pm` if it grows beyond a small
script. Keep build-time modules out of the runtime loader.

Start with a shared library as input. Let authors who already have a build
system supply one or more binaries. Then add a shortcut that compiles a
single C source for the host using the local compiler. Both forms should
produce the same module structure.

```sh
perl-standalone-native --module My::App::Images eg/reverse.c

perl-standalone-native --module My::App::Images \
  --image darwin-arm64=out/mac/reverse.dylib \
  --image linux-amd64=out/linux/reverse.so
```

Default to `lib/My/App/Images.pm`. Allow a different output root.
The second command only packages the supplied targets. Cross-compilers
and project-specific linker flags can stay in the author's build system.

```perl
use v5.24;
use My::App::Images;
use Perl::Standalone::Native;

my $lib = Perl::Standalone::Native->load(My::App::Images::images());
say $lib->function('reverse')->('hello');  # olleh
```

Share the image encoder with [embed-bridge.pl](embed-bridge.pl). Sort
target names and retain the current SHA-256, zlib and Base64 format.
Validate package names, reject duplicate targets and check the binary
format and CPU without loading input libraries. Accept ordinary macOS
dylibs as well as bundles. Keep bridge-specific checks for the four XSUB
exports in the maintainer tool.

**Done when** the installed command generates a module from the example,
the module works after removing the original library, and invalid input
leaves any previous output intact. Test the multi-image path and a
single-file Perl application containing the generated module.

## 2. Build and verify Bridge.pm on GitHub Actions

Keep [Bridge.pm](../lib/Perl/Standalone/Native/Bridge.pm) in Git. The
[perl-dist release model](https://github.com/skaji/perl-dist#release-model)
requires every shipped file to be present in the tagged tree. A bridge
refresh is a separate operation before tagging. Perl-only changes that
leave the bridge inputs untouched should reuse the checked-in images.

1. Start a dedicated workflow manually on a trusted main revision.
   Build one image per target from the same commit. Start with Linux and
   macOS on AMD64 and ARM64. Check each binary's architecture, exports
   and imports, then test it with a separately compiled reverse library.
2. Collect the artifacts in one job. Require the exact target set, generate
   one Bridge.pm and record its digest, per-image digests, source revision
   and compiler versions in the run summary.
3. Send the same generated module back to every target. Verify its digest
   and test actual calls from that file with the generated directory first
   in `@INC`. Include a check that the expected module was loaded. A skipped
   bridge test on a required target must fail the workflow.
4. After verification, propose the generated change on a dedicated branch
   via a pull request. Give only that job write access. Keep the PAUSE
   token out of this workflow. If automated PR creation is unavailable,
   publish the tested file as an artifact for a maintainer to commit.
   Neither path requires a local bridge build. Skip the PR if the file
   is unchanged. Recheck the input digest against the merge target
   before accepting the update.

Record a digest of the bridge inputs with the generated module. Include
the C source, headers, build settings and target list. Check it in normal
CI and before publication. Allow source work to proceed on branches and
make stale images visible before a release. A source digest detects drift
but does not prove which compiler produced a binary.

**Done when** a clean checkout can use the committed images on every
target, and changing a bridge input without refreshing the images blocks
publication. Keep local rebuilds available for debugging.

## 3. Add Windows AMD64

Follow the [Windows design notes](windows.md). First prove that a single
bridge DLL can call a standalone reverse DLL on 64-bit Strawberry Perl
versions on both sides of 5.40. Check runtime resolution of the four Perl
functions and the lifetime of loaded DLLs before expanding the matrix.

Add PE validation and DLL generation to the CLI, test temporary-file
cleanup, then add `windows-amd64` to the bridge workflow, image inventory
and release tests. The existing Windows job only runs the portable tests.

**Done when** the same fifth bridge image passes standalone and embedded
calls, nested calls and the installed CLI example on Windows. Keep the
other four targets green throughout.

## 4. Rehearse the CPAN release

- Review the distribution metadata, prerequisites, POD, examples and
  `Changes`. Run `perl-dist build` after tracking any new modules. Check
  that it preserves the hand-written README and embedded bridge.
- Compare the existing [release job](../.github/workflows/ci.yaml) with
  the current [perl-dist template](https://github.com/skaji/perl-dist/blob/main/script/perl-dist).
  Check stable and trial filenames, archive contents and action revisions.
  Confirm PAUSE namespace permissions and the repository secret separately.
- Build a test tarball from committed files. Check that the script, Perl
  modules, bridge, tests and license are present. Install into a clean
  prefix and run the installed CLI on the checkout's example. Exercise both
  Module::Build::Tiny and a static installer because META.json advertises
  static installation.
- On a tag, test the committed bridge on each target. Produce the release
  tarball once with git archive, verify it, attest it and use those same
  bytes for GitHub Releases and PAUSE. Never inject a newly built bridge
  into the tagged archive.

**Done when** the complete packaging and installation rehearsal passes
without publishing. A trial upload is an optional separate release.
Run `perl-dist release` only for an actual release. It creates a commit
and tag and pushes them to the remote.
