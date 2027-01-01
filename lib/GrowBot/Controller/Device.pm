=encoding utf8

=head1 NAME

GrowBot::Controller::Device

=head1 SYNOPSIS

  # Called automatically by Mojolicious routing.

=head1 DESCRIPTION

Controller for GrowBot device pages, providing views of current readings
and historical data for each device. Each action returns 404 Not Found if the
device isn't configured, if the device has no such measurement type, or if an
SVG plot hasn't been drawn yet.

=head2 Actions

=over 12

=item C<show>

Renders the device page.

=item C<current>

Renders the current status of a device.

=item C<current_type>

Renders the current status of a specific device action type.

=item C<history>

Renders the history for a device.

=item C<history_type>

Renders the history for a specific device action type. As JSON or text, it
lists the readings of the last C<days> days, given as a query parameter: 1 by
default, and at most 31.

=item C<picture>

Sends the newest picture of a camera. Returns 404 Not Found if the device isn't
a camera, or has no picture yet.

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

package GrowBot::Controller::Device;

use Mojo::Base 'Mojolicious::Controller';

# The period of the history readings, in days: the default and the maximum.
# The maximum matches the month shown in the history plot.
use constant DEFAULT_DAYS => 1;
use constant MAX_DAYS => 31;

# Private methods. Defined below.
my $_known;
my $_plot;

## Public methods.

sub show {
  my $self = shift;
  return $self->reply->not_found unless ($self->$_known);
  $self->render (template => 'device');
}

sub current {
  my $self = shift;
  return $self->reply->not_found unless ($self->$_known);
  $self->render (template => 'device_current');
}

sub current_type {
  my $self = shift;
  return $self->reply->not_found
    unless ($self->$_known && $self->$_plot ('current'));
  $self->render (template => 'device_current_type');
}

sub history {
  my $self = shift;
  return $self->reply->not_found unless ($self->$_known);
  $self->render (template => 'device_history');
}

sub history_type {
  my $self = shift;
  return $self->reply->not_found
    unless ($self->$_known && $self->$_plot ('history'));
  # The readings as JSON or text cover the number of days in ?days=.
  if (grep { $_ eq $self->stash ('format') } ('json', 'txt')) {
    my $days = $self->param ('days') // DEFAULT_DAYS;
    return $self->render (
      text => sprintf ("days must be a whole number from 1 to %d\n", MAX_DAYS),
      format => 'txt',
      status => 400
    ) unless ($days =~ /^\d+\z/ && $days >= 1 && $days <= MAX_DAYS);
    $self->stash (days => $days);
  }
  $self->render (template => 'device_history_type');
}

sub picture {
  my $self = shift;
  my $name = $self->stash ('name');
  return $self->reply->not_found unless (defined $self->camera ($name));
  my $picture = $self->app->device_manager->latestPicture ($name);
  return $self->reply->not_found unless (defined $picture);
  # Keep proxies from storing the picture, and browsers from showing an old one.
  $self->res->headers->cache_control ('private, no-cache');
  $self->reply->file ($picture->{file});
}

## Private methods.

# Whether the URL names a configured device and, if it names a measurement,
# one the device has.
$_known = sub {
  my $self = shift;
  my $name = $self->stash ('name');
  my $type = $self->stash ('type');
  my $devices = $self->gb_config->{Devices};
  return 0 unless (exists $devices->{$name});
  return 1 unless (defined $type);
  my $measure = $devices->{$name}{Actions}{Measure} // {};
  return defined $measure->{Type}{$type};
};

# Stash the SVG plot drawn by the given helper, current or history, when the
# format is svg.  Returns false if the plot hasn't been drawn yet.
$_plot = sub {
  my $self = shift;
  my ($helper) = @_;
  return 1 unless ($self->stash ('format') eq 'svg');
  my $svg = $self->helpers->$helper (
    $self->stash ('name'), $self->stash ('type'), 'svg', 0
  );
  return 0 unless (defined $svg);
  $self->stash (svg => $svg);
  return 1;
};

1;
