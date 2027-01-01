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

# The conversions between units. Filled in below.
my %CONVERSION;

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

## Conversion table.

# Only the single steps. The rest are added below.
%CONVERSION = (
  # Time
  &SECOND => {
    &MINUTE      => $_second2minute,
    &HOUR        => $_second2hour,
    &DAY         => $_second2day,
    &WEEK        => $_second2week,
    &YEAR        => $_second2year
  },
  &MINUTE => {
    &SECOND => $_minute2second
  },
  &HOUR => {
    &SECOND => $_hour2second
  },
  &DAY => {
    &SECOND => $_day2second
  },
  &WEEK => {
    &SECOND => $_week2second
  },
  &YEAR => {
    &SECOND => $_year2second
  },
  # Temperature
  &CELSIUS => {
    &FAHRENHEIT => $_celsius2fahrenheit,
    &KELVIN     => $_celsius2kelvin
  },
  &FAHRENHEIT => {
    &CELSIUS    => $_fahrenheit2celsius,
    &RANKINE    => $_fahrenheit2rankine
  },
  &KELVIN => {
    &CELSIUS    => $_kelvin2celsius,
    &RANKINE    => $_kelvin2rankine
  },
  &RANKINE => {
    &FAHRENHEIT => $_rankine2fahrenheit,
    &KELVIN     => $_rankine2kelvin
  },
  # Distance
  &METRE => {
    &INCH => $_metre2inch
  },
  &INCH => {
    &METRE      => $_inch2metre,
    &FOOT       => $_inch2foot,
    &YARD       => $_inch2yard,
    &MILE       => $_inch2mile
  },
  &FOOT => {
    &INCH => $_foot2inch
  },
  &YARD => {
    &INCH => $_yard2inch
  },
  &MILE => {
    &INCH => $_mile2inch
  },
  # Area
  &HECTARE => {
    &SQUAREMETRE => $_hectare2squaremetre
  },
  &SQUAREMETRE => {
    &HECTARE          => $_squaremetre2hectare,
    &SQUAREINCH       => $_squaremetre2squareinch
  },
  &SQUAREMILE => {
    &SQUAREINCH => $_squaremile2squareinch
  },
  &ACRE => {
    &SQUAREINCH => $_acre2squareinch
  },
  &SQUAREYARD => {
    &SQUAREINCH => $_squareyard2squareinch
  },
  &SQUAREFOOT => {
    &SQUAREINCH => $_squarefoot2squareinch
  },
  &SQUAREINCH => {
    &SQUAREMETRE      => $_squareinch2squaremetre,
    &SQUAREMILE       => $_squareinch2squaremile,
    &ACRE             => $_squareinch2acre,
    &SQUAREYARD       => $_squareinch2squareyard,
    &SQUAREFOOT       => $_squareinch2squarefoot
  },
  # Volume
  # Equivalent units, used in place of each other: kL = m³.
  &CUBICMETRE => {
    &LITRE           => sub { convertSI (@_, KILOLITRE, LITRE) },
    &CUBICINCH       => $_cubicmetre2cubicinch
  },
  &LITRE => {
    &CUBICMETRE => sub { convertSI (@_, LITRE, KILOLITRE) }
  },
  &CUBICYARD => {
    &CUBICINCH => $_cubicyard2cubicinch
  },
  &CUBICFOOT=> {
    &CUBICINCH => $_cubicfoot2cubicinch
  },
  &CUBICINCH => {
    &CUBICMETRE      => $_cubicinch2cubicmetre,
    &CUBICYARD       => $_cubicinch2cubicyard,
    &CUBICFOOT       => $_cubicinch2cubicfoot,
    &GALLON          => $_cubicinch2gallon,
    &QUART           => $_cubicinch2quart,
    &PINT            => $_cubicinch2pint,
    &CUP             => $_cubicinch2cup,
    &FLUIDOUNCE      => $_cubicinch2fluidounce,
    &TABLESPOON      => $_cubicinch2tablespoon,
    &TEASPOON        => $_cubicinch2teaspoon
  },
  &GALLON => {
    &CUBICINCH => $_gallon2cubicinch
  },
  &QUART => {
    &CUBICINCH => $_quart2cubicinch
  },
  &PINT => {
    &CUBICINCH => $_pint2cubicinch
  },
  &CUP => {
    &CUBICINCH => $_cup2cubicinch
  },
  &FLUIDOUNCE => {
    &CUBICINCH => $_fluidounce2cubicinch
  },
  &TABLESPOON => {
    &CUBICINCH => $_tablespoon2cubicinch
  },
  &TEASPOON => {
    &CUBICINCH => $_teaspoon2cubicinch
  },
  # Mass
  # Equivalent units, used in place of each other: Mg = t.
  &TONNE => {
    &GRAM => sub { convertSI (@_, MEGAGRAM, GRAM) }
  },
  &GRAM => {
    &TONNE           => sub { convertSI (@_, GRAM, MEGAGRAM) },
    &OUNCE           => $_gram2ounce
  },
  &TON => {
    &OUNCE => $_ton2ounce
  },
  &POUND => {
    &OUNCE => $_pound2ounce
  },
  &OUNCE => {
    &GRAM            => $_ounce2gram,
    &TON             => $_ounce2ton,
    &POUND           => $_ounce2pound
  },
  # Illuminance
  &LUX => {
    &FOOTCANDLE => $_lux2footcandle
  },
  &FOOTCANDLE => {
    &LUX => $_footcandle2lux
  },
  # Pressure
  &PASCAL => {
    &BAR               => $_pascal2bar,
    &ATMOSPHERE        => $_pascal2atmosphere,
    &PSI               => $_pascal2psi,
    &INCHMERCURY       => $_pascal2inchmercury,
    &MILLIMETREMERCURY => $_pascal2millimetremercury,
    &INCHWATER         => $_pascal2inchwater,
    &CENTIMETREWATER   => $_pascal2centimetrewater
  },
  &BAR => {
    &PASCAL => $_bar2pascal
  },
  &ATMOSPHERE => {
    &PASCAL => $_atmosphere2pascal
  },
  &PSI => {
    &PASCAL => $_psi2pascal
  },
  &INCHMERCURY => {
    &PASCAL => $_inchmercury2pascal
  },
  &MILLIMETREMERCURY => {
    &PASCAL => $_millimetremercury2pascal
  },
  &INCHWATER => {
    &PASCAL => $_inchwater2pascal
  },
  &CENTIMETREWATER => {
    &PASCAL => $_centimetrewater2pascal
  },
  # Power
  &WATT => {
    &HORSEPOWER => $_watt2horsepower,
    &BTUPERHOUR => $_watt2btuperhour
  },
  &HORSEPOWER => {
    &WATT => $_horsepower2watt
  },
  &BTUPERHOUR => {
    &WATT => $_btuperhour2watt
  },
  # Energy
  &JOULE => {
    &WATTHOUR     => $_joule2watthour,
    &CALORIE      => $_joule2calorie,
    &BTU          => $_joule2btu
  },
  &WATTHOUR => {
    &JOULE => $_watthour2joule
  },
  &CALORIE => {
    &JOULE => $_calorie2joule
  },
  &BTU => {
    &JOULE => $_btu2joule
  },
  # Ratio
  &PERCENT => {
    &PARTSPERMILLION => $_percent2partspermillion
  },
  &PARTSPERTHOUSAND => {
    &PARTSPERMILLION => $_partsperthousand2partspermillion
  },
  &PARTSPERMILLION => {
    &PERCENT          => $_partspermillion2percent,
    &PARTSPERTHOUSAND => $_partspermillion2partsperthousand
  }
);

# Add the conversions that take more than one step (for example, mmHg to Pa to
# atm), so that each is a single lookup.
foreach my $base (sort keys %CONVERSION) {
  my @units = sort keys %{$CONVERSION{$base}};
  foreach my $from (@units) {
    foreach my $to (@units) {
      next if ($from eq $to || defined $CONVERSION{$from}{$to});
      my $first = $CONVERSION{$from}{$base};
      my $second = $CONVERSION{$base}{$to};
      $CONVERSION{$from}{$to} = sub { $second->($first->(@_)) };
    }
  }
}

1;
