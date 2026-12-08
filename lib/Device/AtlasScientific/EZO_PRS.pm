package Device::AtlasScientific::EZO_PRS;

use strict;
use warnings;
use utf8;
use v5.14;
use Time::HiRes qw(usleep);

use parent 'Device::AtlasScientific';

# The pressure units, as the device names them, and the maximum reading in
# each.  Keyed by the lowercase name, since the device's replies may differ
# in case.
my %UNITS = (
  psi   => { name => 'psi',   maximum => 50.000 },
  atm   => { name => 'atm',   maximum => 3.402 },
  bar   => { name => 'bar',   maximum => 3.447 },
  kpa   => { name => 'kPa',   maximum => 344.738 },
  inh2o => { name => 'inh2o', maximum => 1385.38 },
  cmh2o => { name => 'cmh2o', maximum => 3515.34 }
);

sub measure {
  my $self = shift;
  $self->_sendCommand ('R');
  usleep 900000;
  my @response = split ",", $self->_getResponse;
  # The reading includes the unit if the unit identifier is enabled,
  # otherwise ask the device for it.
  my $unit = $response[1] // $self->pressureUnit;
  my $u = $UNITS{lc $unit} or die "Unknown pressure unit $unit";
  # Format the measurement.
  my $measure = {};
  $measure->{pressure} = {
    value => $response[0],
    unit  => $u->{name},
    minimum => 0,
    maximum => $u->{maximum}
  };
  return $measure;
}

sub pressureUnit {
  my $self = shift;
  my ($unit) = @_;
  if (defined $unit) {
    # 1 or 0 adds or removes the unit identifier in the readings.
    unless ($unit eq '0' or $unit eq '1') {
      my $u = $UNITS{lc $unit} or die "Invalid unit option $unit";
      $unit = $u->{name};
    }
    $self->_sendCommand ("U," . $unit);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("U,?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $u, $unit) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $u eq "?U" and defined $unit);
    my $known = $UNITS{lc $unit} or die "Unknown pressure unit $unit";
    $unit = $known->{name};
  }
  return $unit;
}

1;