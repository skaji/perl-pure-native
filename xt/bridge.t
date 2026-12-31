use v5.24;
use warnings;
use experimental qw(lexical_subs signatures);

use Test::More;
use Config;
use Cwd qw(abs_path);
use File::Temp ();
use Scalar::Util qw(weaken);

use Perl::Standalone::Native;
use Compress::Zlib qw(compress);
use MIME::Base64 qw(encode_base64);

my $bridge = 'Perl::Standalone::Native';
my $target = eval { Perl::Standalone::Native::target() };
die $@ if !$target && $ENV{PSN_REQUIRE_BRIDGE};
plan skip_all => $@ unless $target;

my $windows = $^O eq 'MSWin32';
my $dir = File::Temp::tempdir(CLEANUP => 1);
my $library = "$dir/test." . ($windows ? 'dll' : 'so');
system($ENV{CC} // ($windows ? 'gcc' : 'cc'), '-O3', '-std=c11', '-shared', $windows ? () : '-fPIC', 'eg/reverse.c',
    'xt/identity.c', '-o', $library) == 0 or die "Cannot build test library";
my $bytes = do {
    open my $fh, '<:raw', $library or die "Open $library: $!";
    local $/;
    <$fh>;
};
my $data = encode_base64(compress($bytes));
my $image = { target => $target, data => $data };

eval { $bridge->load_file("$dir/missing.so") };
like $@, qr/No native library/, 'missing library';
eval { $bridge->load('../Bad') };
like $@, qr/Invalid Perl module/, 'reject paths as module names';
eval { $bridge->load_image({ target => 'other', data => 'bad' }) };
like $@, qr/Expected native image for $target/, 'check target before decompression';
for my $bad (undef, [], {}, { target => $target }, { target => $target, data => [] }) {
    eval { $bridge->load_image($bad) };
    like $@, qr/Invalid native image/, 'reject malformed image';
}
for my $bad ('invalid', substr($data, 0, 20), encode_base64(compress($bytes) . 'extra')) {
    eval { $bridge->load_image({ target => $target, data => $bad }) };
    like $@, qr/Corrupt native image/, 'reject corrupt package before loading';
}

# Exercise the file path even on hosts with working memfd. Check cleanup
# while the successfully loaded XSUB is still callable.
my ($path, $invoke);
{
    no warnings 'redefine';
    local *DynaLoader::dl_load_file = sub { $path = $_[0]; die "mapping prohibited\n" };
    eval { $bridge->load_image($image, 'file') };
    like $@, qr/mapping prohibited/, 'dlopen failure propagates';
    ok !-e $path, 'failed load removes temporary image';
}
{
    no warnings 'redefine';
    my $load = \&DynaLoader::dl_load_file;
    local *DynaLoader::dl_load_file = sub {
        return $load->(@_) unless $windows || $_[0] =~ m{\A/tmp/};
        $path = $_[0];
        is((stat $path)[2] & 0777, 0600, 'only the owner can access the image') unless $windows;
        return $load->(@_);
    };
    $invoke = $bridge->load_image($image, 'file')->function('reverse');
}
if ($windows) {
    ok defined($path) && -f $path, 'mapped DLL remains available';
} else {
    ok defined($path) && !-e $path, 'temporary image removed immediately';
}
if (my $expected = $ENV{PSN_EXPECT_BRIDGE}) {
    is abs_path($INC{"Perl/Standalone/Native/Bridge/$target.pm"}), abs_path("$expected/$target.pm"), 'expected bridge module loaded';
}
{
    no warnings 'redefine';
    my $load = \&DynaLoader::dl_load_file;
    my $count = 0;
    local *DynaLoader::dl_load_file = sub { ++$count; return $load->(@_) };
    my $again = $bridge->load_image($image, 'file');
    is $count, 1, 'load image again and keep the installed bridge';
    is $again->function('reverse')->('abc'), 'cba', 'second mapping works';
}
my $lib = $bridge->load_file($library);
{
    no warnings 'redefine';
    local *DynaLoader::dl_load_file = sub { die "second file load\n" };
    eval { $bridge->load_file($library) };
    like $@, qr/second file load/, 'load the same path again';
}
my $identity = $lib->function('identity');
my $concat = $lib->function2('concat');
isnt $lib->function2('concat'), $concat, 'resolve a fresh binding';
is $concat->("a\0b", "\xffc"), "a\0b\xffc", 'independent binary inputs';
is $concat->('', ''), '', 'two empty inputs';
is $concat->('', 'right'), 'right', 'empty first input';
is $concat->('left', ''), 'left', 'empty second input';
is length($concat->('a' x 16400, 'b')), 16401, 'combined output at capacity';
is $concat->('a' x 16400, 'bb'), undef, 'combined output exceeds capacity';
is $bridge->load_image($image)->function2('concat')->('a', 'b'), 'ab', 'two inputs from embedded image';
for my $args ([], ['a'], ['a', 'b', 'c']) {
    eval { $concat->(@$args) };
    like $@, qr/Expected two/, 'reject wrong argument count';
}
eval { $identity->('a', 'b') };
like $@, qr/Expected one/, 'single-input binding rejects a second argument';
is $identity->('abc'), 'abc', 'second symbol';
is $lib->function('reverse')->('abc'), 'cba', 'first symbol from disk';
is $identity->('abc'), 'abc', 'independent bindings';
isnt $lib->function('identity'), $identity, 'independent one-input bindings';
eval { $lib->function('missing') };
like $@, qr/Missing missing/, 'missing symbol';
eval { $lib->function("reverse\0x") };
like $@, qr/Invalid native function/, 'reject truncated names';
is $invoke->(''), '', 'empty output is distinct from failure';
is $invoke->("abc\0\xff"), "\xff\0cba", 'binary bytes';
is length($invoke->('x' x 16385)), 16385, 'full TLS inner plaintext';
is length($invoke->('x' x 16401)), 16401, 'full TLS record with tag';
is $invoke->('x' x 16402), undef, 'operation can decline input';
for my $bad (undef, [], "\x{100}") {
    eval { $invoke->($bad) };
    like $@, qr/requires bytes/, 'reject non-bytes during the callback';
    eval { $concat->($bad, 'b') };
    like $@, qr/requires bytes/, 'reject invalid first input';
    eval { $concat->('a', $bad) };
    like $@, qr/requires bytes/, 'reject invalid second input';
    is $concat->('a', 'b'), 'ab', 'recover after rejecting either input';
    is $invoke->('ab'), 'ba', 'recover from callback exception';
}

{
    my $weak;
    {
        my $bad = [];
        weaken($weak = $bad);
        eval { $concat->('a', $bad) };
        like $@, qr/requires bytes/, 'callback rejects a reference';
    }
    ok !defined($weak), 'unwinding the callback releases the rejected argument';
}

{
    no warnings 'redefine';
    my $collect = \&Perl::Standalone::Native::_collect;
    my $depth = 0;
    local *Perl::Standalone::Native::_collect = sub {
        $collect->(@_);
        if (!$depth++) {
            is $concat->('in', 'ner'), 'inner', 'nested two-input call';
            is $identity->('inner'), 'inner', 'nested call to a different binding';
            is $invoke->('x' x 16402), undef, 'nested failure';
        }
    };
    is $invoke->('outer'), 'retuo', 'nested call restores the outer bytes';
    $depth = 0;
    is $concat->('out', 'er'), 'outer', 'nested calls restore both inputs';
}

my sub repeated () {
    for (1 .. 1000) {
        my @items = (1, $invoke->('ab'), 2, $concat->('d', 'c'), 3);
        return 0 unless "@items" eq '1 ba 2 dc 3';
    }
    return 1;
}
ok repeated(), 'repeated calls preserve the surrounding argument stack';
SKIP: {
    skip 'Perl threads unavailable', 2 unless $Config{useithreads} && eval { require threads; 1 };
    my @workers = map { threads->create(\&repeated) } 1 .. 2;
    ok $_->join, 'cloned interpreter and localized buffers' for @workers;
}

if ($windows) {
    # The test owns the standalone file. No calls are allowed after this point.
    ok DynaLoader::dl_unload_file($lib->{handle}{lib}), 'release test DLL';
}
done_testing;
