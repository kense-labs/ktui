"""Compare two builds of peak_benchmark.k in alternating order on Windows."""
import argparse
import ctypes
from ctypes import wintypes
from pathlib import Path
import statistics
import subprocess
import sys


class ProcessMemoryCounters(ctypes.Structure):
    _fields_ = [("cb", wintypes.DWORD), ("page_fault_count", wintypes.DWORD)] + [
        (name, ctypes.c_size_t) for name in (
            "peak_working_set", "working_set", "peak_paged_pool", "paged_pool",
            "peak_nonpaged_pool", "nonpaged_pool", "commit", "peak_commit",
        )
    ]


def measure(executable, memory_info):
    with subprocess.Popen([str(executable.resolve())], stdout=subprocess.PIPE,
                          encoding="utf-8") as process:
        try:
            stdout, _ = process.communicate(timeout=90)
        except subprocess.TimeoutExpired:
            process.kill()
            process.communicate()
            raise
        if process.returncode:
            raise subprocess.CalledProcessError(process.returncode, process.args)
        # Keep the child handle alive until both peak counters have been read.
        counters = ProcessMemoryCounters()
        counters.cb = ctypes.sizeof(counters)
        if not memory_info(wintypes.HANDLE(int(process._handle)), ctypes.byref(counters), counters.cb):
            raise ctypes.WinError(ctypes.get_last_error())
    result = {}
    for line in stdout.splitlines():
        label, value = line.split(" ns/split=")
        if label in result or int(value) <= 0:
            raise ValueError(f"invalid measurement {line!r}")
        result[label + " (ns)"] = int(value)
    if len(result) != 17:
        raise ValueError(f"expected 17 splits, got {len(result)}")
    result["peak working set (bytes)"] = counters.peak_working_set
    result["peak commit (bytes)"] = counters.peak_commit
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    args = parser.parse_args()
    if sys.platform != "win32":
        parser.error("run this comparison on Windows")
    memory_info = ctypes.WinDLL("psapi", use_last_error=True).GetProcessMemoryInfo
    memory_info.argtypes = [wintypes.HANDLE, ctypes.POINTER(ProcessMemoryCounters), wintypes.DWORD]
    memory_info.restype = wintypes.BOOL
    samples = [[], []]
    for iteration in range(8):
        for index in ((0, 1) if iteration % 2 == 0 else (1, 0)):
            result = measure((args.before, args.after)[index], memory_info)
            if samples[0] and result.keys() != samples[0][0].keys():
                raise ValueError("benchmark cases or checked widths differ between runs")
            samples[index].append(result)
    print("case\tbefore\tafter\tchange")
    for key in samples[0][0]:
        old, new = (statistics.median(row[key] for row in group) for group in samples)
        print(f"{key}\t{old}\t{new}\t{new/old-1:+.1%}")


if __name__ == "__main__":
    main()
