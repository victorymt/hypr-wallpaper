"""Bounded diagnostics and process-group supervision, independent of Matugen."""

from dataclasses import dataclass
import os
import selectors
import signal
import subprocess
import threading
import time


@dataclass(frozen=True)
class ProcessResult:
    exit_code: int
    diagnostic: str
    timed_out: bool


def terminate_group(process, grace=2):
    """Reap the leader and terminate descendants, even if the leader exits first."""
    try:
        os.killpg(process.pid, signal.SIGTERM)
    except ProcessLookupError:
        process.wait()
        return
    try:
        process.wait(timeout=grace)
    except subprocess.TimeoutExpired:
        pass
    try:
        os.killpg(process.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    process.wait()


def run_supervised(argv, timeout=120, tail_bytes=8192, grace=2):
    """Run literal arguments, bounding output and cleanup on every failure path."""
    process = subprocess.Popen(argv, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                               start_new_session=True)
    previous_handlers = {}
    tail = bytearray()
    timed_out = False

    def interrupted(signum, frame):
        raise SystemExit(128 + signum)

    def read_tail():
        block = os.read(process.stdout.fileno(), 65536)
        tail.extend(block)
        if len(tail) > tail_bytes:
            del tail[:-tail_bytes]
        return bool(block)

    try:
        if threading.current_thread() is threading.main_thread():
            for sig in (signal.SIGTERM, signal.SIGINT):
                previous_handlers[sig] = signal.signal(sig, interrupted)
        os.set_blocking(process.stdout.fileno(), False)
        deadline = time.monotonic() + timeout
        with selectors.DefaultSelector() as selector:
            selector.register(process.stdout, selectors.EVENT_READ)
            while True:
                for event, _ in selector.select(0.05):
                    if not read_tail():
                        selector.unregister(event.fileobj)
                if process.poll() is not None:
                    # A hook may retain or keep writing to this pipe. Drain only
                    # immediately available data, with a bounded time budget.
                    drain_deadline = time.monotonic() + 0.05
                    while time.monotonic() < drain_deadline:
                        try:
                            if not read_tail():
                                break
                        except BlockingIOError:
                            break
                    break
                if time.monotonic() >= deadline:
                    terminate_group(process, grace)
                    timed_out = True
                    break
    except BaseException:
        # Prevent another terminal signal from interrupting child cleanup.
        for sig in previous_handlers:
            signal.signal(sig, signal.SIG_IGN)
        terminate_group(process, grace)
        raise
    finally:
        process.stdout.close()
        for sig, handler in previous_handlers.items():
            signal.signal(sig, handler)
    return ProcessResult(process.returncode, tail.decode('utf-8', errors='replace'), timed_out)
