package GrowBot::Controller::Login;

use Mojo::Base 'Mojolicious::Controller';

# Where to go after logging in, from ?next=: a path on this site, or the
# dashboard. Not "//host", which a browser takes as another site, nor a
# backslash, which some browsers take as a slash.
my $_next = sub {
  my $self = shift;
  my $next = $self->param ('next') // '';
  return $next =~ m{\A/(?![/\\])[^\\\s]*\z} ? $next : '/';
};

=head2 Actions

=head3 show

  Renders the login page.

=cut

sub show {
  my $self = shift;
  $self->render (template => 'login', next => $self->$_next);
}

=head3 login

  Logs in with the name and password from the login page, then goes to the
  page in ?next=. The session holds the name, and a fingerprint of the
  password, so changing the password logs the user out everywhere.

=cut

sub login {
  my $self = shift;
  my $next = $self->$_next;
  # A form from another site, or one from an earlier session, has no valid
  # token.
  if ($self->validation->csrf_protect->has_error ('csrf_token')) {
    return $self->render (
      template => 'login', next => $next, status => 403,
      error => 'The page had expired. Please try again.'
    );
  }
  my $name = $self->param ('name') // '';
  my $users = $self->app->users;
  unless ($users->checkPassword ($name, $self->param ('password'))) {
    return $self->render (
      template => 'login', next => $next, status => 401,
      error => 'Wrong name or password.'
    );
  }
  # The new session gets a new form token, and current_user looks again.
  delete $self->session->{csrf_token};
  delete $self->stash->{'growbot.user'};
  $self->session (
    user => $name,
    fingerprint => $users->fingerprint ($name, $self->app->secrets->[0])
  );
  $self->redirect_to ($next);
}

=head3 logout

  Logs out, then goes to the dashboard.

=cut

sub logout {
  my $self = shift;
  if ($self->validation->csrf_protect->has_error ('csrf_token')) {
    return $self->render (
      text => "The page had expired. Please try again.\n", format => 'txt',
      status => 403
    );
  }
  $self->session (expires => 1);
  $self->redirect_to ('/');
}

1;
