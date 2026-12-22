package GrowBot::Controller::Login;

use Mojo::Base 'Mojolicious::Controller';
use List::Util qw (min);

# How many failed logins from one address may be made before each further try
# must wait, and the first and the longest wait, in seconds. The wait doubles
# with each failure. The failures are forgotten an hour after the last one.
use constant FREE_FAILURES => 5;
use constant FIRST_WAIT => 60;
use constant LONGEST_WAIT => 3600;
use constant FORGET_AFTER => 3600;

# The message on the login page, in place of the form, when logging in needs
# HTTPS and the page arrived over plain HTTP.
use constant NEEDS_HTTPS =>
  'Logging in needs HTTPS, but this page arrived over plain HTTP.';

# Where to go after logging in, from ?next=: a path on this site, or the
# dashboard. Not "//host", which a browser takes as another site, nor a
# backslash, which some browsers take as a slash.
my $_next = sub {
  my $self = shift;
  my $next = $self->param ('next') // '';
  return $next =~ m{\A/(?![/\\])[^\\\s]*\z} ? $next : '/';
};

# The name given on the login page, for the control log, or "unknown" if it
# isn't a user's: someone may have typed their password there.
my $_givenName = sub {
  my $self = shift;
  my $name = $self->param ('name') // '';
  return defined $self->app->users->role ($name) ? $name : 'unknown';
};

# True if logging in needs HTTPS, and the request didn't arrive over it: the
# password could be read on the way.
my $_needsHTTPS = sub {
  my $self = shift;
  return $self->app->settings->requireHTTPS && !$self->req->is_secure;
};

# Who is logging out, for the control log.
my $_leavingName = sub {
  my $self = shift;
  return $self->current_user // 'anonymous';
};

=head2 Actions

=head3 show

  Renders the login page.
  When logging in needs HTTPS, over plain HTTP the page says so in place of
  the form.

=cut

sub show {
  my $self = shift;
  if ($self->$_needsHTTPS) {
    return $self->render (
      template => 'login', next => $self->$_next, error => NEEDS_HTTPS,
      no_form => 1
    );
  }
  $self->render (template => 'login', next => $self->$_next);
}

=head3 login

  Logs in with the name and password from the login page, then goes to the
  page in ?next=. The session holds the name, and a fingerprint of the
  password, so changing the password logs the user out everywhere. After
  five failed logins from one address, each further try must wait: a
  minute, then two, four, and so on, up to an hour. A try that must wait
  is refused without checking the password.
  When logging in needs HTTPS, a try over plain HTTP is also refused.
  Each try is written to the control log.

=cut

sub login {
  my $self = shift;
  my $next = $self->$_next;
  # Refused before the password is read.
  if ($self->$_needsHTTPS) {
    $self->control_log ($self->$_givenName, 'login', 'refused: not HTTPS');
    return $self->render (
      template => 'login', next => $next, status => 403, error => NEEDS_HTTPS,
      no_form => 1
    );
  }
  # A form from another site, or one from an earlier session, has no valid
  # token.
  if ($self->validation->csrf_protect->has_error ('csrf_token')) {
    $self->control_log ($self->$_givenName, 'login', 'refused: the page had expired');
    return $self->render (
      template => 'login', next => $next, status => 403,
      error => 'The page had expired. Please try again.'
    );
  }
  my $address = $self->tx->remote_address;
  my $failures = $self->app->login_failures;
  my $now = time;
  delete @{$failures}{
    grep { $failures->{$_}{last} + FORGET_AFTER <= $now } keys %{$failures}
  };
  my $wait = exists $failures->{$address} ? $failures->{$address}{until} - $now : 0;
  if ($wait > 0) {
    my $minutes = int (($wait + 59) / 60);
    $self->res->headers->header ('Retry-After' => $wait);
    $self->control_log ($self->$_givenName, 'login', 'refused: too many failed logins');
    return $self->render (
      template => 'login', next => $next, status => 429,
      error => sprintf ('Too many failed logins. Please try again in %d %s.',
        $minutes, $minutes == 1 ? 'minute' : 'minutes')
    );
  }
  my $name = $self->param ('name') // '';
  my $users = $self->app->users;
  unless ($users->checkPassword ($name, $self->param ('password'))) {
    my $failure = $failures->{$address} //= { count => 0 };
    $failure->{count}++;
    $failure->{last} = $now;
    $failure->{until} = $failure->{count} < FREE_FAILURES ? 0 : $now + min (
      FIRST_WAIT * 2 ** ($failure->{count} - FREE_FAILURES), LONGEST_WAIT
    );
    $self->control_log ($self->$_givenName, 'login', 'wrong name or password');
    return $self->render (
      template => 'login', next => $next, status => 401,
      error => 'Wrong name or password.'
    );
  }
  delete $failures->{$address};
  # The new session gets a new form token, and current_user looks again.
  delete $self->session->{csrf_token};
  delete $self->stash->{'growbot.user'};
  $self->session (
    user => $name,
    fingerprint => $users->fingerprint ($name, $self->app->secrets->[0])
  );
  $self->control_log ($name, 'login', 'logged in');
  $self->redirect_to ($next);
}

=head3 logout

  Logs out, then goes to the dashboard.
  Each try is written to the control log.

=cut

sub logout {
  my $self = shift;
  if ($self->validation->csrf_protect->has_error ('csrf_token')) {
    $self->control_log ($self->$_leavingName, 'logout', 'refused: the page had expired');
    return $self->render (
      text => "The page had expired. Please try again.\n", format => 'txt',
      status => 403
    );
  }
  $self->control_log ($self->$_leavingName, 'logout', 'logged out');
  $self->session (expires => 1);
  $self->redirect_to ('/');
}

1;
