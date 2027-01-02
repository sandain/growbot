=encoding utf8

=head1 NAME

GrowBot::Controller::Configure

=head1 SYNOPSIS

  # Called automatically by Mojolicious routing.

=head1 DESCRIPTION

Controller for the configuration page, for the admin role, which changes the
settings and devices in config.json. The page's script sends the other
requests, with the devices as JSON in the C<devices> field, and the settings
it changes as JSON in the C<settings> field: C<AppName>, C<AdminEmail>,
C<TimeZone>, C<DataFolder>, C<Listen>, C<RequireHTTPS>, C<TrustedProxies>,
C<AutomaticResponses>, and C<Rules>, each null to take it out of config.json.
Each request is answered in JSON:
the result, or C<{ error }>. Each returns 403 Forbidden if the request has no
valid form token, in the C<X-CSRF-Token> header or the C<csrf_token> field,
and 400 Bad Request if the devices or the settings aren't a JSON object, or
the settings have one the page doesn't change.

Each save is written to the control log under C<config>, with what changed,
or why it was refused.

=head2 Actions

=over 12

=item C<show>

Renders the configuration page.

=item C<check>

Checks the settings and devices as GrowBot does when it reads config.json,
without saving them, and returns C<warnings>, the C<settings> that saving
would change, and the devices that it would C<add>, C<change>, and
C<remove>, as L<GrowBot::Model::DeviceManager>'s C<checkDevices> does. The
warnings say why the data can't be moved to a new C<DataFolder>, if it can't,
as L<GrowBot::Config>'s C<checkMove> does. If
the settings would log out the admin who saves them, as logging in would
need HTTPS, and their request wouldn't count as HTTPS under the new trusted
proxies, it also returns why, in C<logout>, so that the page can ask first.

=item C<save>

Checks the settings and devices, saves them to config.json in one go,
keeping the previous file as config.json.bak, and applies them: the settings
at once, and the device manager restarts the devices that were changed,
starts those that were added, and stops those that were removed. A new
C<TimeZone> changes every device. So does a new C<DataFolder>, for which every
device is stopped, and the data is moved there, before config.json is saved.
If either fails, the data is moved back, and the devices start again as they
were. A new C<Listen> applies when GrowBot next starts. Returns the
C<settings> that changed, and the devices C<added>, C<changed>, and
C<removed>. Refuses with 400 Bad
Request, and C<warnings> as well as the error, if the check gives any
warning, as something would be ignored. Refuses with 409 Conflict if a
device that would be stopped is busy: a pump with a dose running or paused,
or a device with a calibration session. Answers 502 Bad Gateway if a pump
can't say whether it is busy, and 500 if the data can't be moved or
config.json can't be written.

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

package GrowBot::Controller::Configure;

use Mojo::Base 'Mojolicious::Controller';
use Mojo::JSON qw (encode_json from_json);
use Mojo::Promise;
use Mojo::Util qw (network_contains);
use DateTime::TimeZone;

# The settings that aren't about the devices which the page changes.
my @SETTINGS = qw (
  AppName AdminEmail TimeZone DataFolder Listen RequireHTTPS TrustedProxies
  AutomaticResponses Rules
);

# Private methods. Defined below.
my $_devices;
my $_settings;
my $_check;
my $_apply;
my $_logsOut;
my $_busy;

## Public methods.

sub show {
  my $self = shift;
  my $cfg = $self->app->settings;
  # The settings as config.json has them, and their defaults.
  my %defaults = $cfg->defaults;
  $self->render (template => 'configure',
    general => { map { $_ => $cfg->section ($_) } @SETTINGS },
    defaults => {
      map { exists $defaults{$_} ? ($_ => $defaults{$_}) : () } @SETTINGS
    },
    timeZones => [DateTime::TimeZone->all_names]
  );
}

sub check {
  my $self = shift;
  return unless ($self->check_form_token ('config', 'Devices'));
  my $devices = $self->$_devices or return;
  my $settings = $self->$_settings or return;
  my ($check) = $self->$_check ($settings, $devices);
  $self->render (json => $check);
}

sub save {
  my $self = shift;
  return unless ($self->check_form_token ('config', 'Devices'));
  my $devices = $self->$_devices or return;
  my $settings = $self->$_settings or return;
  my $user = $self->acting_user;
  my ($check, $apart) = $self->$_check ($settings, $devices);
  if (@{$check->{warnings}}) {
    foreach my $what (qw (Settings Devices)) {
      my @warnings = @{$apart->{$what}};
      $self->control_log ($user, 'config',
        "$what: refused: " . join ('; ', @warnings)) if (@warnings);
    }
    return $self->render (status => 400, json => {
      error => 'The configuration has problems, so nothing was saved',
      warnings => $check->{warnings}
    });
  }
  my @changed = @{$check->{settings}};
  my $dm = $self->app->device_manager;
  $self->render_later;
  $self->$_busy (@{$check->{removed}}, @{$check->{changed}})->then (sub {
    my @busy = @_;
    # The page has the devices' names, and the log their keys.
    return Mojo::Promise->reject (
      join ('; ', map { $dm->name ($_->[0]) . " $_->[1]" } @busy), 'busy',
      join ('; ', map { "$_->[0] $_->[1]" } @busy)
    ) if (@busy);
    my $changes = $self->$_apply ({
      Devices => $devices, map { $_ => $settings->{$_} } @changed
    });
    $self->control_log ($user, 'config',
      'Settings: saved: ' . join (', ', @changed)) if (@changed);
    my @done = map {
      @{$changes->{$_}} ? "$_ " . join (', ', @{$changes->{$_}}) : ()
    } qw (added changed removed);
    $self->control_log ($user, 'config',
      'Devices: saved: ' . (@done ? join ('; ', @done) : 'nothing changed'));
    $self->render (json => { settings => \@changed, %{$changes} });
  })->catch (sub {
    my ($error, $why, $logged) = @_;
    $error =~ s/\n\z//;
    $logged //= $error;
    my $refused = defined $why && $why eq 'busy';
    $self->control_log ($user, 'config',
      'Devices: ' . ($refused ? 'refused: ' : '') . $logged);
    $self->json_error (
      $refused ? 409 : defined $why && $why eq 'failed' ? 502 : 500, $error
    );
  });
}

## Private methods.

# The devices sent in the request, from JSON. Answers 400, and returns
# nothing, if they aren't a JSON object.
$_devices = sub {
  my $self = shift;
  my $devices = eval { from_json ($self->param ('devices') // '') };
  return $devices if (ref $devices eq 'HASH');
  $self->json_error (400, 'The devices are not a JSON object');
  return;
};

# The settings sent in the request, from JSON: none if there is no settings
# field. Answers 400, and returns nothing, if they aren't a JSON object, or
# have one the page doesn't change.
$_settings = sub {
  my $self = shift;
  my $json = $self->param ('settings');
  return {} unless (defined $json);
  my $settings = eval { from_json ($json) };
  unless (ref $settings eq 'HASH') {
    $self->json_error (400, 'The settings are not a JSON object');
    return;
  }
  my %page = map { $_ => 1 } @SETTINGS;
  foreach my $key (sort keys %{$settings}) {
    next if ($page{$key});
    $self->json_error (400, "The page doesn't change the setting $key");
    return;
  }
  return $settings;
};

# Check the settings and devices sent, and return what checkDevices does,
# with the settings that saving would change, the warnings about the
# settings first, then those about the devices, and why saving would log out
# the admin, if it would; and the warnings for the log, as
# { Settings, Devices }, with the devices' keys.
$_check = sub {
  my $self = shift;
  my ($settings, $devices) = @_;
  my $cfg = $self->app->settings;
  my $checked = $cfg->checkSettings ($settings);
  my @settingWarnings = @{$checked->{warnings}};
  my @settingLogged = @{$checked->{logged}};
  # The time zone and data folder sent, or their defaults for null.
  my %defaults = $cfg->defaults;
  my ($timeZone, $dataFolder) = map {
    exists $settings->{$_} ? $settings->{$_} // $defaults{$_} : undef
  } qw (TimeZone DataFolder);
  if (defined $dataFolder) {
    my $refused = $cfg->checkMove ($cfg->dataFolder, $dataFolder);
    if (defined $refused) {
      push @settingWarnings, $refused =~ s/DataFolder/{DataFolder}/r;
      push @settingLogged, $refused;
    }
  }
  # The rules name devices, so they are checked with them. Null is no rules.
  my $rules = exists $settings->{Rules} ? $settings->{Rules} // [] : undef;
  # A new time zone or data folder restarts every device, if it can be used.
  my $check = $self->app->device_manager->checkDevices (
    $devices, @settingWarnings ? (undef, undef) : ($timeZone, $dataFolder),
    $rules
  );
  # The warnings say what is ignored when config.json is read, but here it
  # isn't saved.
  my @warnings = map { s/,[^,]* ignored\z//r }
    @settingWarnings, @{$check->{warnings}};
  my $logged = delete $check->{logged};
  # A setting changes if what is sent isn't what config.json has; null and
  # a setting config.json doesn't have are the same.
  my @changed = grep {
    encode_json ([$settings->{$_}]) ne encode_json ([$cfg->section ($_)])
  } sort keys %{$settings};
  my %result = (
    %{$check}, settings => \@changed, warnings => \@warnings
  );
  # Settings that can't be used can't be saved, so can't log anyone out.
  unless (@settingWarnings) {
    my $logout = $self->$_logsOut ($settings);
    $result{logout} = $logout if (defined $logout);
  }
  return (\%result, { Settings => \@settingLogged, Devices => $logged });
};

# Save the given top-level keys to config.json, apply them to the devices, and
# return the devices that changed, as reload does. For a new data folder,
# stop the devices and move the data first, as nothing may write to it
# meanwhile. Dies if it fails, with the data and the devices as they were.
$_apply = sub {
  my $self = shift;
  my ($keys) = @_;
  my $cfg = $self->app->settings;
  my $dm = $self->app->device_manager;
  unless (exists $keys->{DataFolder}) {
    $cfg->save ($keys);
    return $dm->reload;
  }
  my %defaults = $cfg->defaults;
  my $from = $cfg->dataFolder;
  my $to = $keys->{DataFolder} // $defaults{DataFolder};
  # Copying the data to another drive can take longer than the web server
  # keeps a quiet connection open, which would lose the answer.
  $self->inactivity_timeout (0);
  $dm->close;
  my $moved;
  eval {
    $cfg->moveData ($from, $to);
    $moved = 1;
    $cfg->save ($keys);
    1;
  } or do {
    my $error = $@ =~ s/\n\z//r;
    if ($moved && !eval { $cfg->moveData ($to, $from); 1 }) {
      $error .= "; the data is still in $to: $@";
    }
    $dm->start;
    die "$error\n";
  };
  return $dm->reload;
};

# Return why saving the settings sent would log out the admin sending them,
# or undef if it wouldn't: logging in would need HTTPS, and this request
# wouldn't count as HTTPS under the trusted proxies it would have. The
# settings are ones that can be used.
$_logsOut = sub {
  my $self = shift;
  my ($settings) = @_;
  my $cfg = $self->app->settings;
  my %defaults = $cfg->defaults;
  my $require = $cfg->requireHTTPS;
  $require = $settings->{RequireHTTPS} // $defaults{RequireHTTPS}
    if (exists $settings->{RequireHTTPS});
  return unless ($require);
  my @proxies = $cfg->trustedProxies;
  if (exists $settings->{TrustedProxies}) {
    my $given = $settings->{TrustedProxies} // $defaults{TrustedProxies};
    @proxies = ref $given eq 'ARRAY' ? @{$given} : ($given);
  }
  my $req = $self->req;
  my $forwarded =
    ($req->headers->header ('X-Forwarded-Proto') // '') eq 'https';
  # Over HTTPS to GrowBot itself, rather than counted as HTTPS because a
  # trusted proxy says so. A proxy's own HTTPS to GrowBot isn't told apart,
  # so that asks when it needn't, which is safe.
  my $direct = $req->is_secure && !($req->reverse_proxy && $forwarded);
  my $sender = $self->tx->original_remote_address;
  my $trusted = defined $sender &&
    grep { network_contains ($_, $sender) } @proxies;
  return if ($direct || ($trusted && $forwarded));
  return 'Saving logs you out: logging in will need HTTPS, and this page ' .
    "won't count as HTTPS under the new settings";
};

# Find which of the given devices are busy, and return a promise of each as
# [device, why]: a calibration session, or a pump with a dose running or
# paused. A pump that isn't running can't be dosing. If a pump can't say, it is
# rejected with the error, 'failed', and the error for the log.
$_busy = sub {
  my $self = shift;
  my @devices = @_;
  my $dm = $self->app->device_manager;
  my $calibrations = $self->app->calibrations;
  my @busy;
  my $promise = Mojo::Promise->resolve;
  foreach my $device (@devices) {
    my $session = $calibrations->{$device};
    if (defined $session && $session->{until} > time) {
      push @busy, [$device, "is being calibrated by $session->{user}"];
      next;
    }
    next unless (defined $self->dosing ($device) && $dm->running ($device));
    # One pump after another, each with its own error.
    $promise = $promise->then (sub {
      my $dispensing;
      return $dm->command ($device, 'Dispense')->then (sub {
        (undef, $dispensing) = @_;
        return $dm->command ($device, 'DispensePauseStatus');
      })->then (sub {
        my ($paused) = @_;
        push @busy, [$device, 'has a dose running or paused']
          if ($dispensing || $paused);
      })->catch (sub {
        my ($error) = @_;
        my $name = $dm->name ($device);
        return Mojo::Promise->reject (
          "Unable to tell whether $name is dosing: $error", 'failed',
          "Unable to tell whether $device is dosing: $error"
        );
      });
    });
  }
  return $promise->then (sub { return @busy });
};

1;
