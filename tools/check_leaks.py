"""Check Godot's verbose shutdown logs, including GL on a private Windows desktop."""

import argparse
from contextlib import contextmanager
import ctypes
from ctypes import wintypes
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import uuid


ROOT = Path(__file__).resolve().parents[1]
# Launch the engine directly so exit status and timeout belong to the engine,
# not Godot's small Windows console forwarding executable.
ENGINE = ROOT / ".toolchain/Godot_v4.6.1-stable_win64.exe"
FAILURE = re.compile(
    r"ObjectDB instances leaked|resources? still in use(?: at exit|:)|Leaked instance\b|Orphan StringName"
    r"|unclaimed string names? at exit|\bRIDs?\b[^\n]*\bleak|\bleaked[^\n]*\bRIDs?\b"
    r"|^\s*(?:SCRIPT )?ERROR:", re.IGNORECASE | re.MULTILINE,
)


class StartupInfo(ctypes.Structure):
    _fields_ = [
        ("cb", wintypes.DWORD), ("reserved", wintypes.LPWSTR), ("desktop", wintypes.LPWSTR),
        ("title", wintypes.LPWSTR),
        *((name, wintypes.DWORD) for name in ("x", "y", "width", "height", "cols", "rows", "fill", "flags")),
        ("show", wintypes.WORD), ("reserved_size", wintypes.WORD), ("reserved_data", wintypes.LPVOID),
        ("stdin", wintypes.HANDLE), ("stdout", wintypes.HANDLE), ("stderr", wintypes.HANDLE),
    ]


class ProcessInfo(ctypes.Structure):
    _fields_ = [
        ("process", wintypes.HANDLE), ("thread", wintypes.HANDLE),
        ("pid", wintypes.DWORD), ("tid", wintypes.DWORD),
    ]


@contextmanager
def graphics_slot():
    """Share one GPU slot with other Angleline graphical QA in this Windows session."""
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.CreateMutexW.argtypes = (wintypes.LPVOID, wintypes.BOOL, wintypes.LPCWSTR)
    kernel.CreateMutexW.restype = wintypes.HANDLE
    kernel.WaitForSingleObject.argtypes = (wintypes.HANDLE, wintypes.DWORD)
    kernel.WaitForSingleObject.restype = wintypes.DWORD
    kernel.ReleaseMutex.argtypes = (wintypes.HANDLE,)
    kernel.CloseHandle.argtypes = (wintypes.HANDLE,)
    mutex = kernel.CreateMutexW(None, False, r"Local\AnglelineGraphicsQA")
    if not mutex:
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        # Windows releases ownership even if a previous QA process crashed.
        result = kernel.WaitForSingleObject(mutex, 300_000)
        if result == 258:
            raise TimeoutError("the graphical QA slot remained busy for 5 minutes")
        if result not in (0, 0x80):
            raise ctypes.WinError(ctypes.get_last_error())
        try:
            yield
        finally:
            kernel.ReleaseMutex(mutex)
    finally:
        kernel.CloseHandle(mutex)


def run_private_desktop(command, env, log, timeout):
    """Run a single engine process on a new, never activated desktop."""
    import msvcrt

    def bind(dll, name, result, *parameters):
        function = getattr(dll, name)
        function.restype, function.argtypes = result, parameters
        return function

    user = ctypes.WinDLL("user32", use_last_error=True)
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    handle, dword, wide, ptr = wintypes.HANDLE, wintypes.DWORD, wintypes.LPCWSTR, wintypes.LPVOID
    create_desktop = bind(user, "CreateDesktopW", handle, wide, wide, ptr, dword, dword, ptr)
    close_desktop = bind(user, "CloseDesktop", wintypes.BOOL, handle)
    create_process = bind(kernel, "CreateProcessW", wintypes.BOOL, wide, wintypes.LPWSTR,
                          ptr, ptr, wintypes.BOOL, dword, ptr, wide,
                          ctypes.POINTER(StartupInfo), ctypes.POINTER(ProcessInfo))
    wait = bind(kernel, "WaitForSingleObject", dword, handle, dword)
    terminate = bind(kernel, "TerminateProcess", wintypes.BOOL, handle, wintypes.UINT)
    exit_code = bind(kernel, "GetExitCodeProcess", wintypes.BOOL, handle, ctypes.POINTER(dword))
    close = bind(kernel, "CloseHandle", wintypes.BOOL, handle)

    name = "AnglelineLeakQA_" + uuid.uuid4().hex
    desktop = create_desktop(name, None, None, 0, 0x01FF, None)
    if not desktop:
        raise ctypes.WinError(ctypes.get_last_error())
    info = ProcessInfo()
    try:
        with open(os.devnull, "rb") as devnull:
            startup = StartupInfo()
            startup.cb = ctypes.sizeof(startup)
            startup.desktop = name
            startup.flags = subprocess.STARTF_USESTDHANDLES
            startup.stdin = msvcrt.get_osfhandle(devnull.fileno())
            startup.stdout = startup.stderr = msvcrt.get_osfhandle(log.fileno())
            os.set_handle_inheritable(startup.stdin, True)
            os.set_handle_inheritable(startup.stdout, True)
            arguments = ctypes.create_unicode_buffer(subprocess.list2cmdline(command))
            block = "\0".join(f"{key}={env[key]}" for key in sorted(env, key=str.casefold)) + "\0"
            environment = ctypes.create_unicode_buffer(block)
            flags = subprocess.CREATE_NO_WINDOW | 0x400  # CREATE_UNICODE_ENVIRONMENT
            if not create_process(command[0], arguments, None, None, True, flags, environment,
                                  str(ROOT), ctypes.byref(startup), ctypes.byref(info)):
                raise ctypes.WinError(ctypes.get_last_error())
        print(f"private desktop={name} pid={info.pid}", flush=True)
        try:
            result = wait(info.process, int(timeout * 1000))
            if result == 258:  # WAIT_TIMEOUT
                raise subprocess.TimeoutExpired(command, timeout)
            if result != 0:
                raise ctypes.WinError(ctypes.get_last_error())
        except BaseException:
            terminate(info.process, 1)
            wait(info.process, 5000)
            raise
        status = dword()
        if not exit_code(info.process, ctypes.byref(status)):
            raise ctypes.WinError(ctypes.get_last_error())
        return status.value
    finally:
        if info.thread:
            close(info.thread)
        if info.process:
            close(info.process)
        close_desktop(desktop)


def check(engine, output, label, arguments, marker, graphical=False, pack=None):
    path = output / f"{label}.log"
    display = ["--rendering-method", "gl_compatibility"] if graphical else ["--headless"]
    project = ["--main-pack", str(pack)] if pack else ["--path", str(ROOT)]
    command = [str(engine), "--verbose", *display, "--audio-driver", "Dummy", *project, *arguments]
    with tempfile.TemporaryDirectory(prefix=label + "-", dir=output) as profile, path.open("wb") as log:
        env = dict(os.environ, APPDATA=profile, LOCALAPPDATA=profile, TEMP=profile, TMP=profile,
                   XDG_DATA_HOME=profile, XDG_CONFIG_HOME=profile, XDG_CACHE_HOME=profile)
        if graphical:
            with graphics_slot():
                status = run_private_desktop(command, env, log, 90)
        else:
            status = subprocess.run(command, cwd=ROOT, env=env, stdin=subprocess.DEVNULL, stdout=log,
                                    stderr=subprocess.STDOUT, timeout=90,
                                    creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0)).returncode
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    problems = [line for line in lines if FAILURE.search(line)]
    if status:
        problems.append(f"engine exit code {status}")
    if not any(line.startswith(marker) for line in lines):
        problems.append(f"missing {marker!r}")
    if graphical and not any("OpenGL" in line and "Compatibility - Using Device:" in line for line in lines):
        problems.append("missing GL Compatibility renderer identification")
    if problems:
        print(f"FAIL {label} ({path})\n" + "\n".join(problems[:20]), flush=True)
        return False
    print(f"{label}  {next(line for line in lines if line.startswith(marker))}  [{path}]", flush=True)
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, default=ENGINE, help="path to the Godot engine executable")
    parser.add_argument("--out", type=Path, default=ROOT / ".toolchain/leak-qa", help="directory for raw logs")
    parser.add_argument("--main-pack", type=Path, help="exercise the extracted release PCK using the external probe")
    parser.add_argument("--gl", action=argparse.BooleanOptionalAction, default=os.name == "nt",
                        help="include private desktop GL probes (default on Windows)")
    parser.add_argument("--bench", action="store_true", help="also verify the 1920x1080 private desktop GL benchmark")
    args = parser.parse_args()
    if (args.gl or args.bench) and os.name != "nt":
        parser.error("private desktop GL probes require Windows")
    if args.bench and not args.gl:
        parser.error("--bench requires --gl")
    engine = args.godot.resolve(strict=True)
    pack = args.main_pack.resolve(strict=True) if args.main_pack else None
    output = args.out.resolve()
    output.mkdir(parents=True, exist_ok=True)
    if not pack and not (ROOT / ".godot/global_script_class_cache.cfg").is_file():
        if not check(engine, output, "import", ["--import"], "Godot Engine"):
            return 1

    cases = [("headless-self-test", ["--fixed-fps", "128", "--", "--self-test"], "SELF_TEST PASS", False)]
    for graphical in ([False, True] if args.gl else [False]):
        renderer = "gl" if graphical else "headless"
        for mode in (["menu", "range", "roundtrip", "bot"] if graphical else ["roundtrip", "bot"]):
            probe = str(ROOT / "leak_probe.gd") if pack else "res://leak_probe.gd"
            args_gd = ["--fixed-fps", "128", "--script", probe, "--", "--probe=" + mode]
            marker = "LEAK_PROBE PASS mode=" + mode + (" cycles=3" if mode == "roundtrip" else "")
            cases.append((renderer + "-" + mode, args_gd, marker, graphical))
    if args.bench:
        cases.append(("gl-bench", ["--", "--bench-run", "--test-resolution=1920x1080"],
                      "RANGE_BENCH size=(1920.0, 1080.0)", True))
    failed = []
    for label, arguments, marker, graphical in cases:
        try:
            if check(engine, output, label, arguments, marker, graphical, pack):
                continue
        except (OSError, subprocess.SubprocessError) as error:
            print(f"FAIL {label}: {error}", flush=True)
        failed.append(label)
    if failed:
        print(f"LEAK_CHECK FAIL {', '.join(failed)}")
        return 1
    print("LEAK_CHECK PASS")
    return 0


if __name__ == "__main__":
    if not sys.stdout.isatty():
        sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main())
