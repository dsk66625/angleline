"""Measure multiplayer hit registration with delay, jitter and loss on localhost only."""

import argparse
from collections import Counter
import heapq
from pathlib import Path
import random
import select
import socket
import tempfile
import threading
import time

from check_duel import ENGINE, ROOT, extract_pck, run_clients


def loopback_socket():
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.bind(("127.0.0.1", 0))
    return sock


def relay(sock, server, done, stats, seed, delay, jitter, loss):
    rand = random.Random(seed)
    queue = []
    guest = None
    ordered = 0
    while not done.is_set():
        now = time.monotonic()
        while queue and queue[0][0] <= now:
            _, _, packet, target = heapq.heappop(queue)
            sock.sendto(packet, target)
        timeout = min(0.02, max(0, queue[0][0] - now)) if queue else 0.02
        if not select.select([sock], [], [], timeout)[0]:
            continue
        try:
            packet, source = sock.recvfrom(65535)
        except ConnectionResetError:  # Windows reports ICMP for a peer that already quit.
            continue
        if source == server:
            target = guest
            direction = "down"
        else:
            if guest is None:
                guest = source
            if source != guest:
                continue
            target = server
            direction = "up"
        stats[direction + "_bytes"] += len(packet)
        stats[direction + "_packets"] += 1
        if rand.random() < loss:
            stats[direction + "_drops"] += 1
            continue
        when = time.monotonic() + max(0, delay + rand.uniform(-jitter, jitter)) / 1000
        ordered += 1
        heapq.heappush(queue, (when, ordered, packet, target))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pack", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--baseline", action="store_true", help="measure an older release without requiring new behavior")
    parser.add_argument("--delay", type=float, default=36, help="one-way delay in milliseconds")
    parser.add_argument("--jitter", type=float, default=8, help="uniform +/- milliseconds")
    parser.add_argument("--loss", type=float, default=0.04)
    parser.add_argument("--seed", type=int, default=25128)
    args = parser.parse_args()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out) as tmp, loopback_socket() as wire:
        project = ["--path", str(ROOT)]
        if args.pack:
            pck = Path(tmp) / "pack.pck"
            extract_pck(args.pack, pck)
            project = ["--main-pack", str(pck)]
        with loopback_socket() as reservation:
            server = reservation.getsockname()
        stop = threading.Event()
        stats = Counter()
        thread = threading.Thread(target=relay, args=(wire, server, stop, stats,
                                  args.seed, args.delay, args.jitter, args.loss), daemon=True)
        thread.start()

        def command(role):
            port = server[1] if role == "host" else wire.getsockname()[1]
            flags = ["--baseline"] if args.baseline else []
            return [str(ENGINE), "--headless", *project, "--script", str(ROOT / "latency_check.gd"),
                    "--", f"--role={role}", f"--port={port}", *flags]

        try:
            run_clients(out, command, [("host", "LATENCY_LISTENING", "LATENCY_CHECK PASS"),
                                      ("guest", None, "LATENCY_CHECK PASS")], 30)
        finally:
            stop.set()
            thread.join()
            lines = [f"one_way_ms={args.delay} jitter_ms={args.jitter} loss={args.loss} seed={args.seed}",
                     str(dict(stats))]
            for name in ("host", "guest"):
                path = out / (name + ".log")
                if path.exists():
                    lines.extend(s for s in path.read_text(encoding="utf-8", errors="replace").splitlines()
                                 if s.startswith("LATENCY_RESULT"))
            print(*lines, sep="\n")
            (out / "summary.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
