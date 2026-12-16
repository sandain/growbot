use strict;
use warnings;
use utf8;
use v5.14;

use FindBin;
use lib "$FindBin::Bin/lib";

use Test::More;

BEGIN {
  foreach my $module (qw (Mojo::IOLoop DateTime)) {
    eval "require $module; 1" or plan skip_all => "$module is not installed";
  }
}

use Device::I2C;
use FakeEZO;
use File::Temp qw (tempdir);
use JSON::PP;
use GrowBot::Model::DeviceManager;
use GrowBot::Model::Message qw (encodeMessage decodeMessages);

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

my $dir = tempdir (CLEANUP => 1);

# A device manager for the given devices.
sub manager {
  my ($devices) = @_;
  open my $fh, '>:raw', "$dir/config.json" or die $!;
  print $fh JSON::PP->new->utf8->encode ({
    DataFolder => "$dir/data", Devices => $devices
  });
  close $fh;
  return GrowBot::Model::DeviceManager->new ("$dir/config.json");
}

subtest 'the drivers have the commands' => sub {
  my @types = qw (RTD PH EC ORP DO CO2 O2 HUM PRS FLO RGB PMP PMPL);
  my $manager = manager ({ map { $_ => { Type => "EZO_$_" } } @types });
  foreach my $type (@types) {
    my $class = 'Device::AtlasScientific::EZO_' . ($type =~ s/PMPL/PMP/r);
    eval "require $class; 1" or die $@;
    my $actions = $manager->{config}{Devices}{$type}{Actions};
    my @methods = map { $_ eq 'Calibrate' ? 'calibration' : lcfirst }
      grep { $actions->{$_}{Arguments} } sort keys %{$actions};
    # The base class has every method, but most of them only die.
    my @missing = grep {
      !$class->can ($_) ||
      $class->can ($_) == Device::AtlasScientific->can ($_)
    } @methods;
    is_deeply (\@missing, [], "EZO_$type");
    is (!!(grep { $_ eq 'calibration' } @methods), $type !~ /HUM|FLO/,
      "EZO_$type can " . ($type =~ /HUM|FLO/ ? 'not ' : '') . 'be calibrated');
  }
};

# The devices run in processes of their own, each with a copy of these.
Device::I2C->add (0x63, FakeEZO->new (model => 'PH', replies => {
  'Cal,?'       => '?CAL,2',
  'Cal,low,4'   => [FakeEZO::ERROR, '']
}));
# The pump answers D,? with the commands it was sent before it.
my $pump;
$pump = Device::I2C->add (0x67, FakeEZO->new (model => 'PMP', replies => {
  'D,?' => sub {
    my @sent = grep { !/^(?:I|D,\?)$/ } $pump->commands;
    return '?D,' . join (' ', map { tr/,/:/r } @sent) . ',0';
  }
}));
my $manager = manager ({
  pH   => { Type => 'EZO_PH', Options => ['/dev/i2c-1', 0x63] },
  Pump => { Type => 'EZO_PMP', Options => ['/dev/i2c-1', 0x67] }
});

# What the device processes warn about goes to a file.
open my $stderr, '>&', \*STDERR or die $!;
open STDERR, '>', "$dir/warnings" or die $!;
$manager->start;
open STDERR, '>&', $stderr or die $!;

# Send bytes to a device process, and return its replies once there are as
# many as expected.
sub ask {
  my ($device, $count, $bytes) = @_;
  my $socket = $manager->{sockets}{$device};
  syswrite $socket, $bytes;
  my $buffer = '';
  my @replies;
  local $SIG{ALRM} = sub { die "No reply from $device\n" };
  alarm 10;
  while (@replies < $count) {
    sysread $socket, $buffer, 4096, length $buffer or die "$device closed\n";
    push @replies, decodeMessages ($device, \$buffer);
  }
  alarm 0;
  return @replies;
}

# The reply to one command.
sub command {
  my ($device, $command, @args) = @_;
  my ($reply) = ask ($device, 1, encodeMessage ({
    id => 17, command => $command, args => \@args
  }));
  return $reply;
}

subtest 'results' => sub {
  is_deeply (command ('pH', 'Calibrate'), { id => 17, result => ['2'] },
    'a command without arguments');
  is_deeply (command ('pH', 'Calibrate', 'mid', 7),
    { id => 17, result => [1] }, 'a command with arguments');
  is_deeply (command ('Pump', 'Dispense'), { id => 17, result => ['', '0'] },
    'a command that returns several values');
  my ($reply) = ask ('pH', 1,
    encodeMessage ({ id => 'a', command => 'Calibrate' }));
  is_deeply ($reply, { id => 'a', result => ['2'] }, 'the arguments left out');
};

subtest 'errors' => sub {
  is_deeply (command ('pH', 'Calibrate', 'mdi', 7),
    { id => 17, error => 'Invalid calibration point' },
    'a value the driver refuses');
  is_deeply (command ('pH', 'Calibrate', 'low', 4),
    { id => 17, error => 'Syntax error' }, 'an error from the device');
  foreach my $name (qw (FactoryReset _sendCommand Dispense calibration Measure
      HistoryPlot), '', 'a b') {
    is_deeply (command ('pH', $name, 'x'),
      { id => 17, error => "Device pH has no command '$name'" },
      "not one of the commands: '$name'");
  }
  is_deeply (command ('pH', 'Calibrate', 'mid', 7, 8),
    { id => 17, error => 'Wrong number of arguments for Calibrate: 3' },
    'too many arguments');
  foreach my $bad (undef, [7], { 7 => 1 }, JSON::PP::true) {
    is_deeply (command ('pH', 'Calibrate', 'mid', $bad),
      { id => 17, error =>
        'The arguments of Calibrate are not all text or numbers' },
      'an argument that is ' . (ref $bad || 'null'));
  }
  my ($reply) = ask ('pH', 1, encodeMessage ({
    id => 17, command => 'Calibrate', args => 'mid'
  }));
  is_deeply ($reply,
    { id => 17, error => 'The arguments of Calibrate are not a list' },
    'arguments that are not a list');
};

subtest 'only a valid command reaches the device' => sub {
  command ('Pump', 'Dispense', 5);
  is (command ('Pump', 'DispenseConstant', 10)->{error},
    'Wrong number of arguments for DispenseConstant: 1',
    'a rate without a time is refused');
  command ('Pump', 'Dispense', 5, undef);
  command ('Pump', 'Dispense', '5,1');
  command ('Pump', 'InvertDirection', 1);
  command ('Pump', 'DispenseStop');
  is_deeply (command ('Pump', 'Dispense')->{result}, ['D:5 X', '0'],
    'the pump was sent one dose and the stop');
};

subtest 'several messages' => sub {
  my @replies = ask ('pH', 2,
    encodeMessage ({ id => 1, command => 'Calibrate' }) .
    "calibrate\n" .
    encodeMessage ({ command => 'Calibrate', args => ['clear'] }) .
    encodeMessage ({ id => 2, command => 'Calibrate', args => ['mid', 7] }));
  is_deeply (\@replies, [
    { id => 1, result => ['2'] }, { id => 2, result => [1] }
  ], 'answered in order, past the ones that are not commands');
  $manager->close;
  open my $fh, '<', "$dir/warnings" or die $!;
  is_deeply ([<$fh>], [
    "Device pH: ignored a message that isn't a JSON object: calibrate\n",
    "Device pH: ignored a message without an id\n"
  ], 'which are logged');
};

done_testing;
