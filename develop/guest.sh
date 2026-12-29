# Run in a FreeBSD VM or a 32-bit Debian container.
set -eu
target=$1
phase=$2
export PSN_REQUIRE_BRIDGE=1
perl -V:version -V:archname -V:ptrsize -V:uvsize
actual=$(perl -Ilib -MPerl::Standalone::Native -e 'print Perl::Standalone::Native::target()')
if [ "$actual" != "$target" ]; then
    echo "Expected $target, got $actual" >&2
    exit 1
fi
if [ "$phase" = ci ]; then
    prove -lr t xt
fi
export PSN_EXPECT_BRIDGE=native-build/lib/Perl/Standalone/Native/Bridge.pm
if [ "$phase" = verify ]; then
    prove -Inative-build/lib -Ilib -r t xt
else
    perl develop/build-bridge.pl
    cc --version > "native-build/compiler-$target.txt"
    perl develop/embed-bridge.pl "$target"
    perl -Inative-build/lib -Ilib xt/bridge.t
fi
