use v5.24;
use warnings;
use experimental qw(lexical_subs signatures);

use Test::More;
use Perl::Pure::Native;

# Check one condition at a time without loading any native code.
my sub reason ($os, %config) {
    local $^O = $os;
    local *Perl::Pure::Native::Config = {
        usedl => 1, ptrsize => 8, uvsize => 8, ccflags => '', sizesize => 8,
        i32size => 4, intsize => 4, byteorder => '12345678',
        archname => 'MSWin32-x64-multi-thread', usemultiplicity => 1,
        %config,
    };
    eval { Perl::Pure::Native::target() };
    return $@;
}

for my $case (
    [usedl => 0, 'usedl is disabled'],
    [ptrsize => 4, 'ptrsize != 8'],
    [uvsize => 4, 'uvsize != 8'],
    [ccflags => '-DPERL_RC_STACK', '-DPERL_RC_STACK'],
    [sizesize => 4, 'sizesize != 8'],
    [i32size => 8, 'i32size != 4'],
    [intsize => 8, 'intsize != 4'],
    [byteorder => '87654321', 'byteorder != 12345678'],
) {
    my ($key, $value, $message) = $case->@*;
    like reason('linux', $key => $value), qr/^Unsupported native Perl ABI: \Q$message\E/, $key;
}

if (${^TAINT}) {
    like reason('linux'), qr/taint mode/, 'taint mode';
} else {
    like reason('MSWin32', archname => 'MSWin32-x86'),
        qr/expected MSWin32-x64-multi-thread, got MSWin32-x86/, 'Windows architecture';
    like reason('MSWin32', usemultiplicity => 0), qr/usemultiplicity is disabled/, 'Windows multiplicity';
    like reason('freebsd'), qr/^Unsupported native platform: freebsd/, 'operating system';
    no warnings 'redefine';
    local *POSIX::uname = sub { return ('', '', '', '', 'riscv64') };
    like reason('linux'), qr/^Unsupported native CPU: riscv64/, 'machine architecture';
}

done_testing;
