# TODO: SID infos should be spewed out in an organized fashion
# (alphabetically)
#
# Version 5 reports include the raw flags and configuration, generated SID
# addresses, panning settings, FM OPL requirement, and embedded song lengths.
# External song lengths take precedence in SONGLEN; embedded lengths are also
# reported separately. Audio::SID 5.00 or newer is required.

use Audio::SID 5.00;
use File::Find;
use utf8;
use Encode;

my %SIDlist;
my @v5Fields = qw(V5FLAGS SIDCOUNT MULTISIDCONFIG SIDADDRESSCONFIG
                  SIDADDRESSCONFIGSTART SIDADDRS SIDPANNINGLAYOUT SIDPANNINGMODE
                  EMBEDDEDSONGLENGTHS EMBEDDEDSONGLEN FMOPL);

sub songLengths {
    my ($filename) = @_;
    return $SIDlist{$filename}{songlengths} if exists($SIDlist{$filename}{songlengths});

    my $alternate = $filename;
    $alternate =~ s/\.sid/_PSID.sid/i;
    return $SIDlist{$alternate}{songlengths}
        if exists($SIDlist{$alternate}) && exists($SIDlist{$alternate}{songlengths});

    return $SIDlist{$filename}{v5}{EMBEDDEDSONGLEN}
        if exists($SIDlist{$filename}{v5}) && $SIDlist{$filename}{v5}{EMBEDDEDSONGLENGTHS} eq 'YES';
    return 'UNKNOWN';
}

sub csvField {
    my ($value) = @_;
    $value = '' unless defined($value);
    $value =~ s/"/""/g;
    return qq("$value");
}

sub printV5Text {
    my ($fh, $sid) = @_;
    return unless exists($sid->{v5});
    foreach my $field (@v5Fields) {
        print $fh "\t$field: $sid->{v5}{$field}\n";
    }
}

sub printV5CSV {
    my ($fh, $sid) = @_;
    foreach my $field (@v5Fields) {
        print $fh ',', csvField(exists($sid->{v5}) ? $sid->{v5}{$field} : '');
    }
}

sub readFiles {

    $filename = $File::Find::name;
    if ($filename !~ /\.sid$/i) {
        print "$filename\n";
    }
    elsif ($mySID->read($_)) {
        $filename =~ s/^\.//;
        $SIDlist{$filename}{magicID} = $mySID->get('magicID');
        $SIDlist{$filename}{version} = $mySID->get('version');
        $SIDlist{$filename}{dataOffset} = $mySID->get('dataOffset');

        $SIDlist{$filename}{title} = $mySID->get('title');
        $SIDlist{$filename}{title} =~ s/\x00//g;
        $SIDlist{$filename}{title} = decode("cp1252", $SIDlist{$filename}{title});

        $SIDlist{$filename}{author} = $mySID->get('author');
        $SIDlist{$filename}{author} =~ s/\x00//g;
        $SIDlist{$filename}{author} = decode("cp1252", $SIDlist{$filename}{author});

        $SIDlist{$filename}{copyright} = $mySID->get('released');
        $SIDlist{$filename}{copyright} =~ s/\x00//g;
        $SIDlist{$filename}{copyright} = decode("cp1252", $SIDlist{$filename}{copyright});

        $SIDlist{$filename}{size} = $mySID->getFileSize();
        $SIDlist{$filename}{songs} = $mySID->get('songs');
        $SIDlist{$filename}{startSong} = $mySID->get('startSong');
        $SIDlist{$filename}{speed} = $mySID->get('speed');
#        $SIDlist{$filename}{flags} = $mySID->get('flags');
        $SIDlist{$filename}{MUSPlayer} = $mySID->getMUSPlayer();
        $SIDlist{$filename}{PlaySID} = $mySID->getPlaySID();
        $SIDlist{$filename}{C64BASIC} = $mySID->getC64BASIC();
        $SIDlist{$filename}{clock} = $mySID->getClockByName();
        $SIDlist{$filename}{SIDModel} = $mySID->getSIDModelByName();

        if ($SIDlist{$filename}{version} >= 3) {
            $SIDlist{$filename}{SecondSIDModel} = $mySID->getSIDModelByName(2);
            $SIDlist{$filename}{SecondSIDAddress} = $mySID->getSIDAddress(2);
        }

        if ($SIDlist{$filename}{version} >= 4) {
            $SIDlist{$filename}{ThirdSIDModel} = $mySID->getSIDModelByName(3);
            $SIDlist{$filename}{ThirdSIDAddress} = $mySID->getSIDAddress(3);
        }

        if ($SIDlist{$filename}{version} == 5) {
            my $flags = $mySID->get('flags');
            my $config = $mySID->get('multiSidConfig');
            my $start = $mySID->get('sidAddressConfigStart');
            my $count = $config ? $config & 0x0f : 1;
            my @addresses = map { sprintf('$%04X', $mySID->getSIDAddress($_)) } 1..$count;
            my @layouts = ('Standard', 'L/C/R', 'Center First', 'Fully Centered');
            my @modes = ('Direct', 'Reverse', 'Group', 'Spread');
            my $layout = $mySID->getSIDPanningLayout();
            my $mode = $mySID->getSIDPanningMode();
            my $lengths = $mySID->get('songLengths');
            my $formattedLengths = '';
            if (defined($lengths)) {
                $formattedLengths = join(' ', map {
                    my $seconds = int($_ / 1000);
                    sprintf('%02d:%02d.%03d', int($seconds / 60), $seconds % 60, $_ % 1000)
                } @$lengths);
            }
            $SIDlist{$filename}{v5} = {
                V5FLAGS => sprintf('0x%04X', $flags),
                SIDCOUNT => $count,
                MULTISIDCONFIG => sprintf('0x%02X', $config),
                SIDADDRESSCONFIG => $config >> 4,
                SIDADDRESSCONFIGSTART => sprintf('0x%02X', $start),
                SIDADDRS => join(' ', @addresses),
                SIDPANNINGLAYOUT => "$layout ($layouts[$layout])",
                SIDPANNINGMODE => "$mode ($modes[$mode])",
                EMBEDDEDSONGLENGTHS => defined($lengths) ? 'YES' : 'NO',
                EMBEDDEDSONGLEN => $formattedLengths,
                FMOPL => ($flags & 0x800) ? 'YES' : 'NO',
            };
        }

        $SIDlist{$filename}{loadAddr} = $mySID->get('loadAddress');
        $SIDlist{$filename}{loadRangeStart} = $mySID->getRealLoadAddress();
        $SIDlist{$filename}{loadRangeEnd} = $mySID->getRealLoadAddress() + length($mySID->get('data')) - 1;
        if ($SIDlist{$filename}{loadAddr} == 0) {
            $SIDlist{$filename}{loadRangeEnd} -= 2;
        }
        $SIDlist{$filename}{initAddr} = $mySID->get('initAddress');
        $SIDlist{$filename}{playAddr} = $mySID->get('playAddress');
        $SIDlist{$filename}{startPage} = $mySID->get('startPage');
        $SIDlist{$filename}{pageLength} = $mySID->get('pageLength');
        $SIDlist{$filename}{MD5} = $mySID->getMD5();
        $processed++;
    }
    else
    {
        print "DID NOT PROCESS: $filename\n";
    }
}

$mySID = Audio::SID->new();

find (\&readFiles, ".");

if (-r 'DOCUMENTS/Songlengths.txt') {
    print "\n\nReading /DOCUMENTS/Songlengths.txt...\n";

    open (LENGTHS, '< DOCUMENTS/Songlengths.txt') or die "Cannot open Songlengths.txt: $!";

    while (<LENGTHS>) {
        if (/^;\s+(\/.*\.sid)$/) {
            $filename = $1;
        }
        elsif (/^(.+)=(.+)$/) {
#            $SIDlist{$filename}{MD5} = $1;
            $SIDlist{$filename}{songlengths} = $2;
        }
    }

    close LENGTHS;
}

if (-r 'DOCUMENTS/Songlengths.md5') {
    print "\n\nReading /DOCUMENTS/Songlengths.md5...\n";

    open (LENGTHSMD5, '< DOCUMENTS/Songlengths.md5') or die "Cannot open Songlengths.md5: $!";

    while (<LENGTHSMD5>) {
        if (/^;\s+(\/.*\.sid)$/) {
            $filename = $1;
        }
        elsif (/^(.+)=(.+)$/) {
            $SIDlist{$filename}{songlengthsMD5} = $1;
            $SIDlist{$filename}{songlengths} = $2;
        }
    }

    close LENGTHSMD5;
}

if (-r 'DOCUMENTS/STIL.txt') {
    print "\n\nReading /DOCUMENTS/STIL.txt...\n";

    open (STIL, '< DOCUMENTS/STIL.txt') or die "Cannot open STIL.txt: $!";

    while (<STIL>) {
        if (/^(\/\S+)\s*$/) {
            $filename = $1;
            while (<STIL>) {
                last if (/^\s*$/);
                $SIDlist{$filename}{STIL} .= decode("cp1252", $_);
            }
        }
    }

    close STIL;
}

#######

print "\n\nWriting SIDlist.txt (Windows-1252 encoded)...\n";

open (my $SIDLISTfile, ">:encoding(cp1252)","SIDlist.txt") or die "Cannot write SIDlist.txt: $!";

foreach (sort {uc($a) cmp uc($b)} keys %SIDlist) {
    print $SIDLISTfile "$_\n";
    if ($_ =~ /\.sid$/i && exists($SIDlist{$_}{magicID})) {
        print $SIDLISTfile "\tFORMAT: $SIDlist{$_}{magicID}\n";
        print $SIDLISTfile "\tVERSION: $SIDlist{$_}{version}\n";
        printf $SIDLISTfile "\tDATAOFFSET: 0x%08X\n", $SIDlist{$_}{dataOffset};
        print $SIDLISTfile "\tMD5: $SIDlist{$_}{MD5}\n";

        if (!exists($SIDlist{$_}{songlengthsMD5})) {
            $tempname = $_;
            $tempname =~ s/\.sid/_PSID.sid/;
            if (exists($SIDlist{$tempname}) and exists($SIDlist{$tempname}{songlengthsMD5})) {
                print $SIDLISTfile "\tMD5_FROM_SONGLEN: $SIDlist{$tempname}{songlengthsMD5}\n";
            }
            else {
                print $SIDLISTfile "\tMD5_FROM_SONGLEN: UNKNOWN\n";
            }
        }
        else {
            print $SIDLISTfile "\tMD5_FROM_SONGLEN: $SIDlist{$_}{songlengthsMD5}\n";
        }

        print $SIDLISTfile "\tTITLE: $SIDlist{$_}{title}\n";
        print $SIDLISTfile "\tAUTHOR: $SIDlist{$_}{author}\n";
        print $SIDLISTfile "\tRELEASED: $SIDlist{$_}{copyright}\n";
        print $SIDLISTfile "\tSONGS: $SIDlist{$_}{songs}\n";
        print $SIDLISTfile "\tSTARTSONG: $SIDlist{$_}{startSong}\n";

        print $SIDLISTfile "\tSONGLEN: " . songLengths($_) . "\n";

        print $SIDLISTfile "\tSIZE: $SIDlist{$_}{size} bytes\n";
        printf $SIDLISTfile "\tINITADDR: \$%04X\n", $SIDlist{$_}{initAddr};
        printf $SIDLISTfile "\tPLAYADDR: \$%04X\n", $SIDlist{$_}{playAddr};
#        printf $SIDLISTfile "\tLOADADDR: \$%04X\n", $SIDlist{$_}{loadAddr};
        printf $SIDLISTfile "\tLOADRANGE: \$%04X-\$%04X\n", $SIDlist{$_}{loadRangeStart}, $SIDlist{$_}{loadRangeEnd};
        printf $SIDLISTfile "\tSPEED: 0x%08X\n", $SIDlist{$_}{speed};
#        printf $SIDLISTfile "\tFLAGS: 0x%04X\n", $SIDlist{$_}{flags};
        printf $SIDLISTfile "\tMUSPLAYER: $SIDlist{$_}{MUSPlayer}\n";
        printf $SIDLISTfile "\tPLAYSID: $SIDlist{$_}{PlaySID}\n" if (defined($SIDlist{$_}{PlaySID}));
        printf $SIDLISTfile "\tC64BASIC: $SIDlist{$_}{C64BASIC}\n" if (defined($SIDlist{$_}{C64BASIC}));
        printf $SIDLISTfile "\tCLOCK: $SIDlist{$_}{clock}\n";
        printf $SIDLISTfile "\tSIDMODEL: $SIDlist{$_}{SIDModel}";

        if (defined($SIDlist{$_}{SecondSIDModel})) {
            printf $SIDLISTfile ", $SIDlist{$_}{SecondSIDModel}";
        }

        if (defined($SIDlist{$_}{ThirdSIDModel})) {
            printf $SIDLISTfile ", $SIDlist{$_}{ThirdSIDModel}";
        }

        printf $SIDLISTfile "\n";

        printf $SIDLISTfile "\tSTARTPAGE: \$%02X\n", $SIDlist{$_}{startPage};
        printf $SIDLISTfile "\tPAGELEN: \$%02X\n", $SIDlist{$_}{pageLength};

        if (defined($SIDlist{$_}{SecondSIDAddress})) {
            printf $SIDLISTfile "\tSECONDSIDADDR: \$%04X\n", $SIDlist{$_}{SecondSIDAddress};
        }

        if (defined($SIDlist{$_}{ThirdSIDAddress})) {
            printf $SIDLISTfile "\tTHIRDSIDADDR: \$%04X\n", $SIDlist{$_}{ThirdSIDAddress};
        }
        printV5Text($SIDLISTfile, $SIDlist{$_});
    }
    print $SIDLISTfile "\tSTIL: " . ($SIDlist{$_}{STIL} ? "YES" : "NO") . "\n";
    foreach $STILline (split (/[\r\n]+/, $SIDlist{$_}{STIL})) {
        print $SIDLISTfile "\t\t$STILline\n";
    }
    print $SIDLISTfile "\n";
}

print $SIDLISTfile "=-=-=-=-=-=-=-=-=-=-\n";
print $SIDLISTfile "Processed: $processed files\n";

close ($SIDLISTfile) or die "Cannot close SIDlist.txt: $!";

#######

print "\n\nWriting SIDlist_UTF8.txt...\n";

open (my $SIDLISTfile, ">:encoding(utf-8)","SIDlist_UTF8.txt") or die "Cannot write SIDlist_UTF8.txt: $!";

foreach (sort {uc($a) cmp uc($b)} keys %SIDlist) {
    print $SIDLISTfile "$_\n";
    if ($_ =~ /\.sid$/i && exists($SIDlist{$_}{magicID})) {
        print $SIDLISTfile "\tFORMAT: $SIDlist{$_}{magicID}\n";
        print $SIDLISTfile "\tVERSION: $SIDlist{$_}{version}\n";
        printf $SIDLISTfile "\tDATAOFFSET: 0x%08X\n", $SIDlist{$_}{dataOffset};
        print $SIDLISTfile "\tMD5: $SIDlist{$_}{MD5}\n";

        if (!exists($SIDlist{$_}{songlengthsMD5})) {
            $tempname = $_;
            $tempname =~ s/\.sid/_PSID.sid/;
            if (exists($SIDlist{$tempname}) and exists($SIDlist{$tempname}{songlengthsMD5})) {
                print $SIDLISTfile "\tMD5_FROM_SONGLEN: $SIDlist{$tempname}{songlengthsMD5}\n";
            }
            else {
                print $SIDLISTfile "\tMD5_FROM_SONGLEN: UNKNOWN\n";
            }
        }
        else {
            print $SIDLISTfile "\tMD5_FROM_SONGLEN: $SIDlist{$_}{songlengthsMD5}\n";
        }

        print $SIDLISTfile "\tTITLE: $SIDlist{$_}{title}\n";
        print $SIDLISTfile "\tAUTHOR: $SIDlist{$_}{author}\n";
        print $SIDLISTfile "\tRELEASED: $SIDlist{$_}{copyright}\n";
        print $SIDLISTfile "\tSONGS: $SIDlist{$_}{songs}\n";
        print $SIDLISTfile "\tSTARTSONG: $SIDlist{$_}{startSong}\n";

        print $SIDLISTfile "\tSONGLEN: " . songLengths($_) . "\n";

        print $SIDLISTfile "\tSIZE: $SIDlist{$_}{size} bytes\n";
        printf $SIDLISTfile "\tINITADDR: \$%04X\n", $SIDlist{$_}{initAddr};
        printf $SIDLISTfile "\tPLAYADDR: \$%04X\n", $SIDlist{$_}{playAddr};
#        printf $SIDLISTfile "\tLOADADDR: \$%04X\n", $SIDlist{$_}{loadAddr};
        printf $SIDLISTfile "\tLOADRANGE: \$%04X-\$%04X\n", $SIDlist{$_}{loadRangeStart}, $SIDlist{$_}{loadRangeEnd};
        printf $SIDLISTfile "\tSPEED: 0x%08X\n", $SIDlist{$_}{speed};
#        printf $SIDLISTfile "\tFLAGS: 0x%04X\n", $SIDlist{$_}{flags};
        printf $SIDLISTfile "\tMUSPLAYER: $SIDlist{$_}{MUSPlayer}\n";
        printf $SIDLISTfile "\tPLAYSID: $SIDlist{$_}{PlaySID}\n" if (defined($SIDlist{$_}{PlaySID}));
        printf $SIDLISTfile "\tC64BASIC: $SIDlist{$_}{C64BASIC}\n" if (defined($SIDlist{$_}{C64BASIC}));
        printf $SIDLISTfile "\tCLOCK: $SIDlist{$_}{clock}\n";
        printf $SIDLISTfile "\tSIDMODEL: $SIDlist{$_}{SIDModel}";

        if (defined($SIDlist{$_}{SecondSIDModel})) {
            printf $SIDLISTfile ", $SIDlist{$_}{SecondSIDModel}";
        }

        if (defined($SIDlist{$_}{ThirdSIDModel})) {
            printf $SIDLISTfile ", $SIDlist{$_}{ThirdSIDModel}";
        }

        printf $SIDLISTfile "\n";

        printf $SIDLISTfile "\tSTARTPAGE: \$%02X\n", $SIDlist{$_}{startPage};
        printf $SIDLISTfile "\tPAGELEN: \$%02X\n", $SIDlist{$_}{pageLength};

        if (defined($SIDlist{$_}{SecondSIDAddress})) {
            printf $SIDLISTfile "\tSECONDSIDADDR: \$%04X\n", $SIDlist{$_}{SecondSIDAddress};
        }

        if (defined($SIDlist{$_}{ThirdSIDAddress})) {
            printf $SIDLISTfile "\tTHIRDSIDADDR: \$%04X\n", $SIDlist{$_}{ThirdSIDAddress};
        }
        printV5Text($SIDLISTfile, $SIDlist{$_});
    }
    print $SIDLISTfile "\tSTIL: " . ($SIDlist{$_}{STIL} ? "YES" : "NO") . "\n";
    foreach $STILline (split (/[\r\n]+/, $SIDlist{$_}{STIL})) {
        print $SIDLISTfile "\t\t$STILline\n";
    }
    print $SIDLISTfile "\n";
}

print $SIDLISTfile "=-=-=-=-=-=-=-=-=-=-\n";
print $SIDLISTfile "Processed: $processed files\n";

close ($SIDLISTfile) or die "Cannot close SIDlist_UTF8.txt: $!";

#######

print "\n\nWriting SIDlist.csv (Windows-1252 encoded)...\n";

open (my $SIDLISTfile, ">:encoding(cp1252)","SIDlist.csv") or die "Cannot write SIDlist.csv: $!";

print $SIDLISTfile '"FILENAME","FORMAT","VERSION","DATAOFFSET","MD5","TITLE","AUTHOR","RELEASED","SONGS","STARTSONG",';
print $SIDLISTfile '"SONGLEN (per tune)","SIZE (in bytes)","INITADDR","PLAYADDR","LOADRANGE","SPEED",';
print $SIDLISTfile '"MUSPLAYER","PLAYSID/C64BASIC","CLOCK","SIDMODEL","STARTPAGE","PAGELEN","SECONDSIDADDR","THIRSIDADDR","STIL","STILENTRY"';
print $SIDLISTfile ',', csvField($_) for @v5Fields;
print $SIDLISTfile "\n";

foreach (sort {uc($a) cmp uc($b)} keys %SIDlist) {
    if ($_ =~ /\.sid$/i && exists($SIDlist{$_}{magicID})) {
        print $SIDLISTfile csvField($_), ",";
        print $SIDLISTfile "\"$SIDlist{$_}{magicID}\",";
        print $SIDLISTfile "\"$SIDlist{$_}{version}\",";
        printf $SIDLISTfile "\"0x%08X\",", $SIDlist{$_}{dataOffset};
        print $SIDLISTfile "\"$SIDlist{$_}{MD5}\",";
        print $SIDLISTfile csvField($SIDlist{$_}{title}), ",";
        print $SIDLISTfile csvField($SIDlist{$_}{author}), ",";
        print $SIDLISTfile csvField($SIDlist{$_}{copyright}), ",";
        print $SIDLISTfile "\"$SIDlist{$_}{songs}\",";
        print $SIDLISTfile "\"$SIDlist{$_}{startSong}\",";

        print $SIDLISTfile csvField(songLengths($_)), ",";

        print $SIDLISTfile "\"$SIDlist{$_}{size}\",";
        printf $SIDLISTfile "\"\"\"\$%04X\"\"\",", $SIDlist{$_}{initAddr};
        printf $SIDLISTfile "\"\"\"\$%04X\"\"\",", $SIDlist{$_}{playAddr};
#        printf $SIDLISTfile "\"\"\"\$%04X\"\"\",", $SIDlist{$_}{loadAddr};
        printf $SIDLISTfile "\"\"\"\$%04X-\$%04X\"\"\",", $SIDlist{$_}{loadRangeStart}, $SIDlist{$_}{loadRangeEnd};
        printf $SIDLISTfile "\"0x%08X\",", $SIDlist{$_}{speed};
#        printf $SIDLISTfile "\"0x%04X\",", $SIDlist{$_}{flags};
        printf $SIDLISTfile "\"$SIDlist{$_}{MUSPlayer}\",";
        if (defined($SIDlist{$_}{PlaySID})) {
            printf $SIDLISTfile "\"$SIDlist{$_}{PlaySID}\",";
        }
        elsif (defined($SIDlist{$_}{C64BASIC})) {
            printf $SIDLISTfile "\"$SIDlist{$_}{C64BASIC}\",";
        }
        printf $SIDLISTfile "\"$SIDlist{$_}{clock}\",";
        printf $SIDLISTfile "\"$SIDlist{$_}{SIDModel}";

        if (defined($SIDlist{$_}{SecondSIDModel})) {
            printf $SIDLISTfile ",$SIDlist{$_}{SecondSIDModel}";
        }

        if (defined($SIDlist{$_}{ThirdSIDModel})) {
            printf $SIDLISTfile ",$SIDlist{$_}{ThirdSIDModel}";
        }

        printf $SIDLISTfile "\",";

        printf $SIDLISTfile "\"\"\"\$%02X\"\"\",", $SIDlist{$_}{startPage};
        printf $SIDLISTfile "\"\"\"\$%02X\"\"\",", $SIDlist{$_}{pageLength};

        if (defined($SIDlist{$_}{SecondSIDAddress})) {
            printf $SIDLISTfile "\"\"\"\$%04X\"\"\",", $SIDlist{$_}{SecondSIDAddress};
        }
        else {
            printf $SIDLISTfile "\"NO\",";
        }

        if (defined($SIDlist{$_}{ThirdSIDAddress})) {
            printf $SIDLISTfile "\"\"\"\$%04X\"\"\",", $SIDlist{$_}{ThirdSIDAddress};
        }
        else {
            printf $SIDLISTfile "\"NO\",";
        }

        print $SIDLISTfile "\"" . ($SIDlist{$_}{STIL} ? "YES" : "NO") . "\",";
        if ($SIDlist{$_}{STIL}) {
            print $SIDLISTfile "\"";
            foreach $STILline (split (/[\r\n]+/, $SIDlist{$_}{STIL})) {
                $STILline =~ s/\"/\"\"/g;
                print $SIDLISTfile "$STILline\r";
            }
            print $SIDLISTfile "\"";
        }
        else {
            print $SIDLISTfile "\"\"";
        }
        printV5CSV($SIDLISTfile, $SIDlist{$_});
        print $SIDLISTfile "\n";
    }
}

close ($SIDLISTfile) or die "Cannot close SIDlist.csv: $!";

#######

print "\n\nWriting SIDlist_UTF8.csv...\n";

open (my $SIDLISTfile, ">:encoding(utf-8)","SIDlist_UTF8.csv") or die "Cannot write SIDlist_UTF8.csv: $!";

print $SIDLISTfile '"FILENAME","FORMAT","VERSION","DATAOFFSET","MD5","TITLE","AUTHOR","RELEASED","SONGS","STARTSONG",';
print $SIDLISTfile '"SONGLEN (per tune)","SIZE (in bytes)","INITADDR","PLAYADDR","LOADRANGE","SPEED",';
print $SIDLISTfile '"MUSPLAYER","PLAYSID/C64BASIC","CLOCK","SIDMODEL","STARTPAGE","PAGELEN","SECONDSIDADDR","THIRSIDADDR","STIL","STILENTRY"';
print $SIDLISTfile ',', csvField($_) for @v5Fields;
print $SIDLISTfile "\n";

foreach (sort {uc($a) cmp uc($b)} keys %SIDlist) {
    if ($_ =~ /\.sid$/i && exists($SIDlist{$_}{magicID})) {
        print $SIDLISTfile csvField($_), ",";
        print $SIDLISTfile "\"$SIDlist{$_}{magicID}\",";
        print $SIDLISTfile "\"$SIDlist{$_}{version}\",";
        printf $SIDLISTfile "\"0x%08X\",", $SIDlist{$_}{dataOffset};
        print $SIDLISTfile "\"$SIDlist{$_}{MD5}\",";
        print $SIDLISTfile csvField($SIDlist{$_}{title}), ",";
        print $SIDLISTfile csvField($SIDlist{$_}{author}), ",";
        print $SIDLISTfile csvField($SIDlist{$_}{copyright}), ",";
        print $SIDLISTfile "\"$SIDlist{$_}{songs}\",";
        print $SIDLISTfile "\"$SIDlist{$_}{startSong}\",";

        print $SIDLISTfile csvField(songLengths($_)), ",";

        print $SIDLISTfile "\"$SIDlist{$_}{size}\",";
        printf $SIDLISTfile "\"\"\"\$%04X\"\"\",", $SIDlist{$_}{initAddr};
        printf $SIDLISTfile "\"\"\"\$%04X\"\"\",", $SIDlist{$_}{playAddr};
#        printf $SIDLISTfile "\"\"\"\$%04X\"\"\",", $SIDlist{$_}{loadAddr};
        printf $SIDLISTfile "\"\"\"\$%04X-\$%04X\"\"\",", $SIDlist{$_}{loadRangeStart}, $SIDlist{$_}{loadRangeEnd};
        printf $SIDLISTfile "\"0x%08X\",", $SIDlist{$_}{speed};
#        printf $SIDLISTfile "\"0x%04X\",", $SIDlist{$_}{flags};
        printf $SIDLISTfile "\"$SIDlist{$_}{MUSPlayer}\",";
        if (defined($SIDlist{$_}{PlaySID})) {
            printf $SIDLISTfile "\"$SIDlist{$_}{PlaySID}\",";
        }
        elsif (defined($SIDlist{$_}{C64BASIC})) {
            printf $SIDLISTfile "\"$SIDlist{$_}{C64BASIC}\",";
        }
        printf $SIDLISTfile "\"$SIDlist{$_}{clock}\",";
        printf $SIDLISTfile "\"$SIDlist{$_}{SIDModel}";

        if (defined($SIDlist{$_}{SecondSIDModel})) {
            printf $SIDLISTfile ",$SIDlist{$_}{SecondSIDModel}";
        }

        if (defined($SIDlist{$_}{ThirdSIDModel})) {
            printf $SIDLISTfile ",$SIDlist{$_}{ThirdSIDModel}";
        }

        printf $SIDLISTfile "\",";

        printf $SIDLISTfile "\"\"\"\$%02X\"\"\",", $SIDlist{$_}{startPage};
        printf $SIDLISTfile "\"\"\"\$%02X\"\"\",", $SIDlist{$_}{pageLength};

        if (defined($SIDlist{$_}{SecondSIDAddress})) {
            printf $SIDLISTfile "\"\"\"\$%04X\"\"\",", $SIDlist{$_}{SecondSIDAddress};
        }
        else {
            printf $SIDLISTfile "\"NO\",";
        }

        if (defined($SIDlist{$_}{ThirdSIDAddress})) {
            printf $SIDLISTfile "\"\"\"\$%04X\"\"\",", $SIDlist{$_}{ThirdSIDAddress};
        }
        else {
            printf $SIDLISTfile "\"NO\",";
        }

        print $SIDLISTfile "\"" . ($SIDlist{$_}{STIL} ? "YES" : "NO") . "\",";
        if ($SIDlist{$_}{STIL}) {
            print $SIDLISTfile "\"";
            foreach $STILline (split (/[\r\n]+/, $SIDlist{$_}{STIL})) {
                $STILline =~ s/\"/\"\"/g;
                print $SIDLISTfile "$STILline\r";
            }
            print $SIDLISTfile "\"";
        }
        else {
            print $SIDLISTfile "\"\"";
        }
        printV5CSV($SIDLISTfile, $SIDlist{$_});
        print $SIDLISTfile "\n";
    }
}

close ($SIDLISTfile) or die "Cannot close SIDlist_UTF8.csv: $!";
