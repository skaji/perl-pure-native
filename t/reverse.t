use v5.24;
use warnings;
use Test::More;
use Perl::Standalone::Native;
use lib 't/lib';

my $target = eval { Perl::Standalone::Native::target() };
if (!$target) {
    die $@ if $ENV{PSN_REQUIRE_BRIDGE};
    plan skip_all => $@;
}

require My::App::Images;
my $lib = Perl::Standalone::Native->load(My::App::Images::images());
my $reverse = $lib->function('reverse');
is $reverse->('hello'), 'olleh', "call reverse on $target";

done_testing;
