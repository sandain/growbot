package Device::AtlasScientific::EZO_FLO;

use strict;
use warnings;
use utf8;
use v5.14;
use Time::HiRes qw(usleep);

use parent 'Device::AtlasScientific';

# The flow meter types, by the inside diameter of the pipe in inches.
my @FLOW_METER_TYPES = ('1/4', '3/8', '1/2', '3/4');

# The on-board resistors on the pulse lead, in kilohms: positive values are
# pull-up resistors, negative values pull-down resistors, and 0 is none.
my @PULL_RESISTORS = (-100, -10, -1, 0, 1, 10, 100);

# The volume units of the conversion factors the datasheet gives as examples.
# Readings with other factors are labeled with the factor.
my %VOLUME_UNITS = (1 => 'L', 1000 => 'mL', 0.264 => 'gal');

sub conversionFactor {
  my $self = shift;
  my ($factor) = @_;
  if (defined $factor) {
    die "Invalid conversion factor $factor" unless (
      $self->_is_number ($factor) and $factor >= 0.001 and $factor <= 1000000
    );
    $self->_sendCommand ("CF," . $factor);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("CF,?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $cf, $factor) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $cf eq "?CF");
  }
  # Remember the factor, so measure knows the unit of the readings.
  $self->{conversionFactor} = $factor;
  return $factor;
}

sub flowMeterType {
  my $self = shift;
  my ($type) = @_;
  if (defined $type) {
    die "Invalid flow meter type $type" unless (grep { $_ eq $type } @FLOW_METER_TYPES);
    $self->_sendCommand ("Set," . $type);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("Set,?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $s, $type) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $s eq "?SET" and defined $type);
    # The reply is a type, 0 for no flow meter, or custom for K values.  The
    # UART datasheet shows an inch mark after the type, so drop it.
    $type =~ s/"\z//;
    $type = lc $type;
  }
  return $type;
}

sub flowRateUnit {
  my $self = shift;
  my ($unit) = @_;
  if (defined $unit) {
    $unit = lc $unit;
    die "Invalid unit option $unit" unless (
      $unit eq 's' or
      $unit eq 'm' or
      $unit eq 'h'
    );
    $self->_sendCommand ("Frp," . $unit);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("Frp,?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $frp, $unit) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $frp eq "?FRP");
  }
  # Remember the unit, so measure doesn't need to ask the device for it.
  $self->{flowRateUnit} = lc $unit;
  return lc $unit;
}

sub kValues {
  my $self = shift;
  my ($volume, $pulses) = @_;
  if (defined $volume and lc $volume eq 'clear') {
    $self->_sendCommand ("K,clear");
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
    return ();
  }
  if (defined $volume) {
    # A volume per number of pulses, or a flow rate at a pulse rate in Hz for
    # flow meters with many K values.
    die "Invalid K value $volume,"  . ($pulses // '') unless (
      $self->_is_number ($volume) and $self->_is_number ($pulses)
    );
    $self->_sendCommand ("K," . $volume . "," . $pulses);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
    return [$volume, $pulses];
  }
  # Ask for the number of K values, then for each of them.
  $self->_sendCommand ("K,?");
  # Give the device a moment to respond.
  usleep 300000;
  my ($k, $count) = split /,/, $self->_getResponse;
  die "Invalid response from device" unless (uc $k eq "?K" and $count =~ /^\d+\z/);
  my @values;
  for my $n (1 .. $count) {
    $self->_sendCommand ("K," . $n);
    # Give the device a moment to respond.
    usleep 300000;
    my ($kn, @value) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $kn eq "?$n:K" and @value == 2);
    push @values, \@value;
  }
  return @values;
}

sub measure {
  my $self = shift;
  $self->_sendCommand ('R');
  usleep 300000;
  my @response = split ",", $self->_getResponse;
  # Read the device options.
  my @options = $self->options;
  # The readings are in liters times the conversion factor.  Ask the device
  # for the factor, and for the flow rate unit, only if they aren't known yet.
  $self->conversionFactor unless (defined $self->{conversionFactor});
  # Adding 0 turns a reply such as 1.00 into 1.
  my $factor = $self->{conversionFactor} + 0;
  my $volume = $VOLUME_UNITS{$factor} // "L×$factor";
  # Format the measurement.
  my $measure = {};
  for (my $i = 0; $i < @options; $i ++) {
    $measure->{total_volume} = {
      value => $response[$i],
      unit  => $volume,
      minimum => 0,
      maximum => 100000 * $factor
    } if ($options[$i] eq 'TV');
    if ($options[$i] eq 'FR') {
      $self->flowRateUnit unless (defined $self->{flowRateUnit});
      $measure->{flow_rate} = {
        value => $response[$i],
        unit  => $volume . "/" . $self->{flowRateUnit},
        minimum => 0,
        maximum => 1000 * $factor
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
    die "Invalid parameter '$param'\n" unless ($param eq 'TV' or $param eq 'FR');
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
    (my $o, $param) = split /,/, $self->_getResponse, 2;
    die "Invalid response from device" unless (uc $o eq "?O");
  }
  return split ",", uc $param;
}

sub pullResistor {
  my $self = shift;
  my ($resistor) = @_;
  if (defined $resistor) {
    die "Invalid pull resistor $resistor" unless (
      grep { $_ eq $resistor } @PULL_RESISTORS
    );
    $self->_sendCommand ("P," . $resistor);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("P,?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $p, $resistor) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $p eq "?P");
  }
  return $resistor;
}

sub timeBase {
  my $self = shift;
  my ($unit) = @_;
  if (defined $unit) {
    $unit = lc $unit;
    die "Invalid time base $unit" unless (
      $unit eq 's' or
      $unit eq 'm' or
      $unit eq 'h'
    );
    $self->_sendCommand ("Vp," . $unit);
    # Give the device a moment to respond.
    usleep 300000;
    $self->_getResponse;
  }
  else {
    $self->_sendCommand ("Vp,?");
    # Give the device a moment to respond.
    usleep 300000;
    (my $vp, $unit) = split /,/, $self->_getResponse;
    die "Invalid response from device" unless (uc $vp eq "?VP" and defined $unit);
  }
  return lc $unit;
}

sub totalVolumeClear {
  my $self = shift;
  $self->_sendCommand ("Clear");
  # Give the device a moment to respond.
  usleep 300000;
  $self->_getResponse;
}

1;