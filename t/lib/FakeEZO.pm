package FakeEZO;

# A fake Atlas Scientific EZO device, for use with the stand-in Device::I2C.
# It answers the information command with its model and firmware, and other
# commands from a table of replies, ignoring case as the devices do.  A
# command missing from the table succeeds with no data.

use strict;
use warnings;

use constant {
  SUCCESS => 0x01,
  ERROR   => 0x02,
  BUSY    => 0xfe,
  NO_DATA => 0xff
};

# Options: model, firmware, and replies, a hash of command => reply.  A
# reply is a string; [code, string]; a list of those, read one after another
# (for example [[BUSY, ''], [SUCCESS, '7.00']]); or a code reference called
# with the command that returns any of them.
sub new {
  my ($class, %options) = @_;
  my $self = bless {
    model    => $options{model},
    firmware => $options{firmware} // '2.16',
    replies  => {},
    commands => [],
    pending  => [[SUCCESS, '']]
  }, $class;
  $self->reply ($_ => $options{replies}{$_})
    foreach (keys %{$options{replies} // {}});
  return $self;
}

# Set the reply to a command.
sub reply {
  my ($self, $command, $reply) = @_;
  $self->{replies}{lc $command} = $reply;
}

# The commands sent since the device was created or last cleared.
sub commands {
  my ($self) = @_;
  return @{$self->{commands}};
}

sub clear_commands {
  my ($self) = @_;
  $self->{commands} = [];
}

sub write {
  my ($self, $command) = @_;
  push @{$self->{commands}}, $command;
  my $reply = $self->{replies}{lc $command} // '';
  $reply = "?I,$self->{model},$self->{firmware}" if (lc $command eq 'i');
  $reply = $reply->($command) if (ref $reply eq 'CODE');
  $reply = [SUCCESS, $reply] unless (ref $reply);
  $reply = [$reply] unless (ref $reply->[0]);
  $self->{pending} = [@$reply];
}

# Each read gives the next reply in the list, and the last one again after
# that.
sub read {
  my ($self, $length) = @_;
  my $pending = $self->{pending};
  my ($code, $data) = @{@$pending > 1 ? shift @$pending : $pending->[0]};
  return substr pack ('C', $code) . $data . "\0", 0, $length;
}

1;
