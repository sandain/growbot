use strict;
use warnings;
use utf8;
use v5.14;

use FindBin;
use lib "$FindBin::Bin/lib";

use Test::More;

BEGIN {
  foreach my $module (qw (Mojolicious DateTime)) {
    eval "require $module; 1" or plan skip_all => "$module is not installed";
  }
  plan skip_all => "this system's crypt has no yescrypt"
    unless ((crypt ('x', '$y$j9T$' . ('.' x 22)) // '') =~ /\A\$y\$/);
}

use Encode qw (encode);
use File::Temp qw (tempdir);
use JSON::PP;
use Mojo::File qw (path);
use GrowBot::App;
use GrowBot::Model::Users;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

my $dir = tempdir (CLEANUP => 1);
my $files = 0;
my $json = JSON::PP->new->utf8->canonical;

# A new, empty folder.
sub folder {
  $files++;
  return path ($dir, "folder$files")->make_path;
}

# Write a users file as given. It replaces the old one, as an editor may, so
# that a change within the same second is noticed.
sub write_users {
  my ($file, $text) = @_;
  path ("$file.new")->spew ($text);
  rename "$file.new", $file or die "Unable to replace $file: $!";
}

# The users file, as JSON.
sub read_users {
  my ($file) = @_;
  return $json->decode (path ($file)->slurp);
}

# Run code, and return what it returned and the warnings it gave.
sub warnings {
  my ($code) = @_;
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  my @result = $code->();
  return (\@warnings, @result);
}

subtest 'no file' => sub {
  my $file = folder->child ('users.json');
  my $users = GrowBot::Model::Users->new ("$file");
  my ($warnings) = warnings (sub {
    is ($users->role (undef), 'viewer', 'anonymous is a viewer');
    is ($users->role ('anonymous'), 'viewer', 'also by name');
    is ($users->role ('jason'), undef, 'nobody else');
    ok (!$users->checkPassword ('anonymous', ''),
      'nobody logs in as anonymous');
    ok (!$users->checkPassword ('jason', 'a long password'), 'or as anyone');
  });
  is_deeply ($warnings, [], 'no warnings');
  ok (!-e $file, 'no file is written');
};

subtest 'adding a user' => sub {
  my $file = folder->child ('users.json');
  my $users = GrowBot::Model::Users->new ("$file");
  ok ($users->setUser ('jason', 'admin', 'a long password'), 'added');
  is ((stat $file)[2] & 07777, 0600, 'only the owner can read the file');
  ok (!-e "$file.tmp", 'no temporary file is left');
  my $written = read_users ($file);
  is_deeply ([sort keys %{$written}], ['anonymous', 'jason'],
    'anonymous is written with the first user');
  is_deeply ($written->{anonymous}, { Role => 'viewer' }, 'as a viewer');
  is ($written->{jason}{Role}, 'admin', 'the role');
  like ($written->{jason}{Password},
    qr{\A\$y\$j9T\$[./0-9A-Za-z]{22}\$[./0-9A-Za-z]{43}\z},
    'a yescrypt hash, with a salt');
  unlike (path ($file)->slurp, qr/a long password/, 'not the password');
  like (path ($file)->slurp,
    qr/\A\{\n  "anonymous": \{[^\n]*\},\n  "jason": \{[^\n]*\}\n\}\n\z/,
    'one user to a line');
  unlike (path ($file)->slurp, qr{\\/}, 'the slashes are not escaped');
  is ($users->role ('jason'), 'admin', 'the role is read back');
  ok ($users->checkPassword ('jason', 'a long password'), 'the password works');
  ok (!$users->checkPassword ('jason', 'a long passwore'),
    'a wrong one does not');
  ok (!$users->checkPassword ('jason', undef), 'nor no password');
  ok (!$users->checkPassword ('jasn', 'a long password'),
    'nor an unknown user');
  ok (!$users->checkPassword (undef, 'a long password'), 'nor no user');

  $users->setUser ('ana', 'viewer', 'a long password');
  isnt (read_users ($file)->{ana}{Password},
    read_users ($file)->{jason}{Password},
    'the same password gives another hash');

  $users->setUser ('maria', 'operator', 'contraseña larga ñ');
  ok ($users->checkPassword ('maria', 'contraseña larga ñ'),
    'a password that is not ASCII works');
  ok (!$users->checkPassword ('maria', 'contrasena larga n'),
    'and is not ASCII');
};

subtest 'changing a user' => sub {
  my $file = folder->child ('users.json');
  my $users = GrowBot::Model::Users->new ("$file");
  $users->setUser ('jason', 'admin', 'a long password');
  # A setting GrowBot doesn't use, added by hand.
  my $written = read_users ($file);
  $written->{jason}{Email} = 'jason@example.com';
  write_users ($file, $json->encode ($written));
  $users->setUser ('jason', 'operator', 'another long password');
  is ($users->role ('jason'), 'operator', 'the new role');
  ok ($users->checkPassword ('jason', 'another long password'),
    'the new password');
  ok (!$users->checkPassword ('jason', 'a long password'), 'not the old one');
  is (read_users ($file)->{jason}{Email}, 'jason@example.com',
    'other settings are kept');
};

subtest 'refused' => sub {
  my $file = folder->child ('users.json');
  my $users = GrowBot::Model::Users->new ("$file");
  $users->setUser ('jason', 'admin', 'a long password');
  my $before = path ($file)->slurp;
  foreach my $case (
    [ [ 'jason', 'admin', 'short pass' ], qr/at least 12 characters/,
      'a short password' ],
    [ [ 'jason', 'admin', undef ], qr/at least 12 characters/, 'no password' ],
    [ [ 'jason', 'boss', 'a long password' ], qr/viewer, operator, or admin/,
      'an unknown role' ],
    [ [ 'jason', undef, 'a long password' ], qr/viewer, operator, or admin/,
      'no role' ],
    [ [ 'bad name', 'admin', 'a long password' ], qr/1 to 32/,
      'a space in the name' ],
    [ [ 'jäson', 'admin', 'a long password' ], qr/1 to 32/,
      'a name that is not ASCII' ],
    [ [ 'j' x 33, 'admin', 'a long password' ], qr/1 to 32/, 'a long name' ],
    [ [ '', 'admin', 'a long password' ], qr/1 to 32/, 'an empty name' ],
    [ [ 'anonymous', 'operator' ], qr/no more than a viewer/,
      'anonymous as an operator' ],
    [ [ 'anonymous', 'admin' ], qr/no more than a viewer/,
      'anonymous as an admin' ],
    [ [ 'anonymous', 'viewer', 'a long password' ], qr/has no password/,
      'a password for anonymous' ]
  ) {
    my ($args, $error, $name) = @{$case};
    eval { $users->setUser (@{$args}) };
    like ($@, $error, $name);
  }
  is (path ($file)->slurp, $before, 'the file is unchanged');
  ok ($users->checkPassword ('jason', 'a long password'),
    'the password still works');
};

subtest 'locking viewing' => sub {
  my $file = folder->child ('users.json');
  my $users = GrowBot::Model::Users->new ("$file");
  $users->setUser ('jason', 'admin', 'a long password');
  my $written = read_users ($file);
  delete $written->{anonymous};
  write_users ($file, $json->encode ($written));
  is ($users->role (undef), undef, 'without its entry, anonymous has no role');
  is ($users->role ('jason'), 'admin', 'the others keep theirs');
  $users->setUser ('anonymous', 'viewer');
  is ($users->role (undef), 'viewer', 'adding anonymous opens viewing again');
  is_deeply (read_users ($file)->{anonymous}, { Role => 'viewer' },
    'with no password');
};

subtest 'users that cannot be used' => sub {
  my $file = folder->child ('users.json');
  my $users = GrowBot::Model::Users->new ("$file");
  $users->setUser ('jason', 'admin', 'a long password');
  my $written = read_users ($file);
  $written->{anonymous} = { Role => 'admin' };
  my $hash = $written->{jason}{Password};
  $written->{boss} = { Role => 'boss', Password => $hash };
  $written->{des} = {
    Role => 'admin', Password => crypt ('a long password', 'ab')
  };
  $written->{nopass} = { Role => 'admin' };
  $written->{'bad name'} = { Role => 'admin', Password => $hash };
  $written->{list} = [ 'admin' ];
  write_users ($file, $json->encode ($written));
  my ($warnings) = warnings (sub {
    is ($users->role (undef), undef, 'anonymous as an admin gets no role');
    is ($users->role ('boss'), undef, 'nor an unknown role');
    is ($users->role ('nopass'), undef, 'nor a user without a password');
    is ($users->role ('bad name'), undef, 'nor a name that is not allowed');
    is ($users->role ('list'), undef, 'nor a user that is not an object');
    ok (!$users->checkPassword ('des', 'a long password'),
      'a hash that is not yescrypt is not checked');
    is ($users->role ('jason'), 'admin', 'the others can be used');
  });
  is (scalar @{$warnings}, 6, 'one warning for each') or diag explain $warnings;
  my $why = 'anonymous can be no more than a viewer';
  like ($warnings->[0],
    qr/Ignored the user anonymous in .*users\.json: $why/,
    'the warning names the user and the reason');
  like (join ('', @{$warnings}),
    qr/des in .*: The password isn't a yescrypt hash/,
    'a hash that is not yescrypt is named');

  ($warnings) = warnings (sub { $users->role ('jason') });
  is_deeply ($warnings, [],
    'the warnings come once for each version of the file');

  $users->setUser ('ana', 'viewer', 'a long password');
  $written = read_users ($file);
  is_deeply ([sort keys %{$written}],
    ['ana', 'anonymous', 'bad name', 'boss', 'des', 'jason', 'list', 'nopass'],
    'adding a user keeps the ones that cannot be used');
};

subtest 'a file that cannot be read' => sub {
  my $file = folder->child ('users.json');
  my $users = GrowBot::Model::Users->new ("$file");
  $users->setUser ('jason', 'admin', 'a long password');
  foreach my $case (
    [ "{ \"jason\": { \"Role\": \"admin\" } ", 'a JSON error' ],
    [ "[ \"jason\" ]\n", 'a list' ]
  ) {
    my ($text, $name) = @{$case};
    write_users ($file, $text);
    my ($warnings) = warnings (sub {
      is ($users->role (undef), undef, "$name: anonymous has no role");
      is ($users->role ('jason'), undef, "$name: nobody has");
      ok (!$users->checkPassword ('jason', 'a long password'),
        "$name: nobody logs in");
    });
    is (scalar @{$warnings}, 1, "$name: one warning");
    like ($warnings->[0], qr/Unable to read .*users\.json/,
      "$name: the warning");
    eval { $users->setUser ('ana', 'viewer', 'a long password') };
    like ($@, qr/Unable to read/, "$name: adding a user is refused");
    is (path ($file)->slurp, $text, "$name: the file is unchanged");
  }

  SKIP: {
    skip 'root can read any file', 3 if ($> == 0);
    write_users ($file, $json->encode ({ anonymous => { Role => 'viewer' } }));
    chmod 0000, $file;
    my ($warnings) = warnings (sub {
      is ($users->role (undef), undef, 'unreadable: anonymous has no role');
    });
    like ($warnings->[0], qr/Unable to read .*users\.json: Permission denied/,
      'unreadable: the warning');
    eval { $users->setUser ('ana', 'viewer', 'a long password') };
    like ($@, qr/Permission denied/, 'unreadable: adding a user is refused');
    chmod 0600, $file;
  }
};

subtest 'roles that include others' => sub {
  my $file = folder->child ('users.json');
  my $users = GrowBot::Model::Users->new ("$file");
  $users->setUser ('ana', 'viewer', 'a long password');
  $users->setUser ('olu', 'operator', 'a long password');
  $users->setUser ('jason', 'admin', 'a long password');
  my %has = (
    ana => [1, 0, 0], olu => [1, 1, 0], jason => [1, 1, 1], nobody => [0, 0, 0]
  );
  foreach my $name (sort keys %has) {
    is_deeply ([map { $users->hasRole ($name, $_) } qw (viewer operator admin)],
      $has{$name}, "$name has the roles their role includes");
  }
  is_deeply ([map { $users->hasRole (undef, $_) } qw (viewer operator admin)],
    [1, 0, 0], 'anonymous is a viewer');
  ok (!$users->hasRole ('jason', 'boss'), 'nobody has an unknown role');
  ok (!$users->hasRole ('jason', undef), 'or no role');
};

subtest 'fingerprints' => sub {
  my $file = folder->child ('users.json');
  my $users = GrowBot::Model::Users->new ("$file");
  $users->setUser ('jason', 'admin', 'a long password');
  my $hash = read_users ($file)->{jason}{Password};
  my $first = $users->fingerprint ('jason', 'key');
  like ($first, qr/\A[0-9a-f]{16}\z/, 'sixteen hexadecimal digits');
  unlike ($hash, qr/\Q$first\E/, 'not part of the hash');
  is ($users->fingerprint ('jason', 'key'), $first, 'the same each time');
  isnt ($users->fingerprint ('jason', 'other key'), $first,
    'another with another key');
  $users->setUser ('jason', 'admin', 'a long password');
  isnt ($users->fingerprint ('jason', 'key'), $first,
    'another when the password is set again');
  is ($users->fingerprint ('nobody', 'key'), undef, 'none for an unknown user');
  is ($users->fingerprint ('anonymous', 'key'), undef, 'or for anonymous');
  is ($users->fingerprint (undef, 'key'), undef, 'or for no user');
  is ($users->fingerprint ('jason', undef), undef, 'or without a key');
};

subtest 'secrets' => sub {
  my $folder = folder;
  my $file = $folder->child ('secrets');
  my $users = GrowBot::Model::Users->new ("$folder/users.json");
  my @secrets = $users->secrets ("$file");
  is (scalar @secrets, 1, 'one secret is made');
  like ($secrets[0], qr/\A[0-9a-f]{64}\z/, 'of 32 random bytes');
  is ((stat $file)[2] & 07777, 0600, 'only the owner can read the file');
  is ($file->slurp, "$secrets[0]\n", 'one to a line');
  is_deeply ([$users->secrets ("$file")], \@secrets, 'and kept');
  my $other = $folder->child ('other');
  isnt (($users->secrets ("$other"))[0], $secrets[0],
    'another file, another secret');
  $file->spew ("newest\n\n older \n");
  is_deeply ([$users->secrets ("$file")], ['newest', 'older'],
    'several, newest first, without spaces or empty lines');
  $file->spew ("\n");
  eval { $users->secrets ("$file") };
  like ($@, qr/holds no secret/, 'a file without a secret is refused');
  SKIP: {
    skip 'root can read any file', 1 if ($> == 0);
    chmod 0000, $file;
    eval { $users->secrets ("$file") };
    like ($@, qr/Unable to read .*secrets: Permission denied/,
      'a file that cannot be read is refused');
    chmod 0600, $file;
  }
};

subtest 'changes are read without a restart' => sub {
  my $file = folder->child ('users.json');
  my $users = GrowBot::Model::Users->new ("$file");
  is ($users->role ('jason'), undef, 'no user yet');
  # Another GrowBot::Model::Users, as the adduser command would be.
  my $other = GrowBot::Model::Users->new ("$file");
  $other->setUser ('jason', 'admin', 'a long password');
  is ($users->role ('jason'), 'admin', 'an added user is seen');
  unlink $file;
  is ($users->role ('jason'), undef, 'a deleted file is seen');
  is ($users->role (undef), 'viewer', 'and anonymous is a viewer again');
};

# The adduser command, with the given standard input, and its output, or its
# error.
sub adduser {
  my ($home, $input, @args) = @_;
  local $ENV{MOJO_HOME} = "$home";
  my $app = GrowBot::App->new;
  $app->log->level ('fatal');
  open local *STDIN, '<', \$input or die "Unable to read the input: $!";
  open local *STDOUT, '>', \my $output
    or die "Unable to capture the output: $!";
  eval { $app->start ('adduser', @args) };
  return ($output // '', $@);
}

subtest 'the adduser command' => sub {
  plan skip_all => 'the command refuses to run as root' if ($> == 0);
  my $home = folder;
  $home->child ('config.json')->spew ('{}');
  my $file = $home->child ('users.json');

  my $app = do {
    local $ENV{MOJO_HOME} = "$home";
    GrowBot::App->new;
  };
  ok ((grep { $_ eq 'GrowBot::Command' } @{$app->commands->namespaces}),
    'the app finds the command');
  is ($app->users->{file}, "$file", 'the users are beside config.json');

  my ($output, $error) = adduser ($home, "a long password\na long password\n",
    'jason', 'admin');
  is ($error, '', 'no error');
  like ($output, qr/Added jason as admin\.\n\z/, 'it says what it did');
  unlike ($output, qr/a long password/, 'the password is not shown');
  my $users = GrowBot::Model::Users->new ("$file");
  ok ($users->checkPassword ('jason', 'a long password'),
    'the password works');

  ($output, $error) = adduser ($home, "another password\nanother password\n",
    'jason', 'operator');
  like ($output,
    qr/\AThe user jason exists; their password and role will be changed\./,
    'it says when the user exists');
  like ($output, qr/Changed jason to operator\.\n\z/, 'and what it did');
  is (GrowBot::Model::Users->new ("$file")->role ('jason'), 'operator',
    'the role');

  # A password that isn't ASCII, typed as UTF-8.
  my $password = 'grün und süß';
  ($output, $error) = adduser ($home, encode ('UTF-8', "$password\n" x 2),
    'jason', 'operator');
  is ($error, '', 'a password that is not ASCII');
  ok (GrowBot::Model::Users->new ("$file")->checkPassword ('jason', $password),
    'is read as text, as a login gives it');

  my $before = $file->slurp;
  ($output, $error) = adduser ($home, "a long password\na long passwore\n",
    'jason', 'admin');
  like ($error, qr/The passwords don't match; nothing was changed/,
    'passwords that differ are refused');
  ($output, $error) = adduser ($home, "short\nshort\n", 'jason', 'admin');
  like ($error, qr/at least 12 characters/, 'a short password is refused');
  ($output, $error) = adduser ($home, "a long password\n", 'jason', 'admin');
  like ($error, qr/No password given/, 'a missing password is refused');
  ($output, $error) = adduser ($home, "a long passw\xf6rd\n" x 2,
    'jason', 'admin');
  like ($error, qr/The password is not UTF-8; nothing was changed/,
    'a password that is not UTF-8 is refused');
  ($output, $error) = adduser ($home, "a long password\na long password\n",
    'jason', 'boss');
  like ($error, qr/viewer, operator, or admin/, 'an unknown role is refused');
  is ($output, '', 'before it asks for a password');
  ($output, $error) = adduser ($home, '', 'jason');
  like ($error, qr/Usage: growbot adduser NAME ROLE/,
    'the usage without a role');
  is ($file->slurp, $before, 'the file is unchanged');

  my $written = read_users ($file);
  delete $written->{anonymous};
  write_users ($file, $json->encode ($written));
  ($output, $error) = adduser ($home, '', 'anonymous', 'viewer');
  is ($error, '', 'anonymous needs no password');
  like ($output, qr/\AAdded anonymous as viewer\.\n\z/,
    'and none is asked for');
  is (GrowBot::Model::Users->new ("$file")->role (undef), 'viewer',
    'viewing is open again');
};

done_testing;
