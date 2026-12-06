# Project: streaming Sobel edge detector (Verilog, 8-bit grayscale)

## Tools
- Icarus Verilog (`iverilog`, `vvp`) on Windows, for simulation. Use a Python script
  `sw/run_sim.py` that compiles with iverilog, runs vvp, and prints PASS or FAIL.
  Do not write bash scripts; the user is on Windows (PowerShell/CMD).
- Python 3.13 with numpy and opencv, for the golden model and verification.
- Xilinx Vivado 2018.2 (old version, at `C:\Xilinx\Vivado\2018.2`), only for the
  later synthesis step. It is run as:
  `C:\Xilinx\Vivado\2018.2\bin\vivado.bat -mode batch -source scripts\build.tcl`
  Do not write `build.tcl` yet. When we get to that step, avoid newer Tcl commands
  or IP not supported in 2018.2.

## Design rules
- One pixel per clock.
- No multipliers (weight 2 is a shift).
- magnitude = |Gx| + |Gy|, saturated to 8 bits.
- Output 255 if magnitude > threshold T, else 0.
- Border pixels output 0.
- Use parameters for image width and threshold.
- Run the simulation after every RTL change and fix until it passes.

## Layout
- `rtl/` Verilog sources, `tb/` testbench and hex files, `sw/` Python (golden model, run_sim.py),
  `scripts/` Vivado scripts.

## Progress
- Step 1 (done): folders and `sw/golden_model.py` (64x64 test image hex, expected edge map hex).
- Step 2 (done): `rtl/sobel_edge.v`, `tb/tb_sobel_edge.v`, `sw/run_sim.py`. Simulation PASSES
  (2 frames, one back-to-back, one with random valid gaps). Run: `python sw/run_sim.py`.
  The core flushes WIDTH+1 cycles after the last pixel (`busy`=1, input ignored).
- No `build.tcl` yet.
