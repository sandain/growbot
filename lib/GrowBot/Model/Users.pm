=encoding utf8

=head1 NAME

GrowBot::Model::Users - The users of the GrowBot web interface.

=head1 SYNOPSIS

  use GrowBot::Model::Users;

  my $users = GrowBot::Model::Users->new ('users.json');
  $users->setUser ('jason', 'admin', 'a long password');
  if ($users->checkPassword ('jason', $password)) {
    ...
  }
  my $role = $users->role ('jason');
  # The role of anyone who isn't logged in.
  my $anonymous = $users->role (undef);

=head1 DESCRIPTION

The users are kept in a JSON file, one user to a line:

  {
    "anonymous": {"Role":"viewer"},
    "jason": {"Password":"$y$j9T$...","Role":"admin"}
  }

Each user has a role, and a password hash. There are three roles, each
including the ones before it:

=over 12

=item C<viewer>

Can view the readings.

=item C<operator>

Can also dose and calibrate.

=item C<admin>

Can also change the configuration.

=back

Anyone who isn't logged in is the user C<anonymous>, which has no password,
so nobody can log in as it, and can be no more than a viewer. With no file,
C<anonymous> is a viewer, and the first user added writes that entry into the
new file. Without the entry, viewing needs a login.

Passwords are hashed with yescrypt, by the system's C<crypt> (libxcrypt), and
only the hashes are kept. The file is readable only by its owner.

The file is read again whenever it changes, so changes apply without a
restart. A user that can't be used, such as one with an unknown role, is left
out, with a warning. A file that can't be read gives nobody access, with a
warning. Each warning is given once for each version of the file.

=head2 Methods

=over 12

=item C<new>

Takes the path of the users file, which needn't exist yet, and returns a new
GrowBot::Model::Users.

=item C<role>

Takes a user name, and returns the user's role, or undef if there is no such
user. Without a name, returns the role of C<anonymous>.

=item C<hasRole>

Takes a user name and a role, and returns true if the user's role is that
role or one that includes it. Without a name, checks C<anonymous>.

=item C<checkPassword>

Takes a user name and a password, and returns true if the password is the
user's. Always false for C<anonymous>. An unknown user takes as long to
refuse as a wrong password.

=item C<validateUser>

Takes a user name and a role, and dies with the reason if they can't be used
together. A name is 1 to 32 letters, digits, dots, dashes, or underscores.

=item C<setUser>

Takes a user name, a role, and a password, and adds the user, or changes the
role and password of the user that exists. C<anonymous> takes no password.
Dies, without changing the file, if the user can't be used, if the password
is shorter than 12 characters, or if the file can't be read or written. The
file is changed as it was written, so users that can't be used are kept,
and so are other settings of the user.

=item C<fingerprint>

Takes a user name and a key, and returns a fingerprint of the user's password
hash, made with the key, or undef if there is no such user, or for
C<anonymous>. It changes when the password does, and tells nothing about the
hash without the key, so a session can carry it.

=item C<secrets>

Takes the path of the secrets file, and returns its secrets, one to a line,
newest first. If there is no file, writes one, readable only by its owner,
with a new random secret. Dies if the file can't be read or written, or holds
no secret.

=back

=head1 DEPENDENCIES

GrowBot::Model::Users requires Perl version 5.14 or later, Mojo::Util, and a
C<crypt> that supports yescrypt, such as libxcrypt, which Debian uses since
bullseye.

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

package GrowBot::Model::Users;

use v5.14;
use strict;
use warnings;
use utf8;
use Digest::SHA qw (hmac_sha256_hex);
use Encode qw (encode);
use Fcntl qw (O_WRONLY O_CREAT O_TRUNC);
use JSON::PP;
use Mojo::Util qw (secure_compare);

# Anyone who isn't logged in.
use constant ANONYMOUS => 'anonymous';

# The roles, each including the ones before it.
my %ROLES = (viewer => 1, operator => 2, admin => 3);

# The shortest password allowed, in characters.
my $MINIMUM_PASSWORD_LENGTH = 12;

# The start of a yescrypt hash, with the cost Debian uses for login passwords.
my $YESCRYPT = '$y$j9T$';

# The digits of crypt's base 64, in order.
my @BASE64 = ('.', '/', '0' .. '9', 'A' .. 'Z', 'a' .. 'z');

# Private methods. Defined below.
my $_load;
my $_read;
my $_write;
my $_writeFile;
my $_crypt;
my $_salt;
my $_randomBytes;

## Public methods.

sub new {
  my $class = shift;
  die "Usage: $class->new ('users.json')" unless (@_ == 1);
  my ($file) = @_;
  return bless {
    file    => $file,
    # The users that can be used, and the version of the file they are from.
    users   => undef,
    version => undef
  }, $class;
}

sub role {
  my ($self, $name) = @_;
  my $users = $self->$_load or return;
  my $user = $users->{$name // ANONYMOUS} or return;
  return $user->{Role};
}

sub hasRole {
  my ($self, $name, $role) = @_;
  my $have = $self->role ($name);
  return 0 unless (defined $have && defined $role && exists $ROLES{$role});
  return $ROLES{$have} >= $ROLES{$role} ? 1 : 0;
}

sub checkPassword {
  my ($self, $name, $password) = @_;
  my $users = $self->$_load // {};
  my $user = (defined $name && $name ne ANONYMOUS) ? $users->{$name} : undef;
  # Hash the password even for an unknown user, against a made-up hash, so
  # that it takes as long to refuse as a wrong password.
  my $stored = defined $user ? $user->{Password} : $YESCRYPT . ('.' x 22) . '$';
  my $hash = $_crypt->($password // '', $stored);
  return (defined $user && defined $hash && secure_compare ($hash, $stored)) ? 1 : 0;
}

sub validateUser {
  my ($self, $name, $role) = @_;
  # Only ASCII, since a name given on the command line isn't decoded.
  die "A user name is 1 to 32 letters, digits, dots, dashes, or underscores\n"
    unless (defined $name && $name =~ /\A[A-Za-z0-9._-]{1,32}\z/);
  die "The role must be viewer, operator, or admin\n"
    unless (defined $role && !ref $role && exists $ROLES{$role});
  die sprintf ("%s can be no more than a viewer\n", ANONYMOUS)
    if ($name eq ANONYMOUS && $ROLES{$role} > $ROLES{viewer});
  return 1;
}

sub setUser {
  my ($self, $name, $role, $password) = @_;
  $self->validateUser ($name, $role);
  my $hash;
  if ($name eq ANONYMOUS) {
    die sprintf ("%s has no password\n", ANONYMOUS) if (defined $password);
  }
  else {
    die "The password must be at least $MINIMUM_PASSWORD_LENGTH characters\n"
      unless (defined $password && length $password >= $MINIMUM_PASSWORD_LENGTH);
    $hash = $_crypt->($password, $YESCRYPT . $_salt->());
    die "Unable to hash the password: this system's crypt has no yescrypt\n"
      unless (defined $hash);
  }
  # Change the file as it was written, so that users that can't be used, and
  # settings of the user that GrowBot doesn't use, are kept.
  my $users = $self->$_read;
  my $user = ref $users->{$name} eq 'HASH' ? $users->{$name} : {};
  $user->{Role} = $role;
  $user->{Password} = $hash if (defined $hash);
  $users->{$name} = $user;
  $self->$_write ($users);
  return 1;
}

sub fingerprint {
  my ($self, $name, $key) = @_;
  return unless (defined $name && $name ne ANONYMOUS && defined $key);
  my $users = $self->$_load or return;
  my $user = $users->{$name} or return;
  # Sixteen hexadecimal digits of the HMAC are plenty to tell passwords apart.
  return substr (hmac_sha256_hex ($user->{Password}, $key), 0, 16);
}

sub secrets {
  my ($self, $file) = @_;
  $_writeFile->($file, unpack ('H*', $_randomBytes->(32)) . "\n")
    unless (-e $file);
  open my $fh, '<', $file or die "Unable to read $file: $!\n";
  my @secrets = grep { length } map { s/\s+//gr } <$fh>;
  close $fh;
  die "$file holds no secret\n" unless (@secrets);
  return @secrets;
}

## Private methods.

# The users that can be used, by name, read again whenever the file has
# changed. Returns undef if the file can't be read, so nobody gets access.
# Warns once for each version of the file.
$_load = sub {
  my $self = shift;
  # The device, inode, size, and time of the file tell whether it has changed:
  # setUser replaces it with a new file, and an edit changes its time or size.
  my @stat = stat $self->{file};
  my $version = @stat ? join (':', @stat[0, 1, 7, 9]) : '';
  return $self->{users}
    if (defined $self->{version} && $self->{version} eq $version);
  $self->{version} = $version;
  $self->{users} = undef;
  my $users = eval { $self->$_read };
  unless (defined $users) {
    warn $@;
    return;
  }
  my %valid;
  foreach my $name (sort keys %{$users}) {
    my $user = ref $users->{$name} eq 'HASH' ? $users->{$name} : {};
    my $password = $user->{Password};
    eval {
      $self->validateUser ($name, $user->{Role});
      # A hash crypt doesn't know as yescrypt would be checked with weaker
      # methods, such as DES, so it is refused.
      die "The password isn't a yescrypt hash\n" unless (
        $name eq ANONYMOUS ||
        (defined $password && !ref $password && $password =~ /\A\$y\$/)
      );
      1;
    } or do {
      warn "Ignored the user $name in $self->{file}: $@";
      next;
    };
    $valid{$name} = { Role => $user->{Role}, Password => $password };
  }
  return $self->{users} = \%valid;
};

# The users file as it was written. Returns the default, anonymous as a
# viewer, if there is no file. Dies if it can't be read, or isn't a JSON
# object.
$_read = sub {
  my $self = shift;
  my $file = $self->{file};
  open my $fh, '<:raw', $file or do {
    return +{ (ANONYMOUS) => { Role => 'viewer' } } if ($!{ENOENT});
    die "Unable to read $file: $!\n";
  };
  my $json = do { local $/; <$fh> };
  close $fh;
  my $users = eval { JSON::PP->new->utf8->decode ($json) };
  die "Unable to read $file: " . ($@ || "it isn't a JSON object\n")
    unless (ref $users eq 'HASH');
  return $users;
};

# Write the users file, one user to a line, in order, so that it is easy to
# edit by hand. JSON::PP, unlike Mojo::JSON, leaves the slashes in the hashes
# as they are.
$_write = sub {
  my ($self, $users) = @_;
  my $json = JSON::PP->new->utf8->canonical->allow_nonref;
  my $text = "{\n" . join (",\n", map {
    sprintf '  %s: %s', $json->encode ($_), $json->encode ($users->{$_})
  } sort keys %{$users}) . "\n}\n";
  $_writeFile->($self->{file}, $text);
};

# Write a file, given as bytes, that only its owner can read. It goes to a new
# file, which then replaces the old one, so a reader never sees half a file.
$_writeFile = sub {
  my ($file, $text) = @_;
  my $temporary = "$file.tmp";
  sysopen my $fh, $temporary, O_WRONLY | O_CREAT | O_TRUNC, 0600 or
    die "Unable to write $temporary: $!\n";
  # sysopen sets the mode only of a new file.
  chmod 0600, $temporary or die "Unable to change the mode of $temporary: $!\n";
  binmode $fh;
  print $fh $text or die "Unable to write $temporary: $!\n";
  close $fh or die "Unable to write $temporary: $!\n";
  rename $temporary, $file or die "Unable to replace $file: $!\n";
};

# Hash a password with yescrypt, given a setting or a stored hash, which
# starts with its setting. Returns undef if crypt failed, which gives "*0" or
# "*1", or if it used another method.
$_crypt = sub {
  my ($password, $setting) = @_;
  my $hash = crypt (encode ('UTF-8', $password), $setting);
  return unless (defined $hash && $hash =~ /\A\$y\$/);
  return $hash;
};

# A random salt: 16 bytes from /dev/urandom, in crypt's base 64. yescrypt
# reads it in groups of three bytes, lowest bits first, and refuses a salt
# whose last digit holds bits that aren't used, so random digits won't do.
$_salt = sub {
  my $salt = '';
  foreach my $group (unpack '(a3)*', $_randomBytes->(16)) {
    my @bytes = unpack 'C*', $group;
    my $value = 0;
    $value |= $bytes[$_] << (8 * $_) foreach (0 .. $#bytes);
    for (my $bits = 0; $bits < 8 * @bytes; $bits += 6) {
      $salt .= $BASE64[$value & 63];
      $value >>= 6;
    }
  }
  return $salt;
};

# The given number of random bytes, from /dev/urandom.
$_randomBytes = sub {
  my ($length) = @_;
  open my $fh, '<:raw', '/dev/urandom' or
    die "Unable to open /dev/urandom: $!\n";
  my $bytes;
  my $count = read $fh, $bytes, $length;
  close $fh;
  die "Unable to read /dev/urandom\n"
    unless (defined $count && $count == $length);
  return $bytes;
};

1;
