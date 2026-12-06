"""Compile with iverilog, run with vvp, print PASS or FAIL.

Usage: python sw/run_sim.py [sobel|top|sobel_p2|top_p2|all]   (default: all)
Regenerates the hex files with golden_model.py first.
"""
import os
import shutil
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
BUILD = os.path.join(ROOT, "build")
RTL = lambda *n: [os.path.join("rtl", x) for x in n]
TESTS = {
    "sobel": RTL("sobel_edge.v") + [os.path.join("tb", "tb_sobel_edge.v")],
    "sobel_p2": None,
    "top": RTL("uart_rx.v", "uart_tx.v", "byte_fifo.v", "sobel_edge.v", "top.v")
           + [os.path.join("tb", "tb_top.v")],
    "top_p2": None,
}
# pattern2 runs reuse the same compiled testbenches with different hex files
P2 = {"sobel_p2": "sobel", "top_p2": "top"}
P2_ARGS = ["+IMG=tb/input_p2.hex", "+EXP=tb/expected_p2.hex"]


def find_tool(name):
    p = shutil.which(name)
    if p:
        return p
    for d in (r"C:\iverilog\bin", r"C:\Program Files\iverilog\bin",
              r"C:\Program Files (x86)\iverilog\bin"):
        cand = os.path.join(d, name + ".exe")
        if os.path.exists(cand):
            return cand
    return None


def run_test(name, iverilog, vvp):
    print(f"=== {name} ===")
    base = P2.get(name, name)
    extra = P2_ARGS if name in P2 else []
    out = os.path.join(BUILD, f"sim_{name}.vvp")
    r = subprocess.run([iverilog, "-g2005", "-Wall", "-o", out] + TESTS[base],
                       cwd=ROOT, capture_output=True, text=True)
    print(r.stdout + r.stderr, end="")
    if r.returncode:
        print(f"FAIL ({name}): compile error")
        return False
    r = subprocess.run([vvp, out] + extra, cwd=ROOT, capture_output=True, text=True)
    print(r.stdout + r.stderr, end="")
    ok = r.returncode == 0 and "TEST PASSED" in r.stdout and "TEST FAILED" not in r.stdout
    print(f"{'PASS' if ok else 'FAIL'} ({name})")
    return ok


def main():
    which = sys.argv[1] if len(sys.argv) > 1 else "all"
    names = list(TESTS) if which == "all" else [which]
    if any(n not in TESTS for n in names):
        print("usage: run_sim.py [sobel|top|sobel_p2|top_p2|all]")
        return 2
    iverilog, vvp = find_tool("iverilog"), find_tool("vvp")
    if not iverilog or not vvp:
        print("FAIL: iverilog/vvp not found")
        return 2
    os.makedirs(BUILD, exist_ok=True)

    r = subprocess.run([sys.executable, os.path.join("sw", "golden_model.py")], cwd=ROOT)
    if r.returncode:
        print("FAIL: golden model failed")
        return 1

    r = subprocess.run([sys.executable, os.path.join("sw", "gen_pattern2.py")], cwd=ROOT)
    if r.returncode:
        print("FAIL: pattern2 generation failed")
        return 1

    results = [run_test(n, iverilog, vvp) for n in names]
    ok = all(results)
    print("PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
