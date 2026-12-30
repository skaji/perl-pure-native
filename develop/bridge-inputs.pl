package BridgeInputs;
use v5.24;
use warnings;
use experimental qw(lexical_subs signatures);

use Digest::SHA qw(sha256_hex);

sub targets () { qw(darwin_amd64 darwin_arm64 freebsd_amd64 freebsd_arm64 linux_amd64 linux_arm linux_arm64 linux_i686 windows_amd64) }

my sub read_file ($path) {
    open my $fh, '<:raw', $path or die "Open $path: $!\n";
    local $/;
    my $bytes = <$fh> // die "Read $path: $!\n";
    close $fh or die "Close $path: $!\n";
    return $bytes;
}

# Use LF for source checkouts on Windows.
sub digest ($target) {
    my @parts = ($target);
    opendir my $dir, 'native' or die "Open native: $!\n";
    my @sources = sort map { "native/$_" } grep { /\.[ch]\z/ } readdir $dir;
    for my $path (@sources, 'develop/build-bridge.pl', 'develop/embed-bridge.pl',
            'lib/Perl/Standalone/Native/Image.pm') {
        my $source = read_file($path);
        $source =~ s/\r\n/\n/g;
        push @parts, $path, sha256_hex($source);
    }
    return sha256_hex(join "\0", @parts);
}

my sub main ($option = '', $path = 'lib/Perl/Standalone/Native/Bridge', $sha256 = undef) {
    if ($option eq '--targets') {
        say join ' ', targets();
        return;
    }
    die "Usage: $0 --targets | --check [dir [sha256]] | --sha256 [dir] | --warn\n"
        unless $option eq '--check' || $option eq '--warn' || $option eq '--sha256';

    opendir my $dir, $path or die "Open $path: $!\n";
    my @files = sort grep { $_ ne '.' && $_ ne '..' } readdir $dir;
    die "Unexpected bridge target set in $path\n"
        unless join("\0", @files) eq join("\0", map { "$_.pm" } targets());
    my @parts;
    my $stale = 0;
    for my $target (targets()) {
        my $module = read_file("$path/$target.pm");
        push @parts, $target, sha256_hex($module);
        my $expected = digest($target);
        $stale = 1 unless $module =~ /^# Bridge inputs SHA-256: \Q$expected\E\r?$/m;
    }
    my $actual = sha256_hex(join "\0", @parts);
    die "SHA-256 mismatch for $path\n" if defined($sha256) && $actual ne $sha256;
    unless ($stale) {
        say $option eq '--sha256' ? $actual : "Bridge inputs match for all targets";
        return;
    }
    my $message = "Stale $path. Run the Update bridge workflow on main before releasing.";
    die "$message\n" unless $option eq '--warn';
    say ($ENV{GITHUB_ACTIONS} ? "::warning::$message" : "Warning: $message");
}

main(@ARGV) unless caller;
1;
