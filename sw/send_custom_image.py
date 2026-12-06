"""Send a real image (jpg/png/...) through the board and compare with the golden model.

Usage:
    python sw/send_custom_image.py photo.jpg COM4
    python sw/send_custom_image.py photo.jpg COM4 --outdir results

Steps: load image -> grayscale -> resize to 64x64 -> send 4096 bytes over UART
(8N1, 115200) -> read 4096 bytes back -> compare with golden_model.sobel_edges()
at the project threshold (T=100). Prints matched/mismatched counts and PASS/FAIL
(exit code 0 on PASS), and saves for a visual check:
    input.png          resized grayscale input
    board_output.png   edge map returned by the board
    golden_output.png  edge map from the software golden model
    comparison.png     the three side by side (with 4x scaling)

Needs pyserial and opencv-python.
"""
import argparse
import os
import sys
import threading
import time

import numpy as np

try:
    import cv2
except ImportError:
    print("FAIL: opencv not installed (pip install opencv-python)")
    sys.exit(2)
try:
    import serial
except ImportError:
    print("FAIL: pyserial not installed (pip install pyserial)")
    sys.exit(2)

import golden_model as gm   # same directory

BAUD = 115200
SCALE = 4                    # upscaling for comparison.png only


def load_image(path):
    """Load any image file as 8-bit grayscale resized to WIDTH x HEIGHT."""
    # imdecode handles non-ASCII Windows paths that cv2.imread can't
    data = np.fromfile(path, dtype=np.uint8)
    img = cv2.imdecode(data, cv2.IMREAD_GRAYSCALE) if data.size else None
    if img is None:
        raise ValueError(f"cannot read image: {path}")
    print(f"Loaded {path}: {img.shape[1]}x{img.shape[0]}")
    # note: stretches to 64x64 (aspect ratio is not preserved)
    return cv2.resize(img, (gm.WIDTH, gm.HEIGHT), interpolation=cv2.INTER_AREA)


def board_roundtrip(port, tx, baud, timeout):
    """Send tx bytes, return bytes received (up to timeout s after the last byte)."""
    n = len(tx)
    ser = serial.serial_for_url(port, baudrate=baud, bytesize=8,
                                parity=serial.PARITY_NONE, stopbits=1, timeout=0.1)
    rx = bytearray()
    stop = threading.Event()

    def reader():
        while not stop.is_set():
            chunk = ser.read(256)
            if chunk:
                rx.extend(chunk)

    with ser:
        ser.reset_input_buffer()
        t = threading.Thread(target=reader, daemon=True)
        t.start()
        t0 = time.time()
        for i in range(0, n, 64):
            ser.write(tx[i:i + 64])
        ser.flush()
        print(f"Sent {n} bytes in {time.time() - t0:.2f} s, waiting for reply...")
        deadline = time.time() + timeout
        while len(rx) < n and time.time() < deadline:
            time.sleep(0.01)
        time.sleep(0.2)          # catch any extra bytes
        stop.set()
        t.join()
    return bytes(rx)


def save_png(path, arr):
    ok, buf = cv2.imencode(".png", arr)
    if not ok:
        raise RuntimeError(f"PNG encode failed for {path}")
    buf.tofile(path)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("image", help="input image file (jpg, png, ...)")
    ap.add_argument("port", help="serial port, e.g. COM4")
    ap.add_argument("--outdir", default=".", help="where to write the PNGs (default: current dir)")
    ap.add_argument("--baud", type=int, default=BAUD)
    ap.add_argument("--timeout", type=float, default=5.0,
                    help="seconds to wait for the reply after the last byte is sent")
    args = ap.parse_args()

    try:
        img = load_image(args.image)
    except ValueError as e:
        print(f"FAIL: {e}")
        return 2

    golden = gm.sobel_edges(img, gm.THRESHOLD)          # 64x64 uint8, 0/255
    expected = golden.flatten()
    n = expected.size
    print(f"Resized to {gm.WIDTH}x{gm.HEIGHT}, T={gm.THRESHOLD}; "
          f"{int((expected == 255).sum())} edge pixels expected")

    try:
        rx = board_roundtrip(args.port, img.flatten().tobytes(), args.baud, args.timeout)
    except serial.SerialException as e:
        print(f"FAIL: cannot use {args.port}: {e}")
        return 2

    print(f"Received {len(rx)} bytes (expected {n})")
    got = np.frombuffer(rx[:n], dtype=np.uint8)
    mism = np.nonzero(got != expected[:len(got)])[0]
    matched = len(got) - len(mism)
    print(f"Pixels matched: {matched} / {n}")
    print(f"Pixels mismatched: {len(mism)}, missing: {n - len(got)}, extra: {max(0, len(rx) - n)}")
    for k in mism[:10]:
        print(f"  pixel {k} (row {k // gm.WIDTH} col {k % gm.WIDTH}): "
              f"got {got[k]:02x} expected {expected[k]:02x}")

    # ---- images for visual check ----
    board = np.zeros(n, dtype=np.uint8)                  # missing pixels shown black
    board[:len(got)] = got
    board = board.reshape(gm.HEIGHT, gm.WIDTH)

    os.makedirs(args.outdir, exist_ok=True)
    save_png(os.path.join(args.outdir, "input.png"), img)
    save_png(os.path.join(args.outdir, "board_output.png"), board)
    save_png(os.path.join(args.outdir, "golden_output.png"), golden)

    def big(a):
        return cv2.resize(a, None, fx=SCALE, fy=SCALE, interpolation=cv2.INTER_NEAREST)
    gap = np.full((gm.HEIGHT * SCALE, 8), 128, dtype=np.uint8)
    save_png(os.path.join(args.outdir, "comparison.png"),
             np.hstack([big(img), gap, big(board), gap, big(golden)]))
    print(f"Saved input.png, board_output.png, golden_output.png, comparison.png in "
          f"{os.path.abspath(args.outdir)}")

    ok = len(mism) == 0 and len(rx) == n
    print("PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
