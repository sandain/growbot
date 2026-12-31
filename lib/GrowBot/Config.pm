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
writes new devices to config.json, with C<saveDevices>.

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

=item C<section>

Takes a top-level key of config.json, such as C<Devices> or C<Rules>, and
returns its value as given in the file, or undef. The module that uses it
checks it.

=item C<saveDevices>

Takes a new C<Devices> section, and writes it to config.json, keeping the
file's other keys as they are in it now. The file is written whole, then
renamed into place, so it is never half written, and the previous one is
kept as config.json.bak. Then C<section> returns the new devices; the other
settings stay as they were read. It doesn't check the devices: see
L<GrowBot::Model::DeviceManager>. Dies if the file can't be read or written.
The file is written with its keys sorted, and indented by two spaces, so any
other layout it had is lost.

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
use File::Copy qw (copy);
use JSON::PP;
use Storable qw (dclone);

my $default_config = {
  "AppName"    => "GrowBot",
  "TimeZone"   => "UTC",
  "DataFolder" => getcwd . "/data",
  "Listen"     => [ "http://*:8080" ],
  "TrustedProxies" => [ ],
  "RequireHTTPS" => 1,
};

# Private methods. Defined below.
my $_load;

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

sub section {
  my ($self, $key) = @_;
  return $self->{data}{$key};
}

sub saveDevices {
  my $self = shift;
  my ($devices) = @_;
  my $file = $self->{file};
  # Read again, so that changes made by hand since GrowBot started are kept.
  open my $in, '<:raw', $file or die "Unable to read $file: $!\n";
  my $c = decode_json (join "", <$in>);
  $in->close;
  $c->{Devices} = $devices;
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
  $self->{data}{Devices} = dclone ($devices);
}

## Private methods.

$_load = sub {
  my $self = shift;
  # Start from a copy of the defaults, so the values from the file are not
  # written into the defaults themselves.
  my $config = dclone ($default_config);
  # Load the configuration in the provided file. JSON is UTF-8, which
  # decode_json decodes from the bytes, and refuses if it isn't.
  open my $fh, '<:raw', $self->{file} or
    die "Error: Unable to open configuration file: $!";
  my $c = decode_json (join "", <$fh>);
  $fh->close;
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
      warn "AdminEmail is not an email address, ignored\n";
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
      warn "TimeZone is not a known time zone, ignored\n";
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
      warn "Listen is not a URL or a list of URLs, ignored\n";
    }
  }
  # The reverse proxies to believe: one address or network, or a list of
  # them, IPv4 or IPv6, such as 192.168.1.10 or 192.168.1.0/24.
  if (defined $c->{TrustedProxies}) {
    my $proxies = $c->{TrustedProxies};
    my @proxies = ref $proxies eq 'ARRAY' ? @{$proxies} : ($proxies);
    if (!grep { ref $_ || !m{\A(?=[^/]*[.:])[0-9A-Fa-f.:]+(?:/\d{1,3})?\z} } @proxies) {
      $config->{TrustedProxies} = \@proxies;
    }
    else {
      warn "TrustedProxies is not an address or a list of addresses, ignored\n";
    }
  }
  # Whether logging in needs HTTPS: true or false. Anything else leaves it
  # needed.
  if (defined $c->{RequireHTTPS}) {
    if (ref $c->{RequireHTTPS} eq 'JSON::PP::Boolean') {
      $config->{RequireHTTPS} = $c->{RequireHTTPS} ? 1 : 0;
    }
    else {
      warn "RequireHTTPS is not true or false, ignored\n";
    }
  }
  $self->{data} = $c;
  $self->{settings} = $config;
};

1;
