#!/usr/bin/env python3
"""Genereert de Apple iOS 27 Liquid Glass app-iconen (.icon-mapjes, Icon Composer 2.0) voor Poule.

Elke accentkleur uit Weergave.swift krijgt een eigen meerlaags Liquid Glass-icoon:
  - blauw (standaard): AppIcon.icon
  - groen / turquoise / paars / roze / rood / oranje: Poule<Kleur>.icon

Opbouw voor iOS 27 / Icon Composer 2.0 (groups staan van voor naar achter):
  - Achtergrond: diep donkerblauw verloop in Display P3 (met donkere en getinte variant)
  - Laag 1 (groups[0] — Voetbal): 5 scherpe witte glazen voetbalvlakken met subtiele
    breking (refractivity), binnen-glans (specular inside) en lage doorzichtigheid
  - Laag 2 (groups[1] — Kern): donker getinte glazen middenvijfhoek in de accentkleur,
    met eigen lichtbreking en binnen-glans voor echte 3D-diepte
  - Laag 3 (groups[2] — Ring): krachtige glazen accentring rond de bal met duidelijke
    buiten-glans (specular outside), lichtbreking en gekleurde schaduwgloed
  - Laag 4 (groups[3] — Schijf): donkere bolschijf achter de vlakken en onder de ring,
    zodat de voetbal in licht, donker, helder en getint altijd scherp loskomt

Op iOS 26 vallen de iOS 27-extra's (breking en glansplaatsing) vanzelf netjes terug.

Gebruik: python3 scripts/maak-iconen.py
"""

from __future__ import annotations

import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
UIT_MAP = ROOT / "apple" / "Poule" / "Resources" / "Iconen"

# Zelfde 7 accentkleuren als Weergave.accenten, met top/onder-verloop voor de iOS 27-lichtval
# van boven en bijpassende donkere glaskern in de middenvijfhoek.
# Velden: (mapnaam, accent_id, ring_top, ring_bot, ring_dark_top, ring_dark_bot,
#          kern_top, kern_bot, kern_dark_top, kern_dark_bot)
VARIANTEN = [
    ("AppIcon",        "blauw",     "#4BA3FF", "#1872F0", "#72BCFF", "#348DFF", "#204B8C", "#0E2448", "#2A5FA8", "#132D58"),
    ("PouleGroen",     "groen",     "#3CE08E", "#16A860", "#5BEAA2", "#2BC276", "#14593B", "#0A2E20", "#1B704B", "#0E3B29"),
    ("PouleTurquoise", "turquoise", "#3CE2E8", "#12A8B2", "#62ECEF", "#29C4CE", "#125861", "#092D34", "#196F7A", "#0D3B44"),
    ("PoulePaars",     "paars",     "#A385FF", "#6F4CEB", "#BBA4FF", "#896AFF", "#3B287D", "#1D1342", "#4C3499", "#271A57"),
    ("PouleRoze",      "roze",      "#FF6FB2", "#DB3482", "#FF94C6", "#F2529D", "#6E1F49", "#380F26", "#87285B", "#491432"),
    ("PouleRood",      "rood",      "#FF6472", "#DA2C3C", "#FF8792", "#F24958", "#6E1E29", "#380F15", "#882734", "#4A141C"),
    ("PouleOranje",    "oranje",    "#FF934F", "#DF5C18", "#FFAB73", "#F47530", "#6E3416", "#381A0B", "#88431D", "#4A230F"),
]

# Gedeelde maten op het 1024x1024-doek (alle naden en tussenruimte exact 23 px).
CX, CY = 512.0, 512.0
R_BAL = 316.0
R_PENT = 108.0
R_NAAD_EIND = 228.0
NAAD_HALF = 11.5       # totale naadbreedte = 23 px
R_RING_IN = 339.0      # exact 23 px vanaf R_BAL
R_RING_UIT = 387.0     # ringdikte 48 px, binnen Apple's veilige cirkel (r=396)
R_SCHIJF = 347.0       # sluit 8 px onder de binnenrand van de ring aan


def hex_naar_p3(h: str, alpha: float = 1.0) -> str:
    h = h.lstrip("#")
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0
    return f"display-p3:{r:.5f},{g:.5f},{b:.5f},{alpha:.5f}"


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


def krimp(a, b, r):
    dx, dy = b[0] - a[0], b[1] - a[1]
    d = math.hypot(dx, dy)
    s = min(r, d * 0.35) / d
    return (a[0] + dx * s, a[1] + dy * s)


def afgerond_paneel_pad(punten, cx, cy, boog_r, afronding=13.0, boog_afronding=9.0) -> str:
    """Maakt een strak SVG-pad voor 1 voetbalvlak: 6 hoekpunten met cirkelboog en zachte afrondingen."""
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
    """5 symmetrische witte voetbalvlakken op een 1024x1024-doek (straal R=316)."""
    buiten_hoek = math.radians(56.0)
    hoeken = [math.radians(-90.0 + k * 72.0) for k in range(5)]
    paden = []

    for k in range(5):
        a_links = hoeken[k]
        a_rechts = hoeken[(k + 1) % 5]

        ul = (math.cos(a_links), math.sin(a_links))
        ur = (math.cos(a_rechts), math.sin(a_rechts))
        nl = (-ul[1], ul[0])
        nr = (ur[1], -ur[0])

        vl = (CX + R_PENT * ul[0], CY + R_PENT * ul[1])
        vr = (CX + R_PENT * ur[0], CY + R_PENT * ur[1])
        zij_dir = (vr[0] - vl[0], vr[1] - vl[1])
        zij_len = math.hypot(zij_dir[0], zij_dir[1])
        mid_a = a_links + math.radians(36.0)
        zij_norm = (math.cos(mid_a), math.sin(mid_a))
        pent_lijn_p = (vl[0] + zij_norm[0] * NAAD_HALF, vl[1] + zij_norm[1] * NAAD_HALF)
        pent_lijn_d = (zij_dir[0] / zij_len, zij_dir[1] / zij_len)

        naad_l_p = (CX + nl[0] * NAAD_HALF, CY + nl[1] * NAAD_HALF)
        naad_r_p = (CX + nr[0] * NAAD_HALF, CY + nr[1] * NAAD_HALF)

        p0 = lijn_snijpunt(pent_lijn_p, pent_lijn_d, naad_l_p, ul)
        p1 = lijn_snijpunt(pent_lijn_p, pent_lijn_d, naad_r_p, ur)

        split_l = (CX + R_NAAD_EIND * ul[0], CY + R_NAAD_EIND * ul[1])
        split_r = (CX + R_NAAD_EIND * ur[0], CY + R_NAAD_EIND * ur[1])

        d_buiten_l = (math.cos(a_links + buiten_hoek), math.sin(a_links + buiten_hoek))
        n_buiten_l = (-d_buiten_l[1], d_buiten_l[0])
        buiten_l_p = (split_l[0] + n_buiten_l[0] * NAAD_HALF, split_l[1] + n_buiten_l[1] * NAAD_HALF)

        d_buiten_r = (math.cos(a_rechts - buiten_hoek), math.sin(a_rechts - buiten_hoek))
        n_buiten_r = (d_buiten_r[1], -d_buiten_r[0])
        buiten_r_p = (split_r[0] + n_buiten_r[0] * NAAD_HALF, split_r[1] + n_buiten_r[1] * NAAD_HALF)

        p5 = lijn_snijpunt(naad_l_p, ul, buiten_l_p, d_buiten_l)
        p2 = lijn_snijpunt(naad_r_p, ur, buiten_r_p, d_buiten_r)

        p4 = cirkel_snijpunt(buiten_l_p, d_buiten_l, CX, CY, R_BAL)
        p3 = cirkel_snijpunt(buiten_r_p, d_buiten_r, CX, CY, R_BAL)

        paden.append(afgerond_paneel_pad([p1, p0, p5, p4, p3, p2], CX, CY, R_BAL, afronding=13.0, boog_afronding=9.0))

    pad_xml = "\n".join(f'  <path d="{d}" fill="#FFFFFF" />' for d in paden)
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\n'
        f"{pad_xml}\n"
        "</svg>\n"
    )


def maak_kern_svg(kleur_hex: str) -> str:
    """Afgeronde middenvijfhoek met exact dezelfde 23 px naad tot alle 5 witte vlakken."""
    # Elke zijde van de middenvijfhoek schuift NAAD_HALF naar binnen -> straal krimpt met NAAD_HALF / cos(36°).
    r_kern = R_PENT - NAAD_HALF / math.cos(math.radians(36.0))
    hoeken = [math.radians(-90.0 + k * 72.0) for k in range(5)]
    pts = [(CX + r_kern * math.cos(a), CY + r_kern * math.sin(a)) for a in hoeken]
    afronding = 12.0

    parts = []
    for i in range(5):
        prev_p = pts[(i - 1) % 5]
        cur_p = pts[i]
        next_p = pts[(i + 1) % 5]
        c_in = krimp(cur_p, prev_p, afronding)
        c_out = krimp(cur_p, next_p, afronding)
        if i == 0:
            parts.append(f"M {c_out[0]:.2f} {c_out[1]:.2f}")
        else:
            parts.append(f"L {c_in[0]:.2f} {c_in[1]:.2f}")
            parts.append(f"Q {cur_p[0]:.2f} {cur_p[1]:.2f} {c_out[0]:.2f} {c_out[1]:.2f}")
    c0_in = krimp(pts[0], pts[-1], afronding)
    c0_out = krimp(pts[0], pts[1], afronding)
    parts.append(f"L {c0_in[0]:.2f} {c0_in[1]:.2f}")
    parts.append(f"Q {pts[0][0]:.2f} {pts[0][1]:.2f} {c0_out[0]:.2f} {c0_out[1]:.2f}")
    parts.append("Z")

    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\n'
        f'  <path d="{" ".join(parts)}" fill="{kleur_hex}" />\n'
        "</svg>\n"
    )


def maak_ring_svg(kleur_hex: str) -> str:
    """Krachtige cirkelring rond de bal (r=339..387) als gesloten vectorpad (even-odd)."""
    # Even-odd ring als puur vulpad (geen stroke), zodat Apple Icon Composer 2.0 glas,
    # lichtbreking en scherpe buiten-glans exact op binnen- en buitenrand zet.
    d = (
        f"M {CX + R_RING_UIT:.1f} {CY:.1f} "
        f"A {R_RING_UIT:.1f} {R_RING_UIT:.1f} 0 1 0 {CX - R_RING_UIT:.1f} {CY:.1f} "
        f"A {R_RING_UIT:.1f} {R_RING_UIT:.1f} 0 1 0 {CX + R_RING_UIT:.1f} {CY:.1f} Z "
        f"M {CX + R_RING_IN:.1f} {CY:.1f} "
        f"A {R_RING_IN:.1f} {R_RING_IN:.1f} 0 1 1 {CX - R_RING_IN:.1f} {CY:.1f} "
        f"A {R_RING_IN:.1f} {R_RING_IN:.1f} 0 1 1 {CX + R_RING_IN:.1f} {CY:.1f} Z"
    )
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\n'
        f'  <path d="{d}" fill="{kleur_hex}" fill-rule="evenodd" />\n'
        "</svg>\n"
    )


def maak_schijf_svg() -> str:
    """Donkere bolschijf achter de voetbalvlakken (r=347), die aansluit onder de ring."""
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\n'
        f'  <circle cx="{CX:.1f}" cy="{CY:.1f}" r="{R_SCHIJF:.1f}" fill="#0D1930" />\n'
        "</svg>\n"
    )


def maak_icon_json(
    ring_top: str,
    ring_bot: str,
    ring_dark_top: str,
    ring_dark_bot: str,
    kern_top: str,
    kern_bot: str,
    kern_dark_top: str,
    kern_dark_bot: str,
) -> dict:
    """Apple Icon Composer 2.0 (Xcode 27 / iOS 27) manifest (groups: voor naar achter)."""
    return {
        "color-space-for-untagged-svg-colors": "display-p3",
        "features": [
            "refractivity",
            "specular-location",
        ],
        "fill-specializations": [
            {
                "value": {
                    "linear-gradient": [
                        hex_naar_p3("#1F3561"),
                        hex_naar_p3("#0B1529"),
                    ]
                }
            },
            {
                "appearance": "dark",
                "value": {
                    "linear-gradient": [
                        hex_naar_p3("#13203C"),
                        hex_naar_p3("#060B16"),
                    ]
                },
            },
            {
                "appearance": "tinted",
                "value": {
                    "linear-gradient": [
                        hex_naar_p3("#262D3B"),
                        hex_naar_p3("#10141C"),
                    ]
                },
            },
        ],
        "groups": [
            {
                "name": "Voetbal",
                "layers": [
                    {
                        "name": "bal",
                        "image-name": "bal.svg",
                        "glass": True,
                        "fill-specializations": [
                            {
                                "value": {
                                    "linear-gradient": [
                                        hex_naar_p3("#FFFFFF"),
                                        hex_naar_p3("#EEF3FA"),
                                    ]
                                }
                            },
                            {
                                "appearance": "dark",
                                "value": {
                                    "linear-gradient": [
                                        hex_naar_p3("#F2F6FC"),
                                        hex_naar_p3("#DCE6F5"),
                                    ]
                                },
                            },
                            {
                                "appearance": "tinted",
                                "value": {
                                    "solid": hex_naar_p3("#FFFFFF"),
                                },
                            },
                        ],
                    }
                ],
                "lighting": "individual",
                "specular": True,
                "specular-highlight-placement": "inside",
                "blur-material": 0.30,
                "refractivity": {
                    "enabled": True,
                    "strength": 0.30,
                    "depth": 0.40,
                },
                "shadow-specializations": [
                    {
                        "value": {
                            "kind": "neutral",
                            "opacity": 0.50,
                        }
                    },
                    {
                        "appearance": "dark",
                        "value": {
                            "kind": "neutral",
                            "opacity": 0.65,
                        },
                    },
                    {
                        "appearance": "tinted",
                        "value": {
                            "kind": "neutral",
                            "opacity": 0.45,
                        },
                    },
                ],
                "translucency-specializations": [
                    {
                        "value": {
                            "enabled": True,
                            "value": 0.10,
                        }
                    },
                    {
                        "appearance": "dark",
                        "value": {
                            "enabled": True,
                            "value": 0.12,
                        },
                    },
                    {
                        "appearance": "tinted",
                        "value": {
                            "enabled": True,
                            "value": 0.06,
                        },
                    },
                ],
            },
            {
                "name": "Kern",
                "layers": [
                    {
                        "name": "kern",
                        "image-name": "kern.svg",
                        "glass": True,
                        "fill-specializations": [
                            {
                                "value": {
                                    "linear-gradient": [
                                        hex_naar_p3(kern_top),
                                        hex_naar_p3(kern_bot),
                                    ]
                                }
                            },
                            {
                                "appearance": "dark",
                                "value": {
                                    "linear-gradient": [
                                        hex_naar_p3(kern_dark_top),
                                        hex_naar_p3(kern_dark_bot),
                                    ]
                                },
                            },
                            {
                                "appearance": "tinted",
                                "value": {
                                    "linear-gradient": [
                                        hex_naar_p3("#343C4A"),
                                        hex_naar_p3("#191E28"),
                                    ]
                                },
                            },
                        ],
                    }
                ],
                "lighting": "individual",
                "specular": True,
                "specular-highlight-placement": "inside",
                "blur-material": 0.35,
                "refractivity": {
                    "enabled": True,
                    "strength": 0.55,
                    "depth": 0.55,
                },
                "shadow-specializations": [
                    {
                        "value": {
                            "kind": "layer-color",
                            "opacity": 0.50,
                        }
                    },
                    {
                        "appearance": "dark",
                        "value": {
                            "kind": "layer-color",
                            "opacity": 0.62,
                        },
                    },
                    {
                        "appearance": "tinted",
                        "value": {
                            "kind": "neutral",
                            "opacity": 0.45,
                        },
                    },
                ],
                "translucency-specializations": [
                    {
                        "value": {
                            "enabled": True,
                            "value": 0.20,
                        }
                    },
                    {
                        "appearance": "dark",
                        "value": {
                            "enabled": True,
                            "value": 0.22,
                        },
                    },
                    {
                        "appearance": "tinted",
                        "value": {
                            "enabled": True,
                            "value": 0.15,
                        },
                    },
                ],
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
                                    "linear-gradient": [
                                        hex_naar_p3(ring_top),
                                        hex_naar_p3(ring_bot),
                                    ]
                                }
                            },
                            {
                                "appearance": "dark",
                                "value": {
                                    "linear-gradient": [
                                        hex_naar_p3(ring_dark_top),
                                        hex_naar_p3(ring_dark_bot),
                                    ]
                                },
                            },
                            {
                                "appearance": "tinted",
                                "value": {
                                    "linear-gradient": [
                                        hex_naar_p3("#DCE4F0"),
                                        hex_naar_p3("#9AA6B8"),
                                    ]
                                },
                            },
                        ],
                    }
                ],
                "lighting": "individual",
                "specular": True,
                "specular-highlight-placement": "outside",
                "blur-material": 0.42,
                "refractivity": {
                    "enabled": True,
                    "strength": 0.65,
                    "depth": 0.62,
                },
                "shadow-specializations": [
                    {
                        "value": {
                            "kind": "layer-color",
                            "opacity": 0.62,
                        }
                    },
                    {
                        "appearance": "dark",
                        "value": {
                            "kind": "layer-color",
                            "opacity": 0.75,
                        },
                    },
                    {
                        "appearance": "tinted",
                        "value": {
                            "kind": "neutral",
                            "opacity": 0.45,
                        },
                    },
                ],
                "translucency-specializations": [
                    {
                        "value": {
                            "enabled": True,
                            "value": 0.18,
                        }
                    },
                    {
                        "appearance": "dark",
                        "value": {
                            "enabled": True,
                            "value": 0.22,
                        },
                    },
                    {
                        "appearance": "tinted",
                        "value": {
                            "enabled": True,
                            "value": 0.18,
                        },
                    },
                ],
            },
            {
                "name": "Schijf",
                "layers": [
                    {
                        "name": "schijf",
                        "image-name": "schijf.svg",
                        "glass": True,
                        "fill-specializations": [
                            {
                                "value": {
                                    "linear-gradient": [
                                        hex_naar_p3("#13223F"),
                                        hex_naar_p3("#08101F"),
                                    ]
                                }
                            },
                            {
                                "appearance": "dark",
                                "value": {
                                    "linear-gradient": [
                                        hex_naar_p3("#0E182D"),
                                        hex_naar_p3("#050912"),
                                    ]
                                },
                            },
                            {
                                "appearance": "tinted",
                                "value": {
                                    "linear-gradient": [
                                        hex_naar_p3("#1C222D"),
                                        hex_naar_p3("#0E1218"),
                                    ]
                                },
                            },
                        ],
                    }
                ],
                "lighting": "individual",
                "specular": True,
                "specular-highlight-placement": "inside",
                "blur-material": 0.50,
                "shadow-specializations": [
                    {
                        "value": {
                            "kind": "neutral",
                            "opacity": 0.55,
                        }
                    },
                    {
                        "appearance": "dark",
                        "value": {
                            "kind": "neutral",
                            "opacity": 0.70,
                        },
                    },
                    {
                        "appearance": "tinted",
                        "value": {
                            "kind": "neutral",
                            "opacity": 0.50,
                        },
                    },
                ],
                "translucency-specializations": [
                    {
                        "value": {
                            "enabled": True,
                            "value": 0.12,
                        }
                    },
                    {
                        "appearance": "dark",
                        "value": {
                            "enabled": True,
                            "value": 0.10,
                        },
                    },
                    {
                        "appearance": "tinted",
                        "value": {
                            "enabled": True,
                            "value": 0.15,
                        },
                    },
                ],
            },
        ],
        "supported-platforms": {
            "squares": "shared",
        },
    }


def main() -> None:
    bal_svg = maak_bal_svg()
    schijf_svg = maak_schijf_svg()
    UIT_MAP.mkdir(parents=True, exist_ok=True)
    for (
        naam,
        accent_id,
        ring_top,
        ring_bot,
        ring_dark_top,
        ring_dark_bot,
        kern_top,
        kern_bot,
        kern_dark_top,
        kern_dark_bot,
    ) in VARIANTEN:
        bundle = UIT_MAP / f"{naam}.icon"
        assets = bundle / "Assets"
        assets.mkdir(parents=True, exist_ok=True)
        (assets / "bal.svg").write_text(bal_svg, encoding="utf-8")
        (assets / "kern.svg").write_text(maak_kern_svg(kern_top), encoding="utf-8")
        (assets / "ring.svg").write_text(maak_ring_svg(ring_top), encoding="utf-8")
        (assets / "schijf.svg").write_text(schijf_svg, encoding="utf-8")
        manifest = maak_icon_json(
            ring_top,
            ring_bot,
            ring_dark_top,
            ring_dark_bot,
            kern_top,
            kern_bot,
            kern_dark_top,
            kern_dark_bot,
        )
        (bundle / "icon.json").write_text(
            json.dumps(manifest, indent=2) + "\n",
            encoding="utf-8",
        )
        print(f"Gemaakt (iOS 27 / IC2): {bundle.relative_to(ROOT)} ({accent_id}: {ring_top}->{ring_bot})")


if __name__ == "__main__":
    main()
