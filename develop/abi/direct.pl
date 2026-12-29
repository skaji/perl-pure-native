use v5.24;
use warnings;
use Config;
use DynaLoader ();
use Perl::Standalone::Native ();

package Experiment;
Perl::Standalone::Native::target();
my $path = './native-build/abi/reverse.so';
my $lib = DynaLoader::dl_load_file($path, 0) or die DynaLoader::dl_error();
my $name = $Config::Config{usemultiplicity} ? 'reverse_multi' : 'reverse_single';
my $addr = DynaLoader::dl_find_symbol($lib, $name) or die DynaLoader::dl_error();
my $invoke = DynaLoader::dl_install_xsub('Experiment::_invoke', $addr, $path)
    or die DynaLoader::dl_error();

our $frame;
# Keep the argumentless call alone in its own Perl subroutine.
sub enter { $invoke->() }

sub run {
    my ($bytes, $capacity) = @_;
    die "Expected bytes" if !defined($bytes) || ref($bytes) || utf8::is_utf8($bytes);
    my $len = length $bytes;
    $capacity //= $len;
    local $frame = pack('J', $len) . $bytes . ("\0" x $capacity);
    enter();
    my $n = unpack('J', $frame);
    return undef if $n > $capacity;
    return substr($frame, 8 + $len, $n);
}

1;
