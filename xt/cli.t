use v5.24;
use warnings;
use Test::More;
use Compress::Zlib qw(uncompress);
use File::Copy qw(copy);
use File::Temp ();
use MIME::Base64 qw(decode_base64);
use Perl::Standalone::Native;

my $target = eval { Perl::Standalone::Native::target() };
if (!$target) {
    die $@ if $ENV{PSN_REQUIRE_BRIDGE};
    plan skip_all => $@;
}

sub run { system { $^X } $^X, @_ }

my $dir = File::Temp->newdir;
my $source = "$dir/example source.c";
copy('eg/reverse.c', $source) or die "Copy $source: $!";
my @cli = ('-Ilib', 'script/perl-standalone-native', '--output-dir', "$dir/lib");
is run(@cli, '--module', 'My::Host', $source), 0, 'compile the example';
unlink $source or die "Remove $source: $!";
local @INC = ("$dir/lib", @INC);
my $lib = Perl::Standalone::Native->load('My::Host');
my $package = "My::Host::$target";
my $image = $package->can('image')->();
is $image->{target}, $target, 'compile for this host';
is $lib->function('reverse')->('hello'), 'olleh', 'call the compiled example';

# Repackage the same library as a prebuilt image.
my $library = "$dir/prebuilt";
open my $fh, '>:raw', $library or die "Create $library: $!";
print {$fh} uncompress(decode_base64($image->{data})) or die "Write $library: $!";
close $fh or die "Close $library: $!";
is run(@cli, '--module', 'My::App::Images', '--image', "$target=$library"),
    0, 'package a prebuilt image';
unlink $library or die "Remove $library: $!";

# Put the generated module and the selected runtime into a single script.
# Use the bridge loaded by this test, including a CI override in @INC.
my $module = "$dir/lib/My/App/Images/$target.pm";
my %files = (
    "My/App/Images/$target.pm" => $module,
    map { $_ => $INC{$_} } ('Perl/Standalone/Native.pm', "Perl/Standalone/Native/Bridge/$target.pm"),
);
for my $name (qw(Perl/Standalone/Native/Memfd.pm Perl/Standalone/Native/Windows.pm)) {
    $files{$name} = "lib/$name" if -f "lib/$name";
}
my $script = "$dir/app.pl";
open my $out, '>', $script or die "Create $script: $!";
print {$out} "use v5.24;\nBEGIN {\nmy %files;\n";
for my $name (sort keys %files) {
    open my $in, '<', $files{$name} or die "Read $files{$name}: $!";
    print {$out} "\$files{'$name'} = <<'MODULE';\n", <$in>, "\nMODULE\n";
}
print {$out} <<'APP';
    unshift @INC, sub {
        my $name = $_[1];
        return unless exists $files{$name};
        return \$files{$name};
    };
}
use Perl::Standalone::Native;
my $lib = Perl::Standalone::Native->load('My::App::Images');
die "Unexpected output" unless $lib->function('reverse')->("A\0\xff") eq "\xff\0A";
APP
close $out or die "Close $script: $!";
unlink $module or die "Remove $module: $!";
local @ENV{qw(PERL5LIB PERLLIB)};
is run($script), 0, 'run a single-file app without the input library or module';

done_testing;
