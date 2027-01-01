# growbot
Environmental monitoring web app for gardens, greenhouses, and fish tanks. Using
a Raspberry Pi with Bosch and Atlas Scientific I2C sensors and Atlas Scientific
peristaltic dosing pumps, a garden, greenhouse, or fish tank can be monitored
from any web-capable device, and the dosing pumps controlled from it. Control of
PWM controlled fans is planned.

This project is in the early stages of development. The hardware drivers are
mostly complete, and the web interface can show sensor data, dose from the
pumps, calibrate the devices, and change their configuration. GrowBot can
also dose, or email the administrator, when a reading passes a limit.

## Current state
* Drivers
    - Bosch BMP280/BME280 temperature, pressure, and humidity sensors.
    - Atlas Scientific EZO devices: temperature (RTD), pH, electrical
      conductivity, oxidation-reduction potential, dissolved oxygen, peristaltic
      pumps, carbon dioxide, oxygen, humidity, pressure, flow, and color (RGB).
    - CPU temperature, through
      [lm-sensors](https://github.com/lm-sensors/lm-sensors) 3.6.0 or later.
    - USB cameras through
      [v4l-utils](https://linuxtv.org/wiki/index.php/V4l-utils).
* Device manager
    - Measures each configured device on a schedule, saves the readings to
      daily data files, and draws history and gauge plots as SVG images.
    - Takes a picture with each configured camera every 10 minutes (see
      [Cameras](#cameras)).
    - Supported device types: `EZO_RTD`, `EZO_PH`, `EZO_EC`, `EZO_ORP`,
      `EZO_DO`, `EZO_CO2`, `EZO_O2`, `EZO_HUM`, `EZO_PRS`, `EZO_FLO`,
      `EZO_RGB`, `EZO_PMP`, `EZO_PMPL`, `BME280`, `BMP280`, `CPU`, and
      `V4L2` cameras.
* Web interface
    - A dashboard, and a page for each device with its current and historical
      readings. Only the measurements in a device's latest reading are shown,
      so an output turned off on an Atlas Scientific device isn't.
    - Each device's readings are also available as JSON, SVG plots, or text.
      The history as JSON or text covers the last day, or up to 31 days with
      `?days=`, for example `/device/<name>/history/<type>.json?days=7`.
    - A calibration page for operators, which leads through a device's
      calibration points with a live reading. Readings aren't saved while a
      device is being calibrated. Before each change, the calibration is
      backed up, and an operator can restore a backup.
    - A dosing page for operators, which dispenses a volume, a volume over a
      time, or a rate for a time, once the operator confirms it, within the
      pump's limits (see [Dose limits](#dose-limits)). It pauses and stops a
      dose, calibrates the pump from the volume a dose dispensed, and shows
      the pump's state, its calibration, and what it has dosed in the last 24
      hours.
    - A rules page for operators, which lists the [rules](#rules) and their
      state, and turns their responses off and on.
    - A configuration page for admins, which changes GrowBot's name, the
      administrator's email, the time zone, the data folder, the URLs it
      listens on, whether logging in needs HTTPS, the trusted proxies, the
      [rules](#rules) and whether they respond, and the devices in
      `config.json`: it adds and
      removes devices, and sets each one's type, name, options, measurement
      settings, dashboard, limits, and flow meter (see
      [Flow meters](#flow-meters)). Saving checks the settings and devices as
      GrowBot does when it starts, and saves nothing if anything would be
      ignored. The settings apply at once, and saving asks first if they
      would log the admin out; only the URLs wait until the service is
      restarted. Saving restarts the
      devices that changed, or every device if the time zone or the data
      folder did, and starts and stops the others that
      were added or removed, without restarting GrowBot. The data is moved to
      a new data folder, which must be empty or not exist yet. It refuses to
      stop a
      pump with a dose running or paused, or a device being calibrated. The
      previous file is kept as `config.json.bak`, and the new one is written
      with its keys sorted, so any other layout it had is lost. A new device
      gets a key made from its type and a number, such as `EZO_PH_01`.
* Rules
    - When a reading passes one of its measurement's limits, GrowBot doses
      from a pump, within the pump's limits, or emails the administrator, as
      `config.json` says (see [Rules](#rules)).
* Unit conversion
    - `UnitConversion` converts between SI and US customary units. Each
      measurement is shown in its display unit, which can be chosen in
      `config.json` (see [Measurement settings](#measurement-settings)).
* Users
    - The users of the web interface, and their roles, are kept in
      `users.json`, and added with `growbot adduser` (see [Users](#users)).
      Users log in at `/login`. Viewing needs no login, unless an admin
      requires one.

## Running
GrowBot needs Perl 5.16 or later, and these Perl modules:
[Mojolicious](https://metacpan.org/pod/Mojolicious),
[DateTime](https://metacpan.org/pod/DateTime),
[DateTime::Format::ISO8601](https://metacpan.org/pod/DateTime::Format::ISO8601),
and [Device::I2C](https://metacpan.org/pod/Device::I2C).

The devices to monitor are listed in `config.json`, in the directory of the
`growbot` script.

`./growbot` measures the devices, writes the data files and plots, and serves
the web interface at the address given by `Listen` in `config.json`: a URL,
or a list of them, such as `"Listen": "http://*:3000"`. The default is
`http://*:8080`, on port 8080. It runs the Mojolicious `daemon` command, so
`./growbot daemon -l http://*:3000` also works. Other commands, such as
`./growbot routes`, don't measure the devices.

`sudo make install` creates a `growbot` user, installs GrowBot in
`/opt/growbot`, and installs and enables the `growbot.service` systemd unit.
`sudo make update` installs a newer copy of the code; then run
`sudo systemctl restart growbot` to use it.

## Users
The users of the web interface are kept in `users.json`, beside
`config.json`. Each user has one of three roles, each including the ones
before it:
* `viewer`: can view the readings and the cameras' pictures.
* `operator`: can also dose, calibrate, see the rules, and turn their
  responses off and on.
* `admin`: can also change the configuration.

The pages that show the readings need the viewer role, and calibrating and
dosing need the operator role: an operator's device page links to the
device's calibration page, or a pump's dosing page. The rules page needs it
too, and an operator's navigation bar links to it. Changing the
configuration needs the admin role: an admin's navigation bar links to the
configuration page.

`growbot adduser NAME ROLE` adds a user, or changes the role and password of
a user that exists. It asks for the password twice, without showing it, and
refuses one shorter than 12 characters. A name is 1 to 32 letters, digits,
dots, dashes, or underscores. Only the account GrowBot runs as can read
`users.json`, so run the command as that account; it refuses to run as root:

```
sudo -u growbot /opt/growbot/growbot adduser jason admin
```

To remove a user, delete their line from `users.json`.

Anyone who isn't logged in is the user `anonymous`, which has no password and
can be no more than a viewer. Without `users.json`, `anonymous` is a viewer,
so anyone can view the readings, and the first `growbot adduser` writes that
entry into the new file. To require a login for viewing, delete the
`anonymous` line; `growbot adduser anonymous viewer` puts it back.

Only a hash of each password is kept, made with yescrypt by the system's
`crypt` library (libxcrypt, which Debian and Raspberry Pi OS have used since
bullseye). Changes to `users.json` apply without a restart. A user that can't
be used, such as one with an unknown role, is left out with a warning, and a
`users.json` that can't be read gives nobody access.

### Logging in
Users log in at `/login`, which the menu bar links to. When viewing needs a
login, the pages send visitors there, and the JSON, text, and plots answer
401. A login lasts an hour after the last request. Setting a user's password
again, or removing the user, logs them out everywhere.

After five failed logins from one address, each further try must wait: a
minute, then two, four, and so on, up to an hour. Failures are forgotten an
hour after the last one, or after a login that succeeds.

Each login, failed login, and logout, each dose, pause, stop, and
calibration, and each save of the configuration, is written to `control.log`
in the data folder, one to a line: the time, the client's address, the user,
the action, and the result, separated by tabs. What the rules do is written
there too, with no address, the user `rules`, and the action `rule` (see
[Rules](#rules)). It is also written to GrowBot's log. A failed login with a
name that isn't a user's is written as `unknown`, in case a password was
typed there.

The login is kept in a cookie, signed with a secret in the file `secrets`,
beside `config.json`. GrowBot makes the file the first time it starts, and
only the account GrowBot runs as can read it. Deleting it, then restarting
GrowBot, logs everyone out.

### HTTPS
Passwords and the login cookie should travel over HTTPS. GrowBot can serve
HTTPS itself, or sit behind a reverse proxy that does.

To serve HTTPS itself, give `Listen` an `https` URL with the certificate and
its key:

```json
"Listen": "https://*:8443?cert=/etc/growbot/cert.pem&key=/etc/growbot/key.pem"
```

The account GrowBot runs as must be able to read both files, and GrowBot must
be restarted after the certificate is renewed. This needs the Perl module
[IO::Socket::SSL](https://metacpan.org/pod/IO::Socket::SSL) 2.009 or later.

Behind a reverse proxy, list the proxy's address in `TrustedProxies` in
`config.json`: an address, a network such as `"192.168.1.0/24"`, or a list of
them. GrowBot then takes the visitor's address from the proxy's
`X-Forwarded-For` header, for the control log and for slowing down failed
logins, and learns from its `X-Forwarded-Proto` header whether the visitor
used HTTPS. Both headers are ignored in a request from any other address. For
Apache, add this beside the `ProxyPass` line:

```
RequestHeader set X-Forwarded-Proto "https"
```

On another machine, the proxy reaches GrowBot over the network, so between
the two, the password travels as the proxy sends it: over plain HTTP, unless
GrowBot serves HTTPS too and the proxy uses it.

The login cookie of a visitor who used HTTPS is marked secure, so their
browser never sends it over plain HTTP.

Logging in needs HTTPS: over plain HTTP, the login page says so in place of
the form, a login is refused before the password is checked, and nobody is
logged in. Viewing without a login still works. Behind a reverse proxy, this
needs `TrustedProxies` and the `X-Forwarded-Proto` header, or every request
looks like plain HTTP. To allow logging in over plain HTTP, such as on a
network where nobody can listen, set `"RequireHTTPS": false` in
`config.json`.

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
| `EZO_RTD`, `EZO_CO2`, `EZO_HUM` | `temperature` | °C | K, °F, °R |
| `BME280`, `BMP280`, `CPU` | `temperature` | °C | K, °F, °R |
| `EZO_PH` | `ph` | none | |
| `EZO_EC` | `conductivity` | μS/cm | mS/cm, dS/m, S/m |
| `EZO_EC` | `total_dissolved_solids` | ppm | ppt, % |
| `EZO_EC` | `salinity` | PSU | |
| `EZO_EC` | `specific_gravity` | none | |
| `EZO_ORP` | `oxidation_reduction_potential` | mV | μV, V |
| `EZO_DO` | `dissolved_oxygen` | mg/L | any mass per volume |
| `EZO_DO` | `saturation` | % | ppt, ppm |
| `EZO_CO2` | `carbon_dioxide` | ppm | ppt, % |
| `EZO_O2` | `oxygen` | ppt | ppm, % |
| `EZO_O2` | `percent` | % | ppt, ppm |
| `EZO_HUM` | `dew_point` | °C | K, °F, °R |
| `EZO_PRS` | `pressure` | psi | any pressure |
| `EZO_FLO` | `total_volume` | L | any volume |
| `EZO_FLO` | `flow_rate` | L/min | any volume per time |
| `EZO_PMP`, `EZO_PMPL` | `volume`, `total_volume` | mL | any volume |
| `EZO_PMP`, `EZO_PMPL` | `absolute_total_volume` | mL | any volume |
| `EZO_RGB` | `red`, `green`, `blue` | none | |
| `EZO_RGB` | `lux` | lx | fc |
| `EZO_RGB` | `cie_x`, `cie_y`, `cie_luminance` | none | |
| `EZO_RGB` | `color_match` | none | |
| `EZO_HUM`, `BME280` | `humidity` | % | ppt, ppm |
| `BME280`, `BMP280` | `pressure` | hPa | any pressure |

* Any pressure: Pa, hPa, kPa, mbar, bar, atm, psi, inHg, mmHg, inH₂O, or cmH₂O.
* Any volume, such as mL, L, fl oz, gal, or m³.
* Any mass per volume, such as g/L or mg/gal.
* Any volume per time, such as L/h, gal/min, or m³/h.

## Dose limits
A pump in `config.json` may have `Limits`, in mL, on what it can dispense:

```json
"Pump_1": {
  "Type": "EZO_PMP",
  "Options": ["/dev/i2c-1", "0x67"],
  "Limits": { "Dose": 5, "Day": 20 }
}
```

* `Dose`: the largest single dose.
* `Day`: the most in the last 24 hours.

Each limit is optional, and there are no defaults, as a safe dose depends on
the size of the tank and the strength of the solution. A pump without limits
can dispense as much as it can pump, even without an end (`*`). A dose over
a limit is refused, and on a pump with a limit, so is one without an end, as
its volume can't be checked. A volume over a time counts as its volume, a
constant rate as the rate times the minutes, and a reverse dose as its size.
Each dose with an end that is sent is recorded in
`<data folder>/<pump>/doses.log`, so the day's total survives restarts and
power cuts, and a dose stopped early still counts in full.

## Flow meters
An `EZO_FLO` in `config.json` says which flow meter it reads: one of the
types the device knows, by the inside diameter of the pipe in inches, with
`FlowMeterType`, or another meter's K values with `KValues`:

```json
"Flow_1": {
  "Type": "EZO_FLO",
  "Options": ["/dev/i2c-1", "0x68"],
  "FlowMeterType": "1/2"
}
```

* `FlowMeterType`: `"1/4"`, `"3/8"`, `"1/2"`, or `"3/4"`.
* `KValues`: a list of pairs, each a volume and the number of pulses for it,
  or, for a meter with several K values, a flow rate and its pulse rate in
  Hz, such as `[[1, 450]]`.

The device keeps these itself. When GrowBot starts the device, it compares
them with the device's, and writes them only if they differ, so a
replacement device is set up by itself. K values are cleared before new ones
are written, as the device adds each to those it has. One of the settings
is needed, and giving neither or both is refused: GrowBot warns, and leaves
the device's flow meter as it is.

## Cameras
A USB camera in `config.json` has the type `V4L2` and needs six `Options`:

```json
"Tent": {
  "Type": "V4L2",
  "Options": [
    "/dev/video0", "MJPG", 1920, 1080, 60,
    "auto_exposure=3,white_balance_automatic=1"
  ]
}
```

1. The camera's device. Find it with `v4l2-ctl --list-devices`.
2. The pixel format. Only `MJPG` is supported.
3. The width of the picture.
4. The height of the picture. List the sizes the camera supports with
   `v4l2-ctl -d /dev/video0 --list-formats-ext`.
5. The number of frames to drop while the camera adjusts to the light. The
   pictures are too bright or too dark if this is too low.
6. The controls to set before each picture. Use `""` for none. List the
   controls and their values with
   `v4l2-ctl -d /dev/video0 --list-ctrls-menus`.

The controls are set in order. Turn off an automatic mode before setting its
manual value. For example, `focus_automatic_continuous=0,focus_absolute=10`
fixes the focus of a camera that doesn't move.

The pictures are saved as `<data folder>/<camera>/<time>.jpg`. The newest one
is on the camera's page and on the dashboard. To take it off the dashboard,
add `"Dashboard": []` to the camera.

## Rules
`Rules`, beside `Devices` in `config.json`, lists what to do when a reading
passes one of a measurement's limits. An admin can change them on the
configuration page.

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
* `Responses`: what to do. `EmailAdmin` emails `AdminEmail`. `Dispense`
  doses `Value` mL from the pump `Device`. `Delay` is how long, in seconds,
  after a response runs before it may run again; 0 lets it run at every
  reading past the limit.

A rule or response that can't be used, such as one naming a device that
isn't configured, gives a warning when GrowBot starts, and is left out.

GrowBot checks each reading against the rules that watch it, in the
measurement's display unit. While a reading is past a rule's limit, each of
the rule's responses runs, then waits its `Delay` before it runs again. The
`Delay` counts from when the response last ran, even if the reading came back
inside the limit meanwhile. In the example, with a `WarningMinimum` of 5.8,
each response runs at the first reading below 5.8, and again at the first
reading below 5.8 once 60 seconds have passed. A skipped reading changes
nothing. A dose is checked against the pump's limits (see
[Dose limits](#dose-limits)), as a dose from the web is.

A dose that the limits refuse holds the rule, and GrowBot emails the
administrator once. While the rule is held, whenever its responses would run,
GrowBot only checks the dose again: nothing is dosed or emailed. Once the dose
would fit, such as when older doses pass out of the last 24 hours, the rule is
no longer held, and its responses run as before.

To stop every rule from dosing and emailing, turn the automatic responses off
on the rules page, or choose No for them on the configuration page. Both save
`"AutomaticResponses": false` in `config.json`, beside `Rules`, and apply at
once; a change made by hand applies when GrowBot restarts. GrowBot still
checks the readings and logs
those that pass a limit, and a pump can still be dosed from its page. Once it
is `true` again, or left out, the responses run at the next reading past the
limit, if their `Delay` has passed.

The rules page, `/rules`, shows whether the automatic responses are on, and
lists the rules: whether each one's last reading was past its limit, whether
it is held, and when each response was last tried. A response is tried each
time it is due, even if the dose or email then fails, or the rule is held. The
state is kept only while GrowBot runs, so it starts empty after a restart.

`EmailAdmin` hands the email to `/usr/sbin/sendmail`, which a mail transfer
agent, such as Postfix or `msmtp-mta`, provides. GrowBot has no mail settings
of its own: the mail transfer agent sends the email. Without `AdminEmail` in
`config.json`, or without a working `sendmail`, nothing is sent.

Each reading that goes past a rule's limit or comes back inside it, each
hold, and what each response did, is written to `control.log` (see
[Logging in](#logging-in)), such as
`EZO_PH_01 ph below WarningMinimum 5.80: past the limit at 5.62`. The log has
the device's key. The rules page and the emails have its name.
