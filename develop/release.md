# Release checklist

Release from a clean `main` with the current [perl-dist](https://github.com/skaji/perl-dist).
Review the `NEXT` entry in `Changes`, the prerequisites and the public API.
Track any new modules before running `perl-dist build` and commit any intended
metadata changes. If the bridge sources have changed, [refresh the images](refresh-bridge.md)
and merge the generated pull request first.

## Optional local rehearsal

To check the distribution before tagging, run these commands on the
committed revision with cpm, Module::Build::Tiny 0.053 or later and a C compiler.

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

## Publish

Confirm your PAUSE permissions and set the repository secret `PAUSE_TOKEN`.
Run `perl-dist release`. The [local hook](../maint/perl-dist-config.pl)
checks that the bundled bridge matches its inputs. Review the staged changes
before confirming. This commits the release, creates the tag and pushes
`main` with the tag. For a trial use `TRIAL=1 perl-dist release`.
A trial also uploads to PAUSE.

On a tag push, [CI](../.github/workflows/ci.yaml) runs the tests on each
supported platform. Once they pass, the release job checks the tag against
`META.json` and runs `git archive` on the tagged commit. It attests the
tarball, attaches it to the GitHub release and uploads the same file to PAUSE.
If publication fails, check GitHub Releases and PAUSE before retrying to
avoid a duplicate upload.
