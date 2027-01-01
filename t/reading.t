use strict;
use warnings;
use utf8;
use v5.14;

use FindBin;
use lib "$FindBin::Bin/lib";

use Test::More;

BEGIN {
  foreach my $module (qw (Mojo::IOLoop DateTime)) {
    eval "require $module; 1" or plan skip_all => "$module is not installed";
  }
}

use File::Temp qw (tempdir);
use JSON::PP;
use GrowBot::Config;
use GrowBot::Model::DeviceManager;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

my $dir = tempdir (CLEANUP => 1);
my $data = "$dir/data";

# A measurement file as growbot writes it.
sub reading {
  my ($device, $type, $line) = @_;
  mkdir $data;
  mkdir "$data/$device";
  open my $fh, '>:encoding(UTF-8)', "$data/$device/$type.txt" or die $!;
  print $fh "$line\n";
  close $fh;
}

open my $fh, '>:raw', "$dir/config.json" or die $!;
print $fh JSON::PP->new->utf8->encode ({
  DataFolder => $data,
  Devices => {
    'Tank' => {
      Type => 'EZO_RTD', Measurements => { temperature => { Unit => '°F' } }
    },
    'Bench' => { Type => 'EZO_RTD' },
    'EC' => { Type => 'EZO_EC' },
    'pH' => { Type => 'EZO_PH' },
    'Air' => { Type => 'BME280' },
    'Weather' => { Type => 'BME280' }
  }
});
close $fh;
my $manager = GrowBot::Model::DeviceManager->new (
  GrowBot::Config->new ("$dir/config.json")
);
my $t = '2026-12-11T12:00:00Z';

subtest 'converted to the display unit' => sub {
  reading ('Tank', 'temperature', "$t\t21.5\t°C");
  my $r = $manager->currentReading ('Tank', 'temperature');
  is ($r->{time}, $t, 'the time');
  is (sprintf ('%.2f', $r->{value}), '70.70', '21.5 °C is 70.7 °F');
  is ($r->{unit}, '°F', 'in the display unit');
  reading ('EC', 'conductivity', "$t\t1.5\tmS/cm");
  is ($manager->currentReading ('EC', 'conductivity')->{value}, 1500,
    'a prefixed unit');
};

subtest 'already in the display unit' => sub {
  reading ('Bench', 'temperature', "$t\t21.50\t°C");
  is_deeply ($manager->currentReading ('Bench', 'temperature'),
    { time => $t, value => '21.50', unit => '°C' }, 'unchanged');
  reading ('EC', 'salinity', "$t\t35.1\tPSU");
  is ($manager->currentReading ('EC', 'salinity')->{value}, '35.1',
    'a unit that cannot be converted');
};

subtest 'no unit' => sub {
  reading ('pH', 'ph', "$t\t6.02\tpH");
  is_deeply ($manager->currentReading ('pH', 'ph'),
    { time => $t, value => '6.02', unit => '' }, 'pH is shown as read');
};

subtest 'skipped and missing readings' => sub {
  reading ('Tank', 'temperature', "$t\t\t°C");
  is_deeply ($manager->currentReading ('Tank', 'temperature'),
    { time => $t, value => undef, unit => '°F' }, 'a skipped reading');
  ok (!defined $manager->currentReading ('EC', 'specific_gravity'),
    'no reading yet');
  reading ('EC', 'total_dissolved_solids', '');
  ok (!defined $manager->currentReading ('EC', 'total_dissolved_solids'),
    'an empty file');
};

subtest 'errors' => sub {
  reading ('Air', 'humidity', "$t\t55\tlx");
  eval { $manager->currentReading ('Air', 'humidity') };
  is ($@, "Unable to convert Air humidity from 'lx' to '%'\n",
    'a unit that cannot be converted to the display unit');
  reading ('Tank', 'temperature', "$t\tabc\t°C");
  eval { $manager->currentReading ('Tank', 'temperature') };
  like ($@, qr/^Reading of Tank temperature is not a number: abc$/,
    'a value that is not a number');
  eval { $manager->currentReading ('Tank', 'pressure') };
  like ($@, qr/^Unknown measurement pressure of device Tank$/,
    'an unknown measurement');
  eval { $manager->currentReading ('Nosuch', 'temperature') };
  like ($@, qr/^Unknown measurement/, 'an unknown device');
  ok (!grep ({ $_ eq 'Nosuch' } $manager->devices), 'which is not added');
};

subtest 'reported types' => sub {
  is_deeply ([$manager->reportedTypes ('Weather')], [],
    'none before a reading');
  reading ('Weather', 'temperature', "2026-12-11T12:00:00Z\t15.0\t°C");
  reading ('Weather', 'pressure', "2026-12-11T05:00:00-07:00\t1010.0\thPa");
  is_deeply ([$manager->reportedTypes ('Weather')], ['pressure', 'temperature'],
    'the types in the latest measurement, at the same time in another zone');
  reading ('Weather', 'temperature', "2026-12-11T12:00:30Z\t15.1\t°C");
  is_deeply ([$manager->reportedTypes ('Weather')], ['temperature'],
    'not a type with an older reading');
  reading ('Weather', 'humidity', "not a time\t50\t%");
  is_deeply ([$manager->reportedTypes ('Weather')], ['temperature'],
    'not a reading with a time that cannot be read');
  is_deeply ([$manager->reportedTypes ('Nosuch')], [], 'an unknown device');
};

done_testing;
