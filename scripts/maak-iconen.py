#!/usr/bin/env python3
"""Genereert de Apple iOS 26 Liquid Glass app-iconen (.icon-mapjes) voor Poule.

Elke accentkleur uit Weergave.swift krijgt een eigen Liquid Glass-icoon:
  - blauw (standaard): AppIcon.icon
  - groen / turquoise / paars / roze / rood / oranje: Poule<Kleur>.icon

De opbouw volgt Apple Icon Composer (groups staan van voor naar achter):
  - Achtergrond: diep donkerblauw verloop (met donkere variant)
  - Achterste laag (groups[1]): glazen accentring met gekleurde schaduwgloed
  - Voorste laag  (groups[0]): 5 witte glazen voetbalvlakken (zwevend boven de ring)

Gebruik: python3 scripts/maak-iconen.py
"""

from __future__ import annotations

import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
UIT_MAP = ROOT / "apple" / "Poule" / "Resources" / "Iconen"

# Zelfde 7 accentkleuren als Weergave.accenten, iets opgelicht zodat ze op
# het diepe donkerblauw ook als glasring krachtig stralen.
VARIANTEN = [
    ("AppIcon",        "blauw",     "#2B86FF", "#5AA9FF"),
    ("PouleGroen",     "groen",     "#24C475", "#3DD68C"),
    ("PouleTurquoise", "turquoise", "#1EC6CE", "#3DD6DE"),
    ("PoulePaars",     "paars",     "#8866FF", "#A58BFF"),
    ("PouleRoze",      "roze",      "#F04D9A", "#FF7EB8"),
    ("PouleRood",      "rood",      "#EE4454", "#FF6B78"),
    ("PouleOranje",    "oranje",    "#F07128", "#FF8A4C"),
]


def hex_naar_srgb(h: str, alpha: float = 1.0) -> str:
    h = h.lstrip("#")
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0
    return f"srgb:{r:.5f},{g:.5f},{b:.5f},{alpha:.5f}"


def lijn_snijpunt(p1, d1, p2, d2):
    """Snijpunt van twee lijnen p1 + t*d1 en p2 + u*d2."""
    det = d1[0] * d2[1] - d1[1] * d2[0]
    dx = p2[0] - p1[0]
    dy = p2[1] - p1[1]
    t = (dx * d2[1] - dy * d2[0]) / det
    return (p1[0] + t * d1[0], p1[1] + t * d1[1])


def cirkel_snijpunt(p, d, cx, cy, r):
    """Snijpunt van straal p + t*d (t > 0) met cirkel (cx, cy, r)."""
    ox, oy = p[0] - cx, p[1] - cy
    a = d[0] * d[0] + d[1] * d[1]
    b = 2 * (ox * d[0] + oy * d[1])
    c = ox * ox + oy * oy - r * r
    disc = math.sqrt(max(0.0, b * b - 4 * a * c))
    t = (-b + disc) / (2 * a)
    return (p[0] + t * d[0], p[1] + t * d[1])


def schuif(p, v, dist):
    l = math.hypot(v[0], v[1])
    return (p[0] + v[0] / l * dist, p[1] + v[1] / l * dist)


def afgerond_paneel_pad(punten, cx, cy, boog_r, afronding=11.0, boog_afronding=8.0) -> str:
    """Maakt een strak SVG-pad voor 1 voetbalvlak: 6 hoekpunten met cirkelboog en zachte afrondingen."""
    def krimp(a, b, r):
        dx, dy = b[0] - a[0], b[1] - a[1]
        d = math.hypot(dx, dy)
        s = min(r, d * 0.35) / d
        return (a[0] + dx * s, a[1] + dy * s)

    def schuif_langs_boog(p, delta_hoek):
        a = math.atan2(p[1] - cy, p[0] - cx) + delta_hoek
        return (cx + boog_r * math.cos(a), cy + boog_r * math.sin(a))

    p0, p1, p2, p3, p4, p5 = punten
    c0_in, c0_out = krimp(p0, p5, afronding), krimp(p0, p1, afronding)
    c1_in, c1_out = krimp(p1, p0, afronding), krimp(p1, p2, afronding)
    c2_in, c2_out = krimp(p2, p1, afronding), krimp(p2, p3, afronding)
    c5_in, c5_out = krimp(p5, p4, afronding), krimp(p5, p0, afronding)

    # Zachte afronding ook op de twee buitenhoeken p3 en p4 waar rechte zijde op de cirkelboog aansluit.
    d_boog = boog_afronding / boog_r
    c3_in = krimp(p3, p2, boog_afronding)
    c3_out = schuif_langs_boog(p3, +d_boog)   # met de klok mee langs de boog
    c4_in = schuif_langs_boog(p4, -d_boog)    # net vóór p4 langs de boog
    c4_out = krimp(p4, p5, boog_afronding)

    parts = [
        f"M {c0_out[0]:.2f} {c0_out[1]:.2f}",
        f"L {c1_in[0]:.2f} {c1_in[1]:.2f}",
        f"Q {p1[0]:.2f} {p1[1]:.2f} {c1_out[0]:.2f} {c1_out[1]:.2f}",
        f"L {c2_in[0]:.2f} {c2_in[1]:.2f}",
        f"Q {p2[0]:.2f} {p2[1]:.2f} {c2_out[0]:.2f} {c2_out[1]:.2f}",
        f"L {c3_in[0]:.2f} {c3_in[1]:.2f}",
        f"Q {p3[0]:.2f} {p3[1]:.2f} {c3_out[0]:.2f} {c3_out[1]:.2f}",
        f"A {boog_r:.2f} {boog_r:.2f} 0 0 1 {c4_in[0]:.2f} {c4_in[1]:.2f}",
        f"Q {p4[0]:.2f} {p4[1]:.2f} {c4_out[0]:.2f} {c4_out[1]:.2f}",
        f"L {c5_in[0]:.2f} {c5_in[1]:.2f}",
        f"Q {p5[0]:.2f} {p5[1]:.2f} {c5_out[0]:.2f} {c5_out[1]:.2f}",
        f"L {c0_in[0]:.2f} {c0_in[1]:.2f}",
        f"Q {p0[0]:.2f} {p0[1]:.2f} {c0_out[0]:.2f} {c0_out[1]:.2f}",
        "Z",
    ]
    return " ".join(parts)


def maak_bal_svg() -> str:
    """5 symmetrische witte voetbalvlakken op een 1024x1024-doek (straal R=310)."""
    cx, cy = 512.0, 512.0
    r_bal = 310.0
    r_pent = 110.0        # hoekpunten van de middenvijfhoek (punt omhoog)
    r_naad_eind = 224.0   # waar de 5 naden splitsen in de buitenste vijfhoeken
    naad_half = 12.0      # halve breedte van een naad (totaal 24 px)
    buiten_hoek = math.radians(56.0)  # openingshoek van de buitenste vijfhoek-inkeping

    hoeken = [math.radians(-90.0 + k * 72.0) for k in range(5)]
    paden = []

    for k in range(5):
        a_links = hoeken[k]
        a_rechts = hoeken[(k + 1) % 5]

        # Richtingsvectoren van de twee naden (links = tegen de klok, rechts = met de klok)
        ul = (math.cos(a_links), math.sin(a_links))
        ur = (math.cos(a_rechts), math.sin(a_rechts))
        # Normalen die naar binnen het paneel wijzen
        nl = (-ul[1], ul[0])     # +90° (met de klok mee vanaf a_links -> in het paneel)
        nr = (ur[1], -ur[0])     # -90° (tegen de klok in vanaf a_rechts -> in het paneel)

        # Zijde van de middenvijfhoek tussen vertex k en vertex k+1, verschoven met naad_half naar buiten
        vl = (cx + r_pent * ul[0], cy + r_pent * ul[1])
        vr = (cx + r_pent * ur[0], cy + r_pent * ur[1])
        zij_dir = (vr[0] - vl[0], vr[1] - vl[1])
        zij_len = math.hypot(zij_dir[0], zij_dir[1])
        # Buitennormaal van de vijfhoekzijde (wijst van middelpunt af)
        mid_a = a_links + math.radians(36.0)
        zij_norm = (math.cos(mid_a), math.sin(mid_a))
        pent_lijn_p = (vl[0] + zij_norm[0] * naad_half, vl[1] + zij_norm[1] * naad_half)
        pent_lijn_d = (zij_dir[0] / zij_len, zij_dir[1] / zij_len)

        # Naadlijnen verschoven naar binnen het paneel
        naad_l_p = (cx + nl[0] * naad_half, cy + nl[1] * naad_half)
        naad_r_p = (cx + nr[0] * naad_half, cy + nr[1] * naad_half)

        # Binnenhoeken P0 (links) en P1 (rechts)
        p0 = lijn_snijpunt(pent_lijn_p, pent_lijn_d, naad_l_p, ul)
        p1 = lijn_snijpunt(pent_lijn_p, pent_lijn_d, naad_r_p, ur)

        # Buitenvijfhoek-kanten vanaf het splitsingspunt op r_naad_eind
        split_l = (cx + r_naad_eind * ul[0], cy + r_naad_eind * ul[1])
        split_r = (cx + r_naad_eind * ur[0], cy + r_naad_eind * ur[1])

        # Richting van de zijde van de linkse buitenvijfhoek (naar binnen het paneel toe, +buiten_hoek)
        d_buiten_l = (math.cos(a_links + buiten_hoek), math.sin(a_links + buiten_hoek))
        # Normaal naar binnen het paneel (met de klok mee vanaf d_buiten_l -> rechtsom? Controleer via hoek)
        # Buitenvijfhoek ligt aan de kant van a_links, dus naar binnen het paneel = +90° op d_buiten_l
        n_buiten_l = (-d_buiten_l[1], d_buiten_l[0])
        buiten_l_p = (split_l[0] + n_buiten_l[0] * naad_half, split_l[1] + n_buiten_l[1] * naad_half)

        # Zelfde voor de rechtse buitenvijfhoek (-buiten_hoek)
        d_buiten_r = (math.cos(a_rechts - buiten_hoek), math.sin(a_rechts - buiten_hoek))
        n_buiten_r = (d_buiten_r[1], -d_buiten_r[0])
        buiten_r_p = (split_r[0] + n_buiten_r[0] * naad_half, split_r[1] + n_buiten_r[1] * naad_half)

        # Snijpunten met de twee naadlijnen -> P5 (links) en P2 (rechts)
        p5 = lijn_snijpunt(naad_l_p, ul, buiten_l_p, d_buiten_l)
        p2 = lijn_snijpunt(naad_r_p, ur, buiten_r_p, d_buiten_r)

        # Snijpunten met de buitencirkel -> P4 (links) en P3 (rechts)
        p4 = cirkel_snijpunt(buiten_l_p, d_buiten_l, cx, cy, r_bal)
        p3 = cirkel_snijpunt(buiten_r_p, d_buiten_r, cx, cy, r_bal)

        # Let op volgorde langs de rand met de klok mee:
        # p0 (links-binnen) -> p5 (links-naad) -> p4 (links-cirkel) -> BOOG -> p3 (rechts-cirkel) -> p2 (rechts-naad) -> p1 (rechts-binnen)
        # Draai naar [p1, p0, p5, p4, p3, p2] zodat boog p4 -> p3 met de klok mee (sweep=1) loopt!
        paden.append(afgerond_paneel_pad([p1, p0, p5, p4, p3, p2], cx, cy, r_bal, afronding=11.0, boog_afronding=8.0))

    pad_xml = "\n".join(f'  <path d="{d}" fill="#FFFFFF" />' for d in paden)
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\n'
        f"{pad_xml}\n"
        "</svg>\n"
    )


def maak_ring_svg(kleur_hex: str) -> str:
    """Strakke cirkelring rond de bal (r=338..376) als gesloten vectorpad (even-odd)."""
    # Even-odd ring als puur vulpad (geen stroke), zodat Apple Icon Composer glas en
    # lichtranden (specular) exact op zowel de binnen- als buitenrand van de ring zet.
    cx, cy = 512.0, 512.0
    r_uit = 376.0
    r_in = 338.0
    d = (
        f"M {cx + r_uit:.1f} {cy:.1f} "
        f"A {r_uit:.1f} {r_uit:.1f} 0 1 0 {cx - r_uit:.1f} {cy:.1f} "
        f"A {r_uit:.1f} {r_uit:.1f} 0 1 0 {cx + r_uit:.1f} {cy:.1f} Z "
        f"M {cx + r_in:.1f} {cy:.1f} "
        f"A {r_in:.1f} {r_in:.1f} 0 1 1 {cx - r_in:.1f} {cy:.1f} "
        f"A {r_in:.1f} {r_in:.1f} 0 1 1 {cx + r_in:.1f} {cy:.1f} Z"
    )
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\n'
        f'  <path d="{d}" fill="{kleur_hex}" fill-rule="evenodd" />\n'
        "</svg>\n"
    )


def maak_icon_json(ring_kleur: str, donker_ring_kleur: str) -> dict:
    """Apple Icon Composer manifest (groups: voor naar achter)."""
    return {
        "fill": {
            "linear-gradient": [
                hex_naar_srgb("#1B2D52"),
                hex_naar_srgb("#0D182E"),
            ]
        },
        "fill-specializations": [
            {
                "appearance": "dark",
                "value": {
                    "linear-gradient": [
                        hex_naar_srgb("#121D36"),
                        hex_naar_srgb("#070C17"),
                    ]
                },
            }
        ],
        "groups": [
            {
                "name": "Voetbal",
                "layers": [
                    {
                        "name": "bal",
                        "image-name": "bal.svg",
                        "glass": True,
                    }
                ],
                "lighting": "individual",
                "specular": True,
                "shadow": {
                    "kind": "neutral",
                    "opacity": 0.45,
                },
                "translucency": {
                    "enabled": True,
                    "value": 0.28,
                },
            },
            {
                "name": "Ring",
                "layers": [
                    {
                        "name": "ring",
                        "image-name": "ring.svg",
                        "glass": True,
                        "fill-specializations": [
                            {
                                "value": {
                                    "solid": hex_naar_srgb(ring_kleur),
                                }
                            },
                            {
                                "appearance": "dark",
                                "value": {
                                    "solid": hex_naar_srgb(donker_ring_kleur),
                                }
                            },
                        ],
                    }
                ],
                "lighting": "individual",
                "specular": True,
                "shadow": {
                    "kind": "layer-color",
                    "opacity": 0.60,
                },
                "translucency": {
                    "enabled": True,
                    "value": 0.35,
                },
            },
        ],
        "supported-platforms": {
            "squares": "shared",
        },
    }


def main() -> None:
    bal_svg = maak_bal_svg()
    UIT_MAP.mkdir(parents=True, exist_ok=True)
    for naam, accent_id, kleur, donker_kleur in VARIANTEN:
        bundle = UIT_MAP / f"{naam}.icon"
        assets = bundle / "Assets"
        assets.mkdir(parents=True, exist_ok=True)
        (assets / "bal.svg").write_text(bal_svg, encoding="utf-8")
        (assets / "ring.svg").write_text(maak_ring_svg(kleur), encoding="utf-8")
        manifest = maak_icon_json(kleur, donker_kleur)
        (bundle / "icon.json").write_text(
            json.dumps(manifest, indent=2) + "\n",
            encoding="utf-8",
        )
        print(f"Gemaakt: {bundle.relative_to(ROOT)} ({accent_id}: {kleur})")


if __name__ == "__main__":
    main()
