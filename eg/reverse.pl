use v5.24;
use warnings;
use Perl::Pure::Native;

my $reverse = Perl::Pure::Native->load('./reverse.so')->function('reverse');
my $result = $reverse->($ARGV[0] // 'hello');
die "Input exceeds the output buffer\n" unless defined $result;
say $result;
