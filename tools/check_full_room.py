"""Optional 16-process LAN stress check. Uses real Godot clients and loopback UDP."""

import argparse
from pathlib import Path
import socket
import tempfile

from check_duel import ENGINE, ROOT, extract_pck, run_clients


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--pack", type=Path)
    args = parser.parse_args()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out) as tmp:
        project = ["--path", str(ROOT)]
        if args.pack:
            pck = Path(tmp) / "pack.pck"
            extract_pck(args.pack, pck)
            project = ["--main-pack", str(pck)]
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]

        def command(role):
            return [str(ENGINE), "--headless", "--max-fps", "144", *project,
                    "--script", str(ROOT / "full_room_check.gd"), "--",
                    f"--port={port}", f"--seat={int(role)}"]

        checks = [("01", "FULL_ROOM_LISTENING", "FULL_ROOM_CHECK PASS")]
        for i in range(2, 17):
            checks.append((f"{i:02}", "FULL_ROOM_CONNECTED" if i % 4 == 0 else None, "FULL_ROOM_CHECK PASS"))
        run_clients(out, command, checks, 55)


if __name__ == "__main__":
    main()
