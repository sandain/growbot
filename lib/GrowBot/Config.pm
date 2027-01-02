=encoding utf8

=head1 NAME

GrowBot::Config - The settings in GrowBot's config.json.

=head1 SYNOPSIS

  use GrowBot::Config;

  my $config = GrowBot::Config->new ('config.json');
  my $zone = $config->timeZone;
  my $devices = $config->section ('Devices');

=head1 DESCRIPTION

GrowBot::Config reads config.json, and holds the settings that aren't about
the devices, such as the name, the time zone, the data folder, and where the
web server listens. A setting that can't be used is left at its default, with a
warning. The devices and rules are checked by
L<GrowBot::Model::DeviceManager>, which takes them from C<section>. It also
writes changed settings and devices to config.json, with C<save>.

=head2 Methods

=over 12

=item C<new>

Takes the path of config.json, and returns a new GrowBot::Config with its
settings. Dies if the file can't be read, or isn't JSON in UTF-8.

=item C<name>

Returns the name of this GrowBot, from C<AppName>. GrowBot by default.

=item C<adminEmail>

Returns the email address of the administrator, from C<AdminEmail>, which the
rules email. None by default.

=item C<timeZone>

Returns the time zone of the readings and logs, from C<TimeZone>: a name
L<DateTime::TimeZone> knows, such as America/Denver. UTC by default.

=item C<dataFolder>

Returns the folder of the data files, from C<DataFolder>. The folder C<data>
in the working directory by default.

=item C<listen>

Returns the URLs the web server listens on, from C<Listen>. http://*:8080 by
default.

=item C<trustedProxies>

Returns the addresses of the reverse proxies whose forwarded headers are
believed, from C<TrustedProxies>: addresses, or networks such as
192.168.1.0/24. None by default.

=item C<requireHTTPS>

Returns 1 if logging in needs HTTPS, from C<RequireHTTPS>, or 0 if it
doesn't. 1 by default.

=item C<automaticResponses>

Returns 1 if the rules may run their responses, from C<AutomaticResponses>, or
0 if they may not. 1 by default.

=item C<defaults>

Returns the default of each setting that has one, as a hash of setting and
value: what the setting is when config.json doesn't give it, or gives one
that can't be used.

=item C<section>

Takes a top-level key of config.json, such as C<Devices> or C<Rules>, and
returns its value as given in the file, or undef. The module that uses it
checks it.

=item C<checkSettings>

Takes a hash of settings that aren't about the devices, such as
C<< { AppName => 'Greenhouse', TimeZone => 'America/Denver' } >>, and checks
them as if they were read from config.json, without saving them. Returns
{ warnings, logged }: the warnings as the configuration page shows them, and as
the log has them. Both are empty if each setting can be used. In the page's
warnings, the name of a setting is in braces, such as {Listen}, for the page to
show the name of its field.

=item C<save>

Takes a hash of top-level keys of config.json, such as
C<< { Devices => { ... }, AppName => 'Greenhouse' } >>, and writes them to
config.json in one go, keeping the file's other keys as they are in it now. A
key given as undef is taken out of the file, so that its setting goes back to
its default. The file is written whole, then renamed into place, so it is
never half written, and the previous one is kept as config.json.bak. Then
C<section>, and the methods of the settings given, return what was saved; a
setting that can't be used is left at its default, with a warning, as when
config.json is read. The keys not given stay as they were read. It doesn't
check what it saves: see C<checkSettings>, and for the devices and rules
L<GrowBot::Model::DeviceManager>. Dies if the file can't be read or written.
The file is written with its keys sorted, and indented by two spaces, so any
other layout it had is lost.

=item C<checkMove>

Takes the data folder and a new one, and returns why C<moveData> would refuse
to move the data there, or undef if it wouldn't: the new one isn't a folder's
name, isn't a folder, has files in it, is inside the data folder, or can't be
read.

=item C<moveData>

Takes the data folder and a new one, and moves everything in the data folder
to the new one, which is made if needed. Nothing may be writing to the data
folder, so the devices must be stopped. Two names of the same folder move
nothing. To another file system, the files are copied, then deleted once they
are all there. Doesn't change C<DataFolder>: see C<save>. Dies if
C<checkMove> gives a reason, or the data can't be moved, which leaves it where
it was.

=back

=head1 FEEDBACK

=head2 Reporting Bugs

Report bugs to the GitHub issue tracker at:

L<https://github.com/sandain/growbot/issues>

=head1 AUTHOR

Jason M. Wood L<sandain@hotmail.com|mailto:sandain@hotmail.com>

=head1 COPYRIGHT AND LICENSE

  Copyright (c) 2022-2026 Jason M. Wood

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

package GrowBot::Config;

use strict;
use warnings;
use utf8;
use Mojo::JSON qw (decode_json);
use Cwd;
use DateTime::TimeZone;
use File::Basename qw (dirname);
use File::Copy qw (copy);
use File::Path qw (make_path remove_tree);
use File::Spec;
use JSON::PP;
use Storable qw (dclone);

my $default_config = {
  "AppName"    => "GrowBot",
  "TimeZone"   => "UTC",
  "DataFolder" => getcwd . "/data",
  "Listen"     => [ "http://*:8080" ],
  "TrustedProxies" => [ ],
  "RequireHTTPS" => 1,
  "AutomaticResponses" => 1,
};

# Private methods. Defined below.
my $_load;
my $_settings;
my $_sameFolder;

## Public methods.

sub new {
  my $class = shift;
  die "Usage: $class->new ('config.json')" unless (@_ == 1);
  my ($file) = @_;
  my $self = bless {
    file     => $file,
    # config.json as read, and the settings from it.
    data     => undef,
    settings => undef
  }, $class;
  $self->$_load ();
  return $self;
}

sub name {
  my $self = shift;
  return $self->{settings}{AppName};
}

sub adminEmail {
  my $self = shift;
  return $self->{settings}{AdminEmail};
}

sub timeZone {
  my $self = shift;
  return $self->{settings}{TimeZone};
}

sub dataFolder {
  my $self = shift;
  return $self->{settings}{DataFolder};
}

sub listen {
  my $self = shift;
  return @{$self->{settings}{Listen}};
}

sub trustedProxies {
  my $self = shift;
  return @{$self->{settings}{TrustedProxies}};
}

sub requireHTTPS {
  my $self = shift;
  return $self->{settings}{RequireHTTPS};
}

sub automaticResponses {
  my $self = shift;
  return $self->{settings}{AutomaticResponses};
}

sub section {
  my ($self, $key) = @_;
  return $self->{data}{$key};
}

sub defaults {
  my $self = shift;
  return %{dclone ($default_config)};
}

sub checkSettings {
  my $self = shift;
  my ($given) = @_;
  my (undef, $warnings) = $self->$_settings ($given, 1);
  my (undef, $logged) = $self->$_settings ($given);
  # Each warning starts with the setting's name.
  return {
    warnings => [map { s/\A(\w+)/{$1}/r } @{$warnings}], logged => $logged
  };
}

sub save {
  my $self = shift;
  my ($given) = @_;
  # A copy, so that changes the caller makes after saving aren't kept.
  my $keys = dclone ($given);
  my $file = $self->{file};
  # Read again, so that changes made by hand since GrowBot started are kept.
  open my $in, '<:raw', $file or die "Unable to read $file: $!\n";
  my $c = decode_json (join "", <$in>);
  $in->close;
  foreach my $key (keys %{$keys}) {
    if (defined $keys->{$key}) {
      $c->{$key} = $keys->{$key};
    }
    else {
      delete $c->{$key};
    }
  }
  # Mojo::JSON can't indent.
  my $json = JSON::PP->new->utf8->canonical->indent->indent_length (2)
    ->space_after;
  # Written beside the file, so that the rename can't cross file systems, and
  # with the file's permissions.
  my $mode = (stat $file)[2] & 07777;
  open my $out, '>:raw', "$file.tmp" or die "Unable to write $file.tmp: $!\n";
  print $out $json->encode ($c);
  $out->close or die "Unable to write $file.tmp: $!\n";
  chmod $mode, "$file.tmp" or die "Unable to write $file.tmp: $!\n";
  copy ($file, "$file.bak") or die "Unable to write $file.bak: $!\n";
  rename "$file.tmp", $file or die "Unable to write $file: $!\n";
  foreach my $key (keys %{$keys}) {
    if (defined $keys->{$key}) {
      $self->{data}{$key} = $keys->{$key};
    }
    else {
      delete $self->{data}{$key};
    }
  }
  # Only the settings given are read again; the others keep what they were
  # read as, and don't warn again.
  my ($settings, $warnings) = $self->$_settings ($keys);
  warn "$_\n" foreach (@{$warnings});
  foreach my $key (keys %{$keys}) {
    if (exists $settings->{$key}) {
      $self->{settings}{$key} = $settings->{$key};
    }
    else {
      delete $self->{settings}{$key};
    }
  }
}

sub checkMove {
  my $self = shift;
  my ($from, $to) = @_;
  return "DataFolder is not a folder's name"
    unless (defined $to && !ref $to && length $to);
  return if ($self->$_sameFolder ($from, $to));
  if (-e $to) {
    return "DataFolder $to is not a folder" unless (-d $to);
    opendir my $dh, $to or return "Unable to read DataFolder $to: $!";
    my @files = grep { !/\A\.\.?\z/ } readdir $dh;
    closedir $dh;
    return "DataFolder $to has files in it" if (@files);
  }
  # A folder can't be moved into itself.
  my $folder = File::Spec->rel2abs ($to);
  while ($folder ne dirname ($folder)) {
    $folder = dirname ($folder);
    return "DataFolder $to is inside the data folder $from"
      if ($self->$_sameFolder ($from, $folder));
  }
  return;
}

sub moveData {
  my $self = shift;
  my ($from, $to) = @_;
  my $refused = $self->checkMove ($from, $to);
  die "$refused\n" if (defined $refused);
  # There is no data folder until something is written to it.
  return if (!-e $from || $self->$_sameFolder ($from, $to));
  make_path ($to, { error => \my $errors });
  die "Unable to make the folder $to: " . join ('; ', map { values %{$_} }
    @{$errors}) . "\n" if (@{$errors});
  # The folders themselves, not links to them, as a link would be moved or
  # deleted in place of the files.
  ($from, $to) = map { Cwd::abs_path ($_) } ($from, $to);
  # At once, in place of the empty folder, if it is on the same file system.
  return if (rename $from, $to);
  # cp keeps the files' times and permissions. It writes its own errors to
  # the log.
  unless (system ('cp', '-a', '--', "$from/.", $to) == 0) {
    remove_tree ($to, { keep_root => 1, error => \$errors });
    die "Unable to copy the data from $from to $to\n";
  }
  remove_tree ($from, { keep_root => 1, error => \$errors });
  warn "Unable to delete all of $from, which was copied to $to\n"
    if (@{$errors});
  # Left empty if it can't be deleted, such as where a drive is mounted.
  rmdir $from;
}

## Private methods.

$_load = sub {
  my $self = shift;
  # Load the configuration in the provided file. JSON is UTF-8, which
  # decode_json decodes from the bytes, and refuses if it isn't.
  open my $fh, '<:raw', $self->{file} or
    die "Error: Unable to open configuration file: $!";
  my $c = decode_json (join "", <$fh>);
  $fh->close;
  my ($config, $warnings) = $self->$_settings ($c);
  warn "$_\n" foreach (@{$warnings});
  $self->{data} = $c;
  $self->{settings} = $config;
};

# Check the settings given as config.json has them, and return the settings,
# each at its default if it isn't given or can't be used, and the warnings
# about those that can't, without line ends, for the configuration page or else
# for the log. Other keys, such as Devices, are left out.
$_settings = sub {
  my $self = shift;
  my ($c, $forPage) = @_;
  # Start from a copy of the defaults, so the values from the file are not
  # written into the defaults themselves.
  my $config = dclone ($default_config);
  my @warnings;
  # Copy values from the provided configuration.
  $config->{AppName} = $c->{AppName} if (defined $c->{AppName});
  # The address goes in an email's header, where a line break would start
  # another header.
  if (defined $c->{AdminEmail}) {
    my $address = qr/[^\s\@\x00-\x1f\x7f]+/;
    if (!ref $c->{AdminEmail} && $c->{AdminEmail} =~ /\A$address\@$address\z/) {
      $config->{AdminEmail} = $c->{AdminEmail};
    }
    else {
      push @warnings, 'AdminEmail is not an email address, ignored';
    }
  }
  # DateTime dies on a zone it doesn't know, and the readings, the logs, and
  # the pages are all timed in this one.
  if (defined $c->{TimeZone}) {
    if (!ref $c->{TimeZone} &&
        DateTime::TimeZone->is_valid_name ($c->{TimeZone})) {
      $config->{TimeZone} = $c->{TimeZone};
    }
    else {
      push @warnings, 'TimeZone is not a known time zone, ignored';
    }
  }
  $config->{DataFolder} = $c->{DataFolder} if (defined $c->{DataFolder});
  # Where the web server listens: one URL, or a list of them.
  if (defined $c->{Listen}) {
    my @listen = ref $c->{Listen} eq 'ARRAY' ? @{$c->{Listen}} : ($c->{Listen});
    if (@listen && !grep { ref $_ || !m{\Ahttps?://} } @listen) {
      $config->{Listen} = \@listen;
    }
    else {
      my $warning = 'Listen is not a URL or a list of URLs, ignored';
      $warning = 'Listen: enter one or more URLs, separated by commas'
        if ($forPage);
      push @warnings, $warning;
    }
  }
  # The reverse proxies to believe: one address or network, or a list of
  # them, IPv4 or IPv6, such as 192.168.1.10 or 192.168.1.0/24.
  if (defined $c->{TrustedProxies}) {
    my $proxies = $c->{TrustedProxies};
    my @proxies = ref $proxies eq 'ARRAY' ? @{$proxies} : ($proxies);
    my $address = qr{\A(?=[^/]*[.:])[0-9A-Fa-f.:]+(?:/\d{1,3})?\z};
    if (!grep { ref $_ || $_ !~ $address } @proxies) {
      $config->{TrustedProxies} = \@proxies;
    }
    else {
      my $warning =
        'TrustedProxies is not an address or a list of addresses, ignored';
      $warning =
        'TrustedProxies: enter one or more addresses, separated by commas'
        if ($forPage);
      push @warnings, $warning;
    }
  }
  # Whether logging in needs HTTPS: true or false. Anything else leaves it
  # needed.
  if (defined $c->{RequireHTTPS}) {
    if (ref $c->{RequireHTTPS} eq 'JSON::PP::Boolean') {
      $config->{RequireHTTPS} = $c->{RequireHTTPS} ? 1 : 0;
    }
    else {
      push @warnings, 'RequireHTTPS is not true or false, ignored';
    }
  }
  # Whether the rules may dose and email: true or false.
  if (defined $c->{AutomaticResponses}) {
    if (ref $c->{AutomaticResponses} eq 'JSON::PP::Boolean') {
      $config->{AutomaticResponses} = $c->{AutomaticResponses} ? 1 : 0;
    }
    else {
      push @warnings, 'AutomaticResponses is not true or false, ignored';
    }
  }
  return ($config, \@warnings);
};

# Whether two names are of the same folder, such as a relative and an
# absolute one: no if either doesn't exist.
$_sameFolder = sub {
  my $self = shift;
  my ($first, $second) = map { join ':', (stat $_)[0, 1] } @_;
  return length $first && $first eq $second;
};

1;
