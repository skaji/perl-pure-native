use v5.24;
use warnings;
use Perl::Standalone::Native;

my $library = $^O eq 'MSWin32' ? './reverse.dll' : './reverse.so';
my $reverse = Perl::Standalone::Native->load_file($library)->function('reverse');
my $result = $reverse->($ARGV[0] // 'hello');
die "Input exceeds the output buffer\n" unless defined $result;
say $result;
