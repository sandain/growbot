package Device::I2C;

# A stand-in for Device::I2C, so the drivers can be tested without hardware.
# Tests add fake devices at addresses with add; the drivers then talk to
# them through the same calls they use on a real bus.  While this module is
# loaded, usleep returns at once, so the tests don't wait for readings.

use strict;
use warnings;
use Symbol qw (gensym);
use Time::HiRes ();

BEGIN {
  no warnings qw (redefine prototype);
  *Time::HiRes::usleep = sub { 0 };
}

# The fake devices, by address.
my %DEVICES;

sub add {
  my ($class, $address, $device) = @_;
  $DEVICES{$address} = $device;
  return $device;
}

sub clear {
  %DEVICES = ();
}

sub new {
  my ($class, $path, $mode) = @_;
  # sysread and syswrite on the handle reach the selected device through the
  # tie, and the method calls through the blessing.
  my $fh = gensym;
  tie *$fh, 'Device::I2C::Handle';
  return bless $fh, $class;
}

sub checkDevice {
  my ($self, $address) = @_;
  return defined $DEVICES{$address} ? 1 : 0;
}

sub selectDevice {
  my ($self, $address) = @_;
  (tied *$self)->{device} = $DEVICES{$address};
  return 1;
}

sub readByteData {
  my ($self, $register) = @_;
  return (tied *$self)->{device}->readByteData ($register);
}

sub writeByteData {
  my ($self, $register, $value) = @_;
  return (tied *$self)->{device}->writeByteData ($register, $value);
}

sub close {
  my ($self) = @_;
  return 1;
}

package Device::I2C::Handle;

sub TIEHANDLE {
  my ($class) = @_;
  return bless { device => undef }, $class;
}

sub WRITE {
  my ($self, $buffer, $length, $offset) = @_;
  my $bytes = substr $buffer, $offset // 0, $length // length $buffer;
  $self->{device}->write ($bytes);
  return length $bytes;
}

sub READ {
  my ($self, undef, $length, $offset) = @_;
  my $bytes = $self->{device}->read ($length);
  # Like sysread, accept an undefined buffer.
  $_[1] //= '';
  substr ($_[1], $offset // 0) = $bytes;
  return length $bytes;
}

sub CLOSE { 1 }

1;
