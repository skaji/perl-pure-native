# Perl::Pure::Native

Call C code from Perl using embedded, prebuilt binaries and core modules.
The experimental [reverse example](eg/reverse.pl) reverses bytes, including
embedded NULs. Build it once from the repository root on Linux or macOS
(amd64 or arm64).

```sh
perl develop/build-native.pl
perl develop/embed-native.pl
perl -Ilib -Inative-build/lib eg/reverse.pl hello
# olleh
```

Only load trusted code. An incompatible binary can crash the interpreter.
See the [development notes](develop/README.md) for build requirements,
packaging, ABI assumptions and tests.
