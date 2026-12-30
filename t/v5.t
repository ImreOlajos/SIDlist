use strict;
use warnings;
use Test::More;
use Audio::SID 5.00;
use Encode qw(decode);
use File::Spec;
use File::Temp qw(tempdir);
use FindBin;
use Cwd qw(getcwd abs_path);

my $script = abs_path(File::Spec->catfile($FindBin::Bin, File::Spec->updir, 'SIDlist.pl'));
my $old_dir = getcwd();
my $dir = tempdir(CLEANUP => 1);
chdir($dir) or die $!;

my $title = ('Long ' x 8) . decode('cp1252', "\x80") . ' "title"';
my $sid = Audio::SID->new();
$sid->set(version => 5, magicID => 'PSID', flags => 0xF80,
    title => $title, author => 'Author', released => '2026',
    songs => 2, startSong => 1, songLengths => [0, 5999999],
    multiSidConfig => 0x0F, sidAddressConfigStart => 0,
    data => "\x00\x10\x60");
$sid->write('many.sid');
$sid->write('embedded.SID');

my $single = Audio::SID->new();
$single->set(version => 5, magicID => 'PSID', flags => 0,
    title => 'Single', author => 'Author', released => '2026',
    multiSidConfig => 0, sidAddressConfigStart => 0,
    data => "\x00\x10\x60");
$single->write('single.sid');

my $rsid = Audio::SID->new();
$rsid->set(version => 5, flags => 0x40,
    title => 'RSID', author => 'Author', released => '2026',
    multiSidConfig => 0x45, sidAddressConfigStart => 0x60,
    data => "\x00\x10\x60");
$rsid->write('rsid.sid');

my $legacy = Audio::SID->new();
$legacy->set(magicID => 'PSID', title => 'Legacy', data => "\x00\x10\x60");
$legacy->write('legacy.sid');

mkdir('DOCUMENTS') or die $!;
open my $lengths, '>', File::Spec->catfile('DOCUMENTS', 'Songlengths.md5') or die $!;
print $lengths "; /many.sid\n", ('a' x 32), "=1:23 4:56\n";
close $lengths or die $!;
open my $stil, '>', File::Spec->catfile('DOCUMENTS', 'STIL.txt') or die $!;
print $stil "/many.sid\n  COMMENT: A \"quoted\" entry\n\n";
close $stil or die $!;

open my $process, '-|', $^X, $script or die "Cannot run SIDlist: $!";
my $output = do { local $/; <$process> };
ok(close($process), 'SIDlist completes successfully') or diag($output);

sub read_report {
    my ($path, $encoding) = @_;
    open my $fh, "<:encoding($encoding)", $path or die $!;
    return do { local $/; <$fh> };
}

sub parse_csv {
    my ($text) = @_;
    my (@rows, @row);
    pos($text) = 0;
    while ($text =~ /\G"((?:[^"]|"")*)"(\r\n|\n|,|\z)/gcs) {
        my ($value, $separator) = ($1, $2);
        $value =~ s/""/"/g;
        push @row, $value;
        if ($separator ne ',') {
            push @rows, [@row];
            @row = ();
        }
    }
    die 'Invalid CSV output' unless defined(pos($text)) && pos($text) == length($text) && !@row;
    return \@rows;
}

for my $format (['SIDlist.csv', 'cp1252'], ['SIDlist_UTF8.csv', 'utf-8']) {
    my ($file, $encoding) = @$format;
    my $rows = parse_csv(read_report($file, $encoding));
    my @header = @{shift @$rows};
    is(scalar(@$rows), 5, "$file contains each SID, including uppercase extension");
    my %files;
    for my $row (@$rows) {
        is(scalar(@$row), scalar(@header), "$file row has the header's field count");
        my %record;
        @record{@header} = @$row;
        $files{$record{FILENAME}} = \%record;
    }
    my $many = $files{'/many.sid'};
    my $embedded = $files{'/embedded.SID'};
    my $one = $files{'/single.sid'};
    my $real = $files{'/rsid.sid'};
    my $old = $files{'/legacy.sid'};
    ok($many && $embedded && $one && $real && $old, "$file retains filenames");
    is($many->{TITLE}, $title, "$file retains long Windows-1252 title and quotes");
    is($embedded->{TITLE}, $title, "$file escapes metadata consistently");
    is($many->{'SONGLEN (per tune)'}, '1:23 4:56', "$file preserves external lengths");
    is($embedded->{'SONGLEN (per tune)'}, '00:00.000 99:59.999',
       "$file uses embedded lengths when external lengths are absent");
    is($many->{EMBEDDEDSONGLEN}, '00:00.000 99:59.999', "$file retains embedded lengths separately");
    is($many->{EMBEDDEDSONGLENGTHS}, 'YES', "$file identifies embedded lengths");
    is($many->{V5FLAGS}, '0x0F80', "$file reports raw v5 flags");
    is($many->{SIDCOUNT}, 15, "$file reports total SID count");
    is($many->{MULTISIDCONFIG}, '0x0F', "$file reports raw multi-SID configuration");
    is($many->{SIDADDRESSCONFIG}, 0, "$file reports address configuration");
    is($many->{SIDADDRESSCONFIGSTART}, '0x00', "$file reports start byte");
    is($many->{SIDADDRS}, join(' ', map { sprintf('$%04X', 0xD400 + $_ * 0x20) } 0..14),
       "$file reports all fifteen SID addresses");
    is($many->{SIDPANNINGLAYOUT}, '2 (Center First)', "$file reports panning layout");
    is($many->{SIDPANNINGMODE}, '3 (Spread)', "$file reports panning mode");
    is($many->{FMOPL}, 'YES', "$file reports FM OPL");
    is($many->{LOADRANGE}, '"$1000-$1000"', "$file excludes attachment from load range");
    like($many->{STILENTRY}, qr/A "quoted" entry/, "$file retains quoted STIL data");
    is($one->{SIDCOUNT}, 1, "$file reports one SID");
    is($one->{SIDADDRS}, '$D400', "$file reports primary SID address");
    is($one->{EMBEDDEDSONGLENGTHS}, 'NO', "$file reports absent embedded lengths");
    is($one->{FMOPL}, 'NO', "$file reports absent FM OPL");
    is($one->{'SONGLEN (per tune)'}, 'UNKNOWN', "$file retains unknown lengths");
    is($real->{FORMAT}, 'RSID', "$file retains RSID format");
    is($real->{MULTISIDCONFIG}, '0x45', "$file reports alternating configuration");
    is($real->{SIDADDRESSCONFIG}, 4, "$file reports alternating configuration number");
    is($real->{SIDADDRESSCONFIGSTART}, '0x60', "$file reports nondefault start byte");
    is($real->{SIDADDRS}, '$D400 $D600 $D620 $D680 $D6A0',
       "$file reports addresses from the nondefault start");
    is($real->{SIDPANNINGLAYOUT}, '1 (L/C/R)', "$file reports L/C/R layout");
    is($real->{SIDPANNINGMODE}, '0 (Direct)', "$file reports direct mode");
    is($old->{VERSION}, 4, "$file retains legacy SID");
    is($old->{V5FLAGS}, '', "$file leaves v5 fields empty for legacy SID");
}

for my $format (['SIDlist.txt', 'cp1252'], ['SIDlist_UTF8.txt', 'utf-8']) {
    my ($file, $encoding) = @$format;
    my $text = read_report($file, $encoding);
    like($text, qr/\Q$title\E/, "$file retains long title");
    like($text, qr/SONGLEN: 1:23 4:56/, "$file retains external lengths");
    like($text, qr/EMBEDDEDSONGLEN: 00:00\.000 99:59\.999/, "$file reports embedded lengths");
    like($text, qr/SIDCOUNT: 15/, "$file reports all configured SIDs");
    like($text, qr/SIDPANNINGLAYOUT: 2 \(Center First\)/, "$file reports layout");
    like($text, qr/SIDPANNINGMODE: 3 \(Spread\)/, "$file reports mode");
    like($text, qr/FMOPL: YES/, "$file reports FM OPL");
    like($text, qr/LOADRANGE: \$1000-\$1000/, "$file excludes attachment from load range");
    like($text, qr/Processed: 5 files/, "$file reports processed count");
}

chdir($old_dir) or die $!;
done_testing();
