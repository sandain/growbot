package Device::AtlasScientific::EZO_PH;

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
  die "Invalid calibration point" unless (
    defined $arg and
    uc $arg eq 'LOW' or uc $arg eq 'MID' or uc $arg eq 'HIGH'
  );
  # Make sure value is a valid number.
  die "Invalid calibration pH: " . ($value // 'none')
    unless ($self->_is_number ($value));
  # Send the calibration command with the provided pH.
  $self->_sendCommand ("Cal," . $arg . "," . $value);
  # Give the device a moment to respond.
  usleep 900000;
  $self->_getResponse;
  # Return indicating that the device is calibrated.
  return 1;
}

sub calibrationExport {
  my $self = shift;
   # Make sure the firmware supports this feature on this device.
  $self->_require_firmware ("2.10");
  # First ask for the calibration string info.
  $self->_sendCommand ("Export,?");
  # Give the device a moment to respond.
  usleep 300000;
  my ($e, $num, $bytes) = split /,/, $self->_getResponse;
  # The number of calibration strings is off by one when the number of bytes is
  # divisible by 12.
  $num -- if ($bytes % 12 == 0);
  die "Invalid response from device" unless (uc $e eq "?EXPORT");
  # Ask for each calibration string.
  my @calibration;
  for (my $i = 0; $i < $num; $i ++) {
    $self->_sendCommand ("Export");
    # Give the device a moment to respond.
    usleep 300000;
    my $response = $self->_getResponse;
    push @calibration, $response;
  }
  $self->_sendCommand ("Export");
  # Give the device a moment to respond.
  usleep 300000;
  die "Error exporting calibration" unless (uc $self->_getResponse eq "*DONE");
  my $b = eval join '+', map { length $_ } @calibration;
  die "Invalid calibration" unless ($bytes == $b);
  return @calibration;
}

sub calibrationImport {
  my $self = shift;
  my @calibration = @_;
  # Make sure the firmware supports this feature on this device.
  $self->_require_firmware ("2.10");
  # Import the calibration.
  foreach my $cal (@calibration) {
    $self->_sendCommand ("Import," . $cal);
    # Give the device a moment to respond.
    usleep 300000;
  }
  # Give the device a moment to reboot.
  usleep 1000000;
}

sub extendedScale {
  my $self = shift;
  my ($extended) = @_;
  # Make sure the firmware supports this feature on this device.
  $self->_require_firmware ("2.14");
  if (defined $extended) {
    die "Invalid extended scale option $extended"
      unless ($extended eq '0' || $extended eq '1');
    $self->_sendCommand ("pHext," . $extended);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("pHext,?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $p, $extended) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $p eq "?PHEXT");
  }
  # Remember the setting, so measure doesn't need to ask the device.
  $self->{extended} = $extended;
  return $extended;
}

sub factoryReset {
  my $self = shift;
  my $command = "Factory";
  # Some firmware versions call this command X.
  $command = "X" if ($self->_test_version ("1.07"));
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
  $self->_require_firmware ("2.12") if (defined $temperature);
  my @response = split ",", $self->_takeReading (900000, $temperature);
  # The range depends on the extended pH scale, which only firmware 2.14 and
  # later has.  Ask the device for the setting only if it isn't known yet.
  my $extended = 0;
  unless ($self->_test_version ("2.14")) {
    $self->extendedScale unless (defined $self->{extended});
    $extended = $self->{extended};
  }
  # Format the measurement.
  my $measure = {};
  $measure->{ph} = {
    value   => $response[0],
    unit    => "pH",
    minimum => $extended ? -1.6 : 0.001,
    maximum => $extended ? 15.6 : 14.000
  };
  return $measure;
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

sub slope {
  my $self = shift;
  $self->_sendCommand ("Slope,?");
  # Give the device a moment to respond.
  usleep 300000;
  my ($s, $acid, $base, $offset) = split /,\s*/, $self->_getResponse;
  die "Invalid response from device" unless (uc $s eq "?SLOPE");
  # Firmware before 2.13 does not report the offset.
  return ($acid, $base, $offset);
}

sub temperatureCompensation {
  my $self = shift;
  return $self->_temperatureCompensation (@_);
}

1;