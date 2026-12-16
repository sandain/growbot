=encoding utf8

=head1 NAME

GrowBot::Model::DeviceManager

=head1 SYNOPSIS



=head1 DESCRIPTION



=head2 Methods

=over 12

=item C<new>

Returns a new GrowBot::Model::DeviceManager.

=item C<start>

Starts the GrowBot device manager. Each device is managed by a
dedicated subprocess that owns the device driver exclusively.

=item C<close>

Closes the GrowBot device input/output. Signals all device
subprocesses to exit and waits for them to finish.

=item C<command>

Takes a device, a command, and the command's arguments, and has the device
process run it. The commands are the actions with C<Arguments> that are listed
for each device type in C<%SUPPORTED_DEVICES>. Returns a L<Mojo::Promise>, which
is resolved with the values the command returns, or rejected with an error.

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

=item C<currentReading>

Takes a device and one of its measurement types, and returns the latest
reading as { time, value, unit }, converted to the type's display unit, or
undef if there is no reading yet. The value is undef if the reading was
skipped. A type without a unit, such as pH, is returned as read. Dies if the
device has no such type, or if the reading can't be converted.

=item C<reportedTypes>

Takes a device, and returns its measurement types that were in its latest
measurement, sorted. A device may report only some of its types, such as
the outputs turned on in an Atlas Scientific device. Returns nothing before
the first reading.

=item C<listen>

Returns the URLs the web server listens on, from C<Listen> in config.json.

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

=head1 DEPENDENCIES

GrowBot::Model::DeviceManager requires Perl version 5.14 or later.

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

use v5.14;
use strict;
use warnings;
use utf8;
use parent 'Mojo::EventEmitter';
use open qw (:std :utf8);
use Mojo::IOLoop;
use Mojo::IOLoop::Stream;
use Mojo::IOLoop::Subprocess;
use Mojo::JSON qw (from_json);
use Mojo::Promise;
use Cwd;
use DateTime;
use DateTime::Format::ISO8601;
use File::Path qw (make_path);
use IO::Socket;
use POSIX qw (WNOHANG);
use Scalar::Util qw (looks_like_number);
use Storable qw (dclone);
use UnitConversion qw (convert);

use GrowBot::Model::Message qw (encodeMessage decodeMessages);
use Device::Bosch280;
use Device::AtlasScientific;
use Device::lm_sensors;
use GaugePlot;
use ScatterPlot;

my $default_config = {
  "AppName"    => "GrowBot",
  "Version"    => 0.3,
  "TimeZone"   => "UTC",
  "DataFolder" => getcwd . "/data",
  "Listen"     => [ "http://*:8080" ],
  "Devices"    => { },
  "Rules"      => [ ]
};

# The device types. An action with Arguments can be sent to the device process
# as a command. Arguments lists how many values the command may have, and the
# driver checks the values. A command that takes a setting returns the current
# one when it has no arguments. CalibrationImport takes the strings from
# CalibrationExport, and how many there are depends on the device. Timeout is
# how many seconds to wait for the answer, if not 10. A calibration import waits
# for the device to restart, then reads the calibration back.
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
      "Calibrate" => { "Arguments" => [ 0, 1 ], "Timeout" => 30 },
      "CalibrationExport" => { "Arguments" => [ 0 ], "Timeout" => 30 },
      "CalibrationImport" => { "Arguments" => [ 1 .. 99 ], "Timeout" => 60 },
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
      "Calibrate" => { "Arguments" => [ 0, 1, 2 ], "Timeout" => 30 },
      "CalibrationExport" => { "Arguments" => [ 0 ], "Timeout" => 30 },
      "CalibrationImport" => { "Arguments" => [ 1 .. 99 ], "Timeout" => 60 },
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
      "Calibrate" => { "Arguments" => [ 0, 1, 2 ], "Timeout" => 30 },
      "CalibrationExport" => { "Arguments" => [ 0 ], "Timeout" => 30 },
      "CalibrationImport" => { "Arguments" => [ 1 .. 99 ], "Timeout" => 60 },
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
      "Calibrate" => { "Arguments" => [ 0, 1 ], "Timeout" => 30 },
      "CalibrationExport" => { "Arguments" => [ 0 ], "Timeout" => 30 },
      "CalibrationImport" => { "Arguments" => [ 1 .. 99 ], "Timeout" => 60 },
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
      "Calibrate" => { "Arguments" => [ 0, 1 ], "Timeout" => 30 },
      "CalibrationExport" => { "Arguments" => [ 0 ], "Timeout" => 30 },
      "CalibrationImport" => { "Arguments" => [ 1 .. 99 ], "Timeout" => 60 },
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
      "Calibrate" => { "Arguments" => [ 0, 1 ], "Timeout" => 30 },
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
      "Calibrate" => { "Arguments" => [ 0, 1 ], "Timeout" => 30 },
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
      "Calibrate" => { "Arguments" => [ 0, 1 ], "Timeout" => 30 },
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
    "DefaultActions" => [ "Measure", "HistoryPlot", "GaugePlot" ]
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
      # Calibrates at once: the device has no way to ask if it is calibrated.
      "Calibrate" => { "Arguments" => [ 0 ], "Timeout" => 30 },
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
      "Calibrate" => { "Arguments" => [ 0, 1 ], "Timeout" => 30 },
      "Dispense" => { "Arguments" => [ 0, 1, 2 ] },
      # A rate needs a time: the driver takes a rate alone as a question.
      "DispenseConstant" => { "Arguments" => [ 0, 2 ] },
      "DispensePause" => { "Arguments" => [ 0 ] },
      "DispensePauseStatus" => { "Arguments" => [ 0 ] },
      "DispenseStop" => { "Arguments" => [ 0 ] },
      "DispensedTotalVolume" => { "Arguments" => [ 0 ] },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [],
    "DefaultActions" => [ "HistoryPlot", "GaugePlot" ]
  },
  "EZO_PMPL" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Calibrate" => { "Arguments" => [ 0, 1 ], "Timeout" => 30 },
      "Dispense" => { "Arguments" => [ 0, 1, 2 ] },
      # A rate needs a time: the driver takes a rate alone as a question.
      "DispenseConstant" => { "Arguments" => [ 0, 2 ] },
      "DispensePause" => { "Arguments" => [ 0 ] },
      "DispensePauseStatus" => { "Arguments" => [ 0 ] },
      "DispenseStop" => { "Arguments" => [ 0 ] },
      "DispensedTotalVolume" => { "Arguments" => [ 0 ] },
      "HistoryPlot" => {
        "Interval" => 60
      },
      "GaugePlot" => {
        "Interval" => 30
      }
    },
    "Dashboard" => [],
    "DefaultActions" => [ "HistoryPlot", "GaugePlot" ]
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
  }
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
  Device Measurement Limit Hysteresis MinimumInterval Responses
);

# The settings of each kind of response. Delay is the number of seconds the
# reading must stay past the limit before the response runs.
my %RESPONSE_SETTINGS = (
  EmailAdmin => { map { $_ => 1 } qw (Action Delay) },
  Dispense   => { map { $_ => 1 } qw (Action Device Value Delay) }
);

our @EXPORT_OK = qw ();

# Private methods. Defined below.
my $_deviceMeasure;
my $_deviceHistoryPlot;
my $_deviceGaugePlot;
my $_loadConfig;
my $_loadDeviceConfig;
my $_loadRules;
my $_loadResponse;
my $_executeAction;
my $_receiveMessage;
my $_deviceStopped;
my $_spawnDeviceProcess;
my $_latestLine;


## Public methods.

sub new {
  my $class = shift;
  die "Usage: $class->new ('config.json')" unless (@_ == 1);
  my ($configFile) = @_;
  # Bless ourselves with our class.
  my $self = bless {
    config  => undef,
    pids    => {},
    streams => {},
    loopid  => {},
    # The devices that are ready for commands.
    ready   => {},
    # The commands waiting for an answer, by id, and the last id used.
    pending => {},
    lastId  => 0
  }, $class;
  # Load the configuration file.
  $self->{configFile} = $configFile;
  $self->{config} = $self->$_loadConfig ();
  return $self;
}

sub close {
  my $self = shift;
  # Remove parent-side IOLoop watchers.
  foreach my $device (keys %{$self->{loopid}}) {
    for my $id (@{$self->{loopid}{$device}}) {
      Mojo::IOLoop->remove ($id);
    }
  }
  # Signal each device subprocess to exit by closing its stream
  # and sending SIGTERM, then wait up to 5 seconds for it to finish.
  foreach my $device (keys %{$self->{pids}}) {
    $self->{streams}{$device}->close if (defined $self->{streams}{$device});
    if (defined $self->{pids}{$device}) {
      my $pid = $self->{pids}{$device};
      kill 'TERM', $pid;
      # A SIGCHLD from any child cuts a sleep short, so wait until a time
      # rather than for a number of sleeps. waitpid returns 0 while the child
      # runs, its PID once reaped, and -1 if it is no longer our child.
      my $deadline = time + 5;
      my $exited;
      while (1) {
        $exited = waitpid ($pid, WNOHANG) != 0;
        last if ($exited || time >= $deadline);
        sleep 1;
      }
      # Force kill only a child that is still running: once it has been
      # reaped, its PID may belong to another process.
      unless ($exited) {
        warn sprintf "Forcing kill of device subprocess for %s\n",
          $device;
        kill 'KILL', $pid;
        waitpid ($pid, 0);
      }
      delete $self->{pids}{$device};
    }
  }
  # Note: Mojo::IOLoop->stop_gracefully is intentionally NOT called
  # here. In the merged app the IOLoop belongs to Mojolicious. In the
  # standalone growbot script the IOLoop is stopped naturally when
  # the last watcher is removed.
}

sub wait {
  my $self = shift;
  Mojo::IOLoop->start unless Mojo::IOLoop->is_running;
}

sub start {
  my $self = shift;
  foreach my $device (keys %{$self->{config}{Devices}}) {
    $self->$_spawnDeviceProcess ($device);
  }
}

sub name {
  my $self = shift;
  return $self->{config}{AppName};
}

sub version {
  my $self = shift;
  return $self->{config}{Version};
}

sub dataFolder {
  my $self = shift;
  return $self->{config}{DataFolder};
}

sub timeZone {
  my $self = shift;
  return $self->{config}{TimeZone};
}

sub listen {
  my $self = shift;
  return @{$self->{config}{Listen}};
}

sub devices {
  my $self = shift;
  return keys %{$self->{config}->{Devices}};
}

sub command {
  my $self = shift;
  my ($device, $command, @args) = @_;
  my $promise = Mojo::Promise->new;
  return $promise->reject ("There is no device $device")
    unless (exists $self->{config}{Devices}{$device});
  return $promise->reject ("Device $device is not running")
    unless ($self->{ready}{$device});
  $self->{lastId}++;
  my $id = $self->{lastId};
  my $action = $self->{config}{Devices}{$device}{Actions}{$command} // {};
  my $timeout = $action->{Timeout} // 10;
  my $timer = Mojo::IOLoop->timer ($timeout => sub {
    delete $self->{pending}{$id};
    $promise->reject ("Device $device did not answer $command within " .
      "$timeout seconds; it may still run");
  });
  $self->{pending}{$id} = {
    device => $device, command => $command, promise => $promise, timer => $timer
  };
  $self->{streams}{$device}->write (encodeMessage ({
    id => $id, command => $command, args => \@args
  }));
  return $promise;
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
  $unit //= '';
  my $display = $devices->{$device}{Actions}{Measure}{Type}{$type}{Unit} // '';
  # A measurement without a unit, such as pH, is shown as it is.
  if (defined $value && $display ne '' && $unit ne $display) {
    die "Reading of $device $type is not a number: $value\n"
      unless (looks_like_number ($value));
    my $converted = eval { convert ($value, $unit, $display) };
    die "Unable to convert $device $type from '$unit' to '$display'\n"
      unless (defined $converted);
    $value = $converted;
  }
  return { time => $time, value => $value, unit => $display };
}

sub reportedTypes {
  my $self = shift;
  my ($device) = @_;
  my $types = $self->{config}{Devices}{$device}{Actions}{Measure}{Type} // {};
  # One measurement writes all of its types with the same time, so a type
  # with an older latest reading is one the device no longer reports.
  my %epoch;
  foreach my $type (keys %{$types}) {
    my ($time) = $self->$_latestLine ($device, $type) or next;
    my $epoch = eval { DateTime::Format::ISO8601->parse_datetime ($time)->epoch };
    $epoch{$type} = $epoch if (defined $epoch);
  }
  return () unless (%epoch);
  my ($latest) = sort { $b <=> $a } values %epoch;
  return sort grep { $epoch{$_} == $latest } keys %epoch;
}

## Private methods.

# _deviceMeasure
# Perform a hardware read using the provided driver, then write the
# result to the daily log file and the most-recent measurement file.
# Uses a temp-file-and-rename pattern for the recent file so the web
# layer never reads a partially written file. Then tell the main process,
# over the provided stream.
$_deviceMeasure = sub {
  my $self = shift;
  my ($device, $driver, $stream) = @_;
  my $folder = $self->{config}{DataFolder} . '/' . $device;
  my $now = DateTime->now (time_zone => $self->{config}{TimeZone});
  my $measure = eval { $driver->measure };
  if ($@) {
    warn sprintf "Error measuring %s: %s\n", $device, $@;
    return;
  }
  foreach my $type (sort keys %{$measure}) {
    # Append the measurement to the current day's file.
    my $dayfile = sprintf "%s/%s-%s.txt", $folder, $type, $now->date;
    open my $dayfh, '>>', $dayfile
      or do { warn "Can't output sensor data: $!\n"; next };
    printf $dayfh "%s\t%s\t%s\n",
      $now->rfc3339, $measure->{$type}{value}, $measure->{$type}{unit};
    $dayfh->close;
    # Write the measurement to the most recent measure file via
    # temp-file-and-rename to prevent the web layer from ever
    # reading a partially written file.
    my $recentfile = sprintf "%s/%s.txt", $folder, $type;
    open my $recentfh, '>', $recentfile . ".tmp"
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
};

$_deviceHistoryPlot = sub {
  my $self = shift;
  my ($device) = @_;
  my $config = $self->{config}{Devices}{$device};
  my $folder = $self->{config}{DataFolder} . '/' . $device;
  my $now = DateTime->now (time_zone => $self->{config}{TimeZone});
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
      folder => $self->{config}{DataFolder},
      device => $device,
      type => $type,
      unit => $unit,
      timeZone => $self->{config}{TimeZone},
      xmlTag => 0,
      xlim => [ $start, $end ],
      ylim => [ $min, $max ],
      warnLim => [ $warnMin, $warnMax ],
      errorLim => [ $errorMin, $errorMax ]
    );
    my $file = sprintf "%s/%s-history", $folder, $type;
    # Write the svg data to a temporary file.
    open my $fh, '>', $file . ".tmp" or warn "Can't output sensor data: $!\n";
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
  my $folder = $self->{config}{DataFolder} . '/' . $device;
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
    open my $fh, '>', $file . ".tmp" or warn "Can't output sensor data: $!\n";
    print $fh $painter->paint;
    $fh->close;
    # Rename the temporary file.
    rename $file . ".tmp", $file . ".svg";
  }
};

$_loadConfig = sub {
  my $self = shift;
  # Start from a copy of the defaults, so the values from the file are not
  # written into the defaults themselves.
  my $config = dclone ($default_config);
  # Load the configuration in the provided file.
  open my $fh, '<', $self->{configFile} or
    die "Error: Unable to open configuration file: $!";
  my $c = from_json (join "", <$fh>);
  $fh->close;
  # Copy values from the provided configuration.
  $config->{AppName} = $c->{AppName} if (defined $c->{AppName});
  $config->{AdminEmail} = $c->{AdminEmail} if (defined $c->{AdminEmail});
  $config->{Version} = $c->{Version} if (defined $c->{Version});
  $config->{TimeZone} = $c->{TimeZone} if (defined $c->{TimeZone});
  $config->{DataFolder} = $c->{DataFolder} if (defined $c->{DataFolder});
  # Where the web server listens: one URL, or a list of them.
  if (defined $c->{Listen}) {
    my @listen = ref $c->{Listen} eq 'ARRAY' ? @{$c->{Listen}} : ($c->{Listen});
    if (@listen && !grep { ref $_ || !m{\Ahttps?://} } @listen) {
      $config->{Listen} = \@listen;
    }
    else {
      warn "Listen is not a URL or a list of URLs, ignored\n";
    }
  }
  if (defined $c->{Devices}) {
    foreach my $device (keys %{$c->{Devices}}) {
      my $dconfig = $self->$_loadDeviceConfig ($device, $c->{Devices}{$device});
      next unless (defined $dconfig);
      $config->{Devices}{$device} = $dconfig;
    }
  }
  # The rules name devices, so they are loaded after them.
  $config->{Rules} = $self->$_loadRules ($c->{Rules}, $config->{Devices})
    if (defined $c->{Rules});
  return $config;
};

$_loadDeviceConfig = sub {
  my $self = shift;
  my ($device, $d) = @_;
  # Check for a valid device type.
  unless (defined $d->{Type} && defined $SUPPORTED_DEVICES{$d->{Type}}) {
    warn sprintf "Error: Unsupported device type %s\n", $d->{Type};
    return;
  }
  # Copy the default configuration for the device.
  my $config = dclone ($SUPPORTED_DEVICES{$d->{Type}});
  # Copy the device specific configuration.
  $config->{Type} = $d->{Type};
  $config->{Name} = $device;
  $config->{Name} = $d->{Name} if (defined $d->{Name});
  $config->{Options} = $d->{Options} if (defined $d->{Options});
  $config->{Dashboard} = $d->{Dashboard}
      if (defined $d->{Dashboard} && ref $d->{Dashboard} eq 'ARRAY');
  return $config unless (defined $d->{Measurements});
  unless (ref $d->{Measurements} eq 'HASH') {
    warn "Device $device: Measurements is not an object, ignored\n";
    return $config;
  }
  # A device type without measurements, such as a pump, has no Measure.
  my $types = $config->{Actions}{Measure} && $config->{Actions}{Measure}{Type};
  foreach my $type (sort keys %{$d->{Measurements}}) {
    my $given = $d->{Measurements}{$type};
    # Checked with exists, so that an unknown type isn't added.
    unless ($types && exists $types->{$type}) {
      warn "Device $device has no measurement $type, ignored\n";
      next;
    }
    unless (ref $given eq 'HASH') {
      warn "Device $device $type is not an object, ignored\n";
      next;
    }
    my $settings = $types->{$type};
    # The unit comes first, as the numbers given are in it.
    my $unitOk = 1;
    if (defined $given->{Unit} && $given->{Unit} ne $settings->{Unit}) {
      my ($default, $unit) = ($settings->{Unit}, $given->{Unit});
      if ($default eq '' || !eval { convert (0, $default, $unit); 1 }) {
        warn "Device $device $type: unable to convert '$default' to '$unit'; " .
          "keeping '$default' and the default limits\n";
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
        warn "Device $device $type: unknown setting $key, ignored\n";
      }
      elsif ($key eq 'Unit') {
        # Done above.
      }
      elsif ($key eq 'Name') {
        if (defined $value && !ref $value && length $value) {
          $settings->{Name} = $value;
        }
        else {
          warn "Device $device $type: Name is not text, ignored\n";
        }
      }
      elsif ($key eq 'Format') {
        # One conversion for the value; %% is a percent sign.
        (my $conversions = $value // '') =~ s/%%//g;
        if (!ref $value &&
            $conversions =~ /\A[^%]*%[-+ 0#]*\d*(?:\.\d+)?[diufFeEgGs][^%]*\z/) {
          $settings->{Format} = $value;
        }
        else {
          warn "Device $device $type: Format '" . ($value // '') .
            "' needs one % conversion; keeping '$settings->{Format}'\n";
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
        warn "Device $device $type: $key is not a number, ignored\n";
      }
    }
  }
  return $config;
};

# _loadRules
# Check the rules in config.json against the loaded devices, and return the
# ones that can be used. A rule watches one limit of a measurement, and runs
# its responses when the reading passes that limit.
$_loadRules = sub {
  my $self = shift;
  my ($rules, $devices) = @_;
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
    unless (exists $devices->{$device}) {
      warn "$what: no device '$device', ignored\n";
      next;
    }
    # A device type without measurements, such as a pump, has no Measure.
    my $measure = $devices->{$device}{Actions}{Measure};
    unless ($measure && exists $measure->{Type}{$type}) {
      warn "$what: device $device has no measurement '$type', ignored\n";
      next;
    }
    unless ($RULE_LIMITS{$limit}) {
      warn "$what: '$limit' is not a limit, ignored\n";
      next;
    }
    unless (defined $measure->{Type}{$type}{$limit}) {
      warn "$what: $device $type has no $limit, ignored\n";
      next;
    }
    my %loaded = (Device => $device, Measurement => $type, Limit => $limit);
    # The hysteresis is in the measurement's display unit; the shortest time
    # between triggers is in seconds.
    foreach my $key (qw (Hysteresis MinimumInterval)) {
      next unless (defined $rule->{$key});
      if (!ref $rule->{$key} && looks_like_number ($rule->{$key}) &&
          $rule->{$key} >= 0) {
        $loaded{$key} = $rule->{$key};
      }
      else {
        warn "$what: $key is not a number of 0 or more, ignored\n";
      }
    }
    my @given = ref $rule->{Responses} eq 'ARRAY' ? @{$rule->{Responses}} : ();
    my @responses;
    foreach my $i (1 .. @given) {
      my $response =
        $self->$_loadResponse ("$what response $i", $given[$i - 1], $devices);
      push @responses, $response if (defined $response);
    }
    unless (@responses) {
      warn "$what: no responses, ignored\n";
      next;
    }
    $loaded{Responses} = \@responses;
    push @loaded, \%loaded;
  }
  return \@loaded;
};

# _loadResponse
# Check one response of a rule, and return it, or undef if it can't be used.
$_loadResponse = sub {
  my $self = shift;
  my ($what, $response, $devices) = @_;
  unless (ref $response eq 'HASH') {
    warn "$what is not an object, ignored\n";
    return;
  }
  my $action = $response->{Action} // '';
  my $settings = $RESPONSE_SETTINGS{$action};
  unless (!ref $action && $settings) {
    warn "$what: unknown action '$action', ignored\n";
    return;
  }
  foreach my $key (sort keys %{$response}) {
    warn "$what: unknown setting $key, ignored\n" unless ($settings->{$key});
  }
  my %loaded = (Action => $action);
  if ($settings->{Device}) {
    my $device = $response->{Device} // '';
    unless (exists $devices->{$device}) {
      warn "$what: no device '$device', ignored\n";
      return;
    }
    unless (exists $devices->{$device}{Actions}{Dispense}) {
      warn "$what: device $device can't dispense, ignored\n";
      return;
    }
    $loaded{Device} = $device;
  }
  if ($settings->{Value}) {
    my $value = $response->{Value};
    unless (defined $value && !ref $value && looks_like_number ($value) &&
        $value > 0) {
      warn "$what: Value is not a number above 0, ignored\n";
      return;
    }
    $loaded{Value} = $value;
  }
  # A response with a bad delay is dropped, rather than run without waiting.
  if (defined $response->{Delay}) {
    my $delay = $response->{Delay};
    unless (!ref $delay && looks_like_number ($delay) && $delay >= 0) {
      warn "$what: Delay is not a number of 0 or more, ignored\n";
      return;
    }
    $loaded{Delay} = $delay;
  }
  return \%loaded;
};

# _executeAction
# Execute a single action for a device. Called from within the child
# subprocess. The driver is owned by this subprocess exclusively, so
# all device I/O is safe here regardless of whether it blocks. Returns
# what the device answers to a command.
#
# A busy flag prevents overlapping executions of the same plot.
$_executeAction = sub {
  my $self = shift;
  my ($device, $driver, $action, $loop, $stream, @args) = @_;
  my $actions = $self->{config}{Devices}{$device}{Actions};

  # Skip a plot that is still being drawn from its last interval.
  return if ($self->{busy}{$device}{$action});

  # A command is the driver's method of the same name, except for Calibrate.
  if (exists $actions->{$action}{Arguments}) {
    my $method = $action eq 'Calibrate' ? 'calibration' : lcfirst $action;
    return $driver->$method (@args);
  }
  elsif ($action eq 'Measure') {
    $self->$_deviceMeasure ($device, $driver, $stream);
  }
  elsif ($action eq 'HistoryPlot') {
    $self->{busy}{$device}{$action} = 1;
    Mojo::IOLoop::Subprocess->new (ioloop => $loop)->run (
      sub { $self->$_deviceHistoryPlot ($device) },
      sub {
        my ($subprocess, $err) = @_;
        warn sprintf "Error in HistoryPlot for %s: %s\n", $device, $err
          if $err;
        $self->{busy}{$device}{$action} = 0;
      }
    );
  }
  elsif ($action eq 'GaugePlot') {
    $self->{busy}{$device}{$action} = 1;
    Mojo::IOLoop::Subprocess->new (ioloop => $loop)->run (
      sub { $self->$_deviceGaugePlot ($device) },
      sub {
        my ($subprocess, $err) = @_;
        warn sprintf "Error in GaugePlot for %s: %s\n", $device, $err
          if $err;
        $self->{busy}{$device}{$action} = 0;
      }
    );
  }
  else {
    warn sprintf "Unknown action %s for device %s\n", $action, $device;
  }
};

# _receiveMessage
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

# _deviceStopped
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
    $pending->{promise}->reject ("Device $device stopped before it answered " .
      "$pending->{command}; it may have run");
  }
};

# _spawnDeviceProcess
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
    make_path ($self->{config}{DataFolder} . '/' . $device);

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
        my $reply = { id => $id };
        eval {
          my $command = $message->{command} // '';
          my $action = $config->{Actions}{$command} // {};
          die "Device $device has no command '$command'\n"
            unless (defined $action->{Arguments});
          my $args = $message->{args} // [];
          die "The arguments of $command are not a list\n"
            unless (ref $args eq 'ARRAY');
          die "The arguments of $command are not all text or numbers\n"
            if (grep { !defined $_ || ref $_ } @{$args});
          die "Wrong number of arguments for $command: " . @{$args} . "\n"
            unless (grep { $_ == @{$args} } @{$action->{Arguments}});
          $reply->{result} = [
            $self->$_executeAction (
              $device, $driver, $command, $loop, $stream, @{$args}
            )
          ];
          1;
        } or do {
          # The place in the driver's code means nothing to the sender.
          ($reply->{error} = $@) =~
            s/(?: at \S+ line \d+(?:, <.*> line \d+)?\.)?\n\z//;
        };
        $stream->write (encodeMessage ($reply));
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

    # Schedule all configured actions using the child's IOLoop.
    foreach my $action (@{$config->{DefaultActions}}) {
      if (defined $config->{Actions}{$action}{Interval}) {
        my $interval = $config->{Actions}{$action}{Interval};
        $loop->recurring (
          $interval => sub {
            $self->$_executeAction (
              $device, $driver, $action, $loop, $stream
            );
          }
        );
      }
      else {
        $loop->next_tick (sub {
          $self->$_executeAction (
            $device, $driver, $action, $loop, $stream
          );
        });
      }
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

# _latestLine
# Returns the time, value, and unit of a type's latest reading, as written,
# or nothing if there is no reading.
$_latestLine = sub {
  my $self = shift;
  my ($device, $type) = @_;
  my $file = sprintf "%s/%s/%s.txt", $self->{config}{DataFolder}, $device, $type;
  # There is no file until the first reading.
  open my $fh, '<', $file or return;
  my $line = <$fh>;
  $fh->close;
  return unless (defined $line && $line =~ /\S/);
  $line =~ s/[\r\n]+\z//;
  return split /\t/, $line, -1;
};

1;
