=encoding utf8

=head1 NAME

Device::lm_sensors - Driver for sensors supported by lm-sensors.

=head1 SYNOPSIS

  use strict;
  use warnings;
  use utf8;
  use v5.14;

  use Device::lm_sensors;

  # Setup lm-sensors to read the CPU temperature on a Raspberry Pi.
  my $chip = 'cpu_thermal-virtual-0';
  my $device = 'temp1';
  my $value = 'temp1_input';
  my $type = 'temperature';
  my $unit = '°C';
  my ($min, $max) = (0, 85);
  my $cpu_temp = Device::lm_sensors->new (
    $chip, $device, $value, $type, $unit, $min, $max
  );

  # Measure and print the CPU temperature.
  my $measure = $cpu_temp->measure;
  printf "CPU temperature: %s %s\n",
    $measure->{temperature}{value}, $measure->{temperature}{unit};

  # Close the device.
  $cpu_temp->close;

=head1 DESCRIPTION

Device::lm_sensors is a driver for sensors supported by lm-sensors.

=head2 Methods

=over 12

=item C<new>

Returns a new Device::lm_sensors object. Requires the chip, device, and value
names that lm-sensors gives the measurement in its JSON output (sensors -j),
the type and unit to report it as, and its minimum and maximum.

=item C<close>

Closes input/output to the device.

=item C<measure>

Get a measurement from the device.

=back

=head1 DEPENDENCIES

Device::lm_sensors requires Perl version 5.14 or later, lm-sensors version
3.6.0 or later, and Mojo::JSON (or any other JSON::XS compatible parser).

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

package Device::lm_sensors;

use strict;
use warnings;
use utf8;
use version;
use v5.14;
use Mojo::JSON qw(decode_json);

my $DEFAULT_BIN = '/usr/bin/sensors';
my $MIN_VERSION = '3.6.0';

# Private methods. Defined below.
my $_run;

sub new {
  my $class = shift;
  die "Usage: $class->new (chip, device, value, type, unit, min, max)" unless (@_ == 7);
  my ($chip, $device, $value, $type, $unit, $min, $max) = @_;
  # Make sure we can find the lm-sensors program, in the PATH or where it is
  # usually installed.
  my ($bin) = grep { -f $_ && -x $_ } map { "$_/sensors" } split /:/, $ENV{PATH} // '';
  $bin //= $DEFAULT_BIN;
  die "Error: Unable to find lm-sensors" unless (-x $bin);
  # Bless ourselves with our class.
  my $self = bless {
    chip   => $chip,
    device => $device,
    value  => $value,
    type   => $type,
    unit   => $unit,
    bin    => $bin,
    min    => $min,
    max    => $max
  }, $class;
  # Make sure lm-sensors is recent enough.  It reports its version as
  # "sensors version 3.6.0 with libsensors version 3.6.0".
  my ($version) = $self->$_run ('-v') =~ /^sensors version (\d+(?:\.\d+)*)/;
  die "Error: Unable to find the version of lm-sensors" unless (defined $version);
  die "Error: lm-sensors version $version is too old, $MIN_VERSION is required."
    unless (version->parse ($version) >= version->parse ($MIN_VERSION));
  return $self;
}

sub close {
  my $self = shift;
}

sub measure {
  my $self = shift;
  my $sensors = $self->$_run ($self->{chip}, '-A', '-j');
  my $json = eval { decode_json $sensors };
  die "Error: Unable to read the output of lm-sensors: $@"
    unless (ref $json eq 'HASH');
  # Make sure the chip, device, and value are found.
  unless (defined $json->{$self->{chip}}) {
    die "Error: Chip not found " . $self->{chip};
  }
  unless (defined $json->{$self->{chip}}->{$self->{device}}) {
    die "Error: Device not found " . $self->{device};
  }
  unless (defined $json->{$self->{chip}}->{$self->{device}}->{$self->{value}}) {
    die "Error: Value not found " . $self->{value};
  }
  # Return the measured value.
  my $measure;
  $measure->{$self->{type}} = {
    value => $json->{$self->{chip}}->{$self->{device}}->{$self->{value}},
    unit => $self->{unit},
    minimum => $self->{min},
    maximum => $self->{max},
  };
  return $measure;
}

## Private methods.

# Run lm-sensors with the given arguments and return its output.  Run it
# without a shell, so the arguments need no quoting, and leave its error
# messages on STDERR, where they reach the log.
$_run = sub {
  my $self = shift;
  my @args = @_;
  open my $fh, '-|', $self->{bin}, @args
    or die "Error: Unable to run lm-sensors: $!";
  my $output = do { local $/; <$fh> };
  # This package has its own close method, so name the built in one.
  CORE::close ($fh);
  die sprintf "Error: lm-sensors %s exited with status %d", join (' ', @args), $? >> 8
    if ($?);
  return $output // '';
};

1;
