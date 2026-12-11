"""Verify a release ZIP is flat-root, matches the staged files, and passes update_install.ps1."""

import argparse
import hashlib
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import zipfile


EXPECTED_FILES = (
    "Angleline.exe",
    "LICENSE",
    "Godot-LICENSES.txt",
    "试玩说明.txt",
)


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def verify_zip_entries(zip_path: Path, stage_dir: Path) -> tuple[str, dict[str, str]]:
    zip_sha = sha256_file(zip_path)
    expected_hashes = {}
    for name in EXPECTED_FILES:
        staged = stage_dir / name
        if not staged.is_file() or staged.stat().st_size <= 0:
            raise SystemExit(f"Missing or empty staged file: {staged}")
        expected_hashes[name] = sha256_file(staged)

    with zipfile.ZipFile(zip_path, "r") as archive:
        infos = archive.infolist()
        names = [info.filename for info in infos]
        if len(names) != len(set(names)):
            raise SystemExit(f"Duplicate entries in ZIP: {names}")
        if set(names) != set(EXPECTED_FILES):
            raise SystemExit(
                f"ZIP entries must be flat-root {list(EXPECTED_FILES)}, got {names}"
            )
        for info in infos:
            if info.is_dir():
                raise SystemExit(f"Unexpected directory entry in ZIP: {info.filename!r}")
            if not info.filename.isascii() and (info.flag_bits & 0x800) == 0:
                raise SystemExit(f"Non-ASCII ZIP entry missing UTF-8 flag: {info.filename!r}")
            data = archive.read(info.filename)
            actual_sha = hashlib.sha256(data).hexdigest()
            if actual_sha != expected_hashes[info.filename]:
                raise SystemExit(
                    f"SHA-256 mismatch for {info.filename}: zip={actual_sha} stage={expected_hashes[info.filename]}"
                )
    return zip_sha, expected_hashes


def verify_windows_updater(zip_path: Path, zip_sha: str, expected_exe_sha: str, installer: Path) -> None:
    if os.name != "nt":
        return
    if not installer.is_file():
        raise SystemExit(f"Missing updater script: {installer}")

    with tempfile.TemporaryDirectory(prefix="angleline-zip-check-") as temp_dir:
        dest = Path(temp_dir) / "Angleline.exe"
        ps_script = r"""
$ErrorActionPreference = 'Stop'
$installerPath = $env:CHECK_INSTALLER
$PackagePath = $env:CHECK_ZIP
$ExpectedSha256 = $env:CHECK_SHA
$dest = $env:CHECK_DEST

$tokens = $null
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($installerPath, [ref]$tokens, [ref]$errors)
if ($errors -and $errors.Count -gt 0) {
    throw "Failed to parse $installerPath"
}
$fn = $ast.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Read-GamePackage'
}, $true)
if (-not $fn) {
    throw "Read-GamePackage not found in $installerPath"
}
Invoke-Expression $fn.Extent.Text
Read-GamePackage -destination $dest
"""
        env = dict(
            os.environ,
            CHECK_INSTALLER=str(installer.resolve()),
            CHECK_ZIP=str(zip_path.resolve()),
            CHECK_SHA=zip_sha,
            CHECK_DEST=str(dest),
        )
        proc = subprocess.run(
            ["powershell.exe", "-NoLogo", "-NoProfile", "-NonInteractive", "-Command", ps_script],
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
            creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
            timeout=120,
        )
        if proc.returncode != 0:
            raise SystemExit(
                f"update_install.ps1 Read-GamePackage failed (rc={proc.returncode}):\n{proc.stdout.strip()}"
            )
        if not dest.is_file():
            raise SystemExit("update_install.ps1 Read-GamePackage did not write Angleline.exe")
        actual_exe_sha = sha256_file(dest)
        if actual_exe_sha != expected_exe_sha:
            raise SystemExit(
                f"Updater-extracted Angleline.exe mismatch: got={actual_exe_sha} expected={expected_exe_sha}"
            )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("zip_path", type=Path, help="generated release ZIP archive")
    parser.add_argument("stage_dir", type=Path, help="directory containing the staged release files")
    parser.add_argument(
        "--installer",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "update_install.ps1",
        help="path to update_install.ps1 for live Read-GamePackage verification",
    )
    args = parser.parse_args()

    zip_sha, expected_hashes = verify_zip_entries(args.zip_path, args.stage_dir)
    verify_windows_updater(args.zip_path, zip_sha, expected_hashes["Angleline.exe"], args.installer)
    print(
        f"RELEASE_ZIP_CHECK PASS entries={len(EXPECTED_FILES)} sha256={zip_sha} updater_extract=ok"
    )
    return 0


if __name__ == "__main__":
    if not sys.stdout.isatty():
        sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main())
