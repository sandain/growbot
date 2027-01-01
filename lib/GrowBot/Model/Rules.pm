=encoding utf8

=head1 NAME

GrowBot::Model::Rules - The responses to readings past their limits.

=head1 SYNOPSIS

  use GrowBot::Model::Rules;

  my $rules = GrowBot::Model::Rules->new ($manager, $config, log => sub {
    my ($line) = @_;
    ...
  });

=head1 DESCRIPTION

GrowBot::Model::Rules acts on the rules in config.json, as the
L<GrowBot::Model::DeviceManager> loaded them. It evaluates each rule on each
measurement event of the measurement the rule watches, after converting the
reading to the measurement's display unit, the unit the rule is written in.

A rule's responses run while a reading is past the rule's limit: below a
minimum, or above a maximum. Each response runs at the first reading past the
limit, then not again until its C<Delay> has passed since it last ran, even if
the reading came back inside the limit meanwhile. With a C<Delay> of 0, it
runs at each reading past the limit. The times are those of the readings. A
skipped reading changes nothing. The limit's value is read each time, so a
rule follows a limit that changes.

C<Dispense> doses from the pump with the device manager's C<command>, so it
is checked against the pump's limits, as a dose from the web is.
C<EmailAdmin> emails C<AdminEmail>, by handing the message to
F</usr/sbin/sendmail>, which a mail transfer agent provides.

A dose that the pump's limits refuse holds the rule, and the administrator is
emailed once. While a rule is held, whenever its responses would run it only
checks the dose again, with the device manager's C<checkDose>, and runs none
of them. Once the dose would fit, the rule is no longer held, and they run.

While C<AutomaticResponses> in config.json is false, the rules are still
evaluated, but none of their responses run. Once it is true again, they run at
the next reading past the limit, if their C<Delay> has passed.

After a reload, a rule that didn't change keeps its state, and one that
changed starts afresh.

Each reading that goes past a rule's limit or comes back inside it, each
response, and each hold is logged: the code given as C<log> is called with a
line of text, such as C<EZO_PH_01 ph below WarningMinimum 5.80: past the limit
at 5.62>. The log has the devices' keys. The states and the emails have their
names.

=head2 Methods

=over 12

=item C<new>

Takes a L<GrowBot::Model::DeviceManager>, the L<GrowBot::Config> it was made
with, and optionally C<log>, code to call with each line to log. Returns a new
GrowBot::Model::Rules, which evaluates the rules on the device manager's
measurement events from then on.

=item C<states>

Returns the rules, in the order of config.json, each a hash reference with:

  rule       the rule in words
  past       1 if the last reading was past the limit, 0 if it was inside it,
             or undef if there was no reading yet
  held       the dose that holds the rule, in words, or undef
  responses  an array reference of its responses, each with response, the
             response in words; delay, in seconds; and ran, the time it last
             ran, in epoch seconds, or undef

=back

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

package GrowBot::Model::Rules;

use strict;
use warnings;
use utf8;
use DateTime::Format::ISO8601;
use Encode qw (encode);
use Mojo::JSON qw (encode_json);
use Scalar::Util qw (blessed looks_like_number);

# Private methods. Defined below.
my $_measurement;
my $_respond;
my $_email;
my $_describe;
my $_describeResponse;
my $_name;
my $_formatValue;
my $_log;

## Public methods.

sub new {
  my $class = shift;
  die "Usage: $class->new (\$manager, \$config, log => sub { ... })" unless (
    @_ >= 2 && blessed $_[0] &&
    $_[0]->isa ('GrowBot::Model::DeviceManager') &&
    blessed $_[1] && $_[1]->isa ('GrowBot::Config')
  );
  my ($manager, $settings, %options) = @_;
  my $self = bless {
    manager  => $manager,
    settings => $settings,
    # The program that sends the emails.
    sendmail => '/usr/sbin/sendmail',
    log      => $options{log} // sub { },
    # The state of each rule, by the rule in JSON, so that a reload keeps the
    # state of the rules it didn't change: whether the last reading was past
    # its limit, the time each of its responses last ran, by its place in the
    # rule, and the dose that holds it, if any.
    state    => {}
  }, $class;
  $manager->on (measurement => sub {
    my (undef, $device, $reading) = @_;
    $self->$_measurement ($device, $reading);
  });
  return $self;
}

sub states {
  my $self = shift;
  return map {
    my $rule = $_;
    my $state = $self->{state}{encode_json ($rule)} // {};
    my $responses = $rule->{Responses};
    {
      rule      => $self->$_describe ($rule),
      past      => $state->{past},
      held      => $state->{held} &&
        $self->$_describeResponse ($state->{held}),
      responses => [map { {
        response => $self->$_describeResponse ($responses->[$_]),
        delay    => $responses->[$_]{Delay},
        ran      => $state->{ran}{$_}
      } } 0 .. $#{$responses}]
    }
  } $self->{manager}->rules;
}

## Private methods.

# Evaluate the rules that watch a measurement, with a reading of it, as the
# measurement event gives it.
$_measurement = sub {
  my $self = shift;
  my ($device, $reading) = @_;
  my $manager = $self->{manager};
  my $type = $reading->{type};
  my @rules = grep {
    $_->{Device} eq $device && $_->{Measurement} eq $type
  } $manager->rules;
  return unless (@rules);
  my $value = $reading->{value};
  return unless (defined $value && length $value);
  $value = $manager->displayValue ($device, $type, $value, $reading->{unit});
  die "Reading of $device $type is not a number: $value\n"
    unless (looks_like_number ($value));
  my $time = DateTime::Format::ISO8601->parse_datetime ($reading->{time})
    ->epoch;
  my $settings = $manager->measurementSettings ($device, $type);
  my $automatic = $self->{settings}->automaticResponses;
  foreach my $rule (@rules) {
    my $key = encode_json ($rule);
    my $state = $self->{state}{$key} //= { past => 0, ran => {} };
    my $limit = $settings->{$rule->{Limit}};
    my $past = $rule->{Limit} =~ /Minimum\z/
      ? $value < $limit : $value > $limit;
    unless ($past) {
      $self->$_log ($rule,
        'back inside the limit at ' . $self->$_formatValue ($rule, $value)
      ) if ($state->{past});
      $state->{past} = 0;
      next;
    }
    $self->$_log ($rule,
      'past the limit at ' . $self->$_formatValue ($rule, $value) .
      ($automatic ? '' : '; automatic responses are off')
    ) unless ($state->{past});
    $state->{past} = 1;
    next unless ($automatic);
    # The responses whose Delay has passed since they last ran.
    my $responses = $rule->{Responses};
    my @due = grep {
      my $ran = $state->{ran}{$_};
      !defined $ran || $time - $ran >= $responses->[$_]{Delay};
    } 0 .. $#{$responses};
    next unless (@due);
    $state->{ran}{$_} = $time foreach (@due);
    # A held rule only checks the dose that was refused, until it would fit.
    if (my $held = $state->{held}) {
      unless (eval {
        $manager->checkDose ($held->{Device}, 'Dispense', $held->{Value});
        1;
      }) {
        $self->$_log ($rule, sprintf 'still held at %s: %s',
          $self->$_formatValue ($rule, $value), $@ =~ s/\s+\z//r);
        next;
      }
      delete $state->{held};
      $self->$_log ($rule, 'no longer held');
    }
    $self->$_respond ($key, $rule, $responses->[$_], $value, $reading->{time})
      foreach (@due);
  }
};

# Run a response of a rule, for the given reading, and log what came of it. A
# dose that the pump's limits refuse holds the rule.
$_respond = sub {
  my $self = shift;
  my ($key, $rule, $response, $value, $time) = @_;
  my $what = $self->$_describeResponse ($response, $response->{Device});
  if ($response->{Action} eq 'Dispense') {
    my $dose = $self->$_describeResponse ($response);
    $self->{manager}->command (
      $response->{Device}, 'Dispense', $response->{Value}
    )->then (sub {
      $self->$_log ($rule, "$what: dispensing");
    })->catch (sub {
      my ($error, $refused) = @_;
      $error =~ s/\s+\z//;
      my $state = $self->{state}{$key};
      # A rule held already, by another of its doses, isn't held again.
      unless (
        defined $refused && $refused eq 'refused' && $state && !$state->{held}
      ) {
        $self->$_log ($rule, "$what: $error");
        return;
      }
      $state->{held} = $response;
      $self->$_log ($rule, "$what: $error; the rule is held");
      my $description = $self->$_describe ($rule);
      my $sent = eval {
        $self->$_email ("$description: held", "$description: $dose was " .
          "refused: $error.\nThe rule is held: it neither doses nor emails " .
          "until the dose is within the pump's limits.\n");
        1;
      };
      $self->$_log ($rule, 'email to the admin about the hold: ' .
        ($sent ? 'sent' : $@ =~ s/\s+\z//r));
    });
  }
  elsif ($response->{Action} eq 'EmailAdmin') {
    my $description = $self->$_describe ($rule);
    my $sent = eval {
      $self->$_email ($description, sprintf "%s: read %s at %s.\n",
        $description, $self->$_formatValue ($rule, $value), $time);
      1;
    };
    $self->$_log ($rule, "$what: " . ($sent ? 'sent' : $@ =~ s/\s+\z//r));
  }
};

# Email the administrator, with the given subject, after the name of this
# GrowBot, and text. Dies if the email can't be handed to sendmail.
$_email = sub {
  my $self = shift;
  my ($subject, $text) = @_;
  my $settings = $self->{settings};
  my $to = $settings->adminEmail;
  die "There is no AdminEmail to send it to\n" unless (defined $to);
  my $sendmail = $self->{sendmail};
  # A long subject is folded onto more lines, with CRLF; sendmail takes the
  # message with LF, as written here.
  my $message = join "\n",
    "To: $to",
    'Subject: ' . (encode ('MIME-Header', $settings->name . ": $subject")
      =~ s/\r\n/\n/gr),
    'MIME-Version: 1.0',
    'Content-Type: text/plain; charset=UTF-8',
    'Content-Transfer-Encoding: 8bit',
    '',
    encode ('UTF-8', $text);
  # A sendmail that stops early would otherwise end GrowBot with SIGPIPE.
  local $SIG{PIPE} = 'IGNORE';
  # -t takes the address from the header, and -oi keeps a line with only a
  # dot from ending the message.
  open my $mail, '|-', $sendmail, '-t', '-oi'
    or die "Unable to run $sendmail: $!\n";
  binmode $mail;
  print $mail $message;
  return if (close $mail);
  # If the event loop is EV, it may reap sendmail first, and its status is
  # lost.
  return if ($!{ECHILD});
  die "Unable to run $sendmail: $!\n" if ($!);
  die sprintf "%s failed, with status %d\n", $sendmail, $? >> 8;
};

# A rule in words, such as "Reservoir pH ph below WarningMinimum 5.80". The
# device is called by its name, unless something else to call it is given.
$_describe = sub {
  my $self = shift;
  my ($rule, $called) = @_;
  $called //= $self->$_name ($rule->{Device});
  my $settings = $self->{manager}->measurementSettings (
    $rule->{Device}, $rule->{Measurement}
  );
  return sprintf '%s %s %s %s %s', $called, $rule->{Measurement},
    $rule->{Limit} =~ /Minimum\z/ ? 'below' : 'above', $rule->{Limit},
    $self->$_formatValue ($rule, $settings->{$rule->{Limit}});
};

# A response in words, such as "Dispense 10 mL from pH Down Pump". The pump is
# called by its name, unless something else to call it is given.
$_describeResponse = sub {
  my $self = shift;
  my ($response, $called) = @_;
  return 'email to the admin' unless ($response->{Action} eq 'Dispense');
  $called //= $self->$_name ($response->{Device});
  return "Dispense $response->{Value} mL from $called";
};

# The name of a device.
$_name = sub {
  my $self = shift;
  my ($device) = @_;
  return $self->{manager}{config}{Devices}{$device}{Name};
};

# A value of the measurement a rule watches, in its format and display unit.
$_formatValue = sub {
  my $self = shift;
  my ($rule, $value) = @_;
  my $settings = $self->{manager}->measurementSettings (
    $rule->{Device}, $rule->{Measurement}
  );
  $value = sprintf $settings->{Format}, $value if (defined $settings->{Format});
  my $unit = $settings->{Unit} // '';
  return length $unit ? "$value $unit" : $value;
};

# Log a line about a rule, with the key of its device.
$_log = sub {
  my $self = shift;
  my ($rule, $text) = @_;
  $self->{log}->($self->$_describe ($rule, $rule->{Device}) . ": $text");
};

1;
