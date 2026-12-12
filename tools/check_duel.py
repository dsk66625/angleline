"""Run multi-process LAN tests over ENet UDP. With --pack, also smoke-test the Windows executable."""

import argparse
import os
from pathlib import Path
import re
import socket
import struct
import subprocess
import tempfile
import time


ROOT = Path(__file__).resolve().parents[1]
ENGINE = ROOT / ".toolchain/Godot_v4.6.1-stable_win64_console.exe"
DRIVER = ROOT / "duel_network_check.gd"
DUST2_DRIVER = ROOT / "dust2_network_check.gd"


def read_log(path):
    return path.read_text(encoding="utf-8", errors="replace") if path.exists() else ""


def run_clients(directory, command, checks, timeout):
    processes = []
    logs = []
    try:
        for role, ready_marker, _ in checks:
            profile = directory / role
            profile.mkdir(parents=True, exist_ok=True)
            log = directory / f"{role}.log"
            logs.append(log)
            # Godot writes stdout as events happen. The Windows release
            # template buffers --log-file until exit, including its ready line.
            with log.open("wb") as output:
                processes.append(subprocess.Popen(
                    command(role), cwd=directory, env={**os.environ, "APPDATA": str(profile)},
                    creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                    stdout=output, stderr=subprocess.STDOUT,
                ))
            if ready_marker:
                deadline = time.monotonic() + 12
                while ready_marker not in read_log(log):
                    if processes[-1].poll() is not None or time.monotonic() > deadline:
                        raise RuntimeError(f"{role} failed to report {ready_marker}")
                    time.sleep(0.05)
        deadline = time.monotonic() + timeout
        while any(process.poll() is None for process in processes):
            if any(process.returncode not in (None, 0) for process in processes):
                raise RuntimeError("a game process failed")
            if time.monotonic() > deadline:
                raise RuntimeError("multiplayer test timed out")
            time.sleep(0.1)
        for process, log, (_, _, marker) in zip(processes, logs, checks):
            output = read_log(log)
            if process.returncode or marker not in output or "ERROR:" in output:
                raise RuntimeError(f"missing pass or game error in {log}")
            print(next(line for line in output.splitlines() if marker in line))
    except (OSError, RuntimeError) as error:
        for log in logs:
            print(f"--- {log}\n{read_log(log)[-4000:]}", flush=True)
        raise SystemExit(str(error)) from error
    finally:
        for process in processes:
            if process.poll() is None:
                process.kill()
            process.wait()


def extract_pck(executable, destination):
    with executable.open("rb") as source:
        source.seek(-12, os.SEEK_END)
        size, magic = struct.unpack("<Q4s", source.read(12))
        if magic != b"GDPC" or not 0 < size < source.tell() - 12:
            raise ValueError("missing Godot PCK footer")
        source.seek(-12 - size, os.SEEK_END)
        destination.write_bytes(source.read(size))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pack", type=Path, help="Windows release executable with an embedded PCK")
    parser.add_argument("--out", type=Path, required=True, help="directory for logs and temporary profiles")
    args = parser.parse_args()
    output = args.out.resolve()
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output) as temp:
        project = ["--path", str(ROOT)]
        if args.pack:
            executable = args.pack.resolve(strict=True)
            pck = Path(temp) / "game.pck"
            extract_pck(executable, pck)
            project = ["--main-pack", str(pck)]

            def smoke_command(role):
                switch = "--smoke-host" if role == "host" else "--smoke-client"
                return [str(executable), "--headless", "--", switch]

            for label, host_ready in (("exe", "NETWORK_STATUS"), ("exe-cold", None)):
                # The cold pair starts both executables back-to-back, while
                # the normal pair waits for the host to start its listener.
                smoke_dir = output / label
                run_clients(smoke_dir, smoke_command, [
                    ("host", host_ready, "NETWORK_TEST PASS role=host"),
                    ("guest", None, "NETWORK_TEST PASS role=guest"),
                ], 22)
                for role, expected in (("host", 3), ("guest", 6)):
                    output_line = next(line for line in read_log(smoke_dir / f"{role}.log").splitlines()
                                       if line.startswith("NETWORK_TEST PASS"))
                    fields = dict(re.findall(r"(\w+)=([^ ]+)", output_line))
                    if (fields.get("role") != role or fields.get("local_shots") != "3"
                            or fields.get("confirmed") != str(expected) or fields.get("remote_knife") != "1"):
                        raise SystemExit(f"{label}: missing confirmed attacks or last remote knife: {output_line}")

        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]

        def duel_command(role):
            return [str(ENGINE), "--headless", *project, "--script", str(DRIVER),
                    "--", f"--role={role}", f"--port={port}"]

        # Launch host, guest1, guest2 (2v1), then launch late joiner once Round 1 is live!
        run_clients(output / "match", duel_command, [
            ("host", "DUEL_LISTENING", "DUEL_NETWORK_CHECK PASS"),
            ("guest1", None, "DUEL_NETWORK_CHECK PASS"),
            ("guest2", "DUEL_JOINED", "DUEL_NETWORK_CHECK PASS"),
            ("late", None, "DUEL_NETWORK_CHECK PASS"),
        ], 90)

        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock2:
            sock2.bind(("127.0.0.1", 0))
            port2 = sock2.getsockname()[1]

        def dust2_command(role):
            return [str(ENGINE), "--headless", *project, "--script", str(DUST2_DRIVER),
                    "--", f"--role={role}", f"--port={port2}"]

        run_clients(output / "dust2-match", dust2_command, [
            ("host", "DUST2_NET_LISTENING", "DUST2_NETWORK_CHECK PASS"),
            ("guest1", None, "DUST2_NETWORK_CHECK PASS"),
            ("guest2", "DUST2_NET_JOINED", "DUST2_NETWORK_CHECK PASS"),
        ], 60)


if __name__ == "__main__":
    main()
