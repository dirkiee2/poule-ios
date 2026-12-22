#!/usr/bin/env python3
"""Is deze schermafbeelding leeg (de app was nog niet getekend)? Afsluitcode 0 = leeg, 1 = er staat iets op.

Gebruik: scripts/leeg.py <afbeelding.png>
Verkleint de foto met sips (alleen op een Mac) en kijkt welk deel van het scherm, zonder de statusbalk, één kleur is.
"""
import os
import struct
import subprocess
import sys
import tempfile
from collections import Counter

GRENS = 0.985   # meer dan dit deel dezelfde kleur = leeg


def deel_een_kleur(bmp: bytes) -> float:
    begin, = struct.unpack_from("<I", bmp, 10)
    breed, hoog = struct.unpack_from("<ii", bmp, 18)
    bits, = struct.unpack_from("<H", bmp, 28)
    stap = bits // 8
    rij = (breed * stap + 3) // 4 * 4
    van_boven = hoog < 0
    hoog = abs(hoog)
    tel = Counter()
    for y in range(hoog):
        echt = y if van_boven else hoog - 1 - y
        if echt < hoog * 0.08:
            continue   # statusbalk
        for x in range(breed):
            p = begin + y * rij + x * stap
            tel[bytes(b // 12 for b in bmp[p:p + 3])] += 1
    return tel.most_common(1)[0][1] / sum(tel.values())


def main() -> int:
    with tempfile.TemporaryDirectory() as map_:
        klein = os.path.join(map_, "klein.bmp")
        subprocess.run(["sips", "-s", "format", "bmp", "-z", "130", "60", sys.argv[1], "--out", klein],
                       check=True, stdout=subprocess.DEVNULL)
        with open(klein, "rb") as f:
            deel = deel_een_kleur(f.read())
    print(f"{os.path.basename(sys.argv[1])}: {deel:.1%} één kleur")
    return 0 if deel > GRENS else 1


if __name__ == "__main__":
    sys.exit(main())
