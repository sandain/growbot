=encoding utf8

=head1 NAME

GrowBot::Controller::Calibrate

=head1 SYNOPSIS

  # Called automatically by Mojolicious routing.

=head1 DESCRIPTION

Controller for the calibration page of a device, for the operator role. The
page's script sends the other requests, and each is answered in JSON: the
result, or C<{ error }>. Each returns 404 Not Found if the device isn't
configured, or isn't calibrated on this page, and 403 Forbidden if the
request has no valid form token, in the C<X-CSRF-Token> header or the
C<csrf_token> field.

A calibration session keeps the device's readings from being saved, so that
readings of the calibration solution reach neither the history nor the rules.
One operator at a time has the session of a device; it ends when the operator
finishes, or 15 minutes after the last request, so a closed browser can't
leave it on. Every request but C<start> needs the session, and answers 409
Conflict without it. A device that fails answers 502 Bad Gateway, with its
error.

Before each change to the calibration, a step or a restore, the calibration
is backed up, with the user and the change, if the device can export it. A
change whose backup fails isn't made. The backups are listed on the page, and
in the answers to C<start>, C<step>, and C<restore>, as C<backups>, newest
first: { name, time, user, change }.

Each start, step, restore, and finish is written to the control log, with the
device's answer or the error.

=head2 Actions

=over 12

=item C<show>

Renders the calibration page.

=item C<start>

Starts a calibration session, or carries on the operator's own, and returns
the calibration C<status>: null for a device that has none. Also returns
C<backups>.

=item C<step>

Sends one calibration command, and returns its C<result> and the new
C<status>, and C<backups>. Takes C<point>, the word of one of the device's
points, and C<value> for a point that takes one, or C<point> C<clear>.

=item C<restore>

Restores the backup named by C<backup>, and returns its C<result>, the new
C<status>, and C<backups>. Answers 404 if the device has no such backup, and
400 if it can't export its calibration.

=item C<reading>

Measures, without saving, and returns the C<reading>, as
{ type => { value, unit } } in the device's own units: the units the
calibration values are in.

=item C<finish>

Ends the calibration session, so the readings are saved again.

=back

=head1 DEPENDENCIES

GrowBot::Controller::Calibrate requires Perl version 5.14 or later, in
addition to Mojolicious.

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

package GrowBot::Controller::Calibrate;

use Mojo::Base 'Mojolicious::Controller';
use Mojo::Promise;

# How long a calibration session lasts after its last request, in seconds.
use constant SESSION_SECONDS => 900;

# Private methods. Defined below.
my $_fail;
my $_user;
my $_calibrate;
my $_tokenOk;
my $_session;
my $_hasSession;
my $_extend;
my $_status;
my $_backup;
my $_listBackups;

## Public methods.

sub show {
  my $self = shift;
  my $device = $self->stash ('name');
  my $calibrate = $self->calibration ($device);
  return $self->reply->not_found unless (defined $calibrate);
  # No backups for a device that can't be backed up.
  my $backups = $self->app->device_manager->canBackupCalibration ($device)
    ? $self->$_listBackups ($device)
    : undef;
  $self->render (
    template => 'calibrate', calibrate => $calibrate, backups => $backups
  );
}

sub start {
  my $self = shift;
  my $calibrate = $self->$_calibrate or return;
  return unless ($self->$_tokenOk);
  my $device = $self->stash ('name');
  my $user = $self->$_user;
  my $session = $self->$_session ($device);
  return $self->$_fail (409, "$device is being calibrated by $session->{user}")
    if (defined $session && $session->{user} ne $user);
  $self->render_later;
  $self->$_extend ($device)->then (sub {
    $self->control_log ($user, 'calibrate', "$device: started");
    return $self->$_status ($device, $calibrate);
  })->then (sub {
    my ($status) = @_;
    $self->render (json => {
      status => $status, backups => $self->$_listBackups ($device)
    });
  })->catch (sub {
    my ($error) = @_;
    # Not started, so another operator may start.
    delete $self->app->calibrations->{$device} unless (defined $session);
    $self->control_log ($user, 'calibrate', "$device: $error");
    $self->$_fail (502, $error);
  });
}

sub step {
  my $self = shift;
  my $calibrate = $self->$_calibrate or return;
  return unless ($self->$_tokenOk);
  my $device = $self->stash ('name');
  return unless ($self->$_hasSession ($device));
  my $point = $self->param ('point') // '';
  my @args;
  if ($point eq 'clear' && ($calibrate->{Status} // 1)) {
    @args = ('clear');
  }
  else {
    my ($found) = grep { $_->{Arg} eq $point } @{$calibrate->{Points}};
    return $self->$_fail (400, "$device has no calibration point '$point'")
      unless (defined $found);
    @args = ($point);
    # The driver checks the value itself.
    if (exists $found->{Value}) {
      my $value = $self->param ('value') // '';
      return $self->$_fail (400, "The $point point needs a value")
        unless (length $value);
      push @args, $value;
    }
  }
  my $user = $self->$_user;
  my $done = $point eq 'clear' ? 'cleared' : 'calibrated';
  my ($logged, @result);
  $self->render_later;
  $self->$_extend ($device)->then (sub {
    return $self->$_backup ($device, "@args");
  })->then (sub {
    return $self->app->device_manager->command ($device, 'Calibrate', @args);
  })->then (sub {
    @result = @_;
    $self->control_log ($user, 'calibrate', "$device @args: $done");
    $logged = 1;
    return $self->$_status ($device, $calibrate);
  })->then (sub {
    my ($status) = @_;
    $self->render (json => {
      result => \@result, status => $status,
      backups => $self->$_listBackups ($device)
    });
  })->catch (sub {
    my ($error) = @_;
    $self->control_log ($user, 'calibrate', "$device @args: $error")
      unless ($logged);
    $self->$_fail (502, $error);
  });
}

sub restore {
  my $self = shift;
  my $calibrate = $self->$_calibrate or return;
  return unless ($self->$_tokenOk);
  my $device = $self->stash ('name');
  my $dm = $self->app->device_manager;
  return $self->$_fail (400,
    "$device can't export its calibration, so it can't be restored"
  ) unless ($dm->canBackupCalibration ($device));
  return unless ($self->$_hasSession ($device));
  my $backup = $self->param ('backup') // '';
  return $self->$_fail (404, "There is no backup $backup of $device")
    unless (grep { $_->{name} eq $backup } $dm->calibrationBackups ($device));
  my $user = $self->$_user;
  my ($logged, @result);
  $self->render_later;
  $self->$_extend ($device)->then (sub {
    return $self->$_backup ($device, "restore $backup");
  })->then (sub {
    return $dm->restoreCalibration ($device, $backup);
  })->then (sub {
    @result = @_;
    $self->control_log (
      $user, 'calibrate', "$device restore $backup: restored"
    );
    $logged = 1;
    return $self->$_status ($device, $calibrate);
  })->then (sub {
    my ($status) = @_;
    $self->render (json => {
      result => \@result, status => $status,
      backups => $self->$_listBackups ($device)
    });
  })->catch (sub {
    my ($error) = @_;
    $self->control_log ($user, 'calibrate', "$device restore $backup: $error")
      unless ($logged);
    $self->$_fail (502, $error);
  });
}

sub reading {
  my $self = shift;
  $self->$_calibrate or return;
  return unless ($self->$_tokenOk);
  my $device = $self->stash ('name');
  return unless ($self->$_hasSession ($device));
  $self->render_later;
  $self->$_extend ($device)->then (sub {
    return $self->app->device_manager->command ($device, 'Measure');
  })->then (sub {
    my ($reading) = @_;
    $self->render (json => { reading => $reading });
  })->catch (sub {
    my ($error) = @_;
    $self->$_fail (502, $error);
  });
}

sub finish {
  my $self = shift;
  $self->$_calibrate or return;
  return unless ($self->$_tokenOk);
  my $device = $self->stash ('name');
  return unless ($self->$_hasSession ($device));
  my $user = $self->$_user;
  delete $self->app->calibrations->{$device};
  $self->render_later;
  $self->app->device_manager->calibrating ($device, 0)->then (sub {
    $self->control_log ($user, 'calibrate', "$device: finished");
    $self->render (json => {});
  })->catch (sub {
    my ($error) = @_;
    $self->control_log ($user, 'calibrate', "$device: $error");
    $self->$_fail (502, $error);
  });
}

## Private methods.

# Answer with an error, in JSON.
$_fail = sub {
  my $self = shift;
  my ($status, $error) = @_;
  $self->render (json => { error => $error }, status => $status);
};

# The user making the request, for the session and the control log.
$_user = sub {
  my $self = shift;
  return $self->current_user // 'anonymous';
};

# The Calibrate action of the device in the URL. Answers 404, and returns
# undef, if it isn't calibrated on this page.
$_calibrate = sub {
  my $self = shift;
  my $calibrate = $self->calibration ($self->stash ('name'));
  $self->$_fail (404, 'There is no device ' . $self->stash ('name') .
    ' to calibrate here') unless (defined $calibrate);
  return $calibrate;
};

# Whether the request has the page's form token. Answers 403, and returns
# false, if it doesn't: it came from another site, or an earlier session.
$_tokenOk = sub {
  my $self = shift;
  return 1 unless ($self->validation->csrf_protect->has_error ('csrf_token'));
  $self->control_log ($self->$_user, 'calibrate',
    $self->stash ('name') . ': refused: the page had expired');
  $self->$_fail (403, 'The page had expired. Please reload it.');
  return 0;
};

# The calibration session of a device, as { user, until }, or undef if there
# is none, or it has lapsed.
$_session = sub {
  my $self = shift;
  my ($device) = @_;
  my $sessions = $self->app->calibrations;
  my $session = $sessions->{$device} or return;
  return $session if ($session->{until} > time);
  delete $sessions->{$device};
  return;
};

# Whether the user has the device's session. Answers 409, and returns false,
# if not.
$_hasSession = sub {
  my $self = shift;
  my ($device) = @_;
  my $session = $self->$_session ($device);
  return 1 if (defined $session && $session->{user} eq $self->$_user);
  $self->$_fail (409, defined $session
    ? "$device is being calibrated by $session->{user}"
    : "Start calibrating $device first");
  return 0;
};

# Count the session's time again from now, here and in the device process.
# Returns a promise.
$_extend = sub {
  my $self = shift;
  my ($device) = @_;
  $self->app->calibrations->{$device} = {
    user => $self->$_user, until => time + SESSION_SECONDS
  };
  return $self->app->device_manager->calibrating ($device, SESSION_SECONDS);
};

# A promise of the device's calibration status, or of undef for a device that
# has none.
$_status = sub {
  my $self = shift;
  my ($device, $calibrate) = @_;
  return Mojo::Promise->resolve (undef) unless ($calibrate->{Status} // 1);
  return $self->app->device_manager->command ($device, 'Calibrate');
};

# Back up the device's calibration before a change, if it can be backed up.
# Returns a promise, rejected if the backup fails, so that the change isn't
# made.
$_backup = sub {
  my $self = shift;
  my ($device, $change) = @_;
  my $dm = $self->app->device_manager;
  return Mojo::Promise->resolve unless ($dm->canBackupCalibration ($device));
  return $dm->backupCalibration ($device, $self->$_user, $change)->catch (sub {
    my ($error) = @_;
    return Mojo::Promise->reject (
      "Unable to back up the calibration, so it wasn't changed: $error"
    );
  });
};

# The device's backups, newest first.
$_listBackups = sub {
  my $self = shift;
  my ($device) = @_;
  return [ $self->app->device_manager->calibrationBackups ($device) ];
};

1;
