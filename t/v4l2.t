use strict;
use warnings;
use utf8;
use v5.14;

use Test::More;

use File::Temp qw (tempdir);
use Device::V4L2;

# A fake v4l2-ctl and convert, found first in the PATH.  v4l2-ctl writes the
# image given in the environment to its --stream-to file, prints the message
# given there as an error, exits with the status given there, and logs its
# arguments, one call per line, separated by tabs.  convert copies its file.
my $bin = tempdir (CLEANUP => 1);
my $log = "$bin/arguments.log";
my %programs = (
  'v4l2-ctl' => <<"SCRIPT",
#!$^X
open my \$log, '>>', '$log' or die \$!;
print \$log join ("\\t", \@ARGV), "\\n";
close \$log;
my (\$file) = map { /^--stream-to=(.*)/ ? \$1 : () } \@ARGV;
if (defined \$file) {
  open my \$fh, '>', \$file or die \$!;
  print \$fh \$ENV{FAKE_V4L2_IMAGE};
  close \$fh;
}
print STDERR \$ENV{FAKE_V4L2_MESSAGE};
exit \$ENV{FAKE_V4L2_STATUS};
SCRIPT
  'convert' => <<"SCRIPT"
#!$^X
use File::Copy;
copy (\@ARGV) or die \$!;
SCRIPT
);
foreach my $program (keys %programs) {
  open my $fh, '>', "$bin/$program" or die "Unable to write $program: $!";
  print $fh $programs{$program};
  close $fh;
  chmod 0755, "$bin/$program";
}

local $ENV{PATH} = "$bin:$ENV{PATH}";
local $ENV{FAKE_V4L2_IMAGE} = 'an image';
local $ENV{FAKE_V4L2_MESSAGE} = '';
local $ENV{FAKE_V4L2_STATUS} = 0;

my @CAMERA = ('/dev/video0', 'MJPG', 1920, 1080, 45);

# The arguments of each call to the fake v4l2-ctl since the log was cleared.
sub calls {
  open my $fh, '<', $log or return ();
  return map { chomp; [split /\t/] } <$fh>;
}

sub clear_calls {
  unlink $log;
}

sub read_file {
  my ($file) = @_;
  open my $fh, '<', $file or return;
  local $/;
  return scalar <$fh>;
}

subtest 'opening a camera' => sub {
  my $camera = Device::V4L2->new (@CAMERA);
  isa_ok ($camera, 'Device::V4L2');
  eval { Device::V4L2->new (@CAMERA[0 .. 3]) };
  like ($@, qr/^Usage:/, 'too few arguments');
  eval { Device::V4L2->new ('/dev/video0', 'YUYV', 640, 480, 45) };
  like ($@, qr/Unsupported pixel format YUYV/, 'another pixel format');
};

subtest 'capturing an image' => sub {
  my $camera = Device::V4L2->new (@CAMERA);
  my $file = "$bin/image.jpg";
  clear_calls;
  $camera->capture ($file);
  is (read_file ($file), 'an image', 'the image is saved');
  my @calls = calls;
  is (scalar @calls, 1, 'v4l2-ctl is run once');
  my @args = @{$calls[0]};
  like (pop @args, qr/^--stream-to=/, 'it writes to a file');
  is_deeply (\@args, [
    '--device', '/dev/video0', '--stream-mmap',
    '--set-fmt-video=width=1920,height=1080,pixelformat=MJPG',
    '--stream-skip=45', '--stream-count=1'
  ], 'one frame is kept, after the number to drop');
};

subtest 'errors' => sub {
  my $camera = Device::V4L2->new (@CAMERA);
  my $file = "$bin/none.jpg";
  {
    local $ENV{FAKE_V4L2_STATUS} = 1;
    local $ENV{FAKE_V4L2_MESSAGE} = "Cannot open device /dev/video0\n";
    eval { $camera->capture ($file) };
    like ($@, qr/exited with status 1: Cannot open device/,
      'v4l2-ctl fails, and its message is given');
  }
  {
    local $ENV{FAKE_V4L2_IMAGE} = '';
    local $ENV{FAKE_V4L2_MESSAGE} = "select timeout\n";
    eval { $camera->capture ($file) };
    like ($@, qr/No image from \/dev\/video0: select timeout/,
      'v4l2-ctl succeeds without an image');
  }
  ok (!-e $file, 'nothing is saved');
};

done_testing;
