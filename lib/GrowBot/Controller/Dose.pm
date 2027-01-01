=encoding utf8

=head1 NAME

GrowBot::Controller::Dose

=head1 SYNOPSIS

  # Called automatically by Mojolicious routing.

=head1 DESCRIPTION

Controller for the dosing page of a pump, for the operator role. The page's
script sends the other requests, and each is answered in JSON: the result, or
C<{ error }>. Each returns 404 Not Found if the device isn't configured, or
can't dispense, and 403 Forbidden if the request has no valid form token, in
the C<X-CSRF-Token> header or the C<csrf_token> field. A pump that fails
answers 502 Bad Gateway, with its error.

Each dose, pause, stop, and calibration is written to the control log, with
the result or the error.

=head2 Actions

=over 12

=item C<show>

Renders the dosing page.

=item C<status>

Returns the pump's state: C<volume>, the volume of its current or last dose;
C<dispensing> and C<paused>, true or false; C<total>, the volume it has
dispensed since it was powered on; C<calibration>, its calibration state, as
the pump gives it; and C<dosed>, the volume in its record of the last 24
hours. Volumes are in mL.

=item C<dispense>

Sends a dose, checked against the pump's limits by the device manager, and
returns its C<result>. Takes C<mode>, the way to dose, and its values:
C<volume> takes C<volume>; C<time>, a volume over a time, takes C<volume>
and C<minutes>; and C<rate> takes C<rate>, in mL a minute, and C<minutes>. A
dose that is refused, over a limit or not a number, answers 400 Bad Request,
as does a missing value or an unknown mode.

=item C<pause>

Pauses the dose, or carries on if it is paused, and returns whether it is
C<paused>. Answers 409 Conflict, and sends nothing, if the pump has no dose
running or paused.

=item C<stop>

Stops the dose.

=item C<calibrate>

Calibrates the pump with C<volume>, the volume its last dose dispensed, as
measured, or clears its calibration with C<clear>, and returns the C<result>
and the new C<calibration>. A missing volume, or one that isn't a number,
answers 400 Bad Request. The pump calibrates the kind of dose that came last:
a volume, or a volume over a time.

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

package GrowBot::Controller::Dose;

use Mojo::Base 'Mojolicious::Controller';
use Mojo::JSON qw (true false);
use Mojo::Promise;
use Scalar::Util qw (looks_like_number);

# The ways to dose, and the values each takes, in the order the device
# manager takes them.
my %MODES = (
  volume => [qw (volume)],
  time   => [qw (volume minutes)],
  rate   => [qw (rate minutes)]
);

# What each value is, for an error that says it is missing.
my %VALUE_NAMES = (volume => 'volume', minutes => 'time', rate => 'rate');

# Private methods. Defined below.
my $_pump;
my $_number;

## Public methods.

sub show {
  my $self = shift;
  return $self->reply->not_found
    unless (defined $self->dosing ($self->stash ('name')));
  $self->render (template => 'dose');
}

sub status {
  my $self = shift;
  my $device = $self->stash ('name');
  $self->$_pump or return;
  return unless ($self->check_form_token ('dose', $device));
  my $dm = $self->app->device_manager;
  my %status;
  $self->render_later;
  $dm->command ($device, 'Dispense')->then (sub {
    my ($volume, $dispensing) = @_;
    $status{volume} = $self->$_number ($volume);
    # Any answer but 0 means it is dispensing.
    $status{dispensing} = $dispensing ? true : false;
    return $dm->command ($device, 'DispensePauseStatus');
  })->then (sub {
    my ($paused) = @_;
    $status{paused} = $paused ? true : false;
    return $dm->command ($device, 'DispensedTotalVolume');
  })->then (sub {
    my ($total) = @_;
    $status{total} = $self->$_number ($total);
    return $dm->command ($device, 'Calibrate');
  })->then (sub {
    my ($calibration) = @_;
    $status{calibration} = $self->$_number ($calibration);
    $status{dosed} = 0 + $dm->dosed ($device);
    $self->render (json => \%status);
  })->catch (sub {
    my ($error) = @_;
    $self->json_error (502, $error);
  });
}

sub dispense {
  my $self = shift;
  my $device = $self->stash ('name');
  $self->$_pump or return;
  return unless ($self->check_form_token ('dose', $device));
  my $mode = $self->param ('mode') // '';
  return $self->json_error (400, "There is no way to dose '$mode'")
    unless (exists $MODES{$mode});
  my @args;
  foreach my $name (@{$MODES{$mode}}) {
    my $value = $self->param ($name) // '';
    return $self->json_error (400, "The dose needs a $VALUE_NAMES{$name}")
      unless (length $value);
    push @args, $value;
  }
  my $command = $mode eq 'rate' ? 'DispenseConstant' : 'Dispense';
  my $user = $self->acting_user;
  my $dose = "$device $command @args";
  $self->render_later;
  $self->app->device_manager->command ($device, $command, @args)->then (sub {
    my @result = @_;
    $self->control_log ($user, 'dose', "$dose: dispensing");
    $self->render (json => { result => \@result });
  })->catch (sub {
    my ($error, $refused) = @_;
    $self->control_log ($user, 'dose', "$dose: $error");
    $self->json_error (defined $refused ? 400 : 502, $error);
  });
}

sub pause {
  my $self = shift;
  my $device = $self->stash ('name');
  $self->$_pump or return;
  return unless ($self->check_form_token ('dose', $device));
  my $dm = $self->app->device_manager;
  my $user = $self->acting_user;
  my $name = $dm->name ($device);
  my $dispensing;
  $self->render_later;
  $dm->command ($device, 'Dispense')->then (sub {
    (undef, $dispensing) = @_;
    return $dm->command ($device, 'DispensePauseStatus');
  })->then (sub {
    my ($paused) = @_;
    # The pump answers a pause without a dose with an error that doesn't
    # say why.
    return Mojo::Promise->reject ("$name has no dose to pause", 'idle')
      unless ($dispensing || $paused);
    return $dm->command ($device, 'DispensePause');
  })->then (sub {
    # The pump's pause carries on a paused dose, so ask which it did.
    return $dm->command ($device, 'DispensePauseStatus');
  })->then (sub {
    my ($paused) = @_;
    $self->control_log ($user, 'dose',
      "$device: " . ($paused ? 'paused' : 'carried on'));
    $self->render (json => { paused => $paused ? true : false });
  })->catch (sub {
    my ($error, $idle) = @_;
    $self->control_log ($user, 'dose', "$device pause: $error");
    $self->json_error (defined $idle ? 409 : 502, $error);
  });
}

sub stop {
  my $self = shift;
  my $device = $self->stash ('name');
  $self->$_pump or return;
  return unless ($self->check_form_token ('dose', $device));
  my $user = $self->acting_user;
  $self->render_later;
  $self->app->device_manager->command ($device, 'DispenseStop')->then (sub {
    $self->control_log ($user, 'dose', "$device: stopped");
    $self->render (json => {});
  })->catch (sub {
    my ($error) = @_;
    $self->control_log ($user, 'dose', "$device stop: $error");
    $self->json_error (502, $error);
  });
}

sub calibrate {
  my $self = shift;
  my $device = $self->stash ('name');
  $self->$_pump or return;
  return unless ($self->check_form_token ('calibrate', $device));
  my @args;
  if ($self->param ('clear')) {
    @args = ('clear');
  }
  else {
    my $volume = $self->param ('volume') // '';
    return $self->json_error (400,
      'The calibration needs the volume that came out'
    ) unless (length $volume);
    return $self->json_error (400,
      "The volume that came out, '$volume', is not a number"
    ) unless (looks_like_number ($volume));
    @args = ('single', $volume);
  }
  my $dm = $self->app->device_manager;
  my $user = $self->acting_user;
  my $done = $args[0] eq 'clear' ? 'cleared' : 'calibrated';
  my ($logged, @result);
  $self->render_later;
  $dm->command ($device, 'Calibrate', @args)->then (sub {
    @result = @_;
    $self->control_log ($user, 'calibrate', "$device @args: $done");
    $logged = 1;
    return $dm->command ($device, 'Calibrate');
  })->then (sub {
    my ($calibration) = @_;
    $self->render (json => {
      result => \@result, calibration => $self->$_number ($calibration)
    });
  })->catch (sub {
    my ($error) = @_;
    $self->control_log ($user, 'calibrate', "$device @args: $error")
      unless ($logged);
    $self->json_error (502, $error);
  });
}

## Private methods.

# Whether the device in the URL can be dosed on this page. Answers 404, and
# returns false, if not.
$_pump = sub {
  my $self = shift;
  my $device = $self->stash ('name');
  return 1 if (defined $self->dosing ($device));
  $self->json_error (404, "There is no pump $device to dose");
  return 0;
};

# A pump's answer as a number for JSON, or as it is if it isn't one.
$_number = sub {
  my $self = shift;
  my ($value) = @_;
  return looks_like_number ($value) ? 0 + $value : $value;
};

1;
