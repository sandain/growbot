use strict;
use warnings;
use utf8;
use v5.14;

use FindBin;
use lib "$FindBin::Bin/lib";

use Test::More;

BEGIN {
  foreach my $module (qw (DateTime DateTime::Format::ISO8601)) {
    eval "require $module; 1" or plan skip_all => "$module is not installed";
  }
}

use DateTime;
use File::Temp qw (tempdir);
use ScatterPlot;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

my $data = tempdir (CLEANUP => 1);
my $start = DateTime->new (
  year => 2026, month => 11, day => 1, time_zone => 'UTC'
);
my $end = DateTime->new (
  year => 2026, month => 12, day => 2, time_zone => 'UTC'
);

# A day file as growbot writes it, with readings given as [hour, value, unit].
sub day {
  my ($device, $type, $date, @readings) = @_;
  mkdir "$data/$device";
  open my $fh, '>:encoding(UTF-8)', "$data/$device/$type-$date.txt" or die $!;
  foreach my $r (@readings) {
    my ($hour, $value, $unit) = @$r;
    printf $fh "%sT%02d:00:00Z\t%s\t%s\n", $date, $hour, $value, $unit;
  }
  close $fh;
}

# A plot of a device's readings, its values in time order, and its warnings.
sub plot {
  my ($device, $type, %options) = @_;
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  my $plot = ScatterPlot->new (
    folder => $data, device => $device, type => $type,
    xlim => [$start, $end], ylim => [0, 250], %options
  );
  my @values = map { $_->{measure} }
    sort { $a->{datetime} <=> $b->{datetime} } @{$plot->{data} // []};
  return ($plot, \@values, \@warnings);
}

# The values rounded, to compare floating-point results.
sub rounded { return [map { 0 + sprintf ('%.6f', $_) } @{$_[0]}] }

# A month of readings in °C, at 0 and 100 °C.
my $day = $start->clone;
while ($day < $end) {
  day ('Tank', 'temperature', $day->ymd, [6, 0, '°C'], [18, 100, '°C']);
  $day->add (days => 1);
}

subtest 'a month in another unit' => sub {
  my ($plot, $values, $warnings) = plot ('Tank', 'temperature', unit => '°F');
  is (scalar @$values, 62, 'every reading');
  is_deeply (rounded ($values), [(32, 212) x 31], 'converted to °F');
  is_deeply ($warnings, [], 'no warnings');
  my $circles = () = $plot->paint =~ /<circle /g;
  is ($circles, 62, 'a point for each reading');
};

subtest 'in the unit of the data' => sub {
  my (undef, $values) = plot ('Tank', 'temperature', unit => '°C');
  is_deeply ($values, [(0, 100) x 31], 'unchanged');
};

subtest 'mixed units' => sub {
  day ('Air', 'temperature', '2026-11-10',
    [1, 20, '°C'], [2, 68, '°F'], [3, '21.5', '°C'], [4, 293.15, 'K']);
  my (undef, $values, $warnings) = plot ('Air', 'temperature', unit => '°F');
  is_deeply (rounded ($values), [68, 68, 70.7, 68], 'one series in °F');
  is_deeply ($warnings, [], 'no warnings');
};

subtest 'readings that cannot be shown' => sub {
  day ('Bench', 'temperature', '2026-11-10',
    [1, 20, '°C'], [2, 55, '%'], [3, 'abc', '°C'], [4, 56, '%'], [5, 25, '°C']);
  my (undef, $values, $warnings) = plot ('Bench', 'temperature', unit => '°F');
  is_deeply (rounded ($values), [68, 77], 'are skipped');
  is_deeply ($warnings,
    ["Skipped 3 temperature readings of Bench that can't be shown in °F.\n"],
    'with one warning');
};

subtest 'no unit' => sub {
  day ('pH', 'ph', '2026-11-10', [1, '6.02', 'pH'], [2, '5.9', 'pH']);
  my (undef, $values, $warnings) = plot ('pH', 'ph', unit => '');
  is_deeply ($values, ['6.02', '5.9'], 'plotted as they are');
  is_deeply ($warnings, [], 'no warnings');
  (undef, $values) = plot ('pH', 'ph');
  is_deeply ($values, ['6.02', '5.9'], 'or with no unit given');
};

done_testing;
