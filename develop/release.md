# Release checklist

Release from a clean, up-to-date `main`. The [release workflow](../.github/workflows/ci.yaml)
ships the files in the tagged Git tree. Review the changes to the bridge
before tagging. If its sources have changed, [refresh the images](refresh-bridge.md)
and merge the generated pull request first.

## Rehearse without publishing

Use the current [perl-dist](https://github.com/skaji/perl-dist), cpm,
Module::Build::Tiny 0.053 or later, and a C compiler for the example.

1. Check the public API, examples, prerequisites and the `NEXT` entry
   in `Changes`. Track any new modules before running `perl-dist build`.
   Review and commit any intended metadata changes.
2. Run the following commands on the committed revision.

```sh
perl develop/bridge-inputs.pl --check
prove -lr t xt
perl develop/rehearse-release.pl
```

The rehearsal makes a temporary archive from HEAD and checks its contents
and metadata. It runs the distribution tests and installs into two clean
prefixes with Module::Build::Tiny and cpm static install. In each prefix,
it runs the installed command on `eg/reverse.c` and calls the generated
module with `eg/embedded.pl`. Both examples come from the checkout.
The archive excludes `eg/` and `native/`.
Use `--archive FILE` to check an existing archive or `--cpm FILE` to
select a standalone cpm script.

3. Check the main-branch CI results for all five targets. Confirm your
   PAUSE permissions and configure the repository secret `PAUSE_TOKEN`.
   The bridge refresh workflow has no use for this token.

## Publish

Only when ready to publish, run `perl-dist release` and review the staged
changes before confirming. This commits, tags and pushes. For an explicit
trial release use `TRIAL=1 perl-dist release`. A trial also uploads to PAUSE.

The tag workflow checks the tag against the metadata, tests the committed
images and rehearses installation on Linux and Windows from one archive. It verifies the archive digest again
before attestation, GitHub Release creation and upload to PAUSE. If a
publication step fails, check the existing GitHub release and PAUSE first
to avoid a duplicate upload.
