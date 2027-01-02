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
use Mojo::File qw (path);
use Time::HiRes;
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
  # A flow meter needs a setting.
  my $manager = manager ({ map {
    $_ => { Type => "EZO_$_", ($_ eq 'FLO' ? (FlowMeterType => '1/2') : ()) }
  } @types });
  foreach my $type (@types) {
    my $class = 'Device::AtlasScientific::EZO_' . ($type =~ s/PMPL/PMP/r);
    eval "require $class; 1" or die $@;
    my $actions = $manager->{config}{Devices}{$type}{Actions};
    # The driver methods each action's handler calls; a plot calls none.
    my %methods = (Calibrate => ['calibration'],
      FlowMeter => [qw (flowMeterType kValues)], HistoryPlot => [],
      GaugePlot => []);
    my @methods = map {
      exists $methods{$_} ? @{$methods{$_}} : lcfirst
    } sort keys %{$actions};
    # The base class has every method, but most of them only die.
    my @missing = grep {
      !$class->can ($_) ||
      $class->can ($_) == Device::AtlasScientific->can ($_)
    } @methods;
    is_deeply (\@missing, [], "EZO_$type");
    is (!!(grep { $_ eq 'calibration' } @methods), $type !~ /HUM|FLO/,
      "EZO_$type can " . ($type =~ /HUM|FLO/ ? 'not ' : '') . 'be calibrated');
    # Each mode is a choice of the device's own points.
    my $calibrate = $actions->{Calibrate} // {};
    my %points = map { $_->{Arg} => 1 } @{$calibrate->{Points} // []};
    my @unknown = grep { !$points{$_} }
      map { @{$_} } values %{$calibrate->{Modes} // {}};
    is_deeply (\@unknown, [], "EZO_$type modes name its points");
  }
};

# The devices run in processes of their own, each with a copy of these.
Device::I2C->add (0x63, FakeEZO->new (model => 'PH', replies => {
  'Cal,?'       => '?CAL,2',
  'R'           => '6.98',
  'pHext,?'     => '?pHext,0',
  'Cal,low,4'   => [FakeEZO::ERROR, '']
}));
# The pump answers D,? with the commands it was sent before it, leaving out
# those of its scheduled readings.
my $pump;
$pump = Device::I2C->add (0x67, FakeEZO->new (model => 'PMP', replies => {
  'O,?' => '?O,V,TV,ATV',
  'R'   => '5.00,12.50,20.00',
  'D,?' => sub {
    my @sent = grep { !/^(?:I|D,\?|O,\?|R)$/ } $pump->commands;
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

# The events from the device processes, seen while waiting for replies.
my @events;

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
    foreach my $message (decodeMessages ($device, \$buffer)) {
      push @{$message->{event} ? \@events : \@replies}, $message;
    }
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

subtest 'the start' => sub {
  my @files = map { "$dir/data/pH/$_" } qw (ph.txt ph-history.svg ph-gauge.svg);
  my $deadline = time + 10;
  select undef, undef, undef, 0.1
    until (@files == grep { -s $_ } @files or time > $deadline);
  ok (-s $_, 'writes ' . s{.*/}{}r) foreach (@files);
  # Wait for any drawing to end, so the files can be removed.
  command ('pH', $_) foreach (qw (HistoryPlot GaugePlot));
  unlink glob "$dir/data/pH/*";
};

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

subtest 'calibration points' => sub {
  my %accepted = (
    'the status' => [],
    'clear' => ['clear'],
    'a point' => ['mid', 7],
    'a point in capitals, with another value' => ['LOW', 4.01]
  );
  foreach my $what (sort keys %accepted) {
    ok (exists command ('pH', 'Calibrate', @{$accepted{$what}})->{result},
      "accepted: $what");
  }
  foreach my $args (['mdi', 7], ['mid'], [7], ['mid', 7, 8], ['clear', 7]) {
    is_deeply (command ('pH', 'Calibrate', @{$args}), { id => 17, error =>
      "pH has no calibration point @{$args}" }, "refused: @{$args}");
  }
};

subtest 'a measurement that is called' => sub {
  @events = ();
  my $reading = {
    ph => { value => '6.98', unit => 'pH', minimum => 0.001, maximum => 14 }
  };
  is_deeply (command ('pH', 'Measure'), { id => 17, result => [$reading] },
    'returns the reading');
  is_deeply ([map { delete $_->{time}; $_ } @events], [
    { event => 'measurement', type => 'ph', value => '6.98', unit => 'pH' }
  ], 'sends it to the main process');
  my @files = map { s{.*/}{}r } glob "$dir/data/pH/*";
  like ("@files", qr/\Aph-\d{4}-\d\d-\d\d\.txt ph\.txt\z/, 'and saves it');
};

subtest 'a pump reading' => sub {
  @events = ();
  my $reading = command ('Pump', 'Measure')->{result}[0];
  is_deeply ({ map { $_ => $reading->{$_}{value} } keys %{$reading} },
    { volume => '5.00', total_volume => '12.50',
      absolute_total_volume => '20.00' }, 'has the dose and the totals');
  is (scalar @events, 3, 'sends them to the main process');
  my @files = sort map { s{.*/}{}r } glob "$dir/data/Pump/*.txt";
  is_deeply ([grep { !/-\d/ } @files],
    [qw (absolute_total_volume.txt total_volume.txt volume.txt)],
    'and saves them');
};

subtest 'readings while calibrating' => sub {
  # The saved readings, as the lines of the day files.
  my $saved = sub {
    return [map {
      open my $fh, '<', $_ or die $!;
      <$fh>;
    } glob "$dir/data/pH/ph-*.txt"];
  };
  my $before = $saved->();
  my ($reply) = ask ('pH', 1, encodeMessage ({ id => 17, calibrating => 900 }));
  is_deeply ($reply, { id => 17, result => [] }, 'the device is calibrated');
  @events = ();
  is (command ('pH', 'Measure')->{result}[0]{ph}{value}, '6.98',
    'a reading is returned');
  is_deeply (\@events, [], 'but not sent to the main process');
  is_deeply ($saved->(), $before, 'nor saved');
  ($reply) = ask ('pH', 1, encodeMessage ({ id => 17, calibrating => 0 }));
  is_deeply ($reply, { id => 17, result => [] }, 'and then no longer');
  command ('pH', 'Measure');
  is (scalar @events, 1, 'a reading is sent again');
  like ($saved->()[-1], qr/\A\Q$events[0]{time}\E\t6\.98\t/, 'and saved');
  foreach my $seconds (-1, 'x', 1.5, '', undef, [1]) {
    ($reply) = ask ('pH', 1,
      encodeMessage ({ id => 17, calibrating => $seconds }));
    is_deeply ($reply,
      { id => 17, error => 'Calibrating takes a whole number of seconds' },
      'refused: ' . (defined $seconds ? "'$seconds'" : 'none'));
  }
};

subtest 'a plot that is called' => sub {
  foreach my $plot (qw (HistoryPlot GaugePlot)) {
    my $file = "$dir/data/pH/ph-" . lc ($plot =~ s/Plot//r) . '.svg';
    ok (!-e $file, "no $plot yet");
    is_deeply (command ('pH', $plot), { id => 17, result => [] },
      "$plot answers");
    ok (-s $file, 'once its file is written');
  }
  unlink "$dir/data/pH/ph-history.svg";
  my @replies = ask ('pH', 2,
    encodeMessage ({ id => 1, command => 'HistoryPlot' }) .
    encodeMessage ({ id => 2, command => 'HistoryPlot' }));
  # The second can't answer before the drawing the first started is done.
  is_deeply (\@replies,
    [{ id => 1, result => [] }, { id => 2, result => [] }],
    'a plot called while it is drawn answers when that drawing is done');
  ok (-s "$dir/data/pH/ph-history.svg", 'which wrote the file');
  is_deeply (command ('pH', 'GaugePlot', 'x'),
    { id => 17, error => 'Wrong number of arguments for GaugePlot: 1' },
    'a plot takes no values');
};

subtest 'errors' => sub {
  is_deeply (command ('pH', 'Calibrate', 'mid', 'x'),
    { id => 17, error => 'Invalid calibration pH: x' },
    'a value the driver refuses');
  is_deeply (command ('pH', 'Calibrate', 'low', 4),
    { id => 17, error => 'Syntax error' }, 'an error from the device');
  foreach my $name (qw (FactoryReset _sendCommand Dispense calibration measure
      Type), '', 'a b') {
    is_deeply (command ('pH', $name, 'x'),
      { id => 17, error => "pH has no action '$name'" },
      "not one of the actions: '$name'");
  }
  is_deeply (command ('pH', 'Measure', 'x'),
    { id => 17, error => 'Wrong number of arguments for Measure: 1' },
    'too many arguments');
  is_deeply (command ('pH', 'CalibrationExport', 'x'),
    { id => 17, error =>
      'Wrong number of arguments for CalibrationExport: 1' },
    'a calibration export takes no values');
  is_deeply (command ('pH', 'CalibrationImport'),
    { id => 17, error =>
      'Wrong number of arguments for CalibrationImport: 0' },
    'a calibration import needs the strings');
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
  command ('Pump', 'DispenseStop', 1);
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

# Answer that the pump isn't paused, after 2 seconds. A plot that is finished
# meanwhile cuts a sleep short, so sleep until a time.
sub slowAnswer {
  my $end = Time::HiRes::time + 2;
  while ((my $left = $end - Time::HiRes::time) > 0) {
    Time::HiRes::sleep ($left);
  }
  return '?P,0';
}

subtest 'the command method' => sub {
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  # Pumps that take 2 seconds to answer one command.
  $pump->reply ('P,?' => \&slowAnswer);
  Device::I2C->add (0x66, FakeEZO->new (model => 'PMP', replies => {
    'O,?' => '?O,V,TV,ATV',
    'R' => '0.00,0.00,0.00',
    'Cal,?' => '?CAL,1',
    'P,?' => \&slowAnswer
  }));
  $manager = manager ({
    pH   => { Type => 'EZO_PH', Options => ['/dev/i2c-1', 0x63] },
    Pump => { Type => 'EZO_PMP', Options => ['/dev/i2c-1', 0x67] },
    Slow => { Type => 'EZO_PMP', Options => ['/dev/i2c-1', 0x66] }
  });
  is_deeply ([outcomes ($manager->command ('Tank', 'Calibrate'))],
    ['There is no device Tank'], 'an unknown device');
  is_deeply ([outcomes ($manager->command ('pH', 'Calibrate'))],
    ['pH is not running'], 'before the devices are started');
  $manager->start;
  my $early = $manager->command ('Pump', 'Dispense', 5);
  untilReady ($manager, qw (pH Pump Slow));
  is_deeply ([outcomes ($early)], ['Pump is not running'],
    'while the device is starting');

  is_deeply ([outcomes (
    $manager->command ('Slow', 'DispensePauseStatus'),
    $manager->command ('Slow', 'Calibrate'),
    $manager->command ('pH', 'Calibrate', mid => 7.00),
    $manager->command ('pH', 'Calibrate', mdi => 7.00),
    $manager->command ('Pump', 'Dispense')
  )], [
    ['0'], ['1'], [1], 'pH has no calibration point mdi 7', ['', '0']
  ], 'each command gets its own answer, and the early dose was not kept');
  is_deeply ($manager->{pending}, {}, 'none is left waiting');

  {
    my $actions = $manager->{config}{Devices}{Slow}{Actions};
    local $actions->{DispensePauseStatus}{ReplyTimeout} = 1;
    is_deeply ([outcomes ($manager->command ('Slow', 'DispensePauseStatus'))],
      ['Slow did not answer DispensePauseStatus within 1 ' .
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
    'Slow stopped before it answered DispensePauseStatus; ' .
      'it may have run',
    'Slow stopped before it answered Calibrate; it may have run'
  ], 'a device that stops');
  is_deeply ([outcomes ($manager->command ('Slow', 'DispensePauseStatus'))],
    ['Slow is not running'], 'and is not running yet');
  is_deeply ([outcomes ($other, $manager->command ('pH', 'Calibrate'))],
    [['0'], ['2']], 'the other devices still answer');

  my $last = $manager->command ('pH', 'Calibrate');
  $manager->close;
  is_deeply ([outcomes ($last)],
    ['pH stopped before it answered Calibrate; it may have run'],
    'closing the manager rejects the commands left');
  is_deeply ([outcomes ($manager->command ('pH', 'Calibrate'))],
    ['pH is not running'], 'and refuses new ones');
};

subtest 'dose limits' => sub {
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  # Like Pump, each answers D,? with the commands it was sent before it.
  foreach my $address (0x69, 0x6a, 0x6b) {
    my $fake;
    $fake = Device::I2C->add ($address, FakeEZO->new (model => 'PMP',
      replies => {
        'O,?' => '?O,V,TV,ATV',
        'R'   => '0.00,0.00,0.00',
        'D,?' => sub {
          my @sent = grep { !/^(?:I|D,\?|O,\?|R)$/ } $fake->commands;
          return '?D,' . join (' ', map { tr/,/:/r } @sent) . ',0';
        }
      }
    ));
  }
  my $devices = {
    Pump  => { Type => 'EZO_PMP', Options => ['/dev/i2c-1', 0x67],
      Limits => { Dose => 25, Day => 100 } },
    Free  => { Type => 'EZO_PMP', Options => ['/dev/i2c-1', 0x69] },
    Small => { Type => 'EZO_PMP', Options => ['/dev/i2c-1', 0x6a],
      Limits => { Dose => 5 } },
    Daily => { Type => 'EZO_PMP', Options => ['/dev/i2c-1', 0x6b],
      Limits => { Day => 10 } }
  };
  $manager = manager ($devices);
  is_deeply (\@warnings, [], 'limits are optional');
  # A dose from more than a day ago doesn't count.
  my $record = path ("$dir/data/Pump")->make_path->child ('doses.log');
  $record->spew (
    join ("\t", time - 25 * 60 * 60, 'yesterday', 100, 'Dispense 100') . "\n"
  );
  $manager->start;
  untilReady ($manager, qw (Pump Free Small Daily));
  # A dose that is sent answers with a list; one that is refused, its error.
  my $sent = sub { map { ref $_ ? 'sent' : $_ } outcomes (@_) };
  my $noEnd = sub {
    "$_[0] can't dispense without an end, as its limits can't be " .
      'checked'
  };

  my $dose = "Pump can't dispense 30 mL: its limit is 25 mL a dose";
  is_deeply ([$sent->(
    $manager->command ('Pump', 'Dispense', 30),
    $manager->command ('Pump', 'Dispense', -30),
    $manager->command ('Pump', 'Dispense', 30, 10),
    $manager->command ('Pump', 'DispenseConstant', 10, 3),
    $manager->command ('Pump', 'Dispense', '*'),
    $manager->command ('Pump', 'Dispense', '-*'),
    $manager->command ('Pump', 'DispenseConstant', 10, '*'),
    $manager->command ('Pump', 'Dispense', '5ml'),
    $manager->command ('Free', 'Dispense', '5ml'),
    $manager->command ('Small', 'Dispense', 6),
    $manager->command ('Small', 'Dispense', '*'),
    $manager->command ('Daily', 'Dispense', 11),
    $manager->command ('Daily', 'Dispense', '-*')
  )], [
    $dose, $dose, $dose, $dose,
    $noEnd->('Pump'), $noEnd->('Pump'), $noEnd->('Pump'),
    "Pump can't dispense '5ml': not a number",
    "Free can't dispense '5ml': not a number",
    "Small can't dispense 6 mL: its limit is 5 mL a dose",
    $noEnd->('Small'),
    "Daily can't dispense 11 mL: it has dispensed 0 mL in the last " .
      '24 hours, and its limit is 10 mL',
    $noEnd->('Daily')
  ], 'doses that are refused');
  my @reasons;
  Mojo::Promise->all_settled (
    $manager->command ('Small', 'Dispense', 6),
    $manager->command ('Small', 'Dispense', '5ml'),
    $manager->command ('Tank', 'Dispense', 5)
  )->then (sub { @reasons = map { $_->{reason} } @_ })->wait;
  is_deeply (\@reasons, [
    ["Small can't dispense 6 mL: its limit is 5 mL a dose", 'refused'],
    ["Small can't dispense '5ml': not a number", 'refused'],
    ['There is no device Tank']
  ], 'a refused dose says so, after its reason');
  is_deeply ([$sent->(
    $manager->command ('Pump', 'Dispense', 20, 5),
    $manager->command ('Pump', 'Dispense', 25),
    $manager->command ('Pump', 'DispenseConstant', 2.5, 10),
    $manager->command ('Pump', 'Dispense', -25),
    $manager->command ('Pump', 'Dispense', 10),
    $manager->command ('Pump', 'Dispense', 5)
  )], [
    'sent', 'sent', 'sent', 'sent',
    "Pump can't dispense 10 mL: it has dispensed 95 mL in the last " .
      '24 hours, and its limit is 100 mL',
    'sent'
  ], "doses within the limits, up to the day's");
  is_deeply ([$sent->(
    $manager->command ('Free', 'Dispense', 500),
    $manager->command ('Free', 'Dispense', '*'),
    $manager->command ('Free', 'DispenseConstant', 105, '*'),
    $manager->command ('Free', 'DispenseStop')
  )], [('sent') x 4], 'a pump without limits doses anything');
  is_deeply ([$sent->(
    $manager->command ('Small', 'Dispense', 5),
    $manager->command ('Small', 'Dispense', 5),
    $manager->command ('Small', 'Dispense', 5),
    $manager->command ('Daily', 'Dispense', 10, 60),
    $manager->command ('Daily', 'Dispense', 1)
  )], [
    'sent', 'sent', 'sent', 'sent',
    "Daily can't dispense 1 mL: it has dispensed 10 mL in the last " .
      '24 hours, and its limit is 10 mL'
  ], 'a pump with one limit is checked against only that one');
  is_deeply ([map { outcomes ($manager->command ($_, 'Dispense')) }
    qw (Pump Free Small Daily)], [
    ['D:20:5 D:25 DC:2.5:10 D:-25 D:5', '0'],
    ['D:500 D:* DC:105:* X', '0'],
    ['D:5 D:5 D:5', '0'],
    ['D:10:60', '0']
  ], 'only the doses that are allowed reach the pumps');
  my $doses = sub {
    [map { join ' ', (split /\t/)[2, 3] }
      split /\n/, path ("$dir/data/$_[0]/doses.log")->slurp]
  };
  is_deeply ([map { $doses->($_) } qw (Pump Free Small Daily)], [
    ['100 Dispense 100', '20 Dispense 20 5', '25 Dispense 25',
      '25 DispenseConstant 2.5 10', '25 Dispense -25', '5 Dispense 5'],
    ['500 Dispense 500'],
    ['5 Dispense 5', '5 Dispense 5', '5 Dispense 5'],
    ['10 Dispense 10 60']
  ], 'and each with an end is recorded');
  is_deeply ([map { $manager->dosed ($_) } qw (Pump Free Small Daily Tank)],
    [100, 500, 15, 10, 0], 'the volume dosed in the last 24 hours');
  $manager->close;

  $manager = manager ($devices);
  $manager->start;
  untilReady ($manager, qw (Pump));
  is_deeply ([outcomes ($manager->command ('Pump', 'Dispense', 1))],
    ["Pump can't dispense 1 mL: it has dispensed 100 mL in the last " .
      '24 hours, and its limit is 100 mL'],
    'the record outlasts the device manager');
  $manager->close;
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
    ['pH stopped before it answered Calibrate; it may have run'],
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
  is_deeply ([outcomes (
    $manager->command ('Water', 'HistoryPlot'),
    $manager->command ('Water', 'GaugePlot')
  )], [[], []], 'the plots are drawn');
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
  # The unit, °C, is written in UTF-8.
  my ($day) = glob "$dir/data/Water/temperature-*.txt";
  like (path ($day)->slurp ('UTF-8'), qr/\t20\.1\t°C\n/,
    'the day file is UTF-8');
  foreach my $plot (qw (history gauge)) {
    like (path ("$dir/data/Water/temperature-$plot.svg")->slurp ('UTF-8'),
      qr/°C/, "the $plot plot is UTF-8");
  }
  is_deeply (\%written, { map { $_ => 1 } keys %first },
    'sent once the reading is written');
  cmp_ok (scalar @{$events{'Water temperature'}}, '>', 1,
    'every measurement sends one');
  is_deeply ([map { s/ of \w+:/ of X:/r } @warnings],
    ["Error handling a measurement of X: No room\n"],
    'a subscriber that dies is logged, and the other still called');
};

subtest 'the points of other devices' => sub {
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  # The temperature and conductivity devices are the ones above.
  Device::I2C->add (0x6c, FakeEZO->new (model => 'RGB'));
  Device::I2C->add (0x61, FakeEZO->new (model => 'DO'));
  $manager = manager ({
    Water => { Type => 'EZO_RTD', Options => ['/dev/i2c-1', 0x66] },
    EC    => { Type => 'EZO_EC', Options => ['/dev/i2c-1', 0x64] },
    Light => { Type => 'EZO_RGB', Options => ['/dev/i2c-1', 0x6c] },
    Oxygen => { Type => 'EZO_DO', Options => ['/dev/i2c-1', 0x61] }
  });
  $manager->start;
  untilReady ($manager, qw (Water EC Light Oxygen));
  # A point is its word, even where the driver also takes the number alone.
  is_deeply ([outcomes (
    $manager->command ('Water', 'Calibrate', 'single', 25),
    $manager->command ('Water', 'Calibrate', 'clear'),
    $manager->command ('Water', 'Calibrate', 25),
    $manager->command ('EC', 'Calibrate', 'dry'),
    $manager->command ('EC', 'Calibrate', 'high', 80000),
    $manager->command ('EC', 'Calibrate', 'single', 1413),
    $manager->command ('EC', 'Calibrate', 'dry', 5),
    $manager->command ('Light', 'Calibrate', 'single'),
    $manager->command ('Light', 'Calibrate'),
    $manager->command ('Light', 'Calibrate', 'clear'),
    $manager->command ('Oxygen', 'Calibrate', 'atm'),
    $manager->command ('Oxygen', 'Calibrate', 'zero'),
    $manager->command ('Oxygen', 'Calibrate', 'zero', 5),
    $manager->command ('Oxygen', 'Calibrate', 0)
  )], [
    [1], [0], 'Water has no calibration point 25',
    [1], [1], [1], 'EC has no calibration point dry 5',
    [1], 'Light has no calibration status',
    'Light has no calibration point clear',
    [1], [1], 'Oxygen has no calibration point zero 5',
    'Oxygen has no calibration point 0'
  ], 'each device takes its own points');
  $manager->close;
  is_deeply (\@warnings, [], 'no warnings');
};

subtest 'errors in scheduled actions' => sub {
  Device::I2C->add (0x65, FakeEZO->new (model => 'RTD', replies => {
    'S,?' => '?S,C', 'R' => [FakeEZO::ERROR, '']
  }));
  $manager = manager ({
    Broken => { Type => 'EZO_RTD', Options => ['/dev/i2c-1', 0x65] }
  });
  $manager->{config}{Devices}{Broken}{Actions}{Measure}{Interval} = 0.2;
  # What the device process warns about goes to a file.
  open my $saved, '>&', \*STDERR or die $!;
  open STDERR, '>', "$dir/scheduled" or die $!;
  $manager->start;
  open STDERR, '>&', $saved or die $!;
  untilReady ($manager, 'Broken');
  is_deeply ([outcomes ($manager->command ('Broken', 'Measure'))],
    ['Syntax error'], 'a call gets the error');
  Mojo::IOLoop->timer (1 => sub { Mojo::IOLoop->stop });
  Mojo::IOLoop->start;
  $manager->close;
  open my $fh, '<', "$dir/scheduled" or die $!;
  my @lines = <$fh>;
  cmp_ok (scalar @lines, '>', 1, 'each scheduled run logs it');
  is_deeply ([grep { !/\AError in Measure for Broken: Syntax error\b.*\n\z/ }
    @lines], [], 'with the action and the device');
};

# A flow meter, with a type and K values to start with, which become those
# it is sent. Asked for them, it writes the flow meter commands it was sent to
# a file of the given name, as it runs in a device process.
sub flowMeter {
  my ($name, $type, @kValues) = @_;
  my $fake;
  my $sent = sub {
    my @commands = grep { /\A(?:Set|K),/i } $fake->commands;
    path ("$dir/$name")->spew (join ("\n", @commands) . "\n");
    return @commands;
  };
  my $kValues = sub {
    my @have = @kValues;
    foreach ($sent->()) {
      @have = () if (/\AK,clear\z/i);
      push @have, [$1, $2] if (/\AK,([^,?]+),([^,]+)\z/i);
    }
    return @have;
  };
  $fake = FakeEZO->new (model => 'FLO', replies => {
    'Set,?' => sub {
      my ($set) = reverse grep { /\ASet,[^?]/i } $sent->();
      return '?Set,' . (defined $set ? substr ($set, 4) : $type);
    },
    'K,?' => sub { '?K,' . scalar (my @have = $kValues->()) },
    # The device answers the volume with two decimals.
    map {
      my $n = $_;
      ("K,$n" => sub {
        my $k = ($kValues->())[$n - 1];
        return sprintf '?%d:K,%.2f,%s', $n, @{$k};
      })
    } 1 .. 5
  });
  return $fake;
}

subtest 'flow meters' => sub {
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  Device::I2C->add (0x68, flowMeter ('typed', '1/4'));
  Device::I2C->add (0x6a, flowMeter ('custom', 'custom', [1, 400], [2, 800]));
  Device::I2C->add (0x6b, flowMeter ('matched', 'custom', [1.5, 450]));
  Device::I2C->add (0x6d,
    flowMeter ('longer', 'custom', [1.5, 450], [3, 900]));
  # A flow meter without a setting, which fails if it is asked for one.
  Device::I2C->add (0x6c, FakeEZO->new (model => 'FLO', replies => {
    'Set,?' => [FakeEZO::ERROR, ''], 'K,?' => [FakeEZO::ERROR, '']
  }));
  $manager = manager ({
    Typed => { Type => 'EZO_FLO', Options => ['/dev/i2c-1', 0x68],
      FlowMeterType => '1/2' },
    Custom => { Type => 'EZO_FLO', Options => ['/dev/i2c-1', 0x6a],
      KValues => [[1.5, 450], [3, 900]] },
    Matched => { Type => 'EZO_FLO', Options => ['/dev/i2c-1', 0x6b],
      KValues => [[1.5, 450]] },
    Longer => { Type => 'EZO_FLO', Options => ['/dev/i2c-1', 0x6d],
      KValues => [[1.5, 450]] },
    Left => { Type => 'EZO_FLO', Options => ['/dev/i2c-1', 0x6c] }
  });
  $manager->start;
  untilReady ($manager, qw (Typed Custom Matched Longer Left));
  # Let each process begin its set up, which it runs once, at the start.
  Mojo::IOLoop->timer (0.5 => sub { Mojo::IOLoop->stop });
  Mojo::IOLoop->start;
  is_deeply ([outcomes (map { $manager->command ($_, 'FlowMeter') }
    qw (Typed Custom Matched Longer))], [(['0']) x 4],
    'after the start, each device has the flow meter in config.json');
  is_deeply ([outcomes ($manager->command ('Left', 'FlowMeter'))], [['0']],
    'a device without one in config.json is not asked for it');
  is (path ("$dir/typed")->slurp, "Set,?\nSet,1/2\nSet,?\n",
    'a type is written if the device has another');
  is (path ("$dir/custom")->slurp, join ("\n", 'K,?', 'K,1', 'K,2',
    'K,clear', 'K,1.5,450', 'K,3,900', 'K,?', 'K,1', 'K,2') . "\n",
    'K values are cleared, then written, if the device has others');
  is (path ("$dir/matched")->slurp, "K,?\nK,1\nK,?\nK,1\n",
    'nothing is written to a device that has them, given as 1.50');
  is (path ("$dir/longer")->slurp, join ("\n", 'K,?', 'K,1', 'K,2', 'K,clear',
    'K,1.5,450', 'K,?', 'K,1') . "\n",
    'and to one that has more than config.json gives');
  is_deeply (\@warnings, [
    "Device Left needs FlowMeterType or KValues; its flow meter is left as " .
    "it is\n"
  ], 'which is warned of');
  $manager->close;
};

done_testing;
