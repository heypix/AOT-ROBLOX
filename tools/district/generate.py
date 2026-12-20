"""Génère le plan du district de Hautepierre (mission 01) : maisons, rues, places.

Usage (depuis la racine du dépôt) :
    python tools/district/generate.py            # écrit le module Luau
    python tools/district/generate.py --preview  # écrit aussi tools/district/apercu.png (Pillow)

Le plan est déterministe (graine fixe). Les positions sont en studs, relatives au centre du sol du
secteur « Rempart » (+X = est, porte extérieure ; -X = ouest, muraille principale), comme Mission01Data.
Les points de la mission (avenue, marché, patrouille, convoi, boss…) sont gardés libres ou bâtis exprès.
La géométrie des murailles est reprise dans Mission01Data.DISTRICT : garder les deux fichiers d'accord.
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "src" / "server" / "Scenarios" / "Mission01DistrictLayout.luau"
PREVIEW = Path(__file__).resolve().parent / "apercu.png"

SEED = 812

# Géométrie (identique à Mission01Data.DISTRICT) ---------------------------------------------
CX = -123.5  # centre du demi-cercle (z = 0)
R = 617.5  # rayon de la face intérieure de la muraille en arc
MAIN_X = -490.0  # face de la muraille principale côté district
WALL_MARGIN = 10.0

# Rues et places à garder libres -------------------------------------------------------------
# (x1, z1, x2, z2, demi-largeur)
STREETS = [
    (-490, 0, 520, 0, 28),  # grande avenue est-ouest (convoi, figurants, porte à porte)
    (40, -62, 300, -62, 9),  # rue des Halles
    (175, 75, 440, 75, 9),  # rue du Marché
    (20, 100, 20, 320, 8),  # rue Haute (sud)
    (380, -28, 380, -270, 8),  # rue des Tanneurs (nord)
    (440, 28, 440, 120, 7),
    (-125, -95, -125, -560, 8),  # rue de la Tour (nord)
    (-125, 95, -125, 560, 8),  # rue des Moulins (sud)
]
# Rues en anneau autour du centre : (rayon, demi-largeur)
RINGS = [(250, 7), (468, 7)]
# Rues rayonnantes : angles en degrés (0 = est, -90 = nord), du rayon 120 au mur
RADIALS = [-150, -120, -90, -60, -35, 35, 60, 90, 120, 150]
RADIAL_HALF = 6
# Rectangles libres : (x1, z1, x2, z2)
SQUARES = [
    (-205, -98, -45, 98),  # grand-place (rassemblement, maison en feu)
    (10, 26, 178, 102),  # place du Marché (caméras de l'intro, enfants)
    (210, -76, 294, -26),  # placette des Tanneurs
    (420, -40, 494, 40),  # parvis de la porte de l'Est
    (-490, -40, -440, 40),  # parvis de la porte intérieure
]
# Cercles libres : (x, z, rayon)
CIRCLES = [
    (300, -330, 46),  # terrain du titan anormal
    (-125, -128, 24),  # tour du beffroi
]
# Canal nord-sud (eau entre deux quais), ponts sur l'avenue et les anneaux
CANAL = (-335.0, -305.0)
CANAL_CLEAR = 6.0

# Maisons imposées sous les points de patrouille (toits) : (x, z, largeur, profondeur, étages, lacet°)
ANCHORS = [
    (100, -82, 22, 20, 3, 0),
    (232, -104, 22, 22, 3, 0),
    (345, -165, 22, 22, 3, -20),
    (420, -155, 24, 20, 3, -15),
]

DETAIL_ZONES = [  # zones jouées de près : maisons détaillées (colombages, fenêtres, cheminées)
    (-60, -270, 494, 170),
]


def dist_seg(px, pz, x1, z1, x2, z2):
    dx, dz = x2 - x1, z2 - z1
    L = dx * dx + dz * dz
    t = 0 if L == 0 else max(0, min(1, ((px - x1) * dx + (pz - z1) * dz) / L))
    qx, qz = x1 + t * dx, z1 + t * dz
    return math.hypot(px - qx, pz - qz)


def free(px, pz, margin=1.5):
    r = math.hypot(px - CX, pz)
    if r > R - WALL_MARGIN or px < MAIN_X + WALL_MARGIN:
        return False
    for x1, z1, x2, z2, h in STREETS:
        if dist_seg(px, pz, x1, z1, x2, z2) < h + margin:
            return False
    for rr, h in RINGS:
        if abs(r - rr) < h + margin:
            return False
    if r > 120:
        a = math.degrees(math.atan2(pz, px - CX))
        for ang in RADIALS:
            d = (a - ang + 180) % 360 - 180
            if abs(math.radians(d)) * r < RADIAL_HALF + margin and abs(d) < 30:
                return False
    for x1, z1, x2, z2 in SQUARES:
        if x1 - margin < px < x2 + margin and z1 - margin < pz < z2 + margin:
            return False
    for x, z, rad in CIRCLES:
        if math.hypot(px - x, pz - z) < rad + margin:
            return False
    if CANAL[0] - CANAL_CLEAR - margin < px < CANAL[1] + CANAL_CLEAR + margin:
        return False
    return True


def corners(x, z, w, d, yaw):
    c, s = math.cos(yaw), math.sin(yaw)
    pts = []
    for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        lx, lz = sx * w / 2, sz * d / 2
        # même convention que CFrame.Angles(0, yaw, 0) : x' = x cos + z sin ; z' = -x sin + z cos
        pts.append((x + lx * c + lz * s, z - lx * s + lz * c))
    return pts


def perimeter(x, z, w, d, yaw, step=4.0):
    cs = corners(x, z, w, d, yaw)
    out = [(x, z)]
    for i in range(4):
        ax, az = cs[i]
        bx, bz = cs[(i + 1) % 4]
        n = max(1, int(math.hypot(bx - ax, bz - az) / step))
        for k in range(n):
            out.append((ax + (bx - ax) * k / n, az + (bz - az) * k / n))
    return out


def overlaps(a, b):
    pa, pb = corners(*a), corners(*b)
    for poly in (pa, pb):
        for i in range(4):
            ax, az = poly[i]
            bx, bz = poly[(i + 1) % 4]
            nx, nz = -(bz - az), bx - ax
            pa_ = [nx * px + nz * pz for px, pz in pa]
            pb_ = [nx * px + nz * pz for px, pz in pb]
            if max(pa_) < min(pb_) or max(pb_) < min(pa_):
                return False
    return True


def in_detail(x, z):
    return any(x1 <= x <= x2 and z1 <= z <= z2 for x1, z1, x2, z2 in DETAIL_ZONES)


def main():
    rng = random.Random(SEED)
    houses = []
    grid: dict[tuple[int, int], list[int]] = {}
    CELL = 40

    def add(h):
        houses.append(h)
        x, z = h["x"], h["z"]
        grid.setdefault((int(x // CELL), int(z // CELL)), []).append(len(houses) - 1)

    def collides(rect, gap=1.2):
        x, z, w, d, yaw = rect
        gx, gz = int(x // CELL), int(z // CELL)
        test = (x, z, w + gap * 2, d + gap * 2, yaw)
        for i in range(gx - 1, gx + 2):
            for j in range(gz - 1, gz + 2):
                for idx in grid.get((i, j), []):
                    o = houses[idx]
                    if overlaps(test, (o["x"], o["z"], o["w"], o["d"], o["yaw"])):
                        return True
        return False

    for x, z, w, d, floors, yaw in ANCHORS:
        add(dict(x=x, z=z, w=w, d=d, floors=floors, yaw=math.radians(yaw), detail=1, anchor=1))

    def try_add(px, pz, w, d, yaw):
        rect = (px, pz, w, d, yaw)
        if all(free(qx, qz) for qx, qz in perimeter(*rect)) and not collides(rect):
            detail = 1 if in_detail(px, pz) else 0
            floors = rng.choices([2, 3, 4], weights=[40, 45, 15])[0]
            add(dict(x=px, z=pz, w=w, d=d, floors=floors, yaw=yaw, detail=detail, anchor=0))
            return True
        return False

    # 1. Façades alignées le long de l'avenue (des deux côtés).
    for side in (-1, 1):
        x = MAIN_X + 12
        while x < 470:
            w = rng.uniform(12, 19)
            d = rng.uniform(15, 20)
            if try_add(x + w / 2, side * (28 + 1.5 + d / 2), w, d, 0.0):
                x += w + rng.choice([1.2, 1.2, 1.2, 4.5])
            else:
                x += 3

    # 2. Rangées concentriques autour du centre (le plan en éventail d'un district de muraille).
    rr = 40.0
    while rr < R - WALL_MARGIN:
        d = rng.uniform(15, 20)
        rc = rr + d / 2
        circumference = 2 * math.pi * rc
        s0 = rng.uniform(0, 20)
        s = s0
        while s < circumference + s0 - 10:
            w = rng.uniform(11, 19)
            a = (s + w / 2) / rc
            px, pz = CX + math.cos(a) * rc, math.sin(a) * rc
            yaw = -(a + math.pi / 2) + math.radians(rng.uniform(-1.5, 1.5))
            placed = try_add(px, pz, w, d, yaw)
            if not placed and w > 13:
                placed = try_add(px, pz, w * 0.7, d, yaw)
                w = w * 0.7 if placed else w
            s += (w if placed else 4) + (rng.choice([1.2, 1.2, 1.2, 1.2, 5]) if placed else 0)
        # une ruelle de service toutes les deux rangées, sinon dos à dos
        rr += d + (rng.uniform(5, 7) if rng.random() < 0.5 else 1.4)

    for h in houses:
        h["plaster"] = rng.randrange(6)
        h["roof"] = rng.randrange(6)
        h["timber"] = rng.randrange(3)
        h["chimney"] = 1 if rng.random() < 0.6 else 0
        h["dormer"] = 1 if h["detail"] and rng.random() < 0.45 else 0

    lines = [
        "--!strict",
        "-- FICHIER GÉNÉRÉ par tools/district/generate.py : ne pas modifier à la main, relancer le script.",
        "-- Une maison par ligne : { x, z, lacet (degrés), largeur, profondeur, étages,",
        "--   détaillée (0/1), enduit, toit, bois, cheminée (0/1), lucarne (0/1) }",
        f"-- {len(houses)} maisons, graine {SEED}.",
        "",
        "return {",
    ]
    for h in houses:
        vals = [
            round(h["x"], 1),
            round(h["z"], 1),
            round(math.degrees(h["yaw"]), 1),
            round(h["w"], 1),
            round(h["d"], 1),
            h["floors"],
            h["detail"],
            h["plaster"],
            h["roof"],
            h["timber"],
            h["chimney"],
            h["dormer"],
        ]
        lines.append("\t{ " + ", ".join(str(v) for v in vals) + " },")
    lines.append("}")
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    detailed = sum(h["detail"] for h in houses)
    print(f"{len(houses)} maisons ({detailed} détaillées) -> {OUT.relative_to(ROOT)}")

    if "--preview" in sys.argv:
        preview(houses)


def preview(houses):
    from PIL import Image, ImageDraw

    S = 0.8
    W, H = int(1900 * S), int(1500 * S)
    ox, oz = 650, 750

    def P(x, z):
        return ((x + ox) * S, (z + oz) * S)

    img = Image.new("RGB", (W, H), (96, 120, 78))
    d = ImageDraw.Draw(img)
    # sol du district
    d.ellipse([P(CX - R, -R), P(CX + R, R)], fill=(150, 138, 118))
    d.rectangle([P(-1100, -900), P(MAIN_X, 900)], fill=(96, 120, 78))
    d.rectangle([P(-1020, -350), P(-500, 350)], fill=(150, 142, 128))
    # canal
    zc = math.sqrt(R * R - (CANAL[0] - CX) ** 2)
    d.rectangle([P(CANAL[0], -zc), P(CANAL[1], zc)], fill=(70, 110, 118))
    # murailles
    for k in range(0, 360):
        a = math.radians(k)
        x, z = CX + math.cos(a) * (R + 15), math.sin(a) * (R + 15)
        if x > MAIN_X - 20:
            d.ellipse([P(x - 15, z - 15), P(x + 15, z + 15)], fill=(205, 200, 188))
    d.rectangle([P(-528, -1100), P(-490, 1100)], fill=(205, 200, 188))
    roofs = [(168, 78, 50), (184, 92, 58), (150, 70, 46), (196, 110, 70), (140, 84, 60), (176, 100, 72)]
    for h in houses:
        pts = [P(*c) for c in corners(h["x"], h["z"], h["w"], h["d"], h["yaw"])]
        d.polygon(pts, fill=roofs[h["roof"]], outline=(90, 50, 36) if not h["anchor"] else (255, 255, 0))
    # points de mission
    marks = {
        "départ": (-40, 0),
        "convoi": (190, 0),
        "Ines": (260, 70),
        "boss": (300, -330),
        "maison en feu": (-150, -55),
        "tour de guet": (487, -118),
        "barricade": (120, -60),
    }
    for name, (x, z) in marks.items():
        cx, cz = P(x, z)
        d.ellipse([cx - 5, cz - 5, cx + 5, cz + 5], fill=(30, 140, 255))
        d.text((cx + 7, cz - 6), name, fill=(255, 255, 255))
    for x, z, *_ in ANCHORS:
        cx, cz = P(x, z)
        d.ellipse([cx - 4, cz - 4, cx + 4, cz + 4], fill=(255, 40, 40))
    cx, cz = P(-125, -128)
    d.rectangle([cx - 10, cz - 10, cx + 10, cz + 10], fill=(230, 225, 210))
    img.save(PREVIEW)
    print(f"aperçu -> {PREVIEW.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
