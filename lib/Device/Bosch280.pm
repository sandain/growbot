=encoding utf8

=head1 NAME

Device::Bosch280 - Driver for Bosch BMP280 and BME280 environmental sensors.

=head1 SYNOPSIS

  use strict;
  use warnings;
  use utf8;
  use v5.10.1;

  use Device::Bosch280 qw (
    BOSCH280_SENSOR_BME280
    BOSCH280_OVERSAMPLING_OFF
    BOSCH280_OVERSAMPLING_X1
    BOSCH280_OVERSAMPLING_X2
    BOSCH280_OVERSAMPLING_X4
    BOSCH280_OVERSAMPLING_X8
    BOSCH280_OVERSAMPLING_X16
    BOSCH280_MODE_SLEEP
    BOSCH280_MODE_FORCED
    BOSCH280_MODE_NORMAL
    BOSCH280_STANDBY_X0
    BOSCH280_STANDBY_X1
    BOSCH280_STANDBY_X2
    BOSCH280_STANDBY_X3
    BOSCH280_STANDBY_X4
    BOSCH280_STANDBY_X5
    BOSCH280_STANDBY_X6
    BOSCH280_STANDBY_X7
    BOSCH280_FILTER_OFF
    BOSCH280_FILTER_X2
    BOSCH280_FILTER_X4
    BOSCH280_FILTER_X8
    BOSCH280_FILTER_X16
  );

  # The I2C device file.
  my $device = '/dev/i2c-1';

  # The address of the BME280 or BMP280 (0x76 or 0x77).
  my $address = 0x77;

  # Load this driver.
  my $bme280 = Device::Bosch280->new ($device, $address);

  # Verify the model of the device.
  die "Unexpected model" unless ($bme280->{model} == BOSCH280_SENSOR_BME280);

  # Modify the controls to use X2 sampling.
  my $ctrl;
  $ctrl->{temperature} = BOSCH280_OVERSAMPLING_X2;
  $ctrl->{pressure} = BOSCH280_OVERSAMPLING_X2;
  $ctrl->{humidity} = BOSCH280_OVERSAMPLING_X2;
  $bme280->controls ($ctrl);

  # Get a measurement from the device.
  my $measure = $bme280->measure;
  printf "Temperature:\t%.2f %s\n",
    $measure->{temperature}{value}, $measure->{temperature}{unit};
  printf "Pressure:\t%.2f %s\n",
    $measure->{pressure}{value}, $measure->{pressure}{unit};
  printf "Humidity:\t%.2f %s\n",
    $measure->{humidity}{value}, $measure->{humidity}{unit};

  # Modify the configuration to use standby X0 (500 µs) and filter to off.
  my $cfg;
  $cfg->{standby} = BOSCH280_STANDBY_X0;
  $cfg->{filter} = BOSCH280_FILTER_OFF;
  $bme280->config ($cfg);

  # Modify the controls to use X4 sampling.
  $ctrl->{temperature} = BOSCH280_OVERSAMPLING_X4;
  $ctrl->{pressure} = BOSCH280_OVERSAMPLING_X4;
  $ctrl->{humidity} = BOSCH280_OVERSAMPLING_X4;
  $bme280->controls ($ctrl);

  # Get ten measurements using normal mode.
  for (my $i = 0; $i < 10; $i ++) {
    # Get a measurement from the device.
    $measure = $bme280->measure (BOSCH280_MODE_NORMAL);
    printf "%2d: temperature:\t%.2f %s\n",
      $i, $measure->{temperature}{value}, $measure->{temperature}{unit};
    printf "%2d: pressure:   \t%.2f %s\n",
      $i, $measure->{pressure}{value}, $measure->{pressure}{unit};
    printf "%2d: humidity:   \t%.2f %s\n",
      $i, $measure->{humidity}{value}, $measure->{humidity}{unit};
  }

  # Modify the controls to use sleep mode.
  $ctrl->{mode} = BOSCH280_MODE_SLEEP;
  $bme280->controls ($ctrl);

  # Close the device.
  $bme280->close;

=head1 DESCRIPTION

Device::Bosch280 is a driver for Bosch BMP280 and BME280 environmental sensors.

This driver is based on documentation found at:

=over 12

=item * BMP280 (temperature and pressure):
L<https://www.bosch-sensortec.com/media/boschsensortec/downloads/datasheets/bst-bmp280-ds001.pdf>

=item * BME280 (temperature, pressure, and humidity):
L<https://www.bosch-sensortec.com/media/boschsensortec/downloads/datasheets/bst-bme280-ds002.pdf>

=item * Reference C code provided by Bosch Sensortec:
L<https://github.com/BoschSensortec/BME280_driver>

=back

According to the documentation provided by Bosch Sensortec, the following modes
of opperation are recommended:

=over 12

=item * Weather Monitoring

Low data rate needed. Noise in measurements are not a major concern. Monitor
pressure, temperature, and humidity.

  Sensor mode: forced, 1 sample / minute
  Oversampling: pressure X1, temperature X1, humidity X1
  IIR filter: off

=item * Humidity Sensing

Low data rate needed. Noise in measurements are not a major concern. Monitor
temperature and humidity.

  Sensor mode: forced, 1 sample / second
  Oversampling: pressure off, temperature X1, humidity X1
  IIR filter: off

=item * Indoor Navigation

High data rate needed. Noise in pressure (altitude) a major concern. Monitor
pressure, temperature, and humidity.

  Sensor mode: normal, standby X0 (0.5 ms)
  Oversampling: pressure X16, temperature X2, humidity X1
  IIR filter: X16

=item * Gaming

High data rate needed. Noise in pressure (altitude) a major concern. Monitor
pressure and temperature.

  Sensor mode: normal, standby X0 (0.5 ms)
  Oversampling: pressure X4, temperature X2, humidity off
  IIR filter: X16

=back

=head2 Methods

=over 12

=item C<new>

Returns a new Device::Bosch280 object.

=item C<close>

Closes input/output to the device.

=item C<measure>

Get a temperature, pressure, and humidity measure from the device.

=item C<id>

Returns the identifier of the device.

=item C<reset>

Perform a soft reset on the device.

=item C<status>

Get the status of the device.

=item C<controls>

Get or set the controls of the device.

=item C<config>

Get or set the configuration of the device.

=back

=head1 DEPENDENCIES

Device::Bosch280 requires Perl version 5.10.1 or later.

=head1 FEEDBACK

=head2 Reporting Bugs

Report bugs to the GitHub issue tracker at:

L<https://github.com/sandain/growbot/issues>

=head1 AUTHOR

Jason M. Wood L<sandain@hotmail.com|mailto:sandain@hotmail.com>

=head1 COPYRIGHT AND LICENSE

  Copyright (c) 2020-2026 Jason M. Wood

  All rights reserved.

  Redistribution and use in source and binary forms, with or without
  modification, are permitted provided that the following conditions are met:

  1. Redistributions of source code must retain the above copyright notice,
     this list of conditions and the following disclaimer.
  2. Redistributions in binary form must reproduce the above copyright
     notice, this list of conditions and the following disclaimer in the
     documentation and/or other materials provided with the distribution.

  THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
  AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
  IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
  ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE
  LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
  CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
  SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
  INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
  CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
  ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
  POSSIBILITY OF SUCH DAMAGE.

=cut

package Device::Bosch280;

use strict;
use warnings;
use utf8;
use v5.10.1;

use Device::I2C;
use IO::File;
use Exporter qw (import);
use Time::HiRes qw (clock_gettime usleep CLOCK_MONOTONIC);

## Public constants.

# Supported sensors.
use constant BOSCH280_SENSOR_BMP280 => 0x01;
use constant BOSCH280_SENSOR_BME280 => 0x02;

# Power modes.
use constant BOSCH280_MODE_SLEEP  => 0x00;
use constant BOSCH280_MODE_FORCED => 0x01;
use constant BOSCH280_MODE_NORMAL => 0x03;

# Oversampling mode.
use constant BOSCH280_OVERSAMPLING_OFF => 0x00;
use constant BOSCH280_OVERSAMPLING_X1  => 0x01;
use constant BOSCH280_OVERSAMPLING_X2  => 0x02;
use constant BOSCH280_OVERSAMPLING_X4  => 0x03;
use constant BOSCH280_OVERSAMPLING_X8  => 0x04;
use constant BOSCH280_OVERSAMPLING_X16 => 0x05;

# Standby duration.
use constant BOSCH280_STANDBY_X0 => 0x00;  # BMP280   0.5 ms    BME280  0.5 ms
use constant BOSCH280_STANDBY_X1 => 0x01;  # BMP280  62.5 ms    BME280 62.5 ms
use constant BOSCH280_STANDBY_X2 => 0x02;  # BMP280   125 ms    BME280  125 ms
use constant BOSCH280_STANDBY_X3 => 0x03;  # BMP280   250 ms    BME280  250 ms
use constant BOSCH280_STANDBY_X4 => 0x04;  # BMP280   500 ms    BME280  500 ms
use constant BOSCH280_STANDBY_X5 => 0x05;  # BMP280  1000 ms    BME280 1000 ms
use constant BOSCH280_STANDBY_X6 => 0x06;  # BMP280  2000 ms    BME280   10 ms
use constant BOSCH280_STANDBY_X7 => 0x07;  # BMP280  4000 ms    BME280   20 ms

# IIR filter settings.
use constant BOSCH280_FILTER_OFF => 0x00;
use constant BOSCH280_FILTER_X2  => 0x01;
use constant BOSCH280_FILTER_X4  => 0x02;
use constant BOSCH280_FILTER_X8  => 0x03;
use constant BOSCH280_FILTER_X16 => 0x04;

# Minimum and maximum values.
use constant BOSCH280_TEMPERATURE_MIN => -40;      # Minimum temperature (C)
use constant BOSCH280_TEMPERATURE_MAX =>  85;      # Maximum temperature (C)
use constant BOSCH280_PRESSURE_MIN    =>  30000;   # Minimum pressure (Pa)
use constant BOSCH280_PRESSURE_MAX    =>  110000;  # Maximum pressure (Pa)
use constant BOSCH280_HUMIDITY_MIN    =>  0;       # Minimum humidity (%)
use constant BOSCH280_HUMIDITY_MAX    =>  100;     # Maximum humidity (%)

## Private constants.

# Supported sensor identifiers.
use constant BOSCH280_ID_BMP280_0 => 0x56;
use constant BOSCH280_ID_BMP280_1 => 0x57;
use constant BOSCH280_ID_BMP280_2 => 0x58;
use constant BOSCH280_ID_BME280   => 0x60;

# BME280 SPI enable.
use constant BOSCH280_SPI_ENABLE_FALSE => 0x00;
use constant BOSCH280_SPI_ENABLE_TRUE  => 0x01;

# BME280 startup duration (μs).
use constant BOSCH280_STARTUP_DURATION => 2000;

# BME280 startup status checks before giving up.
use constant BOSCH280_STARTUP_RETRIES => 5;

# Register addresses.
use constant BOSCH280_REG_CHIP_ID       => 0xD0;
use constant BOSCH280_REG_RESET         => 0xE0;
use constant BOSCH280_REG_CTRL_HUM      => 0xF2;
use constant BOSCH280_REG_STATUS        => 0xF3;
use constant BOSCH280_REG_CTRL_MEAS     => 0xF4;
use constant BOSCH280_REG_CONFIG        => 0xF5;
use constant BOSCH280_REG_DATA          => 0xF7;
use constant BOSCH280_REG_CALIBRATION_0 => 0x88;
use constant BOSCH280_REG_CALIBRATION_1 => 0xE1;

# Register lengths.
use constant BOSCH280_DATA_LENGTH_0        =>  6;
use constant BOSCH280_DATA_LENGTH_1        =>  2;
use constant BOSCH280_CALIBRATION_LENGTH_0 => 26;
use constant BOSCH280_CALIBRATION_LENGTH_1 =>  7;

# Reset command.
use constant BOSCH280_CMD_RESET => 0xB6;

# Default settings, based on recommended settings for weather monitoring.
use constant DEFAULT_FILTER                    => BOSCH280_FILTER_OFF;
use constant DEFAULT_STANDBY                   => BOSCH280_STANDBY_X0;
use constant DEFAULT_SPI                       => BOSCH280_SPI_ENABLE_FALSE;
use constant DEFAULT_MEASURE_MODE              => BOSCH280_MODE_FORCED;
use constant DEFAULT_TEMPERATURE_OVERSAMPLING  => BOSCH280_OVERSAMPLING_X1;
use constant DEFAULT_PRESSURE_OVERSAMPLING     => BOSCH280_OVERSAMPLING_X1;
use constant DEFAULT_HUMIDITY_OVERSAMPLING     => BOSCH280_OVERSAMPLING_X1;

our @EXPORT_OK = qw (
  BOSCH280_SENSOR_BMP280
  BOSCH280_SENSOR_BME280
  BOSCH280_OVERSAMPLING_OFF
  BOSCH280_OVERSAMPLING_X1
  BOSCH280_OVERSAMPLING_X2
  BOSCH280_OVERSAMPLING_X4
  BOSCH280_OVERSAMPLING_X8
  BOSCH280_OVERSAMPLING_X16
  BOSCH280_MODE_SLEEP
  BOSCH280_MODE_FORCED
  BOSCH280_MODE_NORMAL
  BOSCH280_STANDBY_X0
  BOSCH280_STANDBY_X1
  BOSCH280_STANDBY_X2
  BOSCH280_STANDBY_X3
  BOSCH280_STANDBY_X4
  BOSCH280_STANDBY_X5
  BOSCH280_STANDBY_X6
  BOSCH280_STANDBY_X7
  BOSCH280_SPI_ENABLE_FALSE
  BOSCH280_SPI_ENABLE_TRUE
  BOSCH280_FILTER_OFF
  BOSCH280_FILTER_X2
  BOSCH280_FILTER_X4
  BOSCH280_FILTER_X8
  BOSCH280_FILTER_X16
  BOSCH280_TEMPERATURE_MIN
  BOSCH280_TEMPERATURE_MAX
  BOSCH280_PRESSURE_MIN
  BOSCH280_PRESSURE_MAX
  BOSCH280_HUMIDITY_MIN
  BOSCH280_HUMIDITY_MAX
);

# Private methods. Defined below.
my $_extractBits;
my $_getModel;
my $_getCalibration;
my $_getControls;
my $_getConfig;
my $_getMeasureTime;
my $_getMaxMeasureTime;
my $_getData;
my $_setControls;
my $_setConfig;
my $_compensateTemperature;
my $_compensatePressure;
my $_compensateHumidity;
my $_signed;
my $_readBlockData;
my $_readByteData;
my $_writeByteData;
my $_sleep;
my $_wait;

## Public methods.

sub new {
  my $class = shift;
  my ($i2c, $address) = @_;
  # Make sure we have the required parameters.
  die "Usage: $class->new (i2c, address)"
    unless (defined $i2c && defined $address);
  # Make sure the parameters are valid.
  die "Invalid I2C device path: $i2c"
    unless -e $i2c && -c $i2c;
  # The address may be a number (0x77) or a hexadecimal string ('0x77').
  # The BME280 and BMP280 respond at 0x76 (SDO to GND) or 0x77 (SDO to VDDIO).
  # Any non-reserved 7-bit address (0x08 to 0x77) is accepted so the device can
  # be used behind an I2C address translator.
  $address = hex $address if ($address =~ /^0x[0-9a-f]+\z/i);
  die "Invalid I2C address: $address" unless ($address =~ /^\d+\z/);
  die sprintf ("Invalid I2C address: 0x%02X", $address)
    unless ($address >= 0x08 && $address <= 0x77);
  # Create a new I2C object.
  my $io = new Device::I2C ($i2c, O_RDWR);
  # Make sure we can open the I2C bus.
  die "Error: Unable to open I2C Device File at $i2c"
    unless ($io);
  # Make sure we can open the BME280 or BMP280 device.
  die sprintf "Error: Unable to access device at 0x%X", $address
    unless ($io->checkDevice ($address));
  # Select the device at the provided address.
  $io->selectDevice ($address);
  # Bless ourselves with our class.
  my $self = bless {
    i2c            => $i2c,
    address        => $address,
    io             => $io,
    id             => undef,
    model          => undef,
    calibration    => undef,
    controls       => undef,
    config         => undef,
    measureTime    => undef,
    maxMeasureTime => undef
  }, $class;
  # Read the device id.
  $self->{id} = $self->$_readByteData (BOSCH280_REG_CHIP_ID);
  # Figure out the model of the device.
  $self->{model} = $self->$_getModel;
  die sprintf "Error: Unrecognized device ID 0x%02X at address 0x%02X",
    $self->{id}, $address
    unless (defined $self->{model});
  # Reset the device before reading the calibration data and settings, as
  # Bosch's reference driver does, so they are read in a known state.
  $self->reset;
  # Read the calibration data.
  $self->{calibration} = $self->$_getCalibration;
  # Read the environmental controls and the mode of operation.
  $self->{controls} = $self->$_getControls;
  # Read the config.
  $self->{config} = $self->$_getConfig;
  # Set default settings.
  $self->config ({
    filter => DEFAULT_FILTER,
    standby => DEFAULT_STANDBY,
    spi_enable => DEFAULT_SPI
  });
  $self->controls ({
    temperature => DEFAULT_TEMPERATURE_OVERSAMPLING,
    pressure => DEFAULT_PRESSURE_OVERSAMPLING,
    humidity => DEFAULT_HUMIDITY_OVERSAMPLING,
  });
  return $self;
}

sub close {
  my $self = shift;
  # Close the I2C device even if putting the device to sleep fails.
  eval { $self->$_sleep };
  my $error = $@;
  $self->{io}->close;
  die $error if ($error);
}

sub measure {
  my $self = shift;
  my ($mode) = @_;
  $mode = DEFAULT_MEASURE_MODE unless (defined $mode);
  if ($mode == BOSCH280_MODE_NORMAL) {
    # In normal mode the latest results can be read at any time, once the
    # first measurement after entering normal mode has finished.
    unless ($self->$_getControls->{mode} == BOSCH280_MODE_NORMAL) {
      $self->controls ({ mode => $mode });
      $self->$_wait ($self->{maxMeasureTime});
    }
  }
  else {
    $self->controls ({ mode => $mode });
    $self->$_wait ($self->{measureTime});
    my ($im_update, $measuring) = $self->status;
    if ($measuring) {
      $self->$_wait ($self->{maxMeasureTime} - $self->{measureTime});
      ($im_update, $measuring) = $self->status;
      # The measurement must finish within the maximum measurement time.
      die sprintf "Error: Measurement timed out on device at 0x%02X",
        $self->{address}
        if ($measuring);
    }
  }
  # Get the measurements.
  my $data = $self->$_getData;
  # Compensate the measurements. A measurement with oversampling turned off was
  # skipped by the device and is undefined. Pressure and humidity compensation
  # depend on the temperature, so they are undefined if temperature is skipped.
  my $ctrl = $self->{controls};
  my ($temperature, $pressure, $humidity);
  if ($ctrl->{temperature} != BOSCH280_OVERSAMPLING_OFF) {
    $temperature = sprintf ("%.3f",
      $self->$_compensateTemperature ($data->{temperature})
    );
    if ($ctrl->{pressure} != BOSCH280_OVERSAMPLING_OFF) {
      $pressure = sprintf ("%.3f",
        $self->$_compensatePressure ($data->{pressure}) / 100
      );
    }
    if (
      $self->{model} == BOSCH280_SENSOR_BME280 &&
      $ctrl->{humidity} != BOSCH280_OVERSAMPLING_OFF
    ) {
      $humidity = sprintf ("%.3f",
        $self->$_compensateHumidity ($data->{humidity})
      );
    }
  }
  # Return the compensated measurements.
  my $measure;
  $measure->{temperature} = {
    value => $temperature,
    unit => "°C",
    minimum => BOSCH280_TEMPERATURE_MIN,
    maximum => BOSCH280_TEMPERATURE_MAX
  };
  $measure->{pressure} = {
    value => $pressure,
    unit => "hPa",
    minimum => BOSCH280_PRESSURE_MIN / 100,
    maximum => BOSCH280_PRESSURE_MAX / 100
  };
  return $measure if ($self->{model} == BOSCH280_SENSOR_BMP280);
  $measure->{humidity} = {
    value => $humidity,
    unit => "%",
    minimum => BOSCH280_HUMIDITY_MIN,
    maximum => BOSCH280_HUMIDITY_MAX
  };
  return $measure;
}

sub id {
  my $self = shift;
  return $self->{id};
}

sub reset {
  my $self = shift;
  $self->$_writeByteData (BOSCH280_REG_RESET, BOSCH280_CMD_RESET);
  $self->$_wait (BOSCH280_STARTUP_DURATION);
  my ($im_update, $measuring) = $self->status;
  my $retries = 0;
  while ($im_update) {
    $retries++;
    die sprintf "Error: Device at 0x%02X did not finish starting up",
      $self->{address}
      if ($retries > BOSCH280_STARTUP_RETRIES);
    $self->$_wait (BOSCH280_STARTUP_DURATION);
    ($im_update, $measuring) = $self->status;
  }
}

sub status {
  my $self = shift;
  my $status = $self->$_readByteData (BOSCH280_REG_STATUS);
  # im_update is bit 0, measuring is bit 3.
  my $im_update = $self->$_extractBits ($status, 0, 1);
  my $measuring = $self->$_extractBits ($status, 3, 1);
  return ($im_update, $measuring);
}

sub controls {
  my $self = shift;
  my ($ctrl) = @_;
  # Check if controls are changing.
  if (defined $ctrl) {
    # Work on a copy so the caller's hash is not modified.
    $ctrl = { %$ctrl };
    # Fill in empty values with current values.
    unless (defined $ctrl->{temperature}) {
      $ctrl->{temperature} = $self->{controls}{temperature};
    }
    unless (defined $ctrl->{pressure}) {
      $ctrl->{pressure} = $self->{controls}{pressure};
    }
    unless (defined $ctrl->{humidity}) {
      $ctrl->{humidity} = $self->{controls}{humidity};
    }
    unless (defined $ctrl->{mode}) {
      $ctrl->{mode} = $self->{controls}{mode};
    }
    # Verify that values are within range.
    die "Invalid temperature control " . $ctrl->{temperature} unless (
      $ctrl->{temperature} >= BOSCH280_OVERSAMPLING_OFF &&
      $ctrl->{temperature} <= BOSCH280_OVERSAMPLING_X16
    );
    die "Invalid pressure control " . $ctrl->{pressure} unless (
      $ctrl->{pressure} >= BOSCH280_OVERSAMPLING_OFF &&
      $ctrl->{pressure} <= BOSCH280_OVERSAMPLING_X16
    );
    die "Invalid humidity control " . $ctrl->{humidity} unless (
      $ctrl->{humidity} >= BOSCH280_OVERSAMPLING_OFF &&
      $ctrl->{humidity} <= BOSCH280_OVERSAMPLING_X16
    );
    die "Invalid mode " . $ctrl->{mode} unless (
      $ctrl->{mode} == BOSCH280_MODE_SLEEP ||
      $ctrl->{mode} == BOSCH280_MODE_FORCED ||
      $ctrl->{mode} == BOSCH280_MODE_NORMAL
    );
    # A mode change is delayed while a measurement is running.
    $self->$_sleep;
    # Set the controls to the new values, and return the values as set.
    return $self->$_setControls ($ctrl);
  }
  # Return the currently set values.
  return $self->$_getControls;
}

sub config {
  my $self = shift;
  my ($cfg) = @_;
  # Check if configs are changing.
  if (defined $cfg) {
    # Work on a copy so the caller's hash is not modified.
    $cfg = { %$cfg };
    # Fill in empty values with current values.
    unless (defined $cfg->{standby}) {
      $cfg->{standby} = $self->{config}{standby};
    }
    unless (defined $cfg->{filter}) {
      $cfg->{filter} = $self->{config}{filter};
    }
    unless (defined $cfg->{spi_enable}) {
      $cfg->{spi_enable} = $self->{config}{spi_enable};
    }
    # Verify that values are within range.
    die "Invalid standby config " . $cfg->{standby} unless (
      $cfg->{standby} >= BOSCH280_STANDBY_X0 &&
      $cfg->{standby} <= BOSCH280_STANDBY_X7
    );
    die "Invalid filter config " . $cfg->{filter} unless (
      $cfg->{filter} >= BOSCH280_FILTER_OFF &&
      $cfg->{filter} <= BOSCH280_FILTER_X16
    );
    die "Invalid spi_enable config " . $cfg->{spi_enable} unless (
      $cfg->{spi_enable} == BOSCH280_SPI_ENABLE_FALSE ||
      $cfg->{spi_enable} == BOSCH280_SPI_ENABLE_TRUE
    );
    # Writes to the config register may be ignored in normal mode.
    $self->$_sleep;
    # Set the config to the new values, and return the values as set.
    return $self->$_setConfig ($cfg);
  }
  # Return the currently set values.
  return $self->$_getConfig;
}

## Private methods.

$_extractBits = sub {
  my $self = shift;
  my ($value, $i, $n) = @_;
  return ((1 << $n) - 1) & ($value >> $i);
};

$_getModel = sub {
  my $self = shift;
  return BOSCH280_SENSOR_BME280 if ($self->{id} == BOSCH280_ID_BME280);
  return BOSCH280_SENSOR_BMP280 if ($self->{id} == BOSCH280_ID_BMP280_2);
  return BOSCH280_SENSOR_BMP280 if ($self->{id} == BOSCH280_ID_BMP280_1);
  return BOSCH280_SENSOR_BMP280 if ($self->{id} == BOSCH280_ID_BMP280_0);
  return undef;
};

$_getCalibration = sub {
  my $self = shift;
  my %calibration;
  # Read the temperature and pressure calibration data.
  my @cal0 = $self->$_readBlockData (
    BOSCH280_REG_CALIBRATION_0, BOSCH280_CALIBRATION_LENGTH_0
  );
  # Extract the temperature data.
  # T1: unsigned short - [7:0]/[15:8].
  $calibration{T1} = $cal0[0] | $cal0[1] << 8;
  # T2: signed short - [7:0]/[15:8].
  $calibration{T2} = $self->$_signed ($cal0[2] | $cal0[3] << 8, 16);
  # T3: signed short - [7:0]/[15:8].
  $calibration{T3} = $self->$_signed ($cal0[4] | $cal0[5] << 8, 16);
  # Extract the pressure data.
  # P1: unsigned short - [7:0]/[15:8].
  $calibration{P1} = $cal0[6] | $cal0[7] << 8;
  # P2: signed short - [7:0]/[15:8].
  $calibration{P2} = $self->$_signed ($cal0[8] | $cal0[9] << 8, 16);
  # P3: signed short - [7:0]/[15:8].
  $calibration{P3} = $self->$_signed ($cal0[10] | $cal0[11] << 8, 16);
  # P4: signed short - [7:0]/[15:8].
  $calibration{P4} = $self->$_signed ($cal0[12] | $cal0[13] << 8, 16);
  # P5: signed short - [7:0]/[15:8].
  $calibration{P5} = $self->$_signed ($cal0[14] | $cal0[15] << 8, 16);
  # P6: signed short - [7:0]/[15:8].
  $calibration{P6} = $self->$_signed ($cal0[16] | $cal0[17] << 8, 16);
  # P7: signed short - [7:0]/[15:8].
  $calibration{P7} = $self->$_signed ($cal0[18] | $cal0[19] << 8, 16);
  # P8: signed short - [7:0]/[15:8].
  $calibration{P8} = $self->$_signed ($cal0[20] | $cal0[21] << 8, 16);
  # P9: signed short - [7:0]/[15:8].
  $calibration{P9} = $self->$_signed ($cal0[22] | $cal0[23] << 8, 16);
  # Return the calibration data if the model is BMP280.
  return \%calibration unless ($self->{model} == BOSCH280_SENSOR_BME280);
  # Read the humidity calibration data.
  my @cal1 = $self->$_readBlockData (
    BOSCH280_REG_CALIBRATION_1, BOSCH280_CALIBRATION_LENGTH_1
  );
  # Extract the humidity data.
  # H1: unsigned char - [7:0].
  $calibration{H1} = $cal0[25];
  # H2: signed short - [7:0]/[15:8].
  $calibration{H2} = $self->$_signed ($cal1[0] | $cal1[1] << 8, 16);
  # H3: unsigned char - [7:0].
  $calibration{H3} = $cal1[2];
  # H4: signed short - [11:4]/[3:0].
  $calibration{H4} = $self->$_signed ($cal1[3] << 4 | $cal1[4] & 0x0F, 12);
  # H5: signed short - [3:0]/[11:4].
  $calibration{H5} = $self->$_signed ($cal1[4] >> 4 | $cal1[5] << 4, 12);
  # H6: signed char - [7:0].
  $calibration{H6} = $self->$_signed ($cal1[6], 8);
  # Return the calibration data.
  return \%calibration;
};

$_getControls = sub {
  my $self = shift;
  # Read the controls for temperature, pressure, and the mode of operation.
  my $meas = $self->$_readByteData (BOSCH280_REG_CTRL_MEAS);
  my $osrs_t = $self->$_extractBits ($meas, 5, 3);
  my $osrs_p = $self->$_extractBits ($meas, 2, 3);
  my $mode = $self->$_extractBits ($meas, 0, 2);
  my $osrs_h = BOSCH280_OVERSAMPLING_OFF;
  if ($self->{model} == BOSCH280_SENSOR_BME280) {
    # Read the controls for humidity.
    my $hum_meas = $self->$_readByteData (BOSCH280_REG_CTRL_HUM);
    $osrs_h = $self->$_extractBits ($hum_meas, 0, 3);
  }
  # Map the alternate codes the device also accepts to the ones used here:
  # mode 10 is forced, and oversampling 110 and 111 are x16.
  $mode = BOSCH280_MODE_FORCED if ($mode == 0x02);
  $osrs_t = BOSCH280_OVERSAMPLING_X16 if ($osrs_t > BOSCH280_OVERSAMPLING_X16);
  $osrs_p = BOSCH280_OVERSAMPLING_X16 if ($osrs_p > BOSCH280_OVERSAMPLING_X16);
  $osrs_h = BOSCH280_OVERSAMPLING_X16 if ($osrs_h > BOSCH280_OVERSAMPLING_X16);
  my $ctrl = {
    temperature => $osrs_t,
    pressure => $osrs_p,
    humidity => $osrs_h,
    mode => $mode
  };
  return $ctrl;
};

$_getConfig = sub {
  my $self = shift;
  my $config = $self->$_readByteData (BOSCH280_REG_CONFIG);
  my $t_sb = $self->$_extractBits ($config, 5, 3);
  my $filter = $self->$_extractBits ($config, 2, 3);
  my $spi3w_en = $self->$_extractBits ($config, 0, 1);
  # Filter codes 101 to 111 are also a coefficient of 16.
  $filter = BOSCH280_FILTER_X16 if ($filter > BOSCH280_FILTER_X16);
  my $cfg = {
    standby => $t_sb,
    filter => $filter,
    spi_enable => $spi3w_en
  };
  return $cfg;
};

$_getMeasureTime = sub {
  my $self = shift;
  my @coefficients = (0, 1, 2, 4, 8, 16);
  my $t_measure = 1;
  # Account for temperature oversampling.
  $t_measure += 2 * $coefficients[$self->{controls}->{temperature}];
  # Account for pressure oversampling.
  $t_measure += 2 * $coefficients[$self->{controls}->{pressure}] + 0.5;
  # Return measure time in μseconds if model is BMP280.
  return $t_measure * 1000 if ($self->{model} == BOSCH280_SENSOR_BMP280);
  # Account for humidity oversampling.
  $t_measure += 2 * $coefficients[$self->{controls}->{humidity}] + 0.5;
  # Return measure time in μseconds.
  return $t_measure * 1000;
};

$_getMaxMeasureTime = sub {
  my $self = shift;
  my @coefficients = (0, 1, 2, 4, 8, 16);
  my $t_measure = 1.25;
  # Account for temperature oversampling.
  $t_measure += 2.3 * $coefficients[$self->{controls}->{temperature}];
  # Account for pressure oversampling.
  $t_measure += 2.3 * $coefficients[$self->{controls}->{pressure}] + 0.575;
  # Return measure time in μseconds if model is BMP280.
  return $t_measure * 1000 if ($self->{model} == BOSCH280_SENSOR_BMP280);
  # Account for humidity oversampling.
  $t_measure += 2.3 * $coefficients[$self->{controls}->{humidity}] + 0.575;
  # Return measure time in μseconds.
  return $t_measure * 1000;
};

$_getData = sub {
  my $self = shift;
  my ($temperature, $pressure, $humidity);
  my $length = BOSCH280_DATA_LENGTH_0;
  if ($self->{model} == BOSCH280_SENSOR_BME280) {
    $length = BOSCH280_DATA_LENGTH_0 + BOSCH280_DATA_LENGTH_1
  }
  my @data = $self->$_readBlockData (BOSCH280_REG_DATA, $length);
  $temperature = ($data[3] << 12) | ($data[4] << 4) | ($data[5] >> 4);
  $pressure = ($data[0] << 12) | ($data[1] << 4) | ($data[2] >> 4);
  if ($self->{model} == BOSCH280_SENSOR_BME280) {
    $humidity = $data[7] | ($data[6] << 8);
  }
  my $data = {
    temperature => $temperature,
    pressure => $pressure,
    humidity => $humidity
  };
  return $data;
};

$_setControls = sub {
  my $self = shift;
  my ($ctrl) = @_;
  # Update the values stored locally, keeping a copy separate from the
  # hash returned to the caller.
  $self->{controls} = { %$ctrl };
  $self->{measureTime} = $self->$_getMeasureTime;
  $self->{maxMeasureTime} = $self->$_getMaxMeasureTime;
  # The humidity controls need to be set first.
  if ($self->{model} == BOSCH280_SENSOR_BME280) {
    # Write the controls for humidity.
    $self->$_writeByteData (BOSCH280_REG_CTRL_HUM, $ctrl->{humidity});
  }
  # Write the controls for temperature, pressure, and the mode of operation.
  my $meas = $ctrl->{temperature} << 5 | $ctrl->{pressure} << 2 | $ctrl->{mode};
  $self->$_writeByteData (BOSCH280_REG_CTRL_MEAS, $meas);
  return $ctrl;
};

$_setConfig = sub {
  my $self = shift;
  my ($cfg) = @_;
  # Update the values stored locally, keeping a copy separate from the
  # hash returned to the caller.
  $self->{config} = { %$cfg };
  # Write the config.
  my $config = $cfg->{standby} << 5 | $cfg->{filter} << 2 | $cfg->{spi_enable};
  $self->$_writeByteData (BOSCH280_REG_CONFIG, $config);
  return $cfg;
};

$_compensateTemperature = sub {
  my $self = shift;
  my ($t) = @_;
  my ($var1, $var2);
  my $cal = $self->{calibration};
  $var1 = $cal->{T2} * ($t / 16384 - $cal->{T1} / 1024);
  $var2 = $cal->{T3} * ($t / 131072 - $cal->{T1} / 8192) ** 2;
  $cal->{t_fine} = ($var1 + $var2);
  my $temperature = $cal->{t_fine} / 5120;
  return BOSCH280_TEMPERATURE_MIN if ($temperature < BOSCH280_TEMPERATURE_MIN);
  return BOSCH280_TEMPERATURE_MAX if ($temperature > BOSCH280_TEMPERATURE_MAX);
  return $temperature;
};

$_compensatePressure = sub {
  my $self = shift;
  my ($p) = @_;
  my ($var1, $var2, $var3);
  my $cal = $self->{calibration};
  $var1 = $cal->{t_fine} / 2 - 64000;
  $var2 = $var1 ** 2 * $cal->{P6} / 32768;
  $var2 = $var2 + $var1 * $cal->{P5} * 2;
  $var2 = $var2 / 4 + $cal->{P4} * 65536;
  $var3 = $cal->{P3} * $var1 ** 2 / 524288;
  $var1 = ($var3 + $cal->{P2} * $var1) / 524288;
  $var1 = (1 + $var1 / 32768) * $cal->{P1};
  return BOSCH280_PRESSURE_MIN if ($var1 < 1e-10);
  my $pressure = 1048576 - $p;
  $pressure = ($pressure - $var2 / 4096) * 6250 / $var1;
  $var1 = $cal->{P9} * $pressure ** 2 / 2147483648;
  $var2 = $pressure * $cal->{P8} / 32768;
  $pressure += ($var1 + $var2 + $cal->{P7}) / 16;
  return BOSCH280_PRESSURE_MIN if ($pressure < BOSCH280_PRESSURE_MIN);
  return BOSCH280_PRESSURE_MAX if ($pressure > BOSCH280_PRESSURE_MAX);
  return $pressure;
};

$_compensateHumidity = sub {
  my $self = shift;
  my ($h) = @_;
  my $cal = $self->{calibration};
  my $t = $cal->{t_fine} - 76800;
  my $humidity = $h - ($cal->{H4} * 64 + $cal->{H5} / 16384 * $t);
  $humidity *= $cal->{H2} / 65536;
  $humidity *= 1 + $cal->{H6} / 2 ** 26 * $t * (1 + $cal->{H3} / 2 ** 26 * $t);
  $humidity *= 1 - $cal->{H1} * $humidity / 524288;
  return BOSCH280_HUMIDITY_MIN if ($humidity < BOSCH280_HUMIDITY_MIN);
  return BOSCH280_HUMIDITY_MAX if ($humidity > BOSCH280_HUMIDITY_MAX);
  return $humidity;
};

$_signed = sub {
  my $self = shift;
  my ($a, $n) = @_;
  $a -= 2 ** $n if ($a >= 2 ** ($n - 1));
  return $a;
};

$_readBlockData = sub {
  my $self = shift;
  my ($register, $length) = @_;
  # Write the register, then read from it with a plain I2C read: the device
  # moves on to the next register with each byte.  Device::I2C's readBlockData
  # ignores errors, returning fewer bytes after a short read, and passing a
  # length of -1 on to Perl after a failed one.
  my $count = syswrite $self->{io}, pack ('C', $register);
  die sprintf "Error: Unable to select register 0x%02X of device at 0x%02X",
    $register, $self->{address}
    unless (defined $count && $count == 1);
  my $buffer;
  $count = sysread $self->{io}, $buffer, $length;
  die sprintf "Error: Unable to read register 0x%02X of device at 0x%02X",
    $register, $self->{address}
    unless (defined $count && $count == $length);
  return unpack 'C*', $buffer;
};

$_readByteData = sub {
  my $self = shift;
  my ($register) = @_;
  my $value = $self->{io}->readByteData ($register);
  die sprintf "Error: Unable to read register 0x%02X of device at 0x%02X",
    $register, $self->{address}
    if ($value < 0);
  return $value;
};

$_writeByteData = sub {
  my $self = shift;
  my ($register, $value) = @_;
  my $result = $self->{io}->writeByteData ($register, $value);
  die sprintf "Error: Unable to write register 0x%02X of device at 0x%02X",
    $register, $self->{address}
    if ($result < 0);
  return $result;
};

$_sleep = sub {
  my $self = shift;
  my $ctrl = $self->$_getControls;
  return if ($ctrl->{mode} == BOSCH280_MODE_SLEEP);
  # As in Bosch's reference driver, sleep via a soft reset, which clears the
  # settings, so save them and restore them afterwards.
  my $cfg = $self->$_getConfig;
  $self->reset;
  $ctrl->{mode} = BOSCH280_MODE_SLEEP;
  $self->$_setConfig ($cfg);
  $self->$_setControls ($ctrl);
};

# Wait for a number of microseconds. A child process that finishes cuts a sleep
# short, so sleep until a time.
$_wait = sub {
  my $self = shift;
  my ($duration) = @_;
  my $end = clock_gettime (CLOCK_MONOTONIC) + $duration / 1e6;
  while ((my $left = $end - clock_gettime (CLOCK_MONOTONIC)) > 0) {
    usleep $left * 1e6;
  }
};

1;
