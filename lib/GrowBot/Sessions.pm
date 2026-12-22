=encoding utf8

=head1 NAME

GrowBot::Sessions - Session cookies that are secure over HTTPS.

=head1 SYNOPSIS

  use GrowBot::Sessions;

  $app->sessions (GrowBot::Sessions->new);

=head1 DESCRIPTION

GrowBot::Sessions is a L<Mojolicious::Sessions> whose cookie is marked
secure, so that the browser never sends it over plain HTTP, when the request
arrived over HTTPS. Mojolicious marks it secure for every request, or for
none, and GrowBot may be reached both ways.

=head1 DEPENDENCIES

GrowBot::Sessions requires Perl version 5.14 or later, and Mojolicious.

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

package GrowBot::Sessions;

use Mojo::Base 'Mojolicious::Sessions';

## Public methods.

sub store {
  my ($self, $c) = @_;
  # Only for this request: requests over HTTP and HTTPS may be answered in
  # any order.
  local $self->{secure} = $c->req->is_secure;
  return $self->SUPER::store ($c);
}

1;
