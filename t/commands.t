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
use GrowBot::Config;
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
  return GrowBot::Model::DeviceManager->new (
    GrowBot::Config->new ("$dir/config.json")
  );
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
  my $socket = $manager->{streams}{$device}->handle;
  $socket->blocking (1);
  syswrite $socket, $bytes;
  my $buffer = '';
  my @replies;
  local $SIG{ALRM} = sub { die "No reply from $device\n" };
  alarm 10;
  while (@replies < $count) {
    sysread $socket, $buffer, 4096, length $buffer or die "$device closed\n";
    push @replies, grep { !$_->{event} } decodeMessages ($device, \$buffer);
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

# Run the event loop until the devices are ready for commands.
sub untilReady {
  my ($manager, @devices) = @_;
  my $timeout = Mojo::IOLoop->timer (15 => sub {
    Mojo::IOLoop->stop;
    die "The devices are not ready\n";
  });
  my $check = Mojo::IOLoop->recurring (0.05 => sub {
    Mojo::IOLoop->stop unless (grep { !$manager->{ready}{$_} } @devices);
  });
  Mojo::IOLoop->start;
  Mojo::IOLoop->remove ($_) foreach ($timeout, $check);
}

# What becomes of promises: for each, its result as a list, or its error.
sub outcomes {
  my (@promises) = @_;
  my @outcomes;
  Mojo::Promise->all_settled (@promises)->then (sub {
    @outcomes = map {
      $_->{status} eq 'fulfilled' ? $_->{value} : $_->{reason}[0]
    } @_;
  })->wait;
  return @outcomes;
}

subtest 'the command method' => sub {
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  # Pumps that take 2 seconds to answer one command.
  $pump->reply ('P,?' => sub { sleep 2; '?P,0' });
  Device::I2C->add (0x66, FakeEZO->new (model => 'PMP', replies => {
    'Cal,?' => '?CAL,1',
    'P,?' => sub { sleep 2; '?P,0' }
  }));
  $manager = manager ({
    pH   => { Type => 'EZO_PH', Options => ['/dev/i2c-1', 0x63] },
    Pump => { Type => 'EZO_PMP', Options => ['/dev/i2c-1', 0x67] },
    Slow => { Type => 'EZO_PMP', Options => ['/dev/i2c-1', 0x66] }
  });
  is_deeply ([outcomes ($manager->command ('Tank', 'Calibrate'))],
    ['There is no device Tank'], 'an unknown device');
  is_deeply ([outcomes ($manager->command ('pH', 'Calibrate'))],
    ['Device pH is not running'], 'before the devices are started');
  $manager->start;
  my $early = $manager->command ('Pump', 'Dispense', 5);
  untilReady ($manager, qw (pH Pump Slow));
  is_deeply ([outcomes ($early)], ['Device Pump is not running'],
    'while the device is starting');

  is_deeply ([outcomes (
    $manager->command ('Slow', 'DispensePauseStatus'),
    $manager->command ('Slow', 'Calibrate'),
    $manager->command ('pH', 'Calibrate', mid => 7.00),
    $manager->command ('pH', 'Calibrate', mdi => 7.00),
    $manager->command ('Pump', 'Dispense')
  )], [
    ['0'], ['1'], [1], 'Invalid calibration point', ['', '0']
  ], 'each command gets its own answer, and the early dose was not kept');
  is_deeply ($manager->{pending}, {}, 'none is left waiting');

  {
    my $actions = $manager->{config}{Devices}{Slow}{Actions};
    local $actions->{DispensePauseStatus}{Timeout} = 1;
    is_deeply ([outcomes ($manager->command ('Slow', 'DispensePauseStatus'))],
      ['Device Slow did not answer DispensePauseStatus within 1 ' .
        'seconds; it may still run'],
      'a command that takes too long');
    is_deeply ($manager->{pending}, {}, 'is not left waiting');
  }
  is_deeply ([outcomes ($manager->command ('Slow', 'Calibrate'))], [['1']],
    'the late answer is not taken for that of the next command');
  is_deeply (\@warnings, [], 'no warnings');

  # Kill a device process while it, and another, have commands.
  my $pid = $manager->{pids}{Slow};
  my $other = $manager->command ('Pump', 'DispensePauseStatus');
  my @lost = map { $manager->command ('Slow', $_) }
    qw (DispensePauseStatus Calibrate);
  Mojo::IOLoop->timer (0.5 => sub { kill 'KILL', $pid });
  is_deeply ([outcomes (@lost)], [
    'Device Slow stopped before it answered DispensePauseStatus; ' .
      'it may have run',
    'Device Slow stopped before it answered Calibrate; it may have run'
  ], 'a device that stops');
  is_deeply ([outcomes ($manager->command ('Slow', 'DispensePauseStatus'))],
    ['Device Slow is not running'], 'and is not running yet');
  is_deeply ([outcomes ($other, $manager->command ('pH', 'Calibrate'))],
    [['0'], ['2']], 'the other devices still answer');

  my $last = $manager->command ('pH', 'Calibrate');
  $manager->close;
  is_deeply ([outcomes ($last)],
    ['Device pH stopped before it answered Calibrate; it may have run'],
    'closing the manager rejects the commands left');
  is_deeply ([outcomes ($manager->command ('pH', 'Calibrate'))],
    ['Device pH is not running'], 'and refuses new ones');
};

subtest 'device processes that exit' => sub {
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  $manager = manager ({
    pH      => { Type => 'EZO_PH', Options => ['/dev/i2c-1', 0x63] },
    # There is no device at this address.
    Missing => { Type => 'EZO_PH', Options => ['/dev/i2c-1', 0x70] }
  });
  $manager->start;
  untilReady ($manager, 'pH');
  my $pid = $manager->{pids}{pH};
  kill 'KILL', $pid;
  is_deeply ([outcomes ($manager->command ('pH', 'Calibrate'))],
    ['Device pH stopped before it answered Calibrate; it may have run'],
    'a killed process stops answering');
  untilReady ($manager, 'pH');
  isnt ($manager->{pids}{pH}, $pid, 'and is replaced by another');
  is_deeply ([outcomes ($manager->command ('pH', 'Calibrate'))], [['2']],
    'which answers');
  # Leave time for the other device's process to be noticed too.
  Mojo::IOLoop->timer (1 => sub { Mojo::IOLoop->stop });
  Mojo::IOLoop->start;
  is_deeply ([sort keys %{$manager->{pids}}], ['pH'],
    'a device that failed to initialize is not restarted');
  is_deeply ([sort @warnings], [
    "Device Missing failed to initialize, not restarting.\n",
    "Device subprocess for pH exited unexpectedly, restarting.\n"
  ], 'both are logged');
  $manager->close;
};

subtest 'measurement events' => sub {
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  Device::I2C->add (0x66, FakeEZO->new (model => 'RTD', replies => {
    'S,?' => '?S,C', 'R' => '20.1', 'Cal,?' => '?CAL,1'
  }));
  Device::I2C->add (0x64, FakeEZO->new (model => 'EC', replies => {
    'O,?' => '?O,EC,TDS', 'R' => '1413,706'
  }));
  $manager = manager ({
    Water => { Type => 'EZO_RTD', Options => ['/dev/i2c-1', 0x66] },
    EC    => { Type => 'EZO_EC', Options => ['/dev/i2c-1', 0x64] }
  });
  $_->{Actions}{Measure}{Interval} = 0.2
    foreach (values %{$manager->{config}{Devices}});
  my (%events, %written);
  $manager->once (measurement => sub { die "No room\n" });
  $manager->on (measurement => sub {
    my ($manager, $device, $reading) = @_;
    my $type = $reading->{type};
    push @{$events{"$device $type"}}, $reading;
    # The same second as the reading, or later if another was written since.
    my $current = $manager->currentReading ($device, $type);
    $written{"$device $type"} = $current->{time} ge $reading->{time}
      if (defined $current);
  });
  $manager->start;
  untilReady ($manager, qw (Water EC));
  Mojo::IOLoop->timer (1 => sub { Mojo::IOLoop->stop });
  Mojo::IOLoop->start;
  is_deeply ([outcomes ($manager->command ('Water', 'Calibrate'))], [['1']],
    'a device answers commands between its measurements');
  $manager->close;
  my %first = map { $_ => $events{$_}[0] } keys %events;
  my %time = map { $_ => delete $first{$_}{time} } keys %first;
  is_deeply (\%first, {
    'Water temperature' =>
      { type => 'temperature', value => '20.1', unit => '°C' },
    'EC conductivity' =>
      { type => 'conductivity', value => '1413', unit => 'μS/cm' },
    'EC total_dissolved_solids' =>
      { type => 'total_dissolved_solids', value => '706', unit => 'ppm' }
  }, 'an event for each type, with the device');
  like ($_, qr/\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d/, 'and the time')
    foreach (values %time);
  is_deeply (\%written, { map { $_ => 1 } keys %first },
    'sent once the reading is written');
  cmp_ok (scalar @{$events{'Water temperature'}}, '>', 1,
    'every measurement sends one');
  is_deeply ([map { s/ of \w+:/ of X:/r } @warnings],
    ["Error handling a measurement of X: No room\n"],
    'a subscriber that dies is logged, and the other still called');
};

done_testing;
