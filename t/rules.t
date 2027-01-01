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
}

use Device::I2C;
use Encode qw (decode);
use FakeEZO;
use File::Temp qw (tempdir);
use Mojo::File qw (path);
use Mojo::IOLoop;
use Mojo::JSON qw (decode_json encode_json);
use POSIX qw (strftime);
use Test::Mojo;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

my $repo = path ($FindBin::Bin)->dirname;
my $home = path (tempdir (CLEANUP => 1));
my $data = $home->child ('data');

# The readings come from the tests, so the devices' own fail, and give none.
my $failing = { 'R' => [FakeEZO::ERROR, ''] };
Device::I2C->add (0x63, FakeEZO->new (model => 'PH', replies => $failing));
Device::I2C->add (0x65, FakeEZO->new (model => 'PH', replies => $failing));
Device::I2C->add (0x66, FakeEZO->new (model => 'RTD', replies => $failing));
Device::I2C->add (0x6A, FakeEZO->new (model => 'RTD', replies => $failing));
Device::I2C->add (0x64, FakeEZO->new (model => 'PH', replies => $failing));
Device::I2C->add (0x67, FakeEZO->new (model => 'PMP', replies => {
  'O,?' => '?O,V,TV,ATV', 'R' => '0.00,0.00,0.00'
}));
# A dose of 2 mL fails while the file fail is there.
my $fail = $home->child ('fail');
Device::I2C->add (0x68, FakeEZO->new (model => 'PMP', replies => {
  'O,?' => '?O,V,TV,ATV', 'R' => '0.00,0.00,0.00',
  'D,2' => sub { -e $fail ? [FakeEZO::ERROR, ''] : '' }
}));

# Each rule watches a device of its own.
$home->child ('config.json')->spew (encode_json ({
  AppName => 'Test GrowBot',
  AdminEmail => 'admin@example.com',
  RequireHTTPS => Mojo::JSON::false,
  TimeZone => 'UTC',
  DataFolder => "$data",
  Devices => {
    pH   => { Type => 'EZO_PH', Name => 'Reservoir pH',
      Options => ['/dev/i2c-1', 0x63],
      Measurements => { ph => { WarningMinimum => 5.8 } } },
    Sump => { Type => 'EZO_PH', Options => ['/dev/i2c-1', 0x65],
      Measurements => { ph => { ErrorMinimum => 5.5 } } },
    Tank => { Type => 'EZO_RTD', Options => ['/dev/i2c-1', 0x66],
      Measurements => { temperature => { Unit => '°F', ErrorMaximum => 86 } } },
    Room => { Type => 'EZO_RTD', Name => 'Grow room',
      Options => ['/dev/i2c-1', 0x6A],
      Measurements => { temperature => { Unit => '°F', ErrorMaximum => 86 } } },
    Pond => { Type => 'EZO_PH', Name => 'Koi pond',
      Options => ['/dev/i2c-1', 0x64],
      Measurements => { ph => { ErrorMinimum => 5.5 } } },
    Pump => { Type => 'EZO_PMP', Name => 'pH up',
      Options => ['/dev/i2c-1', 0x67] },
    Limited => { Type => 'EZO_PMP', Name => 'pH down',
      Options => ['/dev/i2c-1', 0x68],
      Limits => { Day => 4 } }
  },
  Rules => [
    { Device => 'pH', Measurement => 'ph', Limit => 'WarningMinimum',
      Responses => [
        { Action => 'Dispense', Device => 'Pump', Value => 1, Delay => 60 }
      ] },
    { Device => 'Tank', Measurement => 'temperature', Limit => 'ErrorMaximum',
      Responses => [
        { Action => 'Dispense', Device => 'Pump', Value => 1, Delay => 0 }
      ] },
    { Device => 'Sump', Measurement => 'ph', Limit => 'ErrorMinimum',
      Responses => [
        { Action => 'Dispense', Device => 'Pump', Value => 2, Delay => 0 }
      ] },
    { Device => 'Room', Measurement => 'temperature', Limit => 'ErrorMaximum',
      Responses => [ { Action => 'EmailAdmin', Delay => 600 } ] },
    { Device => 'Pond', Measurement => 'ph', Limit => 'ErrorMinimum',
      Responses => [
        { Action => 'Dispense', Device => 'Limited', Value => 2, Delay => 0 },
        { Action => 'Dispense', Device => 'Limited', Value => 2, Delay => 0 }
      ] }
  ]
}));

# A sendmail that keeps its arguments and the messages it is given, and one
# that fails.
my $sendmail = $home->child ('sendmail');
$sendmail->spew (<<'END');
#!/bin/sh
echo "$@" > "$0.args"
{ cat; echo '-- end --'; } >> "$0.mail"
END
my $failed = $home->child ('failed');
$failed->spew ("#!/bin/sh\ncat > /dev/null\nexit 3\n");
chmod 0755, "$sendmail", "$failed";

my $t = do {
  local $ENV{MOJO_HOME} = "$home";
  Test::Mojo->new ('GrowBot::App');
};
$t->app->renderer->paths (["$repo/templates"]);
$t->app->static->paths (["$repo/public"]);
$t->app->log->level ('fatal');
$t->app->rules->{sendmail} = "$sendmail";
my $password = 'correct horse battery';
$t->app->users->setUser (@{$_}, $password) foreach (
  ['vic', 'viewer'], ['jason', 'operator'], ['ana', 'admin']
);
my $manager = $t->app->device_manager;
$manager->start;

# Run the event loop until the given code returns true, for at most the given
# number of seconds.
sub wait_until {
  my ($seconds, $done) = @_;
  my $timeout = Mojo::IOLoop->timer ($seconds => sub { Mojo::IOLoop->stop });
  my $check = Mojo::IOLoop->recurring (0.05 => sub {
    Mojo::IOLoop->stop if ($done->());
  });
  Mojo::IOLoop->start;
  Mojo::IOLoop->remove ($_) foreach ($timeout, $check);
}

wait_until (15, sub { !grep { !$manager->running ($_) } $manager->devices });

# The lines of the control log, as the user, the action, and the result, without
# the logins.
sub control_log {
  my $file = $data->child ('control.log');
  return [] unless (-e $file);
  return [map { join "\t", (split /\t/)[2 .. 4] }
    grep { !/\tlogin\t/ } split /\n/, decode ('UTF-8', $file->slurp)];
}

# The time of a reading, the given number of seconds after noon.
sub time_at {
  my ($seconds) = @_;
  return strftime ('%Y-%m-%dT%H:%M:%SZ', gmtime (1798632000 + $seconds));
}

# Give the rules readings of a measurement, each as [seconds, value], and
# wait after each until the control log has the given number of lines more.
sub readings {
  my ($device, $type, $unit, @readings) = @_;
  foreach my $reading (@readings) {
    my ($seconds, $value, $lines) = @{$reading};
    my $expected = @{control_log ()} + ($lines // 0);
    $manager->emit (measurement => $device, {
      type => $type, time => time_at ($seconds), value => $value, unit => $unit
    });
    wait_until (10, sub { @{control_log ()} >= $expected });
  }
}

# A browser of its own, with the given user logged in.
sub login {
  my ($name) = @_;
  my $client = Test::Mojo->new ($t->app);
  $client->get_ok ('/login')->status_is (200);
  my $token = $client->tx->res->dom->at ('input[name="csrf_token"]')->val;
  $client->post_ok ('/login' => form => {
    csrf_token => $token, name => $name, password => $password
  })->status_is (302);
  return $client;
}

# The rows of the rules page, each as the text of its cells.
sub rows {
  my ($client) = @_;
  $client->get_ok ('/rules')->status_is (200);
  return $client->tx->res->dom->find ('#rules-list tbody tr')->map (sub {
    [$_->find ('td')->map (sub {
      my $lines = $_->find ('div');
      $lines->size ? $lines->map ('text')->join ("\n")->to_string : $_->text;
    })->each]
  })->to_array;
}

subtest 'who may see the rules' => sub {
  Test::Mojo->new ($t->app)->get_ok ('/rules')->status_is (302)
    ->header_is (Location => '/login?next=%2Frules',
      'anonymous visitors go to the login page');
  login ('vic')->get_ok ('/rules')->status_is (403)
    ->element_exists_not ('#rules', 'a viewer has no link to the page');
  foreach my $name (qw (jason ana)) {
    login ($name)->get_ok ('/rules')->status_is (200)
      ->element_exists ('#rules[href="/rules"]', "$name has a link to it");
  }
};

subtest 'the states' => sub {
  my @states = $t->app->rules->states;
  is_deeply ([map { $_->{rule} } @states], [
    'Reservoir pH ph below WarningMinimum 5.80',
    'Tank temperature above ErrorMaximum 86.0 °F',
    'Sump ph below ErrorMinimum 5.50',
    'Grow room temperature above ErrorMaximum 86.0 °F',
    'Koi pond ph below ErrorMinimum 5.50'
  ], 'one for each rule, in order');
  my %state = (
    rule => 'Grow room temperature above ErrorMaximum 86.0 °F', past => undef,
    held => undef, responses => [
      { response => 'email to the admin', delay => 600, ran => undef }
    ]
  );
  is_deeply ($states[3], \%state, 'before any reading');
  readings ('Room', 'temperature', '°C', [-60, 20]);
  is_deeply (($t->app->rules->states)[3], { %state, past => 0 },
    'after a reading inside the limit');
};

subtest 'the delay' => sub {
  unlink $data->child ('control.log');
  my $rule = "rules\trule\tpH ph below WarningMinimum 5.80";
  readings ('pH', 'ph', '',
    [0, 6.0], [30, 5.7, 2], [60, 5.6], [90, 5.6, 1], [100, 5.8, 1],
    [120, 5.7, 1], [130, ''], [150, 5.75, 1]
  );
  is_deeply (control_log (), [
    "$rule: past the limit at 5.70",
    "$rule: Dispense 1 mL from Pump: dispensing",
    "$rule: Dispense 1 mL from Pump: dispensing",
    "$rule: back inside the limit at 5.80",
    "$rule: past the limit at 5.70",
    "$rule: Dispense 1 mL from Pump: dispensing"
  ], 'a response runs past the limit, then waits its delay since it last ' .
    'ran, even if the reading came back inside the limit');
  is ($manager->dosed ('Pump'), 3, 'the doses are recorded');
  ok (!eval {
    $manager->emit (measurement => 'pH', {
      type => 'ph', time => time_at (240), value => 'error', unit => ''
    });
    1;
  }, 'a reading that is not a number');
  is ($@, "Reading of pH ph is not a number: error\n", 'is refused');
  my ($line) = split /\n/, $data->child ('control.log')->slurp;
  is ((split /\t/, $line)[1], '', 'with no address');
};

subtest 'a delay of 0' => sub {
  unlink $data->child ('control.log');
  my $rule = "rules\trule\tSump ph below ErrorMinimum 5.50";
  readings ('Sump', 'ph', '', [0, 5.4, 2], [30, 5.3, 1], [60, 5.6, 1]);
  is_deeply (control_log (), [
    "$rule: past the limit at 5.40",
    "$rule: Dispense 2 mL from Pump: dispensing",
    "$rule: Dispense 2 mL from Pump: dispensing",
    "$rule: back inside the limit at 5.60"
  ], 'runs at every reading past the limit');
  is ($manager->dosed ('Pump'), 7, 'two doses');
};

subtest 'a reload' => sub {
  unlink $data->child ('control.log');
  my $rule = "rules\trule\tSump ph below ErrorMinimum 5.50";
  readings ('Sump', 'ph', '', [90, 5.4, 2]);
  $t->app->settings->{data}{Rules}[2]{Responses}[0]{Value} = 3;
  $manager->reload;
  # The pH rule last ran at 150, so it waits until 210.
  readings ('pH', 'ph', '', [180, 5.7]);
  readings ('Sump', 'ph', '', [120, 5.4, 2]);
  is_deeply (control_log (), [
    "$rule: past the limit at 5.40",
    "$rule: Dispense 2 mL from Pump: dispensing",
    "$rule: past the limit at 5.40",
    "$rule: Dispense 3 mL from Pump: dispensing"
  ], 'a rule that changed starts afresh, and one that did not keeps its ' .
    'state');
};

subtest 'automatic responses off' => sub {
  unlink $data->child ('control.log');
  my $rule = "rules\trule\tSump ph below ErrorMinimum 5.50";
  my $dosed = $manager->dosed ('Pump');
  my $settings = $t->app->settings;
  $settings->save ({ AutomaticResponses => Mojo::JSON::false });
  readings ('Sump', 'ph', '',
    [150, 5.4], [180, 5.6, 1], [210, 5.4, 1], [240, 5.3]);
  is ($manager->dosed ('Pump'), $dosed, 'nothing is dosed');
  my $manual;
  $manager->command ('Pump', 'Dispense', 1)->then (sub { $manual = 1 })->wait;
  is ($manual, 1, 'except by hand');
  $settings->save ({ AutomaticResponses => Mojo::JSON::true });
  readings ('Sump', 'ph', '', [270, 5.4, 1]);
  is_deeply (control_log (), [
    "$rule: back inside the limit at 5.60",
    "$rule: past the limit at 5.40; automatic responses are off",
    "$rule: Dispense 3 mL from Pump: dispensing"
  ], 'the readings are logged, and the responses run once it is on again');
};

subtest 'the display unit' => sub {
  unlink $data->child ('control.log');
  my $rule = "rules\trule\tTank temperature above ErrorMaximum 86.0 °F";
  # In °C, the driver's unit: 86 °F is 30 °C.
  readings ('Tank', 'temperature', '°C', [0, 25], [30, 31, 2], [60, 29, 1]);
  is_deeply (control_log (), [
    "$rule: past the limit at 87.8 °F",
    "$rule: Dispense 1 mL from Pump: dispensing",
    "$rule: back inside the limit at 84.2 °F"
  ], 'the reading is compared in the display unit');
};

subtest 'emails' => sub {
  unlink $data->child ('control.log');
  my $rule = "rules\trule\tRoom temperature above ErrorMaximum 86.0 °F";
  readings ('Room', 'temperature', '°C',
    [0, 25], [30, 31, 2], [330, 31], [630, 31, 1], [660, 29, 1], [700, 31, 1],
    [1230, 31, 1]
  );
  is_deeply (control_log (), [
    "$rule: past the limit at 87.8 °F",
    "$rule: email to the admin: sent",
    "$rule: email to the admin: sent",
    "$rule: back inside the limit at 84.2 °F",
    "$rule: past the limit at 87.8 °F",
    "$rule: email to the admin: sent"
  ], 'again after each delay');

  is (path ("$sendmail.args")->slurp =~ s/\n\z//r, '-t -oi',
    'sendmail takes the address from the message');
  my @mail = split /^-- end --\n/m, path ("$sendmail.mail")->slurp;
  is (scalar @mail, 3, 'an email each time');
  my ($header, $text) = split /\n\n/, $mail[0], 2;
  # A line that starts with a space carries on the one before.
  my %header = map { split /: /, $_, 2 } split /\n(?! )/, $header;
  unlike ($header, qr/\r/, 'every line ends with LF');
  is ($header{To}, 'admin@example.com', 'to the admin');
  is (decode ('MIME-Header', $header{Subject}),
    'Test GrowBot: Grow room temperature above ErrorMaximum 86.0 °F',
    'about the rule');
  is ($header{'Content-Type'}, 'text/plain; charset=UTF-8', 'in UTF-8');
  is (decode ('UTF-8', $text),
    'Grow room temperature above ErrorMaximum 86.0 °F: ' .
    "read 87.8 °F at 2026-12-30T12:00:30Z.\n", 'with the reading');
};

subtest 'held at the dose limit' => sub {
  unlink $data->child ('control.log');
  my $rule = "rules\trule\tPond ph below ErrorMinimum 5.50";
  my $refusal = "pH down can't dispense 2 mL: it has dispensed 4 mL " .
    'in the last 24 hours, and its limit is 4 mL';
  my $mails = () = path ("$sendmail.mail")->slurp =~ /^-- end --$/mg;
  # Doses that fail in the pump still count.
  $fail->spew ('');
  readings ('Pond', 'ph', '', [0, 5.4, 3]);
  unlink $fail;
  readings ('Pond', 'ph', '', [30, 5.4, 3], [60, 5.3, 1]);
  is ($manager->dosed ('Limited'), 4, 'nothing is dosed while it is held');
  is_deeply (($t->app->rules->states)[4], {
    rule => 'Koi pond ph below ErrorMinimum 5.50', past => 1,
    held => 'Dispense 2 mL from pH down',
    responses => [map { {
      response => 'Dispense 2 mL from pH down', delay => 0,
      ran => 1798632000 + 60
    } } 1 .. 2]
  }, 'its state has the dose that holds it');
  my $dose = 'Dispense 2 mL from pH down, delay 0 s, ' .
    'last tried 2026-12-30 12:01:00';
  is_deeply (rows (login ('jason'))->[4], [
    'Koi pond ph below ErrorMinimum 5.50',
    "Past the limit\nHeld: the pump's limits refused Dispense 2 mL from " .
      'pH down',
    "$dose\n$dose"
  ], 'and so does the page');
  $t->app->settings->{data}{Devices}{Limited}{Limits}{Day} = 12;
  $manager->reload;
  wait_until (15, sub { $manager->running ('Limited') });
  readings ('Pond', 'ph', '', [90, 5.4, 3], [120, 5.4, 2]);
  is_deeply (control_log (), [
    "$rule: past the limit at 5.40",
    "$rule: Dispense 2 mL from Limited: Syntax error",
    "$rule: Dispense 2 mL from Limited: Syntax error",
    "$rule: Dispense 2 mL from Limited: $refusal; the rule is held",
    "$rule: email to the admin about the hold: sent",
    "$rule: Dispense 2 mL from Limited: $refusal",
    "$rule: still held at 5.30: $refusal",
    "$rule: no longer held",
    "$rule: Dispense 2 mL from Limited: dispensing",
    "$rule: Dispense 2 mL from Limited: dispensing",
    "$rule: Dispense 2 mL from Limited: dispensing",
    "$rule: Dispense 2 mL from Limited: dispensing"
  ], 'a refused dose, not a pump that fails, holds the rule until the dose ' .
    'would fit');
  is ($manager->dosed ('Limited'), 12, 'then it doses');

  my @mail = split /^-- end --\n/m, path ("$sendmail.mail")->slurp;
  is (scalar @mail, $mails + 1, 'one email for the hold');
  my ($header, $text) = split /\n\n/, $mail[-1], 2;
  my %header = map { split /: /, $_, 2 } split /\n(?! )/, $header;
  is (decode ('MIME-Header', $header{Subject}),
    'Test GrowBot: Koi pond ph below ErrorMinimum 5.50: held',
    'about the hold');
  is (decode ('UTF-8', $text),
    "Koi pond ph below ErrorMinimum 5.50: Dispense " .
      "2 mL from pH down was refused: $refusal.\nThe rule is held: it " .
      "neither doses nor emails until the dose is within the pump's limits.\n",
    'with the reason');
};

subtest 'a failed email' => sub {
  unlink $data->child ('control.log');
  my $rule = "rules\trule\tRoom temperature above ErrorMaximum 86.0 °F";
  $t->app->rules->{sendmail} = "$failed";
  readings ('Room', 'temperature', '°C', [1830, 31, 1]);
  $t->app->rules->{sendmail} = "$home/none";
  readings ('Room', 'temperature', '°C', [2430, 31, 1]);
  is_deeply (control_log (), [
    "$rule: email to the admin: $failed failed, with status 3",
    "$rule: email to the admin: Unable to run $home/none: No such file or " .
      'directory'
  ], 'is logged');
};

subtest 'the page' => sub {
  my $settings = $t->app->settings;
  my $rule = $settings->{data}{Rules}[0];
  $settings->save ({ Rules => [
    $rule, { %{$rule}, Responses => [{ Action => 'EmailAdmin', Delay => 60 }] }
  ] });
  $manager->reload;
  my $operator = login ('jason');
  my $described = 'Reservoir pH ph below WarningMinimum 5.80';
  my $dose = 'Dispense 1 mL from pH up, delay 60 s, last tried 2026-12-30 ';
  is_deeply (rows ($operator), [
    [$described, 'Past the limit', "${dose}12:02:30"],
    [$described, 'No reading yet',
      'email to the admin, delay 60 s, not tried yet']
  ], 'lists the rules and their state');
  $operator->text_is ('#rules-automatic' => 'Automatic responses are on.');
  readings ('pH', 'ph', '', [300, 6, 1]);
  $settings->save ({
    AutomaticResponses => Mojo::JSON::false, TimeZone => 'America/Denver'
  });
  is_deeply (rows ($operator)->[0],
    [$described, 'Inside the limit', "${dose}05:02:30"],
    'with the times in the configured time zone');
  $operator->text_is ('#rules-automatic' =>
    'Automatic responses are off: no rule doses or emails.');
  $settings->save ({ Rules => undef });
  $manager->reload;
  $operator->get_ok ('/rules')->status_is (200)
    ->text_is ('p#rules-list' => 'There are no rules.');
};

subtest 'the switch' => sub {
  unlink $data->child ('control.log');
  my $settings = $t->app->settings;
  my $saved = sub {
    decode_json ($home->child ('config.json')->slurp)->{AutomaticResponses};
  };
  Test::Mojo->new ($t->app)->post_ok ('/rules/automatic')->status_is (401);
  login ('vic')->post_ok ('/rules/automatic')->status_is (403);
  my $operator = login ('jason');
  my $press = sub {
    my ($on) = @_;
    $operator->get_ok ('/rules')->status_is (200);
    my $token = $operator->tx->res->dom->at ('#rules-switch')
      ->attr ('data-token');
    return $operator->post_ok ('/rules/automatic' =>
      { 'X-CSRF-Token' => $token } => form => { on => $on });
  };
  $operator->post_ok ('/rules/automatic' => form => { on => 1 })
    ->status_is (403, 'refused without the form token');
  $press->('yes')->status_is (400)
    ->json_is ('/error' => 'The automatic responses can be on or off');
  is ($settings->automaticResponses, 0, 'neither changes anything');

  $press->(1)->status_is (200)->json_is ({ on => Mojo::JSON::true });
  is ($settings->automaticResponses, 1, 'on, at once');
  ok ($saved->(), 'and in config.json');
  $operator->get_ok ('/rules')
    ->text_is ('#rules-switch[data-on="0"]' => 'Turn them off')
    ->element_exists ('script[src="/assets/rules.js"]');
  $operator->get_ok ('/assets/rules.js')->status_is (200);
  $press->(0)->status_is (200)->json_is ({ on => Mojo::JSON::false });
  is ($settings->automaticResponses, 0, 'off, at once');
  ok (!$saved->(), 'and in config.json');
  $operator->get_ok ('/rules')
    ->text_is ('#rules-switch[data-on="1"]' => 'Turn them on');

  # A config.json that can't be read can't be saved.
  my $config = $home->child ('config.json');
  $config->move_to ("$config.away");
  my $error = "Unable to read $config: No such file or directory";
  $press->(1)->status_is (500)->json_is ('/error' => $error);
  path ("$config.away")->move_to ($config);
  is ($settings->automaticResponses, 0, 'still off when saving fails');
  is_deeply (control_log (), [
    "jason\tconfig\tAutomaticResponses: refused: the page had expired",
    "jason\tconfig\tAutomaticResponses: turned on",
    "jason\tconfig\tAutomaticResponses: turned off",
    "jason\tconfig\tAutomaticResponses: $error"
  ], 'the control log has who changed it');
};

$manager->close;

done_testing;
