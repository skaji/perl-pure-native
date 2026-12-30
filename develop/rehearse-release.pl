use v5.24;
use warnings;
use experimental qw(lexical_subs signatures);

use Archive::Tar ();
use CPAN::Meta ();
use Cwd qw(getcwd);
use File::Compare qw(compare);
use File::Spec ();
use File::Temp ();
use Getopt::Long qw(GetOptions);

# Install one archive in two fresh prefixes. Never tag, push or upload.
my ($archive, $output, $tag, $cpm);
GetOptions('archive=s' => \$archive, 'output-dir=s' => \$output, 'tag=s' => \$tag, 'cpm=s' => \$cpm)
    && !@ARGV && !($archive && $output)
    or die "Usage: $0 [--archive FILE | --output-dir DIR] [--tag TAG] [--cpm SCRIPT]\n";

my sub run (@args) {
    system(@args) == 0 or die "Failed: @args\n";
}

my $root = getcwd();
END { chdir $root if defined $root }
my $tmp = File::Temp::tempdir(CLEANUP => 1);
my @cpm = $cpm ? ($^X, File::Spec->rel2abs($cpm)) : ('cpm');
my $meta = CPAN::Meta->load_file('META.json');
my $version = $meta->version;
my $trial = $meta->release_status eq 'stable' ? 0 : 1;
my $expected = $version . ($trial ? '-TRIAL' : '');
die "Unexpected version: $expected\n" unless $expected =~ /\Av\d+\.\d+\.\d+(?:-TRIAL)?\z/;
die "Expected tag $expected, got $tag\n" if defined $tag && $tag ne $expected;
my $name = "Perl-Standalone-Native-$expected";
if ($archive) {
    $archive = File::Spec->rel2abs($archive);
} else {
    $output //= $tmp;
    $archive = File::Spec->rel2abs("$output/$name.tar.gz");
    die "Refusing to overwrite $archive\n" if -e $archive;
    run(qw(git -c tar.umask=0002 archive --format=tar.gz -9), "--prefix=$name/", "--output=$archive", 'HEAD');
}

require './develop/bridge-inputs.pl';
delete @ENV{qw(PERLLIB PERL5OPT PERL_MB_OPT PERL_MM_OPT)};
chdir $tmp or die "Enter $tmp: $!";
my $tar = Archive::Tar->new($archive, 1) or die "Read $archive: " . Archive::Tar->error;
my @modules;
for my $path ($tar->list_files) {
    die "Unexpected archive entry $path\n" unless $path =~ s{\A\Q$name\E/}{};
    push @modules, $path if $path =~ m{\Alib/.+\.pm\z};
}
$tar->extract or die "Extract $archive: " . $tar->error;
chdir $name or die "Missing archive root $name: $!";
for my $file (qw(Build.PL Changes LICENSE META.json script/perl-standalone-native
                 lib/Perl/Standalone/Native.pm
                 lib/Perl/Standalone/Native/CLI.pm t/images.t t/reverse.t),
                 map { ("lib/Perl/Standalone/Native/Bridge/$_.pm", "t/lib/My/App/Images/$_.pm") }
                 BridgeInputs::targets()) {
    die "Missing $file in $archive\n" unless -s $file;
}
for my $dir (qw(.github develop eg native xt)) {
    die "Unexpected $dir in $archive\n" if -e $dir;
}
my $dist = CPAN::Meta->load_file('META.json');
die "Inconsistent metadata\n" unless $dist->name eq 'Perl-Standalone-Native'
    && $dist->version eq $version && $dist->release_status eq $meta->release_status
    && $dist->custom('x_static_install') == 1 && !$dist->dynamic_config;
my @provided = map { $_->{file} } values %{$dist->provides};
die "Stale META.json provides. Run perl-dist build.\n"
    unless join("\n", sort @provided) eq join("\n", sort @modules);

say "Testing Module::Build::Tiny";
run($^X, 'Build.PL', '--install_base', "$tmp/normal");
run($^X, 'Build');
run($^X, 'Build', 'test');
run($^X, 'Build', 'install');

chdir $tmp or die "Enter $tmp: $!";
delete $ENV{PERL5LIB};
say "Testing cpm static install";
run(@cpm, 'install', '--home', "$tmp/cpm", '-L', "$tmp/static",
    qw(--static-install --test --no-report-perl-version --show-build-log-on-failure), $archive);

# Keep the checkout and the unpacked distribution off the application's @INC.
open my $app, '>', 'example.pl' or die "Create example.pl: $!";
print {$app} <<'PERL' or die "Write example.pl: $!";
use v5.24;
use Perl::Standalone::Native;
die "Inconsistent version" unless $Perl::Standalone::Native::VERSION eq $ARGV[0]
    && $Perl::Standalone::Native::TRIAL == $ARGV[1];
my $lib = Perl::Standalone::Native->load('My::App::Images');
my $reverse = $lib->function('reverse');
die "Installed example failed" unless $reverse->('hello') eq 'olleh';
PERL
close $app or die "Close example.pl: $!";
for my $mode (qw(normal static)) {
    my $prefix = "$tmp/$mode";
    local $ENV{PERL5LIB} = "$prefix/lib/perl5";
    die "Installed the test fixture in $prefix\n" if -e "$ENV{PERL5LIB}/My/App/Images";
    for my $file (@modules) {
        my $relative = $file =~ s{\Alib/}{}r;
        die "Missing or changed $file in $prefix\n"
            if compare("$tmp/$name/$file", "$ENV{PERL5LIB}/$relative");
    }
    mkdir "$prefix/app" or die "Create $prefix/app: $!";
    chdir "$prefix/app" or die "Enter $prefix/app: $!";
    my $cli = "$prefix/bin/perl-standalone-native";
    # Module::Build::Tiny supplies a batch wrapper. Some static installers
    # on Windows install only the Perl script.
    my @command = $^O ne 'MSWin32' ? ($cli)
        : -f "$cli.bat" ? ($^X, '-x', "$cli.bat") : ($^X, $cli);
    run(@command, '--module', 'My::App::Images', "$root/eg/reverse.c");
    die "Missing generated module\n" unless -s (glob 'lib/My/App/Images/*.pm')[0];
    run($^X, '-Ilib', "$tmp/example.pl", $version, $trial);
    run($^X, '-Ilib', "$root/eg/embedded.pl", 'hello');
    say "Installed CLI and embedded call passed ($mode)";
}
say "Verified $name.tar.gz";
