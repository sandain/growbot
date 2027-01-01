use strict;
use warnings;
use utf8;
use v5.14;

use Test::More;

BEGIN {
  foreach my $module (qw (Mojo::IOLoop DateTime)) {
    eval "require $module; 1" or plan skip_all => "$module is not installed";
  }
}

use File::Temp qw (tempdir);
use JSON::PP;
use Mojo::File qw (path);
use GrowBot::Config;
use GrowBot::Model::DeviceManager;

# A fake v4l2-ctl, found first in the PATH, which writes a small JPEG.
my $dir = path (tempdir (CLEANUP => 1));
$dir->child ('v4l2-ctl')->spew (<<"SCRIPT")->chmod (0755);
#!$^X
my (\$file) = map { /^--stream-to=(.*)/ ? \$1 : () } \@ARGV or exit;
open my \$fh, '>:raw', \$file or die \$!;
print \$fh pack ('H*', 'ffd8ffc40004ccddffda0004eeffffd9');
SCRIPT
local $ENV{PATH} = "$dir:$ENV{PATH}";

$dir->child ('config.json')->spew (JSON::PP->new->utf8->encode ({
  DataFolder => "$dir/data",
  TimeZone => 'America/Chicago',
  Devices => {
    Tent => {
      Type => 'V4L2',
      Options => ['/dev/video0', 'MJPG', 1920, 1080, 60, 'auto_exposure=3']
    }
  }
}));
my $manager = GrowBot::Model::DeviceManager->new (
  GrowBot::Config->new ("$dir/config.json")
);

# Run a command once the camera is ready, and return its error, if any.
sub command {
  my @command = @_;
  my $error;
  Mojo::IOLoop->one_tick until ($manager->running ('Tent'));
  $manager->command ('Tent', @command)->catch (sub { ($error) = @_ })->wait;
  return $error;
}

subtest 'the schedule' => sub {
  my $config = $manager->{config}{Devices}{Tent};
  is_deeply ($config->{DefaultActions}, ['Capture'], 'it only takes pictures');
  is ($config->{Actions}{Capture}{Interval}, 600, 'every 10 minutes');
};

subtest 'taking a picture' => sub {
  is ($manager->latestPicture ('Tent'), undef, 'no picture yet');
  $manager->start;
  my $deadline = time + 10;
  Mojo::IOLoop->one_tick
    until ($manager->latestPicture ('Tent') || time > $deadline);
  ok ($manager->latestPicture ('Tent'), 'one is taken at the start');
  $_->remove foreach ($dir->child ('data', 'Tent')->list->each);
  is (command ('Capture'), undef, 'no error');
  my @files = $dir->child ('data', 'Tent')->list->each;
  is (scalar @files, 1, 'one file is saved');
  like ($files[0]->basename,
    qr/\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d-0[56]:00\.jpg\z/,
    'named by the time, in the time zone');
  is (unpack ('H*', $files[0]->slurp), 'ffd8ffc40004ccddffda0004eeffffd9',
    'the picture');
  like (command ('Capture', 1), qr/Wrong number of arguments for Capture: 1/,
    'it takes no values');
  $manager->close;
};

subtest 'the newest picture' => sub {
  my $folder = $dir->child ('data', 'Tent');
  $_->remove foreach ($folder->list->each);
  # The clock goes back an hour between the second picture and the third.
  my $now = time;
  my %age = (
    '2026-10-31T12:00:00-05:00' => 50000, '2026-11-01T01:50:00-05:00' => 1200,
    '2026-11-01T01:10:00-06:00' => 0
  );
  foreach my $time (keys %age) {
    my $file = $folder->child ("$time.jpg")->spew ('picture');
    utime $now, $now - $age{$time}, "$file" or die $!;
  }
  $folder->child ('2026-11-01T01:20:00-06:00.jpg.tmp')->spew ('half written');
  is_deeply ($manager->latestPicture ('Tent'), {
    time => '2026-11-01T01:10:00-06:00',
    file => "$dir/data/Tent/2026-11-01T01:10:00-06:00.jpg"
  }, 'the last one taken');
};

done_testing;
