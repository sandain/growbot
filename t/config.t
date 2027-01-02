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

use Cwd;
use File::Path qw (make_path);
use File::Temp qw (tempdir);
use JSON::PP;
use GrowBot::Config;
use GrowBot::Model::DeviceManager;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

my $dir = tempdir (CLEANUP => 1);
my $files = 0;

# A device manager for the given configuration, and the warnings it gave.
sub manager {
  my ($config) = @_;
  $files++;
  my $file = "$dir/config$files.json";
  open my $fh, '>:raw', $file or die "Unable to write $file: $!";
  print $fh JSON::PP->new->utf8->canonical->encode ($config);
  close $fh;
  return load ($file);
}

# A device manager for a configuration file, and the warnings it gave.
sub load {
  my ($file) = @_;
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  my $settings = GrowBot::Config->new ($file);
  my $manager = GrowBot::Model::DeviceManager->new ($settings);
  return ($manager, @warnings);
}

# The settings of a device manager, its GrowBot::Config.
sub settings {
  my ($manager) = @_;
  return $manager->{settings};
}

# The configuration of a device, as loaded.
sub device {
  my ($manager, $device) = @_;
  return $manager->{config}{Devices}{$device};
}

subtest 'defaults' => sub {
  my ($manager, @warnings) = manager ({});
  is (settings ($manager)->name, 'GrowBot', 'the name');
  is (settings ($manager)->adminEmail, undef, 'no admin email');
  is (settings ($manager)->timeZone, 'UTC', 'the time zone');
  is (settings ($manager)->dataFolder, getcwd . '/data', 'the data folder');
  is_deeply ([settings ($manager)->listen], ['http://*:8080'],
    'the listen address');
  is_deeply ([settings ($manager)->trustedProxies], [], 'no trusted proxies');
  is (settings ($manager)->requireHTTPS, 1, 'logging in needs HTTPS');
  is (settings ($manager)->automaticResponses, 1, 'the rules respond');
  is_deeply ([$manager->devices], [], 'no devices');
  is_deeply (\@warnings, [], 'no warnings');
};

# The config of a running GrowBot.
subtest 'the GrowBot config' => sub {
  my ($manager, @warnings) = load ("$FindBin::Bin/data/config.json");
  is_deeply (\@warnings, [
    "Rule 1 response 2: no device 'Pump_2', ignored\n",
    "Rule 2 response 2: no device 'Pump_1', ignored\n"
  ], 'warnings only for the pumps, which are not configured');
  is (settings ($manager)->name, 'The GrowBot', 'the name');
  is (settings ($manager)->timeZone, 'UTC', 'the time zone');
  is_deeply ([sort $manager->devices], [qw (BME280 CPU EC_1 Temp_1 pH_1)],
    'every device');
  is_deeply ([map { device ($manager, $_)->{Name} } qw (pH_1 EC_1 Temp_1)],
    [('Reservoir') x 3], 'devices may share a name');
  is_deeply (device ($manager, 'pH_1')->{Options}, ['/dev/i2c-1', '0x63'],
    'the driver options');
  is_deeply (device ($manager, 'CPU')->{Options},
    ['cpu_thermal-virtual-0', 'temp1', 'temp1_input', 'temperature', '°C',
      0, 100],
    'the lm-sensors options, read as UTF-8');

  my $ph = device ($manager, 'pH_1')->{Actions}{Measure}{Type}{ph};
  is_deeply ($ph, {
    Name => 'pH', Unit => '', Format => '%.2f',
    Minimum => 5, Maximum => 7,
    WarningMinimum => 5.8, WarningMaximum => 6,
    ErrorMinimum => 5.5, ErrorMaximum => 6.3
  }, 'the pH limits, with the defaults for the type');
  my $air = device ($manager, 'BME280')->{Actions}{Measure}{Type};
  is_deeply ([@{$air->{humidity}}{qw (WarningMinimum ErrorMaximum)}], [50, 80],
    'the humidity limits');
  is_deeply ([@{$air->{temperature}}{qw (Minimum Maximum ErrorMaximum)}],
    [0, 50, 30], 'the temperature limits');
  is_deeply ([@{$air->{pressure}}{qw (Minimum Maximum)}], [300, 1100],
    'a measurement without limits keeps the defaults');
  is_deeply (device ($manager, 'BME280')->{Dashboard},
    [qw (humidity temperature)], 'the dashboard');

  is_deeply ($manager->measurementSettings ('pH_1', 'ph'), $ph,
    'the settings of a measurement');
  $manager->measurementSettings ('pH_1', 'ph')->{Minimum} = 1;
  is ($ph->{Minimum}, 5, 'as a copy');
  ok (!eval { $manager->measurementSettings ('pH_1', 'orp') },
    'a measurement the device lacks');
  is ($@, "Unknown measurement orp of device pH_1\n", 'dies');

  my $rules = $manager->{config}{Rules};
  is_deeply ([$manager->rules], $rules, 'the rules');
  ($manager->rules)[0]{Limit} = 'Maximum';
  is ($rules->[0]{Limit}, 'WarningMinimum', 'as copies');
  is (scalar @{$rules}, 32, 'every rule');
  is_deeply ($rules->[0], {
    Device => 'pH_1', Measurement => 'ph', Limit => 'WarningMinimum',
    Responses => [ { Action => 'EmailAdmin', Delay => 60 } ]
  }, 'a rule, without the response for the missing pump');
  is_deeply ($rules->[4], {
    Device => 'EC_1', Measurement => 'conductivity', Limit => 'Minimum',
    Responses => [ { Action => 'EmailAdmin', Delay => 60 } ]
  }, 'a rule on the range of the plot');
};

subtest 'settings' => sub {
  my ($manager) = manager ({
    AppName => 'Greenhouse', TimeZone => 'America/Denver',
    DataFolder => "$dir/data", AdminEmail => 'admin@example.com'
  });
  is (settings ($manager)->name, 'Greenhouse', 'the name');
  is (settings ($manager)->timeZone, 'America/Denver', 'the time zone');
  is (settings ($manager)->dataFolder, "$dir/data", 'the data folder');
  is (settings ($manager)->adminEmail, 'admin@example.com', 'the admin email');
  my %defaults = settings ($manager)->defaults;
  is_deeply ([@defaults{qw (AppName TimeZone RequireHTTPS)}],
    ['GrowBot', 'UTC', 1], 'the defaults, not the settings given');

  # AdminEmail: an address, or a warning and none.
  my $refused = ["AdminEmail is not an email address, ignored\n"];
  my @cases = (
    [ 'no domain', 'admin', $refused ],
    [ 'a second line', "admin\@example.com\nBcc: x\@example.com", $refused ],
    [ 'a space', 'Admin <admin@example.com>', $refused ],
    [ 'a control character', "admin\@example.com\x00", $refused ],
    [ 'a list', ['admin@example.com'], $refused ]
  );
  foreach my $case (@cases) {
    my ($name, $email, $warnings) = @{$case};
    my ($manager, @warnings) = manager ({ AdminEmail => $email });
    is (settings ($manager)->adminEmail, undef, "AdminEmail: $name");
    is_deeply (\@warnings, $warnings, "AdminEmail: $name: the warnings");
  }

  # TimeZone: a zone DateTime knows, or a warning and UTC.
  $refused = ["TimeZone is not a known time zone, ignored\n"];
  @cases = (
    [ 'another name of a zone', 'US/Eastern', 'US/Eastern', [] ],
    [ 'an offset', '-0700', '-0700', [] ],
    [ 'an unknown zone', 'Mars/Olympus_Mons', 'UTC', $refused ],
    [ 'the wrong case', 'america/denver', 'UTC', $refused ],
    [ 'nothing', '', 'UTC', $refused ],
    [ 'a list', ['America/Denver'], 'UTC', $refused ]
  );
  foreach my $case (@cases) {
    my ($name, $zone, $expected, $warnings) = @{$case};
    my ($manager, @warnings) = manager ({ TimeZone => $zone });
    is (settings ($manager)->timeZone, $expected, "TimeZone: $name");
    is_deeply (\@warnings, $warnings, "TimeZone: $name: the warnings");
  }

  # Listen: the URLs given, or a warning and the default.
  @cases = (
    [ 'one URL', 'http://*:3000', ['http://*:3000'], [] ],
    [ 'a list of URLs', ['http://*:80', 'https://*:443'],
      ['http://*:80', 'https://*:443'], [] ],
    [ 'not a URL', 'port 3000', ['http://*:8080'],
      ["Listen is not a URL or a list of URLs, ignored\n"] ],
    [ 'a list with something else', ['http://*:3000', { port => 80 }],
      ['http://*:8080'], ["Listen is not a URL or a list of URLs, ignored\n"] ],
    [ 'an empty list', [], ['http://*:8080'],
      ["Listen is not a URL or a list of URLs, ignored\n"] ]
  );
  foreach my $case (@cases) {
    my ($name, $listen, $expected, $warnings) = @{$case};
    my ($manager, @warnings) = manager ({ Listen => $listen });
    is_deeply ([settings ($manager)->listen], $expected, "Listen: $name");
    is_deeply (\@warnings, $warnings, "Listen: $name: the warnings");
  }

  # TrustedProxies: the addresses given, or a warning and none.
  $refused = [
    "TrustedProxies is not an address or a list of addresses, ignored\n"
  ];
  @cases = (
    [ 'one address', '192.168.1.10', ['192.168.1.10'], [] ],
    [ 'a list', ['192.168.1.10', '10.0.0.0/8', '::1', 'fd00::/8'],
      ['192.168.1.10', '10.0.0.0/8', '::1', 'fd00::/8'], [] ],
    [ 'an empty list', [], [], [] ],
    [ 'a host name', 'proxy.example.com', [], $refused ],
    [ 'a number', 10, [], $refused ],
    [ 'a list with something else', ['192.168.1.10', { address => '::1' }],
      [], $refused ],
    [ 'a network without an address', '/24', [], $refused ]
  );
  foreach my $case (@cases) {
    my ($name, $proxies, $expected, $warnings) = @{$case};
    my ($manager, @warnings) = manager ({ TrustedProxies => $proxies });
    is_deeply ([settings ($manager)->trustedProxies], $expected,
      "TrustedProxies: $name");
    is_deeply (\@warnings, $warnings, "TrustedProxies: $name: the warnings");
  }

  # RequireHTTPS: true or false, or a warning and true.
  $refused = ["RequireHTTPS is not true or false, ignored\n"];
  @cases = (
    [ 'true', JSON::PP::true, 1, [] ],
    [ 'false', JSON::PP::false, 0, [] ],
    [ 'the text "false"', 'false', 1, $refused ],
    [ 'the number 0', 0, 1, $refused ],
    [ 'a list', [JSON::PP::false], 1, $refused ]
  );
  foreach my $case (@cases) {
    my ($name, $require, $expected, $warnings) = @{$case};
    my ($manager, @warnings) = manager ({ RequireHTTPS => $require });
    is (settings ($manager)->requireHTTPS, $expected, "RequireHTTPS: $name");
    is_deeply (\@warnings, $warnings, "RequireHTTPS: $name: the warnings");
  }

  # AutomaticResponses: true or false, or a warning and true.
  @cases = (
    [ 'true', JSON::PP::true, 1, [] ],
    [ 'false', JSON::PP::false, 0, [] ],
    [ 'the text "false"', 'false', 1,
      ["AutomaticResponses is not true or false, ignored\n"] ]
  );
  foreach my $case (@cases) {
    my ($name, $automatic, $expected, $warnings) = @{$case};
    my ($manager, @warnings) = manager ({ AutomaticResponses => $automatic });
    is (settings ($manager)->automaticResponses, $expected,
      "AutomaticResponses: $name");
    is_deeply (\@warnings, $warnings,
      "AutomaticResponses: $name: the warnings");
  }
};

subtest 'devices' => sub {
  my ($manager, @warnings) = manager ({
    Devices => {
      'Tank RTD' => {
        Type => 'EZO_RTD', Name => 'Réservoir',
        Options => ['/dev/i2c-1', '0x66'],
        Measurements => { temperature => { Minimum => 15, Maximum => 30 } }
      },
      'Air RTD' => { Type => 'EZO_RTD', Options => ['/dev/i2c-1', '0x68'] },
      'Shed RTD' => {
        Type => 'EZO_RTD', Measurements => { temperature => { Unit => '°F' } }
      },
      'Pi' => { Type => 'CPU', Dashboard => 'temperature' }
    }
  });
  is_deeply (\@warnings, ["Device Pi: Dashboard is not a list, ignored\n"],
    'a warning only for the dashboard that is not a list');
  my $tank = device ($manager, 'Tank RTD');
  my $air = device ($manager, 'Air RTD');
  is ($tank->{Type}, 'EZO_RTD', 'the type');
  is ($tank->{Driver}, 'AtlasScientific', 'the defaults for the type');
  is ($tank->{Name}, 'Réservoir', 'the name, read as UTF-8');
  is ($air->{Name}, 'Air RTD', 'the name defaults to the key');
  is ($manager->name ('Tank RTD'), $tank->{Name}, 'the name of a device');
  is ($manager->name ('Nothing'), undef, 'or of none');
  ok (!exists $manager->{config}{Devices}{Nothing}, 'which is not added');
  is_deeply ($tank->{Options}, ['/dev/i2c-1', '0x66'], 'the options');
  is_deeply (
    [@{$tank->{Actions}{Measure}{Type}{temperature}}{qw (Minimum Maximum)}],
    [15, 30], 'the limits');
  is_deeply (
    [@{$air->{Actions}{Measure}{Type}{temperature}}{qw (Minimum Maximum)}],
    [0, 50], "another device of the same type keeps the defaults");
  is_deeply (
    [map { device ($manager, $_)->{Actions}{Measure}{Type}{temperature}{Unit} }
      ('Tank RTD', 'Shed RTD')],
    ['°C', '°F'], 'devices of the same type with different units');
  is_deeply (device ($manager, 'Pi')->{Dashboard}, ['temperature'],
    'a dashboard that is not a list is ignored');

  my ($second) = manager ({
    Devices => { 'Spare RTD' => { Type => 'EZO_RTD' } }
  });
  is_deeply (
    [@{device ($second, 'Spare RTD')->{Actions}{Measure}{Type}{temperature}}
      {qw (Minimum Maximum)}],
    [0, 50], 'limits do not change the defaults for later devices');
};

subtest 'device types' => sub {
  # Each device type, its measurement types as [name, unit, format, minimum,
  # maximum], and its dashboard.
  my @cases = (
    [ 'EZO_CO2',
      {
        carbon_dioxide => ['Carbon dioxide', 'ppm', '%.0f', 0, 10000],
        temperature => ['Temperature', '°C', '%.1f', -20, 50]
      },
      ['carbon_dioxide'] ],
    [ 'EZO_O2',
      {
        oxygen => ['Oxygen', 'ppt', '%.1f', 0, 420],
        percent => ['Oxygen', '%', '%.2f', 0, 42]
      },
      ['percent'] ],
    [ 'EZO_HUM',
      {
        humidity => ['Humidity', '%', '%.0f', 0, 100],
        temperature => ['Temperature', '°C', '%.1f', -20, 50],
        dew_point => ['Dew point', '°C', '%.1f', -20, 50]
      },
      ['humidity', 'temperature'] ],
    [ 'EZO_PRS',
      { pressure => ['Pressure', 'psi', '%.2f', -14.7, 65] },
      ['pressure'] ],
    [ 'EZO_FLO',
      {
        total_volume => ['Total volume', 'L', '%.2f', 0, 100000],
        flow_rate => ['Flow rate', 'L/min', '%.2f', 0, 1000]
      },
      ['flow_rate', 'total_volume'] ],
    [ 'EZO_RGB',
      {
        red => ['Red', '', '%.0f', 0, 255],
        green => ['Green', '', '%.0f', 0, 255],
        blue => ['Blue', '', '%.0f', 0, 255],
        lux => ['Illuminance', 'lx', '%.0f', 0, 65535],
        cie_x => ['CIE x', '', '%.3f', 0, 1],
        cie_y => ['CIE y', '', '%.3f', 0, 1],
        cie_luminance => ['CIE luminance', '', '%.0f', 0, 65535],
        color_match => ['Color match', '', '%.0f', 0, 1]
      },
      ['lux'] ],
    map {
      [ $_,
        {
          volume => ['Dose volume', 'mL', '%.2f', 0, 1000],
          total_volume => ['Total volume', 'mL', '%.2f', 0, 1000],
          absolute_total_volume =>
            ['Absolute total volume', 'mL', '%.2f', 0, 1000]
        },
        [] ]
    } qw (EZO_PMP EZO_PMPL)
  );
  foreach my $case (@cases) {
    my ($type, $measurements, $dashboard) = @{$case};
    # A flow meter needs a setting.
    my ($manager, @warnings) = manager ({ Devices => { Test => {
      Type => $type, ($type eq 'EZO_FLO' ? (FlowMeterType => '1/2') : ())
    } } });
    is_deeply (\@warnings, [], "$type: no warnings");
    my $device = device ($manager, 'Test');
    is ($device->{Driver}, 'AtlasScientific', "$type: the driver");
    my %settings = map {
      my $m = $device->{Actions}{Measure}{Type}{$_};
      $_ => [@{$m}{qw (Name Unit Format Minimum Maximum)}];
    } keys %{$device->{Actions}{Measure}{Type}};
    is_deeply (\%settings, $measurements, "$type: the measurement types");
    is_deeply ($device->{Dashboard}, $dashboard, "$type: the dashboard");
    # A flow meter is set up first.
    is_deeply ($device->{DefaultActions}, [
      ($type eq 'EZO_FLO' ? 'FlowMeter' : ()),
      qw (Measure HistoryPlot GaugePlot)
    ], "$type: measured and plotted on a schedule");
  }
};

# The measurement settings of a device of the given type, and the warnings.
sub measurements {
  my ($type, $measurements) = @_;
  my ($manager, @warnings) = manager ({ Devices => { Test => {
    Type => $type,
    (defined $measurements ? (Measurements => $measurements) : ())
  } } });
  return (device ($manager, 'Test')->{Actions}{Measure}{Type}, @warnings);
}

subtest 'measurement settings' => sub {
  my $unit = "Device Test %s: unable to convert '%s' to '%s'; " .
    "keeping '%s' and the default limits\n";
  # The name of each case, the device type, its Measurements, the settings
  # that differ from the defaults for the type, and the warnings.
  my @cases = (
    [ 'a unit', 'EZO_RTD',
      { temperature => { Unit => '°F' } },
      { temperature => { Unit => '°F', Minimum => 32, Maximum => 122 } },
      [] ],
    [ 'limits in the chosen unit', 'EZO_RTD',
      { temperature => {
        Unit => '°F', Minimum => 50, WarningMaximum => 80, ErrorMaximum => 90
      } },
      { temperature => {
        Unit => '°F', Minimum => 50, Maximum => 122,
        WarningMaximum => 80, ErrorMaximum => 90
      } },
      [] ],
    [ 'carbon dioxide in percent', 'EZO_CO2',
      { carbon_dioxide => { Unit => '%' } },
      { carbon_dioxide => { Unit => '%', Minimum => 0, Maximum => 1 } },
      [] ],
    [ 'a pump total in litres', 'EZO_PMP',
      { total_volume => { Unit => 'L' } },
      { total_volume => { Unit => 'L', Minimum => 0, Maximum => 1 } },
      [] ],
    [ 'a prefixed unit', 'EZO_EC',
      { conductivity => { Unit => 'mS/cm', ErrorMaximum => 1.2 } },
      { conductivity => {
        Unit => 'mS/cm', Minimum => 0.00007, Maximum => 500, ErrorMaximum => 1.2
      } },
      [] ],
    [ 'the default unit', 'EZO_RTD',
      { temperature => { Unit => '°C', Maximum => 40 } },
      { temperature => { Maximum => 40 } },
      [] ],
    [ 'a name and a format', 'BME280',
      { humidity => { Name => 'Relative humidity', Format => '%.0f%%' } },
      { humidity => { Name => 'Relative humidity', Format => '%.0f%%' } },
      [] ],
    [ 'a unit that cannot be converted', 'BME280',
      { humidity => { Unit => 'lx', WarningMinimum => 40, Format => '%.0f' } },
      { humidity => { Format => '%.0f' } },
      [ sprintf ($unit, 'humidity', '%', 'lx', '%') ] ],
    [ 'a unit for a type without one', 'EZO_PH',
      { ph => { Unit => 'pH', WarningMinimum => 5.8 } },
      {},
      [ sprintf ($unit, 'ph', '', 'pH', '') ] ],
    [ 'an unknown measurement', 'EZO_RTD',
      { humidity => { Unit => '%' }, temperature => { Maximum => 40 } },
      { temperature => { Maximum => 40 } },
      [ "Device Test has no measurement humidity, ignored\n" ] ],
    [ 'an unknown setting', 'EZO_PH',
      { ph => { ValuePot => 5.5, WarningMinimum => 5.8 } },
      { ph => { WarningMinimum => 5.8 } },
      [ "Device Test ph: unknown setting ValuePot, ignored\n" ] ],
    [ 'limits that are not numbers', 'EZO_RTD',
      { temperature => { Minimum => 'cold', Maximum => [40] } },
      {},
      [ "Device Test temperature: Maximum is not a number, ignored\n",
        "Device Test temperature: Minimum is not a number, ignored\n" ] ],
    [ 'a name that is not text', 'EZO_RTD',
      { temperature => { Name => '' } },
      {},
      [ "Device Test temperature: Name is not text, ignored\n" ] ],
    [ 'a format with two conversions', 'EZO_RTD',
      { temperature => { Format => '%d of %d' } },
      {},
      [ "Device Test temperature: Format '%d of %d' needs one % conversion; " .
        "keeping '%.1f'\n" ] ],
    [ 'a format without a conversion', 'EZO_RTD',
      { temperature => { Format => '%%' } },
      {},
      [ "Device Test temperature: Format '%%' needs one % conversion; " .
        "keeping '%.1f'\n" ] ],
    [ 'a measurement that is not an object', 'EZO_RTD',
      { temperature => 40 },
      {},
      [ "Device Test temperature is not an object, ignored\n" ] ],
    [ 'Measurements that is not an object', 'EZO_RTD',
      [ 'temperature' ],
      {},
      [ "Device Test: Measurements is not an object, ignored\n" ] ]
  );
  foreach my $case (@cases) {
    my ($name, $type, $measurements, $changes, $warnings) = @{$case};
    my ($expected) = measurements ($type);
    foreach my $m (keys %{$changes}) {
      $expected->{$m}{$_} = $changes->{$m}{$_} foreach (keys %{$changes->{$m}});
    }
    my ($settings, @warnings) = measurements ($type, $measurements);
    is_deeply ($settings, $expected, $name);
    is_deeply (\@warnings, $warnings, "$name: the warnings");
  }
};

subtest 'dose limits' => sub {
  # The name of each case, the device type, its Limits, the limits loaded,
  # and the warnings.
  my @cases = (
    [ 'both limits', 'EZO_PMP', { Dose => 5, Day => 20 },
      { Dose => 5, Day => 20 }, [] ],
    [ 'the large pump', 'EZO_PMPL', { Dose => 50, Day => 200 },
      { Dose => 50, Day => 200 }, [] ],
    [ 'no limits', 'EZO_PMP', undef, {}, [] ],
    [ 'only a dose limit', 'EZO_PMP', { Dose => 5 }, { Dose => 5 }, [] ],
    [ 'only a day limit', 'EZO_PMP', { Day => 20 }, { Day => 20 }, [] ],
    [ 'limits that are not numbers above 0', 'EZO_PMP',
      { Dose => 0, Day => 'lots' }, {},
      [ "Device Pump: limit Day is not a number above 0, ignored\n",
        "Device Pump: limit Dose is not a number above 0, ignored\n" ] ],
    [ 'an unknown limit', 'EZO_PMP', { Dose => 5, Day => 20, Week => 100 },
      { Dose => 5, Day => 20 },
      [ "Device Pump: unknown limit Week, ignored\n" ] ],
    [ 'limits that are not an object', 'EZO_PMP', [5, 20], {},
      [ "Device Pump: Limits is not an object, ignored\n" ] ],
    [ 'a device that cannot dispense', 'EZO_PH', { Dose => 5, Day => 20 },
      undef, [ "Device Pump can't dispense, Limits ignored\n" ] ],
    [ 'nor has limits', 'EZO_PH', undef, undef, [] ]
  );
  foreach my $case (@cases) {
    my ($name, $type, $limits, $expected, $warnings) = @{$case};
    my ($manager, @warnings) = manager ({ Devices => { Pump => {
      Type => $type, (defined $limits ? (Limits => $limits) : ())
    } } });
    is_deeply (device ($manager, 'Pump')->{Limits}, $expected, $name);
    is_deeply (\@warnings, $warnings, "$name: the warnings");
  }
};

subtest 'flow meters' => sub {
  # The name of each case, the device type, its settings, the settings
  # loaded, and the warnings.
  my @cases = (
    [ 'a type', 'EZO_FLO', { FlowMeterType => '1/2' },
      { FlowMeterType => '1/2' }, [] ],
    [ 'K values', 'EZO_FLO', { KValues => [[1, 450], [2.5, 900]] },
      { KValues => [[1, 450], [2.5, 900]] }, [] ],
    [ 'no K values', 'EZO_FLO', { KValues => [] }, { KValues => [] }, [] ],
    [ 'neither', 'EZO_FLO', {}, {},
      [ "Device Flow needs FlowMeterType or KValues; its flow meter is left " .
        "as it is\n" ] ],
    [ 'both', 'EZO_FLO', { FlowMeterType => '1/2', KValues => [[1, 450]] },
      {}, [ "Device Flow: FlowMeterType and KValues can't both be given, " .
        "both ignored\n" ] ],
    [ 'a type the device does not know', 'EZO_FLO', { FlowMeterType => '1' },
      {}, [ "Device Flow: FlowMeterType '1' is not one of 1/4, 3/8, 1/2, " .
        "3/4, ignored\n" ] ],
    map ({
      [ "K values $_->[0]", 'EZO_FLO', { KValues => $_->[1] }, {},
        [ "Device Flow: KValues is not a list of pairs of numbers, " .
          "ignored\n" ] ]
    } (
      ['that are not a list', '1,450'],
      ['that are not pairs', [[1, 450, 3]]],
      ['that are not numbers', [[1, 'many']]],
      ['that are not lists', [1, 450]]
    )),
    [ 'a device without a flow meter', 'EZO_PH',
      { FlowMeterType => '1/2', KValues => [[1, 450]] }, {},
      [ "Device Flow has no flow meter, FlowMeterType and KValues ignored\n" ] ]
  );
  foreach my $case (@cases) {
    my ($name, $type, $settings, $expected, $warnings) = @{$case};
    my ($manager, @warnings) = manager ({ Devices => { Flow => {
      Type => $type, %{$settings}
    } } });
    my $device = device ($manager, 'Flow');
    is_deeply ({
      map { exists $device->{$_} ? ($_ => $device->{$_}) : () }
        qw (FlowMeterType KValues)
    }, $expected, $name);
    is_deeply (\@warnings, $warnings, "$name: the warnings");
  }
};

subtest 'rules' => sub {
  my $devices = {
    Tank => {
      Type => 'EZO_PH', Measurements => { ph => { WarningMinimum => 5.8 } }
    },
    Air  => { Type => 'BME280' },
    Pump => { Type => 'EZO_PMP' }
  };
  my $email = { Action => 'EmailAdmin', Delay => 60 };
  my $dose = {
    Action => 'Dispense', Device => 'Pump', Value => 10, Delay => 60
  };
  my %low = (Device => 'Tank', Measurement => 'ph', Limit => 'WarningMinimum');
  # A rule watching the low pH warning, with the given changes.
  my $rule = sub { return { %low, Responses => [$email], @_ } };
  # The name of each case, its rules, the rules loaded, and the warnings.
  my @cases = (
    [ 'a rule', [ $rule->() ], [ $rule->() ], [] ],
    [ 'every setting',
      [ $rule->(Responses => [ $email, $dose ]) ],
      [ $rule->(Responses => [ $email, $dose ]) ],
      [] ],
    [ 'a delay of 0',
      [ $rule->(Responses => [ { %{$email}, Delay => 0 } ]) ],
      [ $rule->(Responses => [ { %{$email}, Delay => 0 } ]) ],
      [] ],
    [ 'a response without a delay',
      [ $rule->(Responses => [ { Action => 'EmailAdmin' }, $email ]) ],
      [ $rule->() ],
      [ "Rule 1 response 1: Delay is not a number of 0 or more, ignored\n" ] ],
    [ 'a rule on the range of the plot',
      [ $rule->(
        Device => 'Air', Measurement => 'humidity', Limit => 'Maximum'
      ) ],
      [ $rule->(
        Device => 'Air', Measurement => 'humidity', Limit => 'Maximum'
      ) ],
      [] ],
    [ 'an unknown setting',
      [ $rule->(ValuePot => 5.5) ],
      [ $rule->() ],
      [ "Rule 1: unknown setting ValuePot, ignored\n" ] ],
    [ 'an unknown device',
      [ $rule->(Device => 'Nosuch'), $rule->() ],
      [ $rule->() ],
      [ "Rule 1: no device 'Nosuch', ignored\n" ] ],
    [ 'an unknown measurement',
      [ $rule->(Measurement => 'humidity') ],
      [],
      [ "Rule 1: device Tank has no measurement 'humidity', ignored\n" ] ],
    [ 'a rule on a pump total',
      [ $rule->(
        Device => 'Pump', Measurement => 'total_volume', Limit => 'Maximum'
      ) ],
      [ $rule->(
        Device => 'Pump', Measurement => 'total_volume', Limit => 'Maximum'
      ) ],
      [] ],
    [ 'a limit that does not exist',
      [ $rule->(Limit => 'Lowest') ],
      [],
      [ "Rule 1: 'Lowest' is not a limit, ignored\n" ] ],
    [ 'a limit that is not set',
      [ $rule->(Limit => 'ErrorMinimum') ],
      [],
      [ "Rule 1: Tank ph has no ErrorMinimum, ignored\n" ] ],
    [ 'no responses',
      [ $rule->(Responses => []), $rule->(Responses => $email) ],
      [],
      [ "Rule 1: no responses, ignored\n",
        "Rule 2: no responses, ignored\n" ] ],
    [ 'bad responses',
      [ $rule->(Responses => [
        'EmailAdmin',
        { Action => 'Shout' },
        { %{$email}, Delay => -5 },
        { %{$email}, Volume => 10 },
        { %{$dose}, Device => 'Pump_9' },
        { %{$dose}, Device => 'Air' },
        { %{$dose}, Value => 0 },
        { Action => 'Dispense', Value => 10 }
      ]) ],
      [ $rule->(Responses => [ $email ]) ],
      [ "Rule 1 response 1 is not an object, ignored\n",
        "Rule 1 response 2: unknown action 'Shout', ignored\n",
        "Rule 1 response 3: Delay is not a number of 0 or more, ignored\n",
        "Rule 1 response 4: unknown setting Volume, ignored\n",
        "Rule 1 response 5: no device 'Pump_9', ignored\n",
        "Rule 1 response 6: device Air can't dispense, ignored\n",
        "Rule 1 response 7: Value is not a number above 0, ignored\n",
        "Rule 1 response 8: no device '', ignored\n" ] ],
    [ 'a rule that is not an object',
      [ 'Tank' ],
      [],
      [ "Rule 1 is not an object, ignored\n" ] ],
    [ 'rules that are not a list',
      { Tank => $rule->() },
      [],
      [ "Rules is not a list, ignored\n" ] ]
  );
  foreach my $case (@cases) {
    my ($name, $rules, $expected, $warnings) = @{$case};
    my ($manager, @warnings) = manager ({
      Devices => $devices, Rules => $rules
    });
    is_deeply ($manager->{config}{Rules}, $expected, $name);
    is_deeply (\@warnings, $warnings, "$name: the warnings");
  }
  my ($manager) = manager ({ Devices => $devices });
  is_deeply ($manager->{config}{Rules}, [], 'no rules');
};

subtest 'bad entries' => sub {
  my ($manager, @warnings) = manager ({
    Devices => {
      'Mystery' => { Type => 'XYZ' },
      'Untyped' => { Name => 'No type' },
      'Good RTD' => { Type => 'EZO_RTD' }
    }
  });
  ok (!defined device ($manager, 'Mystery'), 'an unsupported type is skipped');
  ok (!defined device ($manager, 'Untyped'), 'a missing type is skipped');
  ok (defined device ($manager, 'Good RTD'), 'the other devices are loaded');
  is_deeply (\@warnings, [
    "Device Mystery: unsupported device type XYZ, ignored\n",
    "Device Untyped: unsupported device type none, ignored\n"
  ], 'a warning for each, and no others');
};

subtest 'unreadable files' => sub {
  eval { GrowBot::Config->new ("$dir/missing.json") };
  like ($@, qr/Unable to open configuration file/, 'a missing file');
  open my $fh, '>', "$dir/broken.json" or die $!;
  print $fh '{"Devices": {';
  close $fh;
  eval { GrowBot::Config->new ("$dir/broken.json") };
  isnt ($@, '', 'a file that is not JSON');
  # °C in Latin-1, which isn't UTF-8.
  open $fh, '>:raw', "$dir/latin1.json" or die $!;
  print $fh qq({"AppName": "Tank \xb0C"});
  close $fh;
  my @warnings;
  {
    local $SIG{__WARN__} = sub { push @warnings, @_ };
    eval { GrowBot::Config->new ("$dir/latin1.json") };
  }
  like ($@, qr/UTF-8/, 'a file that is not UTF-8');
  is_deeply (\@warnings, [], 'is refused without a warning');
  eval { GrowBot::Config->new };
  like ($@, qr/^Usage:/, 'no file');
  eval { GrowBot::Model::DeviceManager->new };
  like ($@, qr/^Usage:/, 'a device manager without a config');
  eval { GrowBot::Model::DeviceManager->new ("$dir/broken.json") };
  like ($@, qr/^Usage:/, 'a device manager given a file instead of a config');
};

subtest 'separate managers' => sub {
  my ($first) = manager ({
    AppName => 'First', Devices => { 'First RTD' => { Type => 'EZO_RTD' } }
  });
  my ($second) = manager ({});
  is (settings ($second)->name, 'GrowBot',
    'a later manager has the default name');
  ok (!grep ({ $_ eq 'First RTD' } $second->devices),
    "and not the earlier manager's devices");
};

subtest 'checking devices' => sub {
  my ($manager) = manager ({
    Devices => {
      pH => { Type => 'EZO_PH' },
      Air => { Type => 'BME280' },
      Spare => { Type => 'EZO_RTD' }
    },
    Rules => [ {
      Device => 'pH', Measurement => 'ph', Limit => 'Minimum',
      Responses => [ { Action => 'EmailAdmin', Delay => 60 } ]
    } ]
  });
  my $check = $manager->checkDevices ({
    pH => { Type => 'EZO_PH' },
    Air => { Type => 'BME280', Name => 'Outside' },
    RTD => { Type => 'EZO_RTD', Options => ['/dev/i2c-1', '0x66'] },
    'a.b' => { Type => 'EZO_RTD' },
    'a/b' => { Type => 'EZO_RTD' },
    '' => { Type => 'EZO_RTD' },
    "a\tb" => { Type => 'EZO_RTD' },
    Text => 'EZO_RTD',
    Listed => { Type => 'EZO_RTD', Name => 'Tank', Options => '/dev/i2c-1' },
    Nested => { Type => 'EZO_RTD', Options => [['/dev/i2c-1']] }
  });
  my $why = "a key can't be empty, or have a dot, a slash, or a control " .
    "character, ignored";
  my @logged = (
    "Device '': $why",
    'Device Listed: Options is not a list of values, ignored',
    'Device Nested: Options is not a list of values, ignored',
    'Device Text is not an object, ignored',
    "Device 'a\tb': $why",
    "Device 'a.b': $why",
    "Device 'a/b': $why"
  );
  is_deeply ($check, {
    warnings => [map { s/Listed/Tank/r } @logged],
    logged => \@logged,
    added => [qw (Listed Nested RTD)],
    changed => ['Air'],
    removed => ['Spare']
  }, 'the warnings, without line ends, and the changes');
  is_deeply ([sort $manager->devices], [qw (Air Spare pH)],
    'nothing is applied');
  is ($manager->{config}{Devices}{Air}{Name}, 'Air', 'nor changed');

  is_deeply ($manager->checkDevices ({ Air => { Type => 'BME280' } }), {
    warnings => ['Rule 1: there is no device pH'],
    logged => ["Rule 1: no device 'pH', ignored"],
    added => [], changed => [], removed => [qw (Spare pH)]
  }, 'the rules in config.json are checked with the devices');
  is_deeply ($manager->checkDevices ([]), {
    warnings => [
      'Devices is not an object, ignored', 'Rule 1: there is no device pH'
    ],
    logged => [
      'Devices is not an object, ignored', "Rule 1: no device 'pH', ignored"
    ],
    added => [], changed => [], removed => [qw (Air Spare pH)]
  }, 'devices that are not an object');
  my %same = (
    pH => { Type => 'EZO_PH' },
    Air => { Type => 'BME280' },
    Spare => { Type => 'EZO_RTD' }
  );
  is_deeply ($manager->checkDevices (\%same), {
    warnings => [], logged => [], added => [], changed => [], removed => []
  }, 'the same devices change nothing');
  is_deeply ($manager->checkDevices (\%same, undef, "$dir/other"), {
    warnings => [], logged => [],
    added => [], changed => [qw (Air Spare pH)], removed => []
  }, 'unless the data folder is new');

  # The rules name one device that is renamed, and one that is removed.
  my $rule = sub {
    my ($device, $type, $limit, $pump) = @_;
    return {
      Device => $device, Measurement => $type, Limit => $limit,
      Responses => [
        { Action => 'EmailAdmin', Delay => 60 },
        { Action => 'Dispense', Device => $pump, Value => 1, Delay => 60 }
      ]
    };
  };
  ($manager) = manager ({ Devices => {
    pH => { Type => 'EZO_PH' }, Base => { Type => 'EZO_PMP', Name => 'Pump' }
  } });
  $check = $manager->checkDevices (
    { pH => { Type => 'EZO_PH', Name => 'Tank' } }, undef, undef, [
      $rule->('Base', 'volume', 'Minimum', 'Base'),
      $rule->('pH', 'lux', 'Minimum', 'Base'),
      $rule->('pH', 'ph', 'WarningMinimum', 'Base'),
      $rule->('pH', 'ph', 'Minimum', 'Base'),
      $rule->('pH', 'ph', 'Minimum', 'pH')
    ]
  );
  is_deeply ($check->{warnings}, [
    'Rule 1: there is no device Pump',
    "Rule 2: device Tank has no measurement 'lux', ignored",
    'Rule 3: set the {WarningMinimum} of ph on the device Tank first',
    'Rule 4, response 2: there is no device Pump',
    "Rule 5, response 2: device Tank can't dispense, ignored"
  ], "the warnings about the rules have the devices' names");
  is_deeply ($check->{logged}, [
    "Rule 1: no device 'Base', ignored",
    "Rule 2: device pH has no measurement 'lux', ignored",
    'Rule 3: pH ph has no WarningMinimum, ignored',
    "Rule 4 response 2: no device 'Base', ignored",
    "Rule 5 response 2: device pH can't dispense, ignored"
  ], 'and their keys for the log');

  # Settings that can't be used.
  $check = $manager->checkDevices ({
    Flow => { Type => 'EZO_FLO', KValues => [[1, 'x']] },
    Meter => { Type => 'EZO_FLO' },
    Pump => { Type => 'EZO_PMP', KValues => [[1, 2]] },
    Tank => { Type => 'EZO_RTD', Limits => { Day => 5 }, Measurements => {
      temperature => { Format => 'x', Minimum => 'cold', Unit => 'mL' }
    } },
    pH => { Type => 'EZO_PH', Name => 'Acid', Measurements => {
      ph => { Minimum => 'low' }
    } }
  }, undef, undef, []);
  is_deeply ($check->{warnings}, [
    'Device Flow: each K value needs two numbers',
    'Device Meter: choose a flow meter',
    "Device Pump has no flow meter, so it can't have KValues",
    "Device Tank can't dispense, so it can't have Limits",
    "Device Tank, temperature: the unit can't be changed to 'mL'",
    "Device Tank, temperature: Format 'x' needs one number format, such as " .
      '%.1f',
    'Device Acid, ph: {Minimum} is not a number'
  ], 'the warnings about the devices say what to do');
  is_deeply ($check->{logged}, [
    'Device Flow: KValues is not a list of pairs of numbers, ignored',
    'Device Meter needs FlowMeterType or KValues; its flow meter is left as ' .
      'it is',
    'Device Pump has no flow meter, KValues ignored',
    "Device Tank can't dispense, Limits ignored",
    "Device Tank temperature: unable to convert '\x{b0}C' to 'mL'; keeping " .
      "'\x{b0}C' and the default limits",
    "Device Tank temperature: Format 'x' needs one % conversion; keeping " .
      "'%.1f'",
    'Device pH ph: Minimum is not a number, ignored'
  ], 'and the log what is wrong');

  # Rules with a choice that wasn't made on the page.
  my %watch = (Device => 'pH', Measurement => 'ph', Limit => 'Minimum');
  $check = $manager->checkDevices (
    { pH => { Type => 'EZO_PH' } }, undef, undef, [
      {},
      { Device => 'pH' },
      { Device => 'pH', Measurement => 'ph' },
      { %watch, Responses => [] },
      { %watch, Responses => [{}, { Action => 'Dispense' }] }
    ]
  );
  is_deeply ($check->{warnings}, [
    'Rule 1: choose a device',
    'Rule 2: choose a measurement',
    'Rule 3: choose a limit',
    'Rule 4: add a response',
    'Rule 5, response 1: choose a response',
    'Rule 5, response 2: choose a pump'
  ], 'the warnings say what to choose');
  is_deeply ($check->{logged}, [
    "Rule 1: no device '', ignored",
    "Rule 2: device pH has no measurement '', ignored",
    "Rule 3: '' is not a limit, ignored",
    'Rule 4: no responses, ignored',
    "Rule 5 response 1: unknown action '', ignored",
    "Rule 5 response 2: no device '', ignored",
    'Rule 5: no responses, ignored'
  ], 'and the log what is wrong');
};

subtest 'saving the devices' => sub {
  my $file = "$dir/saved.json";
  my $before = qq({"AppName": "Tank \xc2\xb0C", "RequireHTTPS": false,\n) .
    qq( "Devices": {"pH": {"Type": "EZO_PH"}}, "Rules": []}\n);
  open my $fh, '>:raw', $file or die $!;
  print $fh $before;
  close $fh;
  chmod 0600, $file or die $!;
  my $config = GrowBot::Config->new ($file);
  # A change made by hand since the start is kept.
  my $edited = $before =~ s/"Rules": \[\]/"Rules": [], "TimeZone": "UTC"/r;
  open $fh, '>:raw', $file or die $!;
  print $fh $edited;
  close $fh;
  my $devices = {
    RTD => { Type => 'EZO_RTD', Options => ['/dev/i2c-1', '0x66'] }
  };
  $config->save ({ Devices => $devices });
  $devices->{RTD}{Name} = 'Changed after saving';
  open $fh, '<:raw', $file or die $!;
  my $saved = join '', <$fh>;
  close $fh;
  is ($saved, <<"JSON", 'the new devices, the rest kept, sorted and indented');
{
  "AppName": "Tank \xc2\xb0C",
  "Devices": {
    "RTD": {
      "Options": [
        "/dev/i2c-1",
        "0x66"
      ],
      "Type": "EZO_RTD"
    }
  },
  "RequireHTTPS": false,
  "Rules": [],
  "TimeZone": "UTC"
}
JSON
  open $fh, '<:raw', "$file.bak" or die $!;
  is (join ('', <$fh>), $edited, 'the previous file is kept');
  close $fh;
  is ((stat $file)[2] & 07777, 0600, 'with the permissions it had');
  ok (!-e "$file.tmp", 'and nothing left half written');
  is_deeply ($config->section ('Devices'), {
    RTD => { Type => 'EZO_RTD', Options => ['/dev/i2c-1', '0x66'] }
  }, 'the section has the devices as saved');
  is ($config->name, "Tank \x{b0}C",
    'the other settings are as they were read');

  open $fh, '>:raw', $file or die $!;
  print $fh '{"Devices": {';
  close $fh;
  eval { $config->save ({ Devices => {} }) };
  isnt ($@, '', 'a file that is no longer JSON is not written');
  open $fh, '<:raw', "$file.bak" or die $!;
  is (join ('', <$fh>), $edited, 'and the previous file is still kept');
  close $fh;
};

subtest 'checking and saving the settings' => sub {
  my $file = "$dir/settings.json";
  my $json = JSON::PP->new->utf8->canonical;
  open my $fh, '>:raw', $file or die $!;
  print $fh $json->encode ({
    AppName => 'Tank', AdminEmail => 'admin@example.com',
    TimeZone => 'America/Denver', Listen => 'port 80', Devices => {}
  });
  close $fh;
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  my $config = GrowBot::Config->new ($file);
  is_deeply (\@warnings, ["Listen is not a URL or a list of URLs, ignored\n"],
    'a setting in the file that is ignored');

  is_deeply ($config->checkSettings ({
    AppName => 'Greenhouse', TimeZone => 'UTC', Listen => 'http://*:3000'
  }), { warnings => [], logged => [] }, 'settings that can be used');
  is_deeply ($config->checkSettings ({
    TimeZone => 'Mars/Olympus_Mons', Listen => 'port 80',
    TrustedProxies => ['router']
  }), {
    warnings => [
      '{TimeZone} is not a known time zone, ignored',
      '{Listen}: enter one or more URLs, separated by commas',
      '{TrustedProxies}: enter one or more addresses, separated by commas'
    ],
    logged => [
      'TimeZone is not a known time zone, ignored',
      'Listen is not a URL or a list of URLs, ignored',
      'TrustedProxies is not an address or a list of addresses, ignored'
    ]
  }, 'the warnings about those that can\'t, for the page and for the log');
  is ($config->timeZone, 'America/Denver', 'checking changes nothing');

  @warnings = ();
  my $read = sub {
    open my $fh, '<:raw', $_[0] or die $!;
    local $/;
    return <$fh>;
  };
  my $previous = $read->($file);
  $config->save ({
    AppName => 'Greenhouse', AdminEmail => undef, TimeZone => undef,
    Devices => { pH => { Type => 'EZO_PH' } }
  });
  is_deeply ($json->decode ($read->($file)), {
    AppName => 'Greenhouse', Listen => 'port 80',
    Devices => { pH => { Type => 'EZO_PH' } }
  }, 'the settings and devices are written together, undef taken out');
  is ($read->("$file.bak"), $previous,
    'in one go, from the previous file');
  is ($config->name, 'Greenhouse', 'a saved setting is used');
  is ($config->adminEmail, undef, 'one taken out has none');
  is ($config->timeZone, 'UTC', 'or its default');
  is ($config->section ('TimeZone'), undef, 'and is not in the section');
  is_deeply ([$config->listen], ['http://*:8080'],
    'one not saved stays as it was read');
  is_deeply (\@warnings, [], 'and is not warned about again');

  $config->save ({
    TimeZone => 'Mars/Olympus_Mons', Listen => 'http://*:3000'
  });
  is_deeply (\@warnings, ["TimeZone is not a known time zone, ignored\n"],
    'a saved setting that can\'t be used is warned about');
  is ($config->timeZone, 'UTC', 'and left at its default');
  is_deeply ([$config->listen], ['http://*:3000'], 'the other is used');
};

subtest 'moving the data' => sub {
  my ($manager) = manager ({});
  my $settings = settings ($manager);
  my $top = tempdir (CLEANUP => 1);
  my $read = sub {
    my ($file) = @_;
    open my $fh, '<:raw', $file or return;
    return join '', <$fh>;
  };
  my $write = sub {
    my ($file, $text) = @_;
    open my $fh, '>:raw', $file or die "Unable to write $file: $!";
    print $fh $text;
    close $fh;
  };
  # A data folder with a device's files and the control log.
  my $data = sub {
    my ($folder) = @_;
    make_path ("$folder/Pump/calibration");
    $write->("$folder/Pump/doses.log", "a dose\n");
    $write->("$folder/Pump/calibration/1.json", '{}');
    $write->("$folder/control.log", "a login\n");
    utime 1000, 1000, "$folder/control.log";
    return $folder;
  };
  my $has = sub {
    my ($folder, $name) = @_;
    is_deeply ([
      map { $read->("$folder/$_") }
        qw (Pump/doses.log Pump/calibration/1.json control.log)
    ], ["a dose\n", '{}', "a login\n"], $name);
    is ((stat "$folder/control.log")[9], 1000, 'with their times');
  };

  my $old = $data->("$top/old");
  mkdir "$top/empty";
  mkdir "$top/full";
  $write->("$top/full/.hidden", '');
  $write->("$top/file", '');
  my @cases = (
    [ 'no name', '', "DataFolder is not a folder's name" ],
    [ 'a list', [$old], "DataFolder is not a folder's name" ],
    [ 'a file', "$top/file", "DataFolder $top/file is not a folder" ],
    [ 'a folder with a file', "$top/full",
      "DataFolder $top/full has files in it" ],
    [ 'a folder inside it', "$old/a/b",
      "DataFolder $old/a/b is inside the data folder $old" ]
  );
  foreach my $case (@cases) {
    my ($name, $to, $reason) = @{$case};
    is ($settings->checkMove ($old, $to), $reason, "$name is refused");
    ok (!eval { $settings->moveData ($old, $to); 1 }, 'and moves nothing');
    is ($@, "$reason\n", 'with the reason');
  }
  $has->($old, 'the data is where it was');

  is ($settings->checkMove ($old, "$old/"), undef, 'the same folder is fine');
  $settings->moveData ($old, "$old/");
  $has->($old, 'and stays as it is');

  is ($settings->checkMove ($old, "$top/a/b"), undef, 'a new folder is fine');
  ok (!-e "$top/a", 'and checking does not make it');
  $settings->moveData ($old, "$top/a/b");
  $has->("$top/a/b", 'the data is moved to a new folder');
  ok (!-e $old, 'and the old folder is gone');
  $settings->moveData ("$top/a/b", "$top/empty");
  $has->("$top/empty", 'and to an empty folder');
  # A data folder that is a link to where the files are.
  symlink "$top/empty", "$top/link";
  $settings->moveData ("$top/link", "$top/real");
  $has->("$top/real", 'and from behind a link');
  ok (!-e "$top/empty", 'without leaving a copy');
  $settings->moveData ("$top/real", "$top/empty");
  $settings->moveData ("$top/none", "$top/new");
  ok (!-e "$top/new", 'without data, there is nothing to move');

  SKIP: {
    my $shm = eval { tempdir (DIR => '/dev/shm', CLEANUP => 1) };
    skip 'there is no other file system to move to', 6
      unless (defined $shm && (stat $shm)[0] != (stat $top)[0]);
    # A cp that fails when it has copied some of the files.
    mkdir "$top/bin";
    $write->("$top/bin/cp", "#!/bin/sh\necho part > \"\$4/part\"\nexit 1\n");
    chmod 0755, "$top/bin/cp";
    {
      local $ENV{PATH} = "$top/bin:$ENV{PATH}";
      ok (!eval { $settings->moveData ("$top/empty", "$shm/data"); 1 },
        'a copy to another file system that fails');
    }
    is ($@, "Unable to copy the data from $top/empty to $shm/data\n", 'dies');
    is ($settings->checkMove ("$top/empty", "$shm/data"), undef,
      'and leaves nothing there');
    $settings->moveData ("$top/empty", "$shm/data");
    $has->("$shm/data", 'the data is moved to another file system');
    ok (!-e "$top/empty", 'and the old folder is gone');
  }
};

done_testing;
