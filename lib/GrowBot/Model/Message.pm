=encoding utf8

=head1 NAME

GrowBot::Model::Message - The messages between GrowBot and its device processes.

=head1 SYNOPSIS

  use GrowBot::Model::Message qw (encodeMessage decodeMessages);

  # Send a message.
  $stream->write (encodeMessage ({
    id => 17, command => 'calibration', args => ['mid', 7]
  }));

  # Receive messages, which may arrive in pieces.
  my $buffer = '';
  $stream->on (read => sub {
    my ($stream, $bytes) = @_;
    $buffer .= $bytes;
    foreach my $message (decodeMessages ($device, \$buffer)) {
      ...
    }
  });

=head1 DESCRIPTION

The main process and each device process talk over a pair of sockets. Each
message is a JSON object on a line of its own, in UTF-8. JSON writes a line
break within a string as C<\n>, so a message never spans lines.

=head2 Messages

=over 12

=item A command, to a device process

  {"id": 17, "command": "Calibrate", "args": ["mid", 7]}

The C<id> is chosen by the sender, and is different for every command. The
C<args> are passed to the command in order.

=item A reply, from a device process

  {"id": 17, "result": [1]}
  {"id": 17, "error": "Invalid calibration point: mdi"}

Each command gets one reply, with the command's C<id>, and either a
C<result> or an C<error>. The C<result> is the list of values the command
returned, which may be empty.

=item An event, from a device process

  {"event": "ready"}
  {"event": "measurement", "type": "temperature",
    "time": "2026-12-15T19:15:53-06:00", "value": 20.1, "unit": "°C"}

Sent without being asked: C<ready> once the driver has initialized, and
C<measurement> after each reading is written. (The second is shown on two
lines here, but is sent on one.)

=back

=head2 Functions

=over 12

=item C<encodeMessage>

Takes a message, as a hash reference, and returns the line to send, as bytes.

=item C<decodeMessages>

Takes the name of the device at the other end or, in a device process, its
own name, and a reference to a buffer of the bytes received. Removes the
complete lines from the buffer, and returns their messages as hash
references, oldest first. The start of an unfinished line stays in the buffer.
A line that isn't a JSON object is ignored, with a warning that names the
device.

=back

=head1 DEPENDENCIES

GrowBot::Model::Message requires Perl version 5.14 or later, and Mojo::JSON.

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

package GrowBot::Model::Message;

use v5.14;
use strict;
use warnings;
use utf8;
use Exporter qw (import);
use Mojo::JSON qw (decode_json encode_json);

our @EXPORT_OK = qw (encodeMessage decodeMessages);

## Public functions.

sub encodeMessage {
  my ($message) = @_;
  return encode_json ($message) . "\n";
}

sub decodeMessages {
  my ($device, $buffer) = @_;
  my @messages;
  while (${$buffer} =~ s/\A([^\n]*)\n//) {
    my $line = $1;
    my $message = eval { decode_json ($line) };
    if (ref $message eq 'HASH') {
      push @messages, $message;
      next;
    }
    # Escape what isn't printable ASCII, since the line may hold anything.
    $line =~ s/([^\x20-\x7e])/sprintf '\\x%02x', ord $1/ge;
    warn "Device $device: ignored a message that isn't a JSON object: $line\n";
  }
  return @messages;
}

1;
