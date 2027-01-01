use strict;
use warnings;
use utf8;
use v5.14;

use Test::More;

BEGIN {
  eval { require Mojo::JSON; 1 }
    or plan skip_all => 'Mojolicious is not installed';
}

use File::Temp qw (tempdir);
use Device::lm_sensors;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

# A fake sensors program, found first in the PATH.  It prints the version or
# the output given in the environment, exits with the status given there, and
# logs its arguments, one call per line, separated by tabs.
my $bin = tempdir (CLEANUP => 1);
my $log = "$bin/arguments.log";
open my $fh, '>', "$bin/sensors" or die "Unable to write the fake sensors: $!";
print $fh <<"SCRIPT";
#!$^X
open my \$log, '>>', '$log' or die \$!;
print \$log join ("\\t", \@ARGV), "\\n";
close \$log;
if ("\@ARGV" eq '-v') {
  print "sensors version \$ENV{FAKE_SENSORS_VERSION} " .
    "with libsensors version 3.6.0\\n"
    if (length \$ENV{FAKE_SENSORS_VERSION});
  exit 0;
}
print \$ENV{FAKE_SENSORS_OUTPUT} // '';
exit (\$ENV{FAKE_SENSORS_STATUS} // 0);
SCRIPT
close $fh;
chmod 0755, "$bin/sensors";

local $ENV{PATH} = "$bin:$ENV{PATH}";
local $ENV{FAKE_SENSORS_VERSION} = '3.6.0';
local $ENV{FAKE_SENSORS_STATUS} = 0;

# The output of "sensors cpu_thermal-virtual-0 -A -j" on a Raspberry Pi.
my $OUTPUT = '{"cpu_thermal-virtual-0":{"temp1":{"temp1_input":48.686}}}';

my @CPU = ('cpu_thermal-virtual-0', 'temp1', 'temp1_input', 'temperature',
  '°C', 0, 85);

# The arguments of each call to the fake sensors since the log was cleared.
sub calls {
  open my $fh, '<', $log or return ();
  return map { chomp; [split /\t/] } <$fh>;
}

sub clear_calls {
  unlink $log;
}

subtest 'opening a device' => sub {
  my $driver = Device::lm_sensors->new (@CPU);
  isa_ok ($driver, 'Device::lm_sensors');
  is ($driver->{bin}, "$bin/sensors",
    'the sensors program in the PATH is used');
  {
    local $ENV{FAKE_SENSORS_VERSION} = '3.10.0';
    ok (eval { Device::lm_sensors->new (@CPU) },
      'versions are compared by number, not as text');
  }
  {
    local $ENV{FAKE_SENSORS_VERSION} = '3.5.0';
    eval { Device::lm_sensors->new (@CPU) };
    like ($@, qr/version 3\.5\.0 is too old, 3\.6\.0 is required/,
      'an old version');
  }
  {
    local $ENV{FAKE_SENSORS_VERSION} = '';
    eval { Device::lm_sensors->new (@CPU) };
    like ($@, qr/Unable to find the version/, 'no version');
  }
  eval { Device::lm_sensors->new (@CPU[0 .. 5]) };
  like ($@, qr/^Usage:/, 'too few arguments');
  SKIP: {
    skip 'lm-sensors is installed in /usr/bin', 1 if (-x '/usr/bin/sensors');
    local $ENV{PATH} = tempdir (CLEANUP => 1);
    eval { Device::lm_sensors->new (@CPU) };
    like ($@, qr/Unable to find lm-sensors/, 'no sensors program');
  }
};

subtest 'measuring' => sub {
  my $driver = Device::lm_sensors->new (@CPU);
  local $ENV{FAKE_SENSORS_OUTPUT} = $OUTPUT;
  clear_calls;
  is_deeply ($driver->measure, {
    temperature => {
      value => 48.686, unit => '°C', minimum => 0, maximum => 85
    }
  }, 'a reading');
  is_deeply ([calls], [['cpu_thermal-virtual-0', '-A', '-j']],
    'the chip is read as JSON, without adapter names');

  # Arguments are passed without a shell.
  my $chip = q{chip "with" spaces; $HOME};
  local $ENV{FAKE_SENSORS_OUTPUT} =
    qq({"chip \\"with\\" spaces; \$HOME":{"temp1":{"temp1_input":40}}});
  $driver = Device::lm_sensors->new ($chip, @CPU[1 .. 6]);
  clear_calls;
  is ($driver->measure->{temperature}{value}, 40, 'a chip name with spaces');
  is_deeply ([calls], [[$chip, '-A', '-j']], 'is passed unchanged');
};

subtest 'errors' => sub {
  my @cases = (
    ['a missing chip', '{}', qr/Chip not found cpu_thermal-virtual-0/],
    ['a missing device', '{"cpu_thermal-virtual-0":{}}',
      qr/Device not found temp1/],
    ['a missing value', '{"cpu_thermal-virtual-0":{"temp1":{}}}',
      qr/Value not found temp1_input/],
    ['output that is not JSON', 'No sensors found!',
      qr/Unable to read the output of lm-sensors/],
    ['JSON that is not an object', '[1, 2]',
      qr/Unable to read the output of lm-sensors/]
  );
  my $driver = Device::lm_sensors->new (@CPU);
  foreach my $case (@cases) {
    my ($name, $output, $error) = @$case;
    local $ENV{FAKE_SENSORS_OUTPUT} = $output;
    eval { $driver->measure };
    like ($@, $error, $name);
  }
  local $ENV{FAKE_SENSORS_OUTPUT} = $OUTPUT;
  local $ENV{FAKE_SENSORS_STATUS} = 1;
  eval { $driver->measure };
  like ($@, qr/lm-sensors cpu_thermal-virtual-0 -A -j exited with status 1/,
    'sensors fails');
};

done_testing;
