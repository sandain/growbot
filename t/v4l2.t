use strict;
use warnings;
use utf8;
use v5.14;

use Test::More;

use File::Temp qw (tempdir);
use Device::V4L2;

# A fake v4l2-ctl, found first in the PATH.  It writes the image given in the
# environment, in hexadecimal, to its --stream-to file, prints the message
# given there as an error, exits with the status given there, and logs its
# arguments, one call per line, separated by tabs.
my $bin = tempdir (CLEANUP => 1);
my $log = "$bin/arguments.log";
open my $fh, '>', "$bin/v4l2-ctl" or die "Unable to write v4l2-ctl: $!";
print $fh <<"SCRIPT";
#!$^X
open my \$log, '>>', '$log' or die \$!;
print \$log join ("\\t", \@ARGV), "\\n";
close \$log;
my (\$file) = map { /^--stream-to=(.*)/ ? \$1 : () } \@ARGV;
if (defined \$file) {
  open my \$fh, '>:raw', \$file or die \$!;
  print \$fh pack ('H*', \$ENV{FAKE_V4L2_IMAGE});
  close \$fh;
}
print STDERR \$ENV{FAKE_V4L2_MESSAGE};
exit \$ENV{FAKE_V4L2_STATUS};
SCRIPT
close $fh;
chmod 0755, "$bin/v4l2-ctl";

# The parts of a small JPEG: its start and a segment, its Huffman tables, cut
# short, and its data and end.
my ($START, $TABLES, $DATA) = ('ffd8ffdb0004aabb', 'ffc40004ccdd',
  'ffda0004eeff112233ffd9');

local $ENV{PATH} = "$bin:$ENV{PATH}";
local $ENV{FAKE_V4L2_IMAGE} = "$START$TABLES$DATA";
local $ENV{FAKE_V4L2_MESSAGE} = '';
local $ENV{FAKE_V4L2_STATUS} = 0;

my @CAMERA = ('/dev/video0', 'MJPG', 1920, 1080, 45,
  'auto_exposure=1,exposure_time_absolute=20');

# The arguments of each call to the fake v4l2-ctl since the log was cleared.
sub calls {
  open my $fh, '<', $log or return ();
  return map { chomp; [split /\t/] } <$fh>;
}

sub clear_calls {
  unlink $log;
}

# The contents of a file, in hexadecimal.
sub read_file {
  my ($file) = @_;
  open my $fh, '<:raw', $file or return;
  local $/;
  return unpack 'H*', <$fh>;
}

subtest 'opening a camera' => sub {
  my $camera = Device::V4L2->new (@CAMERA);
  isa_ok ($camera, 'Device::V4L2');
  eval { Device::V4L2->new (@CAMERA[0 .. 4]) };
  like ($@, qr/^Usage:/, 'too few arguments');
  eval { Device::V4L2->new ('/dev/video0', 'YUYV', 640, 480, 45, '') };
  like ($@, qr/Unsupported pixel format YUYV/, 'another pixel format');
};

subtest 'capturing an image' => sub {
  my $camera = Device::V4L2->new (@CAMERA);
  my $file = "$bin/image.jpg";
  clear_calls;
  $camera->capture ($file);
  is (read_file ($file), "$START$TABLES$DATA", 'the image is saved');
  my @calls = calls;
  my @args = @{pop @calls};
  is_deeply (\@calls, [
    ['--device', '/dev/video0', '--set-ctrl=auto_exposure=1'],
    ['--device', '/dev/video0', '--set-ctrl=exposure_time_absolute=20']
  ], 'the controls are set first, one by one, in order');
  like (pop @args, qr/^--stream-to=/, 'it writes to a file');
  is_deeply (\@args, [
    '--device', '/dev/video0', '--stream-mmap',
    '--set-fmt-video=width=1920,height=1080,pixelformat=MJPG',
    '--stream-skip=45', '--stream-count=1'
  ], 'one frame is kept, after the number to drop');

  $camera = Device::V4L2->new (@CAMERA[0 .. 4], '');
  clear_calls;
  $camera->capture ($file);
  is (scalar (calls), 1, 'no controls to set');
};

subtest 'an image without Huffman tables' => sub {
  my $camera = Device::V4L2->new (@CAMERA);
  my $file = "$bin/tables.jpg";
  local $ENV{FAKE_V4L2_IMAGE} = "$START$DATA";
  $camera->capture ($file);
  my ($segment) = read_file ($file) =~ /\A$START(ffc4.*)$DATA\z/;
  ok (defined $segment, 'the tables are added before the data') or return;
  # Each table has a number, 16 counts, and as many values as they add up to.
  my $tables = pack 'H*', $segment;
  is (unpack ('x2 n', $tables), length ($tables) - 2, 'their length is right');
  my $position = 4;
  my @numbers;
  while ($position < length $tables) {
    my ($number, @counts) = unpack "x$position C17", $tables;
    push @numbers, $number;
    $position += 17;
    $position += $_ foreach (@counts);
  }
  is_deeply (\@numbers, [0x00, 0x10, 0x01, 0x11], 'there are four');
  is ($position, length $tables, 'and they are whole');
};

subtest 'errors' => sub {
  my $camera = Device::V4L2->new (@CAMERA);
  my $file = "$bin/none.jpg";
  {
    local $ENV{FAKE_V4L2_STATUS} = 1;
    local $ENV{FAKE_V4L2_MESSAGE} = "Cannot open device /dev/video0\n";
    clear_calls;
    eval { $camera->capture ($file) };
    like ($@, qr/exited with status 1: Cannot open device/,
      'v4l2-ctl fails, and its message is given');
    is (scalar (calls), 1, 'a control that fails stops the capture');
  }
  {
    local $ENV{FAKE_V4L2_IMAGE} = '';
    local $ENV{FAKE_V4L2_MESSAGE} = "select timeout\n";
    eval { $camera->capture ($file) };
    like ($@, qr/No image from \/dev\/video0: select timeout/,
      'v4l2-ctl succeeds without an image');
  }
  foreach my $image ('00112233445566778899', $START) {
    local $ENV{FAKE_V4L2_IMAGE} = $image;
    eval { $camera->capture ($file) };
    like ($@, qr/The image from \/dev\/video0 is not a JPEG/,
      "an image that is not a whole JPEG: $image");
  }
  ok (!-e $file, 'nothing is saved');
};

done_testing;
