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

use DateTime;
use File::Temp qw (tempdir);
use Mojo::File qw (path);
use Mojo::JSON qw (encode_json);
use Test::Mojo;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

my $repo = path ($FindBin::Bin)->dirname;
my $data = path (tempdir (CLEANUP => 1));

# A test client for the web interface, with the given devices.  The app reads
# config.json from its home folder, so the home is a temporary folder, and the
# templates and static files still come from the repository.
sub client {
  my (%devices) = @_;
  my $home = path (tempdir (CLEANUP => 1));
  $home->child ('config.json')->spew (encode_json ({
    AppName => 'Test GrowBot',
    TimeZone => 'America/Denver',
    DataFolder => "$data",
    Devices => \%devices
  }));
  local $ENV{MOJO_HOME} = "$home";
  my $t = Test::Mojo->new ('GrowBot::App');
  $t->app->renderer->paths (["$repo/templates"]);
  $t->app->static->paths (["$repo/public"]);
  $t->app->log->level ('fatal');
  return $t;
}

# A measurement file as growbot writes it.
sub reading {
  my ($device, $type, $line) = @_;
  $data->child ($device)->make_path->child ("$type.txt")->spew ("$line\n", 'UTF-8');
}

# A plot file, with a title to find it by.
sub plot {
  my ($device, $file) = @_;
  $data->child ($device)->make_path->child ($file)->spew (
    qq{<svg xmlns="http://www.w3.org/2000/svg"><title>$device $file °</title></svg>\n},
    'UTF-8'
  );
}

# Readings in the day files, given as [hours ago, value, unit], oldest first.
# Returns their times.  As growbot does, the times and the file names are in
# the configured time zone.
sub day_readings {
  my ($device, $type, @readings) = @_;
  my $now = DateTime->now (time_zone => 'America/Denver');
  my @times;
  foreach my $r (@readings) {
    my ($hours, $value, $unit) = @$r;
    my $time = $now->clone->subtract (hours => $hours);
    my $file = $data->child ($device)->make_path
      ->child (sprintf "%s-%s.txt", $type, $time->ymd);
    open my $fh, '>>:encoding(UTF-8)', $file or die "Unable to write $file: $!";
    print $fh join ("\t", $time->rfc3339, $value, $unit), "\n";
    close $fh;
    push @times, $time->rfc3339;
  }
  return @times;
}

reading ('Tank', 'temperature', "2026-12-11T12:00:00Z\t21.5\t°C");
# The reading two hours ago was skipped, so its value is empty.  The one 20
# hours ago is in the last day only if the time zone offset is read right.
my @history = day_readings ('Tank', 'temperature',
  [24 * 40, '19.0', '°C'], [72, '20.50', '°C'], [30, '20.3', '°C'],
  [20, '20.8', '°C'], [2, '', '°C'], [1, '21.0', '°C']
);
reading ('Air', 'temperature', "2026-12-11T12:00:00Z\t19.26\t°C");
reading ('Air', 'pressure', "2026-12-11T12:00:00Z\t1013.2\thPa");
reading ('Air', 'humidity', "2026-12-11T12:00:00Z\t55.0\t%");
foreach my $plot (
  [Tank => 'temperature'], [Air => 'temperature'], [Air => 'pressure'],
  [Air => 'humidity']
) {
  my ($device, $type) = @$plot;
  plot ($device, "$type-gauge.svg");
  plot ($device, "$type-history.svg");
}
# A gauge not written yet.
$data->child ('Air', 'pressure-gauge.svg')->remove;

my $t = client (
  Tank => { Type => 'EZO_RTD', Name => 'Reservoir' },
  Air => {
    Type => 'BME280', Name => 'Greenhouse air',
    Dashboard => ['temperature', 'humidity']
  }
);

subtest 'dashboard' => sub {
  $t->get_ok ('/')->status_is (200)
    ->header_is (Server => 'Test GrowBot')
    ->text_is (title => 'Growbot')
    ->text_is ('#device-Tank a' => 'Reservoir')
    ->element_exists ('a.dropdown-item[href="/device/Air"]')
    ->element_exists ('a[href="/device/Air/history/humidity"]')
    ->content_like (qr/Tank temperature-gauge\.svg/)
    ->content_like (qr/Air humidity-gauge\.svg/)
    ->content_unlike (qr/Air pressure-gauge\.svg/);
  is ($t->tx->res->dom->find ('.card')->size, 3,
    'a card for each measurement on a dashboard');
};

subtest 'device page' => sub {
  $t->get_ok ('/device/Tank')->status_is (200)
    ->text_is (h1 => 'Reservoir')
    ->text_is (title => 'Reservoir')
    ->content_like (qr{<h2>Driver: AtlasScientific</h2>})
    ->content_like (qr{<h2>Type: EZO_RTD</h2>})
    ->content_like (qr{<h3>Temperature: 21\.5 °C</h3>})
    ->content_like (qr{<h3>Last measurement: 2026-12-11 05:00:00</h3>},
      'the time in the configured time zone')
    ->element_exists ('img[src="/device/Tank/history/temperature.svg"]');
  $t->get_ok ('/device/Air')->status_is (200)
    ->content_like (qr{<h3>Humidity: 55\.0 %</h3>})
    ->content_like (qr{<h3>Pressure: 1013\.2 hPa</h3>})
    ->content_like (qr{<h3>Temperature: 19\.3 °C</h3>},
      '19.26 rounded, not cut off');
  $t->get_ok ('/device/Tank/current')->status_is (200)
    ->text_is (title => 'Reservoir')
    ->element_exists ('img[src="/device/Tank/current/temperature.svg"]');
  $t->get_ok ('/device/Tank/history')->status_is (200)
    ->text_is (title => 'Reservoir')
    ->element_exists ('img[src="/device/Tank/history/temperature.svg"]');
  $t->get_ok ('/device/Tank/history/temperature')->status_is (200)
    ->text_is (title => 'Reservoir - Temperature')
    ->content_like (qr{<h3>Temperature: 21\.5 °C</h3>});
  $t->get_ok ('/device/Tank/current/temperature')->status_is (200)
    ->text_is (title => 'Reservoir - Temperature');
};

subtest 'device JSON' => sub {
  $t->get_ok ('/device/Tank.json')->status_is (200)
    ->content_type_like (qr{^application/json})
    ->json_is ('/name' => 'Reservoir')
    ->json_is ('/driver' => 'AtlasScientific')
    ->json_is ('/type' => 'EZO_RTD')
    ->json_is ('/dashboard' => ['temperature'])
    ->json_is ('/measurements/temperature' => {
      type => 'Temperature', date => '2026-12-11', time => '05:00:00',
      measure => '21.5', unit => '°C'
    });
};

subtest 'current readings' => sub {
  my $tank = { time => '2026-12-11T12:00:00Z', value => 21.5, unit => '°C' };
  $t->get_ok ('/device/Tank/current/temperature.json')->status_is (200)
    ->content_type_like (qr{^application/json})
    ->json_is ('' => $tank)
    ->content_like (qr/"value":21\.5\b/, 'the value is a number');
  $t->get_ok ('/device/Tank/current/temperature.txt')->status_is (200)
    ->content_type_like (qr{^text/plain})
    ->content_is ("2026-12-11T12:00:00Z\t21.5\t°C\n");
  $t->get_ok ('/device/Tank/current.json')->status_is (200)
    ->json_is ('' => { temperature => $tank });
  $t->get_ok ('/device/Air/current.json')->status_is (200)
    ->json_is ('/humidity' =>
      { time => '2026-12-11T12:00:00Z', value => 55, unit => '%' })
    ->json_has ('/pressure')->json_has ('/temperature');
  $t->get_ok ('/device/Tank/current/temperature')->status_is (200)
    ->content_like (qr{<h3>Temperature: 21\.5 °C</h3>})
    ->element_exists ('a[href="/device/Tank/history/temperature"]')
    ->element_exists ('img[src="/device/Tank/current/temperature.svg"]');
};

subtest 'history readings' => sub {
  my @json = (
    { time => $history[1], value => 20.5, unit => '°C' },
    { time => $history[2], value => 20.3, unit => '°C' },
    { time => $history[3], value => 20.8, unit => '°C' },
    { time => $history[4], value => undef, unit => '°C' },
    { time => $history[5], value => 21, unit => '°C' }
  );
  $t->get_ok ('/device/Tank/history/temperature.json')->status_is (200)
    ->content_type_like (qr{^application/json})
    ->json_is ('' => [@json[2 .. 4]], 'the last day by default');
  $t->get_ok ('/device/Tank/history/temperature.json?days=2')
    ->json_is ('' => [@json[1 .. 4]], 'the last two days');
  $t->get_ok ('/device/Tank/history/temperature.json?days=31')
    ->json_is ('' => \@json, 'at most 31 days');
  $t->get_ok ('/device/Tank/history/temperature.txt?days=7')->status_is (200)
    ->content_type_like (qr{^text/plain})
    ->content_is (join ('', map { "$_\n" }
      "$history[1]\t20.50\t°C", "$history[2]\t20.3\t°C",
      "$history[3]\t20.8\t°C", "$history[4]\t\t°C", "$history[5]\t21.0\t°C"
    ), 'the values as they were written');
  foreach my $days (qw (0 32 1.5 x)) {
    $t->get_ok ("/device/Tank/history/temperature.json?days=$days")
      ->status_is (400, "days=$days is refused")
      ->content_is ("days must be a whole number from 1 to 31\n");
  }
};

subtest 'plots' => sub {
  $t->get_ok ('/device/Tank/history/temperature.svg')->status_is (200)
    ->content_type_like (qr{^image/svg\+xml})
    ->content_like (qr{^<\?xml version="1\.0"})
    ->content_like (qr{Tank temperature-history\.svg °}, 'sent as written');
  $t->get_ok ('/device/Air/current/humidity.svg')->status_is (200)
    ->content_type_like (qr{^image/svg\+xml})
    ->content_like (qr{Air humidity-gauge\.svg °}, 'sent as written');
};

subtest 'static files' => sub {
  $t->get_ok ('/assets/default.css')->status_is (200);
  $t->get_ok ('/assets/favicon.svg')->status_is (200);
  $t->get_ok ('/favicon.ico')->status_is (404, 'no Mojolicious favicon');
};

subtest 'not found' => sub {
  $t->get_ok ('/nowhere')->status_is (404);
  $t->get_ok ('/device/Tank.xml')->status_is (404, 'a format a page lacks');
  $t->get_ok ('/device/Tank/history/temperature.png')->status_is (404);
};

subtest 'links on the history page' => sub {
  $t->get_ok ('/device/Tank/history/temperature')
    ->element_exists ('a[href="/device/Tank/history/temperature.svg"]',
      'the plot links to its SVG');
  my @links = $t->tx->res->dom->find ('a[href^="/"], img[src^="/"]')
    ->map (sub { $_->attr ('href') // $_->attr ('src') })->uniq->each;
  my @broken = grep { $t->ua->get ($_)->res->code != 200 } @links;
  is_deeply (\@broken, [], 'every link returns 200');
};

subtest 'unknown devices, measurements, and plots' => sub {
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  foreach my $url (qw (
    /device/Nosuch /device/Nosuch.json /device/Nosuch/current
    /device/Nosuch/current.json /device/Nosuch/history
    /device/Nosuch/history.json /device/Nosuch/current/temperature.json
    /device/Tank/current/nosuch /device/Tank/current/nosuch.json
    /device/Tank/current/nosuch.txt /device/Tank/current/nosuch.svg
    /device/Tank/history/nosuch /device/Tank/history/nosuch.json
    /device/Tank/history/nosuch.svg /device/Tank/history/nosuch.txt?days=x
    /device/Air/current/pressure.svg
  )) {
    $t->get_ok ($url)->status_is (404, "$url is not found")
      ->content_like (qr/Content not found: 404/);
  }
  is_deeply (\@warnings, [], 'no warnings');
};

subtest 'readings in the display unit' => sub {
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  my $t = "2026-12-11T12:00:00Z";
  reading ('Warm', 'temperature', "$t\t21.5\t°C");
  reading ('Damp', 'humidity', "$t\t55\tlx");
  reading ('Acid', 'ph', "$t\t6.02\tpH");
  reading ('Salt', 'conductivity', "$t\t1413.6\tμS/cm");
  reading ('Salt', 'specific_gravity', "$t\t1.025\t");
  # The history: a unit that can't be shown in °F, then in °C, skipped, and
  # already in °F.
  my @warm = day_readings ('Warm', 'temperature',
    [4, '100', 'lx'], [3, '20.0', '°C'], [2, '', '°C'], [1, '68.0', '°F']);
  my $units = client (
    Warm => {
      Type => 'EZO_RTD', Measurements => { temperature => { Unit => '°F' } }
    },
    Damp => { Type => 'BME280' },
    Acid => { Type => 'EZO_PH' },
    Salt => { Type => 'EZO_EC' }
  );
  # Collect what the app logs, rather than printing it.
  my @logged;
  my $log = $units->app->log;
  $log->level ('warn');
  $log->unsubscribe ('message');
  $log->on (message => sub { my ($log, $level, @lines) = @_; push @logged, @lines });
  $units->get_ok ('/device/Warm')->status_is (200)
    ->content_like (qr{<h3>Temperature: 70\.7 °F</h3>},
      '21.5 °C in °F, in the format for the type');
  $units->get_ok ('/device/Warm.json')->status_is (200)
    ->json_is ('/measurements/temperature/measure' => '70.7')
    ->json_is ('/measurements/temperature/unit' => '°F');
  $units->get_ok ('/')->status_is (200)
    ->content_like (qr{<p class="text-center">70\.7 °F</p>},
      'on the dashboard, where the gauge is missing');
  $units->get_ok ('/device/Acid')->status_is (200)
    ->content_like (qr{<h3>pH: 6\.02 </h3>}, 'pH is shown as read');
  $units->get_ok ('/device/Salt')->status_is (200)
    ->content_like (qr{<h3>EC: 1414 μS/cm</h3>}, 'conductivity rounded')
    ->content_like (qr{<h3>Specific Gravity: 1\.025 </h3>},
      'specific gravity to three places');
  @logged = ();
  $units->get_ok ('/device/Damp')->status_is (200)
    ->content_like (qr{<h3>Humidity: No reading yet</h3>},
      'a reading that cannot be converted is not shown');
  is_deeply (\@logged,
    ["Unable to show Damp humidity: Unable to convert Damp humidity from 'lx' to '%'\n"],
    'and is logged');

  # The readings as JSON and text.
  @logged = ();
  $units->get_ok ('/device/Warm/current/temperature.json')->status_is (200)
    ->json_is ('' => { time => $t, value => 70.7, unit => '°F' },
      'the current reading in °F');
  $units->get_ok ('/device/Warm/current/temperature.txt')->status_is (200)
    ->content_is ("$t\t70.7\t°F\n");
  $units->get_ok ('/device/Warm/current.json')->status_is (200)
    ->json_is ('/temperature' => { time => $t, value => 70.7, unit => '°F' });
  $units->get_ok ('/device/Acid/current/ph.json')->status_is (200)
    ->json_is ('' => { time => $t, value => 6.02, unit => '' },
      'pH has no display unit');
  $units->get_ok ('/device/Damp/current/humidity.json')->status_is (200)
    ->json_is ('' => { time => undef, value => undef, unit => undef },
      'a reading that cannot be shown');
  $units->get_ok ('/device/Warm/history/temperature.json')->status_is (200)
    ->json_is ('' => [
      { time => $warm[1], value => 68, unit => '°F' },
      { time => $warm[2], value => undef, unit => '°F' },
      { time => $warm[3], value => 68, unit => '°F' }
    ], 'the history in °F, without the reading that cannot be shown');
  $units->get_ok ('/device/Warm/history/temperature.txt')->status_is (200)
    ->content_is (join ('', map { "$_\n" }
      "$warm[1]\t68\t°F", "$warm[2]\t\t°F", "$warm[3]\t68.0\t°F"
    ), 'a reading already in °F as it was written');
  my $skipped = "Skipped 1 temperature readings of Warm that can't be shown in °F.\n";
  is_deeply (\@logged, [
    "Unable to show Damp humidity: Unable to convert Damp humidity from 'lx' to '%'\n",
    $skipped, $skipped
  ], 'what cannot be shown is logged');
  is_deeply (\@warnings, [], 'no warnings');
};

subtest 'devices without readings or gauges' => sub {
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  # Bench has a reading, but its gauge isn't drawn yet.
  reading ('Bench', 'temperature', "2026-12-11T12:00:00Z\t18.5\t°C");
  my $new = client (
    Seedling => { Type => 'EZO_PH', Name => 'Seedlings' },
    Bench => { Type => 'EZO_RTD', Name => 'Bench' }
  );
  $new->get_ok ('/')->status_is (200)
    ->content_like (qr{<p class="text-center text-muted">No reading yet</p>})
    ->content_like (qr{<p class="text-center">18\.5 °C</p>},
      'the reading where the gauge is missing');
  foreach my $page (qw (
    /device/Seedling /device/Seedling/current /device/Seedling/history
  )) {
    $new->get_ok ($page)->status_is (200)
      ->content_like (qr{<h3>No reading yet</h3>});
  }
  $new->get_ok ('/device/Seedling/history/ph')->status_is (200)
    ->content_like (qr{<h3>pH: No reading yet</h3>});
  $new->get_ok ('/device/Seedling.json')->status_is (200)
    ->json_is ('/measurements' => {});
  $new->get_ok ('/device/Seedling/current.json')->status_is (200)
    ->json_is ('' => {});
  $new->get_ok ('/device/Seedling/current/ph.json')->status_is (200)
    ->json_is ('' => { time => undef, value => undef, unit => undef });
  $new->get_ok ('/device/Seedling/current/ph.txt')->status_is (200)
    ->content_is ('');
  $new->get_ok ('/device/Seedling/history/ph.json')->status_is (200)
    ->json_is ('' => []);
  $new->get_ok ('/device/Seedling/history/ph.txt')->status_is (200)
    ->content_is ('');
  # Plots not drawn yet.
  $new->get_ok ('/device/Seedling/current/ph.svg')->status_is (404);
  $new->get_ok ('/device/Seedling/history/ph.svg')->status_is (404);
  $new->get_ok ('/device/Bench/current/temperature.svg')->status_is (404);
  is_deeply (\@warnings, [], 'no warnings');
};

subtest 'only the types in the latest measurement' => sub {
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  # Pressure was turned off after an earlier measurement, and humidity has
  # never been reported.
  reading ('Shed', 'temperature', "2026-12-11T12:00:00Z\t15.0\t°C");
  reading ('Shed', 'pressure', "2026-12-11T11:59:30Z\t1010.0\thPa");
  my $shed = client (
    Shed => {
      Type => 'BME280', Name => 'Shed',
      Dashboard => ['temperature', 'pressure', 'humidity']
    }
  );
  $shed->get_ok ('/')->status_is (200)
    ->content_like (qr{<p class="text-center">15\.0 °C</p>})
    ->element_exists_not ('a[href="/device/Shed/history/pressure"]')
    ->element_exists_not ('a[href="/device/Shed/history/humidity"]');
  is ($shed->tx->res->dom->find ('.card')->size, 1, 'one card');
  foreach my $page (qw (/device/Shed /device/Shed/current /device/Shed/history)) {
    $shed->get_ok ($page)->status_is (200)
      ->content_like (qr{<h3>Temperature: 15\.0 °C</h3>})
      ->content_unlike (qr{Pressure|Humidity|No reading yet});
  }
  $shed->get_ok ('/device/Shed.json')->status_is (200)
    ->json_is ('/measurements/temperature/measure' => '15.0')
    ->json_hasnt ('/measurements/pressure')
    ->json_hasnt ('/measurements/humidity');
  $shed->get_ok ('/device/Shed/current.json')->status_is (200)
    ->json_has ('/temperature')
    ->json_hasnt ('/pressure')
    ->json_hasnt ('/humidity');
  $shed->get_ok ('/device/Shed/current/pressure')->status_is (200)
    ->content_like (qr{<h3>Pressure: 1010\.0 hPa</h3>},
      'the last reading of a type turned off is still at its own address');
  is_deeply (\@warnings, [], 'no warnings');
};

subtest 'the Devices menu' => sub {
  my $t = client (
    EZO_EC_01 => { Type => 'EZO_EC', Name => 'Reservoir EC' },
    EZO_PH_01 => { Type => 'EZO_PH', Name => 'pH' },
    EZO_PH_02 => { Type => 'EZO_PH', Name => 'pH' },
    EZO_RTD_01 => { Type => 'EZO_RTD' },
    V4L2_01 => { Type => 'V4L2', Name => 'Camera' }
  );
  $t->get_ok ('/')->status_is (200);
  my $links = $t->tx->res->dom->find ('#device-menu a');
  is_deeply ($links->map ('text')->to_array,
    ['Camera', 'EZO_RTD_01', 'pH', 'pH', 'Reservoir EC'], 'sorted by name');
  is_deeply ($links->map (attr => 'href')->to_array,
    [map { "/device/$_" } qw (V4L2_01 EZO_RTD_01 EZO_PH_01 EZO_PH_02
      EZO_EC_01)], 'linked by key');
};

subtest 'a device without measurements' => sub {
  my $t = client (Tent => {
    Type => 'V4L2', Options => ['/dev/video0', 'MJPG', 1920, 1080, 60, '']
  });
  $t->get_ok ($_)->status_is (200) foreach (
    '/', '/device/Tent', '/device/Tent.json', '/device/Tent/current',
    '/device/Tent/history'
  );
  $t->get_ok ('/device/Tent/current/temperature')->status_is (404);
  $t->get_ok ('/');
  is ($t->tx->res->dom->find ('.card')->size, 1, 'one card, for the picture');
  # A changed device is restarted when the configuration is saved.
  is_deeply ($t->app->device_manager->reload,
    { added => [], changed => [], removed => [] },
    'its pages leave its configuration as it was');
  $t = client (Tent => {
    Type => 'V4L2', Options => ['/dev/video0', 'MJPG', 1920, 1080, 60, ''],
    Dashboard => []
  });
  $t->get_ok ('/')->element_exists_not ('.card', 'its picture can be taken off');
};

done_testing;
