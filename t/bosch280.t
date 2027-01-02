use strict;
use warnings;
use utf8;
use v5.14;

use FindBin;
use lib "$FindBin::Bin/lib";

use Test::More;
use Time::HiRes qw (clock_gettime CLOCK_MONOTONIC);
use Device::I2C;
use FakeBosch280;
use Device::Bosch280 qw (
  BOSCH280_SENSOR_BMP280
  BOSCH280_SENSOR_BME280
  BOSCH280_OVERSAMPLING_OFF
  BOSCH280_OVERSAMPLING_X1
  BOSCH280_OVERSAMPLING_X16
  BOSCH280_MODE_SLEEP
  BOSCH280_MODE_FORCED
  BOSCH280_MODE_NORMAL
  BOSCH280_STANDBY_X0
  BOSCH280_FILTER_X16
);

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

# The driver needs the bus path to be a character device.  The stand-in bus
# ignores the path.
my $BUS = '/dev/null';

# A driver for a fake sensor at 0x77.
sub sensor {
  my (%options) = @_;
  Device::I2C->clear;
  my $fake = Device::I2C->add (0x77, FakeBosch280->new (
    calibration => {
      %{FakeBosch280::DATASHEET_CALIBRATION()},
      %{FakeBosch280::HUMIDITY_CALIBRATION()}
    },
    adc => { %{FakeBosch280::DATASHEET_ADC()}, humidity => 30000 },
    %options
  ));
  my $driver = Device::Bosch280->new ($BUS, 0x77);
  return ($driver, $fake);
}

sub close_to {
  my ($got, $expected, $tolerance, $name) = @_;
  my $ok = defined $got && abs ($got - $expected) <= $tolerance;
  ok ($ok, $name) or diag ("got " . ($got // 'undef') . ", expected $expected");
}

subtest 'opening a device' => sub {
  my ($driver) = sensor (id => 0x60);
  is ($driver->{model}, BOSCH280_SENSOR_BME280, 'a BME280');
  is ($driver->id, 0x60, 'the chip id');
  foreach my $id (0x56, 0x57, 0x58) {
    is (eval { (sensor (id => $id))[0]{model} }, BOSCH280_SENSOR_BMP280,
      sprintf 'a BMP280 (0x%X)', $id);
  }
  Device::I2C->clear;
  Device::I2C->add (0x77, FakeBosch280->new);
  isa_ok (Device::Bosch280->new ($BUS, '0x77'), 'Device::Bosch280',
    'the address as a hexadecimal string');

  eval { sensor (id => 0x55) };
  like ($@, qr/Unrecognized device ID 0x55 at address 0x77/,
    'an unknown chip id');
  Device::I2C->clear;
  eval { Device::Bosch280->new ($BUS, 0x76) };
  like ($@, qr/Unable to access device at 0x76/, 'no device at the address');
  eval { Device::Bosch280->new ($BUS, 0x78) };
  like ($@, qr/Invalid I2C address: 0x78/, 'an address out of range');
  eval { Device::Bosch280->new ($BUS, 'abc') };
  like ($@, qr/Invalid I2C address: abc/, 'an address that is not a number');
  eval { Device::Bosch280->new ("$FindBin::Bin/no-such-bus", 0x77) };
  like ($@, qr/Invalid I2C device path/, 'a bus that does not exist');
  eval { Device::Bosch280->new ($BUS) };
  like ($@, qr/^Usage:/, 'no address');
};

subtest 'starting up' => sub {
  my ($driver, $fake) = sensor;
  is_deeply ([$fake->written (FakeBosch280::REG_RESET)], [0xB6],
    'the device is reset once');
  is ($fake->register (FakeBosch280::REG_CONFIG), 0x00,
    'the config is standby 0.5 ms, filter off and SPI off');
  is ($fake->register (FakeBosch280::REG_CTRL_HUM), 0x01,
    'humidity oversampling is x1');
  is ($fake->register (FakeBosch280::REG_CTRL_MEAS), 0x24,
    'temperature and pressure oversampling are x1, in sleep mode');

  Device::I2C->clear;
  $fake = Device::I2C->add (0x77, FakeBosch280->new);
  # im_update stays set: the device never finishes copying its calibration.
  $fake->status (0x01);
  eval { Device::Bosch280->new ($BUS, 0x77) };
  like ($@, qr/did not finish starting up/, 'a device that does not start up');
};

subtest 'calibration' => sub {
  my ($driver) = sensor;
  my %expected = (
    %{FakeBosch280::DATASHEET_CALIBRATION()},
    %{FakeBosch280::HUMIDITY_CALIBRATION()}
  );
  my %got = map { $_ => $driver->{calibration}{$_} } keys %expected;
  is_deeply (\%got, \%expected, 'every value is read');

  my %negative = (H2 => -362, H4 => -313, H5 => -50, H6 => -30);
  ($driver) = sensor (
    calibration => {
      %{FakeBosch280::DATASHEET_CALIBRATION()},
      %{FakeBosch280::HUMIDITY_CALIBRATION()},
      %negative
    }
  );
  %got = map { $_ => $driver->{calibration}{$_} } keys %negative;
  is_deeply (\%got, \%negative, 'negative humidity values');

  ($driver) = sensor (id => 0x58);
  ok (!exists $driver->{calibration}{H1}, 'a BMP280 has no humidity values');
};

subtest 'measuring' => sub {
  my ($driver, $fake) = sensor (id => 0x58);
  my $measure = $driver->measure;
  close_to ($measure->{temperature}{value}, 25.08, 0.005,
    'the datasheet temperature');
  close_to ($measure->{pressure}{value}, 1006.5327, 0.001,
    'the datasheet pressure');
  is ($measure->{temperature}{unit}, '°C', 'the temperature unit');
  is ($measure->{pressure}{unit}, 'hPa', 'the pressure unit');
  is_deeply ([@{$measure->{temperature}}{qw (minimum maximum)}], [-40, 85],
    'the temperature range');
  is_deeply ([@{$measure->{pressure}}{qw (minimum maximum)}], [300, 1100],
    'the pressure range');
  ok (!exists $measure->{humidity}, 'a BMP280 reports no humidity');

  ($driver, $fake) = sensor (id => 0x60);
  $fake->clear_writes;
  $measure = $driver->measure;
  # From the datasheet's integer formula for the same values.
  close_to ($measure->{humidity}{value}, 54.997, 0.01, 'the humidity');
  is ($measure->{humidity}{unit}, '%', 'the humidity unit');
  is (($fake->written (FakeBosch280::REG_CTRL_MEAS))[-1], 0x25,
    'a forced measurement');

  $fake->clear_writes;
  $driver->measure (BOSCH280_MODE_NORMAL);
  is (($fake->written (FakeBosch280::REG_CTRL_MEAS))[-1], 0x27,
    'normal mode is started');
  $fake->clear_writes;
  $driver->measure (BOSCH280_MODE_NORMAL);
  is_deeply ([$fake->writes], [], 'and left running');

  ($driver, $fake) = sensor;
  # The measuring bit stays set.
  $fake->status (0x08);
  eval { $driver->measure };
  like ($@, qr/Measurement timed out/, 'a measurement that does not finish');
};

subtest 'a wait that is cut short' => sub {
  my ($driver) = sensor;
  # The usleep of the stand-in bus returns at once, like one that is cut short.
  my $start = clock_gettime (CLOCK_MONOTONIC);
  $driver->measure;
  cmp_ok (clock_gettime (CLOCK_MONOTONIC) - $start, '>=', 0.008,
    'a measurement still gets its 8 ms');
};

subtest 'skipped measurements' => sub {
  my ($driver) = sensor;
  $driver->controls ({ pressure => BOSCH280_OVERSAMPLING_OFF });
  my $measure = $driver->measure;
  ok (defined $measure->{temperature}{value}, 'the temperature is measured');
  ok (!defined $measure->{pressure}{value}, 'pressure is skipped');
  ok (defined $measure->{humidity}{value}, 'humidity is measured');
  $driver->controls ({ temperature => BOSCH280_OVERSAMPLING_OFF });
  $measure = $driver->measure;
  my @types = qw (temperature pressure humidity);
  ok (!grep ({ defined $measure->{$_}{value} } @types),
    'nothing can be compensated without the temperature');
};

subtest 'controls and config' => sub {
  my ($driver, $fake) = sensor;
  my $ctrl = { temperature => BOSCH280_OVERSAMPLING_X16 };
  my $set = $driver->controls ($ctrl);
  is_deeply ($ctrl, { temperature => BOSCH280_OVERSAMPLING_X16 },
    "the caller's hash is not changed");
  is_deeply ($set, {
    temperature => BOSCH280_OVERSAMPLING_X16,
    pressure => BOSCH280_OVERSAMPLING_X1,
    humidity => BOSCH280_OVERSAMPLING_X1,
    mode => BOSCH280_MODE_SLEEP
  }, 'the other controls are kept');
  is ($fake->register (FakeBosch280::REG_CTRL_MEAS), 0xA4, 'and written');

  $driver->config ({ filter => BOSCH280_FILTER_X16 });
  is ($fake->register (FakeBosch280::REG_CONFIG), 0x10,
    'the config is written');

  # The device also accepts other codes for forced mode, x16 and filter 16.
  $fake->register (FakeBosch280::REG_CTRL_MEAS, 0xFE);
  $fake->register (FakeBosch280::REG_CTRL_HUM, 0x07);
  $fake->register (FakeBosch280::REG_CONFIG, 0x1C);
  is_deeply ($driver->controls, {
    temperature => BOSCH280_OVERSAMPLING_X16,
    pressure => BOSCH280_OVERSAMPLING_X16,
    humidity => BOSCH280_OVERSAMPLING_X16,
    mode => BOSCH280_MODE_FORCED
  }, 'other control codes are read as the usual ones');
  is_deeply ($driver->config, {
    standby => BOSCH280_STANDBY_X0,
    filter => BOSCH280_FILTER_X16,
    spi_enable => 0
  }, 'another filter code is read as the usual one');

  my @invalid = (
    [controls => { temperature => 6 }, qr/Invalid temperature control 6/],
    [controls => { pressure => -1 }, qr/Invalid pressure control -1/],
    [controls => { humidity => 6 }, qr/Invalid humidity control 6/],
    [controls => { mode => 2 }, qr/Invalid mode 2/],
    [config => { standby => 8 }, qr/Invalid standby config 8/],
    [config => { filter => 5 }, qr/Invalid filter config 5/],
    [config => { spi_enable => 2 }, qr/Invalid spi_enable config 2/]
  );
  foreach my $case (@invalid) {
    my ($method, $value, $error) = @$case;
    eval { $driver->$method ($value) };
    like ($@, $error, "$method rejects " . join ', ', %$value);
  }
};

subtest 'closing' => sub {
  my ($driver, $fake) = sensor;
  $driver->controls ({ mode => BOSCH280_MODE_NORMAL });
  $driver->close;
  is ($fake->register (FakeBosch280::REG_CTRL_MEAS) & 0x03, BOSCH280_MODE_SLEEP,
    'the device is put to sleep');
};

done_testing;
