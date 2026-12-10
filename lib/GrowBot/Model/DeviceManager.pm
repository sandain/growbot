=encoding utf8

=head1 NAME

GrowBot::Model::DeviceManager

=head1 SYNOPSIS



=head1 DESCRIPTION



=head2 Methods

=over 12

=item C<new>

Returns a new GrowBot::Model::DeviceManager.

=item C<close>

Closes the GrowBot device input/output.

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
use open qw (:std :utf8);
use Mojo::IOLoop;
use Mojo::JSON qw (from_json);
use Cwd;
use DateTime;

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
  "Devices"    => { }
};

my %SUPPORTED_DEVICES = (
  "EZO_RTD" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Measure" => {
        "Type" => {
          "temperature" => {
            "Name" => "Temperature",
            "Unit" => "°C",
            "Format" => "%d",
            "Minimum" => 0,
            "Maximum" => 50
          }
        },
        "Interval" => 30
      },
      "Calibrate" => {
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
            "Format" => "%d",
            "Minimum" => 0.07,
            "Maximum" => 500000
          },
          "total_dissolved_solids" => {
            "Name" => "TDS",
            "Unit" => "PPM",
            "Format" => "%d",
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
            "Format" => "%.1f",
            "Minimum" => 1.00,
            "Maximum" => 1.30
          }
        },
        "Interval" => 30
      },
      "Calibrate" => {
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
  "EZO_PMP" => {
    "Driver" => "AtlasScientific",
    "Actions" => {
      "Calibrate" => {
      },
      "Dispense" => {
      },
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
      "Calibrate" => {
      },
      "Dispense" => {
      },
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
            "Format" => "%d",
            "Minimum" => 0,
            "Maximum" => 50
          },
          "pressure" => {
            "Name" => "Pressure",
            "Unit" => "hPa",
            "Format" => "%d",
            "Minimum" => 300,
            "Maximum" => 1100
          },
          "humidity" => {
            "Name" => "Humidity",
            "Unit" => "%",
            "Format" => "%d",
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
            "Format" => "%d",
            "Minimum" => 0,
            "Maximum" => 50
          },
          "pressure" => {
            "Name" => "Pressure",
            "Unit" => "hPa",
            "Format" => "%d",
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
            "Format" => "%d",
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

our @EXPORT_OK = qw ();

# Private methods. Defined below.
my $_deviceCalibrate;
my $_deviceDispense;
my $_deviceMeasure;
my $_deviceHistoryPlot;
my $_deviceGaugePlot;
my $_loadConfig;
my $_loadDeviceConfig;
my $_executeAction;
my $_scheduleAction;


## Public methods.

sub new {
  my $class = shift;
  die "Usage: $class->new ('config.json')" unless (@_ == 1);
  my ($configFile) = @_;
  # Bless ourselves with our class.
  my $self = bless {
    config => undef,
    devices => undef,
    loopid => undef,
    busy => undef
  }, $class;
  # Load the configuration file.
  $self->{configFile} = $configFile;
  $self->{config} = $self->$_loadConfig ();
  return $self;
}

sub close {
  my $self = shift;
  foreach my $device (keys %{$self->{devices}}) {
    foreach my $id (@{$self->{loopid}{$device}}) {
      Mojo::IOLoop->remove ($id);
    }
    $self->{devices}{$device}->close;
  }
  Mojo::IOLoop->stop_gracefully if Mojo::IOLoop->is_running;
}

sub wait {
  my $self = shift;
  Mojo::IOLoop->start unless Mojo::IOLoop->is_running;
}

sub start {
  my $self = shift;
  foreach my $device (keys %{$self->{config}{Devices}}) {
    my $config = $self->{config}{Devices}{$device};
    # Load the device driver.
    my $deviceDriver;
    eval {
      my $type = sprintf "Device::%s", $config->{Driver};
      $deviceDriver = $type->new (@{$config->{Options}});
    } or warn sprintf "Error: Unable to initialize device %s.\n%s", $device, $@;
    # If the device driver was not created, skip this device.
    next unless (defined $deviceDriver);
    $self->{devices}{$device} = $deviceDriver;
    $self->{loopid}{$device} = [];
    # Schedule the initial actions for the device.
    foreach my $action (@{$config->{DefaultActions}}) {
      $self->$_scheduleAction ($device, $action);
    }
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

sub devices {
  my $self = shift;
  return keys %{$self->{config}->{Devices}};
}

## Private methods.

$_deviceCalibrate = sub {
  my $self = shift;
  my ($device) = @_;

};

$_deviceDispense = sub {
  my $self = shift;
  my ($device) = @_;

};

$_deviceMeasure = sub {
  my $self = shift;
  my ($device) = @_;
  my $folder = $self->{config}{DataFolder} . '/' . $device;
  my $measure = $self->{devices}{$device}->measure;
  my $now = DateTime->now (time_zone => $self->{config}{TimeZone});
  foreach my $type (sort keys %{$measure}) {
    # Append the measurement to the current day's file.
    my $dayfile = sprintf "%s/%s-%s.txt", $folder, $type, $now->date;
    open my $dayfh, '>>', $dayfile or warn "Can't output sensor data: $!\n";
    printf $dayfh "%s\t%s\t%s\n",
      $now->rfc3339, $measure->{$type}{value}, $measure->{$type}{unit};
    $dayfh->close;
    # Write the measurement to the most recent measure file.
    my $recentfile = sprintf "%s/%s", $folder, $type;
    open my $recentfh, '>', $recentfile . ".tmp" or
      warn "Can't output sensor data: $!\n";
    printf $recentfh "%s\t%s\t%s\n",
      $now->rfc3339, $measure->{$type}{value}, $measure->{$type}{unit};
    $recentfh->close;
    rename $recentfile . ".tmp", $recentfile . ".txt";
  }
};

$_deviceHistoryPlot = sub {
  my $self = shift;
  my ($device) = @_;
  my $config = $self->{config}{Devices}{$device};
  my $folder = $self->{config}{DataFolder} . '/' . $device;
  my $now = DateTime->now (time_zone => $self->{config}{TimeZone});
  foreach my $type (sort keys %{$config->{Actions}{Measure}{Type}}) {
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
  foreach my $type (sort keys %{$config->{Actions}{Measure}{Type}}) {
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
    # Read the last measured value. Skip if the file does not yet
    # exist (e.g. on first run before Measure has completed).
    my $recentfile = sprintf "%s/%s.txt", $folder, $type;
    unless (-s $recentfile) {
      warn sprintf "Skipping GaugePlot for %s/%s: no data file yet.\n",
        $device, $type;
      next;
    }
    open my $recentfh, '<', $recentfile
      or do { warn "Can't read sensor data: $!\n"; next };
    my $line = <$recentfh>;
    $recentfh->close;
    my (undef, $value) = split "\t", $line;
    # Create a gauge plot.
    my $painter = GaugePlot->new (
      title => $name,
      desc => $desc,
      xmlTag => 0,
      value => sprintf ($format, $value),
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
  # Load the default configuration from the DATA section.
  my $config = $default_config;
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
  return $config unless (defined $c->{Devices});
  foreach my $device (keys %{$c->{Devices}}) {
    my $dconfig = $self->$_loadDeviceConfig ($device, $c->{Devices}{$device});
    next unless (defined $dconfig);
    $config->{Devices}{$device} = $dconfig;
  }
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
  my $config = $SUPPORTED_DEVICES{$d->{Type}};
  # Copy the device specific configuration.
  $config->{Type} = $d->{Type};
  $config->{Name} = $device;
  $config->{Name} = $d->{Name} if (defined $d->{Name});
  $config->{Options} = $d->{Options} if (defined $d->{Options});
  $config->{Dashboard} = $d->{Dashboard}
      if (defined $d->{Dashboard} && ref $d->{Dashboard} eq 'ARRAY');
  return $config unless (defined $d->{Limits});
  foreach my $type (keys %{$d->{Limits}}) {
    foreach my $value (keys %{$d->{Limits}{$type}}) {
      $config->{Actions}{Measure}{Type}{$type}{$value} =
        $d->{Limits}{$type}{$value}{Value};
      # XXX Load responses.
      if (defined $d->{Limits}{$type}{$value}{Response}) {
        foreach my $resp (@{$d->{Limits}{$type}{$value}{Response}}) {

        }
      }
    }
  }
  return $config;
};

$_executeAction = sub {
  my $self = shift;
  my ($device, $action) = @_;
  # Skip if a subprocess for this device/action is already running.
  return if ($self->{busy}{$device}{$action});
  $self->{busy}{$device}{$action} = 1;
  Mojo::IOLoop->subprocess->run (
    sub {
      # Respond to the action based on its type.
      if ($action eq 'Calibrate') {
        $self->$_deviceCalibrate ($device);
      }
      elsif ($action eq 'Dispense') {
        $self->$_deviceDispense ($device);
      }
      elsif ($action eq 'Measure') {
        $self->$_deviceMeasure ($device);
      }
      elsif ($action eq 'HistoryPlot') {
        $self->$_deviceHistoryPlot ($device);
      }
      elsif ($action eq 'GaugePlot') {
        $self->$_deviceGaugePlot ($device);
      }
      else {
        warn sprintf "Unknown action %s for device %s\n", $action, $device;
      }
    },
    sub {
      my ($subprocess, $err) = @_;
      $self->{busy}{$device}{$action} = 0;
      if ($err) {
        warn sprintf "Error in subprocess for %s/%s: %s\n",
          $device, $action, $err;
      }
    }
  );
};

$_scheduleAction = sub {
  my $self = shift;
  my ($device, $action) = @_;
  my $config = $self->{config}{Devices}{$device};
  # Initialize the busy flag for this device/action pair.
  $self->{busy}{$device}{$action} = 0;
  if (defined $config->{Actions}{$action}{Interval}) {
    my $interval = $config->{Actions}{$action}{Interval};
    # Add the reccuring action to the IO loop.
    my $id = Mojo::IOLoop->recurring (
      $interval => sub { $self->$_executeAction ($device, $action); }
    );
    push @{$self->{loopid}{$device}}, $id;
  }
  else {
    Mojo::IOLoop->next_tick (
      sub { $self->$_executeAction ($device, $action); }
    );
  }
};

1;
