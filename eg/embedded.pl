use v5.24;
use warnings;
use Perl::Standalone::Native;

my $lib = Perl::Standalone::Native->load('My::App::Images');
my $reverse = $lib->function('reverse');
my $result = $reverse->($ARGV[0] // 'hello');
die "Input exceeds the output buffer\n" unless defined $result;
say $result;
