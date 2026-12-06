# Streaming Sobel Edge Detector (Cmod A7)

A Verilog Sobel edge detector for 8-bit grayscale images, built for the
Digilent **Cmod A7** (Artix-7). Pixels stream through one per clock, with a
UART host interface so you can send an image from a PC and get the edge map back.

![input, board output, golden model output](comparison.png)

*Left to right: resized grayscale input, edge map returned by the board, edge map from the Python golden model.*

## What it does

- **Streaming core** (`rtl/sobel_edge.v`): one pixel per clock, two line buffers and a
  3x3 window, no multipliers (the weight 2 is a shift).
  `magnitude = min(|Gx| + |Gy|, 255)`; output is **255 if magnitude > T, else 0**;
  border pixels output 0. `WIDTH`, `HEIGHT` and `THRESH` are parameters
  (defaults 64, 64, 100). Latency is `WIDTH + 4` clocks. After the last pixel of a
  frame the core flushes for `WIDTH + 1` cycles (`busy` = 1).
- **UART layer**: `uart_rx.v` and `uart_tx.v` (8N1, 12 MHz clock, 115200 baud by default),
  `byte_fifo.v` (absorbs the end-of-frame burst, since the core emits its last row faster
  than the UART can send it), and `top.v`, which joins them.
- **Protocol**: send `WIDTH*HEIGHT` raw bytes (64x64 = 4096, raster order). The board
  returns 4096 bytes (0 or 255) in the same order. Wait for the full reply before sending
  the next frame.
- **LEDs**: `led[0]` is a 1 Hz heartbeat; `led[1]` lights for 0.5 s after a full frame
  has been sent back.
- **Reset**: BTN0 (active high).

## Repository layout

| Path | Contents |
|---|---|
| `rtl/` | `sobel_edge.v`, `uart_rx.v`, `uart_tx.v`, `byte_fifo.v`, `top.v` |
| `tb/` | testbenches (`tb_sobel_edge.v`, `tb_top.v`) and hex test vectors |
| `sw/` | `golden_model.py`, `run_sim.py`, `send_image.py`, `send_custom_image.py`, `gen_pattern2.py` |
| `constraints/` | `sobel_edge.xdc` (Cmod A7 pins and clock) |
| `scripts/` | `build.tcl` (Vivado 2018.2 batch build) |
| `reports/` | utilization and timing reports and the bitstream `top.bit` |
| `results/` | hardware test logs and images (input, board output, golden output) |

## Requirements

- Icarus Verilog (`iverilog`, `vvp`) for simulation
- Python 3 with `numpy`, `opencv-python` and `pyserial`
- Xilinx Vivado 2018.2 for the build (the script uses only Tcl available in 2018.2)
- Developed on Windows; there are no shell scripts, only Python and Tcl

## Run the simulation

```
python sw/run_sim.py            # all four tests
python sw/run_sim.py sobel      # core only (default image)
python sw/run_sim.py top        # full UART path (default image, ~50 s)
python sw/run_sim.py sobel_p2   # core, second test image
python sw/run_sim.py top_p2     # full UART path, second test image
```

The script regenerates the hex vectors with `sw/golden_model.py` (a 64x64 synthetic
image and its expected edge map computed with the same rules as the RTL), compiles
with iverilog, runs vvp, and prints `PASS` or `FAIL`. `tb_top.v` drives real serial
timing into `top`, checks all 4096 returned bytes against the golden output, and
also checks the LEDs.

## Build and program

Build (synthesis, implementation, reports and bitstream):

```
C:\Xilinx\Vivado\2018.2\bin\vivado.bat -mode batch -source scripts\build.tcl
```

This writes `reports/utilization_*.rpt`, `reports/timing_*.rpt` and `reports/top.bit`.
The target part is `xc7a35tcpg236-1` (Cmod A7-35T). For the 15T board, change `$part`
in `scripts/build.tcl` to `xc7a15tcpg236-1`.

Program the board (Vivado Hardware Manager):

1. Plug in the Cmod A7 over USB.
2. Open Vivado 2018.2, then **Open Hardware Manager**, **Open Target**, **Auto Connect**.
3. **Program Device**, and choose `reports/top.bit`.
4. Press **BTN0** once to reset. The heartbeat LED (`led[0]`) should blink at about 1 Hz.

(`build.tcl` does not program the board; there is no programming script in this repo.)

## Test on hardware

Find the board's COM port (`python sw/send_image.py --list`), then:

```
python sw/send_image.py COM4                 # default test image
python sw/send_image.py COM4 --pattern2      # second test image
python sw/send_custom_image.py photo.jpg COM4   # any jpg/png
```

- `send_image.py` sends a 64x64 synthetic image, reads 4096 bytes back, and compares them
  with the golden model (matched/mismatched counts and `PASS`/`FAIL`).
- `send_custom_image.py` converts any image to grayscale, resizes it to 64x64 (stretching,
  not preserving aspect ratio), sends it, and compares the reply with the golden model
  (T=100). It saves `input.png`, `board_output.png`, `golden_output.png` and
  `comparison.png` for a visual check.

## Results

**Simulation:** all four tests pass (core and full UART path, two images each).

**Timing** (Vivado 2018.2, `xc7a35tcpg236-1`, 12 MHz clock, `reports/timing_impl.rpt`):
all constraints met.

| Check | Slack |
|---|---|
| Setup (WNS) | **+71.945 ns** |
| Hold (WHS) | +0.146 ns |
| Pulse width (WPWS) | +41.166 ns |

The core was also checked separately at 100 MHz: before one pipeline stage was added
it missed by 0.665 ns, and with the stage in it met timing with +1.157 ns. At 12 MHz there is
a large margin.

**Utilization** (`reports/utilization_impl.rpt`, implemented design):

| Resource | Used | Available |
|---|---|---|
| Slice LUTs | 1266 | 20800 (6.09%) |
| Slice registers | 1567 | 41600 (3.77%) |
| Block RAM | 0 | 50 |
| DSP | 0 | 90 |
| Bonded IOB | 6 | 106 |

The line buffers and FIFO are built from flip-flops, not block RAM, which is fine at
64 pixels wide.

**Hardware** (Cmod A7-35T programmed with `reports/top.bit`, UART 115200 8N1, T=100):
all six tests pass, with every pixel matching the golden model (4096 / 4096 each,
24576 / 24576 overall). Logs and images are in [`results/`](results/).

| # | Test | Result | Pixels matched |
|---|---|---|---|
| 1 | Real photo (1366x735 resized to 64x64) | PASS | 4096 / 4096 |
| 2 | `concentric_circles.png` | PASS | 4096 / 4096 |
| 3 | `shapes.png` | PASS | 4096 / 4096 |
| 4 | `checkerboard.png` | PASS | 4096 / 4096 |
| 5 | Synthetic default image (`send_image.py`) | PASS | 4096 / 4096 |
| 6 | Synthetic pattern 2 (`send_image.py --pattern2`) | PASS | 4096 / 4096 |

`results/test_log.txt` has the full log and summary. Each real-image test has its own
folder (`results/photo/`, `results/concentric_circles/`, `results/shapes/`,
`results/checkerboard/`) with `log.txt`, `input.png`, `board_output.png`,
`golden_output.png` and `comparison.png`.

Throughput is limited by the UART: a 4096-pixel frame takes about 0.36 s each way.

## Notes

- The UART pin names follow Digilent's master XDC: `uart_txd_in` (J17) is the FPGA input
  and `uart_rxd_out` (J18) is the FPGA output.
- The LED pins (A17, C16) are assumed active high.
- The image size is fixed at synthesis time by `WIDTH` and `HEIGHT`; the Python scripts
  use 64x64 to match.
