"""Rendu Blender du district de Hautepierre tel que Mission01District le construit avec les modèles.

Reprend les règles de placement du code Luau (maisons du plan, muraille, tours, bannières, porte,
beffroi, ponts, marché, vie des rues) pour vérifier la carte et en tirer des aperçus.
Appelé par build_decor.py avec --district <dossier>.
"""

from __future__ import annotations

import math
import os
import re

import bpy
from mathutils import Euler, Vector

import showcase as sc

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LAYOUT = os.path.join(ROOT, "src", "server", "Scenarios", "Mission01DistrictLayout.luau")

CX, R, H, T = -123.5, 617.5, 100.0, 30.0
MAIN_FACE = -490.0
MAIN_BACK = MAIN_FACE - 38
GATE_W, GATE_H = 40.0, 62.0
CANAL = (-335.0, -305.0)
BELFRY = (-125.0, -128.0)
WATCHTOWER = (487.0, 109.0, -118.0)

FLOWERS = [(206, 64, 78), (232, 120, 150), (240, 196, 70), (214, 96, 44), (170, 90, 190), (245, 240, 230)]
BANNERS = [(140, 28, 32), (34, 64, 120), (140, 28, 32), (46, 92, 60)]
CANVAS = [(196, 72, 58), (230, 206, 150), (70, 110, 150), (120, 150, 80)]


# Repère Roblox réduit aux lacets : (x, y, z, lacet).
def cf(x, y, z, yaw=0.0):
    return (x, y, z, yaw)


def mul(a, dx=0.0, dy=0.0, dz=0.0, dyaw=0.0):
    x, y, z, yaw = a
    c, s = math.cos(yaw), math.sin(yaw)
    return (x + dx * c + dz * s, y + dy, z - dx * s + dz * c, yaw + dyaw)


def put(by_name, name, frame, stretch=(1, 1, 1), colors=None, skip=()):
    x, y, z, yaw = frame
    sc.place(by_name, name, (x, -z, y), yaw, (stretch[0], stretch[2], stretch[1]), colors, skip)


def layout():
    text = open(LAYOUT, encoding="utf-8").read()
    return [[float(v) for v in m.group(1).split(",")] for m in re.finditer(r"\{ (-?[0-9][^}]*) \}", text)]


def lerp(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def houses(by_name, rows):
    for h in rows:
        floors = max(1, min(4, int(h[5])))
        storeys = max(floors, 2)
        wide = h[3] >= 15.5
        name = f"Maison_{storeys}E_{'Large' if wide else 'Etroite'}"
        W = 20.0 if wide else 12.0
        plaster = sc.PLASTER[int(h[7])]
        roof = sc.ROOF[int(h[8])]
        hsh = int(math.floor(abs(h[0] * 7.13 + h[1] * 3.71)))
        skip = []
        if h[10] != 1:
            skip.append("Cheminee")
        if h[11] != 1:
            skip.append("Lucarne")
        if hsh % 3 != 0:
            skip.append("Lanterne")
        if not ((hsh % 5 < 2) if wide else (hsh % 7 == 0)):
            skip.append("Enseigne")
        if not (floors >= 3 and hsh % 4 == 1):
            skip.append("Oriel")
        colors = {
            "Enduit": plaster,
            "EnduitBas": lerp(plaster, (140, 128, 115), 0.18),
            "Toit": roof,
            "Bois": sc.TIMBER[int(h[9])],
            "Volet": sc.SHUTTER[int(h[7] + h[8] + h[9]) % len(sc.SHUTTER)],
            "Fleurs": FLOWERS[hsh % len(FLOWERS)],
        }
        put(by_name, name, cf(h[0], 0, h[1], math.radians(h[2])), (h[3] / W, floors / storeys, h[4] / 18.0), colors, skip)


def walls(by_name):
    reach = math.acos(max(-1, min(1, (MAIN_FACE - 12 - CX) / R)))
    gate_half = math.asin((GATE_W / 2 + 2) / R)
    mid = R + T / 2
    count = math.ceil((reach - gate_half) * mid / 34)
    step = (reach - gate_half) / count
    for sign in (-1, 1):
        for i in range(count):
            a = sign * (gate_half + i * step + step / 2)
            base = cf(CX + math.cos(a) * mid, 0, math.sin(a) * mid, -(a + math.pi / 2))
            length = 2 * (R + T) * math.sin(step / 2) + 1.5
            tower = i > 0 and i % 4 == 0
            buttress = i > 0 and i % 2 == 0 and not tower
            put(by_name, "Rempart_Contrefort" if buttress else "Rempart_Troncon", base, (length / 34, 1, 1))
            if tower:
                put(by_name, "Tour_Rempart", mul(base, -length / 2))
            elif i % 4 == 2:
                put(by_name, "Banniere", mul(base, 0, H - 6, T / 2 + 1.5, math.pi), colors={"Toile": BANNERS[(i // 4) % 4]})
            if i % 2 == 1:
                put(by_name, "Canon", mul(base, 0, H + 0.4, -3))
    gate = cf(CX + mid, 0, 0, -math.pi / 2)
    put(by_name, "Porte_Arche", mul(gate, 0, GATE_H + 1), (1, 1, 1))
    x = (MAIN_FACE + MAIN_BACK) / 2
    depth = MAIN_FACE - MAIN_BACK
    gh = GATE_W / 2 + 2
    for sign in (-1, 1):
        z, i = gh, 0
        while z < 1150:
            length = min(50, 1150 - z)
            center = sign * (z + length / 2)
            base = cf(x, 0, center, -math.pi / 2)
            buttress = i % 2 == 0 and z > gh + 4
            put(by_name, "Rempart_Contrefort" if buttress else "Rempart_Troncon", mul(base, dyaw=math.pi),
                (length / 34, 1, depth / 30))
            if abs(center) < 520 and i % 2 == 1:
                put(by_name, "Banniere", mul(base, 0, H - 6, -depth / 2 - 1.5), colors={"Toile": BANNERS[(i // 2) % 4]})
            if abs(center) >= 520 and i % 2 == 1:
                put(by_name, "Canon", mul(base, 0, H + 0.4, 0))
            z += length
            i += 1
    put(by_name, "Porte_Arche", cf(x, GATE_H + 1, 0, -math.pi / 2), (1, 1, depth / 30))
    put(by_name, "TourDeGuet", cf(WATCHTOWER[0] + 3, 0, WATCHTOWER[2], -math.pi / 2))


def landmarks(by_name):
    put(by_name, "Beffroi", cf(BELFRY[0], 0, BELFRY[1]))
    x0, x1 = CANAL
    cx = (x0 + x1) / 2
    for b in [0.0] + [s * math.sqrt(max(0, r * r - (cx - CX) ** 2)) for r in (250, 468) for s in (1, -1)]:
        wide = b == 0
        put(by_name, "Pont_Large" if wide else "Pont_Petit", cf(cx, 0, b), (1, 1, (56 if wide else 14) / (56 if wide else 14)))
    for i in range(6):
        put(by_name, "Etal", cf(30 + i * 24, 0, 92), colors={"Toile": CANVAS[i % 4], "Fruits": (200 + (i * 37) % 40, 90 + (i * 53) % 110, 50)})
    put(by_name, "Fontaine", cf(-80, 0, 70))


class Grid:
    def __init__(self, rows):
        self.cells: dict[tuple[int, int], list] = {}
        for h in rows:
            self.add(h[0], h[1], math.radians(h[2]), h[3] + 1.4, h[4] + 1.4)
        self.add(BELFRY[0], BELFRY[1], 0, 30, 30)
        self.add(-80, 70, 0, 20, 20)
        self.add(90, 92, 0, 132, 10)
        self.add((CANAL[0] + CANAL[1]) / 2, 0, 0, CANAL[1] - CANAL[0] + 4, 2 * R)

    def add(self, x, z, yaw, w, d):
        r = math.hypot(w, d) / 2 + 4
        for cx in range(math.floor((x - r) / 40), math.floor((x + r) / 40) + 1):
            for cz in range(math.floor((z - r) / 40), math.floor((z + r) / 40) + 1):
                self.cells.setdefault((cx, cz), []).append((x, z, yaw, w, d))

    def free(self, x, z, margin, avenue=False):
        if (x - CX) ** 2 + z * z > (R - 14) ** 2 or x < MAIN_FACE + 14 or (abs(z) < 31 and not avenue):
            return False
        for fx, fz, yaw, w, d in self.cells.get((math.floor(x / 40), math.floor(z / 40)), []):
            dx, dz = x - fx, z - fz
            c, s = math.cos(yaw), math.sin(yaw)
            if abs(dx * c - dz * s) < w / 2 + margin and abs(dx * s + dz * c) < d / 2 + margin:
                return False
        return True


def street_props(by_name, rows):
    grid = Grid(rows)
    x0, x1 = CANAL
    x = MAIN_FACE + 40
    while x < CX + R - 40:
        if x < x0 - 14 or x > x1 + 14:
            for sz in (-1, 1):
                if grid.free(x, sz * 26.5, 0.6, True):
                    put(by_name, "Lanterne_Rue", cf(x, 0, sz * 26.5, 0 if sz > 0 else math.pi))
        x += 38
    for ring in (250, 468):
        steps = math.floor(2 * math.pi * ring / 46)
        for k in range(steps):
            a = 2 * math.pi * k / steps
            for r in (ring + 6, ring - 6):
                px, pz = CX + math.cos(a) * r, math.sin(a) * r
                if grid.free(px, pz, 1.2):
                    tx, tz = CX + math.cos(a) * ring, math.sin(a) * ring
                    put(by_name, "Lanterne_Rue", cf(px, 0, pz, math.atan2(-(tx - px), -(tz - pz))))
                    break
    for h in rows:
        hsh = int(math.floor(abs(h[0] * 5.31 + h[1] * 9.17)))
        name = "Tonneaux" if hsh % 9 == 0 else "Caisses" if hsh % 9 == 4 else "Charrette" if hsh % 47 == 7 else None
        if not name:
            continue
        depth = 5.5 if name == "Charrette" else 2.6
        spot = mul(cf(h[0], 0, h[1], math.radians(h[2])), h[3] / 2 - 2.2, 0, -(h[4] / 2 + depth))
        if grid.free(spot[0], spot[2], 2.5 if name == "Charrette" else 1.0):
            put(by_name, name, mul(spot, dyaw=math.pi / 2 if name == "Charrette" else 0))
    for sx, sz in ((-185, -72), (-185, 72), (25, 46), (165, 46)):
        if grid.free(sx, sz, 2):
            put(by_name, "Puits" if sx < 0 else "Charrette", cf(sx, 0, sz, sx * 0.01))
    cx = (x0 + x1) / 2
    reach = math.sqrt(R * R - (cx - CX) ** 2) - 30
    z = -reach
    while z < reach:
        for tx in (x0 - 7, x1 + 7):
            near = any(abs(abs(z) - math.sqrt(max(0, r * r - (cx - CX) ** 2))) < 16 for r in (250, 468))
            if not near and grid.free(tx, z, 3):
                k = (13 + int(abs(z)) % 4) * 1.25 / 14
                put(by_name, "Arbre_Feuillu", cf(tx, 0, z, z * 0.13), (k, k, k), {"Feuillage": (76 + int(abs(z)) % 24, 112, 58)})
        z += 26


def ground():
    me = bpy.data.meshes.new("Sol")
    segs = 96
    verts = [(CX, 0, 0.0)] + [(CX + math.cos(2 * math.pi * k / segs) * (R + T), -math.sin(2 * math.pi * k / segs) * (R + T), 0.0)
                               for k in range(segs)]
    faces = [(0, k + 1, (k + 1) % segs + 1) for k in range(segs)]
    me.from_pydata(verts, [], faces)
    o = bpy.data.objects.new("Pavés", me)
    me.materials.append(sc._material("Paves", (150, 138, 118), name="Paves"))
    sc._coll.objects.link(o)
    sc.ground(6000, -0.6, (104, 124, 80), "Herbe")
    x0, x1 = CANAL
    water = bpy.data.meshes.new("Canal")
    reach = math.sqrt(R * R - ((x0 + x1) / 2 - CX) ** 2) - 4
    water.from_pydata([(x0, -reach, 0.15), (x1, -reach, 0.15), (x1, reach, 0.15), (x0, reach, 0.15)], [], [(0, 1, 2, 3)])
    wo = bpy.data.objects.new("Canal", water)
    water.materials.append(sc._material("Eau", (64, 104, 112), name="EauCanal"))
    sc._coll.objects.link(wo)
    av = bpy.data.meshes.new("Avenue")
    av.from_pydata([(MAIN_FACE, -28, 0.08), (CX + R, -28, 0.08), (CX + R, 28, 0.08), (MAIN_FACE, 28, 0.08)], [], [(0, 1, 2, 3)])
    ao = bpy.data.objects.new("Avenue", av)
    av.materials.append(sc._material("Avenue", (168, 158, 140), name="Avenue"))
    sc._coll.objects.link(ao)


def render_district(by_name, out_dir):
    scene = bpy.context.scene
    sc.fresh(scene, "District")
    rows = layout()
    ground()
    houses(by_name, rows)
    walls(by_name)
    landmarks(by_name)
    street_props(by_name, rows)
    print("  district :", len(sc._coll.objects), "objets")
    # Vue aérienne depuis le sud-est, au-dessus de la porte de l'Est.
    sc.camera(scene, (720, 520, 330), (-40, 0, 0), lens=30)
    sc.render(scene, os.path.join(out_dir, "apercu-district.png"))
    # Dans l'avenue, à hauteur d'homme, vers la porte intérieure et le beffroi.
    sc.camera(scene, (120, 9, 7), (-260, -2, 40), lens=26)
    sc.render(scene, os.path.join(out_dir, "apercu-avenue.png"))
    # Au-dessus des toits, vers la muraille en arc et ses tours.
    sc.camera(scene, (-60, 130, 75), (330, 420, 60), lens=28)
    sc.render(scene, os.path.join(out_dir, "apercu-toits.png"))
