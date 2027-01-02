"""Starts the game without a window on the screen and without sound, for tests/play.py, shots.py and fuzz.py.

On Windows it runs on a desktop of its own that is never shown, drawn by the graphics chip as usual; on Linux without a screen in xvfb-run. On
macOS, and on Linux with a screen, its window is seen.
"""
import os, subprocess, sys, tempfile, threading, uuid

LOCK = threading.Lock()  # a handle that may be inherited goes to every program that is started meanwhile


def run(command, env, timeout):
    """Like subprocess.run() with captured text. A program that is late is ended, and only that one: subprocess.TimeoutExpired, with its output."""
    env = dict(env, ALSOFT_DRIVERS="null", SDL_AUDIODRIVER="dummy")
    if os.name == "nt":
        return windows(command, env, timeout)
    if sys.platform.startswith("linux") and not env.get("DISPLAY"):
        command = ["xvfb-run", "-a", "-s", "-screen 0 1400x1000x24"] + command
    return subprocess.run(command, env=env, stdin=subprocess.DEVNULL, capture_output=True, text=True, errors="replace", timeout=timeout)


def windows(command, env, timeout):
    import ctypes as C, msvcrt
    from ctypes import wintypes as W

    class Startup(C.Structure):
        _fields_ = [("size", W.DWORD), ("_1", W.LPWSTR), ("desktop", W.LPWSTR), ("title", W.LPWSTR), ("_2", W.DWORD * 7), ("flags", W.DWORD),
                    ("show", W.WORD), ("_3", W.WORD), ("_4", C.c_void_p), ("input", W.HANDLE), ("output", W.HANDLE), ("error", W.HANDLE)]

    class Process(C.Structure):
        _fields_ = [("process", W.HANDLE), ("thread", W.HANDLE), ("id", W.DWORD), ("thread_id", W.DWORD)]

    kernel, user = C.WinDLL("kernel32", use_last_error=True), C.WinDLL("user32", use_last_error=True)
    user.CreateDesktopW.restype = W.HANDLE
    user.CreateDesktopW.argtypes = [W.LPCWSTR, W.LPCWSTR, C.c_void_p, W.DWORD, W.DWORD, C.c_void_p]
    user.CloseDesktop.argtypes = kernel.CloseHandle.argtypes = [W.HANDLE]
    kernel.CreateProcessW.argtypes = [W.LPCWSTR, W.LPWSTR, C.c_void_p, C.c_void_p, W.BOOL, W.DWORD, C.c_void_p, W.LPCWSTR, C.c_void_p, C.c_void_p]
    kernel.WaitForSingleObject.argtypes = [W.HANDLE, W.DWORD]
    kernel.TerminateProcess.argtypes = [W.HANDLE, W.UINT]
    kernel.GetExitCodeProcess.argtypes = [W.HANDLE, C.c_void_p]

    name = f"dgms-{uuid.uuid4().hex}"
    desktop = user.CreateDesktopW(name, None, None, 0, 0x10000000, None)  # GENERIC_ALL
    if not desktop:
        raise OSError(f"no hidden desktop, error {C.get_last_error()}")
    try:
        with tempfile.TemporaryFile() as out, open(os.devnull, "rb") as nothing:
            handles = [msvcrt.get_osfhandle(f.fileno()) for f in (nothing, out)]
            start = Startup(size=C.sizeof(Startup), desktop=name, flags=0x100, input=handles[0], output=handles[1], error=handles[1])
            process = Process()
            line = C.create_unicode_buffer(subprocess.list2cmdline(command))
            block = C.create_unicode_buffer("".join(f"{k}={v}\0" for k, v in sorted(env.items(), key=lambda e: e[0].upper())) + "\0")
            with LOCK:
                for h in handles:
                    os.set_handle_inheritable(h, True)
                # no console, and the surroundings are wide characters
                made = kernel.CreateProcessW(None, line, None, None, True, 0x08000400, block, None, C.byref(start), C.byref(process))
                error = C.get_last_error()
                for h in handles:
                    os.set_handle_inheritable(h, False)
            if not made:
                raise OSError(f"{command[0]} does not start, error {error}")
            try:
                late = kernel.WaitForSingleObject(process.process, int(timeout * 1000)) == 0x102
                if late:
                    kernel.TerminateProcess(process.process, 1)
                    kernel.WaitForSingleObject(process.process, 5000)
                code = W.DWORD()
                kernel.GetExitCodeProcess(process.process, C.byref(code))
            except BaseException:  # Ctrl+C: nobody could see or end it any more
                kernel.TerminateProcess(process.process, 1)
                raise
            finally:
                kernel.CloseHandle(process.thread)
                kernel.CloseHandle(process.process)
            out.seek(0)
            said = out.read().decode("utf-8", "replace").replace("\r\n", "\n")
    finally:
        user.CloseDesktop(desktop)
    if late:
        raise subprocess.TimeoutExpired(command, timeout, said)
    return subprocess.CompletedProcess(command, code.value, said, "")
