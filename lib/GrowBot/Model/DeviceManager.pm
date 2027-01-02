=encoding utf8

=head1 NAME

GrowBot::Model::DeviceManager

=head1 SYNOPSIS



=head1 DESCRIPTION



=head2 Methods

=over 12

=item C<new>

Takes a L<GrowBot::Config>, and returns a new GrowBot::Model::DeviceManager
for the devices and rules in it.

=item C<start>

Starts the GrowBot device manager. Each device is managed by a
dedicated subprocess that owns the device driver exclusively.

=item C<close>

Closes the GrowBot device input/output. Signals all device
subprocesses to exit and waits for them to finish.

=item C<checkDevices>

Takes a C<Devices> section, as config.json would give it, and checks it with
the loader that reads config.json, along with the rules in config.json,
without applying it. Returns { warnings, logged, added, changed, removed }:
the warnings the loader gave, without their line ends, as the configuration
page shows them, with the devices' names, the same warnings as the log has them,
with their keys, and the keys of the devices that it would add, change, and
remove. A change to any of a device's settings changes the device, and would
restart its process. So does a new time zone or data folder, which may be given
after the devices, in that order, as each process has its own copy of them.
After those, the C<Rules> section to check with the devices may be given, in
place of the one in config.json. In the page's warnings, the name of a setting
is in braces, such as {Minimum}, for the page to show the name of its field.

  my $check = $manager->checkDevices ($devices);
  die join "\n", @{$check->{warnings}} if (@{$check->{warnings}});

=item C<reload>

Loads the devices and rules again from the L<GrowBot::Config>, such as after
its C<save>, and returns the devices it added, changed, and removed,
as C<checkDevices> does. If the devices were started, it stops the processes
of the devices that were removed or changed, which rejects the commands they
haven't answered, then starts processes for the devices that were changed or
added. The other devices keep running. For a new data folder, C<close> the
devices and move the data before the C<save>: this starts them all again.

=item C<running>

Takes a device, and returns 1 if its process is running and ready for
commands, or 0: a device that isn't configured, hasn't started yet, or
failed to start.

=item C<name>

Takes a device, and returns its name, or undef if there is no such device.

=item C<usedKeys>

Returns the keys that a new device can't have: those of the devices, and those
of removed devices that still have a data folder.

=item C<deviceTypes>

Returns the device types that config.json may give, for a page that
changes the devices, as { type => { Options, Measurements, Dashboard,
Capture, Dispense, FlowMeterTypes } }: the words of the options the type's
driver takes, in order; its measurement types, with their default C<Name>,
C<Unit>, C<Format>, C<Minimum>, and C<Maximum>; the measurement types on the
dashboard by default, or C<picture> for a camera; 1 if it takes pictures, or
0; 1 if it can dispense, and so may have C<Limits>, or 0;
and for a type with a flow meter, which may have C<FlowMeterType> or
C<KValues>, the types that C<FlowMeterType> may be, or undef for another
type. The words of the options are C<bus> and C<address> for an I2C device,
C<chip>, C<device>, C<value>, C<type>, C<unit>, C<min>, and C<max> for
lm-sensors, and C<camera>, C<format>, C<width>, C<height>, C<skip>, and
C<controls> for a camera.

=item C<command>

Takes a device, one of its actions, and the action's arguments, and has the
device process run it, as its schedule would. The actions are listed for each
device type in C<%SUPPORTED_DEVICES>. Returns a L<Mojo::Promise>, which is
resolved with the values the action returns, or rejected with an error. Measure
returns the reading, as { type => { value, unit } } in the driver's units,
once it is saved, if the device isn't being calibrated (see C<calibrating>). A
plot returns nothing, once its files are written. Capture takes a picture,
saves it as C<< <data folder>/<device>/<time>.jpg >>, and returns nothing.

  $manager->command ('pH', 'Calibrate', 'mid', 7)->then (sub {
    my ($calibrated) = @_;
    ...
  })->catch (sub {
    my ($error) = @_;
    ...
  });

A command to a device that isn't running, or is still starting, is rejected
at once. It is never kept for later, or sent twice. If the device doesn't
answer in time, or stops before it answers, the command may still have run.

A dose, C<Dispense> or C<DispenseConstant> with values, is checked against
the pump's C<Limits> first, if it has any, and rejected at once if it is
over one: the largest dose, or the most in the last 24 hours. A volume over
a time counts as its volume, a rate as the rate times the minutes, and a
reverse dose as its size. A pump with a limit can't dispense without an end
(C<*>, C<-*>), as that volume can't be checked. Each dose with an end that
is sent is recorded in C<< <data folder>/<device>/doses.log >>, and counts
towards the day's limit even if it is stopped early. A dose that is refused
is rejected with the reason, then C<refused>, so that it can be told from a
device that fails.

=item C<calibrating>

Takes a device and a number of seconds, and keeps the device's readings from
being saved for that long, while it is being calibrated: its readings are of
the calibration solution. Measure, scheduled or called, still measures, and
returns the reading, but writes no files and emits no C<measurement> event.
Each call counts the seconds again from then, and 0 saves the readings again
at once. Returns a L<Mojo::Promise>, resolved once the device process has the
seconds, or rejected as C<command> is. If the device process restarts, its
readings are saved again.

  $manager->calibrating ('pH', 900)->then (sub {
    ...
  });

=item C<canBackupCalibration>

Takes a device, and returns true if its calibration can be backed up and
restored: if it can export its calibration, and import it again.

=item C<backupCalibration>

Takes a device, and the user and the change about to be made, as text to
record, and saves the device's calibration, as C<CalibrationExport> gives it,
to a JSON file in C<< <data folder>/<device>/calibration/ >>. The file is
named by the time, in the configured time zone, such as
C<2026-12-24T13-32-14.json>, with a number added for a second backup in the
same second, and holds C<Time>, C<User>, C<Change>, and C<Calibration>, the
exported strings: none for a device that isn't calibrated. Returns a
L<Mojo::Promise>, resolved with the backup's name, the file's name without
C<.json>, or rejected if the device can't export its calibration, or the
export fails.

  $manager->backupCalibration ('pH', 'jason', 'mid 7.00')->then (sub {
    my ($name) = @_;
    ...
  });

=item C<calibrationBackups>

Takes a device, and returns its backups, newest first, as
{ name, time, user, change }. A file that isn't a backup is left out, with a
warning.

=item C<restoreCalibration>

Takes a device and the name of one of its backups, checks the backup, and
loads it into the device with C<CalibrationImport>. A backup without strings
was taken before the device was calibrated, so restoring it clears the
calibration. Returns a L<Mojo::Promise>, resolved once the device has the
calibration, or rejected if there is no such backup, it isn't a calibration,
or the device fails. It takes no backup of its own: C<backupCalibration> may
be called first.

=item C<currentReading>

Takes a device and one of its measurement types, and returns the latest
reading as { time, value, unit }, converted to the type's display unit, or
undef if there is no reading yet. The value is undef if the reading was
skipped. A type without a unit, such as pH, is returned as read. Dies if the
device has no such type, or if the reading can't be converted.

=item C<latestPicture>

Takes a camera, and returns its newest picture as { time, file }, the time it
was taken and the path of the file, or undef if there is none.

=item C<displayValue>

Takes a device, one of its measurement types, and a value in a unit, such as
a C<measurement> event gives, and returns the value in the type's display
unit. A type without a unit, such as pH, is returned as given. Dies as
C<currentReading> does.

=item C<measurementSettings>

Takes a device and one of its measurement types, and returns a copy of the
type's settings, as loaded: C<Name>, C<Unit>, C<Format>, and the limits. Dies
if the device has no such type.

=item C<rules>

Returns copies of the rules, as loaded from C<Rules> in config.json: each
as { Device, Measurement, Limit, Responses }, and each response as { Action,
Device, Value, Delay }, without the settings its action doesn't have.

=item C<reportedTypes>

Takes a device, and returns its measurement types that were in its latest
measurement, sorted. A device may report only some of its types, such as
the outputs turned on in an Atlas Scientific device. Returns nothing before
the first reading.

=item C<checkDose>

Takes a pump, C<Dispense> or C<DispenseConstant>, and its values, as
C<command> does, and checks the dose against the pump's C<Limits> as
C<command> would, without sending or recording it. Dies with the reason
C<command> would give if it would refuse the dose, or if there is no such
device; returns otherwise.

  eval { $manager->checkDose ('Pump', 'Dispense', 10); 1 } or warn $@;

=item C<dosed>

Takes a pump, and returns the volume it has dosed in the last 24 hours, in
mL, from its record (see C<command>): 0 if it has none.

=back

=head2 Events

GrowBot::Model::DeviceManager is a L<Mojo::EventEmitter>, and emits one event.

=over 12

=item C<measurement>

  $manager->on (measurement => sub {
    my ($manager, $device, $reading) = @_;
    ...
  });

Emitted after each reading is written, with the device and the reading, as
{ type, time, value, unit }. The unit is the driver's; C<currentReading>
converts to the display unit. If a subscriber dies, its error is logged, and
the others still get the reading.

=back

=head1 FEEDBACK

=head2 Reporting Bugs

Report bugs to the GitHub issue tracker at:

L<https://github.com/sandain/growbot/issues>

=head1 AUTHOR

Jason M. Wood L<sandain@hotmail.com|mailto:sandain@hotmail.com>

=head1 COPYRIGHT AND LICENSE

  Copyright (c) 2022-2026 Jason M. Wood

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

package GrowBot::Model::DeviceManager;

use strict;
use warnings;
use utf8;
use parent 'Mojo::EventEmitter';
use Mojo::IOLoop;
use Mojo::IOLoop::Stream;
use Mojo::IOLoop::Subprocess;
use Mojo::Promise;
use DateTime;
use DateTime::Format::ISO8601;
use Fcntl qw (:flock);
use File::Path qw (make_path);
use IO::Socket;
use Mojo::JSON qw (decode_json encode_json);
use POSIX qw (WNOHANG);
use Scalar::Util qw (blessed looks_like_number);
use Storable qw (dclone);
use UnitConversion qw (convert);

use GrowBot::Model::Message qw (encodeMessage decodeMessages);
use Device::Bosch280;
use Device::AtlasScientific;
use Device::lm_sensors;
use Device::V4L2;
use GaugePlot;
use ScatterPlot;

my $default_config = {
  "Devices"    => { },
  "Rules"      => [ ]
};

# The device types. An action runs the same way whether its schedule runs it or
# the main process calls it with command: the device process runs the action's
# handler, which checks the values it is given, and returns a result or dies. A
# scheduled run logs the error; a call gets the result or the error back. The
# options of an action:
#
#   Interval      Seconds between runs, for an action in DefaultActions. The
#                 first run is at the start. Without one, it is the only run.
#   ReplyTimeout  Seconds a call waits for the answer, if not 10. A
#                 calibration import waits for the device to restart, then
#                 reads the calibration back.
#   Type          Measure's measurement types.
#   Types         FlowMeter's flow meter types, which the device knows, by the
#                 inside diameter of the pipe in inches. Another flow meter is
#                 set up with K values.
#   Points        Calibrate's calibration points, in the order to take them.
#                 A point passes the driver's calibration its Arg, then a
#                 value if it has a Value: the usual one, which the operator
#                 may change, or undef if there is none. Besides its points,
#                 Calibrate takes no values for the status, or clear.
#   Modes         Calibrate's choices of points, for a device whose points are
#                 alternatives: the words of the points to take, in order, by
#                 the mode's word. Without Modes, all the points are taken.
#   Status        0 for a Calibrate that has no status, and no clear.
#
# An action that takes a setting returns the current one when it has no values.
# CalibrationImport takes the strings from CalibrationExport, and how many there
# are depends on the device.
my %SUPPORTED_DEVICES = (
  "EZO_RTD" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        "Type" => {
          "temperature" => {
            "Name" => "Temperature",
            "Unit" => "°C",
            "Format" => "%.1f",
            "Minimum" => 0,
            "Maximum" => 50
          }
        },
        "Interval" => 30
      },
      "Calibrate" => {
        "ReplyTimeout" => 30,
        # A known temperature, in the scale the device is set to.
        "Points" => [
          { "Arg" => "single", "Value" => undef }
        ]
      },
      "CalibrationExport" => {
        "ReplyTimeout" => 30
      },
      "CalibrationImport" => {
        "ReplyTimeout" => 60
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "temperature"
    ],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "EZO_PH" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        "Type" => {
          "ph" => {
            "Name" => "pH",
            "Unit" => "",
            "Format" => "%.2f",
            "Minimum" => 0.001,
            "Maximum" => 14
          }
        },
        "Interval" => 30
      },
      "Calibrate" => {
        "ReplyTimeout" => 30,
        # Mid first: it clears the other points.
        "Points" => [
          { "Arg" => "mid", "Value" => 7.00 },
          { "Arg" => "low", "Value" => 4.00 },
          { "Arg" => "high", "Value" => 10.00 }
        ]
      },
      "CalibrationExport" => {
        "ReplyTimeout" => 30
      },
      "CalibrationImport" => {
        "ReplyTimeout" => 60
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "ph"
    ],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "EZO_EC" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        "Type" => {
          "conductivity" => {
            "Name" => "EC",
            "Unit" => "μS/cm",
            "Format" => "%.0f",
            "Minimum" => 0.07,
            "Maximum" => 500000
          },
          "total_dissolved_solids" => {
            "Name" => "TDS",
            "Unit" => "ppm",
            "Format" => "%.0f",
            "Minimum" => 0,
            "Maximum" => 500000
          },
          "salinity" => {
            "Name" => "Salinity",
            "Unit" => "PSU",
            "Format" => "%.1f",
            "Minimum" => 0.00,
            "Maximum" => 42.00
          },
          "specific_gravity" => {
            "Name" => "Specific Gravity",
            "Unit" => "",
            "Format" => "%.3f",
            "Minimum" => 1.00,
            "Maximum" => 1.30
          }
        },
        "Interval" => 30
      },
      "Calibrate" => {
        "ReplyTimeout" => 30,
        # Dry first, then low and high for a K1.0 probe, or one point in
        # their place.
        "Points" => [
          { "Arg" => "dry" },
          { "Arg" => "low", "Value" => 12880 },
          { "Arg" => "high", "Value" => 80000 },
          { "Arg" => "single", "Value" => undef }
        ],
        "Modes" => {
          "two-point" => [ "dry", "low", "high" ],
          "single-point" => [ "dry", "single" ]
        }
      },
      "CalibrationExport" => {
        "ReplyTimeout" => 30
      },
      "CalibrationImport" => {
        "ReplyTimeout" => 60
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "conductivity", "total_dissolved_solids", "salinity", "specific_gravity"
    ],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "EZO_ORP" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        "Type" => {
          "oxidation_reduction_potential" => {
            "Name" => "ORP",
            "Unit" => "mV",
            "Format" => "%.1f",
            "Minimum" => -1019.9,
            "Maximum" => 1019.9
          }
        },
        "Interval" => 30
      },
      "Calibrate" => {
        "ReplyTimeout" => 30,
        # The 225 mV calibration solution.
        "Points" => [
          { "Arg" => "single", "Value" => 225 }
        ]
      },
      "CalibrationExport" => {
        "ReplyTimeout" => 30
      },
      "CalibrationImport" => {
        "ReplyTimeout" => 60
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "oxidation_reduction_potential"
    ],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "EZO_DO" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        "Type" => {
          "dissolved_oxygen" => {
            "Name" => "DO",
            "Unit" => "mg/L",
            "Format" => "%.1f",
            "Minimum" => 0.01,
            "Maximum" => 100
          },
          "saturation" => {
            "Name" => "Saturation",
            "Unit" => "%",
            "Format" => "%.1f",
            "Minimum" => 0.1,
            "Maximum" => 400
          }
        },
        "Interval" => 30
      },
      "Calibrate" => {
        "ReplyTimeout" => 30,
        # In air, then optionally in zero oxygen solution.
        "Points" => [
          { "Arg" => "atm" },
          { "Arg" => "zero" }
        ]
      },
      "CalibrationExport" => {
        "ReplyTimeout" => 30
      },
      "CalibrationImport" => {
        "ReplyTimeout" => 60
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "dissolved_oxygen", "saturation"
    ],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "EZO_CO2" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        "Type" => {
          "carbon_dioxide" => {
            "Name" => "Carbon dioxide",
            "Unit" => "ppm",
            "Format" => "%.0f",
            "Minimum" => 0,
            "Maximum" => 10000
          },
          # The board's internal temperature, reported only if its output
          # is turned on.
          "temperature" => {
            "Name" => "Temperature",
            "Unit" => "°C",
            "Format" => "%.1f",
            "Minimum" => -20,
            "Maximum" => 50
          }
        },
        "Interval" => 30
      },
      "Calibrate" => {
        "ReplyTimeout" => 30,
        "Points" => [
          { "Arg" => "single", "Value" => undef }
        ]
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "carbon_dioxide"
    ],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "EZO_O2" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        # The same quantity in two units (1% is 10 ppt), each reported only
        # if its output is turned on.
        "Type" => {
          "oxygen" => {
            "Name" => "Oxygen",
            "Unit" => "ppt",
            "Format" => "%.1f",
            "Minimum" => 0,
            "Maximum" => 420
          },
          "percent" => {
            "Name" => "Oxygen",
            "Unit" => "%",
            "Format" => "%.2f",
            "Minimum" => 0,
            "Maximum" => 42
          }
        },
        "Interval" => 30
      },
      "Calibrate" => {
        "ReplyTimeout" => 30,
        "Points" => [
          { "Arg" => "single", "Value" => undef }
        ]
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "percent"
    ],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "EZO_HUM" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        # The temperature and dew point are reported only if their outputs
        # are turned on.
        "Type" => {
          "humidity" => {
            "Name" => "Humidity",
            "Unit" => "%",
            "Format" => "%.0f",
            "Minimum" => 0,
            "Maximum" => 100
          },
          "temperature" => {
            "Name" => "Temperature",
            "Unit" => "°C",
            "Format" => "%.1f",
            "Minimum" => -20,
            "Maximum" => 50
          },
          "dew_point" => {
            "Name" => "Dew point",
            "Unit" => "°C",
            "Format" => "%.1f",
            "Minimum" => -20,
            "Maximum" => 50
          }
        },
        "Interval" => 30
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "humidity", "temperature"
    ],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "EZO_PRS" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        # The device's default unit. A reading in another unit the device is
        # set to is converted when it is shown.
        "Type" => {
          "pressure" => {
            "Name" => "Pressure",
            "Unit" => "psi",
            "Format" => "%.2f",
            "Minimum" => -14.7,
            "Maximum" => 65
          }
        },
        "Interval" => 30
      },
      "Calibrate" => {
        "ReplyTimeout" => 30,
        # Zero, then optionally a high point, in the pressure unit the
        # device is set to.
        "Points" => [
          { "Arg" => "zero" },
          { "Arg" => "high", "Value" => undef }
        ]
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "pressure"
    ],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "EZO_FLO" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        # The device's default units. Readings in another unit the device is
        # set to are converted when they are shown.
        "Type" => {
          "total_volume" => {
            "Name" => "Total volume",
            "Unit" => "L",
            "Format" => "%.2f",
            "Minimum" => 0,
            "Maximum" => 100000
          },
          "flow_rate" => {
            "Name" => "Flow rate",
            "Unit" => "L/min",
            "Format" => "%.2f",
            "Minimum" => 0,
            "Maximum" => 1000
          }
        },
        "Interval" => 30
      },
      "FlowMeter" => {
        "ReplyTimeout" => 30,
        "Types" => [ "1/4", "3/8", "1/2", "3/4" ]
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "flow_rate", "total_volume"
    ],
    # The flow meter is set up before the first reading.
    "DefaultActions" => [ "FlowMeter", "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "EZO_RGB" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        # Each group is reported only if its output is turned on: the color
        # (RGB), the lux, and the CIE color; the color match only if color
        # matching is turned on.
        "Type" => {
          "red" => {
            "Name" => "Red",
            "Unit" => "",
            "Format" => "%.0f",
            "Minimum" => 0,
            "Maximum" => 255
          },
          "green" => {
            "Name" => "Green",
            "Unit" => "",
            "Format" => "%.0f",
            "Minimum" => 0,
            "Maximum" => 255
          },
          "blue" => {
            "Name" => "Blue",
            "Unit" => "",
            "Format" => "%.0f",
            "Minimum" => 0,
            "Maximum" => 255
          },
          "lux" => {
            "Name" => "Illuminance",
            "Unit" => "lx",
            "Format" => "%.0f",
            "Minimum" => 0,
            "Maximum" => 65535
          },
          "cie_x" => {
            "Name" => "CIE x",
            "Unit" => "",
            "Format" => "%.3f",
            "Minimum" => 0,
            "Maximum" => 1
          },
          "cie_y" => {
            "Name" => "CIE y",
            "Unit" => "",
            "Format" => "%.3f",
            "Minimum" => 0,
            "Maximum" => 1
          },
          "cie_luminance" => {
            "Name" => "CIE luminance",
            "Unit" => "",
            "Format" => "%.0f",
            "Minimum" => 0,
            "Maximum" => 65535
          },
          "color_match" => {
            "Name" => "Color match",
            "Unit" => "",
            "Format" => "%.0f",
            "Minimum" => 0,
            "Maximum" => 1
          }
        },
        "Interval" => 30
      },
      # Calibrates at once, against a white reference: the device can neither
      # say whether it is calibrated nor clear it.
      "Calibrate" => {
        "ReplyTimeout" => 30,
        "Status" => 0,
        "Points" => [
          { "Arg" => "single" }
        ]
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "lux"
    ],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "EZO_PMP" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        # Each is reported only if its output is turned on; all three are
        # from the factory. The totals are lost when the power is cut.
        "Type" => {
          "volume" => {
            "Name" => "Dose volume",
            "Unit" => "mL",
            "Format" => "%.2f",
            "Minimum" => 0,
            "Maximum" => 1000
          },
          "total_volume" => {
            "Name" => "Total volume",
            "Unit" => "mL",
            "Format" => "%.2f",
            "Minimum" => 0,
            "Maximum" => 1000
          },
          "absolute_total_volume" => {
            "Name" => "Absolute total volume",
            "Unit" => "mL",
            "Format" => "%.2f",
            "Minimum" => 0,
            "Maximum" => 1000
          }
        },
        "Interval" => 30
      },
      "Calibrate" => {
        "ReplyTimeout" => 30,
        # The volume a test dose dispensed, in ml.
        "Points" => [
          { "Arg" => "single", "Value" => undef }
        ]
      },
      "Dispense" => {
      },
      "DispenseConstant" => {
      },
      "DispensePause" => {
      },
      "DispensePauseStatus" => {
      },
      "DispenseStop" => {
      },
      "DispensedTotalVolume" => {
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "EZO_PMPL" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        # Each is reported only if its output is turned on; all three are
        # from the factory. The totals are lost when the power is cut.
        "Type" => {
          "volume" => {
            "Name" => "Dose volume",
            "Unit" => "mL",
            "Format" => "%.2f",
            "Minimum" => 0,
            "Maximum" => 1000
          },
          "total_volume" => {
            "Name" => "Total volume",
            "Unit" => "mL",
            "Format" => "%.2f",
            "Minimum" => 0,
            "Maximum" => 1000
          },
          "absolute_total_volume" => {
            "Name" => "Absolute total volume",
            "Unit" => "mL",
            "Format" => "%.2f",
            "Minimum" => 0,
            "Maximum" => 1000
          }
        },
        "Interval" => 30
      },
      "Calibrate" => {
        "ReplyTimeout" => 30,
        # The volume a test dose dispensed, in ml.
        "Points" => [
          { "Arg" => "single", "Value" => undef }
        ]
      },
      "Dispense" => {
      },
      "DispenseConstant" => {
      },
      "DispensePause" => {
      },
      "DispensePauseStatus" => {
      },
      "DispenseStop" => {
      },
      "DispensedTotalVolume" => {
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "BME280" => {
    "Driver" => "Bosch280",
    "Actions" => {
      "Measure" => {
        "Type" => {
          "temperature" => {
            "Name" => "Temperature",
            "Unit" => "°C",
            "Format" => "%.1f",
            "Minimum" => 0,
            "Maximum" => 50
          },
          "pressure" => {
            "Name" => "Pressure",
            "Unit" => "hPa",
            "Format" => "%.1f",
            "Minimum" => 300,
            "Maximum" => 1100
          },
          "humidity" => {
            "Name" => "Humidity",
            "Unit" => "%",
            "Format" => "%.1f",
            "Minimum" => 0,
            "Maximum" => 100
          }
        },
        "Interval" => 30
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "temperature", "pressure", "humidity"
    ],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "BMP280" => {
    "Driver" => "Bosch280",
    "Actions" => {
      "Measure" => {
        "Type" => {
          "temperature" => {
            "Name" => "Temperature",
            "Unit" => "°C",
            "Format" => "%.1f",
            "Minimum" => 0,
            "Maximum" => 50
          },
          "pressure" => {
            "Name" => "Pressure",
            "Unit" => "hPa",
            "Format" => "%.1f",
            "Minimum" => 300,
            "Maximum" => 1100
          }
        },
        "Interval" => 30
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "temperature", "pressure"
    ],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "CPU" => {
    "Driver" => "lm_sensors",
    "Actions" => {
      "Measure" => {
        "Type" => {
          "temperature" => {
            "Name" => "Temperature",
            "Unit" => "°C",
            "Format" => "%.1f",
            "Minimum" => 0,
            "Maximum" => 100
          }
        },
        "Interval" => 30
      },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [
      "temperature"
    ],
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
  },
  "V4L2" => {
    "Driver" => "V4L2",
    "Actions" => {
      "Capture" => {
        "Interval" => 600,
        "ReplyTimeout" => 30
      }
    },
    "Dashboard" => [ "picture" ],
    "DefaultActions" => [ "Capture" ]
  }
);

# The options each driver takes, in order, by the words of their names.
my %DRIVER_OPTIONS = (
  AtlasScientific => [qw (bus address)],
  Bosch280        => [qw (bus address)],
  lm_sensors      => [qw (chip device value type unit min max)],
  V4L2            => [qw (camera format width height skip controls)]
);

# The settings of a measurement type that config.json may change.
my %MEASUREMENT_SETTINGS = map { $_ => 1 } qw (
  Name Unit Format Minimum Maximum
  WarningMinimum WarningMaximum ErrorMinimum ErrorMaximum
);

# The limits of a measurement that a rule may watch.
my %RULE_LIMITS = map { $_ => 1 } qw (
  Minimum Maximum WarningMinimum WarningMaximum ErrorMinimum ErrorMaximum
);

# The settings of a rule.
my %RULE_SETTINGS = map { $_ => 1 } qw (
  Device Measurement Limit Responses
);

# The settings of each kind of response. Delay is the number of seconds
# after a response runs before it may run again.
my %RESPONSE_SETTINGS = (
  EmailAdmin => { map { $_ => 1 } qw (Action Delay) },
  Dispense   => { map { $_ => 1 } qw (Action Device Value Delay) }
);

# The limits of a pump, in mL: the largest dose, and the most in the last 24
# hours.
my %DOSE_LIMITS = map { $_ => 1 } qw (Dose Day);

our @EXPORT_OK = qw ();

# Private methods. Defined below.
my $_deviceCalibrate;
my $_deviceCalibrationExport;
my $_deviceCalibrationImport;
my $_deviceCapture;
my $_deviceDispense;
my $_deviceDispenseConstant;
my $_deviceDispensePause;
my $_deviceDispensePauseStatus;
my $_deviceDispenseStop;
my $_deviceDispensedTotalVolume;
my $_deviceFlowMeter;
my $_deviceMeasure;
my $_deviceHistoryPlot;
my $_deviceGaugePlot;
my $_drawPlot;
my $_checkArguments;
my $_loadConfig;
my $_loadDeviceConfig;
my $_loadLimits;
my $_loadFlowMeter;
my $_loadRules;
my $_loadResponse;
my $_warn;
my $_changes;
my $_executeAction;
my $_request;
my $_doseVolume;
my $_checkDayLimit;
my $_recordDose;
my $_sumDoses;
my $_receiveMessage;
my $_deviceStopped;
my $_stopDevice;
my $_spawnDeviceProcess;
my $_latestLine;
my $_calibrationFolder;
my $_readBackup;


## Public methods.

sub new {
  my $class = shift;
  die "Usage: $class->new (GrowBot::Config->new ('config.json'))"
    unless (@_ == 1 && blessed $_[0] && $_[0]->isa ('GrowBot::Config'));
  my ($settings) = @_;
  # Bless ourselves with our class.
  my $self = bless {
    # The GrowBot::Config, with the settings in config.json.
    settings => $settings,
    config  => undef,
    pids    => {},
    streams => {},
    loopid  => {},
    # The devices that are ready for commands.
    ready   => {},
    # The commands waiting for an answer, by id, and the last id used.
    pending => {},
    lastId  => 0,
    # In a device process, the time until which its device is being
    # calibrated, and its readings aren't saved.
    calibratingUntil => 0,
    # Whether the device processes were started, so that a reload starts
    # them too.
    started => 0,
    # The time zone and data folder the devices were loaded with, so that a
    # reload can tell if they are new.
    timeZone => $settings->timeZone,
    dataFolder => $settings->dataFolder
  }, $class;
  $self->{config} = $self->$_loadConfig (
    $settings->section ('Devices'), $settings->section ('Rules')
  );
  return $self;
}

sub close {
  my $self = shift;
  my %devices = map { $_ => 1 } keys %{$self->{loopid}}, keys %{$self->{pids}};
  $self->$_stopDevice ($_) foreach (keys %devices);
  # The event loop isn't stopped here, since it belongs to Mojolicious.
}

sub start {
  my $self = shift;
  $self->{started} = 1;
  foreach my $device (keys %{$self->{config}{Devices}}) {
    $self->$_spawnDeviceProcess ($device);
  }
}

sub checkDevices {
  my $self = shift;
  my ($devices, $timeZone, $dataFolder, $rules) = @_;
  $rules //= $self->{settings}->section ('Rules');
  # The name each device is given here, or else the one it has now.
  my %names = map { $_ => $self->name ($_) } $self->devices;
  if (ref $devices eq 'HASH') {
    foreach my $device (keys %{$devices}) {
      next unless (ref $devices->{$device} eq 'HASH');
      $names{$device} = $devices->{$device}{Name} // $device;
    }
  }
  my (@warnings, @logged);
  my $config = do {
    local $SIG{__WARN__} = sub { push @warnings, $_[0] =~ s/\n\z//r };
    local $self->{forPage} = 1;
    $self->$_loadConfig ($devices, $rules, \%names);
  };
  # Load them again for the warnings with the keys.
  {
    local $SIG{__WARN__} = sub { push @logged, $_[0] =~ s/\n\z//r };
    $self->$_loadConfig ($devices, $rules);
  }
  return {
    warnings => \@warnings,
    logged => \@logged,
    %{$self->$_changes (
      $self->{config}{Devices}, $config->{Devices}, $timeZone, $dataFolder
    )}
  };
}

sub reload {
  my $self = shift;
  my $old = $self->{config}{Devices};
  $self->{config} = $self->$_loadConfig (
    $self->{settings}->section ('Devices'), $self->{settings}->section ('Rules')
  );
  my $timeZone = $self->{settings}->timeZone;
  my $dataFolder = $self->{settings}->dataFolder;
  my $changes = $self->$_changes (
    $old, $self->{config}{Devices}, $timeZone, $dataFolder
  );
  $self->{timeZone} = $timeZone;
  $self->{dataFolder} = $dataFolder;
  return $changes unless ($self->{started});
  $self->$_stopDevice ($_)
    foreach (@{$changes->{removed}}, @{$changes->{changed}});
  $self->$_spawnDeviceProcess ($_)
    foreach (@{$changes->{changed}}, @{$changes->{added}});
  return $changes;
}

sub running {
  my $self = shift;
  my ($device) = @_;
  return $self->{ready}{$device} ? 1 : 0;
}

sub name {
  my $self = shift;
  my ($device) = @_;
  return ($self->{config}{Devices}{$device} // {})->{Name};
}

sub usedKeys {
  my $self = shift;
  my %used = map { $_ => 1 } $self->devices;
  my $folder = $self->{settings}->dataFolder;
  # There is no data folder until something is written to it.
  if (opendir my $dh, $folder) {
    $used{$_} = 1 foreach (grep { !/\A\./ && -d "$folder/$_" } readdir $dh);
    closedir $dh;
  }
  return sort keys %used;
}

sub deviceTypes {
  my $self = shift;
  my %types;
  foreach my $type (keys %SUPPORTED_DEVICES) {
    my $supported = $SUPPORTED_DEVICES{$type};
    my $measure = $supported->{Actions}{Measure};
    my $meter = $supported->{Actions}{FlowMeter};
    $types{$type} = {
      Options => [@{$DRIVER_OPTIONS{$supported->{Driver}}}],
      Measurements => dclone ($measure ? $measure->{Type} : {}),
      Dashboard => [@{$supported->{Dashboard}}],
      Capture => exists $supported->{Actions}{Capture} ? 1 : 0,
      Dispense => exists $supported->{Actions}{Dispense} ? 1 : 0,
      FlowMeterTypes => $meter ? [@{$meter->{Types}}] : undef
    };
  }
  return \%types;
}

sub devices {
  my $self = shift;
  return keys %{$self->{config}->{Devices}};
}

sub command {
  my $self = shift;
  my ($device, $command, @args) = @_;
  my $devices = $self->{config}{Devices};
  my $action = {};
  $action = $devices->{$device}{Actions}{$command} // {}
    if (exists $devices->{$device});
  # A dose is checked against the pump's limits, and recorded, just before it
  # is sent.
  my $before;
  $before = sub { $self->$_recordDose ($device, $command, @args) }
    if ($command eq 'Dispense' || $command eq 'DispenseConstant');
  return $self->$_request ($device, $command, $action->{ReplyTimeout} // 10, {
    command => $command, args => \@args
  }, $before);
}

sub calibrating {
  my $self = shift;
  my ($device, $seconds) = @_;
  return Mojo::Promise->new->reject (
    "Calibrating takes a whole number of seconds, not " . ($seconds // 'none')
  ) unless (defined $seconds && $seconds =~ /\A\d+\z/);
  return $self->$_request ($device, 'calibrating', 10, {
    calibrating => 0 + $seconds
  });
}

sub canBackupCalibration {
  my $self = shift;
  my ($device) = @_;
  my $config = $self->{config}{Devices}{$device} or return 0;
  return exists $config->{Actions}{CalibrationExport} &&
    exists $config->{Actions}{CalibrationImport};
}

sub backupCalibration {
  my $self = shift;
  my ($device, $user, $change) = @_;
  return Mojo::Promise->new->reject (
    $self->name ($device) . " can't export its calibration"
  ) unless ($self->canBackupCalibration ($device));
  return $self->command ($device, 'CalibrationExport')->then (sub {
    my @calibration = @_;
    my $folder = $self->$_calibrationFolder ($device);
    make_path ($folder);
    my $now = DateTime->now (time_zone => $self->{settings}->timeZone);
    my $base = $now->strftime ('%Y-%m-%dT%H-%M-%S');
    my $name = $base;
    my $number = 1;
    while (-e "$folder/$name.json") {
      $number++;
      $name = "$base-$number";
    }
    # Written whole, then renamed, so that no backup is ever half written.
    my $file = "$folder/$name.json";
    open my $fh, '>:raw', "$file.tmp" or die "Unable to write $file: $!\n";
    print $fh encode_json ({
      Time => $now->rfc3339,
      User => $user,
      Change => $change,
      Calibration => \@calibration
    });
    $fh->close or die "Unable to write $file: $!\n";
    rename "$file.tmp", $file or die "Unable to write $file: $!\n";
    return $name;
  });
}

sub calibrationBackups {
  my $self = shift;
  my ($device) = @_;
  my $folder = $self->$_calibrationFolder ($device);
  # There is no folder until the first backup.
  opendir my $dh, $folder or return ();
  my @names = map { /\A(.+)\.json\z/ ? $1 : () } readdir $dh;
  closedir $dh;
  my @backups;
  foreach my $name (@names) {
    my $backup = eval { $self->$_readBackup ($device, $name) };
    unless (defined $backup) {
      warn "Device $device: $@";
      next;
    }
    # The names follow the clock, which goes back an hour in the autumn.
    my $epoch = eval {
      DateTime::Format::ISO8601->parse_datetime ($backup->{Time})->epoch
    } // 0;
    push @backups, {
      name => $name, time => $backup->{Time}, user => $backup->{User},
      change => $backup->{Change}, epoch => $epoch
    };
  }
  @backups = sort {
    $b->{epoch} <=> $a->{epoch} || $b->{name} cmp $a->{name}
  } @backups;
  delete $_->{epoch} foreach (@backups);
  return @backups;
}

sub restoreCalibration {
  my $self = shift;
  my ($device, $name) = @_;
  return Mojo::Promise->new->reject (
    $self->name ($device) . " can't import a calibration"
  ) unless ($self->canBackupCalibration ($device));
  my $backup = eval { $self->$_readBackup ($device, $name) };
  return Mojo::Promise->new->reject ($@ =~ s/\n\z//r) unless (defined $backup);
  my @calibration = @{$backup->{Calibration}};
  # A device that wasn't calibrated exported nothing, and clearing its
  # calibration brings it back to that.
  return $self->command ($device, 'Calibrate', 'clear') unless (@calibration);
  return $self->command ($device, 'CalibrationImport', @calibration);
}

sub currentReading {
  my $self = shift;
  my ($device, $type) = @_;
  my $devices = $self->{config}{Devices};
  die "Unknown measurement $type of device $device\n" unless (
    exists $devices->{$device} &&
    exists $devices->{$device}{Actions}{Measure}{Type}{$type}
  );
  my ($time, $value, $unit) = $self->$_latestLine ($device, $type) or return;
  # A skipped reading has an empty value.
  $value = undef unless (defined $value && length $value);
  $value = $self->displayValue ($device, $type, $value, $unit)
    if (defined $value);
  my $display = $devices->{$device}{Actions}{Measure}{Type}{$type}{Unit} // '';
  return { time => $time, value => $value, unit => $display };
}

sub latestPicture {
  my $self = shift;
  my ($device) = @_;
  my $folder = sprintf "%s/%s", $self->{settings}->dataFolder, $device;
  # There is no folder until the camera first starts.
  opendir my $dh, $folder or return undef;
  my @times = map { /\A(\d{4}-\d\d-\d\dT.+)\.jpg\z/ ? $1 : () } readdir $dh;
  closedir $dh;
  return undef unless (@times);
  # By age, as the times in the names go back an hour in the autumn.
  my %age = map { $_ => -M "$folder/$_.jpg" } @times;
  my ($time) = sort { $age{$a} <=> $age{$b} } @times;
  return { time => $time, file => "$folder/$time.jpg" };
}

sub displayValue {
  my $self = shift;
  my ($device, $type, $value, $unit) = @_;
  $unit //= '';
  my $display = $self->measurementSettings ($device, $type)->{Unit} // '';
  # A measurement without a unit, such as pH, is shown as it is.
  return $value unless ($display ne '' && $unit ne $display);
  die "Reading of $device $type is not a number: $value\n"
    unless (looks_like_number ($value));
  my $converted = eval { convert ($value, $unit, $display) };
  die "Unable to convert $device $type from '$unit' to '$display'\n"
    unless (defined $converted);
  return $converted;
}

sub measurementSettings {
  my $self = shift;
  my ($device, $type) = @_;
  my $devices = $self->{config}{Devices};
  die "Unknown measurement $type of device $device\n" unless (
    exists $devices->{$device} &&
    exists $devices->{$device}{Actions}{Measure}{Type}{$type}
  );
  return dclone ($devices->{$device}{Actions}{Measure}{Type}{$type});
}

sub rules {
  my $self = shift;
  return @{dclone ($self->{config}{Rules})};
}

sub reportedTypes {
  my $self = shift;
  my ($device) = @_;
  my $measure = $self->{config}{Devices}{$device}{Actions}{Measure} // {};
  my $types = $measure->{Type} // {};
  # One measurement writes all of its types with the same time, so a type
  # with an older latest reading is one the device no longer reports.
  my %epoch;
  foreach my $type (keys %{$types}) {
    my ($time) = $self->$_latestLine ($device, $type) or next;
    my $epoch = eval {
      DateTime::Format::ISO8601->parse_datetime ($time)->epoch
    };
    $epoch{$type} = $epoch if (defined $epoch);
  }
  return () unless (%epoch);
  my ($latest) = sort { $b <=> $a } values %epoch;
  return sort grep { $epoch{$_} == $latest } keys %epoch;
}

sub checkDose {
  my $self = shift;
  my ($device, $command, @args) = @_;
  die "There is no device $device\n"
    unless (exists $self->{config}{Devices}{$device});
  my $volume = $self->$_doseVolume ($device, $command, @args);
  return unless (defined $volume);
  $self->$_checkDayLimit ($device, $volume, $self->dosed ($device));
}

sub dosed {
  my $self = shift;
  my ($device) = @_;
  my $file = sprintf "%s/%s/doses.log", $self->{settings}->dataFolder, $device;
  open my $fh, '<:encoding(UTF-8)', $file or return 0;
  # Shared, so that a dose being recorded is either all in or not yet.
  flock $fh, LOCK_SH or die "Unable to read the doses in $file: $!\n";
  my $dosed = $self->$_sumDoses ($fh, time);
  $fh->close;
  return $dosed;
}

## Private methods.

# Calibrate a device, or ask for its calibration. Takes no values for the
# status, clear, or one of the device's Points: its Arg, then a value if it
# has a Value. A device without a status (Status 0) takes only its points.
# The driver turns them into the device's command, and checks the value.
$_deviceCalibrate = sub {
  my $self = shift;
  my ($device, $driver, @args) = @_;
  my $calibrate = $self->{config}{Devices}{$device}{Actions}{Calibrate};
  my $isPoint = sub {
    my ($point) = @_;
    return 0 unless (@args == (exists $point->{Value} ? 2 : 1));
    return lc $args[0] eq lc $point->{Arg};
  };
  my $status = $calibrate->{Status} // 1;
  my $name = $self->name ($device);
  die "$name has no calibration status\n" unless ($status || @args);
  die "$name has no calibration point " . join (' ', @args) . "\n"
    unless (($status && (!@args || (@args == 1 && lc $args[0] eq 'clear'))) ||
      grep { $isPoint->($_) } @{$calibrate->{Points}});
  return $driver->calibration (@args);
};

# Return the device's calibration, as the strings CalibrationImport takes.
$_deviceCalibrationExport = sub {
  my $self = shift;
  my ($device, $driver, @args) = @_;
  $self->$_checkArguments ('CalibrationExport', \@args, 0);
  return $driver->calibrationExport;
};

# Load a calibration from the strings CalibrationExport returned: at least
# one, and how many depends on the device.
$_deviceCalibrationImport = sub {
  my $self = shift;
  my ($device, $driver, @args) = @_;
  $self->$_checkArguments ('CalibrationImport', \@args, 1 .. 99);
  return $driver->calibrationImport (@args);
};

# Take a picture, and save it in the device's data folder, named by the time.
$_deviceCapture = sub {
  my $self = shift;
  my ($device, $driver, @args) = @_;
  $self->$_checkArguments ('Capture', \@args, 0);
  my $now = DateTime->now (time_zone => $self->{settings}->timeZone);
  $driver->capture (sprintf "%s/%s/%s.jpg",
    $self->{settings}->dataFolder, $device, $now->rfc3339);
  return;
};

# Dispense an amount, or * (or -* in reverse) until stopped; or an amount over
# a number of minutes. Without values, return the volume last dispensed, and
# whether the pump is dispensing.
$_deviceDispense = sub {
  my $self = shift;
  my ($device, $driver, @args) = @_;
  $self->$_checkArguments ('Dispense', \@args, 0, 1, 2);
  return $driver->dispense (@args);
};

# Dispense at a rate for a number of minutes, or * until stopped. Without
# values, return the maximum rate. A rate needs a time: the driver takes a
# rate alone as a question.
$_deviceDispenseConstant = sub {
  my $self = shift;
  my ($device, $driver, @args) = @_;
  $self->$_checkArguments ('DispenseConstant', \@args, 0, 2);
  return $driver->dispenseConstant (@args);
};

# Pause dispensing, or carry on if it is paused.
$_deviceDispensePause = sub {
  my $self = shift;
  my ($device, $driver, @args) = @_;
  $self->$_checkArguments ('DispensePause', \@args, 0);
  return $driver->dispensePause;
};

# Return whether dispensing is paused.
$_deviceDispensePauseStatus = sub {
  my $self = shift;
  my ($device, $driver, @args) = @_;
  $self->$_checkArguments ('DispensePauseStatus', \@args, 0);
  return $driver->dispensePauseStatus;
};

# Stop dispensing.
$_deviceDispenseStop = sub {
  my $self = shift;
  my ($device, $driver, @args) = @_;
  $self->$_checkArguments ('DispenseStop', \@args, 0);
  return $driver->dispenseStop;
};

# Return the total volume dispensed.
$_deviceDispensedTotalVolume = sub {
  my $self = shift;
  my ($device, $driver, @args) = @_;
  $self->$_checkArguments ('DispensedTotalVolume', \@args, 0);
  return $driver->dispensedTotalVolume;
};

# Write the flow meter in config.json to the device, its FlowMeterType or its
# KValues, if the device has another. The device adds a K value to those it
# has, so they are cleared first. Returns 1 if it wrote, or 0 if the device
# already had it, or config.json gives none.
$_deviceFlowMeter = sub {
  my $self = shift;
  my ($device, $driver, @args) = @_;
  $self->$_checkArguments ('FlowMeter', \@args, 0);
  my $config = $self->{config}{Devices}{$device};
  if (defined $config->{FlowMeterType}) {
    return 0 if ($driver->flowMeterType eq $config->{FlowMeterType});
    $driver->flowMeterType ($config->{FlowMeterType});
    return 1;
  }
  return 0 unless (defined $config->{KValues});
  my @want = @{$config->{KValues}};
  my @have = $driver->kValues;
  # The device answers 1.00 for 1, so they are compared as numbers.
  return 0 if (@have == @want && !grep {
    my ($h, $w) = ($have[$_], $want[$_]);
    grep { !looks_like_number ($h->[$_]) || $h->[$_] != $w->[$_] } 0, 1;
  } 0 .. $#want);
  $driver->kValues ('clear');
  $driver->kValues (@{$_}) foreach (@want);
  return 1;
};

# Perform a hardware read using the provided driver, then write the
# result to the daily log file and the most-recent measurement file.
# Uses a temp-file-and-rename pattern for the recent file so the web
# layer never reads a partially written file. Then tell the main process,
# over the provided stream, and return the reading. While the device is
# being calibrated, the reading is only returned.
$_deviceMeasure = sub {
  my $self = shift;
  my ($device, $driver, $stream, @args) = @_;
  $self->$_checkArguments ('Measure', \@args, 0);
  my $folder = $self->{settings}->dataFolder . '/' . $device;
  my $now = DateTime->now (time_zone => $self->{settings}->timeZone);
  my $measure = $driver->measure;
  # A reading of the calibration solution would reach the history and the
  # rules.
  return $measure if (time < ($self->{calibratingUntil} // 0));
  foreach my $type (sort keys %{$measure}) {
    # Append the measurement to the current day's file.
    my $dayfile = sprintf "%s/%s-%s.txt", $folder, $type, $now->date;
    open my $dayfh, '>>:encoding(UTF-8)', $dayfile
      or do { warn "Can't output sensor data: $!\n"; next };
    printf $dayfh "%s\t%s\t%s\n",
      $now->rfc3339, $measure->{$type}{value}, $measure->{$type}{unit};
    $dayfh->close;
    # Write the measurement to the most recent measure file via
    # temp-file-and-rename to prevent the web layer from ever
    # reading a partially written file.
    my $recentfile = sprintf "%s/%s.txt", $folder, $type;
    open my $recentfh, '>:encoding(UTF-8)', $recentfile . ".tmp"
      or do { warn "Can't output sensor data: $!\n"; next };
    printf $recentfh "%s\t%s\t%s\n",
      $now->rfc3339, $measure->{$type}{value}, $measure->{$type}{unit};
    $recentfh->close;
    rename $recentfile . ".tmp", $recentfile;
    $stream->write (encodeMessage ({
      event => 'measurement',
      type  => $type,
      time  => $now->rfc3339,
      value => $measure->{$type}{value},
      unit  => $measure->{$type}{unit}
    }));
  }
  return $measure;
};

$_deviceHistoryPlot = sub {
  my $self = shift;
  my ($device) = @_;
  my $config = $self->{config}{Devices}{$device};
  my $folder = $self->{settings}->dataFolder . '/' . $device;
  my $now = DateTime->now (time_zone => $self->{settings}->timeZone);
  # Only the types the device reports, so an output turned off isn't drawn.
  foreach my $type ($self->reportedTypes ($device)) {
    # Determine the default name to be used for the title.
    my $name = $type;
    $name = $config->{Actions}{Measure}{Type}{$type}{Name}
      if (defined $config->{Actions}{Measure}{Type}{$type}{Name});
    # Create a description for the figure.
    my $desc = sprintf "%s data from device %s", $name, $device;
    # Determine the limits for the X axis.
    my $start = $now - DateTime::Duration->new (months => 1);
#    my $start = $now - DateTime::Duration->new (weeks => 1);
#    my $start = $now - DateTime::Duration->new (days => 1);
    my $end = $now + DateTime::Duration->new (days => 1);
    $start->set (hour => 0, minute => 0, second => 0, nanosecond => 0);
    $end->set (hour => 0, minute => 0, second => 0, nanosecond => 0);
    # Determine the limits for the Y axis.
    my $min = $config->{Actions}{Measure}{Type}{$type}{Minimum};
    my $max = $config->{Actions}{Measure}{Type}{$type}{Maximum};
    # Determine the warning limits.
    my $warnMin = $min;
    my $warnMax = $max;
    $warnMin = $config->{Actions}{Measure}{Type}{$type}{WarningMinimum}
      if (defined $config->{Actions}{Measure}{Type}{$type}{WarningMinimum});
    $warnMax = $config->{Actions}{Measure}{Type}{$type}{WarningMaximum}
      if (defined $config->{Actions}{Measure}{Type}{$type}{WarningMaximum});
    # Determine the error limits.
    my $errorMin = $min;
    my $errorMax = $max;
    $errorMin = $config->{Actions}{Measure}{Type}{$type}{ErrorMinimum}
      if (defined $config->{Actions}{Measure}{Type}{$type}{ErrorMinimum});
    $errorMax = $config->{Actions}{Measure}{Type}{$type}{ErrorMaximum}
      if (defined $config->{Actions}{Measure}{Type}{$type}{ErrorMaximum});
    # Determine the unit used for the Y axis.
    my $unit = $config->{Actions}{Measure}{Type}{$type}{Unit};
    # Create the y axis label
    my $ylabel = $name;
    $ylabel .= sprintf " (%s)", $unit if (defined $unit && $unit ne "");
    # Create a SVG containing all of the measurement data.
    my $painter = ScatterPlot->new (
      width => 1500,
      height => 750,
      title => $name,
      desc => $desc,
      ylabel => $ylabel,
      xlabel => "Date",
      folder => $self->{settings}->dataFolder,
      device => $device,
      type => $type,
      unit => $unit,
      timeZone => $self->{settings}->timeZone,
      xmlTag => 0,
      xlim => [ $start, $end ],
      ylim => [ $min, $max ],
      warnLim => [ $warnMin, $warnMax ],
      errorLim => [ $errorMin, $errorMax ]
    );
    my $file = sprintf "%s/%s-history", $folder, $type;
    # Write the svg data to a temporary file.
    open my $fh, '>:encoding(UTF-8)', $file . ".tmp"
      or warn "Can't output sensor data: $!\n";
    print $fh $painter->paint;
    $fh->close;
    # Rename the temporary file.
    rename $file . ".tmp", $file . ".svg";
  }
};

$_deviceGaugePlot = sub {
  my $self = shift;
  my ($device) = @_;
  my $config = $self->{config}{Devices}{$device};
  my $folder = $self->{settings}->dataFolder . '/' . $device;
  # Only the types the device reports, so an output turned off isn't drawn.
  foreach my $type ($self->reportedTypes ($device)) {
    # Determine the name to be used for the title.
    my $name = $type;
    $name = $config->{Actions}{Measure}{Type}{$type}{Name}
      if (defined $config->{Actions}{Measure}{Type}{$type}{Name});
    # Create a description for the figure.
    my $desc = sprintf "%s data from device %s", $name, $device;
    # Determine the limits.
    my $min = $config->{Actions}{Measure}{Type}{$type}{Minimum};
    my $max = $config->{Actions}{Measure}{Type}{$type}{Maximum};
    # Determine the warning limits.
    my $warnMin = $min;
    my $warnMax = $max;
    $warnMin = $config->{Actions}{Measure}{Type}{$type}{WarningMinimum}
      if (defined $config->{Actions}{Measure}{Type}{$type}{WarningMinimum});
    $warnMax = $config->{Actions}{Measure}{Type}{$type}{WarningMaximum}
      if (defined $config->{Actions}{Measure}{Type}{$type}{WarningMaximum});
    # Determine the error limits.
    my $errorMin = $min;
    my $errorMax = $max;
    $errorMin = $config->{Actions}{Measure}{Type}{$type}{ErrorMinimum}
      if (defined $config->{Actions}{Measure}{Type}{$type}{ErrorMinimum});
    $errorMax = $config->{Actions}{Measure}{Type}{$type}{ErrorMaximum}
      if (defined $config->{Actions}{Measure}{Type}{$type}{ErrorMaximum});
    # Determine the unit.
    my $unit = $config->{Actions}{Measure}{Type}{$type}{Unit};
    # Determine the format of the measured value.
    my $format = "%s";
    $format = $config->{Actions}{Measure}{Type}{$type}{Format}
      if (defined $config->{Actions}{Measure}{Type}{$type}{Format});
    # Read the last measured value, in the display unit. Skip if it can't be
    # converted.
    my $reading = eval { $self->currentReading ($device, $type) };
    if ($@) {
      warn sprintf "Skipping GaugePlot for %s/%s: %s", $device, $type, $@;
      next;
    }
    next unless (defined $reading);
    # Create a gauge plot.
    my $painter = GaugePlot->new (
      title => $name,
      desc => $desc,
      xmlTag => 0,
      value => sprintf ($format, $reading->{value} // ''),
      unit => $unit,
      lim => [$min,$max],
      warnLim => [$warnMin,$warnMax],
      errorLim => [$errorMin,$errorMax]
    );
    my $file = sprintf "%s/%s-gauge", $folder, $type;
    # Write the svg data to a temporary file.
    open my $fh, '>:encoding(UTF-8)', $file . ".tmp"
      or warn "Can't output sensor data: $!\n";
    print $fh $painter->paint;
    $fh->close;
    # Rename the temporary file.
    rename $file . ".tmp", $file . ".svg";
  }
};

# Draw a plot with the given method, in a subprocess so the device goes on
# answering, and return a promise kept once its files are written. A plot
# still being drawn isn't started again: the promise of that drawing is
# returned.
$_drawPlot = sub {
  my $self = shift;
  my ($device, $action, $draw, $loop, @args) = @_;
  $self->$_checkArguments ($action, \@args, 0);
  return $self->{busy}{$device}{$action} if ($self->{busy}{$device}{$action});
  my $promise = Mojo::Promise->new->ioloop ($loop);
  $self->{busy}{$device}{$action} = $promise;
  Mojo::IOLoop::Subprocess->new (ioloop => $loop)->run (
    sub { $self->$draw ($device); return },
    sub {
      my ($subprocess, $err) = @_;
      delete $self->{busy}{$device}{$action};
      $err ? $promise->reject ($err) : $promise->resolve;
    }
  );
  return $promise;
};

# Die unless an action was given one of the numbers of values it takes.
$_checkArguments = sub {
  my $self = shift;
  my ($action, $args, @counts) = @_;
  die "Wrong number of arguments for $action: " . @{$args} . "\n"
    unless (grep { $_ == @{$args} } @counts);
};

$_loadConfig = sub {
  my $self = shift;
  # The devices and rules, as given in config.json, and the names for the
  # warnings, by key. Without them, the warnings have the keys.
  my ($devices, $rules, $names) = @_;
  # Start from a copy of the defaults, so the values from the file are not
  # written into the defaults themselves.
  my $config = dclone ($default_config);
  if (defined $devices && ref $devices ne 'HASH') {
    warn "Devices is not an object, ignored\n";
  }
  elsif (defined $devices) {
    foreach my $device (sort keys %{$devices}) {
      # The key is in the device's address on the web, where a dot or a slash
      # ends it, and is the name of its data folder.
      unless (length $device && $device !~ m{[./\x00-\x1f]}) {
        warn "Device '$device': a key can't be empty, or have a dot, a " .
          "slash, or a control character, ignored\n";
        next;
      }
      my $dconfig = $self->$_loadDeviceConfig (
        $device, $devices->{$device}, $names->{$device} // $device
      );
      next unless (defined $dconfig);
      $config->{Devices}{$device} = $dconfig;
    }
  }
  # The rules name devices, so they are loaded after them.
  $config->{Rules} = $self->$_loadRules ($rules, $config->{Devices}, $names)
    if (defined $rules);
  return $config;
};

$_loadDeviceConfig = sub {
  my $self = shift;
  my ($device, $d, $called) = @_;
  unless (ref $d eq 'HASH') {
    warn "Device $called is not an object, ignored\n";
    return;
  }
  # Check for a valid device type.
  unless (defined $d->{Type} && defined $SUPPORTED_DEVICES{$d->{Type}}) {
    my $type = $d->{Type} // 'none';
    warn "Device $called: unsupported device type $type, ignored\n";
    return;
  }
  # Copy the default configuration for the device.
  my $config = dclone ($SUPPORTED_DEVICES{$d->{Type}});
  # Copy the device specific configuration.
  $config->{Type} = $d->{Type};
  $config->{Name} = $device;
  $config->{Name} = $d->{Name} if (defined $d->{Name});
  # The driver takes the options in order.
  if (defined $d->{Options} &&
      (ref $d->{Options} ne 'ARRAY' || grep { ref } @{$d->{Options}})) {
    warn "Device $called: Options is not a list of values, ignored\n";
  }
  elsif (defined $d->{Options}) {
    $config->{Options} = $d->{Options};
  }
  if (defined $d->{Dashboard} && ref $d->{Dashboard} ne 'ARRAY') {
    warn "Device $called: Dashboard is not a list, ignored\n";
  }
  elsif (defined $d->{Dashboard}) {
    $config->{Dashboard} = $d->{Dashboard};
  }
  my $limits = $self->$_loadLimits ($called, $config, $d->{Limits});
  $config->{Limits} = $limits if (defined $limits);
  $self->$_loadFlowMeter ($called, $config, $d);
  return $config unless (defined $d->{Measurements});
  unless (ref $d->{Measurements} eq 'HASH') {
    warn "Device $called: Measurements is not an object, ignored\n";
    return $config;
  }
  # A device type without measurements has no Measure.
  my $types = $config->{Actions}{Measure} && $config->{Actions}{Measure}{Type};
  foreach my $type (sort keys %{$d->{Measurements}}) {
    my $given = $d->{Measurements}{$type};
    unless ($types && exists $types->{$type}) {
      warn "Device $called has no measurement $type, ignored\n";
      next;
    }
    my $what = "Device $called" . ($self->{forPage} ? ',' : '') . " $type";
    unless (ref $given eq 'HASH') {
      warn "$what is not an object, ignored\n";
      next;
    }
    my $settings = $types->{$type};
    # The unit comes first, as the numbers given are in it.
    my $unitOk = 1;
    if (defined $given->{Unit} && $given->{Unit} ne $settings->{Unit}) {
      my ($default, $unit) = ($settings->{Unit}, $given->{Unit});
      if ($default eq '' || !eval { convert (0, $default, $unit); 1 }) {
        $self->$_warn (
          "$what: unable to convert '$default' to '$unit'; " .
            "keeping '$default' and the default limits",
          "$what: the unit can't be changed to '$unit'"
        );
        $unitOk = 0;
      }
      else {
        # The default range, in the chosen unit (0 to 50 °C is 32 to 122 °F).
        $settings->{$_} = convert ($settings->{$_}, $default, $unit)
          foreach (qw (Minimum Maximum));
        $settings->{Unit} = $unit;
      }
    }
    foreach my $key (sort keys %{$given}) {
      my $value = $given->{$key};
      if (!$MEASUREMENT_SETTINGS{$key}) {
        warn "$what: unknown setting $key, ignored\n";
      }
      elsif ($key eq 'Unit') {
        # Done above.
      }
      elsif ($key eq 'Name') {
        if (defined $value && !ref $value && length $value) {
          $settings->{Name} = $value;
        }
        else {
          warn "$what: Name is not text, ignored\n";
        }
      }
      elsif ($key eq 'Format') {
        # One conversion for the value; %% is a percent sign.
        (my $conversions = $value // '') =~ s/%%//g;
        my $conversion = qr/%[-+ 0#]*\d*(?:\.\d+)?[diufFeEgGs]/;
        if (!ref $value && $conversions =~ /\A[^%]*$conversion[^%]*\z/) {
          $settings->{Format} = $value;
        }
        else {
          my $format = "$what: Format '" . ($value // '') . "' needs one";
          $self->$_warn (
            "$format % conversion; keeping '$settings->{Format}'",
            "$format number format, such as $settings->{Format}"
          );
        }
      }
      # The limits, which are in the chosen unit.
      elsif (!$unitOk) {
        # Already warned about the unit.
      }
      elsif (defined $value && !ref $value && looks_like_number ($value)) {
        $settings->{$key} = $value;
      }
      else {
        $self->$_warn ("$what: $key is not a number, ignored",
          "$what: {$key} is not a number");
      }
    }
  }
  return $config;
};

# Check the Limits of a device in config.json, and return the ones that can be
# used, or undef for a device that can't dispense. Each limit is optional.
$_loadLimits = sub {
  my $self = shift;
  my ($called, $config, $given) = @_;
  unless (exists $config->{Actions}{Dispense}) {
    $self->$_warn (
      "Device $called can't dispense, Limits ignored",
      "Device $called can't dispense, so it can't have Limits"
    ) if (defined $given);
    return;
  }
  my %limits;
  if (defined $given && ref $given ne 'HASH') {
    warn "Device $called: Limits is not an object, ignored\n";
  }
  elsif (defined $given) {
    foreach my $key (sort keys %{$given}) {
      my $value = $given->{$key};
      if (!$DOSE_LIMITS{$key}) {
        warn "Device $called: unknown limit $key, ignored\n";
      }
      elsif (defined $value && !ref $value && looks_like_number ($value) &&
          $value > 0) {
        $limits{$key} = $value;
      }
      else {
        $self->$_warn (
          "Device $called: limit $key is not a number above 0, ignored",
          "Device $called: {$key} is not a number above 0"
        );
      }
    }
  }
  return \%limits;
};

# Check the flow meter of a device in config.json, FlowMeterType or KValues,
# and keep the one given in the device's configuration, if it can be used.
# A device with a flow meter needs one of them: without, the device is left
# as it is.
$_loadFlowMeter = sub {
  my $self = shift;
  my ($called, $config, $d) = @_;
  my @given = grep { defined $d->{$_} } qw (FlowMeterType KValues);
  my $action = $config->{Actions}{FlowMeter};
  unless (@given) {
    $self->$_warn (
      "Device $called needs FlowMeterType or KValues; its flow meter is " .
        'left as it is',
      "Device $called: choose a flow meter"
    ) if (defined $action);
    return;
  }
  unless (defined $action) {
    my $settings = join ' and ', @given;
    $self->$_warn (
      "Device $called has no flow meter, $settings ignored",
      "Device $called has no flow meter, so it can't have $settings"
    );
    return;
  }
  if (@given == 2) {
    warn "Device $called: FlowMeterType and KValues can't both be given, " .
      "both ignored\n";
    return;
  }
  if (defined $d->{FlowMeterType}) {
    my $type = $d->{FlowMeterType};
    if (!ref $type && grep { $_ eq $type } @{$action->{Types}}) {
      $config->{FlowMeterType} = $type;
    }
    else {
      warn "Device $called: FlowMeterType '$type' is not one of " .
        join (', ', @{$action->{Types}}) . ", ignored\n";
    }
    return;
  }
  # A volume for a number of pulses, or a flow rate for a pulse rate.
  my $kValues = $d->{KValues};
  if (ref $kValues eq 'ARRAY' && !grep {
        ref $_ ne 'ARRAY' || @{$_} != 2 ||
        grep { !defined $_ || ref $_ || !looks_like_number ($_) } @{$_}
      } @{$kValues}) {
    $config->{KValues} = $kValues;
  }
  else {
    $self->$_warn (
      "Device $called: KValues is not a list of pairs of numbers, ignored",
      "Device $called: each K value needs two numbers"
    );
  }
};

# Check the rules in config.json against the loaded devices, and return the
# ones that can be used. A rule watches one limit of a measurement, and runs
# its responses when the reading passes that limit.
$_loadRules = sub {
  my $self = shift;
  my ($rules, $devices, $names) = @_;
  unless (ref $rules eq 'ARRAY') {
    warn "Rules is not a list, ignored\n";
    return [];
  }
  my @loaded;
  foreach my $n (1 .. @{$rules}) {
    my $rule = $rules->[$n - 1];
    my $what = "Rule $n";
    unless (ref $rule eq 'HASH') {
      warn "$what is not an object, ignored\n";
      next;
    }
    foreach my $key (sort keys %{$rule}) {
      warn "$what: unknown setting $key, ignored\n"
        unless ($RULE_SETTINGS{$key});
    }
    my ($device, $type, $limit) =
      map { $rule->{$_} // '' } qw (Device Measurement Limit);
    my $called = $names->{$device} // $device;
    # The page sends nothing for a choice that wasn't made.
    my ($missing) = grep { !length ($rule->{$_} // '') }
      qw (Device Measurement Limit);
    if ($self->{forPage} && defined $missing) {
      warn "$what: choose a " . lc ($missing) . "\n";
      next;
    }
    unless (exists $devices->{$device}) {
      $self->$_warn ("$what: no device '$called', ignored",
        "$what: there is no device $called");
      next;
    }
    # A device type without measurements has no Measure.
    my $measure = $devices->{$device}{Actions}{Measure};
    unless ($measure && exists $measure->{Type}{$type}) {
      warn "$what: device $called has no measurement '$type', ignored\n";
      next;
    }
    unless ($RULE_LIMITS{$limit}) {
      warn "$what: '$limit' is not a limit, ignored\n";
      next;
    }
    unless (defined $measure->{Type}{$type}{$limit}) {
      $self->$_warn ("$what: $called $type has no $limit, ignored",
        "$what: set the {$limit} of $type on the device $called first");
      next;
    }
    my %loaded = (Device => $device, Measurement => $type, Limit => $limit);
    my @given = ref $rule->{Responses} eq 'ARRAY' ? @{$rule->{Responses}} : ();
    my @responses;
    foreach my $i (1 .. @given) {
      my $comma = $self->{forPage} ? ',' : '';
      my $response = $self->$_loadResponse (
        "$what$comma response $i", $given[$i - 1], $devices, $names
      );
      push @responses, $response if (defined $response);
    }
    unless (@responses) {
      # On the page, each response has its own warning.
      if (!$self->{forPage}) {
        warn "$what: no responses, ignored\n";
      }
      elsif (!@given) {
        warn "$what: add a response\n";
      }
      next;
    }
    $loaded{Responses} = \@responses;
    push @loaded, \%loaded;
  }
  return \@loaded;
};

# Check one response of a rule, and return it, or undef if it can't be used.
$_loadResponse = sub {
  my $self = shift;
  my ($what, $response, $devices, $names) = @_;
  unless (ref $response eq 'HASH') {
    warn "$what is not an object, ignored\n";
    return;
  }
  my $action = $response->{Action} // '';
  my $settings = $RESPONSE_SETTINGS{$action};
  unless (!ref $action && $settings) {
    if ($self->{forPage} && $action eq '') {
      warn "$what: choose a response\n";
    }
    else {
      warn "$what: unknown action '$action', ignored\n";
    }
    return;
  }
  foreach my $key (sort keys %{$response}) {
    warn "$what: unknown setting $key, ignored\n" unless ($settings->{$key});
  }
  my %loaded = (Action => $action);
  if ($settings->{Device}) {
    my $device = $response->{Device} // '';
    my $called = $names->{$device} // $device;
    if ($self->{forPage} && $device eq '') {
      warn "$what: choose a pump\n";
      return;
    }
    unless (exists $devices->{$device}) {
      $self->$_warn ("$what: no device '$called', ignored",
        "$what: there is no device $called");
      return;
    }
    unless (exists $devices->{$device}{Actions}{Dispense}) {
      warn "$what: device $called can't dispense, ignored\n";
      return;
    }
    $loaded{Device} = $device;
  }
  if ($settings->{Value}) {
    my $value = $response->{Value};
    unless (defined $value && !ref $value && looks_like_number ($value) &&
        $value > 0) {
      $self->$_warn ("$what: Value is not a number above 0, ignored",
        "$what: {Value} is not a number above 0");
      return;
    }
    $loaded{Value} = $value;
  }
  my $delay = $response->{Delay};
  unless (
    defined $delay && !ref $delay && looks_like_number ($delay) && $delay >= 0
  ) {
    $self->$_warn ("$what: Delay is not a number of 0 or more, ignored",
      "$what: {Delay} is not a number of 0 or more");
    return;
  }
  $loaded{Delay} = $delay;
  return \%loaded;
};

# Warn with the first text for the log, or the second for the configuration
# page.
$_warn = sub {
  my $self = shift;
  my ($logged, $shown) = @_;
  warn $self->{forPage} ? "$shown\n" : "$logged\n";
};

# Compare two sets of loaded devices, and return the names of the devices
# that were added, changed, and removed, sorted, as { added, changed, removed }.
# Any change to a device's settings changes it, as its process has a copy.
$_changes = sub {
  my $self = shift;
  my ($old, $new, $timeZone, $dataFolder) = @_;
  # A new time zone or data folder changes every device.
  my $moved = (defined $timeZone && $timeZone ne $self->{timeZone}) ||
    (defined $dataFolder && $dataFolder ne $self->{dataFolder});
  my %changes = (added => [], changed => [], removed => []);
  foreach my $device (sort keys %{$old}) {
    if (!exists $new->{$device}) {
      push @{$changes{removed}}, $device;
    }
    # Mojo::JSON sorts the keys, so the same settings give the same text.
    elsif ($moved ||
        encode_json ($old->{$device}) ne encode_json ($new->{$device})) {
      push @{$changes{changed}}, $device;
    }
  }
  push @{$changes{added}}, grep { !exists $old->{$_} } sort keys %{$new};
  return \%changes;
};

# Execute a single action for a device, from its schedule or called by the
# main process, and return a promise of its result. Called from within the
# child subprocess. The driver is owned by this subprocess exclusively, so
# all device I/O is safe here regardless of whether it blocks.
$_executeAction = sub {
  my $self = shift;
  my ($device, $driver, $action, $loop, $stream, @args) = @_;
  my $promise = Mojo::Promise->new->ioloop ($loop);
  my @result;
  eval {
    # Respond to the action based on its type.
    if ($action eq 'Calibrate') {
      @result = $self->$_deviceCalibrate ($device, $driver, @args);
    }
    elsif ($action eq 'CalibrationExport') {
      @result = $self->$_deviceCalibrationExport ($device, $driver, @args);
    }
    elsif ($action eq 'CalibrationImport') {
      @result = $self->$_deviceCalibrationImport ($device, $driver, @args);
    }
    elsif ($action eq 'Capture') {
      @result = $self->$_deviceCapture ($device, $driver, @args);
    }
    elsif ($action eq 'Dispense') {
      @result = $self->$_deviceDispense ($device, $driver, @args);
    }
    elsif ($action eq 'DispenseConstant') {
      @result = $self->$_deviceDispenseConstant ($device, $driver, @args);
    }
    elsif ($action eq 'DispensePause') {
      @result = $self->$_deviceDispensePause ($device, $driver, @args);
    }
    elsif ($action eq 'DispensePauseStatus') {
      @result = $self->$_deviceDispensePauseStatus ($device, $driver, @args);
    }
    elsif ($action eq 'DispenseStop') {
      @result = $self->$_deviceDispenseStop ($device, $driver, @args);
    }
    elsif ($action eq 'DispensedTotalVolume') {
      @result = $self->$_deviceDispensedTotalVolume ($device, $driver, @args);
    }
    elsif ($action eq 'FlowMeter') {
      @result = $self->$_deviceFlowMeter ($device, $driver, @args);
    }
    elsif ($action eq 'Measure') {
      @result = $self->$_deviceMeasure ($device, $driver, $stream, @args);
    }
    # A plot answers later, with the promise of its drawing.
    elsif ($action eq 'HistoryPlot') {
      @result = $self->$_drawPlot (
        $device, $action, $_deviceHistoryPlot, $loop, @args
      );
    }
    elsif ($action eq 'GaugePlot') {
      @result = $self->$_drawPlot (
        $device, $action, $_deviceGaugePlot, $loop, @args
      );
    }
    else {
      die "Unknown action $action for device $device\n";
    }
    1;
  } or return $promise->reject ($@);
  return $promise->resolve (@result);
};

# Send a message to a device process, with an id, and return a promise of its
# answer. Takes the device, what the message asks for, as an error names it,
# the seconds to wait for the answer, the message, and optionally code to run
# just before it is sent, which rejects it if it dies, with its error and
# 'refused', to be told from a device that fails. Called from within the main
# process.
$_request = sub {
  my $self = shift;
  my ($device, $what, $timeout, $message, $before) = @_;
  my $promise = Mojo::Promise->new;
  return $promise->reject ("There is no device $device")
    unless (exists $self->{config}{Devices}{$device});
  my $name = $self->name ($device);
  return $promise->reject ("$name is not running")
    unless ($self->{ready}{$device});
  # Last, so that nothing it records is left unsent.
  if (defined $before) {
    eval { $before->(); 1 }
      or return $promise->reject ($@ =~ s/\n\z//r, 'refused');
  }
  $self->{lastId}++;
  my $id = $self->{lastId};
  my $timer = Mojo::IOLoop->timer ($timeout => sub {
    delete $self->{pending}{$id};
    $promise->reject ("$name did not answer $what within " .
      "$timeout seconds; it may still run");
  });
  $self->{pending}{$id} = {
    device => $device, name => $name, command => $what, promise => $promise,
    timer => $timer
  };
  $self->{streams}{$device}->write (encodeMessage ({ %{$message}, id => $id }));
  return $promise;
};

# Check a dose against the pump's largest dose, if it has one, and return its
# volume, or undef if it isn't a dose with an end, or die with why it can't be
# sent. Dispense and DispenseConstant dispense only with values: without them
# they are questions, and the device process refuses any other number of
# values.
$_doseVolume = sub {
  my $self = shift;
  my ($device, $command, @args) = @_;
  return unless (
    ($command eq 'Dispense' && (@args == 1 || @args == 2)) ||
    ($command eq 'DispenseConstant' && @args == 2)
  );
  my $limits = $self->{config}{Devices}{$device}{Limits} // {};
  my $name = $self->name ($device);
  # A dose without an end has no volume, so it can't be checked against a
  # limit, nor recorded.
  if (grep { defined $_ && /\A-?\*\z/ } @args) {
    die "$name can't dispense without an end, as its limits can't " .
      "be checked\n" if (%{$limits});
    return;
  }
  die "$name can't dispense '" . join (' ', map { $_ // '' } @args) .
    "': not a number\n"
    if (grep { !defined $_ || ref $_ || !looks_like_number ($_) } @args);
  # A rate is in mL a minute.
  my $volume = abs (
    $command eq 'DispenseConstant' ? $args[0] * $args[1] : $args[0]
  );
  die sprintf "%s can't dispense %g mL: its limit is %g mL a dose\n",
    $name, $volume, $limits->{Dose}
    if (defined $limits->{Dose} && $volume > $limits->{Dose});
  return $volume;
};

# Check a dose of the given volume against the pump's limit for the last 24
# hours, if it has one, given what the pump has dosed in them, or die with why
# it can't be sent.
$_checkDayLimit = sub {
  my $self = shift;
  my ($device, $volume, $dosed) = @_;
  my $day = ($self->{config}{Devices}{$device}{Limits} // {})->{Day};
  # Within a millionth of a mL, so that adding up fractions can't refuse the
  # dose that reaches the limit exactly.
  die sprintf "%s can't dispense %g mL: it has dispensed %g mL in the last " .
    "24 hours, and its limit is %g mL\n",
    $self->name ($device), $volume, $dosed, $day
    if (defined $day && $dosed + $volume > $day + 1e-6);
};

# Check a dose against the pump's limits, if it has any, and record it, or die
# with why it can't be sent.
$_recordDose = sub {
  my $self = shift;
  my ($device, $command, @args) = @_;
  my $volume = $self->$_doseVolume ($device, $command, @args);
  return unless (defined $volume);
  # Every pump's doses are recorded, so that a Day limit added later counts
  # the doses before it.
  my $folder = sprintf "%s/%s", $self->{settings}->dataFolder, $device;
  make_path ($folder);
  my $file = "$folder/doses.log";
  # Read and written under a lock, so that two doses can't both be checked
  # against the record before either is in it.
  open my $fh, '+>>:encoding(UTF-8)', $file
    or die "Unable to record the dose in $file: $!\n";
  flock $fh, LOCK_EX or die "Unable to record the dose in $file: $!\n";
  my $now = time;
  if (defined (($self->{config}{Devices}{$device}{Limits} // {})->{Day})) {
    seek $fh, 0, 0;
    my $dosed = $self->$_sumDoses ($fh, $now);
    unless (eval { $self->$_checkDayLimit ($device, $volume, $dosed); 1 }) {
      my $error = $@;
      $fh->close;
      die $error;
    }
  }
  my $time = DateTime->from_epoch (
    epoch => $now, time_zone => $self->{settings}->timeZone
  );
  print $fh join ("\t", $now, $time->rfc3339, $volume, "$command @args"), "\n";
  $fh->close or die "Unable to record the dose in $file: $!\n";
};

# Sum the volumes in a dose record, read from where it is, of the 24 hours
# before the given time.
$_sumDoses = sub {
  my $self = shift;
  my ($fh, $now) = @_;
  my $dosed = 0;
  while (my $line = <$fh>) {
    # The time in seconds comes first, so that a long record is quick to sum.
    my ($epoch, undef, $dose) = split /\t/, $line;
    $dosed += $dose if (
      looks_like_number ($epoch) && $epoch > $now - 24 * 60 * 60 &&
      defined $dose && looks_like_number ($dose)
    );
  }
  return $dosed;
};

# Handle a message from a device process. Called from within the main process.
$_receiveMessage = sub {
  my $self = shift;
  my ($device, $message) = @_;
  my $event = $message->{event} // '';
  if ($event eq 'ready') {
    $self->{ready}{$device} = 1;
    return;
  }
  if ($event eq 'measurement') {
    my %reading = map { $_ => $message->{$_} } qw (type time value unit);
    # Called one by one rather than with emit, so that a subscriber that dies
    # stops neither the others nor the messages after this one.
    my $subscribers = $self->subscribers ('measurement');
    foreach my $subscriber (@{$subscribers}) {
      eval { $self->$subscriber ($device, { %reading }); 1 }
        or warn "Error handling a measurement of $device: $@";
    }
    return;
  }
  # Nothing is waiting for a reply that came after its timeout.
  my $pending = delete $self->{pending}{$message->{id} // ''} or return;
  Mojo::IOLoop->remove ($pending->{timer});
  if (defined $message->{error}) {
    $pending->{promise}->reject ($message->{error});
  }
  else {
    $pending->{promise}->resolve (@{$message->{result}});
  }
};

# Forget the stream of a device process that stopped, and reject the commands
# it hasn't answered. Called from within the main process.
$_deviceStopped = sub {
  my $self = shift;
  my ($device) = @_;
  delete $self->{ready}{$device};
  delete $self->{streams}{$device};
  foreach my $id (sort { $a <=> $b } keys %{$self->{pending}}) {
    next unless ($self->{pending}{$id}{device} eq $device);
    my $pending = delete $self->{pending}{$id};
    Mojo::IOLoop->remove ($pending->{timer});
    $pending->{promise}->reject ("$pending->{name} stopped before it " .
      "answered $pending->{command}; it may have run");
  }
};

# Stop the process of a device: remove its watchers, so that it isn't
# restarted, then close its stream and send it SIGTERM, and wait up to 5
# seconds for it to finish. Called from within the main process.
$_stopDevice = sub {
  my $self = shift;
  my ($device) = @_;
  for my $id (@{$self->{loopid}{$device} // []}) {
    Mojo::IOLoop->remove ($id);
  }
  delete $self->{loopid}{$device};
  $self->{streams}{$device}->close if (defined $self->{streams}{$device});
  my $pid = delete $self->{pids}{$device};
  return unless (defined $pid);
  kill 'TERM', $pid;
  # A SIGCHLD from any child cuts a sleep short, so wait until a time rather
  # than for a number of sleeps. waitpid returns 0 while the child runs, its
  # PID once reaped, and -1 if it is no longer our child.
  my $deadline = time + 5;
  my $exited;
  while (1) {
    $exited = waitpid ($pid, WNOHANG) != 0;
    last if ($exited || time >= $deadline);
    sleep 1;
  }
  # Force kill only a child that is still running: once it has been reaped,
  # its PID may belong to another process.
  unless ($exited) {
    warn sprintf "Forcing kill of device subprocess for %s\n", $device;
    kill 'KILL', $pid;
    waitpid ($pid, 0);
  }
};

# Fork a persistent subprocess for a single device. The subprocess
# owns the device driver exclusively and runs its own Mojo::IOLoop
# to schedule recurring actions. The parent communicates with the
# subprocess via a Unix socket pair.
#
# If the subprocess exits unexpectedly, a recurring watcher in the
# parent will detect this and restart it automatically.
$_spawnDeviceProcess = sub {
  my $self = shift;
  my ($device) = @_;
  my $config = $self->{config}{Devices}{$device};

  # Create a Unix socket pair for parent <-> child communication.
  my ($parent_sock, $child_sock) = IO::Socket->socketpair (
    AF_UNIX, SOCK_STREAM, 0
  ) or die "socketpair failed: $!";

  my $pid = fork;
  die "fork failed: $!" unless defined $pid;

  if ($pid == 0) {
    ## Child process.

    # Close the parent side of the socket pair.
    $parent_sock->close;

    # Drop the parent's state for the other devices, so this process
    # neither holds their sockets open nor signals them in close.
    # Only the sockets are closed, not the streams, whose event loop is the
    # parent's.
    $_->handle->close foreach values %{$self->{streams}};
    $self->{streams} = {};
    $self->{pids} = {};
    $self->{loopid} = {};

    # Declare $loop early so the signal handler can reference it.
    my $loop;

    # Replace the parent's handlers so the driver gets closed cleanly.
    $SIG{INT} = $SIG{TERM} = sub { $loop->stop if defined $loop };

    # Initialize the device driver here in the child. The parent
    # never holds this handle, so there is no shared fd to corrupt.
    my $driver;
    eval {
      my $type = sprintf "Device::%s", $config->{Driver};
      $driver = $type->new (@{$config->{Options}});
    };
    if ($@) {
      warn sprintf "Error: Unable to initialize device %s.\n%s",
        $device, $@;
      $child_sock->close;
      POSIX::_exit (1);
    }

    # Create the device's data folder if needed.
    make_path ($self->{settings}->dataFolder . '/' . $device);

    # Create a fresh IOLoop instance for the child. Using the
    # singleton inherited from the parent risks stale state from
    # before the fork even after reset.
    $loop = Mojo::IOLoop->new;

    # Watch the socket: when the parent closes it, stop the loop
    # and exit cleanly. Timeout is set to 0 (unlimited) since this
    # is a long-lived internal socket, not a client connection —
    # the default inactivity timeout would kill the loop.
    my $stream = Mojo::IOLoop::Stream->new ($child_sock);
    $stream->timeout (0);
    $stream->on (close => sub { $loop->stop });
    # Run the commands from the parent. The driver blocks, so a command
    # waits for the current reading to finish, and never overlaps one.
    my $buffer = '';
    $stream->on (read => sub {
      my ($stream, $bytes) = @_;
      $buffer .= $bytes;
      foreach my $message (decodeMessages ($device, \$buffer)) {
        my $id = $message->{id};
        # Without an id there is no way to reply.
        unless (defined $id && !ref $id) {
          warn "Device $device: ignored a message without an id\n";
          next;
        }
        # The device is being calibrated until then: Measure doesn't save.
        if (exists $message->{calibrating}) {
          my $seconds = $message->{calibrating};
          if (defined $seconds && !ref $seconds && $seconds =~ /\A\d+\z/) {
            $self->{calibratingUntil} = time + $seconds;
            $stream->write (encodeMessage ({ id => $id, result => [] }));
          }
          else {
            $stream->write (encodeMessage ({ id => $id, error =>
              "Calibrating takes a whole number of seconds" }));
          }
          next;
        }
        my $command = $message->{command} // '';
        my $result = eval {
          die $self->name ($device) . " has no action '$command'\n"
            unless (exists $config->{Actions}{$command});
          my $args = $message->{args} // [];
          die "The arguments of $command are not a list\n"
            unless (ref $args eq 'ARRAY');
          die "The arguments of $command are not all text or numbers\n"
            if (grep { !defined $_ || ref $_ } @{$args});
          $self->$_executeAction (
            $device, $driver, $command, $loop, $stream, @{$args}
          );
        };
        # Refused here, it is answered the same way as a failed action.
        $result = Mojo::Promise->new->ioloop ($loop)->reject ($@)
          unless (defined $result);
        $result->then (
          sub {
            $stream->write (encodeMessage ({ id => $id, result => [@_] }));
          },
          sub {
            my ($error) = @_;
            # The place in the driver's code means nothing to the sender.
            $error =~ s/(?: at \S+ line \d+(?:, <.*> line \d+)?\.)?\n\z//;
            $stream->write (encodeMessage ({ id => $id, error => $error }));
          }
        );
      }
    });
    $stream->on (error => sub {
      my ($stream, $err) = @_;
      warn sprintf "Socket error in subprocess for %s: %s\n",
        $device, $err;
      $loop->stop;
    });
    $loop->stream ($stream);
    $stream->write (encodeMessage ({ event => 'ready' }));

    # Schedule all configured actions using the child's IOLoop. Nothing
    # waits for a scheduled run's result, so only its error is kept, in the
    # log.
    foreach my $action (@{$config->{DefaultActions}}) {
      my $run = sub {
        $self->$_executeAction (
          $device, $driver, $action, $loop, $stream
        )->catch (sub {
          my ($error) = @_;
          chomp $error;
          warn sprintf "Error in %s for %s: %s\n", $action, $device, $error;
        });
      };
      my $interval = $config->{Actions}{$action}{Interval};
      $loop->next_tick ($run);
      $loop->recurring ($interval => $run) if (defined $interval);
    }

    # Run the child's IOLoop. This blocks until the socket is closed
    # or the loop is stopped. Blocking I2C calls in the driver are
    # fine here since this process has nothing else to do.
    $loop->start unless $loop->is_running;

    # Clean up the driver before exiting.
    eval { $driver->close if defined $driver };
    warn sprintf "Error closing device %s: %s", $device, $@ if $@;
    $child_sock->close;
    # Skip the END blocks and destructors inherited from the parent.
    POSIX::_exit (0);
  }

  ## Parent process.

  # Close the child side of the socket pair.
  $child_sock->close;

  # Read the messages from the child. The web server runs in this event loop,
  # so the socket must never block.
  $parent_sock->blocking (0);
  my $stream = Mojo::IOLoop::Stream->new ($parent_sock);
  $stream->timeout (0);
  my $buffer = '';
  $stream->on (read => sub {
    my ($stream, $bytes) = @_;
    $buffer .= $bytes;
    $self->$_receiveMessage ($device, $_)
      foreach (decodeMessages ($device, \$buffer));
  });
  # Whether the driver had initialized, for the watcher below.
  my $wasReady;
  $stream->on (close => sub {
    $wasReady = $self->{ready}{$device};
    $self->$_deviceStopped ($device);
  });
  $stream->on (error => sub {
    my ($stream, $err) = @_;
    warn sprintf "Socket error in the main process for %s: %s\n",
      $device, $err;
  });
  Mojo::IOLoop->stream ($stream);

  # Record the child PID and the stream.
  $self->{pids}{$device}    = $pid;
  $self->{streams}{$device} = $stream;
  $self->{loopid}{$device}  = [];

  # Watch for the child exiting unexpectedly and restart it.
  my $watcher_id = Mojo::IOLoop->recurring (5 => sub {
    # waitpid returns 0 while the child runs, and its PID once it exits. If
    # the event loop is EV, it reaps the child first, and waitpid returns -1
    # without the exit status.
    if (waitpid ($pid, WNOHANG) != 0) {
      delete $self->{pids}{$device};
      # A plot the child was drawing may still hold the other end open, so
      # the stream doesn't always close by itself.
      $self->{streams}{$device}->close if (defined $self->{streams}{$device});
      # Remove this watcher before spawning so we do not accumulate
      # duplicate watchers across restarts.
      for my $id (@{$self->{loopid}{$device}}) {
        Mojo::IOLoop->remove ($id);
      }
      $self->{loopid}{$device} = [];
      unless ($wasReady) {
        warn sprintf "Device %s failed to initialize, not restarting.\n",
          $device;
        return;
      }
      warn sprintf
        "Device subprocess for %s exited unexpectedly, restarting.\n",
        $device;
      $self->$_spawnDeviceProcess ($device);
    }
  });
  push @{$self->{loopid}{$device}}, $watcher_id;
};

# Returns the time, value, and unit of a type's latest reading, as written,
# or nothing if there is no reading.
$_latestLine = sub {
  my $self = shift;
  my ($device, $type) = @_;
  my $file = sprintf "%s/%s/%s.txt",
    $self->{settings}->dataFolder, $device, $type;
  # There is no file until the first reading.
  open my $fh, '<:encoding(UTF-8)', $file or return;
  my $line = <$fh>;
  $fh->close;
  return unless (defined $line && $line =~ /\S/);
  $line =~ s/[\r\n]+\z//;
  return split /\t/, $line, -1;
};

# The folder of a device's calibration backups.
$_calibrationFolder = sub {
  my $self = shift;
  my ($device) = @_;
  return sprintf "%s/%s/calibration", $self->{settings}->dataFolder, $device;
};

# Read one of a device's backups, by its name, and check it. Dies unless it is
# a backup: the name is checked first, so that it can't reach another folder.
$_readBackup = sub {
  my $self = shift;
  my ($device, $name) = @_;
  my $of = 'of ' . $self->name ($device);
  die "There is no backup $name $of\n" unless (
    defined $name && $name =~ /\A\d{4}-\d\d-\d\dT\d\d-\d\d-\d\d(?:-\d+)?\z/
  );
  my $file = $self->$_calibrationFolder ($device) . "/$name.json";
  open my $fh, '<:raw', $file
    or die "There is no backup $name $of\n";
  my $json = do { local $/; <$fh> };
  $fh->close;
  my $backup = eval { decode_json ($json) };
  my $ok = ref $backup eq 'HASH' && ref $backup->{Calibration} eq 'ARRAY' &&
    !grep {
      !defined $_ || ref $_ || !/\A[0-9A-F]{1,12}\z/i
    } @{$backup->{Calibration}};
  $ok &&= !grep {
    !defined $backup->{$_} || ref $backup->{$_}
  } qw (Time User Change);
  die "Backup $name $of is not a calibration\n" unless ($ok);
  return $backup;
};

1;
