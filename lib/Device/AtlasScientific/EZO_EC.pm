package Device::AtlasScientific::EZO_EC;

use strict;
use warnings;
use utf8;
use v5.14;
use Time::HiRes qw(usleep);

use parent 'Device::AtlasScientific';

sub calibration {
  my $self = shift;
  my ($arg, $value) = @_;
  # If no argument was provided, check if the device is calibrated.
  if (not defined $arg) {
    # Check if the device is calibrated.
    $self->_sendCommand ("Cal,?");
    # Give the device a moment to respond.
    usleep 300000;
    my ($c, $num) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $c eq "?CAL");
    # Return with the current state of calibration.
    return $num;
  }
  # Handle the clear calibration option.
  if (uc $arg eq "CLEAR") {
    # Send the clear command.
    $self->_sendCommand ("Cal,clear");
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
    # Return indicating that the device is not calibrated.
    return 0;
  }
  # Single, then a value, is the same as the value alone.
  if (uc $arg eq 'SINGLE') {
    die "Invalid calibration value: " . ($value // 'none')
      unless ($self->_is_number ($value));
    $arg = $value;
  }
  die "Invalid calibration point: $arg" unless (
    defined $arg and
    uc $arg eq 'LOW' or uc $arg eq 'HIGH' or uc $arg eq 'DRY' or
    $self->_is_number ($arg)
  );
  die "Invalid calibration value: " . ($value // 'none') if (
    (uc $arg eq 'LOW' or uc $arg eq 'HIGH') and
    not $self->_is_number ($value)
  );
  # Send the desired calibration command.
  $self->_sendCommand ("Cal,dry") if (uc $arg eq 'DRY');
  $self->_sendCommand ("Cal,low," . $value) if (uc $arg eq 'LOW');
  $self->_sendCommand ("Cal,high," . $value) if (uc $arg eq 'HIGH');
  $self->_sendCommand ("Cal," . $arg) if ($self->_is_number ($arg));
  # Give the device a moment to respond.
  usleep 600000;
  $self->_getResponse;
  # Return indicating that the device is calibrated.
  return 1;
}

sub calibrationExport {
  my $self = shift;
  return $self->_calibrationExport;
}

sub calibrationImport {
  my $self = shift;
  return $self->_calibrationImport (@_);
}

sub factoryReset {
  my $self = shift;
  my $command = "Factory";
  # Some firmware versions call this command X.
  $command = "X" if ($self->_test_version ("1.08"));
  # Send the factory reset command.
  $self->_sendCommand ($command);
  # Give the device a moment to reboot.
  usleep 1000000;
}

sub find {
  my $self = shift;
  # Make sure the firmware supports this feature on this device.
  $self->_require_firmware ("2.10");
  # Send the find command.
  $self->_sendCommand ("Find");
  # Give the device a moment to respond.
  usleep 300000;
  $self->_getResponse;
}

sub measure {
  my $self = shift;
  my ($temperature) = @_;
  # Make sure the firmware supports a reading at a given temperature.
  $self->_require_firmware ("2.13") if (defined $temperature);
  my @response = split ",", $self->_takeReading (600000, $temperature);
  # Read the device options.
  my @options = $self->_enabledOptions;
  # Format the measurement.
  my $measure = {};
  for (my $i = 0; $i < @options; $i ++) {
    $measure->{conductivity} = {
      value => $response[$i],
      unit  => "μS/cm",
      minimum => 0.07,
      maximum => 500000
    } if ($options[$i] eq 'EC');
    $measure->{total_dissolved_solids} = {
      value => $response[$i],
      unit  => "ppm",
      minimum => 0,
      maximum => 500000
    } if ($options[$i] eq 'TDS');
    $measure->{salinity} = {
      value => $response[$i],
      unit  => "PSU",
      minimum => 0.00,
      maximum => 42.00
    } if ($options[$i] eq 'S');
    $measure->{specific_gravity} = {
      value => $response[$i],
      unit  => "",
      minimum => 1.00,
      maximum =>1.300
    } if ($options[$i] eq 'SG');
  }
  return $measure;
}

sub options {
  my $self = shift;
  return $self->_options (['EC', 'TDS', 'S', 'SG'], @_);
}

sub plock {
  my $self = shift;
  my ($plock) = @_;
  # Make sure the firmware supports this feature on this device.
  $self->_require_firmware ("1.95");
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

sub probeType {
  my $self = shift;
  my ($k) = @_;
  if (defined $k) {
    die "Invalid probe K value $k"
      unless ($self->_is_number ($k) && $k >= 0.01 && $k <= 10.2);
    $self->_sendCommand ("K," . $k);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("K,?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $p, $k) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $p eq "?K");
  }
  return $k;
}

sub tdsConversionFactor {
  my $self = shift;
  my ($factor) = @_;
  if (defined $factor) {
    die "Invalid TDS conversion factor $factor" unless (
      $self->_is_number ($factor) && $factor >= 0.01 && $factor <= 1.00
    );
    $self->_sendCommand ("TDS," . $factor);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("TDS,?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $t, $factor) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $t eq "?TDS");
  }
  return $factor;
}

sub temperatureCompensation {
  my $self = shift;
  return $self->_temperatureCompensation (@_);
}

1;