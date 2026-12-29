use v5.24;
use warnings;
use My::App::Images;
use Perl::Standalone::Native;

my $lib = Perl::Standalone::Native->load(My::App::Images::images());
my $reverse = $lib->function('reverse');
my $result = $reverse->($ARGV[0] // 'hello');
die "Input exceeds the output buffer\n" unless defined $result;
say $result;
