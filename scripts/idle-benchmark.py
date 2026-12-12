"""Pass Zuno's PID and any WebKit helper PIDs observed at launch, in that order."""
import math
import statistics
import subprocess
import sys
import time

pids = [str(int(p)) for p in sys.argv[1:]]
if not pids:
    raise SystemExit("Usage: python3 scripts/idle-benchmark.py ZUNO_PID [WEBKIT_PID ...]")
samples = []
for index in range(30):
    if index:
        time.sleep(1)
    output = subprocess.check_output(["ps", "-p", ",".join(pids), "-o", "pid=,%cpu=,rss=,comm="], text=True)
    rows = {row.split()[0]: row.split(maxsplit=3)[1:] for row in output.splitlines()}
    if set(rows) != set(pids) or not rows[pids[0]][2].endswith("/Zuno.app/Contents/MacOS/Zuno"):
        raise SystemExit("Process set changed")
    if not all("com.apple.WebKit." in rows[pid][2] for pid in pids[1:]):
        raise SystemExit("Unexpected helper")
    samples.append([(float(rows[pid][0]), float(rows[pid][1])/1024) for pid in pids])
print("30 ps readings at one-second intervals. Helpers supplied:", len(pids)-1)
for group, size in [("main", 1), ("combined", len(pids))]:
    for metric, col in [("CPU %", 0), ("RSS MiB", 1)]:
        ordered = sorted(sum(row[col] for row in sample[:size]) for sample in samples)
        print(group, metric, "median %.2f p95 %.2f max %.2f" %
              (statistics.median(ordered), ordered[math.ceil(len(ordered)*0.95)-1], ordered[-1]))
