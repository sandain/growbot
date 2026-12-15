# growbot
Environmental monitoring web app for gardens, greenhouses, and fish tanks. Using a
Raspberry Pi with Bosch and Atlas Scientific I2C sensors and Atlas Scientific
peristaltic dosing pumps, a garden, greenhouse, or fish tank can be monitored from
any web-capable device. Control of dosing pumps and PWM controlled fans is
planned.

This project is in the early stages of development. The hardware drivers are
mostly complete, and the web interface can show sensor data, but can't yet
change settings or control devices.

## Current state
* Drivers
    - Bosch BMP280/BME280 temperature, pressure, and humidity sensors.
    - Atlas Scientific EZO devices: temperature (RTD), pH, electrical
      conductivity, oxidation-reduction potential, dissolved oxygen, peristaltic
      pumps, carbon dioxide, oxygen, humidity, pressure, flow, and color (RGB).
    - CPU temperature, through [lm-sensors](https://github.com/lm-sensors/lm-sensors)
      3.6.0 or later.
* Device manager
    - Measures each configured device on a schedule, saves the readings to
      daily data files, and draws history and gauge plots as SVG images.
    - Supported device types: `EZO_RTD`, `EZO_PH`, `EZO_EC`, `EZO_ORP`,
      `EZO_DO`, `EZO_CO2`, `EZO_O2`, `EZO_HUM`, `EZO_PRS`, `EZO_FLO`,
      `EZO_RGB`, `EZO_PMP`, `EZO_PMPL`, `BME280`, `BMP280`, and `CPU`.
* Web interface
    - A dashboard, and a page for each device with its current and historical
      readings. Only the measurements in a device's latest reading are shown,
      so an output turned off on an Atlas Scientific device isn't.
    - Each device's readings are also available as JSON, SVG plots, or text.
      The history as JSON or text covers the last day, or up to 31 days with
      `?days=`, for example `/device/<name>/history/<type>.json?days=7`.
* Unit conversion
    - `UnitConversion` converts between SI and US customary units. Each
      measurement is shown in its display unit, which can be chosen in
      `config.json` (see [Measurement settings](#measurement-settings)).

## Running
GrowBot needs Perl 5.14 or later, and these Perl modules:
[Mojolicious](https://metacpan.org/pod/Mojolicious),
[DateTime](https://metacpan.org/pod/DateTime),
[DateTime::Format::ISO8601](https://metacpan.org/pod/DateTime::Format::ISO8601),
and [Device::I2C](https://metacpan.org/pod/Device::I2C).

The devices to monitor are listed in `config.json`, in the directory GrowBot
runs from.

There are two programs, which run side by side:
* `growbot` runs the device manager: it measures the devices, and writes the
  data files and plots.
* `growbot-mojo` runs the web interface, which shows the data files and plots
  that `growbot` writes. For example, `./growbot-mojo daemon` serves the web
  interface at the address given by `Listen` in `config.json`: a URL, or a
  list of them, such as `"Listen": "http://*:3000"`. The default is
  `http://*:8080`, on port 8080. The `daemon` command also measures the
  devices, so don't run it while `growbot` is running.

`sudo make install` creates a `growbot` user, installs GrowBot in
`/opt/growbot`, installs the `growbot.service` and `growbot-mojo.service`
systemd units, and enables `growbot.service`. The web interface's
`growbot-mojo.service` isn't enabled, so start it with
`sudo systemctl enable --now growbot-mojo.service`. `sudo make update` installs
a newer copy of the code.

## Measurement settings
Each device in `config.json` may have a `Measurements` object, keyed by
measurement type, to change how that measurement is shown:

```json
"Air": {
  "Type": "BME280",
  "Name": "Greenhouse air",
  "Options": ["/dev/i2c-1", "0x77"],
  "Measurements": {
    "temperature": {
      "Unit": "°F",
      "Format": "%.1f",
      "Minimum": 32,
      "Maximum": 122,
      "WarningMinimum": 59,
      "WarningMaximum": 70,
      "ErrorMinimum": 50,
      "ErrorMaximum": 86
    },
    "pressure": { "Unit": "inHg", "Format": "%.2f" }
  }
}
```

Every setting is optional:
* `Name`: the name shown for the measurement.
* `Unit`: the display unit. The data files keep the unit the device
  reported, and each reading is converted when it is shown: on the gauge,
  the history plot, the pages, and in the JSON and text. So the unit can be
  changed at any time, without changing the data.
* `Format`: the format of the value on the gauge and the pages, a `sprintf`
  format with one conversion, such as `%.1f`.
* `Minimum` and `Maximum`: the range of the gauge and the history plot. When
  `Unit` is changed, the default range is converted into it.
* `WarningMinimum`, `WarningMaximum`, `ErrorMinimum`, and `ErrorMaximum`:
  the limits shown on the gauge and the history plot, which rules can watch.

Numbers given here are in the chosen unit. A setting that can't be used,
such as a unit the default unit can't be converted to, gives a warning when
GrowBot starts, and the default is kept. If `Unit` is refused, so are the
limits given with it. So are unknown settings, and measurement types the
device doesn't have.

The measurement types, and the units each can be shown in. Any other prefix
of an SI unit also works, such as kPa or mV.

| Device types | Measurement type | Default unit | Can be shown in |
|---|---|---|---|
| `EZO_RTD`, `EZO_CO2`, `EZO_HUM`, `BME280`, `BMP280`, `CPU` | `temperature` | °C | K, °F, °R |
| `EZO_PH` | `ph` | none | |
| `EZO_EC` | `conductivity` | μS/cm | mS/cm, dS/m, S/m |
| `EZO_EC` | `total_dissolved_solids` | ppm | ppt, % |
| `EZO_EC` | `salinity` | PSU | |
| `EZO_EC` | `specific_gravity` | none | |
| `EZO_ORP` | `oxidation_reduction_potential` | mV | μV, V |
| `EZO_DO` | `dissolved_oxygen` | mg/L | any mass per volume, such as g/L or mg/gal |
| `EZO_DO` | `saturation` | % | ppt, ppm |
| `EZO_CO2` | `carbon_dioxide` | ppm | ppt, % |
| `EZO_O2` | `oxygen` | ppt | ppm, % |
| `EZO_O2` | `percent` | % | ppt, ppm |
| `EZO_HUM` | `dew_point` | °C | K, °F, °R |
| `EZO_PRS` | `pressure` | psi | Pa, hPa, kPa, mbar, bar, atm, inHg, mmHg, inH₂O, cmH₂O |
| `EZO_FLO` | `total_volume` | L | any volume, such as mL, gal, or m³ |
| `EZO_FLO` | `flow_rate` | L/min | any volume per time, such as L/h, gal/min, or m³/h |
| `EZO_RGB` | `red`, `green`, `blue` | none | |
| `EZO_RGB` | `lux` | lx | fc |
| `EZO_RGB` | `cie_x`, `cie_y`, `cie_luminance` | none | |
| `EZO_RGB` | `color_match` | none | |
| `EZO_HUM`, `BME280` | `humidity` | % | ppt, ppm |
| `BME280`, `BMP280` | `pressure` | hPa | Pa, kPa, mbar, bar, atm, psi, inHg, mmHg, inH₂O, cmH₂O |

## Rules
`Rules`, beside `Devices` in `config.json`, lists what to do when a reading
passes one of a measurement's limits. GrowBot reads and checks the rules,
but doesn't act on them yet.

```json
"Rules": [
  {
    "Device": "pH_1",
    "Measurement": "ph",
    "Limit": "WarningMinimum",
    "Responses": [
      { "Action": "EmailAdmin", "Delay": 60 },
      { "Action": "Dispense", "Device": "Pump_2", "Value": 10, "Delay": 60 }
    ]
  }
]
```

* `Device` and `Measurement`: the measurement to watch.
* `Limit`: the limit, by name: `Minimum`, `Maximum`, `WarningMinimum`,
  `WarningMaximum`, `ErrorMinimum`, or `ErrorMaximum`. Its value comes from
  the measurement's settings. A rule on a minimum fires below it, and one on
  a maximum above it.
* `Hysteresis` (optional): how far back past the limit the reading must
  return, in the display unit, before the rule can fire again.
* `MinimumInterval` (optional): the shortest time between two firings, in
  seconds.
* `Responses`: what to do. `EmailAdmin` emails `AdminEmail`. `Dispense`
  doses `Value` mL from the pump `Device`. `Delay` (optional) is how long, in
  seconds, the reading must stay past the limit before the response runs.

A rule or response that can't be used, such as one naming a device that
isn't configured, gives a warning when GrowBot starts, and is left out.
