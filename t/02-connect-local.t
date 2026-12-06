#!/usr/bin/env perl
use strict;
use warnings;
use Test::More;


use IO::Socket::INET;
use IO::Socket::HappyEyeballs;

# The server lives in this process: the kernel completes the handshake from
# the listen backlog, so no forked child is needed (a fork child blocked in
# accept cannot be stopped on Windows).
my $server = IO::Socket::INET->new(
  LocalAddr => '127.0.0.1',
  LocalPort => 0,
  Listen    => 5,
  ReuseAddr => 1,
  Proto     => 'tcp',
) or plan skip_all => "Cannot create server: $!";
my $port = $server->sockport;

# Connect using HappyEyeballs
my $sock = IO::Socket::HappyEyeballs->new(
  PeerHost => '127.0.0.1',
  PeerPort => $port,
  Timeout  => 5,
);

ok($sock, 'connected to local server') or diag("Connect failed: $@");

SKIP: {
  skip 'no connection', 3 unless $sock;

  ok($sock->connected, 'socket reports connected');

  print $sock "hello\n";
  my $client = $server->accept;
  my $line = <$client>;
  print $client "ECHO:$line" if defined $line;
  $client->close;
  my $response = <$sock>;
  is($response, "ECHO:hello\n", 'received echo response');

  $sock->close;
  ok(!$sock->connected, 'socket closed');
}

done_testing;
