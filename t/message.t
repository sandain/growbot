use strict;
use warnings;
use utf8;
use v5.14;

use Test::More;

BEGIN {
  eval { require Mojo::JSON; 1 }
    or plan skip_all => 'Mojo::JSON is not installed';
}

use GrowBot::Model::Message qw (encodeMessage decodeMessages);

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

# The messages in a buffer, what is left in it, and the warnings.
sub decode {
  my ($buffer) = @_;
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  my @messages = decodeMessages ('Tank', \$buffer);
  return (\@messages, $buffer, \@warnings);
}

my $command = { id => 17, command => 'Calibrate', args => ['mid', 7] };
my $reply = { id => 17, error => "Two\nlines" };
my $event = {
  event => 'measurement', type => 'temperature',
  time => '2026-12-15T19:15:53-06:00', value => 20.1, unit => '°C'
};

subtest 'encode' => sub {
  foreach my $message ($command, $reply, $event) {
    my $line = encodeMessage ($message);
    like ($line, qr/\A[^\n]+\n\z/, 'one line');
    unlike ($line, qr/[^\x00-\xff]/, 'of bytes');
    my ($messages, $rest, $warnings) = decode ($line);
    is_deeply ($messages, [$message], 'decoded as it was');
    is ($rest, '', 'nothing left');
    is_deeply ($warnings, [], 'no warnings');
  }
  like (encodeMessage ($event), qr/"value":20\.1\b/, 'a number stays a number');
};

subtest 'messages in pieces' => sub {
  my $bytes = join '', map { encodeMessage ($_) } ($command, $reply, $event);
  my ($messages) = decode ($bytes);
  is_deeply ($messages, [$command, $reply, $event],
    'several at once, in order');
  # One byte at a time, which also splits the degree sign.
  my $buffer = '';
  my @received;
  foreach my $byte (split //, $bytes) {
    $buffer .= $byte;
    push @received, decodeMessages ('Tank', \$buffer);
  }
  is_deeply (\@received, [$command, $reply, $event], 'one byte at a time');
  my $line = encodeMessage ($command);
  my $start = substr $line, 0, 10;
  ($messages, my $rest) = decode ($line . $start);
  is_deeply ($messages, [$command], 'a message and the start of another');
  is ($rest, $start, 'the start is kept');
};

subtest 'lines that are not messages' => sub {
  my $line = encodeMessage ($command);
  foreach my $case (
    ['not JSON', 'calibrate', 'calibrate'],
    ['not an object', '[17]', '[17]'],
    ['null', 'null', 'null'],
    ['an empty line', '', ''],
    ['unprintable bytes', "\x00\xb0C", '\x00\xb0C']
  ) {
    my ($name, $bad, $shown) = @{$case};
    my ($messages, $rest, $warnings) = decode ("$bad\n$line");
    is_deeply ($messages, [$command], "$name: the next message is read");
    is ($rest, '', "$name: nothing left");
    is_deeply ($warnings, [
      "Device Tank: ignored a message that isn't a JSON object: $shown\n"
    ], "$name: a warning");
  }
};

done_testing;
