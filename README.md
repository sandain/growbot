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
      `EZO_DO`, `EZO_PMP`, `EZO_PMPL`, `BME280`, `BMP280`, and `CPU`. The
      drivers for the other Atlas Scientific devices can't be configured yet.
* Web interface
    - A dashboard, and a page for each device with its current and historical
      readings.
    - Each device's readings are also available as JSON, SVG plots, or text.
* Unit conversion
    - `UnitConversion` converts between SI and US customary units, but isn't
      used by the web interface yet.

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
  that `growbot` writes. For example, `./growbot-mojo daemon -l http://*:3000`
  serves the web interface on port 3000.

`sudo make install` creates a `growbot` user, installs GrowBot in
`/opt/growbot`, installs the `growbot.service` and `growbot-mojo.service`
systemd units, and enables `growbot.service`. The web interface's
`growbot-mojo.service` isn't enabled, so start it with
`sudo systemctl enable --now growbot-mojo.service`. `sudo make update` installs
a newer copy of the code.

## To do
* Drivers
    - [ ] Switch current drivers over to [WiringPi](https://github.com/jvolkening/WiringPi-Perl) library.
    - [ ] Add PWM controller for fans and other PWM controlled devices.
    - [X] Add missing functionality to the AtlasScientific driver.
    - [ ] Add a soil moisture driver.
        * [Vegetronix VH400](https://www.vegetronix.com/Products/VH400/) is one
          hardware option.
        * [Here](https://www.instructables.com/Soil-Moisture-Sensor-Raspberry-Pi/)
          is another option.
        * [Here](https://www.adafruit.com/product/4026) is one more option.
    - [ ] Add a driver for using a webcam to produce still and time-lapse style
          video of the garden.
* Device manager
    - [ ] Add the EZO-CO2, EZO-O2, EZO-HUM, EZO-PRS, EZO-FLO, and EZO-RGB
          devices.
* User Interface
    - [ ] Add configuration user interface with authentication.
    - [ ] Create a theme and make the UI nice to look at.
    - [ ] Use websockets to update data display. Alternatively, auto-refresh the
          page periodically.
* General
    - [X] Add a unit conversion module.
    - [ ] Show readings in the units the user chooses.
    - [ ] Add support for responding to events (e.g., increase fan speed if air
      temperature gets too high).
    - [X] Rework device command queue to be more responsive.
    - [X] Fix the shutdown sequence.
* Documentation
    - [ ] Document config.json.
    - [ ] Add installation instructions.
