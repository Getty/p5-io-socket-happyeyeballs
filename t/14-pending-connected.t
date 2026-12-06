#!/usr/bin/env perl
use strict;
use warnings;
use Test::More;
use Errno qw( EWOULDBLOCK );

use IO::Socket::INET;
use IO::Socket::HappyEyeballs;

# Winsock answers getpeername as soon as connect() has been called, while the
# connect is still pending, so IO::Socket::IP::connected is true for a socket
# that may yet be refused. The attempt loop must go by connect()'s own return
# value and by SO_ERROR, never by connected(). Linux does not behave like
# that; the test makes connected() lie the way Winsock does.

{
  no warnings 'redefine';
  *IO::Socket::IP::connected = sub { 1 };
  *IO::Socket::HappyEyeballs::_connect = sub {
    my $rv = CORE::connect($_[0], $_[1]);
    $! = EWOULDBLOCK if !$rv && $!{EINPROGRESS};
    return $rv;
  };
}
local $IO::Socket::HappyEyeballs::WINSOCK = 1;

my $server = IO::Socket::INET->new(
  LocalAddr => '127.0.0.1', Listen => 5, Proto => 'tcp',
) or plan skip_all => "Cannot create listener: $!";
my $port = $server->sockport;

my $closed = IO::Socket::INET->new(
  LocalAddr => '127.0.0.1', Listen => 1, Proto => 'tcp',
) or plan skip_all => "Cannot create listener: $!";
my $dead_port = $closed->sockport;
$closed->close;

my $dead = IO::Socket::HappyEyeballs->new(
  PeerHost => '127.0.0.1', PeerPort => $dead_port, Timeout => 5,
);
ok(!$dead, 'a refused connect fails although connected() is true while pending');

my $sock = IO::Socket::HappyEyeballs->new(
  PeerHost => '127.0.0.1', PeerPort => $port, Timeout => 5,
);
ok($sock, 'a listening port still connects') or diag("Connect failed: $@");
$sock->close if $sock;

done_testing;
