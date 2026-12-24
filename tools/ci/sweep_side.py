# SPDX-License-Identifier: GPL-3.0-or-later
"""sweep_side.py: a machine's files loaded once by the evaluator, and many programs run on them.

A sweep asks one side of a comparison dozens of things: the whole sweep, which limit helps, at which access it stopped. Loading the side
takes seconds each time (2 to 8 of CPU), the question often less than one. So SIDE loads the files into one `ctil --eval`, which then runs
each program in a copy of itself (%WORKER-FORK, tools/btil/src/worker.c): what a program defines, stores or breaks ends with the copy, and an
error ends the copy alone, with its message.

    side = Side(ctil, prelude, files, folder, timeout)
    out, why, code = side.run(text, path, timeout)    # as a process of its own would have it: output, error, exit code
    good = side.runs([(text, path), ...], timeout)    # which of these programs run to their end; they run at the same time
    side.close()

A request goes by files in FOLDER. For the request K the evaluator waits in a copy that opens go-K, a named pipe, which waits for a
reader: SIDE writes jobs-K and opens go-K. A copy waits IDLE seconds at most, so that an evaluator whose caller was killed ends by itself.
"""
import os
import queue
import signal
import subprocess
import threading
import time
from pathlib import Path

HANGS = 'it writes nothing for'
IDLE = 600  # seconds that a loaded side waits for the next program; it is loaded again after that
SERVE = """(in-package :cl-user)
(defun sweep-serve (folder)
  (format t "; loaded~%") (finish-output)
  (let ((k 0))
    (loop
      (when (%worker-fork 1 1)
        (%worker-next IDLE)
        (close (%open (format nil "~A/go-~D" folder k) t nil nil))
        (%worker-done ""))
      (unless (eql 0 (car (first (%worker-results t)))) (return nil))
      (let* ((jobs (with-open-file (s (format nil "~A/jobs-~D" folder k)) (read-from-string (read-line s))))
             (copy (%worker-fork (length jobs) (length jobs))))
        (when copy
          (%worker-next)
          (load (nth copy jobs))
          (%worker-done ""))
        (let ((i 0))
          (dolist (r (%worker-results t))
            (with-open-file (why (format nil "~A.why" (nth i jobs)) :direction :output) (write-string (cddr r) why))
            (when (= i 0) (terpri))
            (format t "; copy ~D ~D~%" i (car r))
            (setq i (1+ i))))
        (format t "; ready~%") (finish-output))
      (setq k (1+ k)))))
(sweep-serve "FOLDER")
"""


class Side:
    """FILES loaded by the evaluator CTIL, that programs run on. A load that writes nothing for TIMEOUT seconds hangs"""
    def __init__(self, ctil, prelude, files, folder: Path, timeout):
        self.command, self.folder, self.timeout = [str(ctil), '--eval', '-P', str(prelude), *files], Path(folder), timeout
        self.lock, self.process, self.loads, self.seconds = threading.Lock(), None, 0, []

    def start(self):
        """None, or (output, error, exit code) of a side that does not load"""
        self.loads += 1
        self.here = self.folder / f'load-{self.loads}'
        self.here.mkdir(parents=True)
        self.k, self.lines = 0, queue.SimpleQueue()
        os.mkfifo(self.here / 'go-0')
        serve = self.here / 'serve.lisp'
        serve.write_text(SERVE.replace('IDLE', str(IDLE)).replace('FOLDER', str(self.here)), encoding='utf-8')
        with open(self.here / 'errors', 'wb') as errors:
            self.process = subprocess.Popen([*self.command, str(serve)], stdout=subprocess.PIPE, stderr=errors)
        threading.Thread(target=self.read, args=(self.process.stdout, self.lines), daemon=True).start()
        said = []
        while True:
            try:
                line = self.lines.get(timeout=self.timeout)
            except queue.Empty:
                self.close()
                return b''.join(said).decode('utf-8', 'replace'), f'{HANGS} {self.timeout:.0f} s', -signal.SIGKILL
            if line is None:
                return self.end(b''.join(said))
            if line == b'; loaded\n':
                return None
            said.append(line)

    @staticmethod
    def read(pipe, lines):
        for line in iter(pipe.readline, b''):
            lines.put(line)
        lines.put(None)

    def end(self, said=b''):
        """(output, error, exit code) of the evaluator, which has ended"""
        code, self.process = self.process.wait(), None
        return said.decode('utf-8', 'replace'), (self.here / 'errors').read_bytes().decode('utf-8', 'replace').strip(), code or 1

    def close(self):
        if self.process:
            self.process.kill()  # and its copies with it (worker.c: they end with it)
            self.process.wait()
            self.process = None

    def run(self, text, path, timeout):
        """(output, error, exit code) of the program TEXT, written to PATH. One that writes nothing for TIMEOUT seconds is ended, and its
        error is HANGS"""
        with self.lock:
            return self.asked([(text, path)], timeout)[0]

    def runs(self, jobs, timeout):
        """does it run to its end, of each of JOBS, (text of a program, path to write it to)"""
        with self.lock:
            answers = self.asked(jobs, timeout)
            if len(jobs) > 1 and any(why.startswith(HANGS) for _, why, _ in answers):  # which of them did not go on? each alone says it
                answers = [self.asked([job], timeout)[0] if a[1].startswith(HANGS) else a for a, job in zip(answers, jobs)]
        return [not code for _, _, code in answers]

    def asked(self, jobs, timeout):
        """(output, error, exit code) of each of JOBS; the output of several is one, mixed"""
        if self.process and self.process.poll() is not None:  # it waited too long
            self.close()
        if not self.process and (failed := self.start()):
            return [failed] * len(jobs)
        for text, path in jobs:
            path.write_text(text, encoding='utf-8')
        (self.here / f'jobs-{self.k}').write_text('(' + ' '.join(f'"{p}"' for _, p in jobs) + ')\n', encoding='utf-8')
        os.mkfifo(self.here / f'go-{self.k + 1}')
        go = os.open(self.here / f'go-{self.k}', os.O_RDONLY | os.O_NONBLOCK)
        self.k += 1
        said, codes, hangs, start = [], {}, False, time.monotonic()
        try:
            while True:
                try:
                    line = self.lines.get(timeout=timeout)
                except queue.Empty:
                    hangs = True
                    self.stop_copies()
                    continue
                if line is None:
                    return [self.end(b''.join(said))] * len(jobs)
                if line == b'; ready\n':
                    break
                if line.startswith(b'; copy '):
                    codes[int(line.split()[2])] = int(line.split()[3])
                    continue
                if not said:
                    self.seconds.append(time.monotonic() - start)
                said.append(line)
        finally:
            os.close(go)
        out = b''.join(said).decode('utf-8', 'replace').removesuffix('\n')  # SERVE's own, before the first "; copy"
        whys = [Path(f'{p}.why').read_text(encoding='utf-8', errors='replace').strip() for _, p in jobs]
        return [(out, f'{HANGS} {timeout:.0f} s' if hangs and codes[n] < 0 else why and f'ctil: {why}', codes[n]) for n, why in enumerate(whys)]

    def stop_copies(self):
        """end the copies that run now: the evaluator's children"""
        out = subprocess.run(['ps', '-A', '-o', 'pid=', '-o', 'ppid='], capture_output=True, text=True).stdout
        for pid, parent in (line.split() for line in out.splitlines() if len(line.split()) == 2):
            if int(parent) == self.process.pid:
                try:
                    os.kill(int(pid), signal.SIGKILL)
                except ProcessLookupError:
                    pass


class Sides:
    """the sides that a sweep has loaded, each by its files; as a context they are ended with it"""
    def __init__(self, ctil, prelude, timeout):
        self.ctil, self.prelude, self.timeout, self.sides, self.count = ctil, prelude, timeout, {}, 0

    def of(self, files, folder: Path):
        """the side of FILES, whose own files are in a folder in FOLDER"""
        key = tuple(files)
        if key not in self.sides:
            self.count += 1
            self.sides[key] = Side(self.ctil, self.prelude, files, folder / f'side-{self.count}', self.timeout)
        return self.sides[key]

    def slowest(self, default):
        """the most seconds after which a program wrote its first line"""
        return max((s for side in self.sides.values() for s in side.seconds), default=default)

    def close(self):
        for side in self.sides.values():
            side.close()
        self.sides = {}

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()
