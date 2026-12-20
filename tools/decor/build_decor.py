"""Modèles du district de Hautepierre (mission 01), générés dans Blender.

Usage (Blender 4.2+ en arrière-plan, depuis la racine du dépôt) :
    blender -b --factory-startup -P tools/decor/build_decor.py -- \
        --fbx "<dossier FBX>" --manifest src/server/Scenarios/Mission01DecorManifest.luau \
        [--renders "<dossier aperçus>"] [--blend "<fichier .blend>"]

Chaque modèle est exporté en un FBX (un objet = une MeshPart dans Studio). Les objets s'appellent
« Groupe_Rôle » : le rôle (Enduit, Toit, Bois…) donne la matière et la couleur Roblox, le groupe
permet d'ôter une option (Cheminee, Lucarne). « Repere_Avant » marque l'avant du modèle.

Repère Blender : 1 unité = 1 stud, Z en haut, l'avant (rue, extérieur de la muraille) vers +Y.
Dans Roblox : X = x, Y = z, Z = -y (l'avant regarde -Z, comme le reste du code de la mission).
Le manifeste Luau donne, pour chaque objet, son centre et sa taille en studs dans le repère Roblox :
Mission01Decor s'en sert pour poser et étirer les MeshParts, quelle que soit l'échelle d'import.

Style : ville fortifiée d'inspiration germanique (pans de bois, tuiles, muraille à contreforts).
"""

from __future__ import annotations

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

# Arguments ------------------------------------------------------------------------------------

ARGS = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []


def arg(name: str, default: str | None = None) -> str | None:
    if name in ARGS:
        return ARGS[ARGS.index(name) + 1]
    return default


FBX_DIR = arg("--fbx")
MANIFEST = arg("--manifest")
RENDERS = arg("--renders")
BLEND = arg("--blend")

# Rôles : couleur d'aperçu (la couleur réelle est choisie dans Roblox) -------------------------

ROLE_COLORS = {
    "Enduit": (236, 224, 198),
    "EnduitBas": (205, 192, 168),
    "Pierre": (214, 206, 188),
    "PierreSombre": (150, 144, 132),
    "Brique": (128, 86, 66),
    "Bois": (74, 52, 38),
    "Porte": (96, 62, 40),
    "Volet": (62, 96, 84),
    "Vitre": (42, 52, 62),
    "Toit": (168, 78, 50),
    "Faitage": (120, 56, 38),
    "Fleurs": (196, 70, 84),
    "Toile": (196, 72, 58),
    "Toile2": (232, 218, 186),
    "Fruits": (222, 128, 48),
    "Muraille": (198, 194, 184),
    "MurSombre": (166, 162, 152),
    "Ardoise": (96, 100, 108),
    "Fer": (58, 60, 64),
    "Laiton": (176, 140, 64),
    "Ombre": (22, 22, 26),
    "Cadran": (240, 236, 220),
    "Blason": (128, 36, 36),
    "Eau": (64, 104, 112),
    "Feuillage": (84, 116, 60),
    "Aiguilles": (48, 82, 52),
    "Ecorce": (86, 62, 44),
    "Avant": (255, 0, 255),
}


def srgb(c):
    def lin(v):
        v /= 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4

    return (lin(c[0]), lin(c[1]), lin(c[2]), 1.0)


MATERIALS: dict[str, bpy.types.Material] = {}


def material(role: str, rgb=None, name: str | None = None) -> bpy.types.Material:
    key = name or role
    mat = MATERIALS.get(key)
    if mat:
        return mat
    mat = bpy.data.materials.new(key)
    color = srgb(rgb or ROLE_COLORS.get(role, (200, 200, 200)))
    mat.diffuse_color = color
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = color
        rough = {"Vitre": 0.08, "Eau": 0.05, "Fer": 0.45, "Laiton": 0.35, "Ardoise": 0.6}.get(role, 0.85)
        bsdf.inputs["Roughness"].default_value = rough
        if role in ("Fer", "Laiton"):
            bsdf.inputs["Metallic"].default_value = 0.8
    MATERIALS[key] = mat
    return mat


# Géométrie ------------------------------------------------------------------------------------

X = Vector((1, 0, 0))
Y = Vector((0, 1, 0))
Z = Vector((0, 0, 1))


def V(*a) -> Vector:
    return Vector(a if len(a) == 3 else a[0])


class Asset:
    """Un modèle : une liste de sommets et de faces par objet « Groupe_Rôle »."""

    def __init__(self, name: str, nominal: tuple[float, float, float]):
        self.name = name
        self.nominal = nominal  # taille de référence (X, Y, Z Roblox) pour l'étirement
        self.meshes: dict[str, tuple[list, list]] = {}
        # Regroupements (moins de MeshParts par modèle) ; None = pièce omise.
        self.alias: dict[str, str | None] = {}

    def _mesh(self, key: str):
        if key not in self.meshes:
            self.meshes[key] = ([], [])
        return self.meshes[key]

    def add(self, key: str, verts, faces):
        if key in self.alias:
            key = self.alias[key]
            if key is None:
                return
        vs, fs = self._mesh(key)
        base = len(vs)
        vs.extend(Vector(v) for v in verts)
        fs.extend(tuple(base + i for i in f) for f in faces)

    # Boîte orientée : centre, trois axes unitaires, demi-tailles.
    def obox(self, key, c, ax, ay, az, hx, hy, hz):
        c, ax, ay, az = V(c), V(ax), V(ay), V(az)
        verts = []
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    verts.append(c + ax * (sx * hx) + ay * (sy * hy) + az * (sz * hz))
        faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        self.add(key, verts, faces)

    def box(self, key, c, size):
        self.obox(key, c, X, Y, Z, size[0] / 2, size[1] / 2, size[2] / 2)

    # Pièce de bois (ou de pierre) de section w × h, de a à b. `up` oriente la hauteur h.
    def beam(self, key, a, b, w, h, up=Z):
        a, b, up = V(a), V(b), V(up)
        d = b - a
        length = d.length
        d.normalize()
        u = up - d * up.dot(d)
        if u.length < 1e-4:
            u = Y - d * Y.dot(d) if abs(d.dot(Y)) < 0.9 else X - d * X.dot(d)
        u.normalize()
        side = u.cross(d)
        self.obox(key, (a + b) / 2, d, side, u, length / 2, w / 2, h / 2)

    # Boîte posée sur une façade : t = axe le long de la façade, n = normale.
    def fbox(self, key, c, n, wt, wn, h):
        n = V(n)
        t = Z.cross(n)
        self.obox(key, c, t, n, Z, wt / 2, wn / 2, h / 2)

    def hull(self, key, pts):
        bm = bmesh.new()
        verts = [bm.verts.new(V(p)) for p in pts]
        res = bmesh.ops.convex_hull(bm, input=verts)
        junk = [g for g in res["geom_interior"] + res["geom_unused"] if isinstance(g, bmesh.types.BMVert)]
        if junk:
            bmesh.ops.delete(bm, geom=junk, context="VERTS")
        bm.verts.index_update()
        vs = [v.co.copy() for v in bm.verts]
        fs = [tuple(v.index for v in f.verts) for f in bm.faces]
        bm.free()
        self.add(key, vs, fs)

    # Cylindre (ou cône si r2 = 0) centré en c, le long de `axis`.
    def cyl(self, key, c, axis, r1, r2, length, segs=12, phase=0.0):
        c, axis = V(c), V(axis).normalized()
        ref = X if abs(axis.dot(X)) < 0.9 else Y
        u = axis.cross(ref).normalized()
        v = axis.cross(u)
        a0 = c - axis * (length / 2)
        a1 = c + axis * (length / 2)
        verts, faces = [], []
        for i in range(segs):
            t = phase + 2 * math.pi * i / segs
            verts.append(a0 + (u * math.cos(t) + v * math.sin(t)) * r1)
        if r2 > 0:
            for i in range(segs):
                t = phase + 2 * math.pi * i / segs
                verts.append(a1 + (u * math.cos(t) + v * math.sin(t)) * r2)
            for i in range(segs):
                j = (i + 1) % segs
                faces.append((i, j, segs + j, segs + i))
            faces.append(tuple(range(segs - 1, -1, -1)))
            faces.append(tuple(range(segs, 2 * segs)))
        else:
            verts.append(a1)
            for i in range(segs):
                faces.append((i, (i + 1) % segs, segs))
            faces.append(tuple(range(segs - 1, -1, -1)))
        self.add(key, verts, faces)

    def ico(self, key, c, r, sub=1, scale=(1, 1, 1)):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r)
        c = V(c)
        vs = [Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2])) + c for v in bm.verts]
        bm.verts.index_update()
        fs = [tuple(v.index for v in f.verts) for f in bm.faces]
        bm.free()
        self.add(key, vs, fs)

    def marker(self, c):
        self.box("Repere_Avant", c, (0.4, 0.4, 0.4))


# Maisons à colombages ------------------------------------------------------------------------

STOREY = 9.0


def window(a: Asset, g: str, c, n, w, h, shutters=True, flowers=False):
    """Croisée : vitre, encadrement, meneau, traverse, volets. c = centre du bas, sur la façade."""
    c, n = V(c), V(n)
    t = Z.cross(n)
    mid = c + Z * (h / 2)
    a.fbox(f"{g}_Vitre", mid + n * 0.06, n, w, 0.12, h)
    for dz in (0, h):
        a.fbox(f"{g}_Bois", c + Z * dz + n * 0.2, n, w + 0.7, 0.45, 0.35)
    for s in (-1, 1):
        a.fbox(f"{g}_Bois", mid + t * (s * (w / 2 + 0.17)) + n * 0.2, n, 0.34, 0.4, h)
    a.fbox(f"{g}_Bois", mid + n * 0.16, n, 0.18, 0.22, h)
    a.fbox(f"{g}_Bois", c + Z * (h * 0.62) + n * 0.16, n, w, 0.22, 0.18)
    if shutters:
        for s in (-1, 1):
            a.fbox(f"{g}_Volet", mid + t * (s * (w * 0.75 + 0.45)) + n * 0.22, n, w * 0.5, 0.18, h)
    if flowers:
        a.fbox(f"{g}_Bois", c + Z * -0.45 + n * 0.55, n, w + 0.4, 0.8, 0.7)
        for k in (-1, 0, 1):
            a.ico(f"{g}_Fleurs", c + t * (k * w * 0.3) + n * 0.6 + Z * 0.1, 0.45, 1)


def house(name: str, W: float, D: float, F: int, wide: bool) -> Asset:
    a = Asset(name, (W, F * STOREY, D))
    # Une maison = 7 à 10 MeshParts : on fond les petites pièces dans les grandes.
    a.alias = {
        "Corps_Fer": "Corps_Bois",
        "Corps_Porte": "Corps_Bois",
        "Corps_Faitage": "Corps_Toit",
        "Corps_Fleurs": "Corps_Volet",
        "Corps_Toile": "Corps_Volet",
        "Corps_PierreSombre": "Corps_Pierre",
        "Cheminee_PierreSombre": "Cheminee_Brique",
        "Lucarne_Bois": None,
        "Lucarne_Volet": None,
    }
    S = STOREY

    def ext(i):
        return 0.0 if i == 0 else min(i, 2) * 0.7

    dims = [(W + 2 * ext(i), D + 2 * ext(i)) for i in range(F)]
    Wt, Dt = dims[F - 1]
    ztop = S * F

    # Rez-de-chaussée et étages en encorbellement.
    a.box("Corps_PierreSombre", (0, 0, 0.4), (W + 0.6, D + 0.6, 0.8))
    a.box("Corps_Pierre" if wide else "Corps_EnduitBas", (0, 0, S / 2), (W, D, S))
    for i in range(1, F):
        Wi, Di = dims[i]
        a.box("Corps_Enduit", (0, 0, S * i + S / 2), (Wi, Di, S))

    # Sablières à chaque plancher et sous le toit.
    for i in range(1, F + 1):
        Wk, Dk = dims[min(i, F - 1)]
        z = S * i + (0.2 if i < F else -0.3)
        for s in (-1, 1):
            a.box("Corps_Bois", (0, s * Dk / 2, z), (Wk + 0.6, 0.6, 0.8))
            a.box("Corps_Bois", (s * Wk / 2, 0, z), (0.6, Dk + 0.6, 0.8))

    # Consoles sous les encorbellements.
    for i in range(1, F):
        if ext(i) <= ext(i - 1):
            continue
        Wp, Dp = dims[i - 1]
        n = max(3, int(Wp / 2.4))
        for k in range(n):
            x = -Wp / 2 + (k + 0.5) * Wp / n
            for s in (-1, 1):
                y0 = s * Dp / 2
                a.hull(
                    "Corps_Bois",
                    [
                        (x + dx, y0 + s * dy, S * i + dz)
                        for dx in (-0.25, 0.25)
                        for dy, dz in ((0, -1.8), (0, -0.2), (ext(i) - ext(i - 1) + 0.1, -0.2))
                    ],
                )

    # Pans de bois des étages : poteaux, écharpes, croix de Saint-André, fenêtres.
    for i in range(1, F):
        Wi, Di = dims[i]
        z0 = S * i
        for s in (-1, 1):
            n = Vector((0, s, 0))
            y = s * Di / 2
            bays = max(3, round(Wi / 3.6))
            bw = Wi / bays
            for j in range(bays + 1):
                a.box("Corps_Bois", (-Wi / 2 + j * bw, y, z0 + S / 2), (0.6, 0.6, S))
            a.box("Corps_Bois", (0, y, z0 + 2.6), (Wi, 0.5, 0.45))
            for b in range(bays):
                x0, x1 = -Wi / 2 + b * bw, -Wi / 2 + (b + 1) * bw
                xc = (x0 + x1) / 2
                if b == 0 or b == bays - 1:
                    outer, inner = (x0, x1) if b == 0 else (x1, x0)
                    a.beam("Corps_Bois", (outer, y, z0 + 0.5), (inner, y, z0 + S - 0.5), 0.55, 0.5, up=n)
                elif (b + i) % 2 == 1 or bays == 3:
                    window(a, "Corps", (xc, y, z0 + 3.1), n, min(bw - 1.3, 3.0), 4.3,
                           flowers=(i == 1 and s == 1))
                else:
                    for p, q in (((x0, z0 + 0.5), (x1, z0 + 2.4)), ((x1, z0 + 0.5), (x0, z0 + 2.4))):
                        a.beam("Corps_Bois", (p[0], y, p[1]), (q[0], y, q[1]), 0.4, 0.45, up=n)
                    window(a, "Corps", (xc, y, z0 + 3.1), n, min(bw - 1.3, 3.0), 4.3, shutters=False)
        for s in (-1, 1):
            n = Vector((s, 0, 0))
            x = s * Wi / 2
            bays = max(3, round(Di / 3.8))
            bw = Di / bays
            for j in range(bays + 1):
                a.box("Corps_Bois", (x, -Di / 2 + j * bw, z0 + S / 2), (0.6, 0.6, S))
            a.box("Corps_Bois", (x, 0, z0 + 2.6), (0.5, Di, 0.45))
            for b in (0, bays - 1):
                y0, y1 = -Di / 2 + b * bw, -Di / 2 + (b + 1) * bw
                outer, inner = (y0, y1) if b == 0 else (y1, y0)
                a.beam("Corps_Bois", (x, outer, z0 + 0.5), (x, inner, z0 + S - 0.5), 0.55, 0.5, up=n)
            if bays >= 3:
                window(a, "Corps", (x, 0, z0 + 3.4), n, min(bw - 1.4, 2.4), 3.6, shutters=False)

    # Rez-de-chaussée : porte, vitrine ou fenêtre, chaînages d'angle.
    front = Vector((0, 1, 0))
    yd = D / 2
    xd = -W * 0.26
    a.fbox("Corps_Porte", (xd, yd + 0.1, 3.3), front, 3.4, 0.3, 6.6)
    for s in (-1, 1):
        a.fbox("Corps_Bois", (xd + s * 2.0, yd + 0.25, 3.5), front, 0.6, 0.5, 7.0)
    a.fbox("Corps_Bois", (xd, yd + 0.25, 7.1), front, 4.6, 0.55, 0.7)
    a.box("Corps_PierreSombre", (xd, yd + 0.9, 0.25), (4.6, 1.8, 0.5))
    a.fbox("Corps_Fer", (xd + 1.1, yd + 0.3, 3.4), front, 0.25, 0.3, 0.25)
    if wide:
        sw = W * 0.38
        sx = W * 0.18
        a.fbox("Corps_Vitre", (sx, yd + 0.06, 4.0), front, sw, 0.12, 4.6)
        for dz in (1.6, 6.4):
            a.fbox("Corps_Bois", (sx, yd + 0.25, dz), front, sw + 0.8, 0.5, 0.45)
        for k in range(4):
            a.fbox("Corps_Bois", (sx - sw / 2 + k * sw / 3, yd + 0.2, 4.0), front, 0.3, 0.35, 4.8)
        # Auvent de boutique et enseigne.
        a.hull("Corps_Toile", [(sx + dx, yd + dy, dz) for dx in (-sw / 2 - 0.6, sw / 2 + 0.6)
                               for dy, dz in ((0, 7.4), (2.6, 6.3), (0, 7.6), (2.6, 6.5))])
        a.beam("Corps_Fer", (W / 2 - 1.2, yd, 7.8), (W / 2 - 1.2, yd + 2.6, 7.8), 0.2, 0.2)
        a.fbox("Corps_Bois", (W / 2 - 1.2, yd + 1.8, 6.9), Vector((1, 0, 0)), 1.6, 0.2, 1.4)
        for cx in (-1, 1):
            for cy in (-1, 1):
                for k in range(4):
                    long_x = k % 2 == 0
                    a.box("Corps_PierreSombre",
                          (cx * (W / 2 - (0.6 if long_x else 0.3)), cy * (D / 2 - (0.3 if long_x else 0.6)), 1.4 + k * 2.0),
                          (1.4 if long_x else 0.75, 0.75 if long_x else 1.4, 1.8))
    else:
        window(a, "Corps", (W * 0.2, yd, 2.4), front, 2.6, 3.6)
        for cx in (-1, 1):
            for cy in (-1, 1):
                a.box("Corps_Bois", (cx * W / 2, cy * D / 2, S / 2 + 0.4), (0.7, 0.7, S - 0.8))
        a.box("Corps_Bois", (0, yd, 2.4), (W, 0.45, 0.4))
    a.fbox("Corps_Porte", (W * 0.2, -yd - 0.1, 3.0), Vector((0, -1, 0)), 3.0, 0.3, 6.0)

    # Pignons.
    rise = round(Dt * 0.55, 2)
    for sx in (-1, 1):
        pts = []
        for xx in (sx * (Wt / 2 - 0.8), sx * Wt / 2):
            pts += [(xx, -Dt / 2, ztop), (xx, Dt / 2, ztop), (xx, 0, ztop + rise)]
        a.hull("Corps_Enduit", pts)
        xb = sx * (Wt / 2 + 0.15)
        up = Vector((sx, 0, 0))
        a.beam("Corps_Bois", (xb, 0, ztop), (xb, 0, ztop + rise - 0.5), 0.5, 0.4, up=up)
        zc = ztop + rise * 0.42
        half = Dt / 2 * (1 - 0.42) - 0.2
        a.beam("Corps_Bois", (xb, -half, zc), (xb, half, zc), 0.5, 0.4, up=up)
        for s in (-1, 1):
            a.beam("Corps_Bois", (xb, s * Dt * 0.4, ztop + 0.3), (xb, s * 0.4, zc - 0.2), 0.45, 0.4, up=up)
        window(a, "Corps", (sx * Wt / 2, 0, zc + 0.5), up, 1.6, 2.0, shutters=False)

    # Toit de tuiles : voligeage, rangs de tuiles, faîtage, rives.
    ov_e, ov_g = 1.4, 1.0
    x0, x1 = -(Wt / 2 + ov_g), Wt / 2 + ov_g
    ridge = Vector((0, ztop + rise))
    for s in (-1, 1):
        eave = Vector((s * (Dt / 2 + ov_e), ztop - ov_e * rise / (Dt / 2)))
        u = (eave - ridge).normalized()
        n = Vector((u.y, -u.x))
        if n.y < 0:
            n = -n
        r0 = ridge - u * 0.35
        pts = []
        for x in (x0, x1):
            for p in (r0, eave, r0 + n * 0.35, eave + n * 0.35):
                pts.append((x, p.x, p.y))
        a.hull("Corps_Toit", pts)
        length = (eave - r0).length
        courses = max(4, int(length / 1.7))
        seg = length / courses
        for c in range(courses):
            lo = eave - u * (c * seg)
            hi = eave - u * min(length, (c + 1) * seg + 0.35)
            pts = []
            for x in (x0, x1):
                for p in (lo + n * 0.35, lo + n * 0.85, hi + n * 0.35, hi + n * 0.5):
                    pts.append((x, p.x, p.y))
            a.hull("Corps_Toit", pts)
        for sx in (-1, 1):
            xb = sx * (x1 - 0.15)
            e2 = eave - n * 0.25
            r2 = ridge - n * 0.25
            a.beam("Corps_Bois", (xb, e2.x, e2.y), (xb, r2.x, r2.y), 0.95, 0.3, up=X)
    d = 1 / math.sqrt(2)
    a.obox("Corps_Faitage", (0, 0, ztop + rise + 0.55), X, (0, d, d), (0, -d, d), x1 + 0.1, 0.6, 0.6)

    # Cheminée (option).
    cx, cy = Wt * 0.27, -Dt * 0.2
    top = ztop + rise + 1.8
    a.box("Cheminee_Brique", (cx, cy, (ztop + top) / 2), (2.4, 2.4, top - ztop))
    a.box("Cheminee_PierreSombre", (cx, cy, top + 0.2), (3.0, 3.0, 0.4))
    a.cyl("Cheminee_Brique", (cx, cy, top + 0.9), Z, 0.5, 0.45, 1.0, 8)

    # Lucarne (option) sur le pan avant.
    xc = -Wt * 0.18 if wide else 0.0

    def zs(y):
        return ztop + rise * (1 - y / (Dt / 2))

    yf = Dt * 0.3
    yb = max(0.5, yf - 5.5)
    zb, zt = zs(yf), zs(yf) + 3.8
    a.box("Lucarne_Enduit", (xc, (yf + yb) / 2, (zb - 0.5 + zt) / 2), (4.4, yf - yb, zt - zb + 0.5))
    a.hull("Lucarne_Enduit", [(xc + dx, y, z) for y in (yf - 0.4, yf) for dx, z in ((-2.2, zt), (2.2, zt), (0, zt + 1.6))])
    window(a, "Lucarne", (xc, yf, zb + 0.6), front, 2.2, 2.4, shutters=False)
    for sx in (-1, 1):
        a.hull(
            "Lucarne_Toit",
            [(xc + dx, y, z) for y in (yf + 0.7, yb) for dx, z in ((0, zt + 1.9), (sx * 2.9, zt - 0.4), (0, zt + 2.25), (sx * 2.9, zt - 0.05))],
        )

    a.marker((0, D / 2 + 1.2, 0.2))
    return a


# Murailles ------------------------------------------------------------------------------------

WALL_H, WALL_T, WALL_L = 100.0, 30.0, 34.0


def wall_top(a: Asset, g: str, L: float, H: float, T: float):
    """Mâchicoulis, parapet crénelé côté extérieur (+Y), chemin de ronde, rails des canons."""
    n = max(4, int(L / 2.6))
    for k in range(n):
        x = -L / 2 + (k + 0.5) * L / n
        a.hull(f"{g}_MurSombre", [(x + dx, T / 2 + dy, H + dz) for dx in (-0.6, 0.6)
                                  for dy, dz in ((-0.2, -7), (-0.2, -2), (2.2, -2), (2.2, -3.6))])
    a.box(f"{g}_Muraille", (0, T / 2 + 0.9, H + 0.4), (L, 2.6, 4.8))
    a.box(f"{g}_MurSombre", (0, T / 2 + 0.9, H + 2.95), (L, 2.9, 0.3))
    m = max(3, int(L / 4.4))
    for k in range(m):
        x = -L / 2 + (k + 0.5) * L / m
        a.box(f"{g}_Muraille", (x, T / 2 + 0.9, H + 4.5), (2.6, 2.6, 3.0))
        a.box(f"{g}_MurSombre", (x, T / 2 + 0.9, H + 6.15), (2.9, 2.9, 0.3))
    a.box(f"{g}_Ardoise", (0, -0.2, H + 0.2), (L, T - 0.4, 0.4))
    a.box(f"{g}_Muraille", (0, -T / 2 - 0.1, H + 1.2), (L, 1.2, 2.4))
    a.box(f"{g}_MurSombre", (0, -T / 2 - 0.1, H + 2.55), (L, 1.5, 0.3))
    for yy in (-3.2, 3.2):
        a.box(f"{g}_Fer", (0, yy, H + 0.65), (L, 0.5, 0.5))
    for k in range(int(L / 2.5)):
        a.box(f"{g}_Bois", (-L / 2 + (k + 0.5) * L / int(L / 2.5), 0, H + 0.48), (0.7, 8.4, 0.2))


def rempart(name: str, buttress: bool) -> Asset:
    L, H, T = WALL_L, WALL_H, WALL_T
    a = Asset(name, (L, H, T))
    g = "Mur"
    a.box(f"{g}_Muraille", (0, 0, H / 2), (L, T, H))
    # Talus (glacis) au pied de la face extérieure, cordon au-dessus.
    a.hull(f"{g}_Muraille", [(x, y, z) for x in (-L / 2, L / 2)
                             for y, z in ((T / 2 - 0.2, 0), (T / 2 + 5, 0), (T / 2 - 0.2, 20), (T / 2 + 0.3, 20))])
    a.box(f"{g}_MurSombre", (0, T / 2 + 0.6, 20.6), (L, 1.8, 1.2))
    # Bandeaux à larmier.
    for z in (34, 67):
        a.hull(f"{g}_MurSombre", [(x, T / 2 + dy, z + dz) for x in (-L / 2, L / 2)
                                  for dy, dz in ((-0.1, 1.2), (1.0, 1.2), (1.0, 0.2), (-0.1, -1.4))])
    # Archères à encadrement.
    for x in (-L / 4, L / 4):
        for z in (48, 80):
            a.box(f"{g}_MurSombre", (x, T / 2 + 0.1, z), (2.6, 0.25, 8.5))
            a.box(f"{g}_Ombre", (x, T / 2 + 0.25, z), (0.8, 0.2, 6.5))
            a.box(f"{g}_Ombre", (x, T / 2 + 0.25, z), (2.4, 0.2, 0.7))
    # Face intérieure : bandeau, pilastre, arcade aveugle.
    a.box(f"{g}_MurSombre", (0, -T / 2 - 0.3, 50), (L, 0.6, 2.0))
    a.box(f"{g}_MurSombre", (-L / 2, -T / 2 - 1.2, H / 2), (6, 2.4, H))
    r = (L - 10) / 2
    for s in (-1, 1):
        a.box(f"{g}_MurSombre", (s * (r + 1), -T / 2 - 0.6, 17), (2.0, 1.2, 34))
    N = 11
    for k in range(N):
        th = math.pi * (k + 0.5) / N
        radial = Vector((math.cos(th), 0, math.sin(th)))
        tang = Vector((-math.sin(th), 0, math.cos(th)))
        c = Vector((0, -T / 2 - 0.6, 34)) + radial * (r + 1)
        big = k == N // 2
        a.obox(f"{g}_MurSombre", c + radial * (0.4 if big else 0), radial, Y, tang,
               1.4 if big else 1.0, 0.6 if not big else 0.8, math.pi * (r + 1) / N / 2 - 0.08)
    wall_top(a, g, L, H, T)
    if buttress:
        bx = -L / 2
        a.hull(f"{g}_Muraille", [(bx + dx, y, z) for dx in (-4.5, 4.5)
                                 for y, z in ((T / 2 - 0.2, 0), (T / 2 + 8, 0), (T / 2 + 8, H - 16), (T / 2 - 0.2, H - 6))])
        a.hull(f"{g}_MurSombre", [(bx + dx, y, z) for dx in (-4.8, 4.8)
                                  for y, z in ((T / 2 - 0.2, H - 6), (T / 2 + 8.4, H - 16.2), (T / 2 - 0.2, H - 5.2), (T / 2 + 8.4, H - 15.4))])
        a.hull(f"{g}_Muraille", [(bx + dx, y, z) for dx in (-5, 5)
                                 for y, z in ((T / 2 + 7.8, 0), (T / 2 + 12, 0), (T / 2 + 12, H * 0.55), (T / 2 + 7.8, H * 0.62))])
        a.hull(f"{g}_MurSombre", [(bx + dx, y, z) for dx in (-5.3, 5.3)
                                  for y, z in ((T / 2 + 7.6, H * 0.62), (T / 2 + 12.4, H * 0.55 - 0.2), (T / 2 + 7.6, H * 0.62 + 0.8), (T / 2 + 12.4, H * 0.55 + 0.6))])
        for z in (34, 67):
            if z < H * 0.55:
                a.box(f"{g}_MurSombre", (bx, T / 2 + 6.1, z + 0.2), (10.6, 12.4, 1.4))
            else:
                a.box(f"{g}_MurSombre", (bx, T / 2 + 4.1, z + 0.2), (9.6, 8.4, 1.4))
    a.marker((0, T / 2 + (14 if buttress else 7), 0.2))
    return a


def porte_arche() -> Asset:
    Wg, Hl, T = 46.0, 37.0, WALL_T
    a = Asset("Porte_Arche", (Wg, Hl, T))
    g = "Porte"
    a.box(f"{g}_Muraille", (0, 0, Hl / 2), (Wg, T, Hl))
    wall_top(a, g, Wg, Hl, T)
    # Arc segmentaire à claveaux sur les deux faces, clé de voûte saillante.
    half, peak = 21.5, 7.0
    rr = (half * half + peak * peak) / (2 * peak)
    zc = peak - rr
    span = math.asin(half / rr)
    N = 15
    for s in (-1, 1):
        y = s * (T / 2 + 0.4)
        for k in range(N):
            th = -span + 2 * span * (k + 0.5) / N
            radial = Vector((math.sin(th), 0, math.cos(th)))
            tang = Vector((math.cos(th), 0, -math.sin(th)))
            key = k == N // 2
            c = Vector((0, y, zc)) + radial * (rr + (2.4 if key else 1.75))
            a.obox(f"{g}_MurSombre", c, radial, Y, tang, 2.4 if key else 1.75, 0.8 if key else 0.4,
                   (1.6 if key else span * rr / N - 0.1))
        a.box(f"{g}_MurSombre", (0, y, 0.3), (Wg, 0.8, 0.6))
    # Blason original : écu de gueules, tour d'or à trois créneaux.
    yb = T / 2
    shield = [(x, y, z) for y in (yb, yb + 0.7) for x, z in ((-4.2, 27), (4.2, 27), (4.2, 20), (-4.2, 20), (0, 15.5))]
    a.hull(f"{g}_Blason", shield)
    a.hull(f"{g}_Laiton", [(x, y, z) for y in (yb, yb + 0.5) for x, z in ((-4.8, 27.6), (4.8, 27.6), (4.8, 19.6), (-4.8, 19.6), (0, 14.8))])
    yt = yb + 0.85
    a.box(f"{g}_Laiton", (0, yt, 21.2), (2.6, 0.3, 6.0))
    for k in (-1, 0, 1):
        a.box(f"{g}_Laiton", (k * 0.95, yt, 24.6), (0.6, 0.3, 0.9))
    a.box(f"{g}_Laiton", (0, yt, 18.6), (4.4, 0.3, 0.8))
    a.box(f"{g}_Ombre", (0, yt + 0.1, 20.4), (0.8, 0.2, 1.6))
    a.box(f"{g}_MurSombre", (0, yb + 0.3, 11.5), (24, 0.6, 2.4))
    a.marker((0, T / 2 + 3, 0.2))
    return a


# Canon ----------------------------------------------------------------------------------------


def canon() -> Asset:
    a = Asset("Canon", (6.0, 4.5, 10.0))
    g = "Canon"
    for sx in (-1, 1):
        a.hull(f"{g}_Bois", [(sx * 1.15 + dx, y, z) for dx in (-0.25, 0.25)
                             for y, z in ((-3.2, 0.6), (3.0, 0.6), (3.0, 2.9), (0.8, 3.0), (-3.2, 1.4))])
    a.box(f"{g}_Bois", (0, 2.0, 1.0), (2.3, 1.2, 0.8))
    a.box(f"{g}_Bois", (0, -2.5, 0.9), (2.3, 1.0, 0.6))
    a.cyl(f"{g}_Fer", (0, 1.6, 1.4), X, 0.3, 0.3, 4.7, 8)
    a.cyl(f"{g}_Fer", (0, -2.4, 0.8), X, 0.25, 0.25, 3.4, 8)
    for sx in (-1, 1):
        a.cyl(f"{g}_Bois", (sx * 2.05, 1.6, 1.4), X, 1.4, 1.4, 0.45, 16)
        a.cyl(f"{g}_Fer", (sx * 2.05, 1.6, 1.4), X, 1.52, 1.52, 0.3, 16)
        a.cyl(f"{g}_Fer", (sx * 2.15, 1.6, 1.4), X, 0.45, 0.45, 0.8, 8)
        for k in range(4):
            th = k * math.pi / 4
            d = Vector((0, math.cos(th), math.sin(th)))
            a.beam(f"{g}_Bois", Vector((sx * 2.32, 1.6, 1.4)) - d * 1.3, Vector((sx * 2.32, 1.6, 1.4)) + d * 1.3, 0.25, 0.2, up=X)
        a.cyl(f"{g}_Bois", (sx * 1.6, -2.4, 0.8), X, 0.75, 0.75, 0.4, 10)
    el = math.radians(6)
    d = Vector((0, math.cos(el), math.sin(el)))
    pivot = Vector((0, 0.8, 3.1))
    breech = pivot - d * 3.3
    L = 9.0
    a.cyl(f"{g}_Fer", breech + d * (L / 2), d, 0.95, 0.72, L, 16)
    for t, r, w in ((0.3, 1.08, 0.4), (3.1, 1.0, 0.3), (5.6, 0.93, 0.25), (8.6, 0.9, 0.7)):
        a.cyl(f"{g}_Fer", breech + d * t, d, r, r, w, 16)
    a.ico(f"{g}_Fer", breech - d * 0.5, 0.45, 1)
    a.cyl(f"{g}_Fer", pivot, X, 0.35, 0.35, 3.0, 8)
    a.cyl(f"{g}_Ombre", breech + d * (L + 0.02), d, 0.42, 0.42, 0.06, 12)
    for p in ((2.9, -2.0, 0.45), (3.8, -2.0, 0.45), (3.35, -1.2, 0.45), (3.35, -1.7, 1.2)):
        a.ico(f"{g}_Fer", p, 0.45, 1)
    a.cyl(f"{g}_Bois", (-3.1, -1.8, 0.9), Z, 0.75, 0.75, 1.8, 12)
    for z in (0.35, 1.45):
        a.cyl(f"{g}_Fer", (-3.1, -1.8, z), Z, 0.8, 0.8, 0.15, 12)
    a.marker((0, 7.0, 0.2))
    return a


# Beffroi --------------------------------------------------------------------------------------

FACES = [Vector((0, 1, 0)), Vector((1, 0, 0)), Vector((0, -1, 0)), Vector((-1, 0, 0))]


def lancet(a: Asset, key: str, c, n, w, h):
    """Baie à arc brisé : rectangle + pointe. c = centre du bas, sur la façade."""
    c, n = V(c), V(n)
    t = Z.cross(n)
    a.fbox(key, c + Z * (h / 2), n, w, 0.2, h)
    pts = []
    for dn in (-0.1, 0.1):
        for p in (c + t * (w / 2) + Z * h, c - t * (w / 2) + Z * h, c + Z * (h + w * 0.75)):
            pts.append(p + n * dn)
    a.hull(key, pts)


def beffroi() -> Asset:
    a = Asset("Beffroi", (28.0, 168.0, 28.0))
    g = "Beffroi"
    a.box(f"{g}_PierreSombre", (0, 0, 6), (28, 28, 12))
    a.hull(f"{g}_PierreSombre", [(sx * 14, sy * 14, 12) for sx in (-1, 1) for sy in (-1, 1)]
           + [(sx * 11.5, sy * 11.5, 13.5) for sx in (-1, 1) for sy in (-1, 1)])
    a.box(f"{g}_Pierre", (0, 0, 61), (22, 22, 98))
    for sx in (-1, 1):
        for sy in (-1, 1):
            a.box(f"{g}_Pierre", (sx * 10.6, sy * 10.6, 54), (4.4, 4.4, 84))
            a.hull(f"{g}_PierreSombre", [(sx * 10.6 + dx, sy * 10.6 + dy, 96) for dx in (-2.3, 2.3) for dy in (-2.3, 2.3)]
                   + [(sx * 10.6, sy * 10.6, 100)])
    for z in (32, 52, 70, 88, 104):
        a.box(f"{g}_PierreSombre", (0, 0, z), (26.0, 26.0, 1.2))
    # Porte d'entrée.
    a.fbox(f"{g}_Porte", (0, 14.1, 4.6), FACES[0], 5.2, 0.3, 8.0)
    a.hull(f"{g}_Porte", [(x, y, z) for y in (14.0, 14.25) for x, z in ((-2.6, 8.6), (2.6, 8.6), (0, 10.6))])
    for k in range(9):
        th = math.pi * (k + 0.5) / 9
        radial = Vector((math.cos(th), 0, math.sin(th)))
        a.obox(f"{g}_PierreSombre", Vector((0, 14.25, 8.6)) + radial * 3.4, radial, Y, Vector((-math.sin(th), 0, math.cos(th))), 0.7, 0.25, 0.55)
    a.box(f"{g}_PierreSombre", (0, 15.2, 0.3), (8, 2.4, 0.6))
    for n in FACES:
        t = Z.cross(n)
        sh = n * 11.0
        for z0 in (38.0, 57.0):
            lancet(a, f"{g}_PierreSombre", sh + n * 0.1 + Z * (z0 - 0.5), n, 3.4, 7.0)
            lancet(a, f"{g}_Ombre", sh + n * 0.25 + Z * z0, n, 2.2, 6.0)
        for s in (-1, 1):
            base = sh + t * (s * 4.4) + Z * 73.0
            lancet(a, f"{g}_PierreSombre", base + n * 0.1 + Z * -0.5, n, 4.6, 11.0)
            lancet(a, f"{g}_Ombre", base + n * 0.25, n, 3.4, 10.0)
            for k in range(7):
                a.fbox(f"{g}_Bois", base + n * 0.45 + Z * (1.0 + k * 1.35), n, 3.4, 0.25, 0.45)
        a.fbox(f"{g}_PierreSombre", sh + n * 0.3 + Z * 79.5, n, 0.9, 0.5, 13.0)
        # Horloge.
        cc = sh + Z * 96.0
        a.cyl(f"{g}_Fer", cc + n * 0.15, n, 5.8, 5.8, 0.3, 24)
        a.cyl(f"{g}_Cadran", cc + n * 0.4, n, 5.2, 5.2, 0.3, 24)
        for k in range(12):
            th = 2 * math.pi * k / 12
            p = cc + n * 0.6 + (t * math.cos(th) + Z * math.sin(th)) * 4.5
            a.fbox(f"{g}_Fer", p, n, 0.35, 0.1, 0.8 if k % 3 == 0 else 0.45)
        a.beam(f"{g}_Fer", cc + n * 0.7, cc + n * 0.7 + Z * 4.0, 0.3, 0.12, up=n)
        hd = (t * math.cos(math.radians(30)) + Z * math.sin(math.radians(30)))
        a.beam(f"{g}_Fer", cc + n * 0.75, cc + n * 0.75 + hd * 2.8, 0.45, 0.12, up=n)
        # Corniche à modillons.
        for k in range(9):
            p = sh + t * (-10 + k * 2.5) + Z * 106.5
            a.hull(f"{g}_PierreSombre", [p + t * dt + n * dn + Z * dz for dt in (-0.5, 0.5)
                                         for dn, dz in ((0, -1.6), (0, 0.9), (1.6, 0.9))])
    # Galerie crénelée, tourelles d'angle, flèche.
    a.box(f"{g}_PierreSombre", (0, 0, 108.3), (26.4, 26.4, 0.6))
    for n in FACES:
        t = Z.cross(n)
        a.fbox(f"{g}_Pierre", n * 12.6 + Z * 109.8, n, 24.0, 1.0, 2.4)
        for k in range(5):
            a.fbox(f"{g}_Pierre", n * 12.6 + t * (-8 + k * 4) + Z * 111.8, n, 1.8, 1.0, 1.8)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p = Vector((sx * 12.0, sy * 12.0, 0))
            a.cyl(f"{g}_Pierre", p + Z * 110.0, Z, 2.4, 2.4, 12.0, 12)
            a.cyl(f"{g}_PierreSombre", p + Z * 116.2, Z, 2.8, 2.8, 0.5, 12)
            a.cyl(f"{g}_Ardoise", p + Z * 121.0, Z, 2.8, 0.0, 9.5, 12)
            a.cyl(f"{g}_Fer", p + Z * 127.0, Z, 0.12, 0.12, 2.5, 6)
    a.cyl(f"{g}_Ardoise", (0, 0, 134.0), Z, 11.4, 0.0, 52.0, 8, phase=math.pi / 8)
    for n in FACES:
        t = Z.cross(n)
        c = n * 7.2 + Z * 119.0
        a.fbox(f"{g}_Bois", c, n, 3.0, 3.0, 4.0)
        lancet(a, f"{g}_Ombre", c + n * 1.55 + Z * -1.4, n, 1.4, 2.0)
        for s in (-1, 1):
            a.hull(f"{g}_Ardoise", [c + n * dn + t * dt + Z * dz for dn in (-2.0, 2.0)
                                    for dt, dz in ((0, 4.2), (s * 2.0, 1.6), (0, 4.6), (s * 2.0, 2.0))])
    a.cyl(f"{g}_Fer", (0, 0, 163.0), Z, 0.25, 0.25, 6.0, 8)
    a.ico(f"{g}_Laiton", (0, 0, 161.5), 0.9, 1)
    a.box(f"{g}_Fer", (1.0, 0, 165.0), (2.0, 0.12, 1.2))
    a.marker((0, 16.0, 0.2))
    return a


# Tour de guet (sur la muraille, près de la porte de l'Est) ------------------------------------


def tour_de_guet() -> Asset:
    a = Asset("TourDeGuet", (24.0, 32.0, 24.0))
    g = "Tour"
    H = 100.0
    top = 109.0
    a.box(f"{g}_Muraille", (0, 0, (H + top) / 2), (24, 24, top - H + 0.2))
    a.box(f"{g}_MurSombre", (0, 0, top - 0.3), (25.2, 25.2, 0.8))
    for n in FACES:
        t = Z.cross(n)
        for k in range(7):
            p = n * 12.0 + t * (-10.3 + k * 3.43) + Z * (H + 2)
            a.hull(f"{g}_MurSombre", [p + t * dt + n * dn + Z * dz for dt in (-0.5, 0.5)
                                      for dn, dz in ((0, -2.5), (0, 1.5), (1.0, 1.5))])
    a.box(f"{g}_Bois", (0, 0, top + 0.2), (23, 23, 0.4))
    for sx in (-1, 1):
        for sy in (-1, 1):
            a.box(f"{g}_Bois", (sx * 10.5, sy * 10.5, top + 6.2), (1.2, 1.2, 12))
    for n in FACES:
        t = Z.cross(n)
        e = n * 10.5
        a.fbox(f"{g}_Bois", e + Z * (top + 2.6), n, 21.0, 0.6, 0.5)
        a.fbox(f"{g}_Bois", e + Z * (top + 11.6), n, 22.0, 0.8, 0.8)
        for k in range(13):
            a.fbox(f"{g}_Bois", e + t * (-9.0 + k * 1.5) + Z * (top + 1.4), n, 0.3, 0.3, 2.4)
        for s in (-1, 1):
            a.beam(f"{g}_Bois", e + t * (s * 10.5) + Z * (top + 8.0), e + t * (s * 7.0) + Z * (top + 11.4), 0.5, 0.5, up=n)
    a.beam(f"{g}_Bois", (-10.5, 0, top + 10.5), (10.5, 0, top + 10.5), 0.7, 0.7)
    a.cyl(f"{g}_Laiton", (0, 0, top + 8.6), Z, 1.6, 0.9, 2.6, 16)
    a.ico(f"{g}_Laiton", (0, 0, top + 9.9), 0.9, 1)
    a.cyl(f"{g}_Toit", (0, 0, top + 16.5), Z, 17.0, 0.0, 9.6, 4, phase=math.pi / 4)
    a.cyl(f"{g}_Faitage", (0, 0, top + 12.3), Z, 17.2, 17.2, 0.5, 4, phase=math.pi / 4)
    a.cyl(f"{g}_Fer", (0, 0, top + 22.4), Z, 0.15, 0.15, 3.0, 6)
    a.box(f"{g}_Toile", (0.9, 0, top + 23.2), (1.8, 0.1, 1.2))
    a.marker((0, 13.0, H + 0.2))
    return a


# Ponts ------------------------------------------------------------------------------------------


def pont(name: str, L: float, Wd: float) -> Asset:
    a = Asset(name, (L, 3.0, Wd))
    g = "Pont"
    a.box(f"{g}_PierreSombre", (0, 0, 0.25), (L, Wd, 0.5))
    for s in (-1, 1):
        y = s * (Wd / 2 - 0.7)
        a.box(f"{g}_Pierre", (0, y, 0.8), (L - 4, 1.4, 0.6))
        a.box(f"{g}_Pierre", (0, y, 2.75), (L - 4, 1.5, 0.5))
        n = int((L - 8) / 1.3)
        for k in range(n):
            x = -(L - 8) / 2 + (k + 0.5) * (L - 8) / n
            a.cyl(f"{g}_Pierre", (x, y, 1.8), Z, 0.36, 0.22, 1.5, 8)
        for sx in (-1, 1):
            p = Vector((sx * (L / 2 - 2), y, 0))
            a.box(f"{g}_Pierre", p + Z * 1.9, (2.6, 2.6, 3.8))
            a.box(f"{g}_PierreSombre", p + Z * 4.0, (3.1, 3.1, 0.5))
            a.cyl(f"{g}_Fer", p + Z * 6.6, Z, 0.18, 0.14, 4.8, 8)
            a.box(f"{g}_Vitre", p + Z * 9.6, (0.9, 0.9, 1.2))
            a.cyl(f"{g}_Fer", p + Z * 10.5, Z, 0.85, 0.0, 0.7, 4, phase=math.pi / 4)
            for dx in (-0.45, 0.45):
                for dy in (-0.45, 0.45):
                    a.box(f"{g}_Fer", p + Vector((dx, dy, 9.6)), (0.12, 0.12, 1.2))
        if Wd > 30:
            a.box(f"{g}_Pierre", (0, y, 1.9), (2.6, 2.6, 3.8))
            a.box(f"{g}_PierreSombre", (0, y, 4.0), (3.1, 3.1, 0.5))
            a.cyl(f"{g}_Pierre", (0, y, 5.2), Z, 0.9, 0.5, 2.0, 8)
            a.ico(f"{g}_Pierre", (0, y, 6.6), 0.9, 1)
    a.marker((0, Wd / 2 + 1.0, 0.2))
    return a


# Arbres, marché, fontaine ---------------------------------------------------------------------


def arbre_feuillu() -> Asset:
    a = Asset("Arbre_Feuillu", (11.0, 14.0, 11.0))
    a.cyl("Arbre_Ecorce", (0, 0, 3.6), Z, 0.9, 0.5, 7.2, 8)
    a.beam("Arbre_Ecorce", (0, 0, 5.5), (2.0, 0.8, 8.0), 0.45, 0.45)
    a.beam("Arbre_Ecorce", (0, 0, 6.0), (-1.8, -1.0, 8.4), 0.4, 0.4)
    for p, r in (((0, 0, 9.6), 4.2), ((2.3, 1.0, 8.3), 3.1), ((-2.1, -1.2, 8.7), 3.2), ((0.7, -2.0, 11.0), 2.8), ((-0.8, 1.8, 11.3), 2.7)):
        a.ico("Arbre_Feuillage", p, r, 2, (1, 1, 0.85))
    a.marker((0, 5.6, 0.2))
    return a


def arbre_sapin() -> Asset:
    a = Asset("Arbre_Sapin", (9.0, 14.0, 9.0))
    a.cyl("Arbre_Ecorce", (0, 0, 2.0), Z, 0.6, 0.4, 4.0, 8)
    for z, r, h in ((2.5, 4.5, 5.0), (5.4, 3.6, 4.6), (8.3, 2.6, 4.0), (10.9, 1.6, 3.2)):
        a.cyl("Arbre_Aiguilles", (0, 0, z + h / 2), Z, r, 0.0, h, 10, phase=z)
    a.marker((0, 4.8, 0.2))
    return a


def etal() -> Asset:
    a = Asset("Etal", (9.0, 7.5, 6.0))
    g = "Etal"
    a.box(f"{g}_Bois", (0, 0, 3.4), (8, 4, 0.4))
    a.box(f"{g}_Porte", (0, 1.9, 1.7), (7.8, 0.3, 3.4))
    for sx in (-1, 1):
        a.box(f"{g}_Bois", (sx * 3.8, 0, 1.7), (0.4, 3.8, 3.4))
        a.box(f"{g}_Bois", (sx * 3.8, -2.0, 3.6), (0.4, 0.4, 7.2))
        a.box(f"{g}_Bois", (sx * 3.8, 2.6, 2.9), (0.3, 0.3, 5.8))
    strips = 8
    for k in range(strips):
        x0 = -4.5 + k * 9 / strips
        key = f"{g}_Toile" if k % 2 == 0 else f"{g}_Toile2"
        a.hull(key, [(x, y, z) for x in (x0, x0 + 9 / strips) for y, z in ((-2.4, 7.3), (3.3, 5.7), (-2.4, 7.5), (3.3, 5.9))])
        a.hull(key, [(x, y, z) for x in (x0 + 0.05, x0 + 9 / strips - 0.05) for y, z in ((3.25, 5.75), (3.35, 5.75), (3.3, 4.9))])
    for x in (-2.6, 0.0, 2.6):
        a.box(f"{g}_Bois", (x, 0.2, 4.0), (2.2, 2.4, 0.8))
        for dx in (-0.55, 0.55):
            for dy in (-0.55, 0.55):
                a.ico(f"{g}_Fruits", (x + dx, 0.2 + dy, 4.7), 0.45, 1)
    a.marker((0, 4.0, 0.2))
    return a


def fontaine() -> Asset:
    a = Asset("Fontaine", (19.0, 8.5, 19.0))
    g = "Fontaine"
    a.cyl(f"{g}_PierreSombre", (0, 0, 0.3), Z, 9.0, 9.0, 0.6, 8, phase=math.pi / 8)
    side = 2 * 9.0 * math.tan(math.pi / 8)
    for k in range(8):
        th = 2 * math.pi * k / 8
        n = Vector((math.cos(th), math.sin(th), 0))
        a.fbox(f"{g}_Pierre", n * 8.6 + Z * 1.1, n, side + 0.4, 0.9, 2.2)
        a.fbox(f"{g}_PierreSombre", n * 8.6 + Z * 2.3, n, side + 0.6, 1.3, 0.3)
    a.cyl(f"{g}_Eau", (0, 0, 1.5), Z, 8.2, 8.2, 0.2, 16)
    a.cyl(f"{g}_Pierre", (0, 0, 3.3), Z, 1.0, 0.8, 5.4, 12)
    a.cyl(f"{g}_PierreSombre", (0, 0, 5.6), Z, 1.2, 3.2, 1.2, 16)
    a.cyl(f"{g}_Eau", (0, 0, 6.25), Z, 2.9, 2.9, 0.12, 16)
    a.cyl(f"{g}_Pierre", (0, 0, 7.0), Z, 0.45, 0.35, 1.6, 8)
    a.ico(f"{g}_Laiton", (0, 0, 8.0), 0.6, 1, (1, 1, 1.4))
    for k in range(4):
        th = math.pi / 2 * k
        d = Vector((math.cos(th), math.sin(th), 0))
        a.beam(f"{g}_Laiton", d * 0.8 + Z * 4.2, d * 2.2 + Z * 4.0, 0.25, 0.25)
    a.marker((0, 10.0, 0.2))
    return a


# Assemblage, export, manifeste --------------------------------------------------------------


def build_all() -> list[Asset]:
    assets = []
    for F in (2, 3, 4):
        assets.append(house(f"Maison_{F}E_Etroite", 12.0, 18.0, F, False))
        assets.append(house(f"Maison_{F}E_Large", 20.0, 18.0, F, True))
    assets += [
        rempart("Rempart_Troncon", False),
        rempart("Rempart_Contrefort", True),
        porte_arche(),
        canon(),
        beffroi(),
        tour_de_guet(),
        pont("Pont_Petit", 42.0, 14.0),
        pont("Pont_Large", 42.0, 56.0),
        arbre_feuillu(),
        arbre_sapin(),
        etal(),
        fontaine(),
    ]
    return assets


def make_objects(asset: Asset, collection) -> list[bpy.types.Object]:
    objs = []
    for key, (vs, fs) in asset.meshes.items():
        mesh = bpy.data.meshes.new(f"{asset.name}__{key}")
        mesh.from_pydata([tuple(v) for v in vs], [], fs)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        role = key.split("_", 1)[1]
        mesh.materials.append(material(role))
        obj = bpy.data.objects.new(key, mesh)
        collection.objects.link(obj)
        objs.append(obj)
    return objs


def bounds(vs):
    xs = [v.x for v in vs]
    ys = [v.y for v in vs]
    zs = [v.z for v in vs]
    return Vector((min(xs), min(ys), min(zs))), Vector((max(xs), max(ys), max(zs)))


def to_roblox(v: Vector) -> tuple[float, float, float]:
    return (v.x, v.z, -v.y)


def size_roblox(s: Vector) -> tuple[float, float, float]:
    return (s.x, s.z, s.y)


def f3(t) -> str:
    return ", ".join(f"{x:.3f}".rstrip("0").rstrip(".") if abs(x) >= 1e-4 else "0" for x in t)


def manifest_entry(asset: Asset) -> str:
    lines = [f"\t{asset.name} = {{"]
    lines.append(f"\t\tnominal = {{ {f3(asset.nominal)} }},")
    all_v = [v for vs, _ in asset.meshes.values() for v in vs]
    lo, hi = bounds(all_v)
    lines.append(f"\t\tcenter = {{ {f3(to_roblox((lo + hi) / 2))} }},")
    lines.append("\t\tparts = {")
    tris = 0
    for key, (vs, fs) in sorted(asset.meshes.items()):
        lo, hi = bounds(vs)
        c = to_roblox((lo + hi) / 2)
        s = size_roblox(hi - lo)
        lines.append(f'\t\t\t{{ "{key}", {f3(c)}, {f3(s)} }},')
        t = sum(len(f) - 2 for f in fs)
        tris = max(tris, t)
        if t > 18000:
            raise RuntimeError(f"{asset.name}/{key}: {t} triangles (limite Roblox 20 000)")
    lines.append("\t\t},")
    lines.append("\t},")
    print(f"  {asset.name}: {len(asset.meshes)} objets, max {tris} triangles par objet")
    return "\n".join(lines)


def export_fbx(objs, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        object_types={"MESH"},
        axis_forward="-Z",
        axis_up="Y",
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_NONE",
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
        bake_anim=False,
        path_mode="AUTO",
    )


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    assets = build_all()
    entries = []
    library = bpy.data.collections.new("Modeles")
    scene.collection.children.link(library)
    by_name: dict[str, list] = {}
    for asset in assets:
        coll = bpy.data.collections.new(asset.name)
        library.children.link(coll)
        objs = make_objects(asset, coll)
        if FBX_DIR:
            os.makedirs(FBX_DIR, exist_ok=True)
            export_fbx(objs, os.path.join(FBX_DIR, asset.name + ".fbx"))
        # Noms uniques dans le .blend une fois exporté.
        for o in objs:
            o.name = f"{asset.name}__{o.name}"
        by_name[asset.name] = objs
        entries.append(manifest_entry(asset))
    if MANIFEST:
        header = (
            "--!strict\n"
            "-- FICHIER GÉNÉRÉ par tools/decor/build_decor.py (Blender) : ne pas modifier à la main.\n"
            "-- Pour chaque modèle du district : taille de référence (nominal), centre de la boîte englobante\n"
            "-- et, pour chaque objet « Groupe_Rôle », son centre puis sa taille, en studs, repère Roblox\n"
            "-- (origine au pied du modèle, l'avant regarde -Z).\n\n"
            "export type Part = { any }\n"
            "export type Entry = { nominal: { number }, center: { number }, parts: { Part } }\n\n"
            "local Manifest: { [string]: Entry } = {\n"
        )
        with open(MANIFEST, "w", encoding="utf-8", newline="\n") as f:
            f.write(header + "\n".join(entries) + "\n}\n\nreturn Manifest\n")
    library.hide_render = True
    library.hide_viewport = False
    if RENDERS:
        import showcase  # noqa: E402  (tools/decor/showcase.py)

        showcase.render_all(by_name, RENDERS, material)
    if BLEND:
        bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    print("OK", len(assets), "modèles")


if __name__ == "__main__":
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    main()
