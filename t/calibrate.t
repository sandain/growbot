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
use Mojo::JSON qw (decode_json encode_json);
use Test::Mojo;
use GrowBot::Model::Users;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

my $repo = path ($FindBin::Bin)->dirname;
my $home = path (tempdir (CLEANUP => 1));
my $data = $home->child ('data');
my $password = 'a long password';

# The devices run in processes of their own, each with a copy of these.
Device::I2C->add (0x63, FakeEZO->new (model => 'PH', replies => {
  'Cal,?'     => '?CAL,2',
  'R'         => '6.98',
  'pHext,?'   => '?pHext,0',
  'Cal,low,4' => [FakeEZO::ERROR, ''],
  # One string of calibration, then the end, in turn.
  'Export,?'  => '?EXPORT,1,12',
  'Export'    => do {
    my $exported = 0;
    sub { $exported++ % 2 ? '*DONE' : '0123456789AB' }
  }
}));
# The conductivity device can't export, and its status is how many times it
# was sent the dry point.
my $ec;
$ec = Device::I2C->add (0x64, FakeEZO->new (model => 'EC', replies => {
  'Export,?' => [FakeEZO::ERROR, ''],
  'Cal,?'    => sub { '?CAL,' . grep { /\Acal,dry\z/i } $ec->commands }
}));
Device::I2C->add (0x6c, FakeEZO->new (model => 'RGB'));
Device::I2C->add (0x67, FakeEZO->new (model => 'PMP', replies => {
  'O,?' => '?O,V,TV,ATV',
  'R'   => '0.00,0.00,0.00'
}));

$home->child ('config.json')->spew (encode_json ({
  AppName => 'Test GrowBot',
  TimeZone => 'UTC',
  DataFolder => "$data",
  RequireHTTPS => Mojo::JSON::false,
  Devices => {
    pH    => { Type => 'EZO_PH', Name => 'Reservoir pH',
      Options => ['/dev/i2c-1', 0x63] },
    EC    => { Type => 'EZO_EC', Options => ['/dev/i2c-1', 0x64] },
    Light => { Type => 'EZO_RGB', Options => ['/dev/i2c-1', 0x6c] },
    Pump  => { Type => 'EZO_PMP', Options => ['/dev/i2c-1', 0x67] }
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

# The form token on a device's calibration page.
sub token {
  my ($client, $device) = @_;
  $client->get_ok ("/device/$device/calibrate")->status_is (200);
  return $client->tx->res->dom->at ('#calibration')->attr ('data-token');
}

# Send one of the calibration page's requests, with the form token.
sub request {
  my ($client, $token, $device, $request, %fields) = @_;
  return $client->post_ok ("/device/$device/calibrate/$request" =>
    { 'X-CSRF-Token' => $token } => form => \%fields);
}

# The saved readings of the pH device, as the lines of its day files.
sub saved {
  return [map { split /\n/, path ($_)->slurp } glob "$data/pH/ph-*.txt"];
}

# The lines of the control log, without the time and the address.
sub control_log {
  my $file = $data->child ('control.log');
  return [] unless (-e $file);
  return [map { join "\t", (split /\t/)[2 .. 4] } split /\n/, $file->slurp];
}

subtest 'who may calibrate' => sub {
  my $anonymous = client ();
  $anonymous->get_ok ('/device/pH/calibrate')->status_is (302)
    ->header_is (Location => '/login?next=%2Fdevice%2FpH%2Fcalibrate',
      'anonymous visitors go to the login page');
  $anonymous->post_ok ('/device/pH/calibrate/start')->status_is (401)
    ->content_is ("Log in to see this.\n");
  $anonymous->get_ok ('/device/pH')->status_is (200)
    ->element_exists_not ('#calibrate', 'and get no link');

  my $viewer = login (client (), 'vic');
  $viewer->get_ok ('/device/pH/calibrate')->status_is (403);
  $viewer->post_ok ('/device/pH/calibrate/start')->status_is (403)
    ->content_is ("Your role doesn't allow this.\n");
  $viewer->get_ok ('/device/pH')->element_exists_not ('#calibrate',
    'viewers get no link');

  my $operator = login (client (), 'jason');
  $operator->get_ok ('/device/pH')
    ->element_exists ('a#calibrate[href="/device/pH/calibrate"]',
      'operators get a link');
  $operator->get_ok ('/device/Pump')->element_exists_not ('#calibrate',
    'but not for a pump, which is calibrated by dispensing');
  $operator->get_ok ('/device/Pump/calibrate')->status_is (404);
  $operator->get_ok ('/device/Nothing/calibrate')->status_is (404);
  $operator->post_ok ('/device/Pump/calibrate/start')->status_is (404)
    ->json_is ('/error' => 'There is no device Pump to calibrate here');
  login (client (), 'ana')->get_ok ('/device/pH/calibrate')->status_is (200,
    'admins may calibrate');
};

subtest 'the page' => sub {
  my $operator = login (client (), 'jason');
  $operator->get_ok ('/device/pH/calibrate')->status_is (200)
    ->text_is (h1 => 'Calibrate Reservoir pH')
    ->text_is (title => 'Calibrate Reservoir pH')
    ->element_exists ('#calibration[data-name="Reservoir pH"]')
    ->element_exists ('script[src="/assets/request.js"]')
    ->element_exists ('script[src="/assets/calibrate.js"]')
    ->element_exists ('#calibration-clear')
    ->element_exists_not ('#calibration-mode', 'one mode needs no choice');
  my $points = $operator->tx->res->dom->find ('.calibration-point');
  is_deeply ($points->map (attr => 'data-point')->to_array,
    [qw (mid low high)], 'the points in order');
  is_deeply ($points->map (sub { $_->at ('input')->val })->to_array,
    [7, 4, 10], 'with their usual values');
  ok (!$points->grep (sub { defined $_->attr ('hidden') })->size,
    'all shown');

  $operator->get_ok ('/device/EC/calibrate')->status_is (200);
  my $dom = $operator->tx->res->dom;
  is_deeply (
    $dom->find ('#calibration-mode option')->map (sub {
      [$_->val, $_->attr ('data-points')]
    })->to_array,
    [['', undef], ['single-point', 'dry single'],
      ['two-point', 'dry low high']],
    'a choice of modes, sorted, with none chosen');
  is_deeply (
    $dom->find ('.calibration-point')->map (sub {
      my $input = $_->at ('input');
      [$_->attr ('data-point'), $input ? $input->val : undef]
    })->to_array,
    [['dry', undef], ['low', 12880], ['high', 80000], ['single', '']],
    'points without a value, or without a usual one');

  $operator->get_ok ('/device/Light/calibrate')->status_is (200)
    ->element_exists_not ('#calibration-clear',
      'no clear for a device without a status');
};

subtest 'a calibration' => sub {
  # Only this subtest's lines.
  unlink $data->child ('control.log');
  my $operator = login (client (), 'jason');
  my $token = token ($operator, 'pH');
  my $other = login (client (), 'ana');
  my $otherToken = token ($other, 'pH');

  request ($operator, $token, 'pH', 'step', point => 'mid', value => 7)
    ->status_is (409)
    ->json_is ('/error' => 'Start calibrating Reservoir pH first');
  $operator->post_ok ('/device/pH/calibrate/start')->status_is (403)
    ->json_is ('/error' => 'The page had expired. Please reload it.');
  request ($operator, 'forged', 'pH', 'start')->status_is (403);

  request ($operator, $token, 'pH', 'start')->status_is (200)
    ->json_is ('/status' => '2');
  request ($other, $otherToken, 'pH', 'start')->status_is (409)
    ->json_is ('/error' => 'Reservoir pH is being calibrated by jason');
  request ($other, $otherToken, 'pH', 'reading')->status_is (409);
  request ($operator, $token, 'pH', 'start')->status_is (200,
    'an operator may start their own session again');

  my $before = saved ();
  request ($operator, $token, 'pH', 'reading')->status_is (200)
    ->json_is ('/reading/ph/value' => '6.98')
    ->json_is ('/reading/ph/unit' => 'pH');
  is_deeply (saved (), $before, 'the reading is not saved');

  request ($operator, $token, 'pH', 'step', point => 'mid', value => '7.00')
    ->status_is (200)->json_is ('/result' => [1])->json_is ('/status' => '2');
  request ($operator, $token, 'pH', 'step', point => 'low', value => 4)
    ->status_is (502)->json_is ('/error' => 'Syntax error');
  request ($operator, $token, 'pH', 'step', point => 'low')
    ->status_is (400)->json_is ('/error' => 'The low point needs a value');
  request ($operator, $token, 'pH', 'step', point => 'dry')
    ->status_is (400)
    ->json_is ('/error' => "Reservoir pH has no calibration point 'dry'");
  request ($operator, $token, 'pH', 'step', point => 'clear')
    ->status_is (200)->json_is ('/result' => [0])->json_is ('/status' => '2');

  request ($other, $otherToken, 'pH', 'finish')->status_is (409,
    'only the operator with the session finishes it');
  request ($operator, $token, 'pH', 'finish')->status_is (200)
    ->json_is ({});
  request ($operator, $token, 'pH', 'reading')->status_is (409,
    'no readings after finishing');
  my $saved;
  $manager->command ('pH', 'Measure')->then (sub { $saved = 1 })->wait;
  ok ($saved, 'a measurement after finishing');
  is (scalar @{saved ()}, @{$before} + 1, 'is saved');

  request ($operator, $token, 'pH', 'start')->status_is (200);
  $t->app->calibrations->{pH}{until} = time - 1;
  request ($other, $otherToken, 'pH', 'start')->status_is (200,
    'another operator may start once a session has lapsed');
  request ($other, $otherToken, 'pH', 'finish')->status_is (200);

  request ($operator, $token, 'Light', 'start')->status_is (200)
    ->json_is ('/status' => undef, 'a device without a status');
  request ($operator, $token, 'Light', 'step', point => 'clear')
    ->status_is (400, 'and without clear');
  request ($operator, $token, 'Light', 'finish')->status_is (200);

  is_deeply (control_log (), [
    "jason\tlogin\tlogged in",
    "ana\tlogin\tlogged in",
    "jason\tcalibrate\tpH: refused: the page had expired",
    "jason\tcalibrate\tpH: refused: the page had expired",
    "jason\tcalibrate\tpH: started",
    "jason\tcalibrate\tpH: started",
    "jason\tcalibrate\tpH mid 7.00: calibrated",
    "jason\tcalibrate\tpH low 4: Syntax error",
    "jason\tcalibrate\tpH clear: cleared",
    "jason\tcalibrate\tpH: finished",
    "jason\tcalibrate\tpH: started",
    "ana\tcalibrate\tpH: started",
    "ana\tcalibrate\tpH: finished",
    "jason\tcalibrate\tLight: started",
    "jason\tcalibrate\tLight: finished"
  ], 'the control log');
};

subtest 'backups' => sub {
  # Only this subtest's backups and control log.
  $data->child ('pH', 'calibration')->remove_tree;
  unlink $data->child ('control.log');
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  my $operator = login (client (), 'jason');
  my $token = token ($operator, 'pH');
  my $backups = $operator->tx->res->dom->at ('#calibration-backups');
  is ($backups->attr ('data-backups'), '[]',
    'the page lists the backups, none yet');
  $operator->get_ok ('/device/Light/calibrate')
    ->element_exists_not ('#calibration-backups')
    ->content_like (qr/a change can't be undone/,
      'and says when a device has none');

  request ($operator, $token, 'pH', 'start')->status_is (200)
    ->json_is ('/backups' => []);
  request ($operator, $token, 'pH', 'step', point => 'mid', value => '7.00')
    ->status_is (200)->json_is ('/backups/0/change' => 'mid 7.00')
    ->json_is ('/backups/0/user' => 'jason')
    ->json_like ('/backups/0/name' => qr/\A\d{4}-\d\d-\d\dT\d\d-\d\d-\d\d\z/,
      'named by the time');
  my $first = $operator->tx->res->json ('/backups/0/name');
  is_deeply (
    decode_json ($data->child ('pH', 'calibration', "$first.json")->slurp),
    {
      Time => $operator->tx->res->json ('/backups/0/time'),
      User => 'jason', Change => 'mid 7.00', Calibration => ['0123456789AB']
    }, 'a backup is taken before each change');
  request ($operator, $token, 'pH', 'step', point => 'high', value => 10)
    ->status_is (200);
  is_deeply ([map { $_->{change} } @{$operator->tx->res->json ('/backups')}],
    ['high 10', 'mid 7.00'], 'newest first');

  request ($operator, $token, 'pH', 'restore')->status_is (404)
    ->json_is ('/error' => 'There is no backup  of Reservoir pH');
  request ($operator, $token, 'pH', 'restore', backup => '../../users')
    ->status_is (404, 'a name that would leave the folder');
  request ($operator, $token, 'pH', 'restore', backup => $first)
    ->status_is (200)->json_is ('/result' => [1])->json_is ('/status' => '2')
    ->json_is ('/backups/0/change' => "restore $first",
      'a restore is backed up too');

  # Before the first point, a device has no calibration to export.
  $data->child ('pH', 'calibration', '2020-01-01T00-00-00.json')->spew (
    encode_json ({ Time => '2020-01-01T00:00:00Z', User => 'ana',
      Change => 'mid 7.00', Calibration => [] })
  );
  request ($operator, $token, 'pH', 'restore', backup => '2020-01-01T00-00-00')
    ->status_is (200)->json_is ('/result' => [0],
      'restoring an empty backup clears the calibration');
  $data->child ('pH', 'calibration', '2020-01-02T00-00-00.json')
    ->spew (encode_json ({ Time => '2020-01-02T00:00:00Z', User => 'ana',
      Change => 'mid 7.00', Calibration => ['not a string of the device'] }));
  @warnings = ();
  request ($operator, $token, 'pH', 'restore', backup => '2020-01-02T00-00-00')
    ->status_is (404, 'a file that is not a backup');
  like ("@warnings",
    qr/Device pH: Backup \S+ of Reservoir pH is not a calibration/,
    'is left out, with a warning');
  request ($operator, $token, 'pH', 'finish')->status_is (200);
  request ($operator, $token, 'pH', 'restore', backup => $first)
    ->status_is (409, 'restoring needs a session');

  request ($operator, $token, 'EC', 'start')->status_is (200)
    ->json_is ('/status' => '0');
  request ($operator, $token, 'EC', 'step', point => 'dry')->status_is (502)
    ->json_is ('/error' =>
      "Unable to back up the calibration, so it wasn't changed: Syntax error");
  request ($operator, $token, 'EC', 'start')->status_is (200)
    ->json_is ('/status' => '0', 'a change whose backup failed is not made');
  request ($operator, $token, 'EC', 'finish')->status_is (200);

  request ($operator, $token, 'Light', 'start')->status_is (200);
  request ($operator, $token, 'Light', 'step', point => 'single')
    ->status_is (200, 'a device that cannot export is changed without one')
    ->json_is ('/backups' => []);
  request ($operator, $token, 'Light', 'restore', backup => $first)
    ->status_is (400)->json_is ('/error' =>
      "Light can't export its calibration, so it can't be restored");
  request ($operator, $token, 'Light', 'finish')->status_is (200);

  my @outcomes;
  Mojo::Promise->all_settled (
    $manager->backupCalibration ('Light', 'jason', 'single'),
    $manager->restoreCalibration ('pH', '../calibration/2020-01-01T00-00-00')
  )->then (sub { @outcomes = map { $_->{reason}[0] } @_ })->wait;
  is_deeply (\@outcomes, [
    "Light can't export its calibration",
    'There is no backup ../calibration/2020-01-01T00-00-00 of Reservoir pH'
  ], 'the device manager checks them too, and the name of a backup');
  my @names;
  Mojo::Promise->all (map {
    $manager->backupCalibration ('pH', 'jason', "test $_")
  } 1, 2)->then (sub { @names = map { $_->[0] } @_ })->wait;
  isnt ($names[0], $names[1], 'two backups in the same second are both kept');

  my @log = @{control_log ()};
  is_deeply ([grep { !/\tlogin\t/ } @log], [
    "jason\tcalibrate\tpH: started",
    "jason\tcalibrate\tpH mid 7.00: calibrated",
    "jason\tcalibrate\tpH high 10: calibrated",
    "jason\tcalibrate\tpH restore $first: restored",
    "jason\tcalibrate\tpH restore 2020-01-01T00-00-00: restored",
    "jason\tcalibrate\tpH: finished",
    "jason\tcalibrate\tEC: started",
    "jason\tcalibrate\tEC dry: Unable to back up the calibration, so it " .
      "wasn't changed: Syntax error",
    "jason\tcalibrate\tEC: started",
    "jason\tcalibrate\tEC: finished",
    "jason\tcalibrate\tLight: started",
    "jason\tcalibrate\tLight single: calibrated",
    "jason\tcalibrate\tLight: finished"
  ], 'the control log');
};

$manager->close;
is (path ("$home/warnings")->slurp, '', 'the devices warned of nothing');

done_testing;
