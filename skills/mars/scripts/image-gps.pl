#!/usr/bin/env perl
# Detects GPS coordinates in JPEG, PNG, and WebP metadata without printing them.
#   image-gps.pl < image          exit 10 if the image has a location, 0 if not
#   image-gps.pl --list < names   prints each listed file that has a location
use strict;
use warnings;

# True when a GPS latitude or longitude in this TIFF block has a non-zero value.
# Some cameras write an all-zero GPS block when they have no fix, which reveals nothing.
sub tiff_has_gps {
    my ($t) = @_;
    return 0 if length($t) < 8;
    my $le = substr($t, 0, 2) eq 'II';
    return 0 unless $le || substr($t, 0, 2) eq 'MM';
    my ($s, $l) = $le ? ('v', 'V') : ('n', 'N');
    my $u16 = sub { $_[0] + 2 <= length $t ? unpack($s, substr($t, $_[0], 2)) : 0 };
    my $u32 = sub { $_[0] + 4 <= length $t ? unpack($l, substr($t, $_[0], 4)) : 0 };
    my $entries = sub {
        my ($ifd) = @_;
        return map { $ifd + 2 + 12 * $_ } 0 .. $u16->($ifd) - 1;
    };
    for my $e ($entries->($u32->(4))) {
        next unless $u16->($e) == 0x8825;
        for my $g ($entries->($u32->($e + 8))) {
            my $tag = $u16->($g);
            next unless ($tag == 2 || $tag == 4) && $u16->($g + 2) == 5;
            my $at = $u32->($g + 8);
            for my $i (0 .. 2) {
                return 1 if $u32->($at + 8 * $i) && $u32->($at + 8 * $i + 4);
            }
        }
    }
    return 0;
}

sub exif_has_gps { my ($d) = @_; $d =~ s/^Exif\0\0//; return tiff_has_gps($d) }
sub xmp_has_gps { return $_[0] =~ /exif:GPSL(?:at|ong)itude\b/ ? 1 : 0 }

sub jpeg_has_gps {
    my ($d) = @_;
    my $p = 2;
    while ($p + 4 <= length $d) {
        my ($ff, $marker, $len) = unpack 'CCn', substr($d, $p, 4);
        # Pixel data starts at SOS (0xDA); metadata always comes before it.
        last if $ff != 0xFF || $marker == 0xDA || $marker == 0xD9 || $len < 2;
        if ($marker == 0xE1) {
            my $seg = substr($d, $p + 4, $len - 2);
            return 1 if $seg =~ /^Exif\0\0/ ? exif_has_gps($seg) : xmp_has_gps($seg);
        }
        $p += 2 + $len;
    }
    return 0;
}

sub png_has_gps {
    my ($d) = @_;
    my $p = 8;
    while ($p + 8 <= length $d) {
        my ($len, $type) = unpack 'Na4', substr($d, $p, 8);
        my $body = $p + 8 + $len <= length $d ? substr($d, $p + 8, $len) : last;
        return 1 if $type eq 'eXIf' && exif_has_gps($body);
        return 1 if $type =~ /^(?:iTXt|tEXt)$/ && xmp_has_gps($body);
        $p += 12 + $len;
    }
    return 0;
}

sub webp_has_gps {
    my ($d) = @_;
    my $p = 12;
    while ($p + 8 <= length $d) {
        my ($type, $len) = unpack 'a4V', substr($d, $p, 8);
        my $body = $p + 8 + $len <= length $d ? substr($d, $p + 8, $len) : last;
        return 1 if $type eq 'EXIF' && exif_has_gps($body);
        return 1 if $type eq 'XMP ' && xmp_has_gps($body);
        $p += 8 + $len + $len % 2;
    }
    return 0;
}

sub has_gps {
    my ($d) = @_;
    return jpeg_has_gps($d) if $d =~ /^\xFF\xD8/;
    return png_has_gps($d) if $d =~ /^\x89PNG\r\n\x1A\n/;
    return webp_has_gps($d) if $d =~ /^RIFF....WEBP/s;
    return 0;
}

sub slurp { my ($fh) = @_; binmode $fh; local $/; my $d = <$fh>; return defined $d ? $d : '' }

if (@ARGV && $ARGV[0] eq '--list') {
    my $unreadable = 0;
    while (my $name = <STDIN>) {
        chomp $name;
        my $fh;
        # A tracked file can be deleted on disk; anything else unreadable is reported through the exit code.
        next unless -e $name;
        if (!open $fh, '<', $name) { $unreadable = 1; next }
        print "$name\n" if has_gps(slurp($fh));
        close $fh;
    }
    exit $unreadable;
}
exit(has_gps(slurp(\*STDIN)) ? 10 : 0);
