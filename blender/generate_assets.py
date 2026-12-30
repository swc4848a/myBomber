"""
Blender 4.0+ Procedural 3D Asset Generator for MINEBLAST: SWEEPER PROTOCOL
Generates 17 stylized PBR .glb models directly into ../godot/assets/models/
Run: blender --background --python generate_assets.py
"""
import os
import math
import bpy
import bmesh
from mathutils import Vector, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "godot", "assets", "models"))
os.makedirs(OUT_DIR, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, base_color, metallic=0.0, roughness=0.45, emission=None, emission_strength=0.0, alpha=1.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*base_color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None and emission_strength > 0.0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
            bsdf.inputs["Emission Strength"].default_value = emission_strength
        elif "Emission" in bsdf.inputs:
            bsdf.inputs["Emission"].default_value = (*emission, 1.0)
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        mat.blend_method = 'BLEND'
    return mat


def add_obj(name, prim_fn, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1), mat=None, smooth=True):
    prim_fn()
    obj = bpy.context.active_object
    obj.name = name
    obj.location = loc
    obj.rotation_euler = rot
    obj.scale = scale
    if mat:
        obj.data.materials.append(mat)
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    return obj


def add_cube(name, loc=(0, 0, 0), scale=(1, 1, 1), rot=(0, 0, 0), mat=None, bevel=0.06):
    obj = add_obj(name, lambda: bpy.ops.mesh.primitive_cube_add(size=1.0), loc, rot, scale, mat, smooth=False)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", 'BEVEL')
        mod.width = bevel
        mod.segments = 2
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def add_sphere(name, radius=0.5, loc=(0, 0, 0), scale=(1, 1, 1), mat=None, segs=20):
    return add_obj(name, lambda: bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=12, radius=radius), loc, (0, 0, 0), scale, mat, smooth=True)


def add_cyl(name, radius=0.3, depth=1.0, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1), mat=None, verts=16):
    return add_obj(name, lambda: bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth), loc, rot, scale, mat, smooth=True)


def add_cone(name, r1=0.3, r2=0.0, depth=0.6, loc=(0, 0, 0), rot=(0, 0, 0), mat=None, verts=12):
    return add_obj(name, lambda: bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth), loc, rot, (1, 1, 1), mat, smooth=True)


def add_torus(name, major=0.5, minor=0.08, loc=(0, 0, 0), rot=(0, 0, 0), mat=None):
    return add_obj(name, lambda: bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=24, minor_segments=10), loc, rot, (1, 1, 1), mat, smooth=True)


def export_glb(filename):
    path = os.path.join(OUT_DIR, filename)
    bpy.ops.object.select_all(action='SELECT')
    objs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    if objs:
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        if len(objs) > 1:
            bpy.ops.object.join()
        bpy.context.active_object.name = os.path.splitext(filename)[0]
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format='GLB',
        use_selection=True,
        export_yup=True,
        export_apply=True
    )
    print(f"[EXPORTED] {filename}")


# ==================== 1. PLAYER (Bomber-Sapper Hero) ====================
def build_player():
    clear_scene()
    m_suit = make_mat("Suit", (0.14, 0.45, 0.92), roughness=0.35)
    m_helm = make_mat("Helm", (0.95, 0.97, 1.0), roughness=0.25)
    m_visor = make_mat("Visor", (0.08, 0.85, 0.98), metallic=0.2, roughness=0.1, emission=(0.08, 0.85, 0.98), emission_strength=1.8)
    m_pack = make_mat("Pack", (0.95, 0.62, 0.12), metallic=0.2, roughness=0.4)
    m_boot = make_mat("Boot", (0.15, 0.18, 0.24), roughness=0.5)
    # Boots
    add_cube("BootL", (-0.16, 0, 0.12), (0.2, 0.28, 0.22), mat=m_boot, bevel=0.04)
    add_cube("BootR", (0.16, 0, 0.12), (0.2, 0.28, 0.22), mat=m_boot, bevel=0.04)
    # Torso
    add_cyl("Torso", 0.28, 0.48, (0, 0, 0.46), mat=m_suit)
    # Backpack
    add_cube("Backpack", (0, -0.26, 0.50), (0.34, 0.22, 0.36), mat=m_pack, bevel=0.05)
    # Head / Helmet
    add_sphere("Helmet", 0.30, (0, 0, 0.90), mat=m_helm)
    # Visor (faces +Y in Blender -> -Z in Godot)
    add_cube("Visor", (0, 0.22, 0.91), (0.38, 0.16, 0.17), mat=m_visor, bevel=0.04)
    # Antenna
    add_cyl("AntStem", 0.025, 0.24, (0, 0, 1.24), mat=m_boot)
    add_sphere("AntTip", 0.065, (0, 0, 1.38), mat=m_pack)
    export_glb("player.glb")


# ==================== 2. BOMB ====================
def build_bomb():
    clear_scene()
    m_body = make_mat("BombBody", (0.10, 0.12, 0.16), metallic=0.65, roughness=0.25)
    m_brass = make_mat("Brass", (0.85, 0.65, 0.20), metallic=0.85, roughness=0.3)
    m_fuse = make_mat("Fuse", (0.75, 0.62, 0.45), roughness=0.8)
    m_spark = make_mat("Spark", (1.0, 0.4, 0.05), emission=(1.0, 0.35, 0.05), emission_strength=4.0)
    add_sphere("Body", 0.36, (0, 0, 0.38), mat=m_body)
    add_cyl("Collar", 0.13, 0.12, (0, 0, 0.74), mat=m_brass)
    add_cyl("Fuse", 0.03, 0.22, (0.04, 0, 0.86), rot=(0, 0.35, 0), mat=m_fuse)
    add_sphere("Spark", 0.08, (0.09, 0, 0.97), mat=m_spark)
    export_glb("bomb.glb")


# ==================== 3. LANDMINE ====================
def build_mine():
    clear_scene()
    m_metal = make_mat("MineMetal", (0.20, 0.22, 0.26), metallic=0.75, roughness=0.35)
    m_led = make_mat("MineLED", (1.0, 0.1, 0.1), emission=(1.0, 0.08, 0.08), emission_strength=4.5)
    add_cyl("Disk", 0.36, 0.16, (0, 0, 0.10), mat=m_metal)
    add_cyl("Core", 0.14, 0.12, (0, 0, 0.20), mat=m_led)
    for i in range(6):
        ang = i * (math.pi * 2 / 6)
        add_cone(f"Spike{i}", 0.06, 0.01, 0.16,
                 (math.cos(ang) * 0.34, math.sin(ang) * 0.34, 0.14),
                 (0, math.pi / 2, ang), mat=m_metal)
    export_glb("mine.glb")


# ==================== 4. DESTRUCTIBLE CRATE ====================
def build_crate():
    clear_scene()
    m_wood = make_mat("Wood", (0.68, 0.40, 0.20), roughness=0.75)
    m_trim = make_mat("Trim", (0.45, 0.25, 0.12), roughness=0.65)
    add_cube("Core", (0, 0, 0.46), (0.88, 0.88, 0.88), mat=m_wood, bevel=0.04)
    add_cube("BandH", (0, 0, 0.46), (0.94, 0.94, 0.16), mat=m_trim, bevel=0.02)
    add_cube("BandV1", (0, 0, 0.46), (0.94, 0.16, 0.92), mat=m_trim, bevel=0.02)
    add_cube("BandV2", (0, 0, 0.46), (0.16, 0.94, 0.92), mat=m_trim, bevel=0.02)
    export_glb("crate.glb")


# ==================== 5. INDESTRUCTIBLE PILLAR ====================
def build_pillar():
    clear_scene()
    m_steel = make_mat("Steel", (0.28, 0.33, 0.42), metallic=0.7, roughness=0.35)
    m_cap = make_mat("SteelCap", (0.42, 0.48, 0.58), metallic=0.8, roughness=0.25)
    m_stripe = make_mat("Hazard", (0.95, 0.72, 0.10), roughness=0.4)
    add_cube("Base", (0, 0, 0.52), (0.92, 0.92, 1.04), mat=m_steel, bevel=0.06)
    add_cube("Cap", (0, 0, 1.06), (0.98, 0.98, 0.14), mat=m_cap, bevel=0.03)
    add_cube("Stripe", (0, 0, 0.18), (0.96, 0.96, 0.12), mat=m_stripe, bevel=0.01)
    export_glb("pillar.glb")


# ==================== 6. FLAG ====================
def build_flag():
    clear_scene()
    m_pole = make_mat("Pole", (0.8, 0.85, 0.9), metallic=0.8, roughness=0.2)
    m_cloth = make_mat("Cloth", (0.95, 0.15, 0.2), roughness=0.4, emission=(0.95, 0.12, 0.15), emission_strength=0.6)
    add_cyl("Base", 0.20, 0.08, (0, 0, 0.04), mat=m_pole)
    add_cyl("Pole", 0.035, 1.05, (0, 0, 0.54), mat=m_pole)
    add_cube("Pennant", (0.24, 0, 0.86), (0.46, 0.05, 0.30), mat=m_cloth, bevel=0.01)
    export_glb("flag.glb")


# ==================== 7. GEM ====================
def build_gem():
    clear_scene()
    m_gem = make_mat("Gem", (0.12, 0.88, 1.0), metallic=0.1, roughness=0.08, emission=(0.1, 0.75, 1.0), emission_strength=2.2)
    add_cone("Top", 0.26, 0.0, 0.32, (0, 0, 0.56), mat=m_gem, verts=6)
    add_cone("Bot", 0.26, 0.0, 0.32, (0, 0, 0.24), rot=(math.pi, 0, 0), mat=m_gem, verts=6)
    export_glb("gem.glb")


# ==================== 8. EXTRACTION PORTAL ====================
def build_portal():
    clear_scene()
    m_ring = make_mat("Ring", (0.15, 0.22, 0.28), metallic=0.8, roughness=0.3)
    m_glow = make_mat("PortalGlow", (0.1, 0.95, 0.45), emission=(0.1, 1.0, 0.45), emission_strength=3.5, alpha=0.75)
    add_torus("OuterRing", 0.46, 0.07, (0, 0, 0.08), mat=m_ring)
    add_torus("InnerGlow", 0.34, 0.05, (0, 0, 0.14), mat=m_glow)
    add_cyl("Beam", 0.30, 0.06, (0, 0, 0.05), mat=m_glow)
    export_glb("portal.glb")


# ==================== 9. ENEMY: CHARGER BOAR ====================
def build_charger():
    clear_scene()
    m_body = make_mat("BoarBody", (0.62, 0.18, 0.14), roughness=0.45)
    m_tusk = make_mat("Tusk", (0.96, 0.92, 0.78), roughness=0.3)
    m_eye = make_mat("Eye", (1.0, 0.85, 0.1), emission=(1.0, 0.75, 0.0), emission_strength=3.0)
    add_cube("Body", (0, 0, 0.38), (0.60, 0.74, 0.50), mat=m_body, bevel=0.10)
    add_cone("TuskL", 0.08, 0.01, 0.34, (-0.20, 0.44, 0.30), rot=(-1.2, 0, 0.25), mat=m_tusk)
    add_cone("TuskR", 0.08, 0.01, 0.34, (0.20, 0.44, 0.30), rot=(-1.2, 0, -0.25), mat=m_tusk)
    add_sphere("EyeL", 0.06, (-0.14, 0.36, 0.48), mat=m_eye)
    add_sphere("EyeR", 0.06, (0.14, 0.36, 0.48), mat=m_eye)
    export_glb("enemy_charger.glb")


# ==================== 10. ENEMY: SAPPER BOT ====================
def build_sapper():
    clear_scene()
    m_yellow = make_mat("SapperY", (0.94, 0.74, 0.12), metallic=0.3, roughness=0.35)
    m_dark = make_mat("SapperD", (0.18, 0.20, 0.24), metallic=0.7, roughness=0.4)
    m_eye = make_mat("Eye", (0.2, 0.95, 0.3), emission=(0.2, 1.0, 0.3), emission_strength=2.5)
    add_cyl("Body", 0.28, 0.52, (0, 0, 0.36), mat=m_yellow)
    add_cube("Belt", (0, 0, 0.22), (0.62, 0.62, 0.12), mat=m_dark, bevel=0.02)
    add_sphere("Lens", 0.11, (0, 0.26, 0.44), mat=m_eye)
    add_cyl("Arm", 0.05, 0.36, (0.32, 0.12, 0.42), rot=(0.8, 0, 0), mat=m_dark)
    export_glb("enemy_sapper.glb")


# ==================== 11. ENEMY: SHIELDER KNIGHT ====================
def build_shielder():
    clear_scene()
    m_armor = make_mat("Armor", (0.34, 0.38, 0.48), metallic=0.82, roughness=0.28)
    m_shield = make_mat("Shield", (0.18, 0.52, 0.85), metallic=0.75, roughness=0.25)
    m_visor = make_mat("Visor", (1.0, 0.2, 0.2), emission=(1.0, 0.15, 0.15), emission_strength=3.0)
    add_cube("Body", (0, -0.05, 0.46), (0.56, 0.46, 0.72), mat=m_armor, bevel=0.06)
    add_cube("Shield", (0, 0.32, 0.46), (0.76, 0.14, 0.78), mat=m_shield, bevel=0.04)
    add_cube("Visor", (0, 0.18, 0.70), (0.34, 0.08, 0.08), mat=m_visor, bevel=0.01)
    export_glb("enemy_shielder.glb")


# ==================== 12. ENEMY: SLIME ====================
def build_slime():
    clear_scene()
    m_slime = make_mat("Slime", (0.18, 0.92, 0.32), roughness=0.12, emission=(0.1, 0.6, 0.2), emission_strength=0.6, alpha=0.85)
    m_eye = make_mat("SlimeEye", (0.05, 0.05, 0.08), roughness=0.1)
    add_sphere("Blob", 0.38, (0, 0, 0.30), scale=(1.1, 1.1, 0.78), mat=m_slime)
    add_sphere("EyeL", 0.065, (-0.14, 0.30, 0.36), mat=m_eye)
    add_sphere("EyeR", 0.065, (0.14, 0.30, 0.36), mat=m_eye)
    export_glb("enemy_slime.glb")


# ==================== 13. ENEMY: GOBLIN MINER ====================
def build_miner():
    clear_scene()
    m_skin = make_mat("GobSkin", (0.32, 0.65, 0.24), roughness=0.6)
    m_helm = make_mat("MinHelm", (0.96, 0.76, 0.12), roughness=0.3)
    m_lamp = make_mat("Lamp", (1.0, 0.95, 0.6), emission=(1.0, 0.95, 0.5), emission_strength=3.5)
    add_cyl("Body", 0.24, 0.44, (0, 0, 0.30), mat=m_skin)
    add_sphere("Head", 0.24, (0, 0, 0.66), mat=m_skin)
    add_sphere("Helmet", 0.27, (0, 0, 0.74), scale=(1.0, 1.0, 0.65), mat=m_helm)
    add_cyl("Lamp", 0.07, 0.10, (0, 0.24, 0.78), rot=(math.pi / 2, 0, 0), mat=m_lamp)
    export_glb("enemy_miner.glb")


# ==================== 14. ENEMY: BOMB THIEF ====================
def build_thief():
    clear_scene()
    m_coat = make_mat("Coat", (0.85, 0.36, 0.12), roughness=0.5)
    m_mask = make_mat("Mask", (0.12, 0.12, 0.16), roughness=0.4)
    m_eye = make_mat("Eye", (1.0, 0.9, 0.2), emission=(1.0, 0.9, 0.2), emission_strength=2.2)
    add_cone("Cloak", 0.32, 0.12, 0.68, (0, 0, 0.38), mat=m_coat)
    add_sphere("Head", 0.22, (0, 0, 0.78), mat=m_mask)
    add_cone("EarL", 0.07, 0.01, 0.20, (-0.14, 0, 0.98), rot=(0, -0.25, 0), mat=m_coat)
    add_cone("EarR", 0.07, 0.01, 0.20, (0.14, 0, 0.98), rot=(0, 0.25, 0), mat=m_coat)
    add_sphere("EyeL", 0.045, (-0.08, 0.20, 0.80), mat=m_eye)
    add_sphere("EyeR", 0.045, (0.08, 0.20, 0.80), mat=m_eye)
    export_glb("enemy_thief.glb")


# ==================== 15. ENEMY: DUNGEON GUARD ====================
def build_guard():
    clear_scene()
    m_body = make_mat("GuardBody", (0.22, 0.24, 0.34), metallic=0.8, roughness=0.25)
    m_radar = make_mat("Radar", (0.2, 0.85, 1.0), emission=(0.15, 0.85, 1.0), emission_strength=3.0)
    add_cyl("Torso", 0.30, 0.66, (0, 0, 0.40), mat=m_body)
    add_sphere("Dome", 0.28, (0, 0, 0.76), mat=m_body)
    add_torus("Scanner", 0.34, 0.04, (0, 0, 0.78), mat=m_radar)
    export_glb("enemy_guard.glb")


# ==================== 16. BOSS MECH (Multi-Boss Core) ====================
def build_boss():
    clear_scene()
    m_hull = make_mat("BossHull", (0.22, 0.16, 0.26), metallic=0.78, roughness=0.28)
    m_core = make_mat("BossCore", (1.0, 0.15, 0.25), emission=(1.0, 0.12, 0.2), emission_strength=4.0)
    m_gold = make_mat("BossGold", (0.95, 0.70, 0.15), metallic=0.85, roughness=0.25)
    add_cube("Chassis", (0, 0, 0.72), (1.25, 1.25, 1.15), mat=m_hull, bevel=0.14)
    add_sphere("CoreEye", 0.34, (0, 0.56, 0.78), mat=m_core)
    add_torus("Ring", 0.86, 0.09, (0, 0, 0.72), mat=m_gold)
    add_cone("HornL", 0.18, 0.02, 0.55, (-0.56, 0.25, 1.38), rot=(0.3, -0.35, 0), mat=m_gold)
    add_cone("HornR", 0.18, 0.02, 0.55, (0.56, 0.25, 1.38), rot=(0.3, 0.35, 0), mat=m_gold)
    export_glb("boss_mech.glb")


# ==================== 17. ILLUSION CRYSTAL ====================
def build_crystal():
    clear_scene()
    m_crys = make_mat("Crystal", (0.76, 0.30, 1.0), metallic=0.2, roughness=0.1, emission=(0.72, 0.25, 1.0), emission_strength=3.8)
    add_cone("Top", 0.30, 0.0, 0.50, (0, 0, 0.85), mat=m_crys, verts=4)
    add_cone("Bot", 0.30, 0.0, 0.50, (0, 0, 0.35), rot=(math.pi, 0, 0), mat=m_crys, verts=4)
    export_glb("crystal_illusion.glb")


if __name__ == "__main__":
    builders = [
        build_player, build_bomb, build_mine, build_crate, build_pillar,
        build_flag, build_gem, build_portal, build_charger, build_sapper,
        build_shielder, build_slime, build_miner, build_thief, build_guard,
        build_boss, build_crystal
    ]
    for fn in builders:
        fn()
    print(f"\n[DONE] Generated {len(builders)} GLB assets in {OUT_DIR}")
