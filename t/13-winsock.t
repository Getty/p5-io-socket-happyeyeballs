#!/usr/bin/env perl
use strict;
use warnings;
use Test::More;
use Errno qw( EINPROGRESS EWOULDBLOCK );
use Socket qw( SOL_SOCKET SO_ERROR );
use Time::HiRes ();

use IO::Socket::INET;
use IO::Socket::HappyEyeballs;

# Winsock differs from BSD sockets in two places the attempt loop touches:
# a pending non-blocking connect() fails with WSAEWOULDBLOCK (EWOULDBLOCK)
# instead of EINPROGRESS, and a failed connect shows up in the exception set
# of select(), not in the write set. This test drives both from Linux through
# the module's _connect and _select seams. On Windows the OS is Winsock, so
# the real seams run and only the _connect calls are counted.

my $calls = 0;
{
  no warnings 'redefine';

  if ($^O eq 'MSWin32') {
    # The OS is Winsock: keep the real _connect and _select, only count.
    my $real_connect = \&IO::Socket::HappyEyeballs::_connect;
    *IO::Socket::HappyEyeballs::_connect = sub {
      $calls++;
      return $real_connect->(@_);    # errno stays as connect() left it
    };
  }
  else {
    *IO::Socket::HappyEyeballs::_connect = sub {
      $calls++;
      my $rv = CORE::connect($_[0], $_[1]);
      $! = EWOULDBLOCK if !$rv && $! == EINPROGRESS;
      return $rv;
    };

    *IO::Socket::HappyEyeballs::_select = sub {
      my ($r, $w, $e, $t) = @_;
      my @ready = IO::Select->select(undef, $w, undef, $t);
      my (@ok, @failed);
      for my $sock (@{ $ready[1] || [] }) {
        # reading SO_ERROR would clear it, so ask for the peer instead
        if ($sock->connected) { push @ok, $sock } else { push @failed, $sock }
      }
      # like Winsock: a failure is only ever reported in the exception set
      return ([], \@ok, $e ? \@failed : []);
    };
  }
}

my $server = IO::Socket::INET->new(
  LocalAddr => '127.0.0.1',
  Listen    => 5,
  Proto     => 'tcp',
) or plan skip_all => "Cannot create listener: $!";
my $port = $server->sockport;

my $closed = IO::Socket::INET->new(
  LocalAddr => '127.0.0.1',
  Listen    => 1,
  Proto     => 'tcp',
) or plan skip_all => "Cannot create listener: $!";
my $dead_port = $closed->sockport;
$closed->close;

{
  local $IO::Socket::HappyEyeballs::WINSOCK = 1;

  $calls = 0;
  my $sock = IO::Socket::HappyEyeballs->new(
    PeerHost => '127.0.0.1',
    PeerPort => $port,
    Timeout  => 5,
  );
  ok($calls, 'the connect went through the _connect seam');
  ok($sock, 'a pending connect reported as EWOULDBLOCK is waited for')
    or diag("Connect failed: $@");
  ok($sock && $sock->connected, 'and ends up connected');
  $sock->close if $sock;

  my $start = Time::HiRes::time();
  my $dead = IO::Socket::HappyEyeballs->new(
    PeerHost => '127.0.0.1',
    PeerPort => $dead_port,
    Timeout  => 8,
  );
  my $took = Time::HiRes::time() - $start;
  ok(!$dead, 'a refused connect fails');
  cmp_ok($took, '<', 5,
    'a failure reported in the exception set ends the attempt, not the Timeout');
}

{
  local $IO::Socket::HappyEyeballs::WINSOCK = 0;

  my $sock = IO::Socket::HappyEyeballs->new(
    PeerHost => '127.0.0.1',
    PeerPort => $port,
    Timeout  => 2,
  );
  ok(!$sock, 'EWOULDBLOCK means a failed connect off Winsock');
  $sock->close if $sock;
}

done_testing;
