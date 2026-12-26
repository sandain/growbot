=encoding utf8

=head1 NAME

UnitConversion - Convert values between units of measurement.

=head1 SYNOPSIS

  use strict;
  use warnings;
  use utf8;
  use v5.8.3;

  use UnitConversion qw (convert CELSIUS FAHRENHEIT);

  # Convert 25 °C to °F.
  my $fahrenheit = convert (25, CELSIUS, FAHRENHEIT);

  # Units can also be given by their symbols.
  my $gallons = convert (10, 'L', 'gal');

  # Units that can't be converted die, so catch that where needed.
  my $value = eval { convert (1, 'm', 'kg') };
  warn $@ unless (defined $value);

=head1 DESCRIPTION

UnitConversion converts values between units of time, temperature, length,
area, volume, mass, electric current, amount of substance, luminous intensity,
pressure, voltage, conductance, power, energy and ratio, in both SI and US
customary units, and between quotients of them, such as flow rates.  Each unit
is named by a constant that holds its symbol (for example, C<CELSIUS> is
C<°C>).

The US customary units use their exact definitions: the international inch
(25.4 mm), the US gallon (231 in³) and the avoirdupois pound (453.59237 g).
C<TON> is the US short ton (2000 lb), and C<TONNE> is the metric ton
(1000 kg).

C<PSI> is a pound-force per square inch.  The mercury and water columns are
the conventional ones: mercury at 13595.1 kg/m³ and water at 1000 kg/m³,
under standard gravity (9.80665 m/s²).

C<HORSEPOWER> is mechanical horsepower (550 ft·lbf/s), C<BTU> is the
International Table BTU (1055.05585262 J), and C<CALORIE> is the
thermochemical calorie (4.184 J).  A food Calorie is a C<KILOCALORIE>.

C<PARTSPERTHOUSAND> (ppt) is parts per thousand, not parts per trillion.

C<YEAR> is the Julian year of 365.25 days, as defined by the International
Astronomical Union.  A Gregorian calendar year averages 365.2425 days.

Results are floating-point numbers, so round them for display.

=head2 Methods

=over 12

=item C<convert>

Takes a value, its unit and the unit to convert it to, and returns the
converted value.  A value converted to its own unit is returned unchanged.
Every prefix of a listed SI unit converts like that unit, even prefixes not
listed below (for example, dm to hm, or dL to gal).  Dies if a unit is
unknown, or if the two units can't be converted (for example, a length to a
mass).

A quotient of units converts part by part (for example, L/min to gal/h, or
mg/L to g/gal), and a/b/c is read as (a/b)/c.  Units with an offset, °C and
°F, can't be part of a quotient.

The micro sign (µ), the Kelvin sign (K), ℃ and ℉ are accepted in place of
μ, K, °C and °F, and a u in place of the μ prefix (for example, uL).

=item C<convertSI>

Takes a value, its unit and the unit to convert it to, where both are the
same SI unit with different prefixes, and returns the converted value.  Every
prefix from quecto (q) to quetta (Q) works, as do powers (for example, m³ to
cm³, or m⁻¹ to cm⁻¹).  Dies if a unit isn't an SI unit, or if the units or
their powers differ.

=item C<conversionFactors>

Takes two units, and returns the scale and the offset that convert a value
from the first to the second: C<convert ($value, $unita, $unitb)> is
C<$scale * $value + $offset>.  Every conversion here is a scale and an
offset, and every scale is positive.  The offset is nonzero only between
temperature units with different zeros (for example, °C to °F gives 1.8 and
32).  Converting many values with the factors is much faster than calling
C<convert> for each.  Dies as C<convert> does.

=back

=head2 Constants

The units, which can be exported, and their symbols.

=over 12

=item Time

C<PICOSECOND> (ps), C<NANOSECOND> (ns), C<MICROSECOND> (μs),
C<MILLISECOND> (ms), C<SECOND> (s), C<MINUTE> (min), C<HOUR> (h), C<DAY> (d),
C<WEEK> (wk), C<YEAR> (yr)

=item Temperature

C<CELSIUS> (°C), C<KELVIN> (K), C<FAHRENHEIT> (°F), C<RANKINE> (°R)

=item Length

C<PICOMETRE> (pm), C<NANOMETRE> (nm), C<MICROMETRE> (μm),
C<MILLIMETRE> (mm), C<CENTIMETRE> (cm), C<METRE> (m), C<KILOMETRE> (km),
C<INCH> (in), C<FOOT> (ft), C<YARD> (yd), C<MILE> (mi)

=item Area

C<SQUAREMILLIMETRE> (mm²), C<SQUARECENTIMETRE> (cm²), C<SQUAREMETRE> (m²),
C<HECTARE> (ha), C<SQUAREKILOMETRE> (km²), C<SQUAREINCH> (in²),
C<SQUAREFOOT> (ft²), C<SQUAREYARD> (yd²), C<ACRE> (ac), C<SQUAREMILE> (mi²)

=item Volume

C<CUBICCENTIMETRE> (cm³), C<CUBICMETRE> (m³), C<PICOLITRE> (pL),
C<NANOLITRE> (nL), C<MICROLITRE> (μL), C<MILLILITRE> (mL),
C<CENTILITRE> (cL), C<LITRE> (L), C<KILOLITRE> (kL), C<CUBICINCH> (in³),
C<CUBICFOOT> (ft³), C<CUBICYARD> (yd³), C<TEASPOON> (tsp),
C<TABLESPOON> (tbsp), C<FLUIDOUNCE> (fl oz), C<CUP> (c), C<PINT> (pt),
C<QUART> (qt), C<GALLON> (gal)

=item Flow rate

C<LITREPERSECOND> (L/s), C<LITREPERMINUTE> (L/min), C<LITREPERHOUR> (L/h),
C<MILLILITREPERSECOND> (mL/s), C<MILLILITREPERMINUTE> (mL/min),
C<MILLILITREPERHOUR> (mL/h), C<GALLONPERSECOND> (gal/s),
C<GALLONPERMINUTE> (gal/min), C<GALLONPERHOUR> (gal/h)

=item Mass

C<PICOGRAM> (pg), C<NANOGRAM> (ng), C<MICROGRAM> (μg), C<MILLIGRAM> (mg),
C<CENTIGRAM> (cg), C<GRAM> (g), C<KILOGRAM> (kg), C<TONNE> (t),
C<KILOTONNE> (kt), C<MEGATONNE> (Mt), C<GIGATONNE> (Gt), C<OUNCE> (oz),
C<POUND> (lb), C<TON> (ton)

=item Electric current

C<PICOAMPERE> (pA), C<NANOAMPERE> (nA), C<MICROAMPERE> (μA),
C<MILLIAMPERE> (mA), C<AMPERE> (A), C<KILOAMPERE> (kA)

=item Amount of substance

C<PICOMOLE> (pmol), C<NANOMOLE> (nmol), C<MICROMOLE> (μmol),
C<MILLIMOLE> (mmol), C<MOLE> (mol), C<KILOMOLE> (kmol)

=item Luminous intensity

C<MILLICANDELA> (mcd), C<CANDELA> (cd), C<KILOCANDELA> (kcd)

=item Illuminance

C<MILLILUX> (mlx), C<LUX> (lx), C<KILOLUX> (klx), C<FOOTCANDLE> (fc)

=item Pressure

C<PASCAL> (Pa), C<HECTOPASCAL> (hPa), C<KILOPASCAL> (kPa),
C<MEGAPASCAL> (MPa), C<MILLIBAR> (mbar), C<BAR> (bar), C<ATMOSPHERE> (atm),
C<PSI> (psi), C<INCHMERCURY> (inHg), C<MILLIMETREMERCURY> (mmHg),
C<INCHWATER> (inH₂O), C<CENTIMETREWATER> (cmH₂O)

=item Voltage

C<PICOVOLT> (pV), C<NANOVOLT> (nV), C<MICROVOLT> (μV), C<MILLIVOLT> (mV),
C<VOLT> (V), C<KILOVOLT> (kV)

=item Conductance

C<PICOSIEMENS> (pS), C<NANOSIEMENS> (nS), C<MICROSIEMENS> (μS),
C<MILLISIEMENS> (mS), C<SIEMENS> (S), C<KILOSIEMENS> (kS)

=item Conductivity

C<MICROSIEMENSPERCENTIMETRE> (μS/cm), C<MILLISIEMENSPERCENTIMETRE> (mS/cm),
C<DECISIEMENSPERMETRE> (dS/m), C<SIEMENSPERMETRE> (S/m)

=item Power

C<MILLIWATT> (mW), C<WATT> (W), C<KILOWATT> (kW), C<MEGAWATT> (MW),
C<HORSEPOWER> (hp), C<BTUPERHOUR> (BTU/h)

=item Energy

C<JOULE> (J), C<KILOJOULE> (kJ), C<MEGAJOULE> (MJ), C<WATTHOUR> (Wh),
C<KILOWATTHOUR> (kWh), C<CALORIE> (cal), C<KILOCALORIE> (kcal), C<BTU> (BTU)

=item Ratio

C<PERCENT> (%), C<PARTSPERTHOUSAND> (ppt), C<PARTSPERMILLION> (ppm)

=back

=head1 DEPENDENCIES

UnitConversion requires Perl version 5.8.3 or later.

=head1 FEEDBACK

=head2 Reporting Bugs

Report bugs to the GitHub issue tracker at:

L<https://github.com/sandain/growbot/issues>

=head1 AUTHOR

Jason M. Wood L<sandain@hotmail.com|mailto:sandain@hotmail.com>

=head1 COPYRIGHT AND LICENSE

  Copyright (c) 2026 Jason M. Wood

  All rights reserved.

  Redistribution and use in source and binary forms, with or without
  modification, are permitted provided that the following conditions are met:

  1. Redistributions of source code must retain the above copyright notice,
     this list of conditions and the following disclaimer.
  2. Redistributions in binary form must reproduce the above copyright
     notice, this list of conditions and the following disclaimer in the
     documentation and/or other materials provided with the distribution.

  THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
  AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
  IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
  ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE
  LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
  CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
  SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
  INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
  CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
  ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
  POSSIBILITY OF SUCH DAMAGE.

=cut

package UnitConversion;

use v5.8.3;
use strict;
use warnings;
use utf8;
use Exporter qw (import);
use POSIX qw (log10);

## Public constants.

# Time.
use constant QUETTASECOND => 'Qs';
use constant RONNASECOND  => 'Rs';
use constant YOTTASECOND  => 'Ys';
use constant ZETTASECOND  => 'Zs';
use constant EXASECOND    => 'Es';
use constant PETASECOND   => 'Ps';
use constant TERASECOND   => 'Ts';
use constant GIGASECOND   => 'Gs';
use constant MEGASECOND   => 'Ms';
use constant KILOSECOND   => 'ks';
use constant HECTOSECOND  => 'hs';
use constant DECASECOND   => 'das';
use constant SECOND       => 's';
use constant DECISECOND   => 'ds';
use constant CENTISECOND  => 'cs';
use constant MILLISECOND  => 'ms';
use constant MICROSECOND  => 'μs';
use constant NANOSECOND   => 'ns';
use constant PICOSECOND   => 'ps';
use constant FEMTOSECOND  => 'fs';
use constant ATTOSECOND   => 'as';
use constant ZEPTOSECOND  => 'zs';
use constant YOCTOSECOND  => 'ys';
use constant RONTOSECOND  => 'rs';
use constant QUECTOSECOND => 'qs';
use constant MINUTE       => 'min';
use constant HOUR         => 'h';
use constant DAY          => 'd';
use constant WEEK         => 'wk';
use constant YEAR         => 'yr';

# Temperature.
use constant CELSIUS    => '°C';
use constant KELVIN     => 'K';
use constant FAHRENHEIT => '°F';
use constant RANKINE    => '°R';

# Length.
use constant QUETTAMETRE => 'Qm';
use constant RONNAMETRE  => 'Rm';
use constant YOTTAMETRE  => 'Ym';
use constant ZETTAMETRE  => 'Zm';
use constant EXAMETRE    => 'Em';
use constant PETAMETRE   => 'Pm';
use constant TERAMETRE   => 'Tm';
use constant GIGAMETRE   => 'Gm';
use constant MEGAMETRE   => 'Mm';
use constant KILOMETRE   => 'km';
use constant HECTOMETRE  => 'hm';
use constant DECAMETRE   => 'dam';
use constant METRE       => 'm';
use constant DECIMETRE   => 'dm';
use constant CENTIMETRE  => 'cm';
use constant MILLIMETRE  => 'mm';
use constant MICROMETRE  => 'μm';
use constant NANOMETRE   => 'nm';
use constant PICOMETRE   => 'pm';
use constant FEMTOMETRE  => 'fm';
use constant ATTOMETRE   => 'am';
use constant ZEPTOMETRE  => 'zm';
use constant YOCTOMETRE  => 'ym';
use constant RONTOMETRE  => 'rm';
use constant QUECTOMETRE => 'qm';
use constant MILE        => 'mi';
use constant YARD        => 'yd';
use constant FOOT        => 'ft';
use constant INCH        => 'in';

# Area
use constant SQUAREKILOMETRE  => 'km²';
use constant HECTARE          => 'ha';
use constant SQUAREMETRE      => 'm²';
use constant SQUARECENTIMETRE => 'cm²';
use constant SQUAREMILLIMETRE => 'mm²';
use constant SQUAREMILE       => 'mi²';
use constant ACRE             => 'ac';
use constant SQUAREYARD       => 'yd²';
use constant SQUAREFOOT       => 'ft²';
use constant SQUAREINCH       => 'in²';

# Volume
use constant CUBICMETRE      => 'm³';
use constant CUBICCENTIMETRE => 'cm³';
use constant QUETTALITRE     => 'QL';
use constant RONNALITRE      => 'RL';
use constant YOTTALITRE      => 'YL';
use constant ZETTALITRE      => 'ZL';
use constant EXALITRE        => 'EL';
use constant PETALITRE       => 'PL';
use constant TERALITRE       => 'TL';
use constant GIGALITRE       => 'GL';
use constant MEGALITRE       => 'ML';
use constant KILOLITRE       => 'kL';
use constant HECTOLITRE      => 'hL';
use constant DECALITRE       => 'daL';
use constant LITRE           => 'L';
use constant DECILITRE       => 'dL';
use constant CENTILITRE      => 'cL';
use constant MILLILITRE      => 'mL';
use constant MICROLITRE      => 'μL';
use constant NANOLITRE       => 'nL';
use constant PICOLITRE       => 'pL';
use constant FEMTOLITRE      => 'fL';
use constant ATTOLITRE       => 'aL';
use constant ZEPTOLITRE      => 'zL';
use constant YOCTOLITRE      => 'yL';
use constant RONTOLITRE      => 'rL';
use constant QUECTOLITRE     => 'qL';
use constant CUBICYARD       => 'yd³';
use constant CUBICFOOT       => 'ft³';
use constant CUBICINCH       => 'in³';
use constant GALLON          => 'gal';
use constant QUART           => 'qt';
use constant PINT            => 'pt';
use constant CUP             => 'c';
use constant FLUIDOUNCE      => 'fl oz';
use constant TABLESPOON      => 'tbsp';
use constant TEASPOON        => 'tsp';

# Flow rate
use constant LITREPERSECOND      => 'L/s';
use constant LITREPERMINUTE      => 'L/min';
use constant LITREPERHOUR        => 'L/h';
use constant MILLILITREPERSECOND => 'mL/s';
use constant MILLILITREPERMINUTE => 'mL/min';
use constant MILLILITREPERHOUR   => 'mL/h';
use constant GALLONPERSECOND     => 'gal/s';
use constant GALLONPERMINUTE     => 'gal/min';
use constant GALLONPERHOUR       => 'gal/h';

# Mass (weight)
use constant GIGATONNE       => 'Gt';
use constant MEGATONNE       => 'Mt';
use constant KILOTONNE       => 'kt';
use constant TONNE           => 't';
use constant QUETTAGRAM      => 'Qg';
use constant RONNAGRAM       => 'Rg';
use constant YOTTAGRAM       => 'Yg';
use constant ZETTAGRAM       => 'Zg';
use constant EXAGRAM         => 'Eg';
use constant PETAGRAM        => 'Pg';
use constant TERAGRAM        => 'Tg';
use constant GIGAGRAM        => 'Gg';
use constant MEGAGRAM        => 'Mg';
use constant KILOGRAM        => 'kg';
use constant HECTOGRAM       => 'hg';
use constant DECAGRAM        => 'dag';
use constant GRAM            => 'g';
use constant DECIGRAM        => 'dg';
use constant CENTIGRAM       => 'cg';
use constant MILLIGRAM       => 'mg';
use constant MICROGRAM       => 'μg';
use constant NANOGRAM        => 'ng';
use constant PICOGRAM        => 'pg';
use constant FEMTOGRAM       => 'fg';
use constant ATTOGRAM        => 'ag';
use constant ZEPTOGRAM       => 'zg';
use constant YOCTOGRAM       => 'yg';
use constant RONTOGRAM       => 'rg';
use constant QUECTOGRAM      => 'qg';
use constant TON             => 'ton';
use constant POUND           => 'lb';
use constant OUNCE           => 'oz';

# Electric current
use constant QUETTAAMPERE => 'QA';
use constant RONNAAMPERE  => 'RA';
use constant YOTTAAMPERE  => 'YA';
use constant ZETTAAMPERE  => 'ZA';
use constant EXAAMPERE    => 'EA';
use constant PETAAMPERE   => 'PA';
use constant TERAAMPERE   => 'TA';
use constant GIGAAMPERE   => 'GA';
use constant MEGAAMPERE   => 'MA';
use constant KILOAMPERE   => 'kA';
use constant HECTOAMPERE  => 'hA';
use constant DECAAMPERE   => 'daA';
use constant AMPERE       => 'A';
use constant DECIAMPERE   => 'dA';
use constant CENTIAMPERE  => 'cA';
use constant MILLIAMPERE  => 'mA';
use constant MICROAMPERE  => 'μA';
use constant NANOAMPERE   => 'nA';
use constant PICOAMPERE   => 'pA';
use constant FEMTOAMPERE  => 'fA';
use constant ATTOAMPERE   => 'aA';
use constant ZEPTOAMPERE  => 'zA';
use constant YOCTOAMPERE  => 'yA';
use constant RONTOAMPERE  => 'rA';
use constant QUECTOAMPERE => 'qA';

# Amount of substance
use constant QUETTAMOLE => 'Qmol';
use constant RONNAMOLE  => 'Rmol';
use constant YOTTAMOLE  => 'Ymol';
use constant ZETTAMOLE  => 'Zmol';
use constant EXAMOLE    => 'Emol';
use constant PETAMOLE   => 'Pmol';
use constant TERAMOLE   => 'Tmol';
use constant GIGAMOLE   => 'Gmol';
use constant MEGAMOLE   => 'Mmol';
use constant KILOMOLE   => 'kmol';
use constant HECTOMOLE  => 'hmol';
use constant DECAMOLE   => 'damol';
use constant MOLE       => 'mol';
use constant DECIMOLE   => 'dmol';
use constant CENTIMOLE  => 'cmol';
use constant MILLIMOLE  => 'mmol';
use constant MICROMOLE  => 'μmol';
use constant NANOMOLE   => 'nmol';
use constant PICOMOLE   => 'pmol';
use constant FEMTOMOLE  => 'fmol';
use constant ATTOMOLE   => 'amol';
use constant ZEPTOMOLE  => 'zmol';
use constant YOCTOMOLE  => 'ymol';
use constant RONTOMOLE  => 'rmol';
use constant QUECTOMOLE => 'qmol';

# Luminous intensity
use constant QUETTACANDELA => 'Qcd';
use constant RONNACANDELA  => 'Rcd';
use constant YOTTACANDELA  => 'Ycd';
use constant ZETTACANDELA  => 'Zcd';
use constant EXACANDELA    => 'Ecd';
use constant PETACANDELA   => 'Pcd';
use constant TERACANDELA   => 'Tcd';
use constant GIGACANDELA   => 'Gcd';
use constant MEGACANDELA   => 'Mcd';
use constant KILOCANDELA   => 'kcd';
use constant HECTOCANDELA  => 'hcd';
use constant DECACANDELA   => 'dacd';
use constant CANDELA       => 'cd';
use constant DECICANDELA   => 'dcd';
use constant CENTICANDELA  => 'ccd';
use constant MILLICANDELA  => 'mcd';
use constant MICROCANDELA  => 'μcd';
use constant NANOCANDELA   => 'ncd';
use constant PICOCANDELA   => 'pcd';
use constant FEMTOCANDELA  => 'fcd';
use constant ATTOCANDELA   => 'acd';
use constant ZEPTOCANDELA  => 'zcd';
use constant YOCTOCANDELA  => 'ycd';
use constant RONTOCANDELA  => 'rcd';
use constant QUECTOCANDELA => 'qcd';

# Illuminance
use constant QUETTALUX  => 'Qlx';
use constant RONNALUX   => 'Rlx';
use constant YOTTALUX   => 'Ylx';
use constant ZETTALUX   => 'Zlx';
use constant EXALUX     => 'Elx';
use constant PETALUX    => 'Plx';
use constant TERALUX    => 'Tlx';
use constant GIGALUX    => 'Glx';
use constant MEGALUX    => 'Mlx';
use constant KILOLUX    => 'klx';
use constant HECTOLUX   => 'hlx';
use constant DECALUX    => 'dalx';
use constant LUX        => 'lx';
use constant DECILUX    => 'dlx';
use constant CENTILUX   => 'clx';
use constant MILLILUX   => 'mlx';
use constant MICROLUX   => 'μlx';
use constant NANOLUX    => 'nlx';
use constant PICOLUX    => 'plx';
use constant FEMTOLUX   => 'flx';
use constant ATTOLUX    => 'alx';
use constant ZEPTOLUX   => 'zlx';
use constant YOCTOLUX   => 'ylx';
use constant RONTOLUX   => 'rlx';
use constant QUECTOLUX  => 'qlx';
use constant FOOTCANDLE => 'fc';

# Pressure
use constant QUETTAPASCAL      => 'QPa';
use constant RONNAPASCAL       => 'RPa';
use constant YOTTAPASCAL       => 'YPa';
use constant ZETTAPASCAL       => 'ZPa';
use constant EXAPASCAL         => 'EPa';
use constant PETAPASCAL        => 'PPa';
use constant TERAPASCAL        => 'TPa';
use constant GIGAPASCAL        => 'GPa';
use constant MEGAPASCAL        => 'MPa';
use constant KILOPASCAL        => 'kPa';
use constant HECTOPASCAL       => 'hPa';
use constant DECAPASCAL        => 'daPa';
use constant PASCAL            => 'Pa';
use constant DECIPASCAL        => 'dPa';
use constant CENTIPASCAL       => 'cPa';
use constant MILLIPASCAL       => 'mPa';
use constant MICROPASCAL       => 'μPa';
use constant NANOPASCAL        => 'nPa';
use constant PICOPASCAL        => 'pPa';
use constant FEMTOPASCAL       => 'fPa';
use constant ATTOPASCAL        => 'aPa';
use constant ZEPTOPASCAL       => 'zPa';
use constant YOCTOPASCAL       => 'yPa';
use constant RONTOPASCAL       => 'rPa';
use constant QUECTOPASCAL      => 'qPa';
use constant BAR               => 'bar';
use constant MILLIBAR          => 'mbar';
use constant ATMOSPHERE        => 'atm';
use constant PSI               => 'psi';
use constant INCHMERCURY       => 'inHg';
use constant MILLIMETREMERCURY => 'mmHg';
use constant INCHWATER         => 'inH₂O';
use constant CENTIMETREWATER   => 'cmH₂O';

# Voltage
use constant QUETTAVOLT => 'QV';
use constant RONNAVOLT  => 'RV';
use constant YOTTAVOLT  => 'YV';
use constant ZETTAVOLT  => 'ZV';
use constant EXAVOLT    => 'EV';
use constant PETAVOLT   => 'PV';
use constant TERAVOLT   => 'TV';
use constant GIGAVOLT   => 'GV';
use constant MEGAVOLT   => 'MV';
use constant KILOVOLT   => 'kV';
use constant HECTOVOLT  => 'hV';
use constant DECAVOLT   => 'daV';
use constant VOLT       => 'V';
use constant DECIVOLT   => 'dV';
use constant CENTIVOLT  => 'cV';
use constant MILLIVOLT  => 'mV';
use constant MICROVOLT  => 'μV';
use constant NANOVOLT   => 'nV';
use constant PICOVOLT   => 'pV';
use constant FEMTOVOLT  => 'fV';
use constant ATTOVOLT   => 'aV';
use constant ZEPTOVOLT  => 'zV';
use constant YOCTOVOLT  => 'yV';
use constant RONTOVOLT  => 'rV';
use constant QUECTOVOLT => 'qV';

# Conductance
use constant QUETTASIEMENS => 'QS';
use constant RONNASIEMENS  => 'RS';
use constant YOTTASIEMENS  => 'YS';
use constant ZETTASIEMENS  => 'ZS';
use constant EXASIEMENS    => 'ES';
use constant PETASIEMENS   => 'PS';
use constant TERASIEMENS   => 'TS';
use constant GIGASIEMENS   => 'GS';
use constant MEGASIEMENS   => 'MS';
use constant KILOSIEMENS   => 'kS';
use constant HECTOSIEMENS  => 'hS';
use constant DECASIEMENS   => 'daS';
use constant SIEMENS       => 'S';
use constant DECISIEMENS   => 'dS';
use constant CENTISIEMENS  => 'cS';
use constant MILLISIEMENS  => 'mS';
use constant MICROSIEMENS  => 'μS';
use constant NANOSIEMENS   => 'nS';
use constant PICOSIEMENS   => 'pS';
use constant FEMTOSIEMENS  => 'fS';
use constant ATTOSIEMENS   => 'aS';
use constant ZEPTOSIEMENS  => 'zS';
use constant YOCTOSIEMENS  => 'yS';
use constant RONTOSIEMENS  => 'rS';
use constant QUECTOSIEMENS => 'qS';

# Conductivity
use constant SIEMENSPERMETRE           => 'S/m';
use constant DECISIEMENSPERMETRE       => 'dS/m';
use constant MILLISIEMENSPERCENTIMETRE => 'mS/cm';
use constant MICROSIEMENSPERCENTIMETRE => 'μS/cm';

# Power
use constant QUETTAWATT => 'QW';
use constant RONNAWATT  => 'RW';
use constant YOTTAWATT  => 'YW';
use constant ZETTAWATT  => 'ZW';
use constant EXAWATT    => 'EW';
use constant PETAWATT   => 'PW';
use constant TERAWATT   => 'TW';
use constant GIGAWATT   => 'GW';
use constant MEGAWATT   => 'MW';
use constant KILOWATT   => 'kW';
use constant HECTOWATT  => 'hW';
use constant DECAWATT   => 'daW';
use constant WATT       => 'W';
use constant DECIWATT   => 'dW';
use constant CENTIWATT  => 'cW';
use constant MILLIWATT  => 'mW';
use constant MICROWATT  => 'μW';
use constant NANOWATT   => 'nW';
use constant PICOWATT   => 'pW';
use constant FEMTOWATT  => 'fW';
use constant ATTOWATT   => 'aW';
use constant ZEPTOWATT  => 'zW';
use constant YOCTOWATT  => 'yW';
use constant RONTOWATT  => 'rW';
use constant QUECTOWATT => 'qW';
use constant HORSEPOWER => 'hp';
use constant BTUPERHOUR => 'BTU/h';

# Energy
use constant QUETTAJOULE  => 'QJ';
use constant RONNAJOULE   => 'RJ';
use constant YOTTAJOULE   => 'YJ';
use constant ZETTAJOULE   => 'ZJ';
use constant EXAJOULE     => 'EJ';
use constant PETAJOULE    => 'PJ';
use constant TERAJOULE    => 'TJ';
use constant GIGAJOULE    => 'GJ';
use constant MEGAJOULE    => 'MJ';
use constant KILOJOULE    => 'kJ';
use constant HECTOJOULE   => 'hJ';
use constant DECAJOULE    => 'daJ';
use constant JOULE        => 'J';
use constant DECIJOULE    => 'dJ';
use constant CENTIJOULE   => 'cJ';
use constant MILLIJOULE   => 'mJ';
use constant MICROJOULE   => 'μJ';
use constant NANOJOULE    => 'nJ';
use constant PICOJOULE    => 'pJ';
use constant FEMTOJOULE   => 'fJ';
use constant ATTOJOULE    => 'aJ';
use constant ZEPTOJOULE   => 'zJ';
use constant YOCTOJOULE   => 'yJ';
use constant RONTOJOULE   => 'rJ';
use constant QUECTOJOULE  => 'qJ';
use constant KILOWATTHOUR => 'kWh';
use constant WATTHOUR     => 'Wh';
use constant KILOCALORIE  => 'kcal';
use constant CALORIE      => 'cal';
use constant BTU          => 'BTU';

# Ratio
use constant PERCENT          => '%';
use constant PARTSPERTHOUSAND => 'ppt';
use constant PARTSPERMILLION  => 'ppm';

our @EXPORT_OK = qw (
  convert
  convertSI
  conversionFactors
  PICOSECOND NANOSECOND MICROSECOND MILLISECOND SECOND MINUTE HOUR DAY WEEK YEAR
  CELSIUS KELVIN FAHRENHEIT RANKINE
  PICOMETRE NANOMETRE MICROMETRE MILLIMETRE CENTIMETRE METRE KILOMETRE
  INCH FOOT YARD MILE
  SQUAREMILLIMETRE SQUARECENTIMETRE SQUAREMETRE HECTARE SQUAREKILOMETRE
  SQUAREINCH SQUAREFOOT SQUAREYARD ACRE SQUAREMILE
  CUBICCENTIMETRE CUBICMETRE
  PICOLITRE NANOLITRE MICROLITRE MILLILITRE CENTILITRE LITRE KILOLITRE
  CUBICINCH CUBICFOOT CUBICYARD
  TEASPOON TABLESPOON FLUIDOUNCE CUP PINT QUART GALLON
  LITREPERSECOND LITREPERMINUTE LITREPERHOUR
  MILLILITREPERSECOND MILLILITREPERMINUTE MILLILITREPERHOUR
  GALLONPERSECOND GALLONPERMINUTE GALLONPERHOUR
  PICOGRAM NANOGRAM MICROGRAM MILLIGRAM CENTIGRAM GRAM KILOGRAM
  TONNE KILOTONNE MEGATONNE GIGATONNE
  OUNCE POUND TON
  PICOAMPERE NANOAMPERE MICROAMPERE MILLIAMPERE AMPERE KILOAMPERE
  PICOMOLE NANOMOLE MICROMOLE MILLIMOLE MOLE KILOMOLE
  MILLICANDELA CANDELA KILOCANDELA
  MILLILUX LUX KILOLUX FOOTCANDLE
  PASCAL HECTOPASCAL KILOPASCAL MEGAPASCAL MILLIBAR BAR
  ATMOSPHERE PSI INCHMERCURY MILLIMETREMERCURY INCHWATER CENTIMETREWATER
  PICOVOLT NANOVOLT MICROVOLT MILLIVOLT VOLT KILOVOLT
  PICOSIEMENS NANOSIEMENS MICROSIEMENS MILLISIEMENS SIEMENS KILOSIEMENS
  MICROSIEMENSPERCENTIMETRE MILLISIEMENSPERCENTIMETRE DECISIEMENSPERMETRE
  SIEMENSPERMETRE
  MILLIWATT WATT KILOWATT MEGAWATT HORSEPOWER BTUPERHOUR
  JOULE KILOJOULE MEGAJOULE WATTHOUR KILOWATTHOUR CALORIE KILOCALORIE BTU
  PERCENT PARTSPERTHOUSAND PARTSPERMILLION
);

my %SIPREFIX = (
  'Q'  => 1e30,  # quetta
  'R'  => 1e27,  # ronna
  'Y'  => 1e24,  # yotta
  'Z'  => 1e21,  # zetta
  'E'  => 1e18,  # exa
  'P'  => 1e15,  # peta
  'T'  => 1e12,  # tera
  'G'  => 1e9,   # giga
  'M'  => 1e6,   # mega
  'k'  => 1e3,   # kilo
  'h'  => 1e2,   # hecto
  'da' => 1e1,   # deca
  ''   => 1e0,
  'd'  => 1e-1,  # deci
  'c'  => 1e-2,  # centi
  'm'  => 1e-3,  # milli
  'μ'  => 1e-6,  # micro
  'n'  => 1e-9,  # nano
  'p'  => 1e-12, # pico
  'f'  => 1e-15, # femto
  'a'  => 1e-18, # atto
  'z'  => 1e-21, # zepto
  'y'  => 1e-24, # yocto
  'r'  => 1e-27, # ronto
  'q'  => 1e-30  # quecto
);

my @SIUNITS = (
  SECOND, METRE, GRAM, AMPERE, KELVIN, MOLE, CANDELA
);

my @SIDERIVED = (
  PASCAL, VOLT, SIEMENS, WATT, JOULE, LUX
);

my @SICOMPATIBLE = (
  LITRE, TONNE, BAR, WATTHOUR, CALORIE
);

# An SI unit: a prefix, a unit and a power (for example, c, m and ³ in cm³).
my $SIUNIT = do {
  my $prefix = join '|', sort { length $b <=> length $a } keys %SIPREFIX;
  my $unit = join '|', @SIUNITS, @SIDERIVED, @SICOMPATIBLE;
  qr/^($prefix)($unit)((?:⁻?[⁰¹²³⁴⁵⁶⁷⁸⁹]+)?)$/;
};

# Private methods. Defined below.
my $_normalizeUnit;
my $_splitSI;
my $_isUnit;
my $_convertSI;
my $_tableUnit;
my $_minute2second;
my $_second2minute;
my $_hour2second;
my $_second2hour;
my $_day2second;
my $_second2day;
my $_week2second;
my $_second2week;
my $_year2second;
my $_second2year;
my $_rankine2kelvin;
my $_kelvin2rankine;
my $_celsius2kelvin;
my $_kelvin2celsius;
my $_fahrenheit2rankine;
my $_rankine2fahrenheit;
my $_celsius2fahrenheit;
my $_fahrenheit2celsius;
my $_inch2metre;
my $_metre2inch;
my $_inch2foot;
my $_foot2inch;
my $_inch2yard;
my $_yard2inch;
my $_inch2mile;
my $_mile2inch;
my $_squaremetre2squareinch;
my $_squareinch2squaremetre;
my $_hectare2squaremetre;
my $_squaremetre2hectare;
my $_squaremile2squareinch;
my $_squareinch2squaremile;
my $_acre2squareinch;
my $_squareinch2acre;
my $_squareyard2squareinch;
my $_squareinch2squareyard;
my $_squarefoot2squareinch;
my $_squareinch2squarefoot;
my $_cubicmetre2cubicinch;
my $_cubicinch2cubicmetre;
my $_cubicyard2cubicinch;
my $_cubicinch2cubicyard;
my $_cubicfoot2cubicinch;
my $_cubicinch2cubicfoot;
my $_gallon2cubicinch;
my $_cubicinch2gallon;
my $_quart2cubicinch;
my $_cubicinch2quart;
my $_pint2cubicinch;
my $_cubicinch2pint;
my $_cup2cubicinch;
my $_cubicinch2cup;
my $_fluidounce2cubicinch;
my $_cubicinch2fluidounce;
my $_tablespoon2cubicinch;
my $_cubicinch2tablespoon;
my $_teaspoon2cubicinch;
my $_cubicinch2teaspoon;
my $_ounce2gram;
my $_gram2ounce;
my $_pound2ounce;
my $_ounce2pound;
my $_ton2ounce;
my $_ounce2ton;
my $_footcandle2lux;
my $_lux2footcandle;
my $_bar2pascal;
my $_pascal2bar;
my $_atmosphere2pascal;
my $_pascal2atmosphere;
my $_psi2pascal;
my $_pascal2psi;
my $_inchmercury2pascal;
my $_pascal2inchmercury;
my $_millimetremercury2pascal;
my $_pascal2millimetremercury;
my $_inchwater2pascal;
my $_pascal2inchwater;
my $_centimetrewater2pascal;
my $_pascal2centimetrewater;
my $_horsepower2watt;
my $_watt2horsepower;
my $_btuperhour2watt;
my $_watt2btuperhour;
my $_watthour2joule;
my $_joule2watthour;
my $_calorie2joule;
my $_joule2calorie;
my $_btu2joule;
my $_joule2btu;
my $_percent2partspermillion;
my $_partspermillion2percent;
my $_partsperthousand2partspermillion;
my $_partspermillion2partsperthousand;

my %CONVERSION = (
  # Time
  &PICOSECOND => {
    &MINUTE      => sub { $_second2minute->(convertSI (@_, PICOSECOND, SECOND)) },
    &HOUR        => sub { $_second2hour->(convertSI (@_, PICOSECOND, SECOND)) },
    &DAY         => sub { $_second2day->(convertSI (@_, PICOSECOND, SECOND)) },
    &WEEK        => sub { $_second2week->(convertSI (@_, PICOSECOND, SECOND)) },
    &YEAR        => sub { $_second2year->(convertSI (@_, PICOSECOND, SECOND)) }
  },
  &NANOSECOND => {
    &MINUTE      => sub { $_second2minute->(convertSI (@_, NANOSECOND, SECOND)) },
    &HOUR        => sub { $_second2hour->(convertSI (@_, NANOSECOND, SECOND)) },
    &DAY         => sub { $_second2day->(convertSI (@_, NANOSECOND, SECOND)) },
    &WEEK        => sub { $_second2week->(convertSI (@_, NANOSECOND, SECOND)) },
    &YEAR        => sub { $_second2year->(convertSI (@_, NANOSECOND, SECOND)) }
  },
  &MICROSECOND => {
    &MINUTE      => sub { $_second2minute->(convertSI (@_, MICROSECOND, SECOND)) },
    &HOUR        => sub { $_second2hour->(convertSI (@_, MICROSECOND, SECOND)) },
    &DAY         => sub { $_second2day->(convertSI (@_, MICROSECOND, SECOND)) },
    &WEEK        => sub { $_second2week->(convertSI (@_, MICROSECOND, SECOND)) },
    &YEAR        => sub { $_second2year->(convertSI (@_, MICROSECOND, SECOND)) }
  },
  &MILLISECOND => {
    &MINUTE      => sub { $_second2minute->(convertSI (@_, MILLISECOND, SECOND)) },
    &HOUR        => sub { $_second2hour->(convertSI (@_, MILLISECOND, SECOND)) },
    &DAY         => sub { $_second2day->(convertSI (@_, MILLISECOND, SECOND)) },
    &WEEK        => sub { $_second2week->(convertSI (@_, MILLISECOND, SECOND)) },
    &YEAR        => sub { $_second2year->(convertSI (@_, MILLISECOND, SECOND)) }
  },
  &SECOND => {
    &MINUTE      => sub { $_second2minute->(@_) },
    &HOUR        => sub { $_second2hour->(@_) },
    &DAY         => sub { $_second2day->(@_) },
    &WEEK        => sub { $_second2week->(@_) },
    &YEAR        => sub { $_second2year->(@_) }
  },
  &MINUTE => {
    &PICOSECOND  => sub { convertSI ($_minute2second->(@_), SECOND, PICOSECOND) },
    &NANOSECOND  => sub { convertSI ($_minute2second->(@_), SECOND, NANOSECOND) },
    &MICROSECOND => sub { convertSI ($_minute2second->(@_), SECOND, MICROSECOND) },
    &MILLISECOND => sub { convertSI ($_minute2second->(@_), SECOND, MILLISECOND) },
    &SECOND      => sub { $_minute2second->(@_) },
    &HOUR        => sub { $_second2hour->($_minute2second->(@_)) },
    &DAY         => sub { $_second2day->($_minute2second->(@_)) },
    &WEEK        => sub { $_second2week->($_minute2second->(@_)) },
    &YEAR        => sub { $_second2year->($_minute2second->(@_)) }
  },
  &HOUR => {
    &PICOSECOND  => sub { convertSI ($_hour2second->(@_), SECOND, PICOSECOND) },
    &NANOSECOND  => sub { convertSI ($_hour2second->(@_), SECOND, NANOSECOND) },
    &MICROSECOND => sub { convertSI ($_hour2second->(@_), SECOND, MICROSECOND) },
    &MILLISECOND => sub { convertSI ($_hour2second->(@_), SECOND, MILLISECOND) },
    &SECOND      => sub { $_hour2second->(@_) },
    &MINUTE      => sub { $_second2minute->($_hour2second->(@_)) },
    &DAY         => sub { $_second2day->($_hour2second->(@_)) },
    &WEEK        => sub { $_second2week->($_hour2second->(@_)) },
    &YEAR        => sub { $_second2year->($_hour2second->(@_)) }
  },
  &DAY => {
    &PICOSECOND  => sub { convertSI ($_day2second->(@_), SECOND, PICOSECOND) },
    &NANOSECOND  => sub { convertSI ($_day2second->(@_), SECOND, NANOSECOND) },
    &MICROSECOND => sub { convertSI ($_day2second->(@_), SECOND, MICROSECOND) },
    &MILLISECOND => sub { convertSI ($_day2second->(@_), SECOND, MILLISECOND) },
    &SECOND      => sub { $_day2second->(@_) },
    &MINUTE      => sub { $_second2minute->($_day2second->(@_)) },
    &HOUR        => sub { $_second2hour->($_day2second->(@_)) },
    &WEEK        => sub { $_second2week->($_day2second->(@_)) },
    &YEAR        => sub { $_second2year->($_day2second->(@_)) }
  },
  &WEEK => {
    &PICOSECOND  => sub { convertSI ($_week2second->(@_), SECOND, PICOSECOND) },
    &NANOSECOND  => sub { convertSI ($_week2second->(@_), SECOND, NANOSECOND) },
    &MICROSECOND => sub { convertSI ($_week2second->(@_), SECOND, MICROSECOND) },
    &MILLISECOND => sub { convertSI ($_week2second->(@_), SECOND, MILLISECOND) },
    &SECOND      => sub { $_week2second->(@_) },
    &MINUTE      => sub { $_second2minute->($_week2second->(@_)) },
    &HOUR        => sub { $_second2hour->($_week2second->(@_)) },
    &DAY         => sub { $_second2day->($_week2second->(@_)) },
    &YEAR        => sub { $_second2year->($_week2second->(@_)) }
  },
  &YEAR => {
    &PICOSECOND  => sub { convertSI ($_year2second->(@_), SECOND, PICOSECOND) },
    &NANOSECOND  => sub { convertSI ($_year2second->(@_), SECOND, NANOSECOND) },
    &MICROSECOND => sub { convertSI ($_year2second->(@_), SECOND, MICROSECOND) },
    &MILLISECOND => sub { convertSI ($_year2second->(@_), SECOND, MILLISECOND) },
    &SECOND      => sub { $_year2second->(@_) },
    &MINUTE      => sub { $_second2minute->($_year2second->(@_)) },
    &HOUR        => sub { $_second2hour->($_year2second->(@_)) },
    &DAY         => sub { $_second2day->($_year2second->(@_)) },
    &WEEK        => sub { $_second2week->($_year2second->(@_)) }
  },
  # Temperature
  &CELSIUS => {
    &FAHRENHEIT => sub { $_celsius2fahrenheit->(@_) },
    &KELVIN     => sub { $_celsius2kelvin->(@_) },
    &RANKINE    => sub { $_kelvin2rankine->($_celsius2kelvin->(@_)) }
  },
  &FAHRENHEIT => {
    &CELSIUS    => sub { $_fahrenheit2celsius->(@_) },
    &KELVIN     => sub { $_rankine2kelvin->($_fahrenheit2rankine->(@_)) },
    &RANKINE    => sub { $_fahrenheit2rankine->(@_) }
  },
  &KELVIN => {
    &CELSIUS    => sub { $_kelvin2celsius->(@_) },
    &FAHRENHEIT => sub { $_rankine2fahrenheit->($_kelvin2rankine->(@_)) },
    &RANKINE    => sub { $_kelvin2rankine->(@_) }
  },
  &RANKINE => {
    &CELSIUS    => sub { $_kelvin2celsius->($_rankine2kelvin->(@_)) },
    &FAHRENHEIT => sub { $_rankine2fahrenheit->(@_) },
    &KELVIN     => sub { $_rankine2kelvin->(@_) }
  },
  # Distance
  &PICOMETRE => {
    &INCH       => sub { $_metre2inch->(convertSI (@_, PICOMETRE, METRE)) },
    &FOOT       => sub { $_inch2foot->($_metre2inch->(convertSI (@_, PICOMETRE, METRE))) },
    &YARD       => sub { $_inch2yard->($_metre2inch->(convertSI (@_, PICOMETRE, METRE))) },
    &MILE       => sub { $_inch2mile->($_metre2inch->(convertSI (@_, PICOMETRE, METRE))) }
  },
  &NANOMETRE => {
    &INCH       => sub { $_metre2inch->(convertSI (@_, NANOMETRE, METRE)) },
    &FOOT       => sub { $_inch2foot->($_metre2inch->(convertSI (@_, NANOMETRE, METRE))) },
    &YARD       => sub { $_inch2yard->($_metre2inch->(convertSI (@_, NANOMETRE, METRE))) },
    &MILE       => sub { $_inch2mile->($_metre2inch->(convertSI (@_, NANOMETRE, METRE))) },
  },
  &MICROMETRE => {
    &INCH       => sub { $_metre2inch->(convertSI (@_, MICROMETRE, METRE)) },
    &FOOT       => sub { $_inch2foot->($_metre2inch->(convertSI (@_, MICROMETRE, METRE))) },
    &YARD       => sub { $_inch2yard->($_metre2inch->(convertSI (@_, MICROMETRE, METRE))) },
    &MILE       => sub { $_inch2mile->($_metre2inch->(convertSI (@_, MICROMETRE, METRE))) },
  },
  &MILLIMETRE => {
    &INCH       => sub { $_metre2inch->(convertSI (@_, MILLIMETRE, METRE)) },
    &FOOT       => sub { $_inch2foot->($_metre2inch->(convertSI (@_, MILLIMETRE, METRE))) },
    &YARD       => sub { $_inch2yard->($_metre2inch->(convertSI (@_, MILLIMETRE, METRE))) },
    &MILE       => sub { $_inch2mile->($_metre2inch->(convertSI (@_, MILLIMETRE, METRE))) },
  },
  &CENTIMETRE => {
    &INCH       => sub { $_metre2inch->(convertSI (@_, CENTIMETRE, METRE)) },
    &FOOT       => sub { $_inch2foot->($_metre2inch->(convertSI (@_, CENTIMETRE, METRE))) },
    &YARD       => sub { $_inch2yard->($_metre2inch->(convertSI (@_, CENTIMETRE, METRE))) },
    &MILE       => sub { $_inch2mile->($_metre2inch->(convertSI (@_, CENTIMETRE, METRE))) }
  },
  &METRE => {
    &INCH       => sub { $_metre2inch->(@_) },
    &FOOT       => sub { $_inch2foot->($_metre2inch->(@_)) },
    &YARD       => sub { $_inch2yard->($_metre2inch->(@_)) },
    &MILE       => sub { $_inch2mile->($_metre2inch->(@_)) }
  },
  &KILOMETRE => {
    &INCH       => sub { $_metre2inch->(convertSI (@_, KILOMETRE, METRE)) },
    &FOOT       => sub { $_inch2foot->($_metre2inch->(convertSI (@_, KILOMETRE, METRE))) },
    &YARD       => sub { $_inch2yard->($_metre2inch->(convertSI (@_, KILOMETRE, METRE))) },
    &MILE       => sub { $_inch2mile->($_metre2inch->(convertSI (@_, KILOMETRE, METRE))) }
  },
  &INCH => {
    &PICOMETRE  => sub { convertSI ($_inch2metre->(@_), METRE, PICOMETRE) },
    &NANOMETRE  => sub { convertSI ($_inch2metre->(@_), METRE, NANOMETRE) },
    &MICROMETRE => sub { convertSI ($_inch2metre->(@_), METRE, MICROMETRE) },
    &MILLIMETRE => sub { convertSI ($_inch2metre->(@_), METRE, MILLIMETRE) },
    &CENTIMETRE => sub { convertSI ($_inch2metre->(@_), METRE, CENTIMETRE) },
    &METRE      => sub { $_inch2metre->(@_) },
    &KILOMETRE  => sub { convertSI ($_inch2metre->(@_), METRE, KILOMETRE) },
    &FOOT       => sub { $_inch2foot->(@_) },
    &YARD       => sub { $_inch2yard->(@_) },
    &MILE       => sub { $_inch2mile->(@_) }
  },
  &FOOT => {
    &PICOMETRE  => sub { convertSI ($_inch2metre->($_foot2inch->(@_)), METRE, PICOMETRE) },
    &NANOMETRE  => sub { convertSI ($_inch2metre->($_foot2inch->(@_)), METRE, NANOMETRE) },
    &MICROMETRE => sub { convertSI ($_inch2metre->($_foot2inch->(@_)), METRE, MICROMETRE) },
    &MILLIMETRE => sub { convertSI ($_inch2metre->($_foot2inch->(@_)), METRE, MILLIMETRE) },
    &CENTIMETRE => sub { convertSI ($_inch2metre->($_foot2inch->(@_)), METRE, CENTIMETRE) },
    &METRE      => sub { $_inch2metre->($_foot2inch->(@_)) },
    &KILOMETRE  => sub { convertSI ($_inch2metre->($_foot2inch->(@_)), METRE, KILOMETRE) },
    &INCH       => sub { $_foot2inch->(@_) },
    &YARD       => sub { $_inch2yard->($_foot2inch->(@_)) },
    &MILE       => sub { $_inch2mile->($_foot2inch->(@_)) }
  },
  &YARD => {
    &PICOMETRE  => sub { convertSI ($_inch2metre->($_yard2inch->(@_)), METRE, PICOMETRE) },
    &NANOMETRE  => sub { convertSI ($_inch2metre->($_yard2inch->(@_)), METRE, NANOMETRE) },
    &MICROMETRE => sub { convertSI ($_inch2metre->($_yard2inch->(@_)), METRE, MICROMETRE) },
    &MILLIMETRE => sub { convertSI ($_inch2metre->($_yard2inch->(@_)), METRE, MILLIMETRE) },
    &CENTIMETRE => sub { convertSI ($_inch2metre->($_yard2inch->(@_)), METRE, CENTIMETRE) },
    &METRE      => sub { $_inch2metre->($_yard2inch->(@_)) },
    &KILOMETRE  => sub { convertSI ($_inch2metre->($_yard2inch->(@_)), METRE, KILOMETRE) },
    &INCH       => sub { $_yard2inch->(@_) },
    &FOOT       => sub { $_inch2foot->($_yard2inch->(@_)) },
    &MILE       => sub { $_inch2mile->($_yard2inch->(@_)) }
  },
  &MILE => {
    &PICOMETRE  => sub { convertSI ($_inch2metre->($_mile2inch->(@_)), METRE, PICOMETRE) },
    &NANOMETRE  => sub { convertSI ($_inch2metre->($_mile2inch->(@_)), METRE, NANOMETRE) },
    &MICROMETRE => sub { convertSI ($_inch2metre->($_mile2inch->(@_)), METRE, MICROMETRE) },
    &MILLIMETRE => sub { convertSI ($_inch2metre->($_mile2inch->(@_)), METRE, MILLIMETRE) },
    &CENTIMETRE => sub { convertSI ($_inch2metre->($_mile2inch->(@_)), METRE, CENTIMETRE) },
    &METRE      => sub { $_inch2metre->($_mile2inch->(@_)) },
    &KILOMETRE  => sub { convertSI ($_inch2metre->($_mile2inch->(@_)), METRE, KILOMETRE) },
    &INCH       => sub { $_mile2inch->(@_) },
    &FOOT       => sub { $_inch2foot->($_mile2inch->(@_)) },
    &YARD       => sub { $_inch2yard->($_mile2inch->(@_)) }
  },
  # Area
  &SQUAREKILOMETRE => {
    &HECTARE          => sub { $_squaremetre2hectare->(convertSI (@_, SQUAREKILOMETRE, SQUAREMETRE)) },
    &SQUAREMILE       => sub { $_squareinch2squaremile->($_squaremetre2squareinch->(convertSI (@_, SQUAREKILOMETRE, SQUAREMETRE))) },
    &ACRE             => sub { $_squareinch2acre->($_squaremetre2squareinch->(convertSI (@_, SQUAREKILOMETRE, SQUAREMETRE))) },
    &SQUAREYARD       => sub { $_squareinch2squareyard->($_squaremetre2squareinch->(convertSI (@_, SQUAREKILOMETRE, SQUAREMETRE))) },
    &SQUAREFOOT       => sub { $_squareinch2squarefoot->($_squaremetre2squareinch->(convertSI (@_, SQUAREKILOMETRE, SQUAREMETRE))) },
    &SQUAREINCH       => sub { $_squaremetre2squareinch->(convertSI (@_, SQUAREKILOMETRE, SQUAREMETRE)) }
  },
  &HECTARE => {
    &SQUAREKILOMETRE  => sub { convertSI ($_hectare2squaremetre->(@_), SQUAREMETRE, SQUAREKILOMETRE) },
    &SQUAREMETRE      => sub { $_hectare2squaremetre->(@_) },
    &SQUARECENTIMETRE => sub { convertSI ($_hectare2squaremetre->(@_), SQUAREMETRE, SQUARECENTIMETRE) },
    &SQUAREMILLIMETRE => sub { convertSI ($_hectare2squaremetre->(@_), SQUAREMETRE, SQUAREMILLIMETRE) },
    &SQUAREMILE       => sub { $_squareinch2squaremile->($_squaremetre2squareinch->($_hectare2squaremetre->(@_))) },
    &ACRE             => sub { $_squareinch2acre->($_squaremetre2squareinch->($_hectare2squaremetre->(@_))) },
    &SQUAREYARD       => sub { $_squareinch2squareyard->($_squaremetre2squareinch->($_hectare2squaremetre->(@_))) },
    &SQUAREFOOT       => sub { $_squareinch2squarefoot->($_squaremetre2squareinch->($_hectare2squaremetre->(@_))) },
    &SQUAREINCH       => sub { $_squaremetre2squareinch->($_hectare2squaremetre->(@_)) }
  },
  &SQUAREMETRE => {
    &HECTARE          => sub { $_squaremetre2hectare->(@_) },
    &SQUAREMILE       => sub { $_squareinch2squaremile->($_squaremetre2squareinch->(@_)) },
    &ACRE             => sub { $_squareinch2acre->($_squaremetre2squareinch->(@_)) },
    &SQUAREYARD       => sub { $_squareinch2squareyard->($_squaremetre2squareinch->(@_)) },
    &SQUAREFOOT       => sub { $_squareinch2squarefoot->($_squaremetre2squareinch->(@_)) },
    &SQUAREINCH       => sub { $_squaremetre2squareinch->(@_) }
  },
  &SQUARECENTIMETRE => {
    &HECTARE          => sub { $_squaremetre2hectare->(convertSI (@_, SQUARECENTIMETRE, SQUAREMETRE)) },
    &SQUAREMILE       => sub { $_squareinch2squaremile->($_squaremetre2squareinch->(convertSI (@_, SQUARECENTIMETRE, SQUAREMETRE))) },
    &ACRE             => sub { $_squareinch2acre->($_squaremetre2squareinch->(convertSI (@_, SQUARECENTIMETRE, SQUAREMETRE))) },
    &SQUAREYARD       => sub { $_squareinch2squareyard->($_squaremetre2squareinch->(convertSI (@_, SQUARECENTIMETRE, SQUAREMETRE))) },
    &SQUAREFOOT       => sub { $_squareinch2squarefoot->($_squaremetre2squareinch->(convertSI (@_, SQUARECENTIMETRE, SQUAREMETRE))) },
    &SQUAREINCH       => sub { $_squaremetre2squareinch->(convertSI (@_, SQUARECENTIMETRE, SQUAREMETRE)) }
  },
  &SQUAREMILLIMETRE => {
    &HECTARE          => sub { $_squaremetre2hectare->(convertSI (@_, SQUAREMILLIMETRE, SQUAREMETRE)) },
    &SQUAREMILE       => sub { $_squareinch2squaremile->($_squaremetre2squareinch->(convertSI (@_, SQUAREMILLIMETRE, SQUAREMETRE))) },
    &ACRE             => sub { $_squareinch2acre->($_squaremetre2squareinch->(convertSI (@_, SQUAREMILLIMETRE, SQUAREMETRE))) },
    &SQUAREYARD       => sub { $_squareinch2squareyard->($_squaremetre2squareinch->(convertSI (@_, SQUAREMILLIMETRE, SQUAREMETRE))) },
    &SQUAREFOOT       => sub { $_squareinch2squarefoot->($_squaremetre2squareinch->(convertSI (@_, SQUAREMILLIMETRE, SQUAREMETRE))) },
    &SQUAREINCH       => sub { $_squaremetre2squareinch->(convertSI (@_, SQUAREMILLIMETRE, SQUAREMETRE)) }
  },
  &SQUAREMILE => {
    &SQUAREKILOMETRE  => sub { convertSI ($_squareinch2squaremetre->($_squaremile2squareinch->(@_)), SQUAREMETRE, SQUAREKILOMETRE) },
    &HECTARE          => sub { $_squaremetre2hectare->($_squareinch2squaremetre->($_squaremile2squareinch->(@_))) },
    &SQUAREMETRE      => sub { $_squareinch2squaremetre->($_squaremile2squareinch->(@_)) },
    &SQUARECENTIMETRE => sub { convertSI ($_squareinch2squaremetre->($_squaremile2squareinch->(@_)), SQUAREMETRE, SQUARECENTIMETRE) },
    &SQUAREMILLIMETRE => sub { convertSI ($_squareinch2squaremetre->($_squaremile2squareinch->(@_)), SQUAREMETRE, SQUAREMILLIMETRE) },
    &ACRE             => sub { $_squareinch2acre->($_squaremile2squareinch->(@_)) },
    &SQUAREYARD       => sub { $_squareinch2squareyard->($_squaremile2squareinch->(@_)) },
    &SQUAREFOOT       => sub { $_squareinch2squarefoot->($_squaremile2squareinch->(@_)) },
    &SQUAREINCH       => sub { $_squaremile2squareinch->(@_) }
  },
  &ACRE => {
    &SQUAREKILOMETRE  => sub { convertSI ($_squareinch2squaremetre->($_acre2squareinch->(@_)), SQUAREMETRE, SQUAREKILOMETRE) },
    &HECTARE          => sub { $_squaremetre2hectare->($_squareinch2squaremetre->($_acre2squareinch->(@_))) },
    &SQUAREMETRE      => sub { $_squareinch2squaremetre->($_acre2squareinch->(@_)) },
    &SQUARECENTIMETRE => sub { convertSI ($_squareinch2squaremetre->($_acre2squareinch->(@_)), SQUAREMETRE, SQUARECENTIMETRE) },
    &SQUAREMILLIMETRE => sub { convertSI ($_squareinch2squaremetre->($_acre2squareinch->(@_)), SQUAREMETRE, SQUAREMILLIMETRE) },
    &SQUAREMILE       => sub { $_squareinch2squaremile->($_acre2squareinch->(@_)) },
    &SQUAREYARD       => sub { $_squareinch2squareyard->($_acre2squareinch->(@_)) },
    &SQUAREFOOT       => sub { $_squareinch2squarefoot->($_acre2squareinch->(@_)) },
    &SQUAREINCH       => sub { $_acre2squareinch->(@_) }
  },
  &SQUAREYARD => {
    &SQUAREKILOMETRE  => sub { convertSI ($_squareinch2squaremetre->($_squareyard2squareinch->(@_)), SQUAREMETRE, SQUAREKILOMETRE) },
    &HECTARE          => sub { $_squaremetre2hectare->($_squareinch2squaremetre->($_squareyard2squareinch->(@_))) },
    &SQUAREMETRE      => sub { $_squareinch2squaremetre->($_squareyard2squareinch->(@_)) },
    &SQUARECENTIMETRE => sub { convertSI ($_squareinch2squaremetre->($_squareyard2squareinch->(@_)), SQUAREMETRE, SQUARECENTIMETRE) },
    &SQUAREMILLIMETRE => sub { convertSI ($_squareinch2squaremetre->($_squareyard2squareinch->(@_)), SQUAREMETRE, SQUAREMILLIMETRE) },
    &SQUAREMILE       => sub { $_squareinch2squaremile->($_squareyard2squareinch->(@_)) },
    &ACRE             => sub { $_squareinch2acre->($_squareyard2squareinch->(@_)) },
    &SQUAREFOOT       => sub { $_squareinch2squarefoot->($_squareyard2squareinch->(@_)) },
    &SQUAREINCH       => sub { $_squareyard2squareinch->(@_) }
  },
  &SQUAREFOOT => {
    &SQUAREKILOMETRE  => sub { convertSI ($_squareinch2squaremetre->($_squarefoot2squareinch->(@_)), SQUAREMETRE, SQUAREKILOMETRE) },
    &HECTARE          => sub { $_squaremetre2hectare->($_squareinch2squaremetre->($_squarefoot2squareinch->(@_))) },
    &SQUAREMETRE      => sub { $_squareinch2squaremetre->($_squarefoot2squareinch->(@_)) },
    &SQUARECENTIMETRE => sub { convertSI ($_squareinch2squaremetre->($_squarefoot2squareinch->(@_)), SQUAREMETRE, SQUARECENTIMETRE) },
    &SQUAREMILLIMETRE => sub { convertSI ($_squareinch2squaremetre->($_squarefoot2squareinch->(@_)), SQUAREMETRE, SQUAREMILLIMETRE) },
    &SQUAREMILE       => sub { $_squareinch2squaremile->($_squarefoot2squareinch->(@_)) },
    &ACRE             => sub { $_squareinch2acre->($_squarefoot2squareinch->(@_)) },
    &SQUAREYARD       => sub { $_squareinch2squareyard->($_squarefoot2squareinch->(@_)) },
    &SQUAREINCH       => sub { $_squarefoot2squareinch->(@_) }
  },
  &SQUAREINCH => {
    &SQUAREKILOMETRE  => sub { convertSI ($_squareinch2squaremetre->(@_), SQUAREMETRE, SQUAREKILOMETRE) },
    &HECTARE          => sub { $_squaremetre2hectare->($_squareinch2squaremetre->(@_)) },
    &SQUAREMETRE      => sub { $_squareinch2squaremetre->(@_) },
    &SQUARECENTIMETRE => sub { convertSI ($_squareinch2squaremetre->(@_), SQUAREMETRE, SQUARECENTIMETRE) },
    &SQUAREMILLIMETRE => sub { convertSI ($_squareinch2squaremetre->(@_), SQUAREMETRE, SQUAREMILLIMETRE) },
    &SQUAREMILE       => sub { $_squareinch2squaremile->(@_) },
    &ACRE             => sub { $_squareinch2acre->(@_) },
    &SQUAREYARD       => sub { $_squareinch2squareyard->(@_) },
    &SQUAREFOOT       => sub { $_squareinch2squarefoot->(@_) }
  },
  # Volume
  # Equivalent units, used in place of each other: kL = m³, mL = cm³.
  &CUBICMETRE => {
    &KILOLITRE       => sub { shift () },
    &LITRE           => sub { convertSI (@_, KILOLITRE, LITRE) },
    &CENTILITRE      => sub { convertSI (@_, KILOLITRE, CENTILITRE) },
    &MILLILITRE      => sub { convertSI (@_, KILOLITRE, MILLILITRE) },
    &MICROLITRE      => sub { convertSI (@_, KILOLITRE, MICROLITRE) },
    &NANOLITRE       => sub { convertSI (@_, KILOLITRE, NANOLITRE) },
    &PICOLITRE       => sub { convertSI (@_, KILOLITRE, PICOLITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_cubicmetre2cubicinch->(@_)) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_cubicmetre2cubicinch->(@_)) },
    &CUBICINCH       => sub { $_cubicmetre2cubicinch->(@_) },
    &GALLON          => sub { $_cubicinch2gallon->($_cubicmetre2cubicinch->(@_)) },
    &QUART           => sub { $_cubicinch2quart->($_cubicmetre2cubicinch->(@_)) },
    &PINT            => sub { $_cubicinch2pint->($_cubicmetre2cubicinch->(@_)) },
    &CUP             => sub { $_cubicinch2cup->($_cubicmetre2cubicinch->(@_)) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_cubicmetre2cubicinch->(@_)) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_cubicmetre2cubicinch->(@_)) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_cubicmetre2cubicinch->(@_)) }
  },
  &CUBICCENTIMETRE => {
    &CUBICMETRE      => sub { convertSI (@_, MILLILITRE, KILOLITRE) },
    &KILOLITRE       => sub { convertSI (@_, MILLILITRE, KILOLITRE) },
    &LITRE           => sub { convertSI (@_, MILLILITRE, LITRE) },
    &CENTILITRE      => sub { convertSI (@_, MILLILITRE, CENTILITRE) },
    &MILLILITRE      => sub { shift () },
    &MICROLITRE      => sub { convertSI (@_, MILLILITRE, MICROLITRE) },
    &NANOLITRE       => sub { convertSI (@_, MILLILITRE, NANOLITRE) },
    &PICOLITRE       => sub { convertSI (@_, MILLILITRE, PICOLITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &CUBICINCH       => sub { $_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE)) },
    &GALLON          => sub { $_cubicinch2gallon->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &QUART           => sub { $_cubicinch2quart->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &PINT            => sub { $_cubicinch2pint->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &CUP             => sub { $_cubicinch2cup->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) }
  },
  &KILOLITRE => {
    &CUBICMETRE      => sub { shift () },
    &CUBICCENTIMETRE => sub { convertSI (@_, KILOLITRE, MILLILITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_cubicmetre2cubicinch->(@_)) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_cubicmetre2cubicinch->(@_)) },
    &CUBICINCH       => sub { $_cubicmetre2cubicinch->(@_) },
    &GALLON          => sub { $_cubicinch2gallon->($_cubicmetre2cubicinch->(@_)) },
    &QUART           => sub { $_cubicinch2quart->($_cubicmetre2cubicinch->(@_)) },
    &PINT            => sub { $_cubicinch2pint->($_cubicmetre2cubicinch->(@_)) },
    &CUP             => sub { $_cubicinch2cup->($_cubicmetre2cubicinch->(@_)) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_cubicmetre2cubicinch->(@_)) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_cubicmetre2cubicinch->(@_)) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_cubicmetre2cubicinch->(@_)) }
  },
  &LITRE => {
    &CUBICMETRE      => sub { convertSI (@_, LITRE, KILOLITRE) },
    &CUBICCENTIMETRE => sub { convertSI (@_, LITRE, MILLILITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_cubicmetre2cubicinch->(convertSI (@_, LITRE, KILOLITRE))) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_cubicmetre2cubicinch->(convertSI (@_, LITRE, KILOLITRE))) },
    &CUBICINCH       => sub { $_cubicmetre2cubicinch->(convertSI (@_, LITRE, KILOLITRE)) },
    &GALLON          => sub { $_cubicinch2gallon->($_cubicmetre2cubicinch->(convertSI (@_, LITRE, KILOLITRE))) },
    &QUART           => sub { $_cubicinch2quart->($_cubicmetre2cubicinch->(convertSI (@_, LITRE, KILOLITRE))) },
    &PINT            => sub { $_cubicinch2pint->($_cubicmetre2cubicinch->(convertSI (@_, LITRE, KILOLITRE))) },
    &CUP             => sub { $_cubicinch2cup->($_cubicmetre2cubicinch->(convertSI (@_, LITRE, KILOLITRE))) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_cubicmetre2cubicinch->(convertSI (@_, LITRE, KILOLITRE))) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_cubicmetre2cubicinch->(convertSI (@_, LITRE, KILOLITRE))) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_cubicmetre2cubicinch->(convertSI (@_, LITRE, KILOLITRE))) }
  },
  &CENTILITRE => {
    &CUBICMETRE      => sub { convertSI (@_, CENTILITRE, KILOLITRE) },
    &CUBICCENTIMETRE => sub { convertSI (@_, CENTILITRE, MILLILITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_cubicmetre2cubicinch->(convertSI (@_, CENTILITRE, KILOLITRE))) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_cubicmetre2cubicinch->(convertSI (@_, CENTILITRE, KILOLITRE))) },
    &CUBICINCH       => sub { $_cubicmetre2cubicinch->(convertSI (@_, CENTILITRE, KILOLITRE)) },
    &GALLON          => sub { $_cubicinch2gallon->($_cubicmetre2cubicinch->(convertSI (@_, CENTILITRE, KILOLITRE))) },
    &QUART           => sub { $_cubicinch2quart->($_cubicmetre2cubicinch->(convertSI (@_, CENTILITRE, KILOLITRE))) },
    &PINT            => sub { $_cubicinch2pint->($_cubicmetre2cubicinch->(convertSI (@_, CENTILITRE, KILOLITRE))) },
    &CUP             => sub { $_cubicinch2cup->($_cubicmetre2cubicinch->(convertSI (@_, CENTILITRE, KILOLITRE))) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_cubicmetre2cubicinch->(convertSI (@_, CENTILITRE, KILOLITRE))) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_cubicmetre2cubicinch->(convertSI (@_, CENTILITRE, KILOLITRE))) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_cubicmetre2cubicinch->(convertSI (@_, CENTILITRE, KILOLITRE))) }
  },
  &MILLILITRE => {
    &CUBICMETRE      => sub { convertSI (@_, MILLILITRE, KILOLITRE) },
    &CUBICCENTIMETRE => sub { convertSI (@_, MILLILITRE, MILLILITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &CUBICINCH       => sub { $_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE)) },
    &GALLON          => sub { $_cubicinch2gallon->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &QUART           => sub { $_cubicinch2quart->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &PINT            => sub { $_cubicinch2pint->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &CUP             => sub { $_cubicinch2cup->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_cubicmetre2cubicinch->(convertSI (@_, MILLILITRE, KILOLITRE))) }
  },
  &MICROLITRE => {
    &CUBICMETRE      => sub { convertSI (@_, MICROLITRE, KILOLITRE) },
    &CUBICCENTIMETRE => sub { convertSI (@_, MICROLITRE, MILLILITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_cubicmetre2cubicinch->(convertSI (@_, MICROLITRE, KILOLITRE))) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_cubicmetre2cubicinch->(convertSI (@_, MICROLITRE, KILOLITRE))) },
    &CUBICINCH       => sub { $_cubicmetre2cubicinch->(convertSI (@_, MICROLITRE, KILOLITRE)) },
    &GALLON          => sub { $_cubicinch2gallon->($_cubicmetre2cubicinch->(convertSI (@_, MICROLITRE, KILOLITRE))) },
    &QUART           => sub { $_cubicinch2quart->($_cubicmetre2cubicinch->(convertSI (@_, MICROLITRE, KILOLITRE))) },
    &PINT            => sub { $_cubicinch2pint->($_cubicmetre2cubicinch->(convertSI (@_, MICROLITRE, KILOLITRE))) },
    &CUP             => sub { $_cubicinch2cup->($_cubicmetre2cubicinch->(convertSI (@_, MICROLITRE, KILOLITRE))) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_cubicmetre2cubicinch->(convertSI (@_, MICROLITRE, KILOLITRE))) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_cubicmetre2cubicinch->(convertSI (@_, MICROLITRE, KILOLITRE))) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_cubicmetre2cubicinch->(convertSI (@_, MICROLITRE, KILOLITRE))) }
  },
  &NANOLITRE => {
    &CUBICMETRE      => sub { convertSI (@_, NANOLITRE, KILOLITRE) },
    &CUBICCENTIMETRE => sub { convertSI (@_, NANOLITRE, MILLILITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_cubicmetre2cubicinch->(convertSI (@_, NANOLITRE, KILOLITRE))) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_cubicmetre2cubicinch->(convertSI (@_, NANOLITRE, KILOLITRE))) },
    &CUBICINCH       => sub { $_cubicmetre2cubicinch->(convertSI (@_, NANOLITRE, KILOLITRE)) },
    &GALLON          => sub { $_cubicinch2gallon->($_cubicmetre2cubicinch->(convertSI (@_, NANOLITRE, KILOLITRE))) },
    &QUART           => sub { $_cubicinch2quart->($_cubicmetre2cubicinch->(convertSI (@_, NANOLITRE, KILOLITRE))) },
    &PINT            => sub { $_cubicinch2pint->($_cubicmetre2cubicinch->(convertSI (@_, NANOLITRE, KILOLITRE))) },
    &CUP             => sub { $_cubicinch2cup->($_cubicmetre2cubicinch->(convertSI (@_, NANOLITRE, KILOLITRE))) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_cubicmetre2cubicinch->(convertSI (@_, NANOLITRE, KILOLITRE))) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_cubicmetre2cubicinch->(convertSI (@_, NANOLITRE, KILOLITRE))) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_cubicmetre2cubicinch->(convertSI (@_, NANOLITRE, KILOLITRE))) }
  },
  &PICOLITRE => {
    &CUBICMETRE      => sub { convertSI (@_, PICOLITRE, KILOLITRE) },
    &CUBICCENTIMETRE => sub { convertSI (@_, PICOLITRE, MILLILITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_cubicmetre2cubicinch->(convertSI (@_, PICOLITRE, KILOLITRE))) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_cubicmetre2cubicinch->(convertSI (@_, PICOLITRE, KILOLITRE))) },
    &CUBICINCH       => sub { $_cubicmetre2cubicinch->(convertSI (@_, PICOLITRE, KILOLITRE)) },
    &GALLON          => sub { $_cubicinch2gallon->($_cubicmetre2cubicinch->(convertSI (@_, PICOLITRE, KILOLITRE))) },
    &QUART           => sub { $_cubicinch2quart->($_cubicmetre2cubicinch->(convertSI (@_, PICOLITRE, KILOLITRE))) },
    &PINT            => sub { $_cubicinch2pint->($_cubicmetre2cubicinch->(convertSI (@_, PICOLITRE, KILOLITRE))) },
    &CUP             => sub { $_cubicinch2cup->($_cubicmetre2cubicinch->(convertSI (@_, PICOLITRE, KILOLITRE))) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_cubicmetre2cubicinch->(convertSI (@_, PICOLITRE, KILOLITRE))) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_cubicmetre2cubicinch->(convertSI (@_, PICOLITRE, KILOLITRE))) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_cubicmetre2cubicinch->(convertSI (@_, PICOLITRE, KILOLITRE))) }
  },
  &CUBICYARD => {
    &CUBICMETRE      => sub { $_cubicinch2cubicmetre->($_cubicyard2cubicinch->(@_)) },
    &CUBICCENTIMETRE => sub { convertSI ($_cubicinch2cubicmetre->($_cubicyard2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &KILOLITRE       => sub { $_cubicinch2cubicmetre->($_cubicyard2cubicinch->(@_)) },
    &LITRE           => sub { convertSI ($_cubicinch2cubicmetre->($_cubicyard2cubicinch->(@_)), KILOLITRE, LITRE) },
    &CENTILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_cubicyard2cubicinch->(@_)), KILOLITRE, CENTILITRE) },
    &MILLILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_cubicyard2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &MICROLITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_cubicyard2cubicinch->(@_)), KILOLITRE, MICROLITRE) },
    &NANOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_cubicyard2cubicinch->(@_)), KILOLITRE, NANOLITRE) },
    &PICOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_cubicyard2cubicinch->(@_)), KILOLITRE, PICOLITRE) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_cubicyard2cubicinch->(@_)) },
    &CUBICINCH       => sub { $_cubicyard2cubicinch->(@_) },
    &GALLON          => sub { $_cubicinch2gallon->($_cubicyard2cubicinch->(@_)) },
    &QUART           => sub { $_cubicinch2quart->($_cubicyard2cubicinch->(@_)) },
    &PINT            => sub { $_cubicinch2pint->($_cubicyard2cubicinch->(@_)) },
    &CUP             => sub { $_cubicinch2cup->($_cubicyard2cubicinch->(@_)) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_cubicyard2cubicinch->(@_)) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_cubicyard2cubicinch->(@_)) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_cubicyard2cubicinch->(@_)) }
  },
  &CUBICFOOT=> {
    &CUBICMETRE      => sub { $_cubicinch2cubicmetre->($_cubicfoot2cubicinch->(@_)) },
    &CUBICCENTIMETRE => sub { convertSI ($_cubicinch2cubicmetre->($_cubicfoot2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &KILOLITRE       => sub { $_cubicinch2cubicmetre->($_cubicfoot2cubicinch->(@_)) },
    &LITRE           => sub { convertSI ($_cubicinch2cubicmetre->($_cubicfoot2cubicinch->(@_)), KILOLITRE, LITRE) },
    &CENTILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_cubicfoot2cubicinch->(@_)), KILOLITRE, CENTILITRE) },
    &MILLILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_cubicfoot2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &MICROLITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_cubicfoot2cubicinch->(@_)), KILOLITRE, MICROLITRE) },
    &NANOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_cubicfoot2cubicinch->(@_)), KILOLITRE, NANOLITRE) },
    &PICOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_cubicfoot2cubicinch->(@_)), KILOLITRE, PICOLITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_cubicfoot2cubicinch->(@_)) },
    &CUBICINCH       => sub { $_cubicfoot2cubicinch->(@_) },
    &GALLON          => sub { $_cubicinch2gallon->($_cubicfoot2cubicinch->(@_)) },
    &QUART           => sub { $_cubicinch2quart->($_cubicfoot2cubicinch->(@_)) },
    &PINT            => sub { $_cubicinch2pint->($_cubicfoot2cubicinch->(@_)) },
    &CUP             => sub { $_cubicinch2cup->($_cubicfoot2cubicinch->(@_)) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_cubicfoot2cubicinch->(@_)) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_cubicfoot2cubicinch->(@_)) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_cubicfoot2cubicinch->(@_)) }
  },
  &CUBICINCH => {
    &CUBICMETRE      => sub { $_cubicinch2cubicmetre->(@_) },
    &CUBICCENTIMETRE => sub { convertSI ($_cubicinch2cubicmetre->(@_), KILOLITRE, MILLILITRE) },
    &KILOLITRE       => sub { $_cubicinch2cubicmetre->(@_) },
    &LITRE           => sub { convertSI ($_cubicinch2cubicmetre->(@_), KILOLITRE, LITRE) },
    &CENTILITRE      => sub { convertSI ($_cubicinch2cubicmetre->(@_), KILOLITRE, CENTILITRE) },
    &MILLILITRE      => sub { convertSI ($_cubicinch2cubicmetre->(@_), KILOLITRE, MILLILITRE) },
    &MICROLITRE      => sub { convertSI ($_cubicinch2cubicmetre->(@_), KILOLITRE, MICROLITRE) },
    &NANOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->(@_), KILOLITRE, NANOLITRE) },
    &PICOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->(@_), KILOLITRE, PICOLITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->(@_) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->(@_) },
    &GALLON          => sub { $_cubicinch2gallon->(@_) },
    &QUART           => sub { $_cubicinch2quart->(@_) },
    &PINT            => sub { $_cubicinch2pint->(@_) },
    &CUP             => sub { $_cubicinch2cup->(@_) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->(@_) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->(@_) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->(@_) }
  },
  &GALLON => {
    &CUBICMETRE      => sub { $_cubicinch2cubicmetre->($_gallon2cubicinch->(@_)) },
    &CUBICCENTIMETRE => sub { convertSI ($_cubicinch2cubicmetre->($_gallon2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &KILOLITRE       => sub { $_cubicinch2cubicmetre->($_gallon2cubicinch->(@_)) },
    &LITRE           => sub { convertSI ($_cubicinch2cubicmetre->($_gallon2cubicinch->(@_)), KILOLITRE, LITRE) },
    &CENTILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_gallon2cubicinch->(@_)), KILOLITRE, CENTILITRE) },
    &MILLILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_gallon2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &MICROLITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_gallon2cubicinch->(@_)), KILOLITRE, MICROLITRE) },
    &NANOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_gallon2cubicinch->(@_)), KILOLITRE, NANOLITRE) },
    &PICOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_gallon2cubicinch->(@_)), KILOLITRE, PICOLITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_gallon2cubicinch->(@_)) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_gallon2cubicinch->(@_)) },
    &CUBICINCH       => sub { $_gallon2cubicinch->(@_) },
    &QUART           => sub { $_cubicinch2quart->($_gallon2cubicinch->(@_)) },
    &PINT            => sub { $_cubicinch2pint->($_gallon2cubicinch->(@_)) },
    &CUP             => sub { $_cubicinch2cup->($_gallon2cubicinch->(@_)) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_gallon2cubicinch->(@_)) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_gallon2cubicinch->(@_)) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_gallon2cubicinch->(@_)) }
  },
  &QUART => {
    &CUBICMETRE      => sub { $_cubicinch2cubicmetre->($_quart2cubicinch->(@_)) },
    &CUBICCENTIMETRE => sub { convertSI ($_cubicinch2cubicmetre->($_quart2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &KILOLITRE       => sub { $_cubicinch2cubicmetre->($_quart2cubicinch->(@_)) },
    &LITRE           => sub { convertSI ($_cubicinch2cubicmetre->($_quart2cubicinch->(@_)), KILOLITRE, LITRE) },
    &CENTILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_quart2cubicinch->(@_)), KILOLITRE, CENTILITRE) },
    &MILLILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_quart2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &MICROLITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_quart2cubicinch->(@_)), KILOLITRE, MICROLITRE) },
    &NANOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_quart2cubicinch->(@_)), KILOLITRE, NANOLITRE) },
    &PICOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_quart2cubicinch->(@_)), KILOLITRE, PICOLITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_quart2cubicinch->(@_)) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_quart2cubicinch->(@_)) },
    &CUBICINCH       => sub { $_quart2cubicinch->(@_) },
    &GALLON          => sub { $_cubicinch2gallon->($_quart2cubicinch->(@_)) },
    &PINT            => sub { $_cubicinch2pint->($_quart2cubicinch->(@_)) },
    &CUP             => sub { $_cubicinch2cup->($_quart2cubicinch->(@_)) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_quart2cubicinch->(@_)) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_quart2cubicinch->(@_)) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_quart2cubicinch->(@_)) }
  },
  &PINT => {
    &CUBICMETRE      => sub { $_cubicinch2cubicmetre->($_pint2cubicinch->(@_)) },
    &CUBICCENTIMETRE => sub { convertSI ($_cubicinch2cubicmetre->($_pint2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &KILOLITRE       => sub { $_cubicinch2cubicmetre->($_pint2cubicinch->(@_)) },
    &LITRE           => sub { convertSI ($_cubicinch2cubicmetre->($_pint2cubicinch->(@_)), KILOLITRE, LITRE) },
    &CENTILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_pint2cubicinch->(@_)), KILOLITRE, CENTILITRE) },
    &MILLILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_pint2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &MICROLITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_pint2cubicinch->(@_)), KILOLITRE, MICROLITRE) },
    &NANOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_pint2cubicinch->(@_)), KILOLITRE, NANOLITRE) },
    &PICOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_pint2cubicinch->(@_)), KILOLITRE, PICOLITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_pint2cubicinch->(@_)) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_pint2cubicinch->(@_)) },
    &CUBICINCH       => sub { $_pint2cubicinch->(@_) },
    &GALLON          => sub { $_cubicinch2gallon->($_pint2cubicinch->(@_)) },
    &QUART           => sub { $_cubicinch2quart->($_pint2cubicinch->(@_)) },
    &CUP             => sub { $_cubicinch2cup->($_pint2cubicinch->(@_)) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_pint2cubicinch->(@_)) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_pint2cubicinch->(@_)) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_pint2cubicinch->(@_)) }
  },
  &CUP => {
    &CUBICMETRE      => sub { $_cubicinch2cubicmetre->($_cup2cubicinch->(@_)) },
    &CUBICCENTIMETRE => sub { convertSI ($_cubicinch2cubicmetre->($_cup2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &KILOLITRE       => sub { $_cubicinch2cubicmetre->($_cup2cubicinch->(@_)) },
    &LITRE           => sub { convertSI ($_cubicinch2cubicmetre->($_cup2cubicinch->(@_)), KILOLITRE, LITRE) },
    &CENTILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_cup2cubicinch->(@_)), KILOLITRE, CENTILITRE) },
    &MILLILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_cup2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &MICROLITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_cup2cubicinch->(@_)), KILOLITRE, MICROLITRE) },
    &NANOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_cup2cubicinch->(@_)), KILOLITRE, NANOLITRE) },
    &PICOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_cup2cubicinch->(@_)), KILOLITRE, PICOLITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_cup2cubicinch->(@_)) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_cup2cubicinch->(@_)) },
    &CUBICINCH       => sub { $_cup2cubicinch->(@_) },
    &GALLON          => sub { $_cubicinch2gallon->($_cup2cubicinch->(@_)) },
    &QUART           => sub { $_cubicinch2quart->($_cup2cubicinch->(@_)) },
    &PINT            => sub { $_cubicinch2pint->($_cup2cubicinch->(@_)) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_cup2cubicinch->(@_)) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_cup2cubicinch->(@_)) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_cup2cubicinch->(@_)) }
  },
  &FLUIDOUNCE => {
    &CUBICMETRE      => sub { $_cubicinch2cubicmetre->($_fluidounce2cubicinch->(@_)) },
    &CUBICCENTIMETRE => sub { convertSI ($_cubicinch2cubicmetre->($_fluidounce2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &KILOLITRE       => sub { $_cubicinch2cubicmetre->($_fluidounce2cubicinch->(@_)) },
    &LITRE           => sub { convertSI ($_cubicinch2cubicmetre->($_fluidounce2cubicinch->(@_)), KILOLITRE, LITRE) },
    &CENTILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_fluidounce2cubicinch->(@_)), KILOLITRE, CENTILITRE) },
    &MILLILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_fluidounce2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &MICROLITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_fluidounce2cubicinch->(@_)), KILOLITRE, MICROLITRE) },
    &NANOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_fluidounce2cubicinch->(@_)), KILOLITRE, NANOLITRE) },
    &PICOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_fluidounce2cubicinch->(@_)), KILOLITRE, PICOLITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_fluidounce2cubicinch->(@_)) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_fluidounce2cubicinch->(@_)) },
    &CUBICINCH       => sub { $_fluidounce2cubicinch->(@_) },
    &GALLON          => sub { $_cubicinch2gallon->($_fluidounce2cubicinch->(@_)) },
    &QUART           => sub { $_cubicinch2quart->($_fluidounce2cubicinch->(@_)) },
    &PINT            => sub { $_cubicinch2pint->($_fluidounce2cubicinch->(@_)) },
    &CUP             => sub { $_cubicinch2cup->($_fluidounce2cubicinch->(@_)) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_fluidounce2cubicinch->(@_)) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_fluidounce2cubicinch->(@_)) }
  },
  &TABLESPOON => {
    &CUBICMETRE      => sub { $_cubicinch2cubicmetre->($_tablespoon2cubicinch->(@_)) },
    &CUBICCENTIMETRE => sub { convertSI ($_cubicinch2cubicmetre->($_tablespoon2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &KILOLITRE       => sub { $_cubicinch2cubicmetre->($_tablespoon2cubicinch->(@_)) },
    &LITRE           => sub { convertSI ($_cubicinch2cubicmetre->($_tablespoon2cubicinch->(@_)), KILOLITRE, LITRE) },
    &CENTILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_tablespoon2cubicinch->(@_)), KILOLITRE, CENTILITRE) },
    &MILLILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_tablespoon2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &MICROLITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_tablespoon2cubicinch->(@_)), KILOLITRE, MICROLITRE) },
    &NANOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_tablespoon2cubicinch->(@_)), KILOLITRE, NANOLITRE) },
    &PICOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_tablespoon2cubicinch->(@_)), KILOLITRE, PICOLITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_tablespoon2cubicinch->(@_)) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_tablespoon2cubicinch->(@_)) },
    &CUBICINCH       => sub { $_tablespoon2cubicinch->(@_) },
    &GALLON          => sub { $_cubicinch2gallon->($_tablespoon2cubicinch->(@_)) },
    &QUART           => sub { $_cubicinch2quart->($_tablespoon2cubicinch->(@_)) },
    &PINT            => sub { $_cubicinch2pint->($_tablespoon2cubicinch->(@_)) },
    &CUP             => sub { $_cubicinch2cup->($_tablespoon2cubicinch->(@_)) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_tablespoon2cubicinch->(@_)) },
    &TEASPOON        => sub { $_cubicinch2teaspoon->($_tablespoon2cubicinch->(@_)) }
  },
  &TEASPOON => {
    &CUBICMETRE      => sub { $_cubicinch2cubicmetre->($_teaspoon2cubicinch->(@_)) },
    &CUBICCENTIMETRE => sub { convertSI ($_cubicinch2cubicmetre->($_teaspoon2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &KILOLITRE       => sub { $_cubicinch2cubicmetre->($_teaspoon2cubicinch->(@_)) },
    &LITRE           => sub { convertSI ($_cubicinch2cubicmetre->($_teaspoon2cubicinch->(@_)), KILOLITRE, LITRE) },
    &CENTILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_teaspoon2cubicinch->(@_)), KILOLITRE, CENTILITRE) },
    &MILLILITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_teaspoon2cubicinch->(@_)), KILOLITRE, MILLILITRE) },
    &MICROLITRE      => sub { convertSI ($_cubicinch2cubicmetre->($_teaspoon2cubicinch->(@_)), KILOLITRE, MICROLITRE) },
    &NANOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_teaspoon2cubicinch->(@_)), KILOLITRE, NANOLITRE) },
    &PICOLITRE       => sub { convertSI ($_cubicinch2cubicmetre->($_teaspoon2cubicinch->(@_)), KILOLITRE, PICOLITRE) },
    &CUBICYARD       => sub { $_cubicinch2cubicyard->($_teaspoon2cubicinch->(@_)) },
    &CUBICFOOT       => sub { $_cubicinch2cubicfoot->($_teaspoon2cubicinch->(@_)) },
    &CUBICINCH       => sub { $_teaspoon2cubicinch->(@_) },
    &GALLON          => sub { $_cubicinch2gallon->($_teaspoon2cubicinch->(@_)) },
    &QUART           => sub { $_cubicinch2quart->($_teaspoon2cubicinch->(@_)) },
    &PINT            => sub { $_cubicinch2pint->($_teaspoon2cubicinch->(@_)) },
    &CUP             => sub { $_cubicinch2cup->($_teaspoon2cubicinch->(@_)) },
    &FLUIDOUNCE      => sub { $_cubicinch2fluidounce->($_teaspoon2cubicinch->(@_)) },
    &TABLESPOON      => sub { $_cubicinch2tablespoon->($_teaspoon2cubicinch->(@_)) }
  },
  # Mass
  # Equivalent units, used in place of each other: Mg = t, Gg = kt, Tg = Mt, Pg = Gt.
  &GIGATONNE => {
    &KILOGRAM        => sub { convertSI (@_, PETAGRAM, KILOGRAM) },
    &GRAM            => sub { convertSI (@_, PETAGRAM, GRAM) },
    &CENTIGRAM       => sub { convertSI (@_, PETAGRAM, CENTIGRAM) },
    &MILLIGRAM       => sub { convertSI (@_, PETAGRAM, MILLIGRAM) },
    &MICROGRAM       => sub { convertSI (@_, PETAGRAM, MICROGRAM) },
    &NANOGRAM        => sub { convertSI (@_, PETAGRAM, NANOGRAM) },
    &PICOGRAM        => sub { convertSI (@_, PETAGRAM, PICOGRAM) },
    &TON             => sub { $_ounce2ton->($_gram2ounce->(convertSI (@_, PETAGRAM, GRAM))) },
    &POUND           => sub { $_ounce2pound->($_gram2ounce->(convertSI (@_, PETAGRAM, GRAM))) },
    &OUNCE           => sub { $_gram2ounce->(convertSI (@_, PETAGRAM, GRAM)) }
  },
  &MEGATONNE => {
    &KILOGRAM        => sub { convertSI (@_, TERAGRAM, KILOGRAM) },
    &GRAM            => sub { convertSI (@_, TERAGRAM, GRAM) },
    &CENTIGRAM       => sub { convertSI (@_, TERAGRAM, CENTIGRAM) },
    &MILLIGRAM       => sub { convertSI (@_, TERAGRAM, MILLIGRAM) },
    &MICROGRAM       => sub { convertSI (@_, TERAGRAM, MICROGRAM) },
    &NANOGRAM        => sub { convertSI (@_, TERAGRAM, NANOGRAM) },
    &PICOGRAM        => sub { convertSI (@_, TERAGRAM, PICOGRAM) },
    &TON             => sub { $_ounce2ton->($_gram2ounce->(convertSI (@_, TERAGRAM, GRAM))) },
    &POUND           => sub { $_ounce2pound->($_gram2ounce->(convertSI (@_, TERAGRAM, GRAM))) },
    &OUNCE           => sub { $_gram2ounce->(convertSI (@_, TERAGRAM, GRAM)) }
  },
  &KILOTONNE => {
    &KILOGRAM        => sub { convertSI (@_, GIGAGRAM, KILOGRAM) },
    &GRAM            => sub { convertSI (@_, GIGAGRAM, GRAM) },
    &CENTIGRAM       => sub { convertSI (@_, GIGAGRAM, CENTIGRAM) },
    &MILLIGRAM       => sub { convertSI (@_, GIGAGRAM, MILLIGRAM) },
    &MICROGRAM       => sub { convertSI (@_, GIGAGRAM, MICROGRAM) },
    &NANOGRAM        => sub { convertSI (@_, GIGAGRAM, NANOGRAM) },
    &PICOGRAM        => sub { convertSI (@_, GIGAGRAM, PICOGRAM) },
    &TON             => sub { $_ounce2ton->($_gram2ounce->(convertSI (@_, GIGAGRAM, GRAM))) },
    &POUND           => sub { $_ounce2pound->($_gram2ounce->(convertSI (@_, GIGAGRAM, GRAM))) },
    &OUNCE           => sub { $_gram2ounce->(convertSI (@_, GIGAGRAM, GRAM)) }
  },
  &TONNE => {
    &KILOGRAM        => sub { convertSI (@_, MEGAGRAM, KILOGRAM) },
    &GRAM            => sub { convertSI (@_, MEGAGRAM, GRAM) },
    &CENTIGRAM       => sub { convertSI (@_, MEGAGRAM, CENTIGRAM) },
    &MILLIGRAM       => sub { convertSI (@_, MEGAGRAM, MILLIGRAM) },
    &MICROGRAM       => sub { convertSI (@_, MEGAGRAM, MICROGRAM) },
    &NANOGRAM        => sub { convertSI (@_, MEGAGRAM, NANOGRAM) },
    &PICOGRAM        => sub { convertSI (@_, MEGAGRAM, PICOGRAM) },
    &TON             => sub { $_ounce2ton->($_gram2ounce->(convertSI (@_, MEGAGRAM, GRAM))) },
    &POUND           => sub { $_ounce2pound->($_gram2ounce->(convertSI (@_, MEGAGRAM, GRAM))) },
    &OUNCE           => sub { $_gram2ounce->(convertSI (@_, MEGAGRAM, GRAM)) }
  },
  &KILOGRAM => {
    &GIGATONNE       => sub { convertSI (@_, KILOGRAM, PETAGRAM) },
    &MEGATONNE       => sub { convertSI (@_, KILOGRAM, TERAGRAM) },
    &KILOTONNE       => sub { convertSI (@_, KILOGRAM, GIGAGRAM) },
    &TONNE           => sub { convertSI (@_, KILOGRAM, MEGAGRAM) },
    &TON             => sub { $_ounce2ton->($_gram2ounce->(convertSI (@_, KILOGRAM, GRAM))) },
    &POUND           => sub { $_ounce2pound->($_gram2ounce->(convertSI (@_, KILOGRAM, GRAM))) },
    &OUNCE           => sub { $_gram2ounce->(convertSI (@_, KILOGRAM, GRAM)) }
  },
  &GRAM => {
    &GIGATONNE       => sub { convertSI (@_, GRAM, PETAGRAM) },
    &MEGATONNE       => sub { convertSI (@_, GRAM, TERAGRAM) },
    &KILOTONNE       => sub { convertSI (@_, GRAM, GIGAGRAM) },
    &TONNE           => sub { convertSI (@_, GRAM, MEGAGRAM) },
    &TON             => sub { $_ounce2ton->($_gram2ounce->(@_)) },
    &POUND           => sub { $_ounce2pound->($_gram2ounce->(@_)) },
    &OUNCE           => sub { $_gram2ounce->(@_) }
  },
  &CENTIGRAM => {
    &GIGATONNE       => sub { convertSI (@_, CENTIGRAM, PETAGRAM) },
    &MEGATONNE       => sub { convertSI (@_, CENTIGRAM, TERAGRAM) },
    &KILOTONNE       => sub { convertSI (@_, CENTIGRAM, GIGAGRAM) },
    &TONNE           => sub { convertSI (@_, CENTIGRAM, MEGAGRAM) },
    &TON             => sub { $_ounce2ton->($_gram2ounce->(convertSI (@_, CENTIGRAM, GRAM))) },
    &POUND           => sub { $_ounce2pound->($_gram2ounce->(convertSI (@_, CENTIGRAM, GRAM))) },
    &OUNCE           => sub { $_gram2ounce->(convertSI (@_, CENTIGRAM, GRAM)) }
  },
  &MILLIGRAM => {
    &GIGATONNE       => sub { convertSI (@_, MILLIGRAM, PETAGRAM) },
    &MEGATONNE       => sub { convertSI (@_, MILLIGRAM, TERAGRAM) },
    &KILOTONNE       => sub { convertSI (@_, MILLIGRAM, GIGAGRAM) },
    &TONNE           => sub { convertSI (@_, MILLIGRAM, MEGAGRAM) },
    &TON             => sub { $_ounce2ton->($_gram2ounce->(convertSI (@_, MILLIGRAM, GRAM))) },
    &POUND           => sub { $_ounce2pound->($_gram2ounce->(convertSI (@_, MILLIGRAM, GRAM))) },
    &OUNCE           => sub { $_gram2ounce->(convertSI (@_, MILLIGRAM, GRAM)) }
  },
  &MICROGRAM => {
    &GIGATONNE       => sub { convertSI (@_, MICROGRAM, PETAGRAM) },
    &MEGATONNE       => sub { convertSI (@_, MICROGRAM, TERAGRAM) },
    &KILOTONNE       => sub { convertSI (@_, MICROGRAM, GIGAGRAM) },
    &TONNE           => sub { convertSI (@_, MICROGRAM, MEGAGRAM) },
    &TON             => sub { $_ounce2ton->($_gram2ounce->(convertSI (@_, MICROGRAM, GRAM))) },
    &POUND           => sub { $_ounce2pound->($_gram2ounce->(convertSI (@_, MICROGRAM, GRAM))) },
    &OUNCE           => sub { $_gram2ounce->(convertSI (@_, MICROGRAM, GRAM)) }
  },
  &NANOGRAM => {
    &GIGATONNE       => sub { convertSI (@_, NANOGRAM, PETAGRAM) },
    &MEGATONNE       => sub { convertSI (@_, NANOGRAM, TERAGRAM) },
    &KILOTONNE       => sub { convertSI (@_, NANOGRAM, GIGAGRAM) },
    &TONNE           => sub { convertSI (@_, NANOGRAM, MEGAGRAM) },
    &TON             => sub { $_ounce2ton->($_gram2ounce->(convertSI (@_, NANOGRAM, GRAM))) },
    &POUND           => sub { $_ounce2pound->($_gram2ounce->(convertSI (@_, NANOGRAM, GRAM))) },
    &OUNCE           => sub { $_gram2ounce->(convertSI (@_, NANOGRAM, GRAM)) }
  },
  &PICOGRAM => {
    &GIGATONNE       => sub { convertSI (@_, PICOGRAM, PETAGRAM) },
    &MEGATONNE       => sub { convertSI (@_, PICOGRAM, TERAGRAM) },
    &KILOTONNE       => sub { convertSI (@_, PICOGRAM, GIGAGRAM) },
    &TONNE           => sub { convertSI (@_, PICOGRAM, MEGAGRAM) },
    &TON             => sub { $_ounce2ton->($_gram2ounce->(convertSI (@_, PICOGRAM, GRAM))) },
    &POUND           => sub { $_ounce2pound->($_gram2ounce->(convertSI (@_, PICOGRAM, GRAM))) },
    &OUNCE           => sub { $_gram2ounce->(convertSI (@_, PICOGRAM, GRAM)) }
  },
  &TON => {
    &GIGATONNE       => sub { convertSI ($_ounce2gram->($_ton2ounce->(@_)), GRAM, PETAGRAM) },
    &MEGATONNE       => sub { convertSI ($_ounce2gram->($_ton2ounce->(@_)), GRAM, TERAGRAM) },
    &KILOTONNE       => sub { convertSI ($_ounce2gram->($_ton2ounce->(@_)), GRAM, GIGAGRAM) },
    &TONNE           => sub { convertSI ($_ounce2gram->($_ton2ounce->(@_)), GRAM, MEGAGRAM) },
    &KILOGRAM        => sub { convertSI ($_ounce2gram->($_ton2ounce->(@_)), GRAM, KILOGRAM) },
    &GRAM            => sub { $_ounce2gram->($_ton2ounce->(@_)) },
    &CENTIGRAM       => sub { convertSI ($_ounce2gram->($_ton2ounce->(@_)), GRAM, CENTIGRAM) },
    &MILLIGRAM       => sub { convertSI ($_ounce2gram->($_ton2ounce->(@_)), GRAM, MILLIGRAM) },
    &MICROGRAM       => sub { convertSI ($_ounce2gram->($_ton2ounce->(@_)), GRAM, MICROGRAM) },
    &NANOGRAM        => sub { convertSI ($_ounce2gram->($_ton2ounce->(@_)), GRAM, NANOGRAM) },
    &PICOGRAM        => sub { convertSI ($_ounce2gram->($_ton2ounce->(@_)), GRAM, PICOGRAM) },
    &POUND           => sub { $_ounce2pound->($_ton2ounce->(@_)) },
    &OUNCE           => sub { $_ton2ounce->(@_) }
  },
  &POUND => {
    &GIGATONNE       => sub { convertSI ($_ounce2gram->($_pound2ounce->(@_)), GRAM, PETAGRAM) },
    &MEGATONNE       => sub { convertSI ($_ounce2gram->($_pound2ounce->(@_)), GRAM, TERAGRAM) },
    &KILOTONNE       => sub { convertSI ($_ounce2gram->($_pound2ounce->(@_)), GRAM, GIGAGRAM) },
    &TONNE           => sub { convertSI ($_ounce2gram->($_pound2ounce->(@_)), GRAM, MEGAGRAM) },
    &KILOGRAM        => sub { convertSI ($_ounce2gram->($_pound2ounce->(@_)), GRAM, KILOGRAM) },
    &GRAM            => sub { $_ounce2gram->($_pound2ounce->(@_)) },
    &CENTIGRAM       => sub { convertSI ($_ounce2gram->($_pound2ounce->(@_)), GRAM, CENTIGRAM) },
    &MILLIGRAM       => sub { convertSI ($_ounce2gram->($_pound2ounce->(@_)), GRAM, MILLIGRAM) },
    &MICROGRAM       => sub { convertSI ($_ounce2gram->($_pound2ounce->(@_)), GRAM, MICROGRAM) },
    &NANOGRAM        => sub { convertSI ($_ounce2gram->($_pound2ounce->(@_)), GRAM, NANOGRAM) },
    &PICOGRAM        => sub { convertSI ($_ounce2gram->($_pound2ounce->(@_)), GRAM, PICOGRAM) },
    &TON             => sub { $_ounce2ton->($_pound2ounce->(@_)) },
    &OUNCE           => sub { $_pound2ounce->(@_) }
  },
  &OUNCE => {
    &GIGATONNE       => sub { convertSI ($_ounce2gram->(@_), GRAM, PETAGRAM) },
    &MEGATONNE       => sub { convertSI ($_ounce2gram->(@_), GRAM, TERAGRAM) },
    &KILOTONNE       => sub { convertSI ($_ounce2gram->(@_), GRAM, GIGAGRAM) },
    &TONNE           => sub { convertSI ($_ounce2gram->(@_), GRAM, MEGAGRAM) },
    &KILOGRAM        => sub { convertSI ($_ounce2gram->(@_), GRAM, KILOGRAM) },
    &GRAM            => sub { $_ounce2gram->(@_) },
    &CENTIGRAM       => sub { convertSI ($_ounce2gram->(@_), GRAM, CENTIGRAM) },
    &MILLIGRAM       => sub { convertSI ($_ounce2gram->(@_), GRAM, MILLIGRAM) },
    &MICROGRAM       => sub { convertSI ($_ounce2gram->(@_), GRAM, MICROGRAM) },
    &NANOGRAM        => sub { convertSI ($_ounce2gram->(@_), GRAM, NANOGRAM) },
    &PICOGRAM        => sub { convertSI ($_ounce2gram->(@_), GRAM, PICOGRAM) },
    &TON             => sub { $_ounce2ton->(@_) },
    &POUND           => sub { $_ounce2pound->(@_) }
  },
  # Illuminance
  &MILLILUX => {
    &FOOTCANDLE => sub { $_lux2footcandle->(convertSI (@_, MILLILUX, LUX)) }
  },
  &LUX => {
    &FOOTCANDLE => sub { $_lux2footcandle->(@_) }
  },
  &KILOLUX => {
    &FOOTCANDLE => sub { $_lux2footcandle->(convertSI (@_, KILOLUX, LUX)) }
  },
  &FOOTCANDLE => {
    &MILLILUX => sub { convertSI ($_footcandle2lux->(@_), LUX, MILLILUX) },
    &LUX      => sub { $_footcandle2lux->(@_) },
    &KILOLUX  => sub { convertSI ($_footcandle2lux->(@_), LUX, KILOLUX) }
  },
  # Pressure
  # Equivalent units, used in place of each other: hPa = mbar.
  &PASCAL => {
    &MILLIBAR          => sub { convertSI (@_, PASCAL, HECTOPASCAL) },
    &BAR               => sub { $_pascal2bar->(@_) },
    &ATMOSPHERE        => sub { $_pascal2atmosphere->(@_) },
    &PSI               => sub { $_pascal2psi->(@_) },
    &INCHMERCURY       => sub { $_pascal2inchmercury->(@_) },
    &MILLIMETREMERCURY => sub { $_pascal2millimetremercury->(@_) },
    &INCHWATER         => sub { $_pascal2inchwater->(@_) },
    &CENTIMETREWATER   => sub { $_pascal2centimetrewater->(@_) }
  },
  &HECTOPASCAL => {
    &MILLIBAR          => sub { shift () },
    &BAR               => sub { $_pascal2bar->(convertSI (@_, HECTOPASCAL, PASCAL)) },
    &ATMOSPHERE        => sub { $_pascal2atmosphere->(convertSI (@_, HECTOPASCAL, PASCAL)) },
    &PSI               => sub { $_pascal2psi->(convertSI (@_, HECTOPASCAL, PASCAL)) },
    &INCHMERCURY       => sub { $_pascal2inchmercury->(convertSI (@_, HECTOPASCAL, PASCAL)) },
    &MILLIMETREMERCURY => sub { $_pascal2millimetremercury->(convertSI (@_, HECTOPASCAL, PASCAL)) },
    &INCHWATER         => sub { $_pascal2inchwater->(convertSI (@_, HECTOPASCAL, PASCAL)) },
    &CENTIMETREWATER   => sub { $_pascal2centimetrewater->(convertSI (@_, HECTOPASCAL, PASCAL)) }
  },
  &KILOPASCAL => {
    &MILLIBAR          => sub { convertSI (@_, KILOPASCAL, HECTOPASCAL) },
    &BAR               => sub { $_pascal2bar->(convertSI (@_, KILOPASCAL, PASCAL)) },
    &ATMOSPHERE        => sub { $_pascal2atmosphere->(convertSI (@_, KILOPASCAL, PASCAL)) },
    &PSI               => sub { $_pascal2psi->(convertSI (@_, KILOPASCAL, PASCAL)) },
    &INCHMERCURY       => sub { $_pascal2inchmercury->(convertSI (@_, KILOPASCAL, PASCAL)) },
    &MILLIMETREMERCURY => sub { $_pascal2millimetremercury->(convertSI (@_, KILOPASCAL, PASCAL)) },
    &INCHWATER         => sub { $_pascal2inchwater->(convertSI (@_, KILOPASCAL, PASCAL)) },
    &CENTIMETREWATER   => sub { $_pascal2centimetrewater->(convertSI (@_, KILOPASCAL, PASCAL)) }
  },
  &MEGAPASCAL => {
    &MILLIBAR          => sub { convertSI (@_, MEGAPASCAL, HECTOPASCAL) },
    &BAR               => sub { $_pascal2bar->(convertSI (@_, MEGAPASCAL, PASCAL)) },
    &ATMOSPHERE        => sub { $_pascal2atmosphere->(convertSI (@_, MEGAPASCAL, PASCAL)) },
    &PSI               => sub { $_pascal2psi->(convertSI (@_, MEGAPASCAL, PASCAL)) },
    &INCHMERCURY       => sub { $_pascal2inchmercury->(convertSI (@_, MEGAPASCAL, PASCAL)) },
    &MILLIMETREMERCURY => sub { $_pascal2millimetremercury->(convertSI (@_, MEGAPASCAL, PASCAL)) },
    &INCHWATER         => sub { $_pascal2inchwater->(convertSI (@_, MEGAPASCAL, PASCAL)) },
    &CENTIMETREWATER   => sub { $_pascal2centimetrewater->(convertSI (@_, MEGAPASCAL, PASCAL)) }
  },
  &MILLIBAR => {
    &PASCAL            => sub { convertSI (@_, HECTOPASCAL, PASCAL) },
    &HECTOPASCAL       => sub { shift () },
    &KILOPASCAL        => sub { convertSI (@_, HECTOPASCAL, KILOPASCAL) },
    &MEGAPASCAL        => sub { convertSI (@_, HECTOPASCAL, MEGAPASCAL) },
    &ATMOSPHERE        => sub { $_pascal2atmosphere->(convertSI (@_, HECTOPASCAL, PASCAL)) },
    &PSI               => sub { $_pascal2psi->(convertSI (@_, HECTOPASCAL, PASCAL)) },
    &INCHMERCURY       => sub { $_pascal2inchmercury->(convertSI (@_, HECTOPASCAL, PASCAL)) },
    &MILLIMETREMERCURY => sub { $_pascal2millimetremercury->(convertSI (@_, HECTOPASCAL, PASCAL)) },
    &INCHWATER         => sub { $_pascal2inchwater->(convertSI (@_, HECTOPASCAL, PASCAL)) },
    &CENTIMETREWATER   => sub { $_pascal2centimetrewater->(convertSI (@_, HECTOPASCAL, PASCAL)) }
  },
  &BAR => {
    &PASCAL            => sub { $_bar2pascal->(@_) },
    &HECTOPASCAL       => sub { convertSI ($_bar2pascal->(@_), PASCAL, HECTOPASCAL) },
    &KILOPASCAL        => sub { convertSI ($_bar2pascal->(@_), PASCAL, KILOPASCAL) },
    &MEGAPASCAL        => sub { convertSI ($_bar2pascal->(@_), PASCAL, MEGAPASCAL) },
    &ATMOSPHERE        => sub { $_pascal2atmosphere->($_bar2pascal->(@_)) },
    &PSI               => sub { $_pascal2psi->($_bar2pascal->(@_)) },
    &INCHMERCURY       => sub { $_pascal2inchmercury->($_bar2pascal->(@_)) },
    &MILLIMETREMERCURY => sub { $_pascal2millimetremercury->($_bar2pascal->(@_)) },
    &INCHWATER         => sub { $_pascal2inchwater->($_bar2pascal->(@_)) },
    &CENTIMETREWATER   => sub { $_pascal2centimetrewater->($_bar2pascal->(@_)) }
  },
  &ATMOSPHERE => {
    &PASCAL            => sub { $_atmosphere2pascal->(@_) },
    &HECTOPASCAL       => sub { convertSI ($_atmosphere2pascal->(@_), PASCAL, HECTOPASCAL) },
    &KILOPASCAL        => sub { convertSI ($_atmosphere2pascal->(@_), PASCAL, KILOPASCAL) },
    &MEGAPASCAL        => sub { convertSI ($_atmosphere2pascal->(@_), PASCAL, MEGAPASCAL) },
    &MILLIBAR          => sub { convertSI ($_atmosphere2pascal->(@_), PASCAL, HECTOPASCAL) },
    &BAR               => sub { $_pascal2bar->($_atmosphere2pascal->(@_)) },
    &PSI               => sub { $_pascal2psi->($_atmosphere2pascal->(@_)) },
    &INCHMERCURY       => sub { $_pascal2inchmercury->($_atmosphere2pascal->(@_)) },
    &MILLIMETREMERCURY => sub { $_pascal2millimetremercury->($_atmosphere2pascal->(@_)) },
    &INCHWATER         => sub { $_pascal2inchwater->($_atmosphere2pascal->(@_)) },
    &CENTIMETREWATER   => sub { $_pascal2centimetrewater->($_atmosphere2pascal->(@_)) }
  },
  &PSI => {
    &PASCAL            => sub { $_psi2pascal->(@_) },
    &HECTOPASCAL       => sub { convertSI ($_psi2pascal->(@_), PASCAL, HECTOPASCAL) },
    &KILOPASCAL        => sub { convertSI ($_psi2pascal->(@_), PASCAL, KILOPASCAL) },
    &MEGAPASCAL        => sub { convertSI ($_psi2pascal->(@_), PASCAL, MEGAPASCAL) },
    &MILLIBAR          => sub { convertSI ($_psi2pascal->(@_), PASCAL, HECTOPASCAL) },
    &BAR               => sub { $_pascal2bar->($_psi2pascal->(@_)) },
    &ATMOSPHERE        => sub { $_pascal2atmosphere->($_psi2pascal->(@_)) },
    &INCHMERCURY       => sub { $_pascal2inchmercury->($_psi2pascal->(@_)) },
    &MILLIMETREMERCURY => sub { $_pascal2millimetremercury->($_psi2pascal->(@_)) },
    &INCHWATER         => sub { $_pascal2inchwater->($_psi2pascal->(@_)) },
    &CENTIMETREWATER   => sub { $_pascal2centimetrewater->($_psi2pascal->(@_)) }
  },
  &INCHMERCURY => {
    &PASCAL            => sub { $_inchmercury2pascal->(@_) },
    &HECTOPASCAL       => sub { convertSI ($_inchmercury2pascal->(@_), PASCAL, HECTOPASCAL) },
    &KILOPASCAL        => sub { convertSI ($_inchmercury2pascal->(@_), PASCAL, KILOPASCAL) },
    &MEGAPASCAL        => sub { convertSI ($_inchmercury2pascal->(@_), PASCAL, MEGAPASCAL) },
    &MILLIBAR          => sub { convertSI ($_inchmercury2pascal->(@_), PASCAL, HECTOPASCAL) },
    &BAR               => sub { $_pascal2bar->($_inchmercury2pascal->(@_)) },
    &ATMOSPHERE        => sub { $_pascal2atmosphere->($_inchmercury2pascal->(@_)) },
    &PSI               => sub { $_pascal2psi->($_inchmercury2pascal->(@_)) },
    &MILLIMETREMERCURY => sub { $_pascal2millimetremercury->($_inchmercury2pascal->(@_)) },
    &INCHWATER         => sub { $_pascal2inchwater->($_inchmercury2pascal->(@_)) },
    &CENTIMETREWATER   => sub { $_pascal2centimetrewater->($_inchmercury2pascal->(@_)) }
  },
  &MILLIMETREMERCURY => {
    &PASCAL            => sub { $_millimetremercury2pascal->(@_) },
    &HECTOPASCAL       => sub { convertSI ($_millimetremercury2pascal->(@_), PASCAL, HECTOPASCAL) },
    &KILOPASCAL        => sub { convertSI ($_millimetremercury2pascal->(@_), PASCAL, KILOPASCAL) },
    &MEGAPASCAL        => sub { convertSI ($_millimetremercury2pascal->(@_), PASCAL, MEGAPASCAL) },
    &MILLIBAR          => sub { convertSI ($_millimetremercury2pascal->(@_), PASCAL, HECTOPASCAL) },
    &BAR               => sub { $_pascal2bar->($_millimetremercury2pascal->(@_)) },
    &ATMOSPHERE        => sub { $_pascal2atmosphere->($_millimetremercury2pascal->(@_)) },
    &PSI               => sub { $_pascal2psi->($_millimetremercury2pascal->(@_)) },
    &INCHMERCURY       => sub { $_pascal2inchmercury->($_millimetremercury2pascal->(@_)) },
    &INCHWATER         => sub { $_pascal2inchwater->($_millimetremercury2pascal->(@_)) },
    &CENTIMETREWATER   => sub { $_pascal2centimetrewater->($_millimetremercury2pascal->(@_)) }
  },
  &INCHWATER => {
    &PASCAL            => sub { $_inchwater2pascal->(@_) },
    &HECTOPASCAL       => sub { convertSI ($_inchwater2pascal->(@_), PASCAL, HECTOPASCAL) },
    &KILOPASCAL        => sub { convertSI ($_inchwater2pascal->(@_), PASCAL, KILOPASCAL) },
    &MEGAPASCAL        => sub { convertSI ($_inchwater2pascal->(@_), PASCAL, MEGAPASCAL) },
    &MILLIBAR          => sub { convertSI ($_inchwater2pascal->(@_), PASCAL, HECTOPASCAL) },
    &BAR               => sub { $_pascal2bar->($_inchwater2pascal->(@_)) },
    &ATMOSPHERE        => sub { $_pascal2atmosphere->($_inchwater2pascal->(@_)) },
    &PSI               => sub { $_pascal2psi->($_inchwater2pascal->(@_)) },
    &INCHMERCURY       => sub { $_pascal2inchmercury->($_inchwater2pascal->(@_)) },
    &MILLIMETREMERCURY => sub { $_pascal2millimetremercury->($_inchwater2pascal->(@_)) },
    &CENTIMETREWATER   => sub { $_pascal2centimetrewater->($_inchwater2pascal->(@_)) }
  },
  &CENTIMETREWATER => {
    &PASCAL            => sub { $_centimetrewater2pascal->(@_) },
    &HECTOPASCAL       => sub { convertSI ($_centimetrewater2pascal->(@_), PASCAL, HECTOPASCAL) },
    &KILOPASCAL        => sub { convertSI ($_centimetrewater2pascal->(@_), PASCAL, KILOPASCAL) },
    &MEGAPASCAL        => sub { convertSI ($_centimetrewater2pascal->(@_), PASCAL, MEGAPASCAL) },
    &MILLIBAR          => sub { convertSI ($_centimetrewater2pascal->(@_), PASCAL, HECTOPASCAL) },
    &BAR               => sub { $_pascal2bar->($_centimetrewater2pascal->(@_)) },
    &ATMOSPHERE        => sub { $_pascal2atmosphere->($_centimetrewater2pascal->(@_)) },
    &PSI               => sub { $_pascal2psi->($_centimetrewater2pascal->(@_)) },
    &INCHMERCURY       => sub { $_pascal2inchmercury->($_centimetrewater2pascal->(@_)) },
    &MILLIMETREMERCURY => sub { $_pascal2millimetremercury->($_centimetrewater2pascal->(@_)) },
    &INCHWATER         => sub { $_pascal2inchwater->($_centimetrewater2pascal->(@_)) }
  },
  # Power
  &MILLIWATT => {
    &HORSEPOWER => sub { $_watt2horsepower->(convertSI (@_, MILLIWATT, WATT)) },
    &BTUPERHOUR => sub { $_watt2btuperhour->(convertSI (@_, MILLIWATT, WATT)) }
  },
  &WATT => {
    &HORSEPOWER => sub { $_watt2horsepower->(@_) },
    &BTUPERHOUR => sub { $_watt2btuperhour->(@_) }
  },
  &KILOWATT => {
    &HORSEPOWER => sub { $_watt2horsepower->(convertSI (@_, KILOWATT, WATT)) },
    &BTUPERHOUR => sub { $_watt2btuperhour->(convertSI (@_, KILOWATT, WATT)) }
  },
  &MEGAWATT => {
    &HORSEPOWER => sub { $_watt2horsepower->(convertSI (@_, MEGAWATT, WATT)) },
    &BTUPERHOUR => sub { $_watt2btuperhour->(convertSI (@_, MEGAWATT, WATT)) }
  },
  &HORSEPOWER => {
    &MILLIWATT  => sub { convertSI ($_horsepower2watt->(@_), WATT, MILLIWATT) },
    &WATT       => sub { $_horsepower2watt->(@_) },
    &KILOWATT   => sub { convertSI ($_horsepower2watt->(@_), WATT, KILOWATT) },
    &MEGAWATT   => sub { convertSI ($_horsepower2watt->(@_), WATT, MEGAWATT) },
    &BTUPERHOUR => sub { $_watt2btuperhour->($_horsepower2watt->(@_)) }
  },
  &BTUPERHOUR => {
    &MILLIWATT  => sub { convertSI ($_btuperhour2watt->(@_), WATT, MILLIWATT) },
    &WATT       => sub { $_btuperhour2watt->(@_) },
    &KILOWATT   => sub { convertSI ($_btuperhour2watt->(@_), WATT, KILOWATT) },
    &MEGAWATT   => sub { convertSI ($_btuperhour2watt->(@_), WATT, MEGAWATT) },
    &HORSEPOWER => sub { $_watt2horsepower->($_btuperhour2watt->(@_)) }
  },
  # Energy
  # The helpers only scale, so a prefix carries through them: kJ / 3600 is kWh.
  &JOULE => {
    &WATTHOUR     => sub { $_joule2watthour->(@_) },
    &KILOWATTHOUR => sub { convertSI ($_joule2watthour->(@_), WATTHOUR, KILOWATTHOUR) },
    &CALORIE      => sub { $_joule2calorie->(@_) },
    &KILOCALORIE  => sub { convertSI ($_joule2calorie->(@_), CALORIE, KILOCALORIE) },
    &BTU          => sub { $_joule2btu->(@_) }
  },
  &KILOJOULE => {
    &WATTHOUR     => sub { convertSI ($_joule2watthour->(@_), KILOWATTHOUR, WATTHOUR) },
    &KILOWATTHOUR => sub { $_joule2watthour->(@_) },
    &CALORIE      => sub { convertSI ($_joule2calorie->(@_), KILOCALORIE, CALORIE) },
    &KILOCALORIE  => sub { $_joule2calorie->(@_) },
    &BTU          => sub { $_joule2btu->(convertSI (@_, KILOJOULE, JOULE)) }
  },
  &MEGAJOULE => {
    &WATTHOUR     => sub { $_joule2watthour->(convertSI (@_, MEGAJOULE, JOULE)) },
    &KILOWATTHOUR => sub { $_joule2watthour->(convertSI (@_, MEGAJOULE, KILOJOULE)) },
    &CALORIE      => sub { $_joule2calorie->(convertSI (@_, MEGAJOULE, JOULE)) },
    &KILOCALORIE  => sub { $_joule2calorie->(convertSI (@_, MEGAJOULE, KILOJOULE)) },
    &BTU          => sub { $_joule2btu->(convertSI (@_, MEGAJOULE, JOULE)) }
  },
  &WATTHOUR => {
    &JOULE        => sub { $_watthour2joule->(@_) },
    &KILOJOULE    => sub { convertSI ($_watthour2joule->(@_), JOULE, KILOJOULE) },
    &MEGAJOULE    => sub { convertSI ($_watthour2joule->(@_), JOULE, MEGAJOULE) },
    &CALORIE      => sub { $_joule2calorie->($_watthour2joule->(@_)) },
    &KILOCALORIE  => sub { convertSI ($_joule2calorie->($_watthour2joule->(@_)), CALORIE, KILOCALORIE) },
    &BTU          => sub { $_joule2btu->($_watthour2joule->(@_)) }
  },
  &KILOWATTHOUR => {
    &JOULE        => sub { convertSI ($_watthour2joule->(@_), KILOJOULE, JOULE) },
    &KILOJOULE    => sub { $_watthour2joule->(@_) },
    &MEGAJOULE    => sub { convertSI ($_watthour2joule->(@_), KILOJOULE, MEGAJOULE) },
    &CALORIE      => sub { convertSI ($_joule2calorie->($_watthour2joule->(@_)), KILOCALORIE, CALORIE) },
    &KILOCALORIE  => sub { $_joule2calorie->($_watthour2joule->(@_)) },
    &BTU          => sub { $_joule2btu->($_watthour2joule->(convertSI (@_, KILOWATTHOUR, WATTHOUR))) }
  },
  &CALORIE => {
    &JOULE        => sub { $_calorie2joule->(@_) },
    &KILOJOULE    => sub { convertSI ($_calorie2joule->(@_), JOULE, KILOJOULE) },
    &MEGAJOULE    => sub { convertSI ($_calorie2joule->(@_), JOULE, MEGAJOULE) },
    &WATTHOUR     => sub { $_joule2watthour->($_calorie2joule->(@_)) },
    &KILOWATTHOUR => sub { convertSI ($_joule2watthour->($_calorie2joule->(@_)), WATTHOUR, KILOWATTHOUR) },
    &BTU          => sub { $_joule2btu->($_calorie2joule->(@_)) }
  },
  &KILOCALORIE => {
    &JOULE        => sub { convertSI ($_calorie2joule->(@_), KILOJOULE, JOULE) },
    &KILOJOULE    => sub { $_calorie2joule->(@_) },
    &MEGAJOULE    => sub { convertSI ($_calorie2joule->(@_), KILOJOULE, MEGAJOULE) },
    &WATTHOUR     => sub { convertSI ($_joule2watthour->($_calorie2joule->(@_)), KILOWATTHOUR, WATTHOUR) },
    &KILOWATTHOUR => sub { $_joule2watthour->($_calorie2joule->(@_)) },
    &BTU          => sub { $_joule2btu->($_calorie2joule->(convertSI (@_, KILOCALORIE, CALORIE))) }
  },
  &BTU => {
    &JOULE        => sub { $_btu2joule->(@_) },
    &KILOJOULE    => sub { convertSI ($_btu2joule->(@_), JOULE, KILOJOULE) },
    &MEGAJOULE    => sub { convertSI ($_btu2joule->(@_), JOULE, MEGAJOULE) },
    &WATTHOUR     => sub { $_joule2watthour->($_btu2joule->(@_)) },
    &KILOWATTHOUR => sub { convertSI ($_joule2watthour->($_btu2joule->(@_)), WATTHOUR, KILOWATTHOUR) },
    &CALORIE      => sub { $_joule2calorie->($_btu2joule->(@_)) },
    &KILOCALORIE  => sub { convertSI ($_joule2calorie->($_btu2joule->(@_)), CALORIE, KILOCALORIE) }
  },
  # Ratio
  &PERCENT => {
    &PARTSPERTHOUSAND => sub { $_partspermillion2partsperthousand->($_percent2partspermillion->(@_)) },
    &PARTSPERMILLION  => sub { $_percent2partspermillion->(@_) }
  },
  &PARTSPERTHOUSAND => {
    &PERCENT          => sub { $_partspermillion2percent->($_partsperthousand2partspermillion->(@_)) },
    &PARTSPERMILLION  => sub { $_partsperthousand2partspermillion->(@_) }
  },
  &PARTSPERMILLION => {
    &PERCENT          => sub { $_partspermillion2percent->(@_) },
    &PARTSPERTHOUSAND => sub { $_partspermillion2partsperthousand->(@_) }
  }
);

# Characters that Unicode has more than one of, and the ones used here.
my %LOOKALIKES = (
  "\x{00B5}" => 'μ',
  "\x{212A}" => 'K',
  "\x{2103}" => '°C',
  "\x{2109}" => '°F'
);
my $LOOKALIKE = join '', keys %LOOKALIKES;

## Public methods.

sub convert {
  my ($value, $unita, $unitb) = @_;
  $unita = $_normalizeUnit->($unita);
  $unitb = $_normalizeUnit->($unitb);
  return $value if ($unita eq $unitb);
  return $CONVERSION{$unita}{$unitb} ($value)
    if (defined $CONVERSION{$unita} && defined $CONVERSION{$unita}{$unitb});
  # Prefixes of the same SI unit need no table entry.
  my $result = eval { $_convertSI->($value, $unita, $unitb) };
  return $result if (defined $result);
  # Other prefixes go through the unit in the table (for example, dL through L).
  my $ta = $_tableUnit->($unita);
  my $tb = $_tableUnit->($unitb);
  if (defined $ta && defined $tb && defined $CONVERSION{$ta}{$tb}) {
    $value = $_convertSI->($value, $unita, $ta) if ($unita ne $ta);
    $value = $CONVERSION{$ta}{$tb} ($value);
    $value = $_convertSI->($value, $tb, $unitb) if ($unitb ne $tb);
    return $value;
  }
  # A quotient converts part by part (for example, L/min to gal/h), if no part
  # has an offset (as °C to °F does).
  my ($topa, $bottoma) = $unita =~ m{^(.+)/([^/]+)$};
  my ($topb, $bottomb) = $unitb =~ m{^(.+)/([^/]+)$};
  if (defined $topa && defined $topb) {
    my ($top, $topOffset) = eval { conversionFactors ($topa, $topb) };
    my ($bottom, $bottomOffset) =
      eval { conversionFactors ($bottoma, $bottomb) };
    return $value * $top / $bottom if (
      defined $top && defined $bottom && $topOffset == 0 && $bottomOffset == 0
    );
  }
  die "Invalid starting unit $unita" unless ($_isUnit->($unita));
  die "Invalid ending unit $unitb" unless ($_isUnit->($unitb));
  die "Cannot convert $unita to $unitb";
}

sub convertSI {
  my ($value, $unita, $unitb) = @_;
  return $_convertSI->(
    $value,
    $_normalizeUnit->($unita),
    $_normalizeUnit->($unitb)
  );
}

sub conversionFactors {
  my ($unita, $unitb) = @_;
  my $offset = convert (0, $unita, $unitb);
  return (convert (1, $unita, $unitb), 0) if ($offset == 0);
  # The scale is measured over a large step, so that rounding in the offset
  # doesn't spoil it: over a step of 1, °C to °F gives 1.7999999999999972.
  my $step = 1e6;
  return ((convert ($step, $unita, $unitb) - $offset) / $step, $offset);
}

## Private methods

# Replace the lookalike characters in a unit with the ones used here.
$_normalizeUnit = sub {
  my ($unit) = @_;
  $unit =~ s/([$LOOKALIKE])/$LOOKALIKES{$1}/g;
  # A u in place of the μ prefix (for example, uL), in each part of a quotient.
  my @parts = split m{/}, $unit, -1;
  for my $part (@parts) {
    next unless ($part =~ /^u(.+)/);
    my $micro = "μ$1";
    $part = $micro if (!$_isUnit->($part) && $_isUnit->($micro));
  }
  return join '/', @parts;
};

# Split an SI unit into its prefix, unit and power (for example, c, m and 3
# from cm³).
$_splitSI = sub {
  my ($si) = @_;
  my ($prefix, $unit, $exp) = $si =~ $SIUNIT or return;
  # Tonnes only take the larger prefixes, so ft, pt and qt aren't tonnes.
  return if ($unit eq TONNE && $SIPREFIX{$prefix} < 1);
  # The power, as a number (for example, -3 from ⁻³).
  $exp =~ tr/⁻⁰¹²³⁴⁵⁶⁷⁸⁹/-0123456789/;
  $exp = 1 if ($exp eq '');
  return ($prefix, $unit, $exp);
};

# Whether a unit is in the table, or is an SI unit.
$_isUnit = sub {
  my ($unit) = @_;
  return 1 if (defined $CONVERSION{$unit});
  if (my ($top, $bottom) = $unit =~ m{^(.+)/([^/]+)$}) {
    return $_isUnit->($top) && $_isUnit->($bottom);
  }
  my (undef, $si) = $_splitSI->($unit);
  return defined $si;
};

# Convert between prefixes of the same SI unit, given normalized units.
$_convertSI = sub {
  my ($value, $unita, $unitb) = @_;
  my ($pa, $ua, $ea) = $_splitSI->($unita);
  my ($pb, $ub, $eb) = $_splitSI->($unitb);
  die "Invalid SI unit $unita" unless (defined $ua);
  die "Invalid SI unit $unitb" unless (defined $ub);
  # Only the prefixes can be converted here, not one unit or power into another.
  die "Cannot convert $unita to $unitb" unless ($ua eq $ub && $ea == $eb);
  # The ratio of the prefixes, raised to the power of the unit (for example,
  # 100 ** 3 from m³ to cm³), applied to the value.
  my $ratio = 10 ** (log10 ($SIPREFIX{$pa}) - log10 ($SIPREFIX{$pb}));
  return $value * $ratio ** $ea;
};

# The unit in the table that a unit is, or is a prefix of (for example, L for
# dL, or m³ for dm³).
$_tableUnit = sub {
  my ($unit) = @_;
  return $unit if (defined $CONVERSION{$unit});
  my ($prefix) = $_splitSI->($unit);
  return unless (defined $prefix);
  my $base = substr $unit, length $prefix;
  return $base if (defined $CONVERSION{$base});
  return;
};

# Time conversions.

$_minute2second = sub { shift () * 60 };
$_second2minute = sub { shift () / 60 };

$_hour2second = sub { shift () * 3600 };
$_second2hour = sub { shift () / 3600 };

$_day2second = sub { shift () * 86400 };
$_second2day = sub { shift () / 86400 };

$_week2second = sub { shift () * 604800 };
$_second2week = sub { shift () / 604800 };

# A Julian year, 365.25 days.
$_year2second = sub { shift () * 31557600 };
$_second2year = sub { shift () / 31557600 };

# Temperature conversions.

$_rankine2kelvin = sub { shift () / 1.8 };
$_kelvin2rankine = sub { shift () * 1.8 };

$_celsius2kelvin = sub { shift () + 273.15 };
$_kelvin2celsius = sub { shift () - 273.15 };

$_fahrenheit2rankine = sub { shift () + 459.67 };
$_rankine2fahrenheit = sub { shift () - 459.67 };

$_celsius2fahrenheit = sub { shift () * 1.8 + 32 };
$_fahrenheit2celsius = sub { (shift () - 32) / 1.8 };

# Length conversions.

$_inch2metre = sub { shift () * 0.0254 };
$_metre2inch = sub { shift () / 0.0254 };

$_inch2foot = sub { shift () / 12 };
$_foot2inch = sub { shift () * 12 };

$_inch2yard = sub { shift () / 36 };
$_yard2inch = sub { shift () * 36 };

$_inch2mile = sub { shift () / 63360 };
$_mile2inch = sub { shift () * 63360 };

# Area conversions.

$_squaremetre2squareinch = sub { shift () / 0.0254 ** 2 };
$_squareinch2squaremetre = sub { shift () * 0.0254 ** 2 };

$_hectare2squaremetre = sub { shift () * 10000 };
$_squaremetre2hectare = sub { shift () / 10000 };

$_squaremile2squareinch = sub { shift () * 4014489600 };
$_squareinch2squaremile = sub { shift () / 4014489600 };

# 43560 ft².
$_acre2squareinch = sub { shift () * 6272640 };
$_squareinch2acre = sub { shift () / 6272640 };

$_squareyard2squareinch = sub { shift () * 1296 };
$_squareinch2squareyard = sub { shift () / 1296 };

$_squarefoot2squareinch = sub { shift () * 144 };
$_squareinch2squarefoot = sub { shift () / 144 };

# Volume conversions.

$_cubicmetre2cubicinch = sub { shift () / 0.0254 ** 3 };
$_cubicinch2cubicmetre = sub { shift () * 0.0254 ** 3 };

$_cubicyard2cubicinch = sub { shift () * 46656 };
$_cubicinch2cubicyard = sub { shift () / 46656 };

$_cubicfoot2cubicinch = sub { shift () * 1728 };
$_cubicinch2cubicfoot = sub { shift () / 1728 };

$_gallon2cubicinch = sub { shift () * 231 };
$_cubicinch2gallon = sub { shift () / 231 };

$_quart2cubicinch = sub { shift () * 57.75 };
$_cubicinch2quart = sub { shift () / 57.75 };

$_pint2cubicinch = sub { shift () * 28.875 };
$_cubicinch2pint = sub { shift () / 28.875 };

$_cup2cubicinch = sub { shift () * 14.4375 };
$_cubicinch2cup = sub { shift () / 14.4375 };

$_fluidounce2cubicinch = sub { shift () * 1.8046875 };
$_cubicinch2fluidounce = sub { shift () / 1.8046875 };

$_tablespoon2cubicinch = sub { shift () * 0.90234375 };
$_cubicinch2tablespoon = sub { shift () / 0.90234375 };

$_teaspoon2cubicinch = sub { shift () * 0.30078125 };
$_cubicinch2teaspoon = sub { shift () / 0.30078125 };

# Mass (weight) conversions.

$_ounce2gram = sub { shift () * 28.349523125 };
$_gram2ounce = sub { shift () / 28.349523125 };

$_pound2ounce = sub { shift () * 16 };
$_ounce2pound = sub { shift () / 16 };

$_ton2ounce = sub { shift () * 32000 };
$_ounce2ton = sub { shift () / 32000 };

# Illuminance conversions.

# A lumen per square foot, and a square foot is 0.09290304 m².
$_footcandle2lux = sub { shift () / 0.09290304 };
$_lux2footcandle = sub { shift () * 0.09290304 };

# Pressure conversions.

$_bar2pascal = sub { shift () * 100000 };
$_pascal2bar = sub { shift () / 100000 };

$_atmosphere2pascal = sub { shift () * 101325 };
$_pascal2atmosphere = sub { shift () / 101325 };

# A pound-force per square inch: 0.45359237 kg × 9.80665 m/s² / (0.0254 m)².
$_psi2pascal = sub { shift () * 6894.757293168361 };
$_pascal2psi = sub { shift () / 6894.757293168361 };

# Conventional mercury (13595.1 kg/m³) and water (1000 kg/m³) columns.
$_inchmercury2pascal = sub { shift () * 3386.388640341 };
$_pascal2inchmercury = sub { shift () / 3386.388640341 };

$_millimetremercury2pascal = sub { shift () * 133.322387415 };
$_pascal2millimetremercury = sub { shift () / 133.322387415 };

$_inchwater2pascal = sub { shift () * 249.08891 };
$_pascal2inchwater = sub { shift () / 249.08891 };

$_centimetrewater2pascal = sub { shift () * 98.0665 };
$_pascal2centimetrewater = sub { shift () / 98.0665 };

# Power conversions.

# 550 ft·lbf/s.
$_horsepower2watt = sub { shift () * 745.69987158227022 };
$_watt2horsepower = sub { shift () / 745.69987158227022 };

$_btuperhour2watt = sub { shift () * 1055.05585262 / 3600 };
$_watt2btuperhour = sub { shift () * 3600 / 1055.05585262 };

# Energy conversions.

$_watthour2joule = sub { shift () * 3600 };
$_joule2watthour = sub { shift () / 3600 };

$_calorie2joule = sub { shift () * 4.184 };
$_joule2calorie = sub { shift () / 4.184 };

$_btu2joule = sub { shift () * 1055.05585262 };
$_joule2btu = sub { shift () / 1055.05585262 };

# Ratio conversions.

$_percent2partspermillion = sub { shift () * 10000 };
$_partspermillion2percent = sub { shift () / 10000 };

$_partsperthousand2partspermillion = sub { shift () * 1000 };
$_partspermillion2partsperthousand = sub { shift () / 1000 };

1;