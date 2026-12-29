use v5.24;
use warnings;
use Test::More;

use_ok 'Perl::Pure::Native';
can_ok 'Perl::Pure::Native', qw(load function);

# Even on an unsupported host, importing the module and validating the
# loader option must not map a library or load the packaged images.
ok !exists $INC{'Perl/Pure/Native/Bridge.pm'}, 'the bridge is loaded on demand';
ok !exists $INC{'Perl/Pure/Native/CLI.pm'}, 'build tools stay out of the runtime';
eval { Perl::Pure::Native->load({}, 'invalid') };
like $@, qr/Unknown native loader/, 'reject unknown loader before mapping an image';

done_testing;
