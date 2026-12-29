use v5.24;
use warnings;
use Config;
use Test::More;

require './develop/abi/direct.pl';

sub check {
    for (1 .. 1000) {
        my @a = (1, Experiment::run("ab"), 2, Experiment::run("cd"), 3);
        return 0 unless "@a" eq '1 ba 2 dc 3';
    }
    return 1;
}
is Experiment::run(''), '', 'empty';
is Experiment::run("ab\0\xff"), "\xff\0ba", 'binary';
is Experiment::run('abc', 2), undef, 'capacity error';
is Experiment::run('abc', 10), 'cba', 'short result';
my $long = "abc\0" x 65536;
is Experiment::run($long), scalar reverse($long), '256 KiB';
ok check(), 'surrounding list intact';
eval { Experiment::run([]) };
like $@, qr/Expected bytes/, 'invalid input';
is Experiment::run(1234), '4321', 'numeric string';
if ($Config{useithreads}) {
    require threads;
    my @t = map { threads->create(\&check) } 1..2;
    ok $_->join, 'thread' for @t;
}
alarm 10;
require './develop/abi/channel.pl';
for my $mode (qw(worker sync)) {
    my $run = Channel::connect_local($mode);
    for my $s ('', 'hello', "ab\0\xff", ('a' x 16384) . 'z') {
        is $run->($s), scalar reverse($s), "$mode " . length($s) . ' bytes';
    }
    is $run->('x' x 16386), undef, "$mode input limit";
    is_deeply [1, $run->('ab'), 2, $run->('cd'), 3], [1, 'ba', 2, 'dc', 3], "$mode list";
}
alarm 0;
done_testing();
