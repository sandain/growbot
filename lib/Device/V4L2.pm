=encoding utf8

=head1 NAME

Device::V4L2 - Driver for cameras supported by V4L2.

=head1 SYNOPSIS

  use strict;
  use warnings;
  use utf8;
  use v5.10;

  use Device::V4L2;

  # Setup V4L2 to capture an image from a camera connected to a Raspberry Pi.
  my $device = '/dev/video0';
  my $pixel_format = 'MJPG';
  my $width = 1920;
  my $height = 1080;
  my $skip_frames = 60;
  my $controls = 'auto_exposure=3,white_balance_automatic=1';
  my $camera = Device::V4L2->new (
    $device, $pixel_format, $width, $height, $skip_frames, $controls
  );

  # Capture an image from the camera.
  $camera->capture ('image.jpg');

  # Close the device.
  $camera->close;

=head1 DESCRIPTION

Device::V4L2 is a driver for cameras supported by V4L2.

=head2 Methods

=over 12

=item C<new>

Returns a new Device::V4L2 object. Requires the camera's device, pixel format,
width, and height, and the number of frames to drop before the one to keep. A
camera's first frames are too bright or too dark, until its automatic exposure
settles. How many that takes depends on the camera and the light. The pixel
format has to be C<MJPG>, which most USB cameras support.

Last come the camera's controls to set before each image, as C<name=value>,
separated by commas, or an empty string for none. C<v4l2-ctl --list-ctrls-menus>
lists the controls that a camera has, and their values. They are set in order,
so a control that turns off an automatic mode goes before the value to use
instead, such as C<auto_exposure=1,exposure_time_absolute=20>.

=item C<close>

Closes the device.

=item C<capture>

Set the camera's controls, then capture an image from it, after dropping its
first frames, which may take a few seconds, and save it as a JPEG in the given
file. The image is the camera's own, with the Huffman tables that many cameras
leave out. Dies if a control can't be set, or if there is no image.

=back

=head1 DEPENDENCIES

Device::V4L2 requires Perl version 5.10 or later, File::Temp, IPC::Open3, and
v4l-utils.

=head1 FEEDBACK

=head2 Reporting Bugs

Report bugs to the GitHub issue tracker at:

L<https://github.com/sandain/growbot/issues>

=head1 AUTHOR

Jason M. Wood L<sandain@hotmail.com|mailto:sandain@hotmail.com>

=head1 COPYRIGHT AND LICENSE

  Copyright (c) 2023-2026 Jason M. Wood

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

package Device::V4L2;

use strict;
use warnings;
use utf8;
use v5.10;
use File::Temp;
use IPC::Open3;

my $DEFAULT_V4L2_CTL_BIN = '/usr/bin/v4l2-ctl';

# The Huffman tables in the JPEG standard (ITU-T T.81, Annex K.3), as a DHT
# segment: the DC and AC tables for brightness, then those for color.  Each is
# its number, how many codes there are of each length, and their values.
my $HUFFMAN_TABLES = pack 'H*', join '', qw (
  ffc401a2
  00 00010501010101010100000000000000
  000102030405060708090a0b
  10 0002010303020403050504040000017d
  01020300041105122131410613516107227114328191a1082342b1c11552d1f0
  2433627282090a161718191a25262728292a3435363738393a43444546474849
  4a535455565758595a636465666768696a737475767778797a83848586878889
  8a92939495969798999aa2a3a4a5a6a7a8a9aab2b3b4b5b6b7b8b9bac2c3c4c5
  c6c7c8c9cad2d3d4d5d6d7d8d9dae1e2e3e4e5e6e7e8e9eaf1f2f3f4f5f6f7f8
  f9fa
  01 00030101010101010101010000000000
  000102030405060708090a0b
  11 00020102040403040705040400010277
  000102031104052131061241510761711322328108144291a1b1c109233352f0
  156272d10a162434e125f11718191a262728292a35363738393a434445464748
  494a535455565758595a636465666768696a737475767778797a828384858687
  88898a92939495969798999aa2a3a4a5a6a7a8a9aab2b3b4b5b6b7b8b9bac2c3
  c4c5c6c7c8c9cad2d3d4d5d6d7d8d9dae2e3e4e5e6e7e8e9eaf2f3f4f5f6f7f8
  f9fa
);

# Private methods. Defined below.
my $_run;
my $_addHuffmanTables;

sub new {
  my $class = shift;
  die "Usage: $class->new (device, pixel_format, width, height, skip_frames, " .
    "controls)" unless (@_ == 6);
  my ($device, $pixel_format, $width, $height, $skip_frames, $controls) = @_;
  die "Error: Unsupported pixel format $pixel_format, MJPG is required"
    unless ($pixel_format eq 'MJPG');
  # Make sure we can find the v4l2-ctl program.
  my $v4l2_ctl_bin = `which v4l2-ctl || echo $DEFAULT_V4L2_CTL_BIN`;
  $v4l2_ctl_bin =~ s/[\r\n]+//g;
  die "Error: Unable to find v4l2-ctl" unless (-e $v4l2_ctl_bin);
  # Bless ourselves with our class.
  my $self = bless {
    device       => $device,
    pixel_format => $pixel_format,
    width        => $width,
    height       => $height,
    skip_frames  => $skip_frames,
    controls     => $controls,
    v4l2_ctl_bin => $v4l2_ctl_bin
  }, $class;
  return $self;
}

sub close {
  my $self = shift;
}

sub capture {
  my $self = shift;
  my ($file_name) = @_;
  # Set every time, as the camera may have lost them, or another program may
  # have changed them.  Set one by one, as a camera refuses a manual value
  # until its automatic mode is off.
  $self->$_run ('--device', $self->{device}, "--set-ctrl=$_")
    foreach (split /\s*,\s*/, $self->{controls});
  my $tmp = File::Temp->new (TEMPLATE => 'v4l2XXXXXX');
  my $fmt = sprintf "width=%s,height=%s,pixelformat=%s",
    $self->{width}, $self->{height}, $self->{pixel_format};
  my $output = $self->$_run (
    '--device', $self->{device},
    '--stream-mmap',
    "--set-fmt-video=$fmt",
    "--stream-skip=$self->{skip_frames}",
    '--stream-count=1',
    "--stream-to=$tmp"
  );
  # A camera that sends nothing may not count as an error to v4l2-ctl.
  die "Error: No image from $self->{device}: $output" unless (-s "$tmp");
  open my $in, '<:raw', "$tmp" or die "Error: Unable to read $tmp: $!";
  my $image = do { local $/; <$in> };
  CORE::close ($in);
  $image = $self->$_addHuffmanTables ($image);
  # Written whole, then renamed, so that no image is ever half written.
  open my $out, '>:raw', "$file_name.tmp"
    or die "Error: Unable to write $file_name: $!";
  print $out $image;
  CORE::close ($out) or die "Error: Unable to write $file_name: $!";
  rename "$file_name.tmp", $file_name
    or die "Error: Unable to write $file_name: $!";
}

## Private methods.

# Run v4l2-ctl with the given arguments and return its output.  Run it without
# a shell, so the arguments need no quoting.  Its error messages are read with
# its output, as it also writes its progress there, which would fill the log.
$_run = sub {
  my $self = shift;
  my @args = @_;
  my $pid = open3 (my $in, my $out, undef, $self->{v4l2_ctl_bin}, @args);
  # This package has its own close method, so name the built in one.
  CORE::close ($in);
  my $output = do { local $/; <$out> } // '';
  waitpid ($pid, 0);
  die sprintf "Error: v4l2-ctl %s exited with status %d: %s",
    join (' ', @args), $? >> 8, $output if ($?);
  return $output;
};

# Return a JPEG with the standard Huffman tables added, if it has none.  Many
# cameras leave them out of MJPG frames, and some programs can't read those.
$_addHuffmanTables = sub {
  my $self = shift;
  my ($image) = @_;
  # After the two bytes that start a JPEG come its segments, each a marker of
  # two bytes, then its length, which doesn't count the marker.
  my $position = 2;
  while ($image =~ /\A\xff\xd8/ && $position + 4 <= length $image) {
    my ($marker, $length) = unpack 'n n', substr $image, $position, 4;
    return $image if ($marker == 0xffc4);
    # The tables go before the start of the image's data.
    if ($marker == 0xffda) {
      substr $image, $position, 0, $HUFFMAN_TABLES;
      return $image;
    }
    $position += 2 + $length;
  }
  die "Error: The image from $self->{device} is not a JPEG";
};

1;
