#!/usr/bin/env python3
"""Self-checks for the liveness / de-duplication logic. Run: python3 test_logic.py

No test framework - asserts only, so it runs anywhere.
"""

from __future__ import annotations

import argparse
import time

import geolocate
import crawler
import analyze


def test_dedupe_by_ip() -> None:
    recs = [
        {"host": "rpc.example.com", "ip": "1.2.3.4", "moniker": "a"},
        {"host": "1.2.3.4", "ip": "1.2.3.4", "rpc": "https://1.2.3.4"},  # same node as above
        {"host": "5.6.7.8", "ip": "5.6.7.8"},
    ]
    out = geolocate.dedupe_by_ip(recs)
    assert [r["host"] for r in out] == ["rpc.example.com", "5.6.7.8"], out
    assert out[0]["rpc"] == "https://1.2.3.4", "missing field not merged from duplicate"
    assert geolocate.dedupe_by_ip([]) == []

    # A falsy-but-explicit value on the kept record must not be overwritten.
    kept = geolocate.dedupe_by_ip([
        {"host": "a.example", "ip": "9.9.9.9", "archive": False},
        {"host": "9.9.9.9", "ip": "9.9.9.9", "archive": True},
    ])
    assert kept[0]["archive"] is False, kept


def test_cache_valid() -> None:
    gl = geolocate.GeoLocator.__new__(geolocate.GeoLocator)
    gl.cfg = argparse.Namespace(force=False)
    now = int(time.time())

    assert gl._cache_valid("5.6.7.8", {"ip": "5.6.7.8", "_cachedAt": now})
    # Missing timestamp: unknown age, keep (do not force a full re-lookup).
    assert gl._cache_valid("5.6.7.8", {"ip": "5.6.7.8"})
    assert not gl._cache_valid("5.6.7.8", None)
    expired = now - geolocate.GEO_CACHE_MAX_AGE - 1
    assert not gl._cache_valid("5.6.7.8", {"ip": "5.6.7.8", "_cachedAt": expired})

    # A hostname that now resolves elsewhere must not serve its old location.
    orig = geolocate.resolve_ip
    geolocate.resolve_ip = lambda h: "9.9.9.9"
    try:
        assert not gl._cache_valid("rpc.example.com", {"ip": "1.1.1.1", "_cachedAt": now})
        # An IP host is never re-resolved.
        assert gl._cache_valid("1.1.1.1", {"ip": "1.1.1.1", "_cachedAt": now})
    finally:
        geolocate.resolve_ip = orig


def _crawler_for_test(cfg: argparse.Namespace) -> crawler.Crawler:
    c = crawler.Crawler.__new__(crawler.Crawler)
    c.cfg = cfg
    c.good_ips = {}
    c.peer_ips = {}
    c.nodes = {}
    c.pex_seeds = {}
    c.reachable_hosts = set()
    c._confirmed_hosts = set()
    return c


def test_verify_discovered() -> None:
    now = time.time()
    cfg = argparse.Namespace(workers=4, probe_timeout=0.05, stale_after=86400)
    c = _crawler_for_test(cfg)
    c.good_ips = {"rpc.a.com": now}
    c.peer_ips = {
        "1.1.1.1": now,        # unreachable but verified recently -> kept (grace)
        "2.2.2.2": 0.0,        # gossiped, never verified, unreachable -> dropped
        "3.3.3.3": now,        # reachable now -> kept
    }
    c.nodes = {"chain|b": {"host": "2.2.2.2"}, "chain|a": {"host": "rpc.a.com"}}
    c._confirmed_hosts = {"rpc.a.com"}
    c.reachable_hosts = {"3.3.3.3"}  # answered HTTP this run
    c._tcp_probe = lambda host, port, timeout=0.8: "dark"  # nothing answers TCP now
    c._verify_discovered()

    assert "rpc.a.com" in c.good_ips            # confirmed this run
    assert set(c.peer_ips) == {"1.1.1.1", "3.3.3.3"}, c.peer_ips
    # 1.1.1.1 kept by grace, 3.3.3.3 by reachable; 2.2.2.2 dropped -> its metadata too.
    assert set(c.nodes) == {"chain|a"}, c.nodes


def test_verify_discovered_drops_unreachable() -> None:
    now = time.time()
    cfg = argparse.Namespace(workers=4, probe_timeout=0.05, stale_after=0)
    c = _crawler_for_test(cfg)
    c.peer_ips = {"1.1.1.1": now, "2.2.2.2": now}
    c._tcp_probe = lambda host, port, timeout=0.8: "open" if host == "1.1.1.1" else "dark"
    c._verify_discovered()
    assert set(c.peer_ips) == {"1.1.1.1"}, c.peer_ips  # fresh kept, dark dropped


def test_verify_discovered_all_dead_is_noop() -> None:
    now = time.time()
    cfg = argparse.Namespace(workers=4, probe_timeout=0.05, stale_after=0)
    c = _crawler_for_test(cfg)
    c.peer_ips = {"1.1.1.1": now}
    c._tcp_probe = lambda host, port, timeout=0.8: "dark"
    c._verify_discovered()
    # Nothing verified at all -> leave previous state intact (no blank map).
    assert set(c.peer_ips) == {"1.1.1.1"}, c.peer_ips


def test_colocation() -> None:
    nodes = [
        {"host": "a", "ip": "1.2.3.4", "moniker": "A", "asn": "AS16276"},
        {"host": "b", "ip": "1.2.3.4", "moniker": "B", "asn": "AS16276"},  # same IP as a
        {"host": "c", "ip": "1.2.3.9", "moniker": "C", "asn": "AS16276"},  # same /24
        {"host": "d", "ip": "9.9.9.9", "moniker": "D", "asn": "AS9009"},   # alone
        {"host": "e", "moniker": "E"},                         # no IP
        {"host": "f", "ip": "2001:db8::1", "moniker": "F"},    # IPv6: no /24
        {"host": "g", "ip": "not-an-ip", "moniker": "G"},      # malformed
    ]
    colo = analyze.colocation(nodes)
    assert [s["ip"] for s in colo["sharedIps"]] == ["1.2.3.4"], colo
    assert {n["moniker"] for n in colo["sharedIps"][0]["nodes"]} == {"A", "B"}
    assert colo["sharedIps"][0]["nodes"][0]["asn"] == "AS16276"
    assert colo["ipMap"] == {"1.2.3.4": 2}, colo
    assert colo["rangeMap"] == {"1.2.3.0/24": 3}, colo
    assert [r["range"] for r in colo["ranges"]] == ["1.2.3.0/24"], colo
    assert colo["ranges"][0]["count"] == 3
    assert colo["ranges"][0]["asns"] == ["AS16276"]
    assert colo["asnMap"] == {"AS16276": 3}, colo  # AS9009 appears once: no badge
    assert analyze.ipv4_24("2001:db8::1") is None
    assert analyze.ipv4_24(None) is None
    assert analyze.ipv4_24("not-an-ip") is None


def main() -> int:
    test_dedupe_by_ip()
    test_cache_valid()
    test_verify_discovered()
    test_verify_discovered_drops_unreachable()
    test_verify_discovered_all_dead_is_noop()
    test_colocation()
    print("all self-checks passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
