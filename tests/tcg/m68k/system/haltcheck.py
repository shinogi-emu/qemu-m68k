#!/usr/bin/env python3
"""
Run a test that reports its verdict in a register and halts, and check it.

The verdict alone is not enough.  A guest that faults before running any check
leaves D7 at its reset value of zero and stops somewhere arbitrary, which is
indistinguishable from a clean pass - observed, not hypothesised: pointing a
device test at unmapped space produced "PASS ... with D7 = 0" from a guest that
had died on its first access.  So a test must also set D6 to a completion
sentinel immediately before halting, and this reader requires it.  A test that
never reached its own last instruction cannot report success by accident.

A test that writes its result to a console binds itself to one machine's I/O
map.  Leaving the verdict in D7 and halting keeps the binary architectural, so
the identical file runs on another m68k implementation whose testbench reads
the register file at the halt.  This is that convention's reader for QEMU:
wait for the guest to stop, ask the monitor for the registers, require D7 = 0.
"""
import argparse, re, socket, subprocess, sys, tempfile, time


def hmp(sock, command):
    """
    Send a monitor command and collect the reply.

    Returns None if the monitor has gone, which means QEMU exited - a guest
    that faults with no handler takes the machine down, and the harness must
    report that rather than raise.  A test harness whose own failure mode is a
    traceback cannot distinguish a broken test from a broken harness.
    """
    try:
        sock.sendall(command.encode() + b"\n")
    except OSError:
        return None
    time.sleep(0.3)
    out = b""
    try:
        while True:
            chunk = sock.recv(65536)
            if not chunk:
                break
            out += chunk
    except socket.timeout:
        pass
    except OSError:
        # The monitor went away mid-reply: QEMU died (a host signal, say).
        return None
    return out.decode("utf-8", "replace")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--qemu", required=True)
    ap.add_argument("--kernel", required=True)
    ap.add_argument("--machine", default="virt")
    ap.add_argument("--cpu", required=True)
    ap.add_argument("--mem", default="16")
    ap.add_argument("--timeout", type=float, default=30.0)
    a = ap.parse_args()

    path = tempfile.mkdtemp() + "/mon.sock"
    qemu = subprocess.Popen(
        [a.qemu, "-M", a.machine, "-cpu", a.cpu, "-m", a.mem,
         "-kernel", a.kernel, "-display", "none", "-serial", "null",
         "-no-reboot", "-monitor", "unix:%s,server=on,wait=off" % path],
        stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    try:
        deadline = time.time() + a.timeout
        sock = None
        while time.time() < deadline and sock is None:
            time.sleep(0.2)
            try:
                sock = socket.socket(socket.AF_UNIX)
                sock.connect(path)
            except OSError:
                sock = None
        if sock is None:
            err = qemu.stderr.read().decode("utf-8", "replace")[:400]
            print("FAIL: never reached the monitor. %s" % err)
            return 2
        sock.settimeout(0.5)
        hmp(sock, "")

        # The verdict is only meaningful once the guest has stopped, so wait
        # for the PC to settle rather than sampling mid-run.
        last, stable = None, 0
        while time.time() < deadline and stable < 2:
            regs = hmp(sock, "info registers")
            if regs is None:
                print("FAIL: QEMU exited before the guest halted - the guest "
                      "probably took an unhandled exception (rc=%s)"
                      % qemu.poll())
                return 2
            pc = re.search(r"PC = ([0-9a-fx]+)", regs)
            if pc and pc.group(1) == last:
                stable += 1
            else:
                stable = 0
            last = pc.group(1) if pc else None
            if stable < 2:
                time.sleep(0.3)
        if last is None:
            print("FAIL: the monitor never reported a PC")
            return 2

        regs = hmp(sock, "info registers")
        if regs is None:
            print("FAIL: QEMU exited before the verdict could be read")
            return 2
        d6 = re.search(r"D6 = ([0-9a-f]+)", regs)
        if not d6 or int(d6.group(1), 16) != 0x5a5a5a5a:
            print("FAIL: no completion sentinel in D6 (got %s) - the guest did "
                  "not reach its final instruction, so any verdict is stale"
                  % (d6.group(1) if d6 else "nothing"))
            return 2
        d7 = re.search(r"D7 = ([0-9a-f]+)", regs)
        if not d7:
            print("FAIL: no D7 in the register dump:\n%s" % regs[:400])
            return 2
        verdict = int(d7.group(1), 16)
        if verdict == 0:
            print("PASS: halted at PC %s with D7 = 0" % last)
            return 0
        print("FAIL: check %d failed (D7 = %d at PC %s)" % (verdict, verdict, last))
        return 1
    finally:
        qemu.kill()


if __name__ == "__main__":
    sys.exit(main())
