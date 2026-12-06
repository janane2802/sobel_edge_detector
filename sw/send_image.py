"""Send the golden-model test image to the board over UART and check the reply.

Usage:
    python sw/send_image.py COM5
    python sw/send_image.py COM5 --pattern2 (send the second test image)
    python sw/send_image.py --list          (show available serial ports)

Sends WIDTH*HEIGHT bytes (8N1, 115200 baud), reads the same number of bytes
back, and compares them with the golden model's expected edge map. Prints
PASS or FAIL like run_sim.py. Exit code 0 on PASS.

Needs pyserial (pip install pyserial).
"""
import argparse
import sys
import threading
import time

import numpy as np

try:
    import serial
    import serial.tools.list_ports
except ImportError:
    print("FAIL: pyserial not installed (pip install pyserial)")
    sys.exit(2)

import golden_model as gm   # same directory

BAUD = 115200


def make_pattern2(w=gm.WIDTH, h=gm.HEIGHT, seed=7):
    """Second test image: diagonal stripes, a ring, a bright square, noise.

    Different shapes and a different seed than golden_model.make_test_image().
    Its expected output is computed with the same golden_model.sobel_edges().
    """
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:h, 0:w]
    img = np.where(((x + y) // 6) % 2 == 0, 60, 140).astype(np.int32)   # diagonal stripes
    r2 = (x - 20) ** 2 + (y - 40) ** 2
    img[(r2 < 14 ** 2) & (r2 >= 8 ** 2)] = 250                          # bright ring
    img[6:22, 40:58] = 10                                               # dark square
    img += rng.integers(-8, 9, size=img.shape)                          # noise
    return np.clip(img, 0, 255).astype(np.uint8)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("port", nargs="?", help="serial port, e.g. COM5")
    ap.add_argument("--list", action="store_true", help="list serial ports and exit")
    ap.add_argument("--pattern2", action="store_true",
                    help="send the second test image (stripes/ring/square) instead of the default")
    ap.add_argument("--baud", type=int, default=BAUD)
    ap.add_argument("--timeout", type=float, default=5.0,
                    help="seconds to wait for the reply after the last byte is sent")
    args = ap.parse_args()

    if args.list:
        ports = list(serial.tools.list_ports.comports())
        for p in ports:
            print(f"{p.device}: {p.description}")
        if not ports:
            print("no serial ports found")
        return 0
    if not args.port:
        ap.error("port is required, e.g. COM5 (or use --list)")

    img = make_pattern2() if args.pattern2 else gm.make_test_image()
    expected = gm.sobel_edges(img, gm.THRESHOLD).flatten()
    print(f"Image: {'pattern2' if args.pattern2 else 'default'}, "
          f"{int((expected == 255).sum())} edge pixels expected")
    tx = img.flatten().tobytes()
    n = len(tx)

    try:
        ser = serial.serial_for_url(args.port, baudrate=args.baud, bytesize=8,
                                    parity=serial.PARITY_NONE, stopbits=1, timeout=0.1)
    except serial.SerialException as e:
        print(f"FAIL: cannot open {args.port}: {e}")
        return 2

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

        deadline = time.time() + args.timeout
        while len(rx) < n and time.time() < deadline:
            time.sleep(0.01)
        time.sleep(0.2)                 # catch any extra bytes
        stop.set()
        t.join()

    got = np.frombuffer(bytes(rx[:n]), dtype=np.uint8)
    print(f"Received {len(rx)} bytes (expected {n})")

    cmp_n = len(got)
    mism = np.nonzero(got != expected[:cmp_n])[0]
    missing = n - cmp_n
    matched = cmp_n - len(mism)
    print(f"Pixels matched: {matched} / {n}")
    print(f"Pixels mismatched: {len(mism)}, missing: {missing}, extra: {max(0, len(rx) - n)}")
    for k in mism[:10]:
        print(f"  pixel {k} (row {k // gm.WIDTH} col {k % gm.WIDTH}): "
              f"got {got[k]:02x} expected {expected[k]:02x}")

    ok = len(mism) == 0 and len(rx) == n
    print("PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
