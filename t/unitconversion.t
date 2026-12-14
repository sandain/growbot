use strict;
use warnings;
use utf8;
use v5.14;

use Test::More;
use UnitConversion qw (convert convertSI conversionFactors);

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

# Whether two numbers agree to within a relative tolerance.
sub close_to {
  my ($got, $expected, $tolerance) = @_;
  $tolerance //= 1e-12;
  return abs ($got - $expected) <= $tolerance * abs ($expected)
    if ($expected != 0);
  return abs ($got) <= $tolerance;
}

sub is_close {
  my ($got, $expected, $name) = @_;
  ok (close_to ($got, $expected), $name)
    or diag "got $got, expected $expected";
}

# Report the first ten failures, and how many there were.
sub diag_first {
  my @failures = @_;
  diag join "\n", grep { defined } @failures[0 .. 9];
  diag sprintf "%d failures in all", scalar @failures if (@failures > 10);
}

# Every exported unit, by the quantity it measures.  A unit added to the
# module must be added here, or the first test fails.
my %QUANTITIES = (
  time => [qw (
    PICOSECOND NANOSECOND MICROSECOND MILLISECOND SECOND MINUTE HOUR DAY WEEK
    YEAR
  )],
  temperature => [qw (CELSIUS KELVIN FAHRENHEIT RANKINE)],
  length => [qw (
    PICOMETRE NANOMETRE MICROMETRE MILLIMETRE CENTIMETRE METRE KILOMETRE INCH
    FOOT YARD MILE
  )],
  area => [qw (
    SQUAREMILLIMETRE SQUARECENTIMETRE SQUAREMETRE HECTARE SQUAREKILOMETRE
    SQUAREINCH SQUAREFOOT SQUAREYARD ACRE SQUAREMILE
  )],
  volume => [qw (
    CUBICCENTIMETRE CUBICMETRE PICOLITRE NANOLITRE MICROLITRE MILLILITRE
    CENTILITRE LITRE KILOLITRE CUBICINCH CUBICFOOT CUBICYARD TEASPOON
    TABLESPOON FLUIDOUNCE CUP PINT QUART GALLON
  )],
  flow => [qw (
    LITREPERSECOND LITREPERMINUTE LITREPERHOUR MILLILITREPERSECOND
    MILLILITREPERMINUTE MILLILITREPERHOUR GALLONPERSECOND GALLONPERMINUTE
    GALLONPERHOUR
  )],
  mass => [qw (
    PICOGRAM NANOGRAM MICROGRAM MILLIGRAM CENTIGRAM GRAM KILOGRAM TONNE
    KILOTONNE MEGATONNE GIGATONNE OUNCE POUND TON
  )],
  current => [qw (
    PICOAMPERE NANOAMPERE MICROAMPERE MILLIAMPERE AMPERE KILOAMPERE
  )],
  amount => [qw (PICOMOLE NANOMOLE MICROMOLE MILLIMOLE MOLE KILOMOLE)],
  intensity => [qw (MILLICANDELA CANDELA KILOCANDELA)],
  illuminance => [qw (MILLILUX LUX KILOLUX FOOTCANDLE)],
  pressure => [qw (
    PASCAL HECTOPASCAL KILOPASCAL MEGAPASCAL MILLIBAR BAR ATMOSPHERE PSI
    INCHMERCURY MILLIMETREMERCURY INCHWATER CENTIMETREWATER
  )],
  voltage => [qw (PICOVOLT NANOVOLT MICROVOLT MILLIVOLT VOLT KILOVOLT)],
  conductance => [qw (
    PICOSIEMENS NANOSIEMENS MICROSIEMENS MILLISIEMENS SIEMENS KILOSIEMENS
  )],
  conductivity => [qw (
    MICROSIEMENSPERCENTIMETRE MILLISIEMENSPERCENTIMETRE DECISIEMENSPERMETRE
    SIEMENSPERMETRE
  )],
  power => [qw (
    MILLIWATT WATT KILOWATT MEGAWATT HORSEPOWER BTUPERHOUR
  )],
  energy => [qw (
    JOULE KILOJOULE MEGAJOULE WATTHOUR KILOWATTHOUR CALORIE KILOCALORIE BTU
  )],
  ratio => [qw (PERCENT PARTSPERTHOUSAND PARTSPERMILLION)]
);

# The symbol of each unit, and the quantity it measures.
my (%symbol, %quantity);
foreach my $q (keys %QUANTITIES) {
  foreach my $name (@{$QUANTITIES{$q}}) {
    $symbol{$name} = UnitConversion->can ($name)->();
    $quantity{$name} = $q;
  }
}

subtest 'every exported unit is listed here' => sub {
  my @exported = grep { /^[A-Z]+$/ } @UnitConversion::EXPORT_OK;
  is_deeply (
    [sort grep { !defined $quantity{$_} } @exported], [],
    'no exported unit is missing from the list'
  );
  is_deeply (
    [sort grep { my $n = $_; !grep { $_ eq $n } @exported } keys %quantity],
    [], 'no listed unit is missing from the exports'
  );
};

subtest 'units of the same quantity convert consistently' => sub {
  foreach my $q (sort keys %QUANTITIES) {
    my @units = map { $symbol{$_} } @{$QUANTITIES{$q}};
    my @failures;
    foreach my $a (@units) {
      foreach my $b (@units) {
        my $ab = eval { convert (1.5, $a, $b) };
        unless (defined $ab) {
          push @failures, "$a to $b dies: $@";
          next;
        }
        # Converting back gives the starting value.
        my $back = convert ($ab, $b, $a);
        push @failures, "$a to $b and back gives $back"
          unless (close_to ($back, 1.5, 1e-9));
        # Going through any third unit gives the same result.
        foreach my $c (@units) {
          my $direct = convert (1.5, $a, $c);
          my $through = convert ($ab, $b, $c);
          push @failures, "$a to $c is $direct, but through $b is $through"
            unless (close_to ($through, $direct, 1e-9));
        }
      }
    }
    ok (!@failures, $q) or diag_first (@failures);
  }
};

subtest 'units of different quantities do not convert' => sub {
  my @failures;
  foreach my $a (sort keys %symbol) {
    foreach my $b (sort keys %symbol) {
      next if ($quantity{$a} eq $quantity{$b});
      my $result = eval { convert (1, $symbol{$a}, $symbol{$b}) };
      push @failures, "$symbol{$a} to $symbol{$b} gives $result"
        if (defined $result);
      push @failures, "$symbol{$a} to $symbol{$b} dies with: $@"
        if (!defined $result && $@ !~ /^Cannot convert /);
    }
  }
  ok (!@failures, 'every pair dies with "Cannot convert"')
    or diag_first (@failures);
};

subtest 'known values' => sub {
  my @known = (
    [0, '°C', '°F', 32],
    [100, '°C', '°F', 212],
    [0, '°C', 'K', 273.15],
    [32, '°F', '°R', 491.67],
    [1, 'in', 'cm', 2.54],
    [1, 'ft', 'm', 0.3048],
    [1, 'mi', 'm', 1609.344],
    [1, 'ac', 'm²', 4046.8564224],
    [1, 'ha', 'm²', 10000],
    [1, 'gal', 'L', 3.785411784],
    [1, 'qt', 'L', 0.946352946],
    [1, 'pt', 'mL', 473.176473],
    [1, 'c', 'mL', 236.5882365],
    [1, 'fl oz', 'mL', 29.5735295625],
    [1, 'tbsp', 'mL', 14.78676478125],
    [1, 'tsp', 'mL', 4.92892159375],
    [1, 'in³', 'mL', 16.387064],
    [1, 'oz', 'g', 28.349523125],
    [1, 'lb', 'g', 453.59237],
    [1, 'ton', 'lb', 2000],
    [1, 't', 'kg', 1000],
    [1, 'yr', 'd', 365.25],
    [1, 'wk', 'h', 168],
    [1, 'atm', 'Pa', 101325],
    [1, 'bar', 'Pa', 100000],
    [1, 'mbar', 'hPa', 1],
    [1, 'psi', 'Pa', 6894.757293168361],
    [1, 'inHg', 'Pa', 3386.388640341],
    [1, 'mmHg', 'Pa', 133.322387415],
    [1, 'inH₂O', 'Pa', 249.08891],
    [1, 'cmH₂O', 'Pa', 98.0665],
    [1, 'mS/cm', 'μS/cm', 1000],
    [1, 'dS/m', 'mS/cm', 1],
    [1, 'S/m', 'mS/cm', 10],
    [1, 'hp', 'W', 745.69987158227022],
    [1, 'BTU/h', 'W', 1055.05585262 / 3600],
    [1, 'BTU', 'J', 1055.05585262],
    [1, 'cal', 'J', 4.184],
    [1, 'kcal', 'J', 4184],
    [1, 'kWh', 'J', 3600000],
    [1, 'fc', 'lx', 10.763910416709722],
    [1, '%', 'ppt', 10],
    [1, '%', 'ppm', 10000],
    [1, 'L/min', 'L/h', 60],
    [1, 'gal/min', 'L/h', 227.12470704]
  );
  foreach my $k (@known) {
    my ($value, $from, $to, $expected) = @$k;
    is_close (convert ($value, $from, $to), $expected, "$value $from in $to");
  }
};

subtest 'SI prefixes' => sub {
  my %prefixes = (
    Q => 1e30, R => 1e27, Y => 1e24, Z => 1e21, E => 1e18, P => 1e15,
    T => 1e12, G => 1e9, M => 1e6, k => 1e3, h => 1e2, da => 1e1,
    d => 1e-1, c => 1e-2, m => 1e-3, 'μ' => 1e-6, n => 1e-9, p => 1e-12,
    f => 1e-15, a => 1e-18, z => 1e-21, y => 1e-24, r => 1e-27, q => 1e-30
  );
  foreach my $p (sort keys %prefixes) {
    is_close (convertSI (1, "${p}m", 'm'), $prefixes{$p}, "1 ${p}m in m");
    is_close (convert (1, "${p}m", 'm'), $prefixes{$p},
      "convert agrees for ${p}m");
  }
  is_close (convert (1, 'm³', 'cm³'), 1e6, 'a prefix is raised to the power');
  is_close (convert (1, 'dL', 'gal'), 0.1 / 3.785411784,
    'a prefix not in the table converts through the unit in the table');
};

subtest 'quotients' => sub {
  is_close (convert (1, 'L/min', 'gal/h'), 60 / 3.785411784, 'L/min in gal/h');
  is_close (convert (1, 'mg/L', 'g/gal'), 0.001 * 3.785411784, 'mg/L in g/gal');
  is_close (convert (1, 'km/h', 'm/s'), 1000 / 3600, 'km/h in m/s');
  ok (!defined eval { convert (1, '°C/s', '°F/s') },
    'a quotient of units with different zeros does not convert');
};

subtest 'lookalike characters' => sub {
  is_close (convert (1, "\x{00B5}L", 'mL'), 0.001, 'the micro sign for μ');
  is_close (convert (1, 'uL', 'mL'), 0.001, 'u for μ');
  is_close (convert (1, 'uS/cm', 'mS/cm'), 0.001, 'u for μ in a quotient');
  is_close (convert (0, "\x{212A}", '°C'), -273.15, 'the kelvin sign for K');
  is_close (convert (0, "\x{2103}", '°F'), 32, 'the degree Celsius sign');
  is_close (convert (32, "\x{2109}", '°C'), 0, 'the degree Fahrenheit sign');
};

subtest 'conversion factors' => sub {
  my @known = (
    ['°C', '°F', 1.8, 32],
    ['°F', '°C', 5 / 9, -160 / 9],
    ['K', '°C', 1, -273.15],
    ['°R', 'K', 5 / 9, 0],
    ['L/min', 'gal/h', 60 / 3.785411784, 0],
    ['km', 'm', 1000, 0],
    ['uS/cm', 'mS/cm', 0.001, 0]
  );
  foreach my $k (@known) {
    my ($from, $to, $scale, $offset) = @$k;
    my @factors = conversionFactors ($from, $to);
    ok (close_to ($factors[0], $scale) && close_to ($factors[1], $offset),
      "$from to $to") or diag "got (@factors), expected ($scale $offset)";
  }
  # Compared as numbers, since 1.7999999999999972 prints as 1.8.
  my ($scale, $offset) = conversionFactors ('°C', '°F');
  ok ($scale == 1.8 && $offset == 32,
    'exactly 1.8 and 32, despite rounding in the offset')
    or diag sprintf "got %.17g and %.17g", $scale, $offset;
  # The factors agree with convert, and every scale is positive.
  my @failures;
  foreach my $q (sort keys %QUANTITIES) {
    my @units = map { $symbol{$_} } @{$QUANTITIES{$q}};
    foreach my $a (@units) {
      foreach my $b (@units) {
        my ($scale, $offset) = conversionFactors ($a, $b);
        push @failures, "$a to $b has scale $scale" unless ($scale > 0);
        foreach my $x (-40, 0, 1.5, 1000) {
          my $expected = convert ($x, $a, $b);
          my $got = $scale * $x + $offset;
          push @failures, "$x $a in $b is $expected, but the factors give $got"
            unless (close_to ($got, $expected, 1e-9) ||
              abs ($got - $expected) < 1e-9);
        }
      }
    }
  }
  ok (!@failures, 'the factors agree with convert for every pair')
    or diag_first (@failures);
  eval { conversionFactors ('m', 'g') };
  like ($@, qr/^Cannot convert m to g/, 'units that cannot be converted');
  eval { conversionFactors ('foo', 'm') };
  like ($@, qr/^Invalid starting unit foo/, 'an unknown unit');
};

subtest 'errors' => sub {
  eval { convert (1, 'foo', 'm') };
  like ($@, qr/^Invalid starting unit foo/, 'an unknown starting unit');
  eval { convert (1, 'm', 'foo') };
  like ($@, qr/^Invalid ending unit foo/, 'an unknown ending unit');
  eval { convert (1, 'm', 'g') };
  like ($@, qr/^Cannot convert m to g/, 'units of different quantities');
  eval { convert (1, 'lux', 'lx') };
  like ($@, qr/^Invalid starting unit lux/, 'a unit name in place of a symbol');
};

done_testing;
