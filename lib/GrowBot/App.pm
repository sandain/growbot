=encoding utf8

=head1 NAME

GrowBot::App

=head1 SYNOPSIS

  use GrowBot::App;
  GrowBot::App->start;

=head1 DESCRIPTION

GrowBot::App is the Mojolicious application class for GrowBot. It loads the
configuration through the device manager, sets up the rules, finds the users
of the web interface, registers hooks, helpers, and GrowBot's own commands,
and defines the application routes, each group behind a check of the
visitor's role. The devices are started only by the daemon command, before it
starts listening.

=head2 Methods

=over 12

=item C<new>

Returns a new GrowBot.

=item C<startup>

Initializes the GrowBot application. Called automatically by Mojolicious.

=item C<start>

Runs a command, as Mojolicious does, then stops the devices. The daemon
command returns when it gets SIGINT or SIGTERM.

=back

=head1 FEEDBACK

=head2 Reporting Bugs

Report bugs to the GitHub issue tracker at:
  https://github.com/sandain/growbot/issues

=head1 AUTHOR - Jason M. Wood

Email sandain@hotmail.com

=head1 COPYRIGHT AND LICENSE

  Copyright (c) 2026  Jason M. Wood <sandain@hotmail.com>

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

package GrowBot::App;

use Mojo::Base 'Mojolicious';
use Mojo::File qw (path);
use Mojo::JSON qw (to_json);
use Mojo::Util qw (network_contains secure_compare);
use DateTime;
use DateTime::Format::ISO8601;
use Scalar::Util qw (looks_like_number);
use Time::Local qw (timegm);
use UnitConversion qw (conversionFactors);

use GrowBot::Config;
use GrowBot::Model::DeviceManager;
use GrowBot::Model::Rules;
use GrowBot::Model::Users;
use GrowBot::Sessions;

our $VERSION = '0.4';

has 'settings';
has 'device_manager';
has 'rules';
has 'users';

# The failed logins, by client address, kept by the login page.
has 'login_failures' => sub { {} };

# The calibration sessions, by device, as { user, until }, kept by the
# calibration page.
has 'calibrations' => sub { {} };

# Private methods. Defined below.
my $_registerHelpers;
my $_registerRoutes;
my $_controlLog;
my $_parseReading;
my $_epoch;

## Public methods.

sub startup {
  my $self = shift;

  # The systemd journal adds the time and process number to each line, so
  # leave them out of the log. JOURNAL_STREAM is the device and inode of the
  # journal, and is also set where STDERR has since been sent elsewhere.
  if (join (':', (stat STDERR)[0, 1]) eq ($ENV{JOURNAL_STREAM} // '')) {
    $self->log->format (sub {
      my ($time, $level, @message) = @_;
      return "[$level] @message\n";
    });
  }

  # The log encodes its lines, and STDERR would encode them again, so give the
  # log a copy of STDERR that doesn't.
  unless (defined $self->log->path) {
    open my $stderr, '>&', \*STDERR or die "Unable to copy STDERR: $!";
    binmode $stderr;
    $stderr->autoflush (1);
    $self->log->handle ($stderr);
  }

  # Send warnings to the log, also from the device processes, unless something
  # else, such as a test, already takes them.
  my $log = $self->log;
  $SIG{__WARN__} //= sub {
    my ($message) = @_;
    $message =~ s/\s+\z//;
    $log->warn ($message);
  };

  # Find the config.json file.
  my $config = $self->home->child ('config.json')->to_string;

  # The settings in config.json.
  $self->settings (GrowBot::Config->new ($config));

  # Create a new GrowBot::Model::DeviceManager for the devices in config.json.
  $self->device_manager (GrowBot::Model::DeviceManager->new ($self->settings));

  # The rules, which act on the devices' readings, and write what they do to
  # the control log, with the user rules.
  $self->rules (GrowBot::Model::Rules->new (
    $self->device_manager, $self->settings, log => sub {
      my ($line) = @_;
      $self->$_controlLog (undef, 'rules', 'rule', $line);
    }
  ));

  # The users of the web interface, in users.json beside config.json.
  $self->users (GrowBot::Model::Users->new (
    $self->home->child ('users.json')->to_string
  ));

  # GrowBot's own commands, such as adduser, beside Mojolicious's.
  push @{$self->commands->namespaces}, 'GrowBot::Command';

  # The session cookie is secure when the request arrived over HTTPS.
  $self->sessions (GrowBot::Sessions->new);

  # The session cookie, which holds who is logged in. It lasts an hour after
  # the last request, as Mojolicious sets by default.
  $self->sessions->cookie_name ('growbot');

  # Hook: believe the forwarded headers, the visitor's address in
  # X-Forwarded-For and the scheme in X-Forwarded-Proto, only in a request
  # that came straight from one of the proxies in TrustedProxies. Given
  # trusted proxies, Mojolicious checks the sender only of X-Forwarded-For,
  # so anyone could claim HTTPS. The headers are turned on for each request
  # once its sender is known, before they are read. The proxies are read for
  # each request, so that a change saved on the configuration page applies
  # at once.
  $self->hook (after_build_tx => sub {
    my ($tx) = @_;
    my @proxies = $self->settings->trustedProxies;
    return unless (@proxies);
    $tx->req->once (progress => sub {
      my ($req) = @_;
      my $sender = $tx->original_remote_address;
      return unless (
        defined $sender && grep { network_contains ($_, $sender) } @proxies
      );
      push @{$req->trusted_proxies}, @proxies;
      $req->reverse_proxy (1);
    });
  });

  # Hook: set the Server response header globally rather than per-route.
  $self->hook (before_dispatch => sub {
    my $c = shift;
    $c->res->headers->server ($self->settings->name);
  });

  # Hook: start the devices for the daemon command only. Other commands
  # (routes, get) and the test client must not measure, and the prefork
  # servers would share the device processes' sockets between their
  # workers. The hook runs before the daemon listens, so the device
  # processes don't inherit its socket.
  $self->hook (before_command => sub {
    my ($command) = @_;
    return unless ($command->isa ('Mojolicious::Command::daemon'));
    # Log which version is running.
    $self->log->info (sprintf "%s %s", $self->settings->name, $VERSION);
    # Listen where config.json says, unless MOJO_LISTEN or the daemon's -l
    # option says otherwise.
    $ENV{MOJO_LISTEN} //= join ',', $self->settings->listen;
    # Sign the session cookies with the secret in the secrets file, made on
    # the first start; the default secret is the app's name, which anyone
    # could guess. Only the daemon makes the file, so that another command,
    # run as root, can't leave one that GrowBot can't read.
    $self->secrets ([
      $self->users->secrets ($self->home->child ('secrets')->to_string)
    ]);
    $self->device_manager->start;
    $self->{started} = 1;
  });

  # Hook: refuse the prefork servers, which the prefork command and
  # hypnotoad run. They don't start the devices, so the readings would
  # stop, and if they did, their workers would share the device processes'
  # sockets. The server isn't listening yet.
  $self->hook (before_server_start => sub {
    my ($server) = @_;
    die "GrowBot runs as one process: use the daemon command, or run " .
      "growbot with no command.\n"
      if ($server->isa ('Mojo::Server::Prefork'));
  });

  # Remove the default Mojolicious favicon.
  delete $self->static->extra->{'favicon.ico'};

  # Register helpers.
  $self->$_registerHelpers;

  # Set up routes.
  $self->$_registerRoutes;
}

sub start {
  my $self = shift;
  # Run the command, then stop the devices: the daemon returns when it gets
  # SIGINT or SIGTERM. Stop them also if the command dies.
  my @result = eval { $self->SUPER::start (@_) };
  my $error = $@;
  $self->device_manager->close;
  die $error if ($error);
  # Say that the program closed cleanly.
  $self->log->info ('Done.') if ($self->{started});
  return wantarray ? @result : $result[0];
}

## Private methods.

# Register Mojolicious helpers used by templates.
$_registerHelpers = sub {
  my $self = shift;
  my $cfg = $self->settings;
  my $dm = $self->device_manager;
  my $users = $self->users;

  # Helper: current_user
  # Return the name of the user who is logged in, or undef. A session whose
  # user has been removed, or whose password has changed since, is logged out.
  $self->helper ('current_user' => sub {
    my ($c) = @_;
    my $stash = $c->stash;
    return $stash->{'growbot.user'} if (exists $stash->{'growbot.user'});
    # When logging in needs HTTPS, nobody is logged in over plain HTTP, where
    # the cookie can be read on the way, as from a login made before.
    if ($cfg->requireHTTPS && !$c->req->is_secure) {
      return $stash->{'growbot.user'} = undef;
    }
    my $name = $c->session ('user');
    if (defined $name) {
      my $fingerprint = $users->fingerprint ($name, $c->app->secrets->[0]);
      unless (
        defined $fingerprint &&
        secure_compare ($c->session ('fingerprint') // '', $fingerprint)
      ) {
        delete @{$c->session}{qw (user fingerprint)};
        $name = undef;
      }
    }
    return $stash->{'growbot.user'} = $name;
  });

  # Helper: current_role
  # Return the role of the user who is logged in, or of anonymous.
  $self->helper ('current_role' => sub {
    my ($c) = @_;
    return $users->role ($c->current_user);
  });

  # Helper: has_role
  # Return true if the user who is logged in, or anonymous, has the given
  # role or one that includes it.
  $self->helper ('has_role' => sub {
    my ($c, $role) = @_;
    return $users->hasRole ($c->current_user, $role);
  });

  # Helper: require_role
  # The check of an under route: return true if the visitor has the given
  # role. Otherwise refuse, and return false, so the page never runs;
  # redirect_to returns true, and Mojolicious would carry on. A visitor who
  # isn't logged in is sent to the login page, or gets 401 for JSON, text,
  # and plots. One who is logged in gets 403.
  $self->helper ('require_role' => sub {
    my ($c, $role) = @_;
    return 1 if ($c->has_role ($role));
    my $html = ($c->stash ('format') // 'html') eq 'html';
    if (defined $c->current_user) {
      if ($html) {
        $c->render (template => 'not_allowed', format => 'html', status => 403);
      }
      else {
        $c->render (
          text => "Your role doesn't allow this.\n", format => 'txt',
          status => 403
        );
      }
    }
    elsif ($html) {
      $c->redirect_to (
        $c->url_for ('/login')->query (next => $c->req->url->path_query)
      );
    }
    else {
      $c->render (
        text => "Log in to see this.\n", format => 'txt', status => 401
      );
    }
    return 0;
  });

  # Helper: control_log
  # Record a control action, such as a login, with the given user and result,
  # and the client's address.
  $self->helper ('control_log' => sub {
    my ($c, $user, $action, $result) = @_;
    $c->app->$_controlLog ($c->tx->remote_address, $user, $action, $result);
  });

  # Helper: acting_user
  # Return the name of the user making the request, for the control log: the
  # user who is logged in, or anonymous.
  $self->helper ('acting_user' => sub {
    my ($c) = @_;
    return $c->current_user // 'anonymous';
  });

  # Helper: json_error
  # Answer a page's request with the given status and error, in JSON.
  $self->helper ('json_error' => sub {
    my ($c, $status, $error) = @_;
    $c->render (json => { error => $error }, status => $status);
  });

  # Helper: check_form_token
  # Return true if a page's request has the page's form token, in the
  # X-CSRF-Token header or the csrf_token field. Otherwise it came from
  # another site, or an earlier session: write it to the control log under
  # the given action and subject, answer 403 in JSON, and return false.
  $self->helper ('check_form_token' => sub {
    my ($c, $action, $subject) = @_;
    return 1 unless ($c->validation->csrf_protect->has_error ('csrf_token'));
    $c->control_log ($c->acting_user, $action,
      "$subject: refused: the page had expired");
    $c->json_error (403, 'The page had expired. Please reload it.');
    return 0;
  });

  # Helper: gb_config
  # Return the configuration of the devices and rules, as the device manager
  # loaded it.
  $self->helper ('gb_config' => sub {
    return $dm->{config};
  });

  # Helper: calibration
  # Return the Calibrate action of a device that is calibrated on its
  # calibration page, or undef. A pump is calibrated by dispensing, so on its
  # dosing page.
  $self->helper ('calibration' => sub {
    my ($c, $device) = @_;
    my $config = $dm->{config}{Devices}{$device} or return;
    return if (exists $config->{Actions}{Dispense});
    return $config->{Actions}{Calibrate};
  });

  # Helper: dosing
  # Return the Dispense action of a device that is dosed on its dosing page,
  # a pump, or undef.
  $self->helper ('dosing' => sub {
    my ($c, $device) = @_;
    my $config = $dm->{config}{Devices}{$device} or return;
    return $config->{Actions}{Dispense};
  });

  # Helper: camera
  # Return the Capture action of a device that takes pictures, or undef.
  $self->helper ('camera' => sub {
    my ($c, $device) = @_;
    my $config = $dm->{config}{Devices}{$device} or return;
    return $config->{Actions}{Capture};
  });

  # Helper: picture_time
  # Return when a camera's newest picture was taken, as text in the configured
  # time zone, or undef if there is no picture.
  $self->helper ('picture_time' => sub {
    my ($c, $device) = @_;
    my $picture = $dm->latestPicture ($device) or return;
    my $dt = DateTime::Format::ISO8601->parse_datetime ($picture->{time});
    $dt->set_time_zone ($cfg->timeZone);
    return $dt->ymd . ' ' . $dt->hms;
  });

  # Helper: gb_devices
  # Return the devices, sorted by name.
  $self->helper ('gb_devices' => sub {
    my %name = map { $_ => lc $dm->{config}{Devices}{$_}{Name} } $dm->devices;
    return sort { $name{$a} cmp $name{$b} || $a cmp $b } keys %name;
  });

  # Helper: current
  # Return the gauge plot for a given device and measurement type.  Only
  # SVG plots are drawn; the readings come from the reading helper.
  $self->helper ('current' => sub {
    my ($c, $device, $measurement, $type, $indent) = @_;
    # Sanity check arguments.
    return unless (grep { $_ eq $device } $dm->devices);
    my $types = $dm->{config}{Devices}{$device}{Actions}{Measure}{Type};
    return unless (defined $types->{$measurement});
    return unless ($type eq "svg");
    my $filepath = sprintf "%s/%s/%s-gauge.%s",
      $cfg->dataFolder, $device, $measurement, $type;
    return unless (-s $filepath);
    open my $fh, '<:encoding(UTF-8)', $filepath
      or die "Can't load gauge data: $!";
    my $data = join " " x $indent, <$fh>;
    close $fh;
    return $data;
  });

  # Helper: history
  # Return the history plot for a given device and measurement type.  Only
  # SVG plots are drawn; the readings come from the readings helper.
  $self->helper ('history' => sub {
    my ($c, $device, $measurement, $type, $indent) = @_;
    # Sanity check arguments.
    return unless (grep { $_ eq $device } $dm->devices);
    my $types = $dm->{config}{Devices}{$device}{Actions}{Measure}{Type};
    return unless (defined $types->{$measurement});
    return unless ($type eq "svg");
    my $filepath = sprintf "%s/%s/%s-history.%s",
      $cfg->dataFolder, $device, $measurement, $type;
    return unless (-s $filepath);
    open my $fh, '<:encoding(UTF-8)', $filepath
      or die "Can't load history data: $!";
    my $data = join " " x $indent, <$fh>;
    close $fh;
    return $data;
  });

  # Helper: reading
  # Return the latest reading for a given device and measurement type, as
  # { time, value, unit } in the display unit, or undef if there is none, or
  # none that can be shown.
  $self->helper ('reading' => sub {
    my ($c, $device, $measurement) = @_;
    return unless (grep { $_ eq $device } $dm->devices);
    my $types = $dm->{config}{Devices}{$device}{Actions}{Measure}{Type};
    return unless (defined $types->{$measurement});
    my $reading = eval { $dm->currentReading ($device, $measurement) };
    if (my $error = $@) {
      $error = $error->message if (ref $error);
      $c->app->log->warn ("Unable to show $device $measurement: $error");
    }
    return $reading;
  });

  # Helper: readings
  # Return the readings of the last given number of days for a given device
  # and measurement type, oldest first, in the display unit.
  $self->helper ('readings' => sub {
    my ($c, $device, $measurement, $days) = @_;
    return [] unless (grep { $_ eq $device } $dm->devices);
    my $types = $dm->{config}{Devices}{$device}{Actions}{Measure}{Type};
    return [] unless (defined $types->{$measurement});
    my $display = $types->{$measurement}{Unit} // '';
    my $now = DateTime->now (time_zone => $cfg->timeZone);
    my $start = $now->clone->subtract (days => $days);
    my $since = $start->epoch;
    # The scale and offset from each unit to the display unit, worked out
    # once per unit; empty if the unit can't be converted.
    my %factors;
    my $skipped = 0;
    # Each day's readings are in their own file, named by the date in the
    # configured time zone.
    my @readings;
    for (
      my $date = $start->clone->truncate (to => 'day');
      $date <= $now;
      $date->add (days => 1)
    ) {
      my $file = sprintf "%s/%s/%s-%s.txt",
        $cfg->dataFolder, $device, $measurement, $date->ymd;
      open my $fh, '<:encoding(UTF-8)', $file or next;
      while (my $line = <$fh>) {
        my $reading = $self->$_parseReading ($line) or next;
        my $epoch = $self->$_epoch ($reading->{time});
        next unless (defined $epoch && $epoch >= $since);
        # As currentReading does: a measurement without a unit, such as pH,
        # and a reading already in the display unit are kept as written.
        my $unit = $reading->{unit};
        if (defined $reading->{value} && $display ne '' && $unit ne $display) {
          $factors{$unit} = [ eval { conversionFactors ($unit, $display) } ]
            unless (exists $factors{$unit});
          unless (@{$factors{$unit}} && looks_like_number ($reading->{value})) {
            $skipped++;
            next;
          }
          my ($scale, $offset) = @{$factors{$unit}};
          $reading->{value} = $reading->{value} * $scale + $offset;
        }
        $reading->{unit} = $display;
        push @readings, $reading;
      }
      close $fh;
    }
    $c->app->log->warn (sprintf
      "Skipped %d %s readings of %s that can't be shown in %s.\n",
      $skipped, $measurement, $device, $display) if ($skipped);
    return \@readings;
  });

  # Helper: reported_types
  # Return the measurement types in a device's latest measurement.
  $self->helper ('reported_types' => sub {
    my ($c, $device) = @_;
    return $dm->reportedTypes ($device);
  });

  # Helper: json_reading
  # Return a reading as it is sent in JSON: the value as a number, and every
  # field null when there is no reading.
  $self->helper ('json_reading' => sub {
    my ($c, $reading) = @_;
    return { time => undef, value => undef, unit => undef }
      unless (defined $reading);
    my $value = $reading->{value};
    return {
      time => $reading->{time},
      value => (looks_like_number ($value) ? 0 + $value : undef),
      unit => $reading->{unit}
    };
  });

  # Helper: device
  # Return device data as a JSON string, with the latest reading of each of
  # the given measurement types in its display unit and format.  Without
  # types, the types in the device's latest measurement, so that an output
  # turned off on the device isn't shown.
  $self->helper ('device' => sub {
    my ($c, $name, @types) = @_;
    my $config = $dm->{config};
    my $data = {
      "name"      => $config->{Devices}{$name}{Name},
      "driver"    => $config->{Devices}{$name}{Driver},
      "type"      => $config->{Devices}{$name}{Type},
      "dashboard" => $config->{Devices}{$name}{Dashboard}
    };
    if (defined $config->{Devices}{$name}{Actions}{Measure}) {
      @types = $dm->reportedTypes ($name) unless (@types);
      $data->{measurements} = {};
      foreach my $m (@types) {
        my $settings = $config->{Devices}{$name}{Actions}{Measure}{Type}{$m};
        my $reading = $c->reading ($name, $m);
        # There is no reading until the first measurement, or none that can
        # be shown, so leave the reading empty.
        unless (defined $reading) {
          $data->{measurements}{$m} = {
            "type"    => $settings->{Name},
            "date"    => undef,
            "time"    => undef,
            "measure" => undef,
            "unit"    => undef
          };
          next;
        }
        my ($date, $time);
        eval {
          my $dt = DateTime::Format::ISO8601->parse_datetime ($reading->{time});
          $dt->set_time_zone ($cfg->timeZone);
          $date = $dt->ymd;
          $time = $dt->hms;
        } or printf STDERR "Error: Unable to parse datetime '%s'.\n%s",
          $reading->{time}, $@;
        # A skipped reading has no value to format.
        my $value = $reading->{value};
        $value = sprintf ($settings->{Format}, $value)
          if (defined $value && defined $settings->{Format});
        $data->{measurements}{$m} = {
          "type"    => $settings->{Name},
          "date"    => $date,
          "time"    => $time,
          "measure" => $value,
          "unit"    => $reading->{unit}
        };
      }
    }
    return to_json $data;
  });
};

# Set up the application routes.
$_registerRoutes = sub {
  my $self = shift;
  my $r = $self->routes;
  $r->namespaces (['GrowBot::Controller']);

  # Logging in and out, open to everyone.
  $r->get (
    '/login',
    [format => ['html']]
  )->to ('Login#show', format => 'html');
  $r->post (
    '/login',
    [format => ['html']]
  )->to ('Login#login', format => 'html');
  $r->post (
    '/logout',
    [format => ['html']]
  )->to ('Login#logout', format => 'html');

  # The pages that show the readings need the viewer role. They are added to
  # this group, by its name, so that none can be added without the check.
  my $viewer = $r->under (sub {
    my $c = shift;
    return $c->require_role ('viewer');
  })->name ('viewer');

  # Dashboard.
  $viewer->get (
    '/',
    [format => ['html']]
  )->to ('Dashboard#index', format => 'html');

  # Device page.
  $viewer->get (
    '/device/:name',
    [format => ['html', 'json']]
  )->to ('Device#show', format => 'html');

  # Current status of a device.
  $viewer->get (
    '/device/:name/current',
    [format => ['html', 'json']]
  )->to ('Device#current', format => 'html');

  # Current status of a device action type.
  $viewer->get (
    '/device/:name/current/:type',
    [format => ['html', 'json', 'svg', 'txt']]
  )->to ('Device#current_type', format => 'html');

  # History for a device.
  $viewer->get (
    '/device/:name/history',
    [format => ['html', 'json']]
  )->to ('Device#history', format => 'html');

  # History for a device action type.
  $viewer->get (
    '/device/:name/history/:type',
    [format => ['html', 'json', 'svg', 'txt']]
  )->to ('Device#history_type', format => 'html');

  my $user = $viewer->under (sub {
    my $c = shift;
    return 1 if (defined $c->current_user);
    $c->render (
      text => "Log in to see this.\n", format => 'txt', status => 401
    );
    return 0;
  })->name ('user');

  # Newest picture of a camera.
  $user->get (
    '/device/:name/picture',
    [format => ['jpg']]
  )->to ('Device#picture');

  # Calibrating, dosing, and the rules need the operator role. Their pages are
  # added to this group, as the viewer pages are to theirs.
  my $operator = $r->under (sub {
    my $c = shift;
    return $c->require_role ('operator');
  })->name ('operator');

  # Calibration page of a device.
  $operator->get (
    '/device/:name/calibrate',
    [format => ['html']]
  )->to ('Calibrate#show', format => 'html');

  # The requests of the calibration page, answered in JSON.
  foreach my $request (qw (start step restore reading finish)) {
    $operator->post (
      "/device/:name/calibrate/$request",
      [format => ['json']]
    )->to ("Calibrate#$request", format => 'json');
  }

  # Dosing page of a pump.
  $operator->get (
    '/device/:name/dose',
    [format => ['html']]
  )->to ('Dose#show', format => 'html');

  # The requests of the dosing page, answered in JSON.
  foreach my $request (qw (status dispense pause stop calibrate)) {
    $operator->post (
      "/device/:name/dose/$request",
      [format => ['json']]
    )->to ("Dose#$request", format => 'json');
  }

  # Rules page.
  $operator->get (
    '/rules',
    [format => ['html']]
  )->to ('Rules#show', format => 'html');

  # The request of the rules page, answered in JSON.
  $operator->post (
    '/rules/automatic',
    [format => ['json']]
  )->to ('Rules#automatic', format => 'json');

  # Changing the configuration needs the admin role. Its page is added to
  # this group, as the viewer pages are to theirs.
  my $admin = $r->under (sub {
    my $c = shift;
    return $c->require_role ('admin');
  })->name ('admin');

  # Configuration page.
  $admin->get (
    '/configure',
    [format => ['html']]
  )->to ('Configure#show', format => 'html');

  # The requests of the configuration page, answered in JSON.
  foreach my $request (qw (check save)) {
    $admin->post (
      "/configure/$request",
      [format => ['json']]
    )->to ("Configure#$request", format => 'json');
  }
};

# Record a control action in control.log in the data folder, as the time, the
# client's address, the user, the action, and the result, separated by tabs,
# and in the log. An action that came from no client, such as a rule's, has
# no address.
$_controlLog = sub {
  my $self = shift;
  my ($address, $user, $action, $result) = @_;
  my $cfg = $self->settings;
  my @fields = (
    DateTime->now (time_zone => $cfg->timeZone)->rfc3339,
    $address, $user, $action, $result
  );
  # A tab or a line break would break the line into the wrong fields.
  s/[\t\r\n]+/ /g foreach (@fields = map { $_ // '' } @fields);
  $self->log->info (join (' ', grep { length } @fields[1 .. 3]) .
    ": $fields[4]");
  my $file = path ($cfg->dataFolder)->make_path->child ('control.log');
  open my $fh, '>>:encoding(UTF-8)', "$file" or do {
    $self->log->warn ("Unable to write $file: $!");
    return;
  };
  print $fh join ("\t", @fields), "\n";
  close $fh;
};

# Split a line of a data file, "time TAB value TAB unit", into a reading.
# An empty value, written for a skipped measurement, is undef.
$_parseReading = sub {
  my $self = shift;
  my ($line) = @_;
  return unless (defined $line);
  $line =~ s/[\r\n]+\z//;
  my ($time, $value, $unit) = split /\t/, $line, -1;
  return unless (defined $time && length $time);
  return {
    time => $time,
    value => ((defined $value && length $value) ? $value : undef),
    unit => $unit // ""
  };
};

# The epoch seconds of an RFC 3339 time, as written in the data files.
# Parsing with DateTime would be too slow for a month of readings.
$_epoch = sub {
  my $self = shift;
  my ($time) = @_;
  my ($y, $mo, $d, $h, $mi, $s, $zone) = $time =~
    /^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d):(\d\d)(?:\.\d+)?(Z|[+-]\d\d:\d\d)\z/i
    or return;
  my $epoch = timegm ($s, $mi, $h, $d, $mo - 1, $y);
  return $epoch if (uc $zone eq 'Z');
  my ($sign, $oh, $om) = $zone =~ /^([+-])(\d\d):(\d\d)\z/;
  my $offset = ($oh * 60 + $om) * 60;
  return $sign eq '+' ? $epoch - $offset : $epoch + $offset;
};

1;
