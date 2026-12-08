package Device::AtlasScientific::EZO_RGB;

use strict;
use warnings;
use utf8;
use v5.14;
use Time::HiRes qw(usleep);

use parent 'Device::AtlasScientific';

sub calibration {
  my $self = shift;
  my ($arg, $value) = @_;
  # Send the calibration command.
  $self->_sendCommand ("Cal");
  # Give the device a moment to respond.
  usleep 300000;
  $self->_getResponse;
  # Return indicating that the device is calibrated.
  return 1;
}

sub ledIndicator {
  my $self = shift;
  my ($led) = @_;
  # On the RGB, L sets the brightness of the target LED; iL is the indicator.
  my $command = "iL";
  if (defined $led) {
    die "Invalid LED option $led" unless ($led == 0 || $led == 1);
    $self->_sendCommand ($command . "," . $led);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ($command . ",?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $l, $led) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $l eq "?IL");
  }
  return $led;
}

sub measure {
  my $self = shift;
  $self->_sendCommand ('R');
  usleep 600000;
  my $response = $self->_getResponse;
  die "No output parameters are enabled" if (lc $response eq 'no output');
  # A color match appends "*M" to the reading.  Color matching isn't
  # supported yet, so drop it.
  $response =~ s/,?\*M\z//i;
  # The reading holds whichever parameters are enabled: RGB as three
  # numbers, lux after a "Lux" label, and CIE after an "xyY" label.
  my @fields = split ",", $response;
  my $measure = {};
  my @rgb;
  while (@fields) {
    my $field = shift @fields;
    if (uc $field eq 'LUX') {
      $measure->{lux} = {
        value => shift @fields,
        unit  => "lux",
        minimum => 0,
        maximum => 65535
      };
    }
    elsif (uc $field eq 'XYY') {
      my ($x, $y, $luminance) = splice @fields, 0, 3;
      $measure->{cie_x} = {
        value => $x,
        unit  => "",
        minimum => 0,
        maximum => 1
      };
      $measure->{cie_y} = {
        value => $y,
        unit  => "",
        minimum => 0,
        maximum => 1
      };
      $measure->{cie_luminance} = {
        value => $luminance,
        unit  => "",
        minimum => 0,
        maximum => 65535
      };
    }
    else {
      push @rgb, $field;
    }
  }
  if (@rgb) {
    die "Invalid reading from device: $response" unless (
      @rgb == 3 and not grep { not /^\d+\z/ } @rgb
    );
    my @colors = qw (red green blue);
    for my $i (0 .. 2) {
      $measure->{$colors[$i]} = {
        value => $rgb[$i],
        unit  => "",
        minimum => 0,
        maximum => 255
      };
    }
  }
  return $measure;
}

sub options {
  my $self = shift;
  my ($param, $value) = @_;
  if (defined $param && defined $value) {
    $param = uc $param;
    # Validate parameter usage by model.
    die "Invalid parameter '$param'\n" unless ($param eq 'RGB' or $param eq 'LUX' or $param eq 'CIE');
    die "Invalid parameter value" unless ($value == 0 or $value == 1);
    $self->_sendCommand ("O," . $param . "," . $value);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("O,?");
    # Give the device a moment to respond.
    usleep 300000;
    my $response = $self->_getResponse;
    # The datasheet shows the reply as "?,O,..." rather than "?O,...".
    $response =~ s/^\?,/?/;
    (my $o, $param) = split /,/, $response, 2;
    die "Invalid response from device" unless (uc $o eq "?O");
  }
  return split ",", uc $param;
}

1;