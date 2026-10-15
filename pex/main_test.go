package main

import (
	"net"
	"testing"
)

// boundPort returns a port with a listener still open on 127.0.0.1.
func boundPort(t *testing.T) (*net.TCPListener, uint32) {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	return ln.(*net.TCPListener), uint32(ln.Addr().(*net.TCPAddr).Port)
}

// closedPort returns a port nothing is listening on.
func closedPort(t *testing.T) uint32 {
	t.Helper()
	ln, port := boundPort(t)
	ln.Close()
	return port
}

func TestIsReachable(t *testing.T) {
	ln, port := boundPort(t)
	if !isReachable(PeerInfo{IP: "127.0.0.1", Port: port}) {
		t.Fatal("expected reachable while listener is accepting")
	}
	ln.Close()
	if isReachable(PeerInfo{IP: "127.0.0.1", Port: port}) {
		t.Fatal("expected unreachable once the listener is closed")
	}
}

func TestClassifyCandidatesKeepsOnlyReachable(t *testing.T) {
	ln, livePort := boundPort(t)
	defer ln.Close()

	st := &state{
		candidates: map[string]PeerInfo{
			"127.0.0.1": {ID: "live", IP: "127.0.0.1", Port: livePort},
			"127.0.0.2": {ID: "dead", IP: "127.0.0.2", Port: closedPort(t)},
		},
		dead: map[string]bool{},
	}

	dead, alive := classifyCandidates(st)
	if len(alive) != 1 || alive[0].ID != "live" {
		t.Fatalf("expected only the reachable peer, got %+v", alive)
	}
	if len(dead) != 1 || dead[0].ID != "dead" {
		t.Fatalf("expected the unreachable peer dropped, got %+v", dead)
	}
}
