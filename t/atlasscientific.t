use strict;
use warnings;
use utf8;
use v5.14;

use FindBin;
use lib "$FindBin::Bin/lib";

use Test::More;
use Device::I2C;
use FakeEZO;
use Device::AtlasScientific;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

# A driver for a fake device with the given model, firmware and replies.
sub ezo {
  my (%options) = @_;
  Device::I2C->clear;
  my $fake = Device::I2C->add (0x63, FakeEZO->new (%options));
  my $driver = Device::AtlasScientific->new ('/dev/i2c-1', 0x63);
  return ($driver, $fake);
}

# A reading as the drivers report it.
sub reading {
  my ($value, $unit, $minimum, $maximum) = @_;
  return {
    value => $value, unit => $unit, minimum => $minimum, maximum => $maximum
  };
}

subtest 'opening a device' => sub {
  my ($driver) = ezo (model => 'RTD', firmware => '2.10');
  isa_ok ($driver, 'Device::AtlasScientific::EZO_RTD');
  is ($driver->{firmware}, '2.10', 'the firmware is read');
  ($driver) = ezo (model => 'D.O.');
  isa_ok ($driver, 'Device::AtlasScientific::EZO_DO', 'older D.O. firmware');
  ($driver) = ezo (model => 'PMPL');
  isa_ok ($driver, 'Device::AtlasScientific::EZO_PMP', 'the large pump');

  Device::I2C->clear;
  eval { Device::AtlasScientific->new ('/dev/i2c-1', 0x63) };
  like ($@, qr/Unable to access device at 0x63/, 'no device at the address');
  eval { ezo (model => 'XYZ') };
  like ($@, qr/Unsupported device XYZ/, 'an unsupported model');
};

subtest 'response codes' => sub {
  my ($driver, $fake) = ezo (model => 'RTD');
  $fake->reply ('S,?' => '?S,c');
  $fake->reply (R => [[FakeEZO::BUSY, ''], [FakeEZO::SUCCESS, '25.104']]);
  is ($driver->measure->{temperature}{value}, '25.104',
    'a busy device is read again');
  $fake->reply (R => [FakeEZO::ERROR, '']);
  eval { $driver->measure };
  like ($@, qr/^Syntax error/, 'a syntax error');
  $fake->reply (R => [FakeEZO::NO_DATA, '']);
  eval { $driver->measure };
  like ($@, qr/No response from device/, 'no data');
};

subtest 'EZO-RTD' => sub {
  my %scales = (
    c => reading ('25.104', '°C', -126, 1254),
    k => reading ('25.104', 'K', 147.15, 1527.15),
    f => reading ('25.104', '°F', -194.8, 2289.2)
  );
  foreach my $scale (sort keys %scales) {
    my ($driver) = ezo (
      model => 'RTD', replies => { 'S,?' => "?S,$scale", R => '25.104' }
    );
    is_deeply ($driver->measure, { temperature => $scales{$scale} },
      "the $scale scale");
  }
};

subtest 'EZO-pH' => sub {
  my ($driver, $fake) = ezo (
    model => 'pH', firmware => '2.16',
    replies => { R => '7.012', 'pHext,?' => '?pHext,0' }
  );
  is_deeply ($driver->measure, { ph => reading ('7.012', 'pH', 0.001, 14) },
    'a reading');
  ($driver, $fake) = ezo (
    model => 'pH', firmware => '2.16',
    replies => { R => '7.012', 'pHext,?' => '?pHext,1' }
  );
  is_deeply ($driver->measure, { ph => reading ('7.012', 'pH', -1.6, 15.6) },
    'the extended scale');
  ($driver, $fake) = ezo (
    model => 'pH', firmware => '2.13', replies => { R => '7.012' }
  );
  $driver->measure;
  ok (!grep ({ /pHext/i } $fake->commands),
    'firmware before 2.14 is not asked for the extended scale');
  ($driver, $fake) = ezo (
    model => 'pH', firmware => '2.16',
    replies => { 'RT,25.0' => '7.012', 'pHext,?' => '?pHext,0' }
  );
  is ($driver->measure ('25.0')->{ph}{value}, '7.012',
    'a reading at a temperature');
  ok ((grep { $_ eq 'RT,25.0' } $fake->commands), 'sends RT');
  ($driver) = ezo (model => 'pH', firmware => '2.11');
  eval { $driver->measure ('25.0') };
  like ($@, qr/firmware < 2\.12/, 'needs firmware 2.12 for a temperature');
};

subtest 'EZO-ORP' => sub {
  my ($driver) = ezo (
    model => 'ORP', replies => { R => '225.4', 'ORPext,?' => '?ORPext,0' }
  );
  is_deeply ($driver->measure, {
    oxidation_reduction_potential => reading ('225.4', 'mV', -1019.9, 1019.9)
  }, 'a reading');
  ($driver) = ezo (
    model => 'ORP', replies => { R => '225.4', 'ORPext,?' => '?ORPext,1' }
  );
  is_deeply ($driver->measure, {
    oxidation_reduction_potential => reading ('225.4', 'mV', -2040, 2040)
  }, 'the extended scale');
};

subtest 'EZO-EC' => sub {
  my ($driver) = ezo (
    model => 'EC',
    replies => { 'O,?' => '?O,EC,TDS,S,SG', R => '1413,707,0.70,1.000' }
  );
  is_deeply ($driver->measure, {
    conductivity => reading ('1413', 'μS/cm', 0.07, 500000),
    total_dissolved_solids => reading ('707', 'ppm', 0, 500000),
    salinity => reading ('0.70', 'PSU', 0, 42),
    specific_gravity => reading ('1.000', '', 1, 1.3)
  }, 'every output');
  ($driver) = ezo (
    model => 'EC', replies => { 'O,?' => '?O,TDS,S', R => '707,0.70' }
  );
  is_deeply ([sort keys %{$driver->measure}],
    [qw (salinity total_dissolved_solids)], 'only the enabled outputs');
};

subtest 'EZO-DO' => sub {
  my ($driver) = ezo (
    model => 'DO', replies => { 'O,?' => '?O,MG,%', R => '8.23,95.1' }
  );
  is_deeply ($driver->measure, {
    dissolved_oxygen => reading ('8.23', 'mg/L', 0.01, 100),
    saturation => reading ('95.1', '%', 0.1, 400)
  }, 'every output');
};

subtest 'EZO-PMP' => sub {
  my ($driver) = ezo (
    model => 'PMP', replies => { 'O,?' => '?O,V,TV,ATV', R => '10.5,20.0,30.0' }
  );
  is_deeply ($driver->measure, {
    volume => reading ('10.5', 'mL', 0, 45000),
    total_volume => reading ('20.0', 'mL', 0, 45000),
    absolute_total_volume => reading ('30.0', 'mL', 0, 45000)
  }, 'every output');
};

subtest 'EZO-CO2' => sub {
  my ($driver) = ezo (
    model => 'CO2', replies => { 'O,?' => '?O,ppm,t', R => '410,22.5' }
  );
  is_deeply ($driver->measure, {
    carbon_dioxide => reading ('410', 'ppm', 0, 10000),
    temperature => reading ('22.5', '°C', -20, 50)
  }, 'every output');
};

subtest 'EZO-O2' => sub {
  my ($driver) = ezo (
    model => 'O2', replies => { 'O,?' => '?O,PPT,%', R => '209.5,20.95' }
  );
  is_deeply ($driver->measure, {
    oxygen => reading ('209.5', 'ppt', 0, 420),
    percent => reading ('20.95', '%', 0, 42)
  }, 'every output');
};

subtest 'EZO-HUM' => sub {
  # The datasheet shows this reply starting with "?,O" instead of "?O".
  my ($driver) = ezo (
    model => 'HUM',
    replies => { 'O,?' => '?,O,HUM,T,Dew', R => '45.2,22.1,9.8' }
  );
  is_deeply ($driver->measure, {
    humidity => reading ('45.2', '%', 0, 100),
    temperature => reading ('22.1', '°C', -20, 50),
    dew_point => reading ('9.8', '°C', -20, 50)
  }, 'every output');
};

subtest 'EZO-PRS' => sub {
  my %units = (
    psi => reading ('12.3', 'psi', -14.7, 65),
    kpa => reading ('12.3', 'kPa', -101.3, 448),
    inh2o => reading ('12.3', 'inH₂O', 0, 1800),
    cmh2o => reading ('12.3', 'cmH₂O', 0, 4570)
  );
  foreach my $unit (sort keys %units) {
    my ($driver) = ezo (
      model => 'PRS', replies => { R => '12.3', 'U,?' => "?U,$unit" }
    );
    is_deeply ($driver->measure, { pressure => $units{$unit} },
      "the device set to $unit");
  }
  my ($driver, $fake) = ezo (model => 'PRS', replies => { R => '12.3,inh2o' });
  is ($driver->measure->{pressure}{unit}, 'inH₂O',
    'the unit given in the reading');
  ok (!grep ({ $_ eq 'U,?' } $fake->commands),
    'the device is not asked for the unit then');
  $fake->clear_commands;
  is ($driver->pressureUnit ('inH₂O'), 'inH₂O', 'setting the unit');
  is_deeply ([$fake->commands], ['U,inH2O'],
    'sends the unit as the device names it');
};

subtest 'EZO-FLO' => sub {
  my %factors = (
    1 => ['L', 'L/min'],
    1000 => ['mL', 'mL/min'],
    0.264 => ['gal', 'gal/min'],
    2.5 => ['L×2.5', 'L×2.5/min']
  );
  foreach my $factor (sort { $a <=> $b } keys %factors) {
    my ($driver) = ezo (
      model => 'FLO',
      replies => {
        'O,?' => '?O,TV,FR', R => '100.5,2.3', 'CF,?' => "?CF,$factor",
        'Frp,?' => '?Frp,m'
      }
    );
    my $measure = $driver->measure;
    is ($measure->{total_volume}{unit}, $factors{$factor}[0],
      "the volume with a factor of $factor");
    is ($measure->{flow_rate}{unit}, $factors{$factor}[1],
      "the flow rate with a factor of $factor");
  }
  my ($driver) = ezo (
    model => 'FLO',
    replies => {
      'O,?' => '?O,FR', R => '2.3', 'CF,?' => '?CF,1', 'Frp,?' => '?Frp,h'
    }
  );
  is_deeply ($driver->measure, { flow_rate => reading ('2.3', 'L/h', 0, 1000) },
    'a flow rate per hour');
};

subtest 'EZO-RGB' => sub {
  my ($driver, $fake) = ezo (
    model => 'RGB', replies => { 'M,?' => '?M,0', R => '255,128,0' }
  );
  is_deeply ($driver->measure, {
    red => reading ('255', '', 0, 255),
    green => reading ('128', '', 0, 255),
    blue => reading ('0', '', 0, 255)
  }, 'red, green and blue');
  $fake->reply (R => 'Lux,1200');
  is_deeply ($driver->measure, { lux => reading ('1200', 'lx', 0, 65535) },
    'illuminance');
  $fake->reply (R => 'xyY,0.31,0.32,500');
  is_deeply ($driver->measure, {
    cie_x => reading ('0.31', '', 0, 1),
    cie_y => reading ('0.32', '', 0, 1),
    cie_luminance => reading ('500', '', 0, 65535)
  }, 'CIE');
  $fake->reply (R => 'no output');
  eval { $driver->measure };
  like ($@, qr/No output parameters are enabled/, 'no outputs enabled');

  ($driver, $fake) = ezo (
    model => 'RGB', replies => { 'M,?' => '?M,1', R => '255,128,0,*M' }
  );
  is ($driver->measure->{color_match}{value}, 1, 'a color match');
  $fake->reply (R => '255,128,0');
  is ($driver->measure->{color_match}{value}, 0, 'no color match');
};

subtest 'calibration words' => sub {
  # The model, the arguments, and the command the device is sent.
  my @calibrations = (
    [RTD => ['single', 25] => 'Cal,25'],
    [RTD => [25] => 'Cal,25'],
    [ORP => ['single', 225] => 'Cal,225'],
    [CO2 => ['single', 3000] => 'Cal,3000'],
    [O2 => ['single', 20.9] => 'Cal,20.9'],
    [EC => ['single', 1413] => 'Cal,1413'],
    [EC => ['high', 80000] => 'Cal,high,80000'],
    [PMP => ['SINGLE', 10.2] => 'Cal,10.2'],
    [DO => ['zero'] => 'Cal,0'],
    [DO => [0] => 'Cal,0'],
    [DO => ['atm'] => 'Cal'],
    [PRS => ['zero'] => 'Cal,0'],
    [PRS => ['high', 30] => 'Cal,30'],
    [PRS => [30] => 'Cal,30'],
    [RGB => ['single'] => 'Cal'],
    [RGB => [] => 'Cal']
  );
  foreach my $calibration (@calibrations) {
    my ($model, $args, $command) = @{$calibration};
    my ($driver, $fake) = ezo (model => $model);
    $fake->clear_commands;
    is ($driver->calibration (@{$args}), 1, "EZO-$model calibration @{$args}");
    is_deeply ([$fake->commands], [$command], "sends $command");
  }
  my @refused = (
    [RTD => ['single'] => 'Invalid calibration value: none'],
    [EC => ['single', 'x'] => 'Invalid calibration value: x'],
    [PRS => ['high', 0] => 'Invalid calibration value: 0'],
    [PRS => ['high'] => 'Invalid calibration value: none'],
    [RGB => ['clear'] => 'Invalid calibration point: clear']
  );
  foreach my $refusal (@refused) {
    my ($model, $args, $error) = @{$refusal};
    my ($driver, $fake) = ezo (model => $model);
    $fake->clear_commands;
    eval { $driver->calibration (@{$args}) };
    like ($@, qr/^\Q$error\E/, "EZO-$model refuses @{$args}");
    is_deeply ([$fake->commands], [], 'and sends nothing');
  }
};

done_testing;
