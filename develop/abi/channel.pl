use v5.24;
use warnings;
use DynaLoader ();

package Channel;
sub enter { $_[0]->() }
sub connect_local {
    my ($mode) = @_;
    die "Unknown channel" unless $mode eq 'sync' || $mode eq 'worker';
    my $lib = DynaLoader::dl_load_file("./native-build/abi/$mode.so", 0)
        or die DynaLoader::dl_error();
    # Only read the exported int in this trusted, resident test image.
    my $ptr = DynaLoader::dl_find_symbol($lib, 'service_fd') or die DynaLoader::dl_error();
    my $fd = unpack('l', unpack('P4', pack('J', $ptr)));
    die "Worker unavailable" if $fd < 0;
    open my $fh, '+<&=', $fd or die "Adopt worker socket: $!";
    binmode $fh;
    my $pid = $$;

    my $tick;
    if ($mode eq 'sync') {
        require Config;
        require Perl::Standalone::Native;
        Perl::Standalone::Native::target();
        my $name = $Config::Config{usemultiplicity} ? 'tick_multi' : 'tick_single';
        my $sym = DynaLoader::dl_find_symbol($lib, $name) or die DynaLoader::dl_error();
        $tick = DynaLoader::dl_install_xsub('Channel::_tick', $sym) or die DynaLoader::dl_error();
    }

    my $receive = sub {
        my ($size) = @_;
        my $buf = '';
        while (length($buf) < $size) {
            sysread($fh, $buf, $size - length($buf), length($buf)) or die "Worker read failed";
        }
        return $buf;
    };

    return sub {
        my ($bytes) = @_;
        die "Cannot reuse worker after fork" if $pid != $$;
        die "Expected bytes" if !defined($bytes) || ref($bytes) || utf8::is_utf8($bytes);
        return undef if length($bytes) > 16385;
        my $buf = pack('L', length($bytes)) . $bytes;
        my $offset = 0;
        while ($offset < length($buf)) {
            my $n = syswrite($fh, $buf, length($buf) - $offset, $offset) or die "Worker write failed";
            $offset += $n;
        }
        enter($tick) if $tick;
        my $len = unpack('L', $receive->(4));
        return $len > 16385 ? undef : $receive->($len);
    };
}

1;
