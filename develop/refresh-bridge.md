# Refresh the bundled bridge

Run [Update bridge](../.github/workflows/update-bridge.yaml) from GitHub
Actions on `main` after merging changes to the native sources, build flags,
image encoder or target list. A Perl loader change by itself needs no
refresh. Keep the resulting [bridge modules](../lib/Perl/Standalone/Native/Bridge/)
in Git so the release archive contains the tested files.

```sh
gh workflow run update-bridge.yaml --ref main
```

For a dry run, dispatch the workflow on a development branch. It builds
and verifies the bundle but skips the job that opens a pull request.

1. Each build job checks out the commit selected at dispatch, builds a
   bridge and tests it with a separately compiled example. The
   [guest workflow](../.github/workflows/guest.yaml) runs the FreeBSD
   builds in virtual machines and the 32-bit Linux builds in Debian
   containers on Ubuntu runners.
2. The assembly job checks for the exact target set, generates one module
   per target and uploads the directory as `bundled-bridge`. Its job summary records the source
   revision, compiler versions and SHA-256 digests of the bundle and images.
3. Every runner downloads the bundle, verifies its digest and runs the
   tests with `native-build/lib` first in `@INC`. The bridge test must run
   and load the downloaded file.
4. Only the final job can push. It checks that the bundle is unchanged
   since assembly and opens a pull request for the bridge directory if it differs
   from the checked-in copy. The workflow uses no PAUSE credentials.

GitHub may require approval to run CI on a pull request created by
`github-actions[bot]`. Check that all changes are under
`lib/Perl/Standalone/Native/Bridge/`. Compare the output of
`perl develop/bridge-inputs.pl --sha256` with the assembly
summary, then approve the workflow run on the pull request. Wait for
CI to pass before merging. If `main` advanced during the run, start a
fresh run on the new revision. If GitHub Actions cannot open a pull request,
the verified modules remain available from the run. After checking the
revision and digest, copy the files from `bundled-bridge` into
`lib/Perl/Standalone/Native/Bridge/` on a branch and open a pull request manually.

## Check freshness locally

```sh
perl develop/bridge-inputs.pl --check
```

The SHA-256 in each module header covers its target, the C sources
and headers under `native/`, the build and embedding scripts, and the image
encoder. The check expects the full target set. A local single-target build
for debugging will fail it. Source drift is a warning during development
and blocks a release. The digest detects outdated inputs. It cannot
establish which toolchain produced the binaries.
