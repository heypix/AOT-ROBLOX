"""Aperçus rendus des modèles du district (appelé par build_decor.py avec --renders)."""

from __future__ import annotations

import math
import os
import random

import bpy
from mathutils import Euler, Vector

PLASTER = [(236, 224, 198), (228, 210, 176), (218, 202, 172), (240, 232, 216), (210, 190, 156), (224, 214, 190)]
ROOF = [(168, 78, 50), (184, 92, 58), (150, 70, 46), (196, 110, 70), (140, 84, 60), (176, 100, 72)]
TIMBER = [(74, 52, 38), (92, 64, 44), (58, 42, 32)]
SHUTTER = [(62, 96, 84), (70, 84, 118), (128, 52, 44), (96, 110, 70), (150, 120, 70)]
CANVAS = [(196, 72, 58), (230, 206, 150), (70, 110, 150), (120, 150, 80)]

_material = None
_coll = None


def lerp(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def place(by_name, asset, loc, rotz=0.0, scale=(1, 1, 1), colors=None, skip=()):
    for src in by_name[asset]:
        key = src.name.split("__", 1)[1]
        group, role = key.split("_", 1)
        if group == "Repere" or group in skip:
            continue
        o = bpy.data.objects.new(src.name + ".v", src.data)
        o.location = loc
        o.rotation_euler = Euler((0, 0, rotz))
        o.scale = scale
        _coll.objects.link(o)
        if colors and role in colors:
            rgb = tuple(int(c) for c in colors[role])
            o.material_slots[0].link = "OBJECT"
            o.material_slots[0].material = _material(role, rgb, name=f"{role}_{rgb}")


def house(by_name, rnd, x, y, front_neg=False, floors=None, wide=None):
    floors = floors or rnd.choice((2, 3, 3, 4))
    wide = rnd.random() < 0.45 if wide is None else wide
    name = f"Maison_{floors}E_{'Large' if wide else 'Etroite'}"
    w = (20 if wide else 12) * rnd.uniform(0.85, 1.12)
    plaster = rnd.choice(PLASTER)
    roof = rnd.choice(ROOF)
    colors = {
        "Enduit": plaster,
        "EnduitBas": lerp(plaster, (140, 128, 115), 0.18),
        "Toit": roof,
        "Bois": rnd.choice(TIMBER),
        "Volet": rnd.choice(SHUTTER),
    }
    skip = []
    if rnd.random() < 0.4:
        skip.append("Cheminee")
    if rnd.random() < 0.6:
        skip.append("Lucarne")
    place(by_name, name, (x, y, 0), math.pi if front_neg else 0.0, (w / (20 if wide else 12), 1, 1), colors, skip)
    return w


def setup_world(scene):
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            scene.render.engine = eng
            break
        except TypeError:
            continue
    try:
        scene.eevee.taa_render_samples = 48
    except AttributeError:
        pass
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.film_transparent = False
    world = bpy.data.worlds.new("Ciel")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.55, 0.68, 0.85, 1)
    bg.inputs["Strength"].default_value = 0.9
    scene.world = world
    sun = bpy.data.lights.new("Soleil", "SUN")
    sun.energy = 4.0
    sun.angle = math.radians(2)
    so = bpy.data.objects.new("Soleil", sun)
    so.rotation_euler = Euler((math.radians(52), 0, math.radians(-38)))
    _coll.objects.link(so)


def ground(size, z, rgb, name):
    me = bpy.data.meshes.new(name)
    s = size / 2
    me.from_pydata([(-s, -s, z), (s, -s, z), (s, s, z), (-s, s, z)], [], [(0, 1, 2, 3)])
    o = bpy.data.objects.new(name, me)
    me.materials.append(_material(name, rgb, name=name))
    _coll.objects.link(o)
    return o


def camera(scene, loc, target, lens=28):
    cam = bpy.data.cameras.new("Camera")
    cam.lens = lens
    cam.clip_end = 5000
    co = bpy.data.objects.new("Camera", cam)
    co.location = loc
    d = Vector(target) - Vector(loc)
    co.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    _coll.objects.link(co)
    scene.camera = co


def fresh(scene, name):
    global _coll
    if _coll is not None:
        for o in list(_coll.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.collections.remove(_coll)
    _coll = bpy.data.collections.new(name)
    scene.collection.children.link(_coll)
    setup_world(scene)


def wall_line(by_name, x, y0, y1, cannons=True):
    """Muraille le long de Y en x, face extérieure vers +X."""
    n = int((y1 - y0) / 34)
    for i in range(n):
        y = y0 + 17 + i * 34
        tower = i % 4 == 0
        asset = "Rempart_Contrefort" if i % 2 == 0 and not tower else "Rempart_Troncon"
        place(by_name, asset, (x, y, 0), -math.pi / 2)
        if tower:
            place(by_name, "Tour_Rempart", (x, y - 17, 0), -math.pi / 2)
        elif i % 4 == 2:
            place(by_name, "Banniere", (x - 16.5, y, 94), math.pi / 2, colors={"Toile": (140, 28, 32)})
        if cannons and i % 2 == 1:
            place(by_name, "Canon", (x + 3, y, 100.4), -math.pi / 2)


def render(scene, path):
    scene.render.filepath = os.path.abspath(path)
    bpy.ops.render.render(write_still=True)
    print("  aperçu :", path)


def render_all(by_name, out_dir, material_fn):
    global _material
    _material = material_fn
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    rnd = random.Random(812)

    # 1. Une rue du district, vue à hauteur d'homme vers la muraille.
    fresh(scene, "Vitrine_Rue")
    ground(1200, 0, (150, 138, 118), "Paves")
    ground(4000, -0.05, (104, 124, 80), "Herbe")
    for side, yrow in ((1, 22), (-1, -22)):
        x = -160
        while x < 60:
            w = house(by_name, rnd, x, yrow, front_neg=(side == 1))
            x += w + rnd.uniform(0.4, 1.5)
    place(by_name, "Fontaine", (-40, 0, 0))
    for i in range(3):
        place(by_name, "Etal", (-110 + i * 12, -6, 0), 0, colors={"Toile": CANVAS[i], "Fruits": (210, 90 + i * 40, 50)})
    place(by_name, "Arbre_Feuillu", (20, 8, 0), 0.4)
    for k in range(6):
        for side in (-1, 1):
            place(by_name, "Lanterne_Rue", (-150 + k * 36, side * 11, 0), 0 if side < 0 else math.pi)
    place(by_name, "Tonneaux", (-128, 12, 0), 0.3)
    place(by_name, "Caisses", (-58, -11.5, 0), 0.1)
    place(by_name, "Charrette", (-15, 10, 0), 1.4)
    place(by_name, "Puits", (-90, 8, 0))
    place(by_name, "Arbre_Feuillu", (-75, -10, 0), 1.2, (0.9, 0.9, 0.9))
    wall_line(by_name, 130, -255, 255)
    place(by_name, "Beffroi", (90, -95, 0))
    camera(scene, (-205, -4, 9), (60, 4, 32), lens=24)
    render(scene, os.path.join(out_dir, "apercu-rue.png"))

    # 2. La muraille vue de l'extérieur : contreforts, canons, porte.
    fresh(scene, "Vitrine_Muraille")
    ground(4000, 0, (104, 124, 80), "Herbe")
    wall_line(by_name, 0, -238, 230)
    place(by_name, "Rempart_Troncon", (0, -255 + 34 * 7 + 17 + 6, 0), -math.pi / 2, (46 / 34, 1, 1))
    for y in range(-120, 121, 34):
        place(by_name, "Rempart_Troncon", (-140, y, 0), -math.pi / 2)
    place(by_name, "Beffroi", (-120, 60, 0))
    for k in range(10):
        house(by_name, rnd, -40 - (k % 5) * 22, -100 + (k // 5) * 30 + rnd.uniform(-3, 3))
    for k in range(14):
        place(by_name, "Arbre_Sapin" if k % 3 else "Arbre_Feuillu", (60 + rnd.uniform(0, 140), rnd.uniform(-250, 250), 0), rnd.uniform(0, 6))
    camera(scene, (330, -260, 70), (0, 10, 60), lens=30)
    render(scene, os.path.join(out_dir, "apercu-muraille.png"))

    # 3. Catalogue : tous les modèles côte à côte.
    fresh(scene, "Vitrine_Catalogue")
    ground(4000, 0, (150, 138, 118), "Paves")
    small = ["Maison_2E_Etroite", "Maison_2E_Large", "Maison_3E_Etroite", "Maison_3E_Large",
             "Maison_4E_Etroite", "Maison_4E_Large", "Canon", "Etal", "Fontaine", "Arbre_Feuillu", "Arbre_Sapin",
             "Lanterne_Rue", "Tonneaux", "Caisses", "Charrette", "Puits"]
    x = -150
    for i, name in enumerate(small):
        colors = {"Enduit": PLASTER[i % 6], "EnduitBas": lerp(PLASTER[i % 6], (140, 128, 115), 0.18), "Toit": ROOF[i % 6]}
        place(by_name, name, (x, 0, 0), 0, colors=colors)
        x += {"Maison_2E_Large": 27, "Maison_3E_Large": 27, "Maison_4E_Large": 27}.get(name, 20 if i < 11 else 9)
    place(by_name, "Pont_Petit", (-120, -45, 0))
    place(by_name, "Pont_Large", (-60, -60, 0))
    place(by_name, "Porte_Arche", (10, -60, 0))
    place(by_name, "Rempart_Troncon", (70, -60, 0))
    place(by_name, "Rempart_Contrefort", (110, -60, 0))
    place(by_name, "TourDeGuet", (160, -60, -100))
    place(by_name, "Beffroi", (215, -60, 0))
    place(by_name, "Tour_Rempart", (110, -60, 0))
    place(by_name, "Banniere", (70, -60 + 16.5, 94), 0, colors={"Toile": (34, 64, 120)})
    camera(scene, (10, 260, 120), (30, -30, 30), lens=26)
    render(scene, os.path.join(out_dir, "apercu-catalogue.png"))
