"""Write the pattern2 test image and its expected edge map as hex files
(tb/input_p2.hex, tb/expected_p2.hex) for the simulation testbenches.
The default files from golden_model.py are not touched."""
import os
import sys

import golden_model as gm
import send_image as si


def main():
    img = si.make_pattern2()
    exp = gm.sobel_edges(img, gm.THRESHOLD)
    gm.write_hex(os.path.join(gm.OUT_DIR, "input_p2.hex"), img)
    gm.write_hex(os.path.join(gm.OUT_DIR, "expected_p2.hex"), exp)
    print(f"Wrote tb/input_p2.hex and tb/expected_p2.hex (edge pixels: {int((exp == 255).sum())} / {exp.size})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
