#!/usr/bin/env perl
use strict;
use warnings;
use Test::More;

use IO::Socket::INET;
use IO::Socket::HappyEyeballs;

# The server lives in this process: connections wait in the listen backlog,
# so no forked child is needed (it could not be stopped on Windows).
my $server = IO::Socket::INET->new(
  LocalAddr => '127.0.0.1',
  LocalPort => 0,
  Listen    => 5,
  ReuseAddr => 1,
  Proto     => 'tcp',
) or plan skip_all => "Cannot create server: $!";
my $port = $server->sockport;

# Default: blocking
my $sock = IO::Socket::HappyEyeballs->new(
  PeerHost => '127.0.0.1',
  PeerPort => $port,
  Timeout  => 5,
);

SKIP: {
  skip 'no connection', 1 unless $sock;
  is($sock->blocking, 1, 'default is blocking mode');
  $sock->close;
}

# Explicit non-blocking
$sock = IO::Socket::HappyEyeballs->new(
  PeerHost => '127.0.0.1',
  PeerPort => $port,
  Timeout  => 5,
  Blocking => 0,
);

SKIP: {
  skip 'no connection', 1 unless $sock;
  is($sock->blocking, 0, 'Blocking => 0 gives non-blocking socket');
  $sock->close;
}

done_testing;
