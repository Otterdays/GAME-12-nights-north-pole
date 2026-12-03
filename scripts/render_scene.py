"""Headless Blender 5.x renderer for 12 Nights at the North Pole visual critique.

Reads preview/scene.json (exported directly from our real Luau builders via Lune),
reconstructs every Roblox primitive/material/PointLight in Blender Cycles with Arctic
Blue-Hour twilight lighting and soft fog, and renders diagnostic PNG views + a
2x3 contact sheet to preview/.

Usage:
    blender --background --python scripts/render_scene.py
"""

from __future__ import annotations

import json
import math
import os
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

REPO_ROOT = Path(__file__).resolve().parent.parent
SCENE_JSON = REPO_ROOT / "preview" / "scene.json"
OUT_DIR = REPO_ROOT / "preview"

# Roblox right-handed Y-up (X, Y, Z) -> Blender right-handed Z-up (X, -Z, Y)
B_MAT = Matrix(((1.0, 0.0, 0.0), (0.0, 0.0, -1.0), (0.0, 1.0, 0.0)))
B_MAT_T = B_MAT.transposed()


def rbx_vec(v: list[float]) -> Vector:
    return Vector((v[0], -v[2], v[1]))


def rbx_cf_to_blender(cf: list[float]) -> Matrix:
    px, py, pz, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf
    r_rbx = Matrix(((r00, r01, r02), (r10, r11, r12), (r20, r21, r22)))
    r_bl = B_MAT @ r_rbx @ B_MAT_T
    m = r_bl.to_4x4()
    m.translation = Vector((px, -pz, py))
    return m


def make_unit_meshes() -> dict[str, bpy.types.Mesh]:
    """Create shared unit meshes in Roblox-local-mapped-to-Blender space."""
    meshes: dict[str, bpy.types.Mesh] = {}

    # 1. Block: 1x1x1 cube centered at origin
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    m = bpy.data.meshes.new("UnitBlock")
    bm.to_mesh(m)
    bm.free()
    meshes["Block"] = m

    # 2. Cylinder: Roblox cylinders have length along local X (mapped to Blender X),
    # diameter along Y & Z. Blender create_cone uses Z axis, so rotate +90deg around Y.
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=20,
        radius1=0.5,
        radius2=0.5,
        depth=1.0,
        matrix=Matrix.Rotation(math.pi * 0.5, 4, "Y"),
    )
    m = bpy.data.meshes.new("UnitCylinder")
    bm.to_mesh(m)
    bm.free()
    meshes["Cylinder"] = m

    # 3. Sphere / Ellipsoid: unit diameter (radius 0.5)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=0.5)
    m = bpy.data.meshes.new("UnitSphere")
    bm.to_mesh(m)
    bm.free()
    meshes["Ball"] = m
    meshes["Ellipsoid"] = m

    # 4. Roblox WedgePart:
    # In Roblox local space: X in [-.5,.5], Y in [-.5,.5], Z in [-.5,.5].
    # Tall back face at +Z (y=-.5 to +.5), low edge at -Z (y=-.5).
    # Mapped via B_MAT (x, y, z) -> (x, -z, y):
    #   +Z (tall back) -> -Y in Blender
    #   -Z (low front) -> +Y in Blender
    #   +Y (top)       -> +Z in Blender
    bm = bmesh.new()
    verts_rbx = [
        (-0.5, -0.5, -0.5),  # 0: front-left-bottom
        (0.5, -0.5, -0.5),   # 1: front-right-bottom
        (0.5, -0.5, 0.5),    # 2: back-right-bottom
        (-0.5, -0.5, 0.5),   # 3: back-left-bottom
        (0.5, 0.5, 0.5),     # 4: back-right-top
        (-0.5, 0.5, 0.5),    # 5: back-left-top
    ]
    bverts = [bm.verts.new(rbx_vec(list(v))) for v in verts_rbx]
    bm.faces.new((bverts[0], bverts[1], bverts[2], bverts[3]))  # bottom
    bm.faces.new((bverts[3], bverts[2], bverts[4], bverts[5]))  # back (+Z)
    bm.faces.new((bverts[0], bverts[5], bverts[4], bverts[1]))  # slope
    bm.faces.new((bverts[0], bverts[3], bverts[5]))             # left (-X)
    bm.faces.new((bverts[1], bverts[4], bverts[2]))             # right (+X)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m = bpy.data.meshes.new("UnitWedge")
    bm.to_mesh(m)
    bm.free()
    meshes["Wedge"] = m

    # 5. Roblox CornerWedgePart: apex at (+0.5, +0.5, -0.5)
    bm = bmesh.new()
    cw_verts_rbx = [
        (-0.5, -0.5, -0.5),  # 0: front-left-bottom
        (0.5, -0.5, -0.5),   # 1: front-right-bottom
        (0.5, -0.5, 0.5),    # 2: back-right-bottom
        (-0.5, -0.5, 0.5),   # 3: back-left-bottom
        (0.5, 0.5, -0.5),    # 4: apex (+X, +Y, -Z)
    ]
    cverts = [bm.verts.new(rbx_vec(list(v))) for v in cw_verts_rbx]
    bm.faces.new((cverts[0], cverts[1], cverts[2], cverts[3]))
    bm.faces.new((cverts[1], cverts[4], cverts[2]))
    bm.faces.new((cverts[0], cverts[4], cverts[1]))
    bm.faces.new((cverts[0], cverts[3], cverts[4]))
    bm.faces.new((cverts[3], cverts[2], cverts[4]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    m = bpy.data.meshes.new("UnitCornerWedge")
    bm.to_mesh(m)
    bm.free()
    meshes["CornerWedge"] = m

    # 6. Stylized Cone (8-sided tapered flame tongue along Roblox +Y / Blender +Z)
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=True,
        segments=8,
        radius1=0.5,
        radius2=0.04,
        depth=1.0,
    )
    m = bpy.data.meshes.new("UnitCone")
    bm.to_mesh(m)
    bm.free()
    meshes["Cone"] = m

    return meshes


def srgb_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def get_material(
    cache: dict[tuple, bpy.types.Material],
    mat_name: str,
    color: list[float],
    transparency: float,
) -> bpy.types.Material:
    key = (
        mat_name,
        round(color[0], 2),
        round(color[1], 2),
        round(color[2], 2),
        round(transparency, 2),
    )
    if key in cache:
        return cache[key]

    mat = bpy.data.materials.new(name=f"M_{mat_name}_{len(cache)}")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    lin = (srgb_to_linear(color[0]), srgb_to_linear(color[1]), srgb_to_linear(color[2]), 1.0)
    bsdf.inputs["Base Color"].default_value = lin

    if mat_name == "Neon":
        # Preserve rich chromatic saturation under AgX tone mapping (avoid pastel salmon/peach clip)
        sat_lin = (lin[0] ** 1.18, lin[1] ** 1.18, lin[2] ** 1.18, 1.0)
        alpha = max(0.04, 1.0 - transparency)
        bsdf.inputs["Base Color"].default_value = sat_lin
        bsdf.inputs["Emission Color"].default_value = sat_lin
        bsdf.inputs["Emission Strength"].default_value = 2.8 * alpha
        bsdf.inputs["Roughness"].default_value = 0.25
        if transparency > 0.02:
            bsdf.inputs["Alpha"].default_value = alpha
    elif mat_name == "ForceField":
        opaque = max(0.08, 1.0 - transparency)
        bsdf.inputs["Emission Color"].default_value = lin
        bsdf.inputs["Emission Strength"].default_value = 0.95 * opaque
        bsdf.inputs["Alpha"].default_value = max(0.08, opaque * 0.62)
        bsdf.inputs["Roughness"].default_value = 0.15
    elif mat_name == "Metal":
        bsdf.inputs["Metallic"].default_value = 0.85
        bsdf.inputs["Roughness"].default_value = 0.32
    elif mat_name in ("Ice", "Glass"):
        bsdf.inputs["Roughness"].default_value = 0.12
        bsdf.inputs["Alpha"].default_value = max(0.35, 1.0 - transparency)
    elif mat_name == "Snow":
        bsdf.inputs["Roughness"].default_value = 0.82
    elif mat_name in ("Wood", "WoodPlanks", "Fabric", "Leather", "LeafyGrass"):
        bsdf.inputs["Roughness"].default_value = 0.88
    else:
        bsdf.inputs["Roughness"].default_value = 0.72

    if transparency > 0.02 and mat_name not in ("Neon", "ForceField", "Ice", "Glass"):
        bsdf.inputs["Alpha"].default_value = max(0.05, 1.0 - transparency)

    cache[key] = mat
    return mat


def setup_world_and_compositor(scene: bpy.types.Scene) -> dict:
    world = bpy.data.worlds.new("NorthPoleWorld")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()

    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")

    ramp.color_ramp.elements.new(0.18)
    nt.links.new(tex_coord.outputs["Generated"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])

    sun_data = bpy.data.lights.new("ArcticSun", type="SUN")
    sun_data.angle = math.radians(12)
    sun_obj = bpy.data.objects.new("ArcticSun", sun_data)
    sun_obj.rotation_euler = (math.radians(52), math.radians(18), math.radians(32))
    scene.collection.objects.link(sun_obj)

    # Atmospheric Mist Pass compositor (mimics Roblox Atmosphere Haze without volume noise)
    scene.view_layers[0].use_pass_mist = True
    ng = bpy.data.node_groups.new("NorthPoleMistComp", "CompositorNodeTree")
    scene.compositing_node_group = ng
    ng.interface.new_socket(name="Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    rl = ng.nodes.new("CompositorNodeRLayers")
    mul = ng.nodes.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    mix = ng.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    comp_out = ng.nodes.new("NodeGroupOutput")

    ng.links.new(rl.outputs["Mist"], mul.inputs[0])
    ng.links.new(mul.outputs["Value"], mix.inputs[0])
    ng.links.new(rl.outputs["Image"], mix.inputs[6])
    ng.links.new(mix.outputs[2], comp_out.inputs[0])

    # Optional cold-blue rim + cool moonlight key fill enabled strictly for Shot 6 (Blizzard Night Stalker)
    rim_data = bpy.data.lights.new("NutcrackerRim", type="POINT")
    rim_data.color = (0.38, 0.64, 1.0)
    rim_data.energy = 850.0
    rim_data.shadow_soft_size = 1.6
    rim_obj = bpy.data.objects.new("NutcrackerRim", rim_data)
    rim_obj.location = rbx_vec([30.5, 9.8, -30.5])
    rim_obj.hide_render = True
    scene.collection.objects.link(rim_obj)

    fill_data = bpy.data.lights.new("NutcrackerMoonFill", type="POINT")
    fill_data.color = (0.48, 0.70, 1.0)
    fill_data.energy = 210.0
    fill_data.shadow_soft_size = 2.0
    fill_obj = bpy.data.objects.new("NutcrackerMoonFill", fill_data)
    fill_obj.location = rbx_vec([19.5, 8.5, -14.0])
    fill_obj.hide_render = True
    scene.collection.objects.link(fill_obj)

    return {
        "world": world,
        "ramp": ramp,
        "bg": bg,
        "sun_data": sun_data,
        "mist_mul": mul,
        "mist_mix": mix,
        "rim_obj": rim_obj,
        "fill_obj": fill_obj,
    }


def apply_mood(rig: dict, mood: str, use_rim: bool) -> None:
    world = rig["world"]
    ramp = rig["ramp"]
    bg = rig["bg"]
    sun_data = rig["sun_data"]
    mist_mul = rig["mist_mul"]
    mist_mix = rig["mist_mix"]
    rig["rim_obj"].hide_render = not use_rim
    rig["fill_obj"].hide_render = not use_rim

    if mood == "blizzard_night":
        ramp.color_ramp.elements[0].position = 0.0
        ramp.color_ramp.elements[0].color = (0.018, 0.036, 0.082, 1.0)
        ramp.color_ramp.elements[1].position = 0.18
        ramp.color_ramp.elements[1].color = (0.009, 0.02, 0.052, 1.0)
        ramp.color_ramp.elements[2].position = 0.65
        ramp.color_ramp.elements[2].color = (0.004, 0.008, 0.024, 1.0)
        bg.inputs["Strength"].default_value = 0.42
        sun_data.energy = 0.38
        sun_data.color = (0.48, 0.68, 1.0)
        world.mist_settings.start = 28.0
        world.mist_settings.depth = 145.0
        world.mist_settings.falloff = "QUADRATIC"
        mist_mul.inputs[1].default_value = 0.58
        mist_mix.inputs[7].default_value = (0.02, 0.042, 0.09, 1.0)
    else:
        ramp.color_ramp.elements[0].position = 0.0
        ramp.color_ramp.elements[0].color = (0.075, 0.135, 0.26, 1.0)
        ramp.color_ramp.elements[1].position = 0.18
        ramp.color_ramp.elements[1].color = (0.042, 0.082, 0.175, 1.0)
        ramp.color_ramp.elements[2].position = 0.65
        ramp.color_ramp.elements[2].color = (0.014, 0.026, 0.07, 1.0)
        bg.inputs["Strength"].default_value = 1.02
        sun_data.energy = 1.1
        sun_data.color = (0.64, 0.78, 1.0)
        world.mist_settings.start = 48.0
        world.mist_settings.depth = 175.0
        world.mist_settings.falloff = "QUADRATIC"
        mist_mul.inputs[1].default_value = 0.42
        mist_mix.inputs[7].default_value = (0.055, 0.105, 0.21, 1.0)


def look_at_camera(cam_obj: bpy.types.Object, eye: Vector, target: Vector, fov_deg: float = 65.0) -> None:
    cam_obj.location = eye
    direction = target - eye
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam_obj.data.lens_unit = "FOV"
    cam_obj.data.angle = math.radians(fov_deg)
    cam_obj.data.clip_start = 0.5
    cam_obj.data.clip_end = 900.0


def main() -> None:
    if not SCENE_JSON.exists():
        print(f"Missing {SCENE_JSON}; run `lune run scripts/export_scene` first.", file=sys.stderr)
        sys.exit(1)

    data = json.loads(SCENE_JSON.read_text())
    hub_o = data["hubOrigin"]

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 1
    scene.cycles.transmission_bounces = 2
    scene.cycles.transparent_max_bounces = 4
    scene.render.resolution_x = 800
    scene.render.resolution_y = 450
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = 0.25

    mood_rig = setup_world_and_compositor(scene)
    meshes = make_unit_meshes()
    mat_cache: dict[tuple, bpy.types.Material] = {}

    for idx, item in enumerate(data["parts"]):
        shape = item["shape"]
        mesh = meshes.get(shape, meshes["Block"])
        obj = bpy.data.objects.new(f"P_{idx}_{item['name']}", mesh)
        sx, sy, sz = item["size"]
        if shape == "Ball":
            d = min(sx, sy, sz)
            scale_vec = Vector((d, d, d))
        else:
            # Roblox local (sx, sy, sz) mapped through B_MAT -> Blender local (sx, sz, sy)
            scale_vec = Vector((sx, sz, sy))
        mat_cf = rbx_cf_to_blender(item["cf"])
        obj.matrix_world = mat_cf @ Matrix.Diagonal((scale_vec.x, scale_vec.y, scale_vec.z, 1.0))
        mat = get_material(mat_cache, item["material"], item["color"], item["transparency"])
        # Share one mesh copy per (shape, material) pair so 5,000+ parts stay tiny in memory
        mesh_copy_key = (shape, mat.name)
        if mesh_copy_key not in meshes:
            mc = mesh.copy()
            mc.materials.append(mat)
            meshes[mesh_copy_key] = mc
        obj.data = meshes[mesh_copy_key]
        scene.collection.objects.link(obj)

    for idx, lt in enumerate(data["lights"]):
        ldata = bpy.data.lights.new(f"L_{idx}_{lt['name']}", type="POINT")
        c = lt["color"]
        ldata.color = (srgb_to_linear(c[0]), srgb_to_linear(c[1]), srgb_to_linear(c[2]))
        # Boost hero fire lights so warm amber light spills richly onto benches, cobbles & snow
        hero_mult = 1.85 if lt["range"] >= 32 else 1.0
        ldata.energy = max(40.0, lt["brightness"] * (lt["range"] ** 1.35) * 4.5 * hero_mult)
        ldata.shadow_soft_size = 1.35 if lt["range"] >= 32 else 0.7
        lobj = bpy.data.objects.new(f"L_{idx}_{lt['name']}", ldata)
        lobj.location = rbx_vec(lt["pos"])
        scene.collection.objects.link(lobj)

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    hx, hy, hz = hub_o
    shots = [
        (
            "01_hub_spawn_pov",
            "1. Hub Spawn POV",
            [hx - 6.5, hy + 8.0, hz + 29.5],
            [hx + 12.0, hy + 23.0, hz - 38.0],
            88.0,
            "twilight",
            False,
        ),
        (
            "02_hub_aerial",
            "2. Hub Overview",
            [hx - 48, hy + 52, hz + 66],
            [hx + 6, hy + 8, hz - 18],
            62.0,
            "twilight",
            False,
        ),
        (
            "03_hub_stalls",
            "3. Market Stalls",
            [hx + 2.0, hy + 8.5, hz + 6.0],
            [hx - 30.0, hy + 6.0, hz + 0.0],
            74.0,
            "twilight",
            False,
        ),
        (
            "04_hub_docks",
            "4. Sled Docks",
            [hx + 28, hy + 9.0, hz + 20],
            [hx + 66, hy + 7.5, hz - 14],
            66.0,
            "twilight",
            False,
        ),
        (
            "05_outpost_cabin",
            "5. Outpost Cabin",
            [-9.5, 8.2, 34.5],
            [1.0, 12.0, -2.0],
            78.0,
            "blizzard_night",
            False,
        ),
        (
            "06_nutcracker",
            "6. Corrupted Nutcracker",
            [19.0, 4.6, -4.5],
            [26.0, 5.9, -24.0],
            62.0,
            "blizzard_night",
            True,
        ),
    ]

    only_filter: set[str] = set()
    if "--" in sys.argv:
        extra = sys.argv[sys.argv.index("--") + 1 :]
        for arg in extra:
            if arg.startswith("--only="):
                only_filter.update(s.strip() for s in arg.split("=", 1)[1].split(",") if s.strip())

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    manifest = []
    for slug, label, eye, target, fov, mood, use_rim in shots:
        out_file = OUT_DIR / f"{slug}.png"
        manifest.append({"label": label, "file": out_file.name})
        if only_filter and slug not in only_filter and not any(slug.startswith(f) for f in only_filter):
            continue
        apply_mood(mood_rig, mood, use_rim)
        look_at_camera(cam_obj, rbx_vec(eye), rbx_vec(target), fov)
        scene.render.filepath = str(out_file)
        bpy.ops.render.render(write_still=True)
        print(f"Rendered {out_file.relative_to(REPO_ROOT)}")

    (OUT_DIR / "shots.json").write_text(json.dumps(manifest, indent=2))


if __name__ == "__main__":
    main()
