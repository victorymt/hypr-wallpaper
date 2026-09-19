"""Regression tests for actual child lifetime and supervisor cleanup."""
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

from backend.process_runner import run_supervised


class ProcessRunnerTest(unittest.TestCase):
    def test_escalates_when_sigterm_is_ignored(self):
        code = "import signal,time; signal.signal(signal.SIGTERM, signal.SIG_IGN); print('ready',flush=True); time.sleep(30)"
        start = time.monotonic()
        result = run_supervised([sys.executable, '-c', code], timeout=0.3, grace=0.1)
        self.assertTrue(result.timed_out)
        self.assertEqual(result.exit_code, -signal.SIGKILL)
        self.assertIn('ready', result.diagnostic)
        self.assertLess(time.monotonic() - start, 2)

    def test_exception_reaps_child_and_restores_signal_handlers(self):
        handlers = {sig: signal.getsignal(sig) for sig in (signal.SIGTERM, signal.SIGINT)}
        original = subprocess.Popen
        children = []

        def spawn(*args, **kwargs):
            process = original(*args, **kwargs)
            children.append(process)
            return process

        with patch('backend.process_runner.subprocess.Popen', side_effect=spawn):
            with patch('backend.process_runner.selectors.DefaultSelector', side_effect=RuntimeError('injected failure')):
                with self.assertRaisesRegex(RuntimeError, 'injected'):
                    run_supervised([sys.executable, '-c', 'import time; time.sleep(30)'])
        self.assertIsNotNone(children[0].poll())
        self.assertTrue(children[0].stdout.closed)
        self.assertEqual(handlers, {sig: signal.getsignal(sig) for sig in handlers})

    def test_external_interrupt_terminates_process_group(self):
        with tempfile.TemporaryDirectory() as directory:
            pidfile = Path(directory) / 'child.pid'
            marker = Path(directory) / 'orphan-ran'
            child = ("import os,time; from pathlib import Path; "
                     f"Path({str(pidfile)!r}).write_text(str(os.getpid())); "
                     f"time.sleep(0.8); Path({str(marker)!r}).touch(); time.sleep(30)")
            parent = f"import subprocess,sys,time; subprocess.Popen([sys.executable,'-c',{child!r}]); time.sleep(30)"
            supervisor = ("from backend.process_runner import run_supervised; import sys; "
                          f"run_supervised([sys.executable,'-c',{parent!r}])")
            process = subprocess.Popen([sys.executable, '-c', supervisor])
            try:
                deadline = time.monotonic() + 5
                while not pidfile.exists() and time.monotonic() < deadline:
                    time.sleep(0.02)
                self.assertTrue(pidfile.exists(), 'child started')
                process.send_signal(signal.SIGTERM)
                self.assertEqual(process.wait(timeout=4), 128 + signal.SIGTERM)
                time.sleep(1)
                self.assertFalse(marker.exists(), 'grandchild must not survive supervisor interruption')
                pid = int(pidfile.read_text())
                stat = Path(f'/proc/{pid}/stat')
                if stat.exists():
                    self.assertEqual(stat.read_text().split(') ')[1][0], 'Z')
            finally:
                if process.poll() is None:
                    process.kill()
                    process.wait()

    def test_normal_completion_restores_handlers(self):
        before = signal.getsignal(signal.SIGTERM)
        result = run_supervised([sys.executable, '-c', "print('done')"])
        self.assertEqual(result.exit_code, 0)
        self.assertEqual(result.diagnostic.strip(), 'done')
        self.assertFalse(result.timed_out)
        self.assertEqual(signal.getsignal(signal.SIGTERM), before)


if __name__ == '__main__':
    unittest.main()
