"""
Renders a 3D showcase of all 17 generated GLB assets on an arena stage using Blender Cycles (CPU).
"""
import os
import math
import bpy

MODELS_DIR = "/home/antigravity/mineblast_godot/godot/assets/models"
OUT_PNG = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/172a35be-acf9-480e-a2f7-6b49044ee88d/mineblast_3d_showcase.png"

bpy.ops.wm.read_factory_settings(use_empty=True)

# World dark studio backdrop
world = bpy.data.worlds.new("StudioWorld")
bpy.context.scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (0.04, 0.06, 0.10, 1.0)
bg.inputs["Strength"].default_value = 0.8

# Arena floor plane
bpy.ops.mesh.primitive_plane_add(size=18, location=(0, 0, 0))
floor = bpy.context.active_object
fmat = bpy.data.materials.new("FloorMat")
fmat.use_nodes = True
bsdf = fmat.node_tree.nodes.get("Principled BSDF")
bsdf.inputs["Base Color"].default_value = (0.09, 0.12, 0.18, 1.0)
bsdf.inputs["Roughness"].default_value = 0.45
bsdf.inputs["Metallic"].default_value = 0.15
floor.data.materials.append(fmat)

# Arrange 17 models in 3 neat rows
layout = [
    # Row 1 (Front): Hero & Props
    ("player.glb", (-4.2, -2.0, 0), 1.15),
    ("bomb.glb", (-2.6, -2.0, 0), 1.1),
    ("mine.glb", (-1.1, -2.0, 0), 1.25),
    ("flag.glb", (0.4, -2.0, 0), 1.1),
    ("gem.glb", (1.8, -2.0, 0), 1.25),
    ("portal.glb", (3.5, -2.0, 0), 1.2),
    # Row 2 (Middle): Blocks & NPCs
    ("crate.glb", (-4.5, 0.1, 0), 1.0),
    ("pillar.glb", (-3.0, 0.1, 0), 1.0),
    ("enemy_charger.glb", (-1.4, 0.1, 0), 1.1),
    ("enemy_sapper.glb", (0.1, 0.1, 0), 1.1),
    ("enemy_shielder.glb", (1.6, 0.1, 0), 1.1),
    ("enemy_slime.glb", (3.2, 0.1, 0), 1.15),
    # Row 3 (Back): Extraction NPCs & Boss
    ("enemy_miner.glb", (-3.6, 2.3, 0), 1.15),
    ("enemy_thief.glb", (-2.0, 2.3, 0), 1.15),
    ("enemy_guard.glb", (-0.4, 2.3, 0), 1.15),
    ("boss_mech.glb", (1.8, 2.5, 0), 1.35),
    ("crystal_illusion.glb", (3.8, 2.3, 0), 1.25),
]

for fname, loc, sc in layout:
    path = os.path.join(MODELS_DIR, fname)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new_objs = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in new_objs if o.parent is None]
    for r in roots:
        r.location = loc
        r.scale = (sc, sc, sc)
        # Rotate slightly toward camera (-Y)
        r.rotation_euler = (0, 0, math.radians(-165))

# 3-Point Lighting
def add_light(name, ltype, loc, energy, size=4.0, color=(1, 1, 1)):
    ldata = bpy.data.lights.new(name=name, type=ltype)
    ldata.energy = energy
    ldata.color = color
    if ltype == 'AREA':
        ldata.size = size
    lobj = bpy.data.objects.new(name=name, object_data=ldata)
    bpy.context.collection.objects.link(lobj)
    lobj.location = loc
    direction = (-loc[0], -loc[1], -loc[2] + 0.5)
    from mathutils import Vector
    lobj.rotation_euler = Vector(direction).to_track_quat('-Z', 'Y').to_euler()

add_light("Key", 'AREA', (6, -7, 8), 450, 5.0, (1.0, 0.96, 0.90))
add_light("Fill", 'AREA', (-7, -5, 5), 220, 6.0, (0.65, 0.80, 1.0))
add_light("Rim", 'AREA', (0, 8, 6), 320, 6.0, (0.5, 0.85, 1.0))

# Camera
cam_data = bpy.data.cameras.new("Cam")
cam_data.lens = 38
cam_obj = bpy.data.objects.new("Cam", cam_data)
bpy.context.collection.objects.link(cam_obj)
cam_obj.location = (0.0, -9.2, 5.6)
from mathutils import Vector
cam_obj.rotation_euler = (Vector((0.0, 0.3, 0.6)) - cam_obj.location).to_track_quat('-Z', 'Y').to_euler()
bpy.context.scene.camera = cam_obj

# Cycles CPU fast preview render
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = 16
scene.cycles.use_denoising = False
scene.render.resolution_x = 1280
scene.render.resolution_y = 720
scene.render.filepath = OUT_PNG
scene.render.image_settings.file_format = 'PNG'

bpy.ops.render.render(write_still=True)
print("[RENDERED]", OUT_PNG)
