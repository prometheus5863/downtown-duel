"""Runs a program on a Windows desktop of its own: its windows never appear on the screen and take neither mouse nor keyboard.
   python tools/quiet.py <program> [arguments ...]       (output and exit code are passed on; elsewhere than on Windows it just runs the program)
   Godot moves a window that should start beside the screen back onto it, so tests that need a real window go through this."""
import ctypes, os, subprocess, sys
from ctypes import wintypes as w


class Startup(ctypes.Structure):
    _fields_ = [("cb", w.DWORD), ("lpReserved", w.LPWSTR), ("lpDesktop", w.LPWSTR), ("lpTitle", w.LPWSTR), ("dwX", w.DWORD), ("dwY", w.DWORD),
                ("dwXSize", w.DWORD), ("dwYSize", w.DWORD), ("dwXCountChars", w.DWORD), ("dwYCountChars", w.DWORD), ("dwFillAttribute", w.DWORD),
                ("dwFlags", w.DWORD), ("wShowWindow", w.WORD), ("cbReserved2", w.WORD), ("lpReserved2", ctypes.c_void_p),
                ("hStdInput", w.HANDLE), ("hStdOutput", w.HANDLE), ("hStdError", w.HANDLE)]


class Process(ctypes.Structure):
    _fields_ = [("hProcess", w.HANDLE), ("hThread", w.HANDLE), ("dwProcessId", w.DWORD), ("dwThreadId", w.DWORD)]


def run(args):
    if os.name != "nt":
        return subprocess.call(args)
    u, k = ctypes.WinDLL("user32", use_last_error=True), ctypes.WinDLL("kernel32", use_last_error=True)
    u.CreateDesktopW.restype = w.HANDLE
    u.CreateDesktopW.argtypes = [w.LPCWSTR, w.LPCWSTR, ctypes.c_void_p, w.DWORD, w.DWORD, ctypes.c_void_p]
    k.GetStdHandle.restype = w.HANDLE
    k.WaitForSingleObject.argtypes = [w.HANDLE, w.DWORD]
    k.GetExitCodeProcess.argtypes = [w.HANDLE, ctypes.POINTER(w.DWORD)]
    k.SetHandleInformation.argtypes = [w.HANDLE, w.DWORD, w.DWORD]
    name = "tests-%d" % os.getpid()
    desk = u.CreateDesktopW(name, None, None, 0, 0x01FF, None)          # everything one may do with a desktop
    if not desk:
        print("quiet.py: no desktop of its own (error %d), windows will be visible" % ctypes.get_last_error(), file=sys.stderr)
        return subprocess.call(args)
    s, p = Startup(), Process()
    s.cb = ctypes.sizeof(s)
    s.lpDesktop = name
    s.dwFlags = 0x100                                                   # with these three:
    s.hStdInput, s.hStdOutput, s.hStdError = (k.GetStdHandle(ctypes.c_uint32(-n & 0xFFFFFFFF)) for n in (10, 11, 12))
    for h in (s.hStdInput, s.hStdOutput, s.hStdError):
        if h:
            k.SetHandleInformation(h, 1, 1)
    sys.stdout.flush()
    line = ctypes.create_unicode_buffer(subprocess.list2cmdline(args))
    if not k.CreateProcessW(None, line, None, None, True, 0, None, None, ctypes.byref(s), ctypes.byref(p)):
        raise ctypes.WinError(ctypes.get_last_error())
    code = w.DWORD()
    try:
        while k.WaitForSingleObject(p.hProcess, 200) == 0x102:
            pass
    except KeyboardInterrupt:
        k.TerminateProcess(p.hProcess, 1)
    k.GetExitCodeProcess(p.hProcess, ctypes.byref(code))
    return code.value


if __name__ == "__main__":
    sys.exit(run(sys.argv[1:]))
