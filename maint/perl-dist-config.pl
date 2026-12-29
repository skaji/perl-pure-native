use v5.24;
use warnings;

return {
    before_release => sub {
        system($^X, 'develop/bridge-inputs.pl', '--check') == 0
            or die "Cannot release with an outdated native bridge\n";
    },
};
