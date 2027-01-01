package FakeBosch280;

# A fake Bosch BMP280 or BME280 for the stand-in Device::I2C.  It holds the
# registers the driver uses, filled in from a chip id, calibration values and
# raw readings.  Writes are recorded, and the reset command clears the control
# and config registers as the real device does.

use strict;
use warnings;

use constant REG_CALIBRATION_0 => 0x88;
use constant REG_CHIP_ID => 0xD0;
use constant REG_RESET => 0xE0;
use constant REG_CALIBRATION_1 => 0xE1;
use constant REG_CTRL_HUM => 0xF2;
use constant REG_STATUS => 0xF3;
use constant REG_CTRL_MEAS => 0xF4;
use constant REG_CONFIG => 0xF5;
use constant REG_DATA => 0xF7;
use constant CMD_RESET => 0xB6;

# The temperature and pressure example from the BMP280 datasheet: these give
# 25.08 °C and 100653.27 Pa.
use constant DATASHEET_CALIBRATION => {
  T1 => 27504, T2 => 26435, T3 => -1000,
  P1 => 36477, P2 => -10685, P3 => 3024, P4 => 2855, P5 => 140, P6 => -7,
  P7 => 15500, P8 => -14600, P9 => 6000
};
use constant DATASHEET_ADC => { temperature => 519888, pressure => 415148 };

# Humidity calibration values typical of a BME280.
use constant HUMIDITY_CALIBRATION => {
  H1 => 75, H2 => 362, H3 => 0, H4 => 313, H5 => 50, H6 => 30
};

# new (id => 0x60, calibration => {...}, adc => {...})
sub new {
  my ($class, %options) = @_;
  my $self = bless {
    registers => {},
    writes => [],
    status => 0,
    pointer => 0
  }, $class;
  $self->{registers}{+REG_CHIP_ID} = $options{id} // 0x60;
  $self->calibration ($options{calibration}) if (defined $options{calibration});
  $self->adc ($options{adc}) if (defined $options{adc});
  return $self;
}

# Store calibration values in the registers, as the device lays them out.
sub calibration {
  my ($self, $calibration) = @_;
  my $r = $self->{registers};
  my @shorts = qw (T1 T2 T3 P1 P2 P3 P4 P5 P6 P7 P8 P9);
  for my $i (0 .. $#shorts) {
    my $value = ($calibration->{$shorts[$i]} // 0) & 0xFFFF;
    $r->{REG_CALIBRATION_0 + 2 * $i} = $value & 0xFF;
    $r->{REG_CALIBRATION_0 + 2 * $i + 1} = $value >> 8;
  }
  return unless (defined $calibration->{H1});
  my $c = REG_CALIBRATION_1;
  my $h2 = $calibration->{H2} & 0xFFFF;
  my $h4 = $calibration->{H4} & 0xFFF;
  my $h5 = $calibration->{H5} & 0xFFF;
  $r->{0xA1} = $calibration->{H1};
  $r->{$c} = $h2 & 0xFF;
  $r->{$c + 1} = $h2 >> 8;
  $r->{$c + 2} = $calibration->{H3};
  # H4 and H5 are 12 bits each, sharing the middle byte.
  $r->{$c + 3} = $h4 >> 4;
  $r->{$c + 4} = ($h5 & 0x0F) << 4 | ($h4 & 0x0F);
  $r->{$c + 5} = $h5 >> 4;
  $r->{$c + 6} = $calibration->{H6} & 0xFF;
}

# Store raw readings in the data registers.
sub adc {
  my ($self, $adc) = @_;
  my $r = $self->{registers};
  my @order = (
    [pressure => REG_DATA], [temperature => REG_DATA + 3]
  );
  foreach my $item (@order) {
    my ($name, $register) = @$item;
    my $value = $adc->{$name} // 0x80000;
    $r->{$register} = $value >> 12;
    $r->{$register + 1} = ($value >> 4) & 0xFF;
    $r->{$register + 2} = ($value & 0x0F) << 4;
  }
  my $humidity = $adc->{humidity} // 0x8000;
  $r->{REG_DATA + 6} = $humidity >> 8;
  $r->{REG_DATA + 7} = $humidity & 0xFF;
}

# Set or get a register directly.
sub register {
  my ($self, $register, $value) = @_;
  $self->{registers}{$register} = $value if (defined $value);
  return $self->{registers}{$register} // 0;
}

# The value the status register reads as.
sub status {
  my ($self, $status) = @_;
  $self->{status} = $status;
}

# The writes received, each as [register, value].
sub writes {
  my ($self) = @_;
  return @{$self->{writes}};
}

# The values written to one register, in order.
sub written {
  my ($self, $register) = @_;
  return map { $_->[1] } grep { $_->[0] == $register } @{$self->{writes}};
}

sub clear_writes {
  my ($self) = @_;
  $self->{writes} = [];
}

sub readByteData {
  my ($self, $register) = @_;
  return $self->{status} if ($register == REG_STATUS);
  return $self->register ($register);
}

sub writeByteData {
  my ($self, $register, $value) = @_;
  push @{$self->{writes}}, [$register, $value];
  if ($register == REG_RESET) {
    if ($value == CMD_RESET) {
      $self->{registers}{$_} = 0
        foreach (REG_CTRL_HUM, REG_CTRL_MEAS, REG_CONFIG);
    }
    return 0;
  }
  $self->{registers}{$register} = $value;
  return 0;
}

# A plain write selects the register the next read starts at.
sub write {
  my ($self, $bytes) = @_;
  $self->{pointer} = unpack 'C', $bytes;
}

# A plain read moves on to the next register with each byte.
sub read {
  my ($self, $length) = @_;
  my $bytes = '';
  for (1 .. $length) {
    $bytes .= pack 'C', $self->readByteData ($self->{pointer});
    $self->{pointer}++;
  }
  return $bytes;
}

1;
