use strict;
use warnings;
use utf8;
use v5.14;

use FindBin;
use lib "$FindBin::Bin/lib";

use Test::More;

BEGIN {
  foreach my $module (qw (Test::Mojo DateTime DateTime::Format::ISO8601)) {
    eval "require $module; 1" or plan skip_all => "$module is not installed";
  }
  plan skip_all => "this system's crypt has no yescrypt"
    unless ((crypt ('x', '$y$j9T$' . ('.' x 22)) // '') =~ /\A\$y\$/);
}

use Device::I2C;
use FakeEZO;
use File::Temp qw (tempdir);
use Mojo::File qw (path);
use Mojo::IOLoop;
use Mojo::JSON qw (encode_json true false);
use Test::Mojo;
use GrowBot::Model::Users;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

my $repo = path ($FindBin::Bin)->dirname;
my $home = path (tempdir (CLEANUP => 1));
my $data = $home->child ('data');
my $password = 'a long password';

# The devices run in processes of their own, each with a copy of these. A
# pump is dispensing from a dose until it is stopped. Its pause carries on a
# paused dose, and fails without a dose, as a real pump's does. It is
# calibrated by a calibration since the last clear.
sub pump {
  my (%replies) = @_;
  my $paused = 0;
  my $fake;
  my $dispensing = sub {
    my @doses = grep { /\A(?:D,[^?]|DC,[^?]|X\z)/i } $fake->commands;
    return (@doses && $doses[-1] !~ /\AX\z/i) ? 1 : 0;
  };
  my $calibrated = sub {
    my @calibrations = grep { /\ACal,(?!\?)/i } $fake->commands;
    return (@calibrations && $calibrations[-1] !~ /\ACal,clear\z/i) ? 1 : 0;
  };
  $fake = FakeEZO->new (model => 'PMP', replies => {
    'O,?'   => '?O,V,TV,ATV',
    'R'     => '0.00,0.00,0.00',
    'D,?'   => sub { '?D,2.50,' . $dispensing->() },
    'TV,?'  => '?TV,12.50',
    'P'     => sub {
      return [FakeEZO::ERROR, ''] unless ($dispensing->() || $paused);
      $paused = !$paused;
      return '';
    },
    'P,?'   => sub { '?P,' . ($paused ? 1 : 0) },
    'X'     => sub { $paused = 0; '' },
    'Cal,?' => sub { '?CAL,' . $calibrated->() },
    %replies
  });
  return $fake;
}
Device::I2C->add (0x63, FakeEZO->new (model => 'PH', replies => {
  'R' => '6.98'
}));
# A dose of 1 mL fails in the pump, and so does a calibration with 1 mL.
Device::I2C->add (0x67, pump (
  'D,1' => [FakeEZO::ERROR, ''], 'Cal,1' => [FakeEZO::ERROR, '']
));
# Its total fails.
Device::I2C->add (0x69, pump ('TV,?' => [FakeEZO::ERROR, '']));

$home->child ('config.json')->spew (encode_json ({
  AppName => 'Test GrowBot',
  TimeZone => 'UTC',
  DataFolder => "$data",
  RequireHTTPS => Mojo::JSON::false,
  Devices => {
    pH   => { Type => 'EZO_PH', Options => ['/dev/i2c-1', 0x63] },
    Pump => { Type => 'EZO_PMP', Name => 'pH down',
      Options => ['/dev/i2c-1', 0x67],
      Limits => { Dose => 5, Day => 20 } },
    Free => { Type => 'EZO_PMP', Options => ['/dev/i2c-1', 0x69] }
  }
}));
my $users = GrowBot::Model::Users->new ($home->child ('users.json')->to_string);
$users->setUser (@{$_}) foreach (
  ['jason', 'operator', $password], ['ana', 'admin', $password],
  ['vic', 'viewer', $password]
);

my $t = do {
  local $ENV{MOJO_HOME} = "$home";
  Test::Mojo->new ('GrowBot::App');
};
$t->app->renderer->paths (["$repo/templates"]);
$t->app->static->paths (["$repo/public"]);
$t->app->log->level ('fatal');
$t->app->secrets (['test secret']);
my $manager = $t->app->device_manager;

# What the device processes warn about goes to a file.
open my $stderr, '>&', \*STDERR or die $!;
open STDERR, '>', "$home/warnings" or die $!;
$manager->start;
open STDERR, '>&', $stderr or die $!;

# Wait until the devices are ready for commands.
{
  my $timeout = Mojo::IOLoop->timer (15 => sub {
    Mojo::IOLoop->stop;
    die "The devices are not ready\n";
  });
  my $check = Mojo::IOLoop->recurring (0.05 => sub {
    Mojo::IOLoop->stop
      unless (grep { !$manager->{ready}{$_} } $manager->devices);
  });
  Mojo::IOLoop->start;
  Mojo::IOLoop->remove ($_) foreach ($timeout, $check);
}

# Another test client of the same GrowBot, with cookies of its own.
sub client {
  return Test::Mojo->new ($t->app);
}

# Log in with the login page's form.
sub login {
  my ($client, $name) = @_;
  $client->get_ok ('/login')->status_is (200);
  my $token = $client->tx->res->dom->at ('input[name="csrf_token"]')->val;
  $client->post_ok ('/login' => form => {
    csrf_token => $token, name => $name, password => $password
  })->status_is (302);
  return $client;
}

# The form token on a pump's dosing page.
sub token {
  my ($client, $device) = @_;
  $client->get_ok ("/device/$device/dose")->status_is (200);
  return $client->tx->res->dom->at ('#dosing')->attr ('data-token');
}

# Send one of the dosing page's requests, with the form token.
sub request {
  my ($client, $token, $device, $request, %fields) = @_;
  return $client->post_ok ("/device/$device/dose/$request" =>
    { 'X-CSRF-Token' => $token } => form => \%fields);
}

# The lines of the control log, without the time and the address, nor the
# logins.
sub control_log {
  my $file = $data->child ('control.log');
  return [] unless (-e $file);
  return [grep { !/\tlogin\t/ }
    map { join "\t", (split /\t/)[2 .. 4] } split /\n/, $file->slurp];
}

subtest 'who may dose' => sub {
  my $anonymous = client ();
  $anonymous->get_ok ('/device/Pump/dose')->status_is (302)
    ->header_is (Location => '/login?next=%2Fdevice%2FPump%2Fdose',
      'anonymous visitors go to the login page');
  $anonymous->post_ok ('/device/Pump/dose/status')->status_is (401)
    ->content_is ("Log in to see this.\n");
  $anonymous->get_ok ('/device/Pump')->status_is (200)
    ->element_exists_not ('#dose', 'and get no link');

  my $viewer = login (client (), 'vic');
  $viewer->get_ok ('/device/Pump/dose')->status_is (403);
  $viewer->post_ok ('/device/Pump/dose/status')->status_is (403)
    ->content_is ("Your role doesn't allow this.\n");
  $viewer->get_ok ('/device/Pump')->element_exists_not ('#dose',
    'viewers get no link');

  my $operator = login (client (), 'jason');
  $operator->get_ok ('/device/Pump')
    ->element_exists ('a#dose[href="/device/Pump/dose"]',
      'operators get a link');
  $operator->get_ok ('/device/pH')->element_exists_not ('#dose',
    'but not for a device that is not a pump');
  $operator->get_ok ('/device/pH/dose')->status_is (404);
  $operator->get_ok ('/device/Nothing/dose')->status_is (404);
  $operator->post_ok ('/device/pH/dose/status')->status_is (404)
    ->json_is ('/error' => 'There is no pump pH to dose');
  login (client (), 'ana')->get_ok ('/device/Pump/dose')->status_is (200,
    'admins may dose');
};

subtest 'the page' => sub {
  my $operator = login (client (), 'jason');
  $operator->get_ok ('/device/Pump/dose')->status_is (200)
    ->text_is (h1 => 'Dose pH down')
    ->text_is (title => 'Dose pH down')
    ->element_exists ('#dosing[data-name="pH down"]')
    ->element_exists ('script[src="/assets/request.js"]')
    ->element_exists ('script[src="/assets/dose.js"]')
    ->element_exists ('#dosing[data-day="20"]',
      "the day's limit, for the script")
    ->element_exists ('#dosing-pause[disabled]',
      'no pause until the script knows there is a dose');
  my $dom = $operator->tx->res->dom;
  is_deeply ($dom->find ('#dosing-limits li')->map ('text')->to_array,
    ['At most 5 mL a dose', 'At most 20 mL in any 24 hours'], 'the limits');
  is_deeply ($dom->find ('#dosing-mode option')->map ('val')->to_array,
    [qw (volume time rate)], 'the ways to dose');

  $operator->get_ok ('/device/Free/dose')->status_is (200)
    ->text_is ('#dosing-limits' => 'This pump has no limits.')
    ->element_exists ('#dosing[data-day=""]');
};

subtest 'dosing' => sub {
  # Only this subtest's lines.
  unlink $data->child ('control.log');
  my $operator = login (client (), 'jason');
  my $token = token ($operator, 'Pump');

  $operator->post_ok ('/device/Pump/dose/status')->status_is (403)
    ->json_is ('/error' => 'The page had expired. Please reload it.');
  request ($operator, 'forged', 'Pump', 'dispense', mode => 'volume',
    volume => 1)->status_is (403);

  request ($operator, $token, 'Pump', 'status')->status_is (200)->json_is ({
    volume => 2.5, dispensing => false, paused => false, total => 12.5,
    calibration => 0, dosed => 0
  });
  request ($operator, $token, 'Pump', 'pause')->status_is (409)
    ->json_is ('/error' => 'Pump has no dose to pause');

  request ($operator, $token, 'Pump', 'dispense', mode => 'volume',
    volume => 4)->status_is (200)->json_has ('/result');
  request ($operator, $token, 'Pump', 'dispense', mode => 'time',
    volume => 2, minutes => 10)->status_is (200);
  request ($operator, $token, 'Pump', 'dispense', mode => 'rate',
    rate => 0.5, minutes => 10)->status_is (200);
  request ($operator, $token, 'Pump', 'status')->status_is (200)
    ->json_is ('/dosed' => 11, 'each dose is counted, a rate by its volume')
    ->json_is ('/dispensing' => true);

  request ($operator, $token, 'Pump', 'dispense', mode => 'volume',
    volume => 6)->status_is (400)->json_is ('/error' =>
    "Device Pump can't dispense 6 mL: its limit is 5 mL a dose");
  request ($operator, $token, 'Pump', 'dispense', mode => 'rate',
    rate => 1, minutes => 10)->status_is (400)->json_is ('/error' =>
    "Device Pump can't dispense 10 mL: its limit is 5 mL a dose");
  request ($operator, $token, 'Pump', 'dispense', mode => 'volume',
    volume => 'lots')->status_is (400)->json_is ('/error' =>
    "Device Pump can't dispense 'lots': not a number");
  request ($operator, $token, 'Pump', 'dispense', mode => 'volume',
    volume => 1)->status_is (502)->json_is ('/error' => 'Syntax error',
    'a pump that fails');
  request ($operator, $token, 'Pump', 'dispense', mode => 'volume',
    volume => 5)->status_is (200);
  request ($operator, $token, 'Pump', 'dispense', mode => 'volume',
    volume => 5)->status_is (400)->json_is ('/error' =>
    "Device Pump can't dispense 5 mL: it has dispensed 17 mL in the last " .
    '24 hours, and its limit is 20 mL');

  request ($operator, $token, 'Pump', 'dispense', mode => 'volume')
    ->status_is (400)->json_is ('/error' => 'The dose needs a volume');
  request ($operator, $token, 'Pump', 'dispense', mode => 'time', volume => 2)
    ->status_is (400)->json_is ('/error' => 'The dose needs a time');
  request ($operator, $token, 'Pump', 'dispense', mode => 'rate',
    minutes => 2)->status_is (400)
    ->json_is ('/error' => 'The dose needs a rate');
  request ($operator, $token, 'Pump', 'dispense', mode => 'forever')
    ->status_is (400)
    ->json_is ('/error' => "There is no way to dose 'forever'");

  request ($operator, $token, 'Free', 'dispense', mode => 'volume',
    volume => 500)->status_is (200, 'a pump without limits doses anything');
  request ($operator, $token, 'Free', 'status')->status_is (502)
    ->json_is ('/error' => 'Syntax error', 'a pump that fails to answer');

  request ($operator, $token, 'Pump', 'pause')->status_is (200)
    ->json_is ({ paused => true });
  request ($operator, $token, 'Pump', 'status')->json_is ('/paused' => true);
  request ($operator, $token, 'Pump', 'pause')->status_is (200)
    ->json_is ('' => { paused => false }, 'pausing again carries on');
  request ($operator, $token, 'Pump', 'stop')->status_is (200)->json_is ({});
  request ($operator, $token, 'Pump', 'pause')->status_is (409,
    'nor after a dose is stopped');

  is_deeply (control_log (), [
    "jason\tdose\tPump: refused: the page had expired",
    "jason\tdose\tPump: refused: the page had expired",
    "jason\tdose\tPump pause: Pump has no dose to pause",
    "jason\tdose\tPump Dispense 4: dispensing",
    "jason\tdose\tPump Dispense 2 10: dispensing",
    "jason\tdose\tPump DispenseConstant 0.5 10: dispensing",
    "jason\tdose\tPump Dispense 6: Device Pump can't dispense 6 mL: its " .
      'limit is 5 mL a dose',
    "jason\tdose\tPump DispenseConstant 1 10: Device Pump can't dispense " .
      '10 mL: its limit is 5 mL a dose',
    "jason\tdose\tPump Dispense lots: Device Pump can't dispense 'lots': " .
      'not a number',
    "jason\tdose\tPump Dispense 1: Syntax error",
    "jason\tdose\tPump Dispense 5: dispensing",
    "jason\tdose\tPump Dispense 5: Device Pump can't dispense 5 mL: it has " .
      'dispensed 17 mL in the last 24 hours, and its limit is 20 mL',
    "jason\tdose\tFree Dispense 500: dispensing",
    "jason\tdose\tPump: paused",
    "jason\tdose\tPump: carried on",
    "jason\tdose\tPump: stopped",
    "jason\tdose\tPump pause: Pump has no dose to pause"
  ], 'the control log');
};

subtest 'checking a dose' => sub {
  ok (eval { $manager->checkDose ('Pump', 'Dispense', 3); 1 },
    'a dose that reaches the day limit');
  ok (!eval { $manager->checkDose ('Pump', 'Dispense', 4) },
    'a dose past the day limit');
  is ($@, "Device Pump can't dispense 4 mL: it has dispensed 17 mL in the " .
    "last 24 hours, and its limit is 20 mL\n", 'is refused as a dose would be');
  ok (!eval { $manager->checkDose ('Pump', 'Dispense', 6) },
    'a dose past the dose limit');
  is ($@, "Device Pump can't dispense 6 mL: its limit is 5 mL a dose\n",
    'is refused');
  is ($manager->dosed ('Pump'), 17, 'nothing is dosed or recorded');
  ok (eval { $manager->checkDose ('Free', 'Dispense', 500); 1 },
    'a pump without limits');
  ok (!eval { $manager->checkDose ('Nothing', 'Dispense', 2) },
    'a dose from no device');
  is ($@, "There is no device Nothing\n", 'is refused');
  my @warnings;
  {
    local $SIG{__WARN__} = sub { push @warnings, @_ };
    ok (eval { $manager->checkDose ('Pump', 'Dispense'); 1 },
      'a question is not a dose');
  }
  is_deeply (\@warnings, [], 'and has no volume to check');
};

subtest 'the day limit' => sub {
  my $operator = login (client (), 'jason');
  my $token = token ($operator, 'Pump');
  request ($operator, $token, 'Pump', 'dispense', mode => 'volume',
    volume => 0.1)->status_is (200) foreach (1, 2);
  # 17 + 0.1 + 0.1 + 2.8 is 20, but a little more in floating point.
  ok ($manager->dosed ('Pump') + 2.8 > 20, 'the sum of fractions is over');
  ok (eval { $manager->checkDose ('Pump', 'Dispense', 2.8); 1 },
    'but the dose that reaches the limit is checked as reaching it');
  request ($operator, $token, 'Pump', 'dispense', mode => 'volume',
    volume => 2.8)->status_is (200, 'and is sent');
};

subtest 'calibrating' => sub {
  # Only this subtest's lines.
  unlink $data->child ('control.log');
  my $operator = login (client (), 'jason');
  my $token = token ($operator, 'Pump');
  $operator->element_exists ('#dosing-calibrate')
    ->element_exists ('#dosing-clear', 'the page calibrates');

  request ($operator, 'forged', 'Pump', 'calibrate', volume => 9.8)
    ->status_is (403);
  request ($operator, $token, 'Pump', 'calibrate', volume => 9.8)
    ->status_is (200)->json_is ('' => { result => [1], calibration => 1 });
  request ($operator, $token, 'Pump', 'status')
    ->json_is ('/calibration' => 1, 'the status says so');
  request ($operator, $token, 'Pump', 'calibrate')->status_is (400)
    ->json_is ('/error' => 'The calibration needs the volume that came out');
  request ($operator, $token, 'Pump', 'calibrate', volume => 'lots')
    ->status_is (400)->json_is ('/error' =>
    "The volume that came out, 'lots', is not a number");
  request ($operator, $token, 'Pump', 'calibrate', volume => 1)
    ->status_is (502)
    ->json_is ('/error' => 'Syntax error', 'a pump that fails');
  request ($operator, $token, 'Pump', 'calibrate', clear => 1)
    ->status_is (200)->json_is ('' => { result => [0], calibration => 0 });

  is_deeply (control_log (), [
    "jason\tcalibrate\tPump: refused: the page had expired",
    "jason\tcalibrate\tPump single 9.8: calibrated",
    "jason\tcalibrate\tPump single 1: Syntax error",
    "jason\tcalibrate\tPump clear: cleared"
  ], 'the control log');
};

$manager->close;
is (path ("$home/warnings")->slurp, '', 'the devices warned of nothing');

done_testing;
