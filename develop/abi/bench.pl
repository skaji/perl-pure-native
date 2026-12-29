use v5.24;
use warnings;
use Time::HiRes qw(clock_gettime CLOCK_MONOTONIC);
use Perl::Pure::Native;
use Perl::Pure::Native::Reverse;

my $original = Perl::Pure::Native->load('reverse', Perl::Pure::Native::Reverse::images());
require './develop/abi/direct.pl';
require './develop/abi/channel.pl';
my @jobs = (['original', $original], ['direct', \&Experiment::run], map { [$_, Channel::connect_local($_)] } qw(sync worker));
alarm 60;
for my $len (5, 16384) {
    my $input = 'h' . ('x' x ($len - 2)) . 'o';
    my $expected = reverse $input;
    my %times;
    for (1..9) {
        for my $job (@jobs) {
            my ($name, $call) = @$job;
            die "Unexpected $name result" unless $call->($input) eq $expected;
            my $start = clock_gettime(CLOCK_MONOTONIC);
            my $result;
            $result = $call->($input) for 1..5000;
            my $elapsed = clock_gettime(CLOCK_MONOTONIC) - $start;
            die "Unexpected $name result" unless $result eq $expected;
            push @{$times{$name}}, $elapsed * 1e6 / 5000;
        }
        push @jobs, shift @jobs;
    }
    for my $job (@jobs) {
        my $name = $job->[0];
        printf "%5d bytes %-8s %6.2f us/call\n", $len, $name, (sort { $a <=> $b } @{$times{$name}})[4];
    }
}
