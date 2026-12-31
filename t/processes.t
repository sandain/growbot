use strict;
use warnings;
use utf8;
use v5.14;

use FindBin;
use lib "$FindBin::Bin/lib";

use Test::More;

BEGIN {
  foreach my $module (qw (Mojo::IOLoop DateTime)) {
    eval "require $module; 1" or plan skip_all => "$module is not installed";
  }
}

# Record the signals the device manager sends. This must be in place before
# the device manager is compiled.
my @signals;
BEGIN {
  *CORE::GLOBAL::kill = sub { push @signals, $_[0]; CORE::kill (@_) };
}

use File::Temp qw (tempdir);
use JSON::PP;
use GrowBot::Config;
use GrowBot::Model::DeviceManager;

binmode Test::More->builder->$_, ':encoding(UTF-8)'
  foreach (qw (output failure_output todo_output));

my $dir = tempdir (CLEANUP => 1);

# A fake sensors program, found first in the PATH, so that CPU devices run
# without hardware.
open my $fh, '>', "$dir/sensors" or die "Unable to write the fake sensors: $!";
print $fh <<"SCRIPT";
#!$^X
if ("\@ARGV" eq '-v') {
  print "sensors version 3.6.0 with libsensors version 3.6.0\\n";
  exit 0;
}
print '{"cpu_thermal-virtual-0":{"temp1":{"temp1_input":48.686}}}';
SCRIPT
close $fh;
chmod 0755, "$dir/sensors";
local $ENV{PATH} = "$dir:$ENV{PATH}";

# The address the web server listens on.
my $port = Mojo::IOLoop::Server->generate_port;

my @cpu = ('cpu_thermal-virtual-0', 'temp1', 'temp1_input', 'temperature',
  '°C', 0, 85);
open $fh, '>:raw', "$dir/config.json" or die $!;
print $fh JSON::PP->new->utf8->encode ({
  DataFolder => "$dir/data",
  Listen => "http://127.0.0.1:$port",
  Devices => {
    CPU1 => { Type => 'CPU', Options => \@cpu },
    CPU2 => { Type => 'CPU', Options => \@cpu }
  }
});
close $fh;

subtest 'close' => sub {
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  my $manager = GrowBot::Model::DeviceManager->new (
    GrowBot::Config->new ("$dir/config.json")
  );
  $manager->start;
  my @pids = values %{$manager->{pids}};
  is (scalar @pids, 2, 'a process for each device');
  # Close once the devices are running.
  my @running;
  Mojo::IOLoop->timer (1 => sub {
    @running = grep { CORE::kill (0, $_) } @pids;
    $manager->close;
    Mojo::IOLoop->stop;
  });
  Mojo::IOLoop->start;
  is (scalar @running, 2, 'the processes ran');
  is_deeply ([grep { CORE::kill (0, $_) } @pids], [], 'and are gone');
  is_deeply ([sort @signals], [qw (TERM TERM)], 'each was sent only SIGTERM');
  is_deeply (\@warnings, [], 'no warnings');
};

subtest 'reloading' => sub {
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  # The settings, with the devices from the start.
  my $start = sub {
    my $file = "$dir/reload.json";
    open my $fh, '>:raw', $file or die $!;
    print $fh JSON::PP->new->utf8->encode ({
      DataFolder => "$dir/data",
      Devices => {
        Same => { Type => 'CPU', Options => \@cpu },
        Changed => { Type => 'CPU', Options => \@cpu },
        Removed => { Type => 'CPU', Options => \@cpu }
      }
    });
    close $fh;
    return GrowBot::Config->new ($file);
  };
  my %devices = (
    Same => { Type => 'CPU', Options => \@cpu },
    Changed => { Type => 'CPU', Name => 'Renamed', Options => \@cpu },
    Added => { Type => 'CPU', Options => \@cpu }
  );

  # Without started devices, only the configuration changes.
  my $settings = $start->();
  my $idle = GrowBot::Model::DeviceManager->new ($settings);
  $settings->save ({ Devices => \%devices });
  is_deeply ($idle->reload, {
    added => ['Added'], changed => ['Changed'], removed => ['Removed']
  }, 'the changes');
  is_deeply ([sort $idle->devices], [qw (Added Changed Same)],
    'the new devices');
  is_deeply ($idle->{pids}, {}, 'and no processes, as none were started');
  $settings->save ({ TimeZone => 'America/Denver' });
  is_deeply ($idle->reload, {
    added => [], changed => [qw (Added Changed Same)], removed => []
  }, 'a new time zone changes every device');
  $settings->save ({ DataFolder => "$dir/other" });
  is_deeply ($idle->reload, {
    added => [], changed => [qw (Added Changed Same)], removed => []
  }, 'as does a new data folder');
  is_deeply ($idle->reload, { added => [], changed => [], removed => [] },
    'once');

  $settings = $start->();
  my $manager = GrowBot::Model::DeviceManager->new ($settings);
  $manager->start;
  # Run the event loop until the devices are ready, or for 10 seconds.
  my $untilReady = sub {
    my @devices = @_;
    my $check = Mojo::IOLoop->recurring (0.05 => sub {
      Mojo::IOLoop->stop unless (grep { !$manager->running ($_) } @devices);
    });
    my $timeout = Mojo::IOLoop->timer (10 => sub { Mojo::IOLoop->stop });
    Mojo::IOLoop->start;
    Mojo::IOLoop->remove ($_) foreach ($check, $timeout);
  };
  $untilReady->(qw (Same Changed Removed));
  is_deeply ([map { $manager->running ($_) } qw (Same Changed Removed Added)],
    [1, 1, 1, 0], 'running: the started devices, and not an unknown one');
  my %before = %{$manager->{pids}};
  # A command that the changed device won't answer before it is stopped.
  my $stopped;
  $manager->command ('Changed', 'Unknown')
    ->catch (sub { $stopped = shift });
  @signals = ();
  $settings->save ({ Devices => \%devices });
  is_deeply ($manager->reload, {
    added => ['Added'], changed => ['Changed'], removed => ['Removed']
  }, 'the changes');
  is_deeply ([map { CORE::kill (0, $before{$_}) ? 1 : 0 }
    qw (Same Changed Removed)], [1, 0, 0],
    'the processes of the changed and removed devices are stopped');
  is_deeply ([sort @signals], [qw (TERM TERM)], 'with SIGTERM');
  is ($manager->{pids}{Same}, $before{Same}, 'the same device keeps running');
  ok (!exists $manager->{pids}{Removed}, 'the removed device has no process');
  is ($manager->running ('Changed'), 0, 'the changed device restarts');
  $untilReady->(qw (Same Changed Added));
  like ($stopped, qr/^Device Changed stopped before it answered Unknown/,
    "the changed device's unanswered command is rejected");
  is_deeply ([map { $manager->running ($_) } qw (Same Changed Added Removed)],
    [1, 1, 1, 0], 'and runs, as does the added device');
  is ($manager->{config}{Devices}{Changed}{Name}, 'Renamed',
    'with its new settings');

  # The old processes aren't restarted by their watchers.
  my %after = %{$manager->{pids}};
  Mojo::IOLoop->timer (6 => sub { Mojo::IOLoop->stop });
  Mojo::IOLoop->start;
  is_deeply ($manager->{pids}, \%after, 'nothing else is started');

  # Moving the data: every device stops first, and starts again after.
  $manager->close;
  $settings->moveData ("$dir/data", "$dir/moved");
  $settings->save ({ DataFolder => "$dir/moved" });
  is_deeply ($manager->reload, {
    added => [], changed => [qw (Added Changed Same)], removed => []
  }, 'a new data folder starts the closed devices');
  $untilReady->(qw (Added Changed Same));
  my $measured;
  $manager->command ('Same', 'Measure')
    ->then (sub { $measured = 1 }, sub { $measured = shift })
    ->finally (sub { Mojo::IOLoop->stop });
  Mojo::IOLoop->start;
  is ($measured, 1, 'and they measure');
  ok (-s "$dir/moved/Same/temperature.txt", 'into the new folder');
  ok (!-e "$dir/data", 'and not the old one');
  $manager->close;
  is_deeply (\@warnings, [], 'no warnings');
};

subtest 'the web server' => sub {
  plan skip_all => 'Mojolicious is not installed'
    unless (eval { require Mojolicious; 1 });
  require Mojo::Server;
  require Mojo::UserAgent;
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  # The app reads config.json from its home folder.
  local $ENV{MOJO_HOME} = $dir;
  local $ENV{MOJO_LISTEN};
  # The journal adds the time and process number itself.
  {
    local $ENV{JOURNAL_STREAM} = join ':', (stat STDERR)[0, 1];
    my $format = Mojo::Server->new->build_app ('GrowBot::App')->log->format;
    is ($format->(time, 'info', 'Done.'), "[info] Done.\n",
      'the log has no time or process number in the journal');
  }
  {
    local *STDERR;
    open STDERR, '>:utf8', "$dir/log" or die $!;
    Mojo::Server->new->build_app ('GrowBot::App')->log->warn ('20 °C');
    open my $fh, '<:raw', "$dir/log" or die $!;
    like (join ('', <$fh>), qr/\[warn\] 20 \xc2\xb0C\n\z/,
      'the log is encoded once');
  }
  {
    local $SIG{__WARN__};
    my $log = Mojo::Server->new->build_app ('GrowBot::App')->log;
    open my $fh, '>', \my $lines or die $!;
    $log->handle ($fh);
    warn "Too warm\n";
    like ($lines, qr/\A[^\n]+ \[warn\] Too warm\n\z/, 'warnings go to the log');
  }
  my $app = Mojo::Server->new->build_app ('GrowBot::App');
  open my $logfh, '>', \my $log or die $!;
  $app->log->handle ($logfh)->level ('info');
  my $manager = $app->device_manager;
  # Run a command, without printing what it prints.
  my $run = sub {
    local *STDOUT;
    open STDOUT, '>', \my $output or die $!;
    $app->start (@_);
  };

  $run->('routes');
  is_deeply ($manager->{pids}, {}, 'another command starts no devices');
  is ($log // '', '', 'nor logs the version or that it is done');
  my $ua = Mojo::UserAgent->new;
  $ua->server->app ($app);
  $ua->get ('/nowhere');
  is_deeply ($manager->{pids}, {}, 'nor does the test client');
  eval { $run->('prefork', '-l', 'http://127.0.0.1:' .
    Mojo::IOLoop::Server->generate_port) };
  like ($@, qr/^GrowBot runs as one process: use the daemon command/,
    'the prefork command is refused');
  is_deeply ($manager->{pids}, {}, 'and starts no devices');
  ok (!-e "$dir/secrets", 'no command but the daemon makes the secrets file');

  # Once the devices are running, ask the daemon for a page at the address
  # in config.json, then stop it with SIGTERM, as systemd does.
  my (%running, @pids, $code);
  my $client = Mojo::UserAgent->new;
  Mojo::IOLoop->timer (1 => sub {
    @pids = values %{$manager->{pids}};
    %running = map { $_ => CORE::kill (0, $manager->{pids}{$_}) }
      keys %{$manager->{pids}};
    $client->get ("http://127.0.0.1:$port/nowhere" => sub {
      $code = pop->res->code;
      CORE::kill ('TERM', $$);
    });
  });
  # Stop it anyway if there is no answer.
  Mojo::IOLoop->timer (10 => sub { CORE::kill ('TERM', $$) });
  @signals = ();
  $run->('daemon');
  is ($code, 404, 'the daemon listens at the address in config.json');
  my $version = GrowBot::App->VERSION;
  like ($log, qr/\A\S+ \S+ \S+ \[info\] GrowBot \Q$version\E$/m,
    'and logs the version first');
  like ($log, qr/ Done\.\n\z/, 'and that it is done last');
  my $secret = do {
    open my $fh, '<', "$dir/secrets" or die "Unable to read $dir/secrets: $!";
    local $/;
    <$fh>
  };
  like ($secret, qr/\A[0-9a-f]{64}\n\z/, 'the daemon makes the secrets file');
  is_deeply ($app->secrets, [substr ($secret, 0, 64)],
    'and signs the session cookies with its secret');
  is_deeply (\%running, { CPU1 => 1, CPU2 => 1 },
    'the daemon command starts a process for each device');
  is_deeply ([grep { CORE::kill (0, $_) } @pids], [],
    'SIGTERM stops the device processes');
  is_deeply ([sort @signals], [qw (TERM TERM)], 'each was sent SIGTERM');
  is_deeply (\@warnings, [], 'no warnings, so none was killed');
};

done_testing;
