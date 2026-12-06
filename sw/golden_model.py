"""Golden model for the streaming Sobel edge detector.

Generates a 64x64 8-bit grayscale test image, computes the expected edge map
with the same rules as the RTL, and writes both as hex files (one byte per
line, row-major order).

Rules:
  Gx = (p2 + 2*p5 + p8) - (p0 + 2*p3 + p6)
  Gy = (p6 + 2*p7 + p8) - (p0 + 2*p1 + p2)
  mag = min(|Gx| + |Gy|, 255)
  out = 255 if mag > T else 0
  border pixels (first/last row and column) = 0

Window layout:   p0 p1 p2
                 p3 p4 p5
                 p6 p7 p8
"""
import os
import sys

import numpy as np

WIDTH = 64
HEIGHT = 64
THRESHOLD = 100

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "..", "tb")


def make_test_image(w=WIDTH, h=HEIGHT, seed=1):
    """Synthetic image: gradient + rectangle + circle + mild noise."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:h, 0:w]
    img = (x * 255 // (w - 1)).astype(np.int32) // 4  # soft horizontal ramp
    img[16:48, 16:40] = 200                           # bright rectangle
    circle = (x - 48) ** 2 + (y - 32) ** 2 < 8 ** 2
    img[circle] = 30                                  # dark disc
    img += rng.integers(-5, 6, size=img.shape)        # noise
    return np.clip(img, 0, 255).astype(np.uint8)


def sobel_edges(img, threshold=THRESHOLD):
    h, w = img.shape
    p = img.astype(np.int32)
    out = np.zeros((h, w), dtype=np.uint8)
    for r in range(1, h - 1):
        for c in range(1, w - 1):
            p0, p1, p2 = p[r - 1, c - 1], p[r - 1, c], p[r - 1, c + 1]
            p3, p5 = p[r, c - 1], p[r, c + 1]
            p6, p7, p8 = p[r + 1, c - 1], p[r + 1, c], p[r + 1, c + 1]
            gx = (p2 + (p5 << 1) + p8) - (p0 + (p3 << 1) + p6)
            gy = (p6 + (p7 << 1) + p8) - (p0 + (p1 << 1) + p2)
            mag = min(abs(gx) + abs(gy), 255)
            out[r, c] = 255 if mag > threshold else 0
    return out


def write_hex(path, arr):
    with open(path, "w", newline="\n") as f:
        for v in arr.flatten():
            f.write(f"{int(v):02x}\n")


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    img = make_test_image()
    exp = sobel_edges(img)
    write_hex(os.path.join(OUT_DIR, "input.hex"), img)
    write_hex(os.path.join(OUT_DIR, "expected.hex"), exp)
    n_edge = int((exp == 255).sum())
    print(f"Wrote tb/input.hex and tb/expected.hex ({WIDTH}x{HEIGHT}, T={THRESHOLD})")
    print(f"Edge pixels: {n_edge} / {exp.size}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
