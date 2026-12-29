use v5.24;
use warnings;
use Perl::Pure::Native;
use Perl::Pure::Native::Reverse;

my $reverse = Perl::Pure::Native->load('reverse', Perl::Pure::Native::Reverse::images());
my $result = $reverse->($ARGV[0] // 'hello');
die "Input exceeds the output buffer\n" unless defined $result;
say $result;
