package Perl::Pure::Native v0.0.1;
use v5.24;
use warnings;
use experimental qw(lexical_subs signatures);

our $TRIAL = 0;

use Config;
use Compress::Raw::Zlib qw(Z_STREAM_END);
use Digest::SHA qw(sha256_hex);
use DynaLoader ();
use MIME::Base64 qw(decode_base64);
use POSIX ();

# Restrict the XSUB to the ABI families we exercise. A wrong entry point
# can crash the interpreter before an eval has a chance to recover.
sub target () {
    my $minor = (split /\./, sprintf('%vd', $^V))[1];
    die "Unsupported native Perl ABI" unless $^V ge v5.24.0 && $^V lt v5.45.0
        && !($minor % 2) && $Config{usedl} && $Config{ptrsize} == 8
        && $Config{ccflags} !~ /-DPERL_RC_STACK\b/
        && $Config{sizesize} == 8 && $Config{i32size} == 4 && $Config{intsize} == 4
        && $Config{byteorder} eq '12345678' && !${^TAINT};
    die "Unsupported native platform" unless $^O eq 'linux' || $^O eq 'darwin';
    my $machine = (POSIX::uname())[4];
    my $arch = $machine eq 'x86_64' ? 'amd64'
             : $machine =~ /\A(?:arm64|aarch64)\z/ ? 'arm64' : die "Unsupported native CPU";
    return "$^O-$arch";
}

my sub write_image ($fh, $bytes) {
    binmode $fh, ':raw' or die "Cannot set native image mode: $!";
    my $offset = 0;
    while ($offset < length $bytes) {
        my $n = syswrite($fh, $bytes, length($bytes) - $offset, $offset);
        die "Cannot write native image: $!" unless $n;
        $offset += $n;
    }
}

my sub loader_error () {
    my $error = DynaLoader::dl_error() // 'unknown loader error';
    $error =~ s/\0+\z//;
    return $error;
}

my sub load_memfd ($bytes) {
    require Perl::Pure::Native::Memfd;
    my $fh = Perl::Pure::Native::Memfd::create() or return;
    write_image($fh, $bytes);
    return unless Perl::Pure::Native::Memfd::seal($fh);
    my $path = '/proc/self/fd/' . fileno $fh;
    my $lib = DynaLoader::dl_load_file($path, 0) or return;
    return { lib => $lib, path => $path, fh => $fh };
}

my sub load_file ($bytes) {
    require File::Temp;
    # A writable parent without the sticky bit would let another user
    # replace the name before dlopen. Ignore environment overrides.
    my @stat = stat '/tmp';
    die "Unsafe native temporary directory" unless @stat && -d _ && $stat[4] == 0
        && (!($stat[2] & 0022) || ($stat[2] & 01000));
    my $fh = File::Temp->new(DIR => '/tmp', UNLINK => 1);
    write_image($fh, $bytes);
    my $path = $fh->filename;
    my $lib = DynaLoader::dl_load_file($path, 0) or die "Load native image: " . loader_error();
    # File::Temp removes the file when the handle leaves scope, also on errors.
    return { lib => $lib, path => $path };
}

our ($input, $output);
sub _collect ($bytes) {
    die "Native bridge requires bytes" if !defined($bytes) || ref($bytes) || utf8::is_utf8($bytes);
    $input = $bytes;
}

my sub load_image ($digest, $encoded, $mode) {
    my $compressed = decode_base64($encoded);
    my $stream = Compress::Raw::Zlib::Inflate->new or die "Cannot initialize native image decompressor";
    my $bytes = '';
    die "Corrupt native image" unless $stream->inflate($compressed, $bytes) == Z_STREAM_END
        && !length($compressed) && length($bytes) && sha256_hex($bytes) eq $digest;

    my $handle;
    if ($mode eq 'auto' && $^O eq 'linux') {
        local $@;
        $handle = eval { load_memfd($bytes) };
    }
    return $handle // load_file($bytes);
}

# Only pass trusted images built into the application. The digest catches
# packaging errors and identifies a loaded image. It cannot establish trust.
my %loaded;
sub load ($class, $operation, $images, $mode = 'auto') {
    die "Invalid native operation" unless $operation =~ /\A[a-z][a-z0-9_]*\z/;
    die "Unknown native loader" unless $mode eq 'auto' || $mode eq 'file';
    my $target = target();
    my $image = $images->{$target} or die "No native image for $target";
    my ($digest, $encoded) = $image->@*;
    # Retain each mapping and its fd even if symbol lookup fails. dlopen
    # can cache /proc/self/fd/N by name after that descriptor is recycled.
    my $handle = $loaded{$digest} //= load_image($digest, $encoded, $mode);
    return $handle->{calls}{$operation} if $handle->{calls}{$operation};
    my $id = $operation . '_' . $digest;
    my $symbol = "bridge_v1_${operation}_" . ($Config{usemultiplicity} ? 'multi' : 'single');
    $symbol .= '_wide' if $^V ge v5.40.0;
    my $addr = DynaLoader::dl_find_symbol($handle->{lib}, $symbol)
        or die "Missing $symbol: " . loader_error();
    my $invoke = DynaLoader::dl_install_xsub(__PACKAGE__ . "::_invoke_$id", $addr, $handle->{path})
        or die "Cannot register $symbol";
    return $handle->{calls}{$operation} = sub ($bytes) {
        local ($input, $output);
        $invoke->($bytes);
        return $output;
    };
}

1;
__END__

=encoding utf-8

=head1 NAME

Perl::Pure::Native - Call native byte transformations from embedded binaries

=head1 SYNOPSIS

  use Perl::Pure::Native;
  use Perl::Pure::Native::Reverse; # Generated example

  my $reverse = Perl::Pure::Native->load(
      'reverse', Perl::Pure::Native::Reverse::images(),
  );
  say $reverse->('hello');

=head1 DESCRIPTION

This experimental module loads a trusted native image for the current
platform using core Perl modules. An incompatible image can crash Perl.
The SHA-256 digest detects packaging errors and cannot establish trust.

=head2 load

  my $call = Perl::Pure::Native->load($operation, $images, 'auto');

C<$images> maps platform names such as C<darwin-arm64> to array references
containing a SHA-256 hex digest and the Base64-encoded zlib-compressed image.
Loading dies on error. The default mode tries a Linux memfd when available
and falls back to a temporary file. Use C<file> to skip the memfd attempt
on first load. Loaded images are cached by digest.

The returned code reference takes a single byte string without the UTF-8
flag. It returns bytes on success (including an empty string) or C<undef>
when the operation fails. Invalid arguments raise an exception.

=head1 ARTIFACT ATTESTATIONS

GitHub Artifact Attestations are generated for release tarballs uploaded to
CPAN. If you care about provenance for the uploaded tarballs, see:

L<https://github.com/skaji/perl-pure-native/attestations>

=head1 COPYRIGHT AND LICENSE

Copyright 2026 Shoichi Kaji <skaji@cpan.org>

This library is free software; you can redistribute it and/or modify
it under the same terms as Perl itself.

=cut
