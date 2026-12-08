package Device::AtlasScientific::EZO_HUM;

use strict;
use warnings;
use utf8;
use v5.14;
use Time::HiRes qw(usleep);

use parent 'Device::AtlasScientific';

sub alarm {
  my $self = shift;
  my ($setpoint, $tolerance, $parameter) = @_;
  # The alarm is called auto monitor on this device, and watches either the
  # humidity (enabled with 1) or the dew point (enabled with 2).
  $parameter = uc ($parameter // 'HUM');
  die "Invalid alarm parameter $parameter" unless (
    $parameter eq 'HUM' or $parameter eq 'DEW'
  );
  return $self->_alarm (
    'Auto', $parameter eq 'HUM' ? 1 : 2, undef, $setpoint, $tolerance
  );
}

sub measure {
  my $self = shift;
  $self->_sendCommand ('R');
  usleep 300000;
  my @response = split ",", $self->_getResponse;
  # Read the device options.
  my @options = $self->_enabledOptions;
  # Format the measurement.
  my $measure = {};
  for (my $i = 0; $i < @options; $i ++) {
    $measure->{humidity} = {
      value => $response[$i],
      unit  => "%",
      minimum => 0,
      maximum => 100
    } if ($options[$i] eq 'HUM');
    $measure->{temperature} = {
      value => $response[$i],
      unit  => "°C",
      minimum => -20,
      maximum => 50
    } if ($options[$i] eq 'T');
    $measure->{dew_point} = {
      value => $response[$i],
      unit  => "°C",
      minimum => -20,
      maximum => 50
    } if ($options[$i] eq 'DEW');
  }
  return $measure;
}

sub options {
  my $self = shift;
  return $self->_options (['HUM', 'T', 'DEW'], @_);
}

1;