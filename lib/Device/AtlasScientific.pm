=encoding utf8

=head1 NAME

Device::AtlasScientific - Driver for Atlas Scientific series of environmental
robotic devices.

=head1 SYNOPSIS

  use strict;
  use warnings;
  use utf8;
  use v5.14;

  use Device::AtlasScientific;

  # The I2C device file.
  my $device = '/dev/i2c-1';

  # The address of the Atlas Scientific pH sensor device.
  my $address = 0x63;

  # Load this driver for the pH sensor.
  my $pH = Device::AtlasScientific->new ($device, $address);

  # Print out a pH measurement.
  printf "ph: %0.2f\n", $ph->measure;

  # Close the device.
  $ph->close;

=head1 DESCRIPTION

Device::AtlasScientific is a driver for the Atlas Scientific series of
environmental robotic devices.

This driver is based on documentation found at:

=over 12

=item * Temperature meter:
L<https://atlas-scientific.com/files/EZO_RTD_Datasheet.pdf>

=item * pH meter:
L<https://atlas-scientific.com/files/pH_EZO_Datasheet.pdf>

=item * Electrical conductivity meter:
L<https://atlas-scientific.com/files/EC_EZO_Datasheet.pdf>

=item * Oxidation-reduction potential meter:
L<https://atlas-scientific.com/files/ORP_EZO_Datasheet.pdf>

=item * Dissolved oxygen meter:
L<https://atlas-scientific.com/files/DO_EZO_Datasheet.pdf>

=item * Peristaltic pump:
L<https://atlas-scientific.com/files/EZO_PMP_Datasheet.pdf>

=item * Large Peristaltic pump:
L<https://atlas-scientific.com/files/EZO_PMP_L_Datasheet.pdf>

=item * Carbon dioxide (gas) meter:
L<https://atlas-scientific.com/files/EZO_CO2_Datasheet.pdf>

=item * Oxygen (gas) meter:
L<https://atlas-scientific.com/files/EZO_O2_datasheet.pdf>

=item * Humidity meter:
L<https://atlas-scientific.com/files/EZO-HUM-Datasheet.pdf>

=item * Pressure meter:
L<https://atlas-scientific.com/files/EZO-PRS-Datasheet.pdf>

=item * Flow meter:
L<https://atlas-scientific.com/files/flow_EZO_Datasheet.pdf>

=item * Color sensing meter:
L<https://atlas-scientific.com/files/EZO_RGB_Datasheet.pdf>

=back

=head2 Methods

=over 12

=item C<new>

Returns a new Device::AtlasScientific object.

=item C<close>

Closes input/output to the device.

=item C<measure>

Returns a single measurement from the device. EZO-pH, EZO-EC, EZO-DO, and
EZO-O2 devices also accept a temperature, in °C: the device then sets its
temperature compensation, as with C<temperatureCompensation>, before taking the
measurement.

=item C<alarm>

Set the alarm of EZO-CO2, EZO-O2, EZO-HUM, and EZO-PRS devices, which sets the
alarm pin when the reading rises above a set point. Provided with a set point,
sets it and enables the alarm; if also provided with a tolerance, the reading
must fall that far below the set point before the alarm pin is reset (up to
500 ppm on EZO-CO2 devices, and up to 60 on EZO-O2 devices). Disables the alarm
if provided with off. Returns the set point, the tolerance, and whether the
alarm is enabled (1) or not (0).

On EZO-HUM devices, where the alarm is called auto monitor, a third argument
chooses what the alarm watches: hum for the humidity (the default) or dew for
the dew point. The alarm is then returned as enabled for the humidity (1) or
for the dew point (2).

=item C<baud>

Changes the device to use serial mode at the given baud rate. Warning: This
driver does not currently support serial mode.

=item C<calibration>

Perform a calibration on the device. Returns whether or not the device is
calibrated. If arguments are provided, they are passed on to the device.

Generic arguments:

=over 12

=item C<clear>

Clear the calibration of the device.

=item C<numeric value>

Calibrate the device at the provided value.

=item C<single>

Followed by a numeric value, the same as the value alone, for the devices
calibrated at one point: EZO-RTD, EZO-ORP, EZO-CO2, EZO-O2, EZO-PMP, and the
single point calibration of EZO-EC. EZO-RGB takes it alone, or nothing, to
calibrate against a white reference.

=back

EZO pH options:

=over 12

=item C<mid>

Single point calibration at mid point.

=item C<low>

Two point calibration at low point.

=item C<high>

Three point calibration at high point.

=back

EZO EC options:

=over 12

=item C<low>

Low end calibration, numeric value required.

=item C<high>

High end calibration, numeric value required.

=item C<dry>

Dry calibration.

=back

EZO DO options:

=over 12

=item C<atm>

Calibrate to atmospheric oxygen levels.

=item C<zero>

Calibrate in zero oxygen solution, the same as 0.

=back

EZO PRS options:

=over 12

=item C<0> or C<zero>

Zero point calibration.

=item C<numeric value>, or C<high> followed by one

High point calibration, in the pressure unit the device is set to. With
C<high>, the value can't be 0.

=back

Given no arguments, EZO-PRS devices return 0 if not calibrated, 1 if the zero
point is calibrated, 2 if the high point is calibrated, or 3 if both are.

=item C<calibrationExport>

Returns the calibration of EZO-pH, EZO-ORP, EZO-DO, EZO-EC, and EZO-RTD devices
(firmware 2.10 and later), as a list of strings that C<calibrationImport> can
load into another device of the same type.

=item C<calibrationImport>

Load a calibration, as the list of strings from C<calibrationExport>, into the
device. The device reboots to load it: this waits for the device to return,
then checks that it has the calibration.

=item C<colorMatching>

Returns whether automatic color matching is enabled on EZO-RGB devices. Enables
it if provided with 1, or disables it if provided with 0. When it is enabled,
the device signals a match on its interrupt pin, and C<measure> reports whether
the color matches.

=item C<conversionFactor>

Set the factor, between 0.001 and 1,000,000, that EZO-FLO devices multiply
their readings in liters by, to give them in another unit (for example, 0.264
for gallons). The default is 1. C<measure> labels the readings in mL for a
factor of 1000, in gal for a factor of 0.264, and otherwise in liters times the
factor (for example, L×2.5). The current factor will be returned given no
input.

=item C<decimalPlaces>

Set the number of decimal places, from 0 to 3, in the readings of EZO-PRS
devices. The current number of decimal places will be returned given no input.

=item C<dispense>

Dispense a specific volume (mL) from the device. If the volume is provided, that
volume will be dispensed. Negative values for volume will dispense in reverse.
If minutes are provided, this volume will be dispensed over this time period. If
no arguments are provided, the last volume requested and the status (1 if
actively dispensing, 0 if not) will be returned.

Arguments:

=over 12

=item C<volume>

The volume (mL) to dispense.

=item C<minutes>

The number of minutes to dispense the volume requested.

=back

=item C<dispenseConstant>

Dispense at a constant flow rate over a specified length of time. If no
arguments are supplied, the maximum possible flow rate will be returned.

Arguments:

=over 12

=item C<rate>

The rate (mL / minute) to dispense.

=item <minutes>

The number of minutes to dispense. Use '*' to dispense indefinitely (will reset
after 20 days).

=back

=item C<dispenseStartup>

Dispense at device startup. If no arguments are provided, the startup setting
is returned: the volume (0 when disabled), or * or -* for continuous
dispensing, followed by the minutes if the volume is dispensed over time.

Arguments:

=over 12

=item C<volume>

The specific volume (mL) to dispense at device startup.

=item C<minutes>

The number of minutes to dispense the volume over. Requires a volume.

=item C<*>

Dispense continuously at device startup, until the stop command is given.

=item C<-*>

Dispense continuously in reverse at device startup, until the stop command is
given.

=item C<off>

Disable dispense at device startup.

=back

=item C<dispensePause>

Pause dispensing on the device.

=item C<dispensePauseStatus>

Return the status of the dispense pause (1 paused, 0 unpaused) from the device.

=item C<dispenseStop>

Stop dispensing from the device.

=item C<dispensedTotalVolume>

Return the total volume (mL) dispensed from the device.

=item C<dispensedAbsoluteTotalVolume>

Return the absolute total volume (mL) dispensed from the device.

=item C<dispensedVolumeClear>

Clear the total volume dispensed from the device.

=item C<extendedScale>

Returns whether the extended scale is enabled on EZO-pH devices (-1.6 to 15.6
instead of 0 to 14) or EZO-ORP devices (-2040 to 2040 mV instead of -1020 to
1020 mV, with reduced accuracy), on firmware 2.14 and later. Enables the
extended scale if provided with 1, or disables it if provided with 0.

=item C<factoryReset>

Clear custom configuration and reboot the device.

=item C<find>

Rapidly blink the LED on the device until a new command is sent. Used to help
find the device.

=item C<flowMeterType>

Set the type of flow meter connected to EZO-FLO devices, by its size in inches:
1/4, 3/8, 1/2, or 3/4. The current type will be returned given no input: one of
these, 0 for no flow meter, or custom for a flow meter set with C<kValues>.

=item C<flowRateUnit>

Modify the time unit for the flow rate returned for EZO-FLO devices. Valid
options include s, m, and h. The current time unit for the flow rate will be
returned given no input.

=item C<gammaCorrection>

Set the gamma correction of EZO-RGB devices, between 0.01 and 4.99. The default
is 1.00, which is no correction. The current gamma correction will be returned
given no input.

=item C<i2c>

Changes the I2C address of the device. Warning: This device will become
unreachable until a new driver is instantiated.

=item C<information>

Returns the device model and firmware version.

=item C<invertDirection>

Returns whether the dispensing direction of EZO-PMP devices is inverted (1) or
not (0). Inverts the direction if provided with 1, or restores it if provided
with 0. The device retains the direction.

=item C<kValues>

Program the K values of a custom flow meter into EZO-FLO devices. Provided with
a volume and a number of pulses, adds a K value: the volume per number of
pulses for flow meters with one K value, or a flow rate at a pulse rate in Hz
for flow meters with many K values (see C<timeBase>). Clears all the K values
if provided with clear. The K values, each a reference to a two element array,
will be returned given no input.

=item C<ledIndicator>

Returns whether the indicator LED is currently on or off. Turns the indicator
LED on or off if provided.

=item C<name>

Returns the name of the device. Sets the name of the device if provided. Names
can only contain printable characters and no spaces.

=item C<options>

Returns currently configured options. Sets the options for the device if
provided. Requires both and option name, and value (0 or 1).

=item C<plock>

Returns the status of the protocol lock. Sets the protocol lock if provided.
A value of 1 enables the protocol lock. A value of 0 disables the protocol lock.

=item C<pressureCompensation>

Set the atmospheric pressure, in kPa, that EZO-DO devices use to compensate
their measurements. The default is 101.3 kPa. The current pressure will be
returned given no input.

=item C<pressureUnit>

Modify the pressure unit returned for EZO-PRS devices. Valid options include
1/0 to add/remove unit from output, psi, atm, bar, kPa, inH₂O, and cmH₂O (or
inh2o and cmh2o, as the device names them). The current unit will be returned
given no input.

=item C<probeType>

Set the K value (cell constant) of the probe connected to EZO-EC devices,
between 0.01 and 10.2. The current K value will be returned given no input.

=item C<pullResistor>

Set the on-board resistor on the pulse lead of EZO-FLO devices, for flow meters
that need one: 1, 10, or 100 for a pull-up resistor of that many kilohms, -1,
-10, or -100 for a pull-down resistor, or 0 for none. The current resistor will
be returned given no input.

=item C<pumpVoltage>

Returns the voltage of the pump.

=item C<salinityCompensation>

Set the salinity that EZO-DO devices use to compensate their measurements, in
μS (the default) or in ppt if the unit ppt is also provided. The current
salinity and its unit (uS or ppt) will be returned given no input.

=item C<sleep>

Put the device to sleep.

=item C<slope>

Returns the slope of the probe of an EZO-pH device, which shows how well it
was calibrated and how healthy it is: the percentage of the ideal slope for the
acid and the base calibration, and how far the zero point is off, in mV
(firmware 2.13 and later). An uncalibrated device reports 100, 100, 0.

=item C<status>

Returns the reason for the last restart and the voltage at the Vcc pin.

=item C<targetLed>

Set the brightness of the target LED of EZO-RGB devices, which lights the object
being measured, from 0 to 100 percent. If also provided with 1, the LED only
turns on while a reading is taken. The current brightness, and whether the LED
only turns on for readings (1) or not (0), will be returned given no input.

=item C<tdsConversionFactor>

Set the factor, between 0.01 and 1.00, that EZO-EC devices use to convert
conductivity to total dissolved solids. The default is 0.54. The current
factor will be returned given no input.

=item C<temperatureCompensation>

Set the temperature, in °C, that EZO-pH, EZO-EC, EZO-DO, and EZO-O2 devices
use to compensate their measurements. The device forgets this temperature if it
loses power. The current compensation temperature will be returned given no
input.

=item C<temperatureScale>

Set the temperature scale used by EZO-RTD devices: c (Celsius), k (Kelvin),
or f (Fahrenheit). The current scale (C, K, or F) will be returned given no
input.

=item C<timeBase>

Set the time unit of the flow rates in the K values of EZO-FLO devices with many
K values: s (per second), m (per minute), or h (per hour). The current time
unit will be returned given no input.

=item C<totalVolumeClear>

Reset the total volume measured by EZO-FLO devices to 0.

=back

=head1 DEPENDENCIES

Device::AtlasScientific requires Perl version 5.14 or later.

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

package Device::AtlasScientific;

use strict;
use warnings;
use utf8;
use v5.14;
use version;
use Device::I2C;
use Exporter qw(import);
use IO::File;
use Time::HiRes qw (time usleep);

## Public constants.

# Supported devices.
use constant SUPPORTED_DEVICES => {
  'RTD'  => 'EZO_RTD',  # Temperature
  'PH'   => 'EZO_PH',   # pH
  'EC'   => 'EZO_EC',   # Electrical conductivity
  'ORP'  => 'EZO_ORP',  # Oxidation-reduction potential
  'DO'   => 'EZO_DO',   # Dissolved oxygen
  'D.O.' => 'EZO_DO',   # Dissolved oxygen (older firmware)
  'PMP'  => 'EZO_PMP',  # Peristaltic pump
  'PMPL' => 'EZO_PMP',  # Large Peristaltic pump
  'CO2'  => 'EZO_CO2',  # Carbon dioxide (gas)
  'O2'   => 'EZO_O2',   # Oxygen (gas)
  'HUM'  => 'EZO_HUM',  # Humidity
  'PRS'  => 'EZO_PRS',  # Pressure
  'FLO'  => 'EZO_FLO',  # Flow
  'RGB'  => 'EZO_RGB'   # RGB
};

# Restart reason from status command.
use constant EZO_RESTART_REASON_POWEROFF => 'P';
use constant EZO_RESTART_REASON_RESET    => 'S';
use constant EZO_RESTART_REASON_BROWNOUT => 'B';
use constant EZO_RESTART_REASON_WATCHDOG => 'W';
use constant EZO_RESTART_REASON_UNKNOWN  => 'U';

# Maximum response length: the longest reply (an RGB reading) is 52
# characters, plus the response code and the null terminator.
use constant EZO_RESPONSE_LENGTH => 54;

# How long to keep waiting, in seconds, for a device that is still
# processing a command: the longest processing time in the datasheets.
use constant EZO_RESPONSE_TIMEOUT => 1.3;

# Response codes.
use constant EZO_RESPONSE_SUCCESS => 0x01;
use constant EZO_RESPONSE_ERROR   => 0x02;
use constant EZO_RESPONSE_BUSY    => 0xfe;
use constant EZO_RESPONSE_NO_DATA => 0xff;

sub new {
  my $class = shift;
  die "Usage: $class->new (i2c, address)" unless (@_ == 2);
  my ($i2c, $address) = @_;
  my $io = new Device::I2C ($i2c, O_RDWR);
  # Make sure we can open the I2C bus.
  die "Error: Unable to open I2C Device File at $i2c"
    unless ($io);
  # Make sure the address is numeric instead of a string.
  $address = hex $address if ($address & ~$address);
  # Make sure we can open the Atlas Scientific device.
  die sprintf "Error: Unable to access device at 0x%X", $address
    unless ($io->checkDevice ($address));
  # Select the device at the provided address.
  $io->selectDevice ($address);
  # Temporarily bless ourselves with our class.
  my $self = bless {
    io       => $io
  }, $class;
  # Retrieve the device model and firmware version.
  my ($model, $firmware) = $self->_getInformation;
  # Make sure the device is supported.
  die "Unsupported device $model" unless (defined SUPPORTED_DEVICES->{$model});
  my $device_module = "Device::AtlasScientific::" . SUPPORTED_DEVICES->{$model};
  eval "require $device_module" or die "Error loading $device_module: $@";
  # Bless ourselves with the device module.
  $self = bless {
    io      => $io,
    model   => $model,
    firmware => $firmware
  }, $device_module;
  return $self;
}

## Generic device methods.

sub baud {
  my $self = shift;
  my ($rate) = @_;
  die "Invalid baud rate" unless (
    $rate == 300 || $rate == 1200 || $rate == 2400 || $rate == 9600 ||
    $rate == 19200 || $rate == 38400 || $rate == 57600 || $rate == 115200
  );
  # Send the command to the device.
  $self->_sendCommand ("Baud" . "," . $rate);
  # Give the device a moment to reboot.
  usleep 1000000;
}

sub close {
  my $self = shift;
  $self->{io}->close;
}

sub factoryReset {
  my $self = shift;
  my $command = "Factory";
  # Send the factory reset command.
  $self->_sendCommand ($command);
  # Give the device a moment to reboot.
  usleep 1000000;
}

sub find {
  my $self = shift;
  # Send the find command.
  $self->_sendCommand ("Find");
  # Give the device a moment to respond.
  usleep 300000;
  $self->_getResponse;
}

sub i2c {
  my $self = shift;
  my ($address) = @_;
  # Make sure the address is numeric instead of a string.
  $address = hex $address if ($address & ~$address);
  # Make sure the address is within range.
  die "Invalid I2C address $address" unless ($address >= 1 && $address <= 127);
  # Set the address for the device.
  $self->_sendCommand ("I2C," . $address);
  # Give the device a moment to reboot.
  usleep 1000000;
}

sub information {
  my $self = shift;
  return ($self->{model}, $self->{firmware});
}

sub ledIndicator {
  my $self = shift;
  my ($led) = @_;
  if (defined $led) {
    die "Invalid LED option $led" unless ($led == 0 || $led == 1);
    $self->_sendCommand ("L," . $led);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("L,?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $l, $led) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $l eq "?L");
  }
  return $led;
}

sub name {
  my $self = shift;
  my ($name) = @_;
  if (defined $name) {
    die "Name cannot be longer than 16 characters" if (length $name > 16);
    die "Name can only include printable characters, excluding spaces" unless (
      $name =~ /^[[:graph:]]*$/
    );
    $self->_sendCommand ("Name," . $name);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("Name,?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $n, $name) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $n eq "?NAME");
  }
  return $name;
}

sub plock {
  my $self = shift;
  my ($plock) = @_;
  if (defined $plock) {
    die "Invalid plock option $plock" unless ($plock == 0 || $plock == 1);
    $self->_sendCommand ("Plock," . $plock);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("Plock,?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $p, $plock) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $p eq "?PLOCK");
  }
  return $plock;
}

sub status {
  my $self = shift;
  $self->_sendCommand ("Status");
  # Give the device a moment to respond.
  usleep 300000;
  my ($s, $p, $voltage) = split /,/, $self->_getResponse;
  die "Invalid response from device" unless (uc $s eq "?STATUS");
  my $reason;
  $reason = EZO_RESTART_REASON_POWEROFF if ($p eq EZO_RESTART_REASON_POWEROFF);
  $reason = EZO_RESTART_REASON_RESET if ($p eq EZO_RESTART_REASON_RESET);
  $reason = EZO_RESTART_REASON_BROWNOUT if ($p eq EZO_RESTART_REASON_BROWNOUT);
  $reason = EZO_RESTART_REASON_WATCHDOG if ($p eq EZO_RESTART_REASON_WATCHDOG);
  $reason = EZO_RESTART_REASON_UNKNOWN if ($p eq EZO_RESTART_REASON_UNKNOWN);
  die "Error detecting reason $p" unless (defined $reason);
  return ($reason, $voltage);
}

sub sleep {
  my $self = shift;
  $self->_sendCommand ("Sleep");
}

## Methods not implemented in this base class. They are implemented in the
## device specific classes if supported by that device.

sub alarm {
  my $self = shift;
  die "Alarm feature not available on " . $self->{model};
}

sub calibration {
  my $self = shift;
  die "Calibration feature not available on " . $self->{model};
}

sub calibrationExport {
  my $self = shift;
  die "Calibration export feature not available on " . $self->{model};
}

sub calibrationImport {
  my $self = shift;
  die "Calibration import feature not available on " . $self->{model};
}

sub colorMatching {
  my $self = shift;
  die "Color matching feature not available on " . $self->{model};
}

sub conversionFactor {
  my $self = shift;
  die "Conversion factor feature not available on " . $self->{model};
}

sub decimalPlaces {
  my $self = shift;
  die "Decimal places feature not available on " . $self->{model};
}

sub dispense {
  my $self = shift;
  die "Dispense feature not available on " . $self->{model};
}

sub dispenseConstant {
  my $self = shift;
  die "Dispense constant feature not available on " . $self->{model};
}

sub dispensePause {
  my $self = shift;
   die "Dispense pause feature not available on " . $self->{model};
}

sub dispensePauseStatus {
  my $self = shift;
   die "Dispense pause status feature not available on " . $self->{model};
}

sub dispenseStartup {
  my $self = shift;
  die "Dispense startup feature not available on " . $self->{model};
}

sub dispenseStop {
  my $self = shift;
  die "Dispense stop feature not available on " . $self->{model};
}

sub dispensedAbsoluteTotalVolume {
  my $self = shift;
  die "Dispensed absolute total volume feature not available on " .
    $self->{model};
}

sub dispensedTotalVolume {
  my $self = shift;
  die "Dispensed total volume feature not available on " . $self->{model};
}

sub dispensedVolumeClear {
  my $self = shift;
  die "Dispensed volume clear feature not available on " . $self->{model};
}

sub extendedScale {
  my $self = shift;
  die "Extended scale feature not available on " . $self->{model};
}

sub flowMeterType {
  my $self = shift;
  die "Flow meter type feature not available on " . $self->{model};
}

sub flowRateUnit {
  my $self = shift;
  die "Flow rate unit feature not available on " . $self->{model};
}

sub gammaCorrection {
  my $self = shift;
  die "Gamma correction feature not available on " . $self->{model};
}

sub invertDirection {
  my $self = shift;
  die "Invert direction feature not available on " . $self->{model};
}

sub kValues {
  my $self = shift;
  die "K values feature not available on " . $self->{model};
}

sub measure {
  my $self = shift;
  die "Measure feature not available on " . $self->{model};
}

sub options {
  my $self = shift;
  die "Options feature not available on " . $self->{model};
}

sub pressureCompensation {
  my $self = shift;
  die "Pressure compensation feature not available on " . $self->{model};
}

sub pressureUnit {
  my $self = shift;
 die "Pressure unit feature not available on " . $self->{model};
}

sub probeType {
  my $self = shift;
  die "Probe type feature not available on " . $self->{model};
}

sub pullResistor {
  my $self = shift;
  die "Pull resistor feature not available on " . $self->{model};
}

sub pumpVoltage {
  my $self = shift;
 die "Pump voltage feature not available on " . $self->{model};
}

sub salinityCompensation {
  my $self = shift;
  die "Salinity compensation feature not available on " . $self->{model};
}

sub slope {
  my $self = shift;
  die "Slope feature not available on " . $self->{model};
}

sub targetLed {
  my $self = shift;
  die "Target LED feature not available on " . $self->{model};
}

sub tdsConversionFactor {
  my $self = shift;
  die "TDS conversion factor feature not available on " . $self->{model};
}

sub temperatureCompensation {
  my $self = shift;
  die "Temperature compensation feature not available on " . $self->{model};
}

sub temperatureScale {
  my $self = shift;
  die "Temperature scale feature not available on " . $self->{model};
}

sub timeBase {
  my $self = shift;
  die "Time base feature not available on " . $self->{model};
}

sub totalVolumeClear {
  my $self = shift;
  die "Total volume clear feature not available on " . $self->{model};
}

## Utility methods.

# The alarm commands, shared by the devices with an alarm pin.  The command is
# Alarm, or Auto on EZO-HUM devices.  $enable is the value that enables the
# alarm, and $maximum the largest tolerance, if the device has one.
sub _alarm {
  my $self = shift;
  my ($command, $enable, $maximum, $setpoint, $tolerance) = @_;
  if (defined $setpoint) {
    # Check every setting before sending any of them.
    my @settings;
    if (lc $setpoint eq 'off') {
      push @settings, "en,0";
    }
    else {
      die "Invalid alarm set point $setpoint"
        unless ($self->_is_number ($setpoint));
      push @settings, $setpoint;
      if (defined $tolerance) {
        die "Invalid alarm tolerance $tolerance" unless (
          $self->_is_number ($tolerance) and $tolerance >= 0 and
          (not defined $maximum or $tolerance <= $maximum)
        );
        push @settings, "tol," . $tolerance;
      }
      push @settings, "en," . $enable;
    }
    foreach my $setting (@settings) {
      $self->_sendCommand ($command . "," . $setting);
      # Give the device a moment to respond.
      usleep 300000;
      $self->_getResponse;
    }
  }
  # Return the settings: the set point, the tolerance, and whether the alarm is
  # enabled.
  $self->_sendCommand ($command . ",?");
  # Give the device a moment to respond.
  usleep 300000;
  my $response = $self->_getResponse;
  # The datasheets show the reply as "?,alarm,..." rather than "?alarm,...".
  $response =~ s/^\?,/?/;
  my ($label, @values) = split /,/, $response;
  die "Invalid response from device" unless (uc $label eq "?" . uc $command);
  return @values;
}

# The calibration export command, shared by the devices that have it.
sub _calibrationExport {
  my $self = shift;
  $self->_require_firmware ("2.10");
  # Ask for the number of strings and the number of characters in them.
  $self->_sendCommand ("Export,?");
  # Give the device a moment to respond.
  usleep 300000;
  my ($e, $count, $length) = split /,/, $self->_getResponse;
  die "Invalid response from device"
    unless (uc $e eq "?EXPORT" and defined $length);
  # The strings hold up to 12 characters each, but the devices count one
  # string too many when the length is a multiple of 12, so read strings
  # until the device is done rather than counting them.
  my @calibration;
  while (1) {
    $self->_sendCommand ("Export");
    # Give the device a moment to respond.
    usleep 300000;
    my $response = $self->_getResponse;
    last if (uc $response eq "*DONE");
    push @calibration, $response;
    die "Error exporting calibration" if (@calibration > $count);
  }
  my $total = 0;
  $total += length $_ foreach (@calibration);
  die "Invalid calibration" unless ($total == $length);
  return @calibration;
}

# The calibration import command, shared by the devices that have it.
sub _calibrationImport {
  my $self = shift;
  my @calibration = @_;
  $self->_require_firmware ("2.10");
  die "No calibration to import" unless (@calibration);
  foreach my $string (@calibration) {
    die "Invalid calibration string $string"
      unless ($string =~ /^[0-9A-F]{1,12}\z/i);
  }
  for my $i (0 .. $#calibration) {
    $self->_sendCommand ("Import," . $calibration[$i]);
    # Give the device a moment to respond.
    usleep 300000;
    # After the last string, the device reboots to load the calibration.  The
    # datasheet shows it replying *Pending to that string, but firmware 2.14
    # replies with nothing, as it does to the others.
    my $response = uc $self->_getResponse;
    die "Error importing calibration" unless (
      $response eq "" or ($i == $#calibration and $response eq "*PENDING")
    );
  }
  # Give the device a moment to start rebooting, then wait for it to answer.
  usleep 1000000;
  my $start = time;
  until (eval { $self->_getInformation; 1 }) {
    die "Error: Device did not return after importing the calibration"
      if (time - $start > 5);
    usleep 100000;
  }
  # A device that rejects the import reboots without it, so check that the
  # device now has the calibration.
  my @imported = $self->_calibrationExport;
  die "Calibration import was rejected by the device"
    unless (uc join (",", @imported) eq uc join (",", @calibration));
  return 1;
}

# The parameters enabled in the readings, asking the device for them only if
# they aren't known yet.
sub _enabledOptions {
  my $self = shift;
  $self->options unless (defined $self->{options});
  return @{$self->{options}};
}

sub _getInformation {
  my $self = shift;
  $self->_sendCommand ("I");
  # Give the device a moment to respond.
  usleep 300000;
  my ($i, $model, $firmware) = split /,/, $self->_getResponse;
  $model = uc $model;
  die "Invalid response from device" unless (uc $i eq "?I");
  die "Unsupported device $model" unless (defined SUPPORTED_DEVICES->{$model});
  return ($model, $firmware);
}

sub _getResponse {
  my $self = shift;
  my @response = $self->_readResponse;
  # Get the device response code, wait for it to not be busy.
  my $code = shift @response;
  my $start = time;
  while ($code == EZO_RESPONSE_BUSY) {
    die "Error: Timed out waiting for the device to respond"
      if (time - $start > EZO_RESPONSE_TIMEOUT);
    usleep 1000;
    @response = $self->_readResponse;
    $code = shift @response;
  }
  # Check for syntax error in the command.
  die "Syntax error" if ($code == EZO_RESPONSE_ERROR);
  # Every caller expects a reply, so having no data is an error.
  die "Error: No response from device" if ($code == EZO_RESPONSE_NO_DATA);
  die sprintf "Error: Unknown response code %d from device", $code
    unless ($code == EZO_RESPONSE_SUCCESS);
  my $response = '';
  foreach my $byte (@response) {
    last if ($byte == 0x00);
    $response .= pack 'C*', $byte;
  }
  return $response;
}

sub _is_number {
  my $self = shift;
  my ($value) = @_;
  # An optional minus sign and at least one digit, with an optional decimal
  # point.
  return defined $value && $value =~ /^-?(?:\d+\.?\d*|\.\d+)\z/;
}

# The output parameter command, shared by the devices that can choose what
# their readings include.  $valid lists the parameters of the device.
sub _options {
  my $self = shift;
  my ($valid, $param, $value) = @_;
  if (defined $param && defined $value) {
    $param = uc $param;
    die "Invalid parameter '$param'\n" unless (grep { $_ eq $param } @$valid);
    die "Invalid parameter value" unless ($value eq '0' or $value eq '1');
    $self->_sendCommand ("O," . $param . "," . $value);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
    # The device decides the order of the parameters in its readings, so ask
    # it for them again when they are next needed.
    delete $self->{options};
    return ($param);
  }
  $self->_sendCommand ("O,?");
  # Give the device a moment to respond.
  usleep 300000;
  my $response = $self->_getResponse;
  # The RGB datasheet shows the reply as "?,O,..." rather than "?O,...".
  $response =~ s/^\?,/?/;
  (my $o, $param) = split /,/, $response, 2;
  die "Invalid response from device" unless (uc $o eq "?O");
  # Remember the parameters, so measure only asks the device for them once.
  $self->{options} = [split ",", uc ($param // '')];
  return @{$self->{options}};
}

sub _readResponse {
  my $self = shift;
  # Use a plain I2C read, as Atlas Scientific's sample code does. An SMBus
  # block read returns at most 32 bytes, and writes a register byte first.
  my $count = sysread $self->{io}, my $buffer, EZO_RESPONSE_LENGTH;
  die "Error: Unable to read from device: $!" unless (defined $count);
  return unpack 'C*', $buffer;
}

sub _sendCommand {
  my $self = shift;
  my ($command) = @_;
  # Send the command with a plain I2C write, as Atlas Scientific's sample code
  # does. An SMBus block write sends at most 32 bytes.
  my $count = syswrite $self->{io}, $command;
  die "Error: Unable to send command $command to device: $!"
    unless (defined $count);
}

sub _require_firmware {
  my $self = shift;
  my ($version) = @_;
  die "Feature not available on firmware < $version for " . $self->{model}
    if ($self->_test_version ($version));
}

# Take a reading, waiting the given delay in microseconds.  If a temperature
# is given, the devices that support temperature compensation set it first.
sub _takeReading {
  my $self = shift;
  my ($delay, $temperature) = @_;
  if (defined $temperature) {
    die "Invalid temperature $temperature"
      unless ($self->_is_number ($temperature));
    $self->_sendCommand ("RT," . $temperature);
    # Setting the temperature and taking a reading takes 900ms on every device.
    usleep 900000;
  }
  else {
    $self->_sendCommand ('R');
    usleep $delay;
  }
  return $self->_getResponse;
}

# The temperature compensation command, shared by the devices that support it.
sub _temperatureCompensation {
  my $self = shift;
  my ($temperature) = @_;
  if (defined $temperature) {
    die "Invalid temperature $temperature"
      unless ($self->_is_number ($temperature));
    $self->_sendCommand ("T," . $temperature);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("T,?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $t, $temperature) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $t eq "?T");
  }
  return $temperature;
}

sub _test_version {
  my $self = shift;
  my ($version) = @_;
  return version->parse ($self->{firmware}) < version->parse ($version);
}

1;
