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
use Cwd;
use FakeEZO;
use File::Temp qw (tempdir);
use Mojo::File qw (path);
use Mojo::IOLoop;
use Mojo::JSON qw (decode_json encode_json from_json);
use Test::Mojo;
use GrowBot::Model::Users;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

my $repo = path ($FindBin::Bin)->dirname;
my $home = path (tempdir (CLEANUP => 1));
my $data = $home->child ('data');
my $password = 'a long password';

# The devices run in processes of their own, each with a copy of these. A
# pump has a dose from when it is sent until it is stopped, and is dispensing
# it unless it is paused.
sub pump {
  my (%replies) = @_;
  my $paused = 0;
  my $fake;
  $fake = FakeEZO->new (model => 'PMP', replies => {
    'O,?' => '?O,V,TV,ATV',
    'R'   => '0.00,0.00,0.00',
    'D,?' => sub {
      my @doses = grep { /\A(?:D,[^?]|X\z)/i } $fake->commands;
      my $dose = @doses && $doses[-1] !~ /\AX\z/i;
      return '?D,2.50,' . (($dose && !$paused) ? 1 : 0);
    },
    'P'   => sub { $paused = !$paused; '' },
    'P,?' => sub { '?P,' . ($paused ? 1 : 0) },
    'X'   => sub { $paused = 0; '' },
    %replies
  });
  return $fake;
}
Device::I2C->add (0x63, FakeEZO->new (model => 'PH', replies => {
  'R' => '6.98', 'pHext,?' => '?pHext,0'
}));
Device::I2C->add (0x66, FakeEZO->new (model => 'RTD', replies => {
  'R' => '21.50'
}));
Device::I2C->add (0x67, pump ());
# This pump can't say whether it is dispensing until the file answers exists.
my $answers = $home->child ('answers');
Device::I2C->add (0x69, pump ('D,?' => sub {
  -e $answers ? '?D,0.00,0' : [FakeEZO::ERROR, '']
}));

# Spare has no device at its address, so it fails to start, and as it isn't
# running, it can't be dosing.
my $config = {
  AppName => 'Test GrowBot',
  TimeZone => 'UTC',
  DataFolder => "$data",
  RequireHTTPS => Mojo::JSON::false,
  Devices => {
    pH    => { Type => 'EZO_PH', Options => ['/dev/i2c-1', 0x63],
      Comment => 'Kept, though the page does not show it' },
    Pump  => { Type => 'EZO_PMP', Name => 'Base pump',
      Options => ['/dev/i2c-1', 0x67] },
    Mute  => { Type => 'EZO_PMP', Name => 'Acid pump',
      Options => ['/dev/i2c-1', 0x69] },
    Spare => { Type => 'EZO_PMP', Options => ['/dev/i2c-1', 0x70] }
  }
};
$home->child ('config.json')->spew (encode_json ($config));
my $users = GrowBot::Model::Users->new ($home->child ('users.json')->to_string);
$users->setUser (@{$_}) foreach (
  ['ana', 'admin', $password], ['jason', 'operator', $password],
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

# Run the event loop until the given devices are ready for commands.
sub untilReady {
  my @devices = @_;
  my $timeout = Mojo::IOLoop->timer (15 => sub {
    Mojo::IOLoop->stop;
    die "The devices are not ready\n";
  });
  my $check = Mojo::IOLoop->recurring (0.05 => sub {
    Mojo::IOLoop->stop unless (grep { !$manager->running ($_) } @devices);
  });
  Mojo::IOLoop->start;
  Mojo::IOLoop->remove ($_) foreach ($timeout, $check);
}
untilReady (qw (pH Pump Mute));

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

# The form token on the configuration page.
sub token {
  my ($client) = @_;
  $client->get_ok ('/configure')->status_is (200);
  return $client->tx->res->dom->at ('#config')->attr ('data-token');
}

# Send one of the configuration page's requests, with the devices, and any
# settings, as JSON, and any other headers.
sub request {
  my ($client, $token, $request, $devices, $settings, $headers) = @_;
  my %form = (devices => ref $devices ? encode_json ($devices) : $devices);
  $form{settings} = ref $settings ? encode_json ($settings) : $settings
    if (defined $settings);
  return $client->post_ok ("/configure/$request" =>
    { 'X-CSRF-Token' => $token, %{$headers // {}} } => form => \%form);
}

# The lines of the control log, without the time and the address, nor the
# logins.
sub control_log {
  my $file = $data->child ('control.log');
  return [] unless (-e $file);
  return [grep { !/\tlogin\t/ }
    map { join "\t", (split /\t/)[2 .. 4] } split /\n/, $file->slurp];
}

# The devices in config.json.
sub saved {
  return decode_json ($home->child ('config.json')->slurp)->{Devices};
}

subtest 'only admins' => sub {
  my $anonymous = client ();
  $anonymous->get_ok ('/configure')->status_is (302);
  $anonymous->post_ok ('/configure/check')->status_is (401);
  $anonymous->get_ok ('/')->element_exists_not ('#configure',
    'no link for a visitor who is not logged in');
  foreach my $name (qw (vic jason)) {
    my $client = login (client (), $name);
    $client->get_ok ('/configure')->status_is (403);
    $client->post_ok ('/configure/check')->status_is (403);
    $client->post_ok ('/configure/save')->status_is (403);
    $client->get_ok ('/')->element_exists_not ('#configure',
      "no link for $name");
  }
  my $admin = login (client (), 'ana');
  $admin->get_ok ('/')->element_exists ('#configure[href="/configure"]',
    'a link for an admin');
};

subtest 'the page' => sub {
  my $admin = login (client (), 'ana');
  $admin->get_ok ('/configure')->status_is (200)
    ->element_exists ('#config[data-token]')
    ->element_exists ('#general-pane #config-general')
    ->element_exists ('#devices-pane #config-add')
    ->element_exists ('#devices-pane #config-devices')
    ->element_exists ('#rules-pane #config-add-rule')
    ->element_exists ('#rules-pane #config-rules')
    ->element_exists ('#config-save')
    ->element_exists_not ('.tab-pane #config-save', 'Save is for every tab')
    ->element_exists ('script[src="/assets/request.js"]')
    ->element_exists ('script[src="/assets/configure.js"]');
  my $page = from_json ($admin->tx->res->dom->at ('#config-data')->text);
  is_deeply ($page->{devices}, $config->{Devices},
    'the devices as config.json has them');
  is_deeply ($page->{settings}, {
    AppName => 'Test GrowBot', AdminEmail => undef, TimeZone => 'UTC',
    DataFolder => "$data", Listen => undef,
    RequireHTTPS => Mojo::JSON::false,
    TrustedProxies => undef, AutomaticResponses => undef, Rules => undef
  }, 'the settings as config.json has them');
  is_deeply ($page->{defaults}, {
    AppName => 'GrowBot', TimeZone => 'UTC', RequireHTTPS => 1,
    TrustedProxies => [], Listen => ['http://*:8080'],
    DataFolder => getcwd . '/data', AutomaticResponses => 1
  }, 'and the defaults of those that have one');
  is_deeply ([grep { /\A(?:UTC|America\/Denver)\z/ } @{$page->{timeZones}}],
    ['America/Denver', 'UTC'], 'the names of the time zones');
  is_deeply ($page->{types}{EZO_PMP}{Options}, [qw (bus address)],
    "the words of a type's options");
  is_deeply ($page->{types}{CPU}{Options},
    [qw (chip device value type unit min max)], 'those of lm-sensors');
  is_deeply ([map { $page->{types}{$_}{Dispense} } qw (EZO_PMP EZO_PH)],
    [1, 0], 'whether a type can dispense');
  is_deeply ([map { $page->{types}{$_}{FlowMeterTypes} } qw (EZO_FLO EZO_PH)],
    [[qw (1/4 3/8 1/2 3/4)], undef], 'the flow meter types of a type with one');
  is_deeply ($page->{types}{EZO_PH}{Measurements}{ph},
    { Name => 'pH', Unit => '', Format => '%.2f', Minimum => 0.001,
      Maximum => 14 }, "a type's measurement defaults");
  is_deeply ($page->{types}{EZO_PH}{Dashboard}, ['ph'], 'and its dashboard');
  is_deeply ([map { $page->{types}{$_}{Capture} } qw (V4L2 EZO_PH)],
    [1, 0], 'whether a type takes pictures');
  $data->child ('EZO_PH_01')->make_path;
  $data->child ('control.log')->touch;
  $admin->get_ok ('/configure');
  is_deeply (from_json ($admin->tx->res->dom->at ('#config-data')->text)
    ->{usedKeys}, [qw (EZO_PH_01 Mute Pump Spare pH)],
    'the keys of the devices, and of a removed one with data');
  $data->child ('EZO_PH_01')->remove_tree;
  $admin->get_ok ('/configure')
    ->element_exists ('#device-menu a[href="/device/pH"]',
      'the menu that the script updates');
  $admin->get_ok ('/assets/configure.js')->status_is (200);
};

subtest 'checking' => sub {
  my $admin = login (client (), 'ana');
  my $token = token ($admin);
  unlink $data->child ('control.log');
  request ($admin, 'forged', 'check', {})->status_is (403);
  request ($admin, $token, 'check', '{"pH":')->status_is (400)
    ->json_is ('/error' => 'The devices are not a JSON object');
  request ($admin, $token, 'check', '[]')->status_is (400);
  request ($admin, $token, 'check', {
    %{$config->{Devices}},
    pH => { %{$config->{Devices}{pH}}, Name => 'Tank' },
    'a.b' => { Type => 'EZO_RTD' }
  })->status_is (200)->json_is ('' => {
    warnings => [
      "Device 'a.b': a key can't be empty, or have a dot, a slash, or a " .
      'control character'
    ],
    settings => [], added => [], changed => ['pH'], removed => []
  }, 'the warnings and the changes');
  is_deeply (saved (), $config->{Devices}, 'nothing is saved');
  is ($manager->{config}{Devices}{pH}{Name}, 'pH', 'nor applied');
  is_deeply (control_log (),
    ["ana\tconfig\tDevices: refused: the page had expired"],
    'only the forged request is logged');
};

subtest 'refused' => sub {
  my $admin = login (client (), 'ana');
  my $token = token ($admin);
  unlink $data->child ('control.log');
  my %devices = %{$config->{Devices}};
  request ($admin, 'forged', 'save', \%devices)->status_is (403);
  request ($admin, $token, 'save', {
    %devices,
    Spare => { Type => 'EZO_RTD', Name => 'Room', Options => '/dev/i2c-1' }
  })->status_is (400)->json_is ('' => {
    error => 'The configuration has problems, so nothing was saved',
    warnings => ['Device Room: Options is not a list of values']
  }, "a configuration with a warning, which has the device's new name");

  # A pump with a dose running, and devices with calibration sessions, all of
  # which are refused.
  my $dosed;
  $manager->command ('Pump', 'Dispense', 2)->then (sub { $dosed = 1 })->wait;
  ok ($dosed, 'a dose is running');
  $t->app->calibrations->{$_} = { user => 'jason', until => time + 60 }
    foreach (qw (Mute pH));
  my $busy = 'Acid pump is being calibrated by jason; pH is being calibrated ' .
    'by jason; Base pump has a dose running or paused';
  request ($admin, $token, 'save', {
    %devices,
    Mute => { %{$devices{Mute}}, Name => 'Quiet' },
    pH => { %{$devices{pH}}, Name => 'Tank' },
    Pump => { %{$devices{Pump}}, Limits => { Dose => 5 } }
  })->status_is (409)->json_is ('/error' => $busy, "the devices' saved names");
  # A paused dose.
  $manager->command ('Pump', 'DispensePause')->wait;
  $t->app->calibrations->{$_}{until} = time - 1 foreach (qw (Mute pH));
  request ($admin, $token, 'save', {
    %devices, Pump => { %{$devices{Pump}}, Limits => { Dose => 5 } }
  })->status_is (409)->json_is (
    '/error' => 'Base pump has a dose running or paused',
    'a paused dose, without the lapsed session'
  );
  request ($admin, $token, 'save', { %devices, Mute => undef })
    ->status_is (400, "a device that isn't an object");
  my %withoutMute = %devices;
  delete $withoutMute{Mute};
  request ($admin, $token, 'save', \%withoutMute)->status_is (502)
    ->json_is ('/error' => 'Unable to tell whether Acid pump is dosing: ' .
      'Syntax error');
  is_deeply (saved (), $config->{Devices}, 'nothing is saved');
  is ($manager->{config}{Devices}{pH}{Name}, 'pH', 'nor applied');
  is_deeply (control_log (), [
    "ana\tconfig\tDevices: refused: the page had expired",
    "ana\tconfig\tDevices: refused: Device Spare: Options is not a list of " .
      'values, ignored',
    "ana\tconfig\tDevices: refused: Mute is being calibrated by jason; pH is " .
      'being calibrated by jason; Pump has a dose running or paused',
    "ana\tconfig\tDevices: refused: Pump has a dose running or paused",
    "ana\tconfig\tDevices: refused: Device Mute is not an object, ignored",
    "ana\tconfig\tDevices: Unable to tell whether Mute is dosing: " .
      'Syntax error'
  ], "the control log, with the devices' keys");

  # Once the dose is stopped, the pump isn't busy.
  $manager->command ('Pump', 'DispenseStop')->wait;
};

subtest 'saving' => sub {
  my $admin = login (client (), 'ana');
  my $token = token ($admin);
  unlink $data->child ('control.log');
  my %pids = %{$manager->{pids}};
  my %devices = (
    pH => { %{$config->{Devices}{pH}}, Name => 'Tank' },
    Pump => $config->{Devices}{Pump},
    Mute => $config->{Devices}{Mute},
    RTD => { Type => 'EZO_RTD', Options => ['/dev/i2c-1', '0x66'] }
  );
  request ($admin, $token, 'save', \%devices)->status_is (200)
    ->json_is ('' => {
      settings => [], added => ['RTD'], changed => ['pH'], removed => ['Spare']
    }, 'what changed');
  is_deeply (saved (), \%devices,
    'config.json has the devices, with what the page does not show');
  is (decode_json ($home->child ('config.json')->slurp)->{AppName},
    'Test GrowBot', 'and the rest of config.json');
  is_deeply (decode_json ($home->child ('config.json.bak')->slurp)->{Devices},
    $config->{Devices}, 'the previous file is kept');
  is_deeply ([sort $manager->devices], [qw (Mute Pump RTD pH)],
    'the devices are applied');
  is ($manager->{pids}{Pump}, $pids{Pump}, 'an unchanged device keeps running');
  ok (!exists $manager->{pids}{Spare}, 'a removed device is stopped');
  untilReady (qw (pH RTD));
  isnt ($manager->{pids}{pH}, $pids{pH}, 'a changed device is restarted');
  is ($manager->{config}{Devices}{pH}{Name}, 'Tank', 'with its new settings');
  ok ($manager->running ('RTD'), 'an added device runs');
  $admin->get_ok ('/configure');
  is_deeply (from_json ($admin->tx->res->dom->at ('#config-data')->text)
    ->{devices}, \%devices, 'the page has the saved devices');

  request ($admin, $token, 'save', \%devices)->status_is (200)
    ->json_is ('' => {
      settings => [], added => [], changed => [], removed => []
    }, 'saving the same devices changes nothing');

  # A folder that can't be written to.
  chmod 0555, "$home" or die $!;
  request ($admin, $token, 'save', { %devices, Pump => undef })
    ->status_is (400, 'checked before writing');
  request ($admin, $token, 'save', {
    %devices, pH => { %{$devices{pH}}, Name => 'Sump' }
  })->status_is (500)
    ->json_like ('/error' => qr/^Unable to write /);
  chmod 0755, "$home" or die $!;
  is_deeply (saved (), \%devices, 'nothing is saved');
  is_deeply ([sort $manager->devices], [qw (Mute Pump RTD pH)], 'nor applied');
  is ($manager->{config}{Devices}{pH}{Name}, 'Tank', 'nor changed');

  my @log = @{control_log ()};
  $log[-1] =~ s/Unable to write .*/Unable to write/;
  is_deeply (\@log, [
    "ana\tconfig\tDevices: saved: added RTD; changed pH; removed Spare",
    "ana\tconfig\tDevices: saved: nothing changed",
    "ana\tconfig\tDevices: refused: Device Pump is not an object, ignored",
    "ana\tconfig\tDevices: Unable to write"
  ], 'the control log');
};

subtest 'the settings' => sub {
  my $admin = login (client (), 'ana');
  my $token = token ($admin);
  unlink $data->child ('control.log');
  my %pids = %{$manager->{pids}};
  my $devices = saved ();
  my $file = sub { decode_json ($home->child ('config.json')->slurp) };

  request ($admin, $token, 'check', $devices,
    { AppName => 'Greenhouse', AdminEmail => 'admin@example.com' })
    ->status_is (200)->json_is ('' => {
      warnings => [], settings => [qw (AdminEmail AppName)],
      added => [], changed => [], removed => []
    }, 'the settings that would change');
  request ($admin, $token, 'check', $devices,
    { AppName => 'Test GrowBot', AdminEmail => undef })
    ->status_is (200)->json_is ('/settings' => [],
    'the same name, and no email as config.json has none, change nothing');
  request ($admin, $token, 'check', $devices, '[]')->status_is (400)
    ->json_is ('/error' => 'The settings are not a JSON object');
  request ($admin, $token, 'check', $devices, { Devices => {} })
    ->status_is (400)
    ->json_is ('/error' => "The page doesn't change the setting Devices");

  request ($admin, $token, 'save', { %{$devices}, Pump => undef },
    { AdminEmail => 'nobody' })->status_is (400)->json_is ('/warnings' => [
      '{AdminEmail} is not an email address',
      'Device Base pump is not an object'
    ], 'the warnings about the settings first');
  is ($file->()->{AdminEmail}, undef, 'nothing is saved');

  request ($admin, $token, 'save', $devices,
    { AppName => 'Greenhouse', AdminEmail => 'admin@example.com' })
    ->status_is (200)->json_is ('' => {
      settings => [qw (AdminEmail AppName)],
      added => [], changed => [], removed => []
    }, 'what changed');
  is_deeply ([@{$file->()}{qw (AppName AdminEmail)}],
    ['Greenhouse', 'admin@example.com'], 'config.json has the settings');
  is ($t->app->settings->adminEmail, 'admin@example.com',
    'which apply at once');
  $admin->get_ok ('/')->header_is (Server => 'Greenhouse');
  is_deeply ($manager->{pids}, \%pids, 'without restarting a device');

  request ($admin, $token, 'save', $devices,
    { AppName => undef, AdminEmail => undef })->status_is (200)
    ->json_is ('/settings' => [qw (AdminEmail AppName)]);
  my $saved = $file->();
  ok (!exists $saved->{AppName} && !exists $saved->{AdminEmail},
    'null takes a setting out of config.json');
  is ($t->app->settings->name, 'GrowBot', 'so it has its default');
  is ($t->app->settings->adminEmail, undef, 'or none');
  $admin->get_ok ('/configure');
  is_deeply (from_json ($admin->tx->res->dom->at ('#config-data')->text)
    ->{settings}, {
      AppName => undef, AdminEmail => undef, TimeZone => 'UTC',
      DataFolder => "$data", Listen => undef,
      RequireHTTPS => Mojo::JSON::false,
      TrustedProxies => undef, AutomaticResponses => undef, Rules => undef
    }, 'the page has the saved settings');

  is_deeply (control_log (), [
    "ana\tconfig\tSettings: refused: AdminEmail is not an email address, " .
      'ignored',
    "ana\tconfig\tDevices: refused: Device Pump is not an object, ignored",
    "ana\tconfig\tSettings: saved: AdminEmail, AppName",
    "ana\tconfig\tDevices: saved: nothing changed",
    "ana\tconfig\tSettings: saved: AdminEmail, AppName",
    "ana\tconfig\tDevices: saved: nothing changed"
  ], 'the control log');
};

subtest 'logging in needs HTTPS' => sub {
  my $admin = login (client (), 'ana');
  my $token = token ($admin);
  my $devices = saved ();
  my $logout = 'Saving logs you out: logging in will need HTTPS, and this ' .
    "page won't count as HTTPS under the new settings";
  # The test client sends from 127.0.0.1.
  my $proxied = { 'X-Forwarded-Proto' => 'https' };
  # A response to a request that counts as HTTPS sets a secure cookie, which
  # a browser sends to the proxy over HTTPS, but the test client would not
  # send over plain HTTP.
  my $browser = sub {
    $_->secure (0) foreach (@{$admin->ua->cookie_jar->all});
  };

  request ($admin, $token, 'check', $devices, { RequireHTTPS => \1 })
    ->status_is (200)->json_is ('/logout' => $logout,
    'needing HTTPS over plain HTTP logs the admin out');
  request ($admin, $token, 'check', $devices, { RequireHTTPS => undef })
    ->json_is ('/logout' => $logout, 'as its default does');
  request ($admin, $token, 'check', $devices, { RequireHTTPS => \0 })
    ->json_hasnt ('/logout', 'not needing it does not');
  request ($admin, $token, 'check', $devices,
    { RequireHTTPS => \1, TrustedProxies => 'nowhere' })
    ->json_hasnt ('/logout', 'nor do settings that would not be saved');
  request ($admin, $token, 'check', $devices,
    { RequireHTTPS => \1, TrustedProxies => ['127.0.0.1'] }, $proxied)
    ->json_hasnt ('/logout',
    'nor needing it, when a proxy that would be trusted says HTTPS');

  request ($admin, $token, 'save', $devices,
    { RequireHTTPS => \0, TrustedProxies => ['127.0.0.0/8'] })
    ->status_is (200)
    ->json_is ('/settings' => ['TrustedProxies'], 'trusting a proxy');
  request ($admin, $token, 'save', $devices, { RequireHTTPS => \1 }, $proxied)
    ->status_is (200)->json_hasnt ('/logout');
  $browser->();
  is ($t->app->settings->requireHTTPS, 1, 'HTTPS is needed at once');
  $admin->get_ok ('/configure' => $proxied)->status_is (200,
    'by the proxy, the admin is still logged in, as it is trusted at once');
  $browser->();
  $admin->get_ok ('/configure')->status_is (302, 'but not without it');

  request ($admin, $token, 'check', $devices,
    { TrustedProxies => ['10.0.0.1'] }, $proxied)
    ->json_is ('/logout' => $logout,
    'no longer trusting the proxy the request came by logs the admin out');
  $browser->();
  request ($admin, $token, 'check', $devices, { TrustedProxies => undef },
    $proxied)->json_is ('/logout' => $logout, 'as trusting none does');
  $browser->();

  request ($admin, $token, 'save', $devices,
    { RequireHTTPS => \0, TrustedProxies => undef }, $proxied)
    ->status_is (200)
    ->json_is ('/settings' => [qw (RequireHTTPS TrustedProxies)]);
  $browser->();
  $admin->get_ok ('/configure')->status_is (200,
    'without needing HTTPS, the admin is logged in without the proxy');
};

subtest 'where to listen' => sub {
  my $admin = login (client (), 'ana');
  my $token = token ($admin);
  my $devices = saved ();
  my $listen = sub {
    decode_json ($home->child ('config.json')->slurp)->{Listen};
  };
  request ($admin, $token, 'save', $devices, { Listen => ['port 80'] })
    ->status_is (400)->json_is ('/warnings' =>
    ['{Listen}: enter one or more URLs, separated by commas']);
  like (control_log ()->[-1],
    qr/Settings: refused: Listen is not a URL or a list of URLs, ignored\z/,
    'the log says what is wrong');
  is ($listen->(), undef, 'nothing is saved');
  my $urls = ['http://*:3000', 'http://[::1]:3001'];
  request ($admin, $token, 'save', $devices, { Listen => $urls })
    ->status_is (200)->json_is ('' => {
      settings => ['Listen'], added => [], changed => [], removed => []
    }, 'new URLs restart no device');
  is_deeply ($listen->(), $urls, 'config.json has them, for the next start');
};

subtest 'the time zone' => sub {
  my $admin = login (client (), 'ana');
  my $token = token ($admin);
  my $devices = saved ();
  my @all = qw (Mute Pump RTD pH);
  my $denver = { TimeZone => 'America/Denver' };
  my $zone = sub {
    decode_json ($home->child ('config.json')->slurp)->{TimeZone};
  };

  request ($admin, $token, 'check', $devices, $denver)->status_is (200)
    ->json_is ('' => {
      warnings => [], settings => ['TimeZone'],
      added => [], changed => \@all, removed => []
    }, 'a new time zone restarts every device');
  request ($admin, $token, 'check', $devices, { TimeZone => undef })
    ->json_is ('/settings' => ['TimeZone'])
    ->json_is ('/changed' => [], 'but not its default, if that is the same');
  request ($admin, $token, 'check', $devices, { TimeZone => 'Mars/Base' })
    ->json_is ('/warnings' => ['{TimeZone} is not a known time zone'])
    ->json_is ('/changed' => [], 'nor one that is not known');

  $t->app->calibrations->{pH} = { user => 'jason', until => time + 60 };
  $answers->spew ('');
  request ($admin, $token, 'save', $devices, $denver)->status_is (409)
    ->json_is ('/error' => 'Tank is being calibrated by jason');
  is ($zone->(), 'UTC', 'nothing is saved while a device is busy');
  delete $t->app->calibrations->{pH};

  my %pids = %{$manager->{pids}};
  request ($admin, $token, 'save', $devices, $denver)->status_is (200)
    ->json_is ('/changed' => \@all);
  is ($zone->(), 'America/Denver', 'config.json has the time zone');
  untilReady (@all);
  is_deeply ([grep { $manager->{pids}{$_} == $pids{$_} } @all], [],
    'every device is restarted');
  my $time;
  $manager->once (measurement => sub { $time = $_[2]{time} });
  $manager->command ('pH', 'Measure')->wait;
  like ($time, qr/-0[67]:00\z/, 'and measures in the new time zone');
};

subtest 'the rules' => sub {
  my $admin = login (client (), 'ana');
  my $token = token ($admin);
  my $devices = saved ();
  my $file = sub { decode_json ($home->child ('config.json')->slurp) };
  my %pids = %{$manager->{pids}};
  my $rule = {
    Device => 'pH', Measurement => 'ph', Limit => 'Minimum', Responses => [
      { Action => 'Dispense', Device => 'Pump', Value => 1, Delay => 60 }
    ]
  };

  request ($admin, $token, 'save', $devices,
    { Rules => [{ %{$rule}, Limit => 'Lowest' }] })->status_is (400)
    ->json_is ('/warnings' => ["Rule 1: 'Lowest' is not a limit"]);
  ok (!exists $file->()->{Rules}, 'nothing is saved');
  request ($admin, $token, 'save', $devices, { Rules => [$rule] })
    ->status_is (200)->json_is ('' => {
      settings => ['Rules'], added => [], changed => [], removed => []
    }, 'new rules restart no device');
  is_deeply ($file->()->{Rules}, [$rule], 'config.json has the rules');
  is_deeply ([$manager->rules], [$rule], 'which apply at once');
  is_deeply ($manager->{pids}, \%pids, 'with the same processes');
  request ($admin, $token, 'save', $devices,
    { AutomaticResponses => Mojo::JSON::false })->status_is (200)
    ->json_is ('' => {
      settings => ['AutomaticResponses'],
      added => [], changed => [], removed => []
    }, 'turning off their responses restarts no device');
  is ($t->app->settings->automaticResponses, 0, 'and applies at once');

  # A device can go only with the rules that name it.
  my %others = %{$devices};
  delete $others{pH};
  request ($admin, $token, 'check', \%others)
    ->json_is ('/warnings' => ['Rule 1: there is no device Tank']);
  request ($admin, $token, 'check', \%others, { Rules => undef })
    ->json_is ('' => {
      warnings => [], settings => ['Rules'],
      added => [], changed => [], removed => ['pH']
    }, 'the rules sent are checked, not those in config.json');

  request ($admin, $token, 'save', $devices, { Rules => undef })
    ->status_is (200)->json_is ('/settings' => ['Rules']);
  ok (!exists $file->()->{Rules}, 'null takes them out of config.json');
  is_deeply ([$manager->rules], [], 'so there are none');
};

subtest 'the data folder' => sub {
  my $admin = login (client (), 'ana');
  my $token = token ($admin);
  my $devices = saved ();
  my @all = qw (Mute Pump RTD pH);
  my $new = $home->child ('moved');
  my $folder = sub {
    decode_json ($home->child ('config.json')->slurp)->{DataFolder};
  };

  request ($admin, $token, 'check', $devices, { DataFolder => "$new" })
    ->status_is (200)->json_is ('' => {
      warnings => [], settings => ['DataFolder'],
      added => [], changed => \@all, removed => []
    }, 'a new data folder restarts every device');
  request ($admin, $token, 'check', $devices, { DataFolder => "$data" })
    ->json_is ('' => {
      warnings => [], settings => [], added => [], changed => [], removed => []
    }, 'but not the same one, though it has files in it');
  request ($admin, $token, 'save', $devices, { DataFolder => "$home" })
    ->status_is (400)
    ->json_is ('/warnings' => ["{DataFolder} $home has files in it"]);

  $t->app->calibrations->{pH} = { user => 'jason', until => time + 60 };
  request ($admin, $token, 'save', $devices, { DataFolder => "$new" })
    ->status_is (409)
    ->json_is ('/error' => 'Tank is being calibrated by jason');
  delete $t->app->calibrations->{pH};
  ok (-e "$data/control.log" && !-e $new,
    'nothing is moved if the folder is refused or a device is busy');

  # A folder that can't be made, then a config.json that can't be written.
  my $file = $home->child ('config.json');
  request ($admin, $token, 'save', $devices, { DataFolder => "$file/data" })
    ->status_is (500)
    ->json_like ('/error' => qr/\AUnable to make the folder \Q$file\E/);
  untilReady (@all);
  $home->child ('config.json.tmp')->make_path;
  request ($admin, $token, 'save', $devices, { DataFolder => "$new" })
    ->status_is (500)
    ->json_like ('/error' => qr/\AUnable to write \Q$file\E\.tmp: /);
  $home->child ('config.json.tmp')->remove_tree;
  is ($folder->(), "$data", 'config.json keeps the folder if either fails');
  ok (-e "$data/control.log" && !-e $new, 'and the data is where it was');
  untilReady (@all);
  $manager->command ('pH', 'Measure')->wait;
  is ($manager->currentReading ('pH', 'ph')->{value}, '6.98',
    'and the devices run again');

  my $log = $data->child ('control.log')->slurp;
  request ($admin, $token, 'save', $devices, { DataFolder => "$new" })
    ->status_is (200)->json_is ('' => {
      settings => ['DataFolder'], added => [], changed => \@all, removed => []
    }, 'what changed');
  is ($folder->(), "$new", 'config.json has the new folder');
  ok (!-e $data, 'the old folder is gone');
  my $moved = $new->child ('control.log')->slurp;
  is (substr ($moved, 0, length $log), $log, 'the control log is moved');
  like ($moved, qr/Settings: saved: DataFolder\n/, 'and goes on there');
  is ($manager->currentReading ('pH', 'ph')->{value}, '6.98',
    'as is the latest reading');
  untilReady (@all);
  $new->child ('pH/ph.txt')->remove;
  $manager->command ('pH', 'Measure')->wait;
  ok (-s $new->child ('pH/ph.txt'), 'and the devices write there');
};

$manager->close;
is (path ("$home/warnings")->slurp, '', 'the devices warned of nothing');

done_testing;
