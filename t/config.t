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

use Cwd;
use File::Temp qw (tempdir);
use JSON::PP;
use GrowBot::Model::DeviceManager;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

my $dir = tempdir (CLEANUP => 1);
my $files = 0;

# A device manager for the given configuration, and the warnings it gave.
sub manager {
  my ($config) = @_;
  $files++;
  my $file = "$dir/config$files.json";
  open my $fh, '>:raw', $file or die "Unable to write $file: $!";
  print $fh JSON::PP->new->utf8->canonical->encode ($config);
  close $fh;
  return load ($file);
}

# A device manager for a configuration file, and the warnings it gave.
sub load {
  my ($file) = @_;
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  my $manager = GrowBot::Model::DeviceManager->new ($file);
  return ($manager, @warnings);
}

# The configuration of a device, as loaded.
sub device {
  my ($manager, $device) = @_;
  return $manager->{config}{Devices}{$device};
}

# Each manager shares the defaults with the managers before it, so this test
# must come first, and the later tests give every device its own name.
subtest 'defaults' => sub {
  my ($manager, @warnings) = manager ({});
  is ($manager->name, 'GrowBot', 'the name');
  is ($manager->version, 0.3, 'the version');
  is ($manager->timeZone, 'UTC', 'the time zone');
  is ($manager->dataFolder, getcwd . '/data', 'the data folder');
  is_deeply ([$manager->devices], [], 'no devices');
  is_deeply (\@warnings, [], 'no warnings');
};

# The config of a running GrowBot.  This comes second, so that the devices
# loaded by later tests don't show up in its list.
subtest 'the GrowBot config' => sub {
  my ($manager, @warnings) = load ("$FindBin::Bin/data/config.json");
  is_deeply (\@warnings, [], 'no warnings');
  is ($manager->name, 'The GrowBot', 'the name');
  is ($manager->timeZone, 'UTC', 'the time zone');
  is_deeply ([sort $manager->devices], [qw (BME280 CPU EC_1 Temp_1 pH_1)],
    'every device');
  is_deeply ([map { device ($manager, $_)->{Name} } qw (pH_1 EC_1 Temp_1)],
    [('Reservoir') x 3], 'devices may share a name');
  is_deeply (device ($manager, 'pH_1')->{Options}, ['/dev/i2c-1', '0x63'],
    'the driver options');
  is_deeply (device ($manager, 'CPU')->{Options},
    ['cpu_thermal-virtual-0', 'temp1', 'temp1_input', 'temperature', '°C', 0, 100],
    'the lm-sensors options, read as UTF-8');

  my $ph = device ($manager, 'pH_1')->{Actions}{Measure}{Type}{ph};
  is_deeply ($ph, {
    Name => 'pH', Unit => '', Format => '%.2f',
    Minimum => 5, Maximum => 7,
    WarningMinimum => 5.8, WarningMaximum => 6,
    ErrorMinimum => 5.5, ErrorMaximum => 6.3
  }, 'the pH limits, with the defaults for the type');
  my $air = device ($manager, 'BME280')->{Actions}{Measure}{Type};
  is_deeply ([@{$air->{humidity}}{qw (WarningMinimum ErrorMaximum)}], [50, 80],
    'the humidity limits');
  is_deeply ([@{$air->{temperature}}{qw (Minimum Maximum ErrorMaximum)}],
    [0, 50, 30], 'the temperature limits');
  is_deeply ([@{$air->{pressure}}{qw (Minimum Maximum)}], [300, 1100],
    'a measurement without limits keeps the defaults');
  is_deeply (device ($manager, 'BME280')->{Dashboard}, [qw (humidity temperature)],
    'the dashboard');
};

subtest 'settings' => sub {
  my ($manager) = manager ({
    AppName => 'Greenhouse', Version => 1.5, TimeZone => 'America/Denver',
    DataFolder => "$dir/data", AdminEmail => 'admin@example.com'
  });
  is ($manager->name, 'Greenhouse', 'the name');
  is ($manager->version, 1.5, 'the version');
  is ($manager->timeZone, 'America/Denver', 'the time zone');
  is ($manager->dataFolder, "$dir/data", 'the data folder');
  is ($manager->{config}{AdminEmail}, 'admin@example.com', 'the admin email');
};

subtest 'devices' => sub {
  my ($manager, @warnings) = manager ({
    Devices => {
      'Tank RTD' => {
        Type => 'EZO_RTD', Name => 'Réservoir', Options => ['/dev/i2c-1', '0x66'],
        Limits => { temperature => {
          Minimum => { Value => 15 }, Maximum => { Value => 30 }
        } }
      },
      'Air RTD' => { Type => 'EZO_RTD', Options => ['/dev/i2c-1', '0x68'] },
      'Pi' => { Type => 'CPU', Dashboard => 'temperature' }
    }
  });
  is_deeply (\@warnings, [], 'no warnings');
  my $tank = device ($manager, 'Tank RTD');
  my $air = device ($manager, 'Air RTD');
  is ($tank->{Type}, 'EZO_RTD', 'the type');
  is ($tank->{Driver}, 'AtlasScientific', 'the defaults for the type');
  is ($tank->{Name}, 'Réservoir', 'the name, read as UTF-8');
  is ($air->{Name}, 'Air RTD', 'the name defaults to the key');
  is_deeply ($tank->{Options}, ['/dev/i2c-1', '0x66'], 'the options');
  is_deeply (
    [@{$tank->{Actions}{Measure}{Type}{temperature}}{qw (Minimum Maximum)}],
    [15, 30], 'the limits');
  is_deeply (
    [@{$air->{Actions}{Measure}{Type}{temperature}}{qw (Minimum Maximum)}],
    [0, 50], "another device of the same type keeps the defaults");
  is_deeply (device ($manager, 'Pi')->{Dashboard}, ['temperature'],
    'a dashboard that is not a list is ignored');

  my ($second) = manager ({
    Devices => { 'Spare RTD' => { Type => 'EZO_RTD' } }
  });
  is_deeply (
    [@{device ($second, 'Spare RTD')->{Actions}{Measure}{Type}{temperature}}
      {qw (Minimum Maximum)}],
    [0, 50], 'limits do not change the defaults for later devices');
};

subtest 'bad entries' => sub {
  my ($manager, @warnings) = manager ({
    Devices => {
      'Mystery' => { Type => 'XYZ' },
      'Untyped' => { Name => 'No type' },
      'Good RTD' => { Type => 'EZO_RTD' }
    }
  });
  ok (!defined device ($manager, 'Mystery'), 'an unsupported type is skipped');
  ok (!defined device ($manager, 'Untyped'), 'a missing type is skipped');
  ok (defined device ($manager, 'Good RTD'), 'the other devices are loaded');
  is (scalar (grep { /Unsupported device type XYZ/ } @warnings), 1,
    'a warning for the unsupported type');
  is (scalar (grep { /Unsupported device type\s*$/ } @warnings), 1,
    'a warning for the missing type');
};

subtest 'unreadable files' => sub {
  eval { GrowBot::Model::DeviceManager->new ("$dir/missing.json") };
  like ($@, qr/Unable to open configuration file/, 'a missing file');
  open my $fh, '>', "$dir/broken.json" or die $!;
  print $fh '{"Devices": {';
  close $fh;
  eval { GrowBot::Model::DeviceManager->new ("$dir/broken.json") };
  isnt ($@, '', 'a file that is not JSON');
  eval { GrowBot::Model::DeviceManager->new };
  like ($@, qr/^Usage:/, 'no file');
};

# A known bug, as TODO tests outside a subtest, where prove reports them as
# passing once it is fixed.
{
  my ($first) = manager ({
    AppName => 'First', Devices => { 'First RTD' => { Type => 'EZO_RTD' } }
  });
  my ($second) = manager ({});
  local $TODO = 'each manager still shares the default config (1.1)';
  is ($second->name, 'GrowBot', 'a later manager has the default name');
  ok (!grep ({ $_ eq 'First RTD' } $second->devices),
    "and not the earlier manager's devices");
}

done_testing;
