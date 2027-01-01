use strict;
use warnings;
use utf8;
use v5.14;

use FindBin;
use lib "$FindBin::Bin/lib";

use Test::More;

BEGIN {
  foreach my $module (qw (Test::Mojo DateTime DateTime::Format::ISO8601)) {
    eval "require $module; 1" or plan skip_all => "$module is not installed";
  }
  plan skip_all => "this system's crypt has no yescrypt"
    unless ((crypt ('x', '$y$j9T$' . ('.' x 22)) // '') =~ /\A\$y\$/);
}

use File::Temp qw (tempdir);
use JSON::PP ();
use Mojo::File qw (path);
use Mojo::JSON qw (encode_json);
use Test::Mojo;
use GrowBot::Model::Users;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

my $repo = path ($FindBin::Bin)->dirname;
my $data = path (tempdir (CLEANUP => 1));
$data->child ('Tank')->make_path->child ('temperature.txt')
  ->spew ("2026-12-11T12:00:00Z\t21.5\t°C\n", 'UTF-8');
my $password = 'a long password';

# A test client, with the given users, as [name, role, password], and its
# users. Without users, there is no users.json. When locked, anonymous is
# removed, so viewing needs a login. The given config is added to
# config.json.
# Logging in doesn't need HTTPS, unless the config says so: the test server
# is reached over plain HTTP.
sub client {
  my (%options) = @_;
  my $home = path (tempdir (CLEANUP => 1));
  $home->child ('config.json')->spew (encode_json ({
    AppName => 'Test GrowBot',
    TimeZone => 'UTC',
    DataFolder => "$data",
    Devices => { Tank => { Type => 'EZO_RTD', Name => 'Reservoir' } },
    RequireHTTPS => Mojo::JSON::false,
    %{$options{config} // {}}
  }));
  my $file = $home->child ('users.json');
  my $users = GrowBot::Model::Users->new ("$file");
  $users->setUser (@{$_}) foreach (@{$options{users} // []});
  remove_user ($file, 'anonymous') if ($options{locked});
  local $ENV{MOJO_HOME} = "$home";
  my $t = Test::Mojo->new ('GrowBot::App');
  $t->app->renderer->paths (["$repo/templates"]);
  $t->app->static->paths (["$repo/public"]);
  $t->app->log->level ('fatal');
  # The daemon would read the secret from the secrets file.
  $t->app->secrets (['test secret']);
  return ($t, $users, $file);
}

# Remove a user from a users file, as an admin would by hand.
sub remove_user {
  my ($file, $name) = @_;
  my $json = JSON::PP->new->utf8->canonical;
  my $users = $json->decode ($file->slurp);
  delete $users->{$name};
  $file->spew ($json->encode ($users));
}

# The form token on the page last fetched.
sub token {
  my ($t) = @_;
  my $input = $t->tx->res->dom->at ('input[name="csrf_token"]');
  return defined $input ? $input->val : undef;
}

# Log in with the login page's form.
sub login {
  my ($t, $name, $password, %fields) = @_;
  $t->get_ok ('/login')->status_is (200);
  return $t->post_ok ('/login' => form => {
    csrf_token => token ($t), name => $name, password => $password, %fields
  });
}

# Who the menu bar says is logged in, or undef.
sub logged_in {
  my ($t) = @_;
  $t->get_ok ('/login');
  my $user = $t->tx->res->dom->at ('#current-user');
  return defined $user ? $user->text : undef;
}

subtest 'viewing without a users file' => sub {
  my ($t) = client ();
  $t->get_ok ('/')->status_is (200)
    ->element_exists ('a.dropdown-item[href="/device/Tank"]')
    ->element_exists ('a.nav-link[href="/login"]', 'a link to log in')
    ->element_exists_not ('#current-user');
  $t->get_ok ('/device/Tank.json')->status_is (200);
  $t->get_ok ('/device/Tank/current/temperature.txt')->status_is (200);
  $t->get_ok ('/login')->status_is (200)
    ->text_is (h1 => 'Log in')
    ->element_exists ('form[method="post"][action="/login"] ' .
      'input[name="csrf_token"]')
    ->element_exists ('input[name="name"][autocomplete="username"]')
    ->element_exists ('input[name="password"][type="password"]');
  $t->get_ok ('/login.json')->status_is (404, 'the login page is only HTML');
};

subtest 'logging in and out' => sub {
  my ($t) = client (users => [
    ['jason', 'admin', $password], ['ana', 'viewer', $password]
  ]);
  login ($t, 'jason', 'a wrong password')->status_is (401)
    ->text_is ('#login-error' => 'Wrong name or password.')
    ->element_exists ('input[name="name"][value="jason"]', 'the name is kept');
  is (logged_in ($t), undef, 'a wrong password does not log in');
  login ($t, 'nobody', $password)->status_is (401)
    ->text_is ('#login-error' => 'Wrong name or password.',
      'an unknown name gets the same answer');
  login ($t, 'anonymous', '')->status_is (401, 'nobody logs in as anonymous');

  login ($t, 'jason', $password)->status_is (302)
    ->header_is (Location => '/', 'to the dashboard');
  my $cookie = $t->tx->res->headers->set_cookie // '';
  like ($cookie, qr/\Agrowbot=/, 'the session cookie is named growbot');
  like ($cookie, qr/HttpOnly/i, 'scripts cannot read it');
  like ($cookie, qr/SameSite=Lax/i, 'other sites cannot send it with a form');
  is (logged_in ($t), 'jason (admin)', 'the menu bar says who is logged in');
  $t->get_ok ('/')->status_is (200)
    ->element_exists ('form[action="/logout"] input[name="csrf_token"]',
      'with a button to log out')
    ->element_exists_not ('a.nav-link[href="/login"]');

  $t->post_ok ('/logout' => form => { csrf_token => token ($t) })
    ->status_is (302)->header_is (Location => '/');
  is (logged_in ($t), undef, 'logged out');

  login ($t, 'ana', $password)->status_is (302);
  is (logged_in ($t), 'ana (viewer)', 'another user');
};

subtest 'where to go after logging in' => sub {
  my ($t) = client (users => [['jason', 'admin', $password]]);
  foreach my $case (
    ['/device/Tank', '/device/Tank'],
    ['/device/Tank/history/temperature.json?days=2',
      '/device/Tank/history/temperature.json?days=2'],
    ['//example.com/', '/'],
    ['http://example.com/', '/'],
    ['/\\example.com', '/'],
    ['device/Tank', '/'],
    ['', '/']
  ) {
    my ($next, $location) = @{$case};
    login ($t, 'jason', $password, next => $next)->status_is (302)
      ->header_is (Location => $location, "next=$next goes to $location");
  }
  $t->get_ok ('/login?next=/device/Tank')
    ->element_exists ('input[name="next"][value="/device/Tank"]',
      'the login page keeps next');
};

subtest 'forged requests' => sub {
  my ($t) = client (users => [['jason', 'admin', $password]]);
  $t->get_ok ('/login');
  $t->post_ok ('/login' => form => { name => 'jason', password => $password })
    ->status_is (403)
    ->text_is ('#login-error' => 'The page had expired. Please try again.');
  $t->post_ok ('/login' => form => {
    csrf_token => 'forged', name => 'jason', password => $password
  })->status_is (403, 'a wrong token is refused');
  is (logged_in ($t), undef, 'neither logs in');

  login ($t, 'jason', $password)->status_is (302);
  $t->post_ok ('/logout')->status_is (403, 'logging out needs the token')
    ->content_is ("The page had expired. Please try again.\n");
  is (logged_in ($t), 'jason (admin)', 'and still logged in');
  $t->post_ok ('/logout' => form => { csrf_token => 'forged' })
    ->status_is (403);
  is (logged_in ($t), 'jason (admin)', 'and still logged in after a wrong one');
};

subtest 'locked viewing' => sub {
  my ($t) = client (users => [['jason', 'admin', $password]], locked => 1);
  $t->get_ok ('/')->status_is (302)
    ->header_is (Location => '/login?next=%2F', 'pages go to the login page');
  $t->get_ok ('/device/Tank/history?x=1')->status_is (302)
    ->header_is (Location => '/login?next=%2Fdevice%2FTank%2Fhistory%3Fx%3D1');
  foreach my $url (qw (
    /device/Tank.json /device/Tank/current.json
    /device/Tank/current/temperature.json /device/Tank/current/temperature.txt
    /device/Tank/current/temperature.svg /device/Tank/history/temperature.svg
    /device/Tank/history/temperature.txt
  )) {
    $t->get_ok ($url)->status_is (401, "$url needs a login")
      ->content_type_like (qr{^text/plain})
      ->content_is ("Log in to see this.\n");
  }
  $t->get_ok ('/device/Nosuch')->status_is (302,
    'an unknown device needs a login too, so device names are not revealed');
  $t->get_ok ('/login')->status_is (200)
    ->element_exists_not ('a.dropdown-item', 'no devices in the menu bar')
    ->content_unlike (qr/Tank|Reservoir/);
  $t->get_ok ('/nowhere')->status_is (404)
    ->content_unlike (qr/Tank|Reservoir/, 'nor on the not-found page');
  $t->get_ok ('/assets/default.css')->status_is (200, 'static files are open');

  login ($t, 'jason', $password, next => '/device/Tank')->status_is (302)
    ->header_is (Location => '/device/Tank');
  $t->get_ok ('/device/Tank')->status_is (200)->text_is (h1 => 'Reservoir')
    ->element_exists ('a.dropdown-item[href="/device/Tank"]');
  $t->get_ok ('/device/Tank/current/temperature.txt')->status_is (200)
    ->content_is ("2026-12-11T12:00:00Z\t21.5\t°C\n");
};

subtest 'pictures need a login' => sub {
  my ($t) = client (
    users => [['jason', 'viewer', $password]],
    config => {
      Devices => {
        Tank => { Type => 'EZO_RTD' },
        Tent => {
          Type => 'V4L2', Options => ['/dev/video0', 'MJPG', 1920, 1080, 60, '']
        }
      }
    }
  );
  my $url = '/device/Tent/picture.jpg';
  my $picture = $data->child ('Tent')->make_path
    ->child ('2026-12-11T06:00:00-06:00.jpg')->spew ('a picture');
  $t->get_ok ('/device/Tent')->status_is (200)
    ->element_exists ('a[href="/login?next=%2Fdevice%2FTent"]')
    ->element_exists_not ('img')
    ->content_unlike (qr/Last picture/);
  $t->get_ok ($url)->status_is (401)->content_is ("Log in to see this.\n");
  $t->get_ok ('/')->status_is (200)
    ->element_exists ('#device-Tent')
    ->element_exists ('.card a[href="/login"]')
    ->element_exists_not ('.card img');

  login ($t, 'jason', $password)->status_is (302);
  $t->get_ok ('/')->status_is (200)
    ->text_is ('.card h6.card-subtitle:not(:has(a))' => '2026-12-11 12:00:00')
    ->element_exists (qq{.card img[src="$url"]});
  $t->get_ok ('/device/Tent')->status_is (200)
    ->content_like (qr{<h3>Last picture: 2026-12-11 12:00:00</h3>})
    ->element_exists (qq{img[src="$url"]});
  $t->get_ok ($url)->status_is (200)
    ->content_type_is ('image/jpeg')
    ->header_is ('Cache-Control' => 'private, no-cache')
    ->content_is ('a picture');
  $t->get_ok ('/device/Tank/picture.jpg')->status_is (404, 'not a camera');
  $t->get_ok ('/device/Nosuch/picture.jpg')->status_is (404);

  $picture->remove;
  $t->get_ok ('/device/Tent')->status_is (200)
    ->content_like (qr{<h3>No picture yet</h3>})
    ->element_exists_not ('img');
  $t->get_ok ($url)->status_is (404, 'no picture yet');
  $t->get_ok ('/')->status_is (200)
    ->content_like (qr/No picture yet/)
    ->element_exists_not ('.card img');
};

subtest 'a refused page never runs' => sub {
  my ($t) = client (
    users => [['jason', 'admin', $password], ['ana', 'viewer', $password]]
  );
  my $ran = 0;
  my $action = sub {
    my $c = shift;
    $ran++;
    $c->render (text => 'ran');
  };
  # A page for operators, as a dosing page will be.
  $t->app->routes->under (sub { shift->require_role ('operator') })
    ->post ('/dose', [format => ['html', 'json']])
    ->to (cb => $action, format => 'html');
  $t->post_ok ('/dose')->status_is (302)
    ->header_is (Location => '/login?next=%2Fdose');
  $t->post_ok ('/dose.json')->status_is (401);
  is ($ran, 0, 'not for anonymous');
  login ($t, 'ana', $password);
  $t->post_ok ('/dose')->status_is (403)
    ->content_like (qr/Your role doesn't allow this page\./);
  $t->post_ok ('/dose.json')->status_is (403)
    ->content_is ("Your role doesn't allow this.\n");
  is ($ran, 0, 'nor for a viewer');
  login ($t, 'jason', $password);
  $t->post_ok ('/dose')->status_is (200)->content_is ('ran');
  is ($ran, 1, 'but for an admin, whose role includes operator');

  # The viewing group, by its name, when viewing is locked.
  my ($locked) = client (users => [['jason', 'admin', $password]], locked => 1);
  $locked->app->routes->find ('viewer')->get ('/view')->to (cb => $action);
  $ran = 0;
  $locked->get_ok ('/view')->status_is (302);
  is ($ran, 0, 'a page added to the viewing group is checked');
};

subtest 'repeated failed logins' => sub {
  my ($t) = client (users => [['jason', 'admin', $password]]);
  my $failures = $t->app->login_failures;
  # Let the wait run out.
  my $wait_out = sub { $failures->{'127.0.0.1'}{until} = time - 1 };
  my $retry = sub { $t->tx->res->headers->header ('Retry-After') // 0 };
  my $tooMany = 'Too many failed logins. Please try again in';

  login ($t, 'jason', 'a wrong password')->status_is (401) foreach (1 .. 5);
  login ($t, 'jason', $password)
    ->status_is (429, 'after five failures, a try must wait')
    ->text_is ('#login-error' => "$tooMany 1 minute.");
  cmp_ok ($retry->(), '>', 55, 'about a minute');
  cmp_ok ($retry->(), '<=', 60, 'at most a minute');
  is (logged_in ($t), undef, 'even the right password does not log in');

  $wait_out->();
  login ($t, 'jason', 'a wrong password')
    ->status_is (401, 'once the wait is over');
  login ($t, 'jason', 'a wrong password')->status_is (429)
    ->text_is ('#login-error' => "$tooMany 2 minutes.",
      'the wait doubles');
  cmp_ok ($retry->(), '>', 115, 'about two minutes');
  $wait_out->();
  login ($t, 'jason', 'a wrong password');
  login ($t, 'jason', 'a wrong password')->status_is (429)
    ->text_is ('#login-error' => "$tooMany 4 minutes.");
  $failures->{'127.0.0.1'}{count} = 20;
  $wait_out->();
  login ($t, 'jason', 'a wrong password');
  login ($t, 'jason', 'a wrong password')->status_is (429)
    ->text_is ('#login-error' => "$tooMany 60 minutes.",
      'up to an hour');

  $wait_out->();
  login ($t, 'jason', $password)
    ->status_is (302, 'the right password, once the wait is over');
  ok (!exists $failures->{'127.0.0.1'}, 'and the failures are forgotten');

  login ($t, 'jason', 'a wrong password') foreach (1 .. 4);
  $failures->{'127.0.0.1'}{last} = time - 3600;
  login ($t, 'jason', 'a wrong password')->status_is (401);
  is ($failures->{'127.0.0.1'}{count}, 1,
    'failures are forgotten an hour after the last one');

  $t->get_ok ('/login');
  $t->post_ok ('/login' => form => { name => 'jason', password => 'wrong' })
    ->status_is (403);
  is ($failures->{'127.0.0.1'}{count}, 1, 'a forged request is not counted');
};

subtest 'the control log' => sub {
  my ($t) = client (users => [['jason', 'admin', $password]]);
  my $file = $data->child ('control.log');
  $file->remove if (-e $file);
  my @logged;
  my $log = $t->app->log;
  $log->level ('info');
  $log->unsubscribe ('message');
  $log->on (message => sub {
    my ($log, $level, @lines) = @_;
    push @logged, "@lines";
  });

  login ($t, 'jason', 'a wrong password');
  login ($t, $password, $password);
  $t->post_ok ('/login' => form => { name => 'jason', password => $password });
  login ($t, 'jason', $password);
  $t->get_ok ('/');
  $t->post_ok ('/logout');
  $t->get_ok ('/');
  $t->post_ok ('/logout' => form => { csrf_token => token ($t) });
  $t->app->login_failures->{'127.0.0.1'} = {
    count => 5, last => time, until => time + 60
  };
  login ($t, 'jason', $password);

  my @lines = split /\n/, $file->slurp ('UTF-8');
  my @fields = map { [split /\t/, $_, -1] } @lines;
  like ($_->[0], qr/\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:Z|[+-]\d\d:\d\d)\z/,
    'the time') foreach (@fields);
  is_deeply ([map { [@{$_}[1 .. 4]] } @fields], [
    ['127.0.0.1', 'jason', 'login', 'wrong name or password'],
    ['127.0.0.1', 'unknown', 'login', 'wrong name or password'],
    ['127.0.0.1', 'jason', 'login', 'refused: the page had expired'],
    ['127.0.0.1', 'jason', 'login', 'logged in'],
    ['127.0.0.1', 'jason', 'logout', 'refused: the page had expired'],
    ['127.0.0.1', 'jason', 'logout', 'logged out'],
    ['127.0.0.1', 'jason', 'login', 'refused: too many failed logins']
  ], 'each try, with the address, the user, the action, and the result')
    or diag explain \@lines;
  unlike ($file->slurp, qr/\Q$password\E/,
    'a password typed as the name is not written');
  is_deeply (\@logged, [
    '127.0.0.1 jason login: wrong name or password',
    '127.0.0.1 unknown login: wrong name or password',
    '127.0.0.1 jason login: refused: the page had expired',
    '127.0.0.1 jason login: logged in',
    '127.0.0.1 jason logout: refused: the page had expired',
    '127.0.0.1 jason logout: logged out',
    '127.0.0.1 jason login: refused: too many failed logins'
  ], 'and in the log');

  # A tab in a name would split the line.
  @logged = ();
  $t->app->build_controller->control_log ("odd\tname\n", 'test', 'ok');
  is ((split /\n/, $file->slurp)[-1] =~ tr/\t//, 4,
    'tabs and line breaks are replaced');
  $t->app->build_controller->control_log ('jürgen', 'test', 'at 20 °C');
  like ((split /\n/, $file->slurp ('UTF-8'))[-1],
    qr/\tjürgen\ttest\tat 20 °C\z/,
    'in UTF-8');
};

# Let the test client send its secure cookies to the test server, which it
# reaches over plain HTTP. The browser would send them, reaching the proxy
# over HTTPS.
sub browser_cookies {
  my ($t) = @_;
  $_->secure (0) foreach (@{$t->ua->cookie_jar->all});
}

# Log in with the login page's form, sending the given headers with each
# request, as a reverse proxy would. Returns the login's Set-Cookie header and
# the last line of the control log.
sub proxied_login {
  my ($t, $headers, $name, $password) = @_;
  $t->get_ok ('/login' => $headers);
  browser_cookies ($t);
  $t->post_ok ('/login' => $headers => form => {
    csrf_token => token ($t), name => $name, password => $password
  });
  browser_cookies ($t);
  my $cookie = $t->tx->res->headers->set_cookie // '';
  my $line = ($data->child ('control.log')->slurp =~ /([^\n]*)\n\z/)[0];
  return ($cookie, $line);
}

subtest 'behind a reverse proxy' => sub {
  my $proxied = {
    'X-Forwarded-Proto' => 'https', 'X-Forwarded-For' => '203.0.113.5'
  };
  my ($t) = client (
    users => [['jason', 'admin', $password]],
    config => { TrustedProxies => ['127.0.0.0/8'] }
  );
  my ($cookie, $line) = proxied_login ($t, $proxied, 'jason', $password);
  $t->status_is (302);
  like ($cookie, qr/;\s*secure/i,
    'a login through a trusted proxy that says HTTPS gets a secure cookie');
  like ($line, qr/\t203\.0\.113\.5\tjason\tlogin\tlogged in\z/,
    "the control log has the visitor's address");
  ($cookie, $line) = proxied_login ($t, {
    %{$proxied}, 'X-Forwarded-For' => '203.0.113.5, 127.0.0.2'
  }, 'jason', $password);
  like ($line, qr/\t203\.0\.113\.5\tjason\tlogin\tlogged in\z/,
    'also through two trusted proxies');
  ($cookie, $line) = proxied_login ($t, $proxied, 'jason', 'a wrong password');
  ok (exists $t->app->login_failures->{'203.0.113.5'},
    "failed logins are counted by the visitor's address");
  ok (!exists $t->app->login_failures->{'127.0.0.1'}, "not the proxy's");
  ($cookie) = proxied_login ($t, { 'X-Forwarded-For' => '203.0.113.5' },
    'jason', $password);
  unlike ($cookie, qr/;\s*secure/i, 'nor when the proxy says plain HTTP');

  foreach my $config ({ TrustedProxies => ['10.0.0.1'] }, {}) {
    my $which = %{$config} ? 'another proxy' : 'no proxies';
    my ($t) = client (users => [['jason', 'admin', $password]],
      config => $config);
    my ($cookie, $line) = proxied_login ($t, $proxied, 'jason', $password);
    $t->status_is (302);
    unlike ($cookie, qr/;\s*secure/i,
      "with $which trusted, the headers are not believed: no secure cookie");
    like ($line, qr/\t127\.0\.0\.1\tjason\tlogin\tlogged in\z/,
      "with $which trusted, the address is the sender's");
  }
};

subtest 'HTTPS' => sub {
  plan skip_all => 'IO::Socket::SSL 2.009 or later is not installed'
    unless (Mojo::IOLoop::TLS->can_tls);
  my ($t) = client (users => [['jason', 'admin', $password]]);
  my ($cookie) = proxied_login ($t, {}, 'jason', $password);
  unlike ($cookie, qr/;\s*secure/i,
    'over plain HTTP, the cookie is not secure');
  $t->ua->insecure (1);
  $t->ua->server->url ('https');
  ($cookie) = proxied_login ($t, {}, 'jason', $password);
  $t->status_is (302);
  like ($cookie, qr/;\s*secure/i, 'over HTTPS, it is secure');
  is (logged_in ($t), 'jason (admin)', 'and logged in');
};

subtest 'logging in needs HTTPS' => sub {
  my $needs = 'Logging in needs HTTPS, but this page arrived over plain HTTP.';
  my $https = { 'X-Forwarded-Proto' => 'https' };
  # RequireHTTPS null, so the default.
  my ($t) = client (
    users => [['jason', 'admin', $password]],
    config => { RequireHTTPS => undef, TrustedProxies => ['127.0.0.0/8'] }
  );
  $t->get_ok ('/login')->status_is (200)
    ->text_is ('#login-error' => $needs,
      'over plain HTTP, the login page says so')
    ->element_exists_not ('form[action="/login"]', 'in place of the form');
  $t->post_ok ('/login' => form => { name => 'jason', password => $password })
    ->status_is (403)->text_is ('#login-error' => $needs);
  ok (!defined $t->tx->res->cookie ('growbot'),
    'a login over plain HTTP is refused');
  like ($data->child ('control.log')->slurp,
    qr/\tjason\tlogin\trefused: not HTTPS\n\z/,
    'and written to the control log');
  is_deeply ($t->app->login_failures, {}, 'but not counted as a failed login');

  $t->get_ok ('/login' => $https)->status_is (200)
    ->element_exists ('form[action="/login"]',
      'over HTTPS, the page has the form');
  my ($cookie) = proxied_login ($t, $https, 'jason', $password);
  $t->status_is (302, 'and the login works');
  $t->get_ok ('/' => $https)->text_is ('#current-user' => 'jason (admin)');
  # The test client sends the cookie over plain HTTP too, as a browser
  # would with one from a login made over plain HTTP.
  browser_cookies ($t);
  $t->get_ok ('/')->status_is (200)
    ->element_exists_not ('#current-user',
      'over plain HTTP, the login is ignored')
    ->element_exists ('a.nav-link[href="/login"]');
  ok ($t->tx->req->headers->cookie =~ /\bgrowbot=/,
    'though the cookie was sent');
  browser_cookies ($t);
  $t->get_ok ('/' => $https)
    ->text_is ('#current-user' => 'jason (admin)', 'but kept for HTTPS');

  # Locked viewing over plain HTTP sends visitors to the login page, which
  # says why they can't log in.
  ($t) = client (
    users => [['jason', 'admin', $password]], locked => 1,
    config => { RequireHTTPS => Mojo::JSON::true }
  );
  $t->get_ok ('/')->status_is (302)->header_is (Location => '/login?next=%2F');
  $t->get_ok ('/login?next=%2F')->text_is ('#login-error' => $needs);
};

subtest 'removed users and changed passwords' => sub {
  my ($t, $users, $file) = client (
    users => [['jason', 'admin', $password], ['ana', 'viewer', $password]]
  );
  login ($t, 'ana', $password);
  is (logged_in ($t), 'ana (viewer)', 'logged in');
  $users->setUser ('ana', 'viewer', 'another long password');
  is (logged_in ($t), undef, 'a new password logs the user out');
  login ($t, 'ana', $password)->status_is (401, 'and the old one fails');
  login ($t, 'jason', $password);
  is (logged_in ($t), 'jason (admin)', 'logged in');
  $users->setUser ('jason', 'operator', $password);
  is (logged_in ($t), undef, 'setting the password again logs out too');
  login ($t, 'jason', $password);
  is (logged_in ($t), 'jason (operator)', 'with the new role');
  remove_user ($file, 'jason');
  is (logged_in ($t), undef, 'a removed user is logged out');
  login ($t, 'ana', 'another long password');
  is (logged_in ($t), 'ana (viewer)', 'logged in');
  $t->app->secrets (['a new secret']);
  is (logged_in ($t), undef, 'a new secret logs everyone out');
};

done_testing;
