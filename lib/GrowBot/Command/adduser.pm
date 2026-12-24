=encoding utf8

=head1 NAME

GrowBot::Command::adduser - Add a user of the web interface, or change one.

=head1 SYNOPSIS

  Usage: growbot adduser NAME ROLE

    sudo -u growbot /opt/growbot/growbot adduser jason admin

  Adds the user NAME, or changes the role and password of the user that
  exists, in users.json beside config.json. ROLE is viewer, operator, or
  admin. Asks for the password twice, without showing it; it must be at least
  12 characters. The user anonymous, anyone who isn't logged in, takes no
  password, and can be no more than a viewer.

  Run it as the account GrowBot runs as, since only that account can read
  users.json. It refuses to run as root.

=head1 DESCRIPTION

GrowBot::Command::adduser is the C<adduser> command of GrowBot, which keeps
the users with L<GrowBot::Model::Users>. When standard input isn't a
terminal, such as a pipe, the password is read from it as it comes.

=head1 DEPENDENCIES

GrowBot::Command::adduser requires Perl version 5.14 or later, and
Mojolicious.

=head1 FEEDBACK

=head2 Reporting Bugs

Report bugs to the GitHub issue tracker at:

L<https://github.com/sandain/growbot/issues>

=head1 AUTHOR

Jason M. Wood L<sandain@hotmail.com|mailto:sandain@hotmail.com>

=head1 COPYRIGHT AND LICENSE

  Copyright (c) 2026 Jason M. Wood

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

package GrowBot::Command::adduser;

use Mojo::Base 'Mojolicious::Command';
use Encode qw (decode);
use POSIX qw ();

use GrowBot::Model::Users;

has description => 'Add a user of the web interface, or change one';
has usage => sub { shift->extract_usage };

# Private methods. Defined below.
my $_readPassword;

## Public methods.

sub run {
  my ($self, @args) = @_;
  die $self->usage unless (@args == 2);
  my ($name, $role) = @args;
  # Only its owner can read users.json, so GrowBot couldn't read one that
  # root wrote.
  die "Run adduser as the account GrowBot runs as, not as root, for " .
    "example:\n  sudo -u growbot /opt/growbot/growbot adduser $name $role\n"
    if ($> == 0);
  my $users = $self->app->users;
  # Check the name and role before asking for a password.
  $users->validateUser ($name, $role);
  my $exists = defined $users->role ($name);
  my $password;
  unless ($name eq GrowBot::Model::Users::ANONYMOUS) {
    say "The user $name exists; their password and role will be changed."
      if ($exists);
    $password = $self->$_readPassword ("Password for $name: ");
    my $again = $self->$_readPassword ('The same password again: ');
    die "The passwords don't match; nothing was changed.\n"
      unless ($password eq $again);
  }
  $users->setUser ($name, $role, $password);
  say $exists ? "Changed $name to $role." : "Added $name as $role.";
}

## Private methods.

# Read a line from standard input, without showing it when standard input is
# a terminal.
$_readPassword = sub {
  my ($self, $prompt) = @_;
  local $| = 1;
  print $prompt;
  my $terminal = POSIX::Termios->new;
  my $flags;
  if (-t STDIN && $terminal->getattr (fileno STDIN)) {
    $flags = $terminal->getlflag;
    $terminal->setlflag ($flags & ~POSIX::ECHO);
    $terminal->setattr (fileno STDIN, POSIX::TCSANOW);
  }
  # Show what is typed again, also after Ctrl-C. The Enter wasn't shown, so
  # end the line.
  my $restore = sub {
    return unless (defined $flags);
    $terminal->setlflag ($flags);
    $terminal->setattr (fileno STDIN, POSIX::TCSANOW);
    print "\n";
  };
  local $SIG{INT} = sub {
    $restore->();
    exit 130;
  };
  my $password = <STDIN>;
  $restore->();
  die "No password given; nothing was changed.\n" unless (defined $password);
  $password =~ s/\r?\n\z//;
  # Standard input gives bytes, and a login gives the password as text.
  my $text = eval {
    decode ('UTF-8', $password, Encode::FB_CROAK | Encode::LEAVE_SRC)
  };
  die "The password is not UTF-8; nothing was changed.\n" unless (defined $text);
  return $text;
};

1;
