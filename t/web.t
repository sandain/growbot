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
    qq{<svg xmlns="http://www.w3.org/2000/svg"><title>$device $file</title></svg>\n}
  );
}

reading ('Tank', 'temperature', "2026-12-11T12:00:00Z\t21.5\t°C");
reading ('Air', 'temperature', "2026-12-11T12:00:00Z\t19.25\t°C");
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
    ->content_like (qr{<h2>Driver: AtlasScientific</h2>})
    ->content_like (qr{<h2>Type: EZO_RTD</h2>})
    ->content_like (qr{<h3>Temperature: 21\.5 °C</h3>})
    ->content_like (qr{<h3>Last measurement: 2026-12-11 05:00:00</h3>},
      'the time in the configured time zone')
    ->element_exists ('img[src="/device/Tank/history/temperature.svg"]');
  $t->get_ok ('/device/Air')->status_is (200)
    ->content_like (qr{<h3>Humidity: 55\.0 %</h3>})
    ->content_like (qr{<h3>Pressure: 1013\.2 hPa</h3>})
    ->content_like (qr{<h3>Temperature: 19\.25 °C</h3>});
  $t->get_ok ('/device/Tank/current')->status_is (200)
    ->element_exists ('img[src="/device/Tank/current/temperature.svg"]');
  $t->get_ok ('/device/Tank/history')->status_is (200)
    ->element_exists ('img[src="/device/Tank/history/temperature.svg"]');
  $t->get_ok ('/device/Tank/history/temperature')->status_is (200)
    ->content_like (qr{<h3>Temperature: 21\.5 °C</h3>});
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

subtest 'plots' => sub {
  $t->get_ok ('/device/Tank/history/temperature.svg')->status_is (200)
    ->content_type_like (qr{^image/svg\+xml})
    ->content_like (qr{^<\?xml version="1\.0"})
    ->content_like (qr{Tank temperature-history\.svg});
  $t->get_ok ('/device/Air/current/humidity.svg')->status_is (200)
    ->content_type_like (qr{^image/svg\+xml})
    ->content_like (qr{Air humidity-gauge\.svg});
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

# Known bugs, as TODO tests outside a subtest, where prove reports them as
# passing once they are fixed.  Only the checks for the bug are TODO.

{
  my @urls = qw (
    /device/Nosuch /device/Nosuch.json /device/Tank/history/nosuch
    /device/Tank/history/nosuch.svg /device/Air/current/pressure.svg
  );
  my %codes;
  {
    # Until then, the templates warn about the missing values.
    local $SIG{__WARN__} = sub {};
    %codes = map { $_ => $t->ua->get ($_)->res->code } @urls;
  }
  local $TODO = 'unknown devices and types return 200 (1.8)';
  is ($codes{$_}, 404, "$_ is not found") foreach (@urls);
}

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
    /device/Seedling/history/ph
  )) {
    $new->get_ok ($page)->status_is (200)
      ->content_like (qr{<h3>pH: No reading yet</h3>});
  }
  $new->get_ok ('/device/Seedling.json')->status_is (200)
    ->json_is ('/measurements/ph' => {
      type => 'pH', date => undef, time => undef, measure => undef,
      unit => undef
    });
  is_deeply (\@warnings, [], 'no warnings');
};

done_testing;
