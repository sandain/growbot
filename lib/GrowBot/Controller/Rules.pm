=encoding utf8

=head1 NAME

GrowBot::Controller::Rules

=head1 SYNOPSIS

  # Called automatically by Mojolicious routing.

=head1 DESCRIPTION

Controller for the rules page, for the operator role. The page's script sends
the other request, which is answered in JSON: the result, or C<{ error }>.

=head2 Actions

=over 12

=item C<show>

Renders the rules page: whether the automatic responses are on, and each rule
with its state.

=item C<automatic>

Turns the automatic responses on, if C<on> is 1, or off, if it is 0, by saving
C<AutomaticResponses> in config.json, and returns C<on>, true or false. It
applies at once, and is written to the control log. Answers 403 Forbidden if
the request has no valid form token, in the C<X-CSRF-Token> header or the
C<csrf_token> field, 400 Bad Request for any other C<on>, and 500 Internal
Server Error if config.json can't be saved.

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

package GrowBot::Controller::Rules;

use Mojo::Base 'Mojolicious::Controller';
use DateTime;
use Mojo::JSON qw (true false);

## Public methods.

sub show {
  my $self = shift;
  my $settings = $self->app->settings;
  my @rules = $self->app->rules->states;
  # The times the responses last ran, in the configured time zone.
  foreach my $response (map { @{$_->{responses}} } @rules) {
    next unless (defined $response->{ran});
    my $time = DateTime->from_epoch (
      epoch => $response->{ran}, time_zone => $settings->timeZone
    );
    $response->{ran} = $time->ymd . ' ' . $time->hms;
  }
  $self->render (
    template => 'rules', rules => \@rules,
    automatic => $settings->automaticResponses
  );
}

sub automatic {
  my $self = shift;
  return unless ($self->check_form_token ('config', 'AutomaticResponses'));
  my $on = $self->param ('on') // '';
  return $self->json_error (400, 'The automatic responses can be on or off')
    unless ($on =~ /\A[01]\z/);
  my $user = $self->acting_user;
  my $value = $on ? true : false;
  unless (eval {
    $self->app->settings->save ({ AutomaticResponses => $value });
    1;
  }) {
    # Mojolicious turns a die into an exception object, with context.
    my $error = (ref $@ ? $@->message : $@) =~ s/\s+\z//r;
    $self->control_log ($user, 'config', "AutomaticResponses: $error");
    return $self->json_error (500, $error);
  }
  $self->control_log ($user, 'config',
    'AutomaticResponses: turned ' . ($on ? 'on' : 'off'));
  $self->render (json => { on => $value });
}

1;
