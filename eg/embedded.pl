use v5.24;
use warnings;
use My::App::Images;
use Perl::Pure::Native;

my $lib = Perl::Pure::Native->load(My::App::Images::images());
my $reverse = $lib->function('reverse');
my $result = $reverse->($ARGV[0] // 'hello');
die "Input exceeds the output buffer\n" unless defined $result;
say $result;
