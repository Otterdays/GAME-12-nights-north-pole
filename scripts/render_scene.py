"""Headless Blender 5.x renderer for 12 Nights At The North Pole visual critique.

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

    # 6. Organic smooth-shaded teardrop flame plume (plump base tapering to curved licking tip)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=12, radius=0.5)
    for v in bm.verts:
        t = v.co.z + 0.5  # 0 at bottom, 1 at top
        # Plump belly near base (t ~ 0.28), tapering gracefully to a soft curved flame tip
        taper = math.sin(min(1.0, t * 1.15) * math.pi * 0.85) * (1.0 - t * 0.72) + (1.0 - t) * 0.18
        sway = math.sin(t * math.pi) * 0.14 * t
        v.co.x = v.co.x * max(0.05, taper * 1.18) + sway
        v.co.y = v.co.y * max(0.05, taper * 1.18)
    for f in bm.faces:
        f.smooth = True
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
        # Pure self-emissive shader (zero diffuse/blue-sky reflection so fire never turns pink/salmon)
        nt.nodes.clear()
        out_n = nt.nodes.new("ShaderNodeOutputMaterial")
        em_n = nt.nodes.new("ShaderNodeEmission")
        # Deepen chromatic saturation for rich golden-amber fire under AgX
        sat_lin = (lin[0] ** 1.15, lin[1] ** 1.05, lin[2] ** 1.45, 1.0)
        alpha = max(0.06, 1.0 - transparency)
        em_n.inputs["Color"].default_value = sat_lin
        em_n.inputs["Strength"].default_value = 2.15
        if transparency > 0.02:
            trans_n = nt.nodes.new("ShaderNodeBsdfTransparent")
            mix_n = nt.nodes.new("ShaderNodeMixShader")
            mix_n.inputs["Fac"].default_value = alpha
            nt.links.new(trans_n.outputs["BSDF"], mix_n.inputs[1])
            nt.links.new(em_n.outputs["Emission"], mix_n.inputs[2])
            nt.links.new(mix_n.outputs["Shader"], out_n.inputs["Surface"])
        else:
            nt.links.new(em_n.outputs["Emission"], out_n.inputs["Surface"])
        cache[key] = mat
        return mat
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
    # Subtle Arctic night starfield speckled high across the twilight sky (matches Roblox Sky.StarCount)
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = 260.0
    star_ramp = nt.nodes.new("ShaderNodeValToRGB")
    star_ramp.color_ramp.elements[0].position = 0.0
    star_ramp.color_ramp.elements[0].color = (1.0, 1.0, 1.0, 1.0)
    star_ramp.color_ramp.elements[1].position = 0.045
    star_ramp.color_ramp.elements[1].color = (0.0, 0.0, 0.0, 1.0)
    sky_mask = nt.nodes.new("ShaderNodeValToRGB")
    sky_mask.color_ramp.elements[0].position = 0.14
    sky_mask.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    sky_mask.color_ramp.elements[1].position = 0.34
    sky_mask.color_ramp.elements[1].color = (0.65, 0.78, 1.0, 1.0)
    star_mul = nt.nodes.new("ShaderNodeMix")
    star_mul.data_type = "RGBA"
    star_mul.blend_type = "MULTIPLY"
    star_mul.inputs["Factor"].default_value = 1.0
    sky_add = nt.nodes.new("ShaderNodeMix")
    sky_add.data_type = "RGBA"
    sky_add.blend_type = "ADD"
    sky_add.inputs["Factor"].default_value = 0.7

    nt.links.new(tex_coord.outputs["Generated"], sep.inputs["Vector"])
    nt.links.new(tex_coord.outputs["Generated"], vor.inputs["Vector"])
    nt.links.new(vor.outputs["Distance"], star_ramp.inputs["Fac"])
    nt.links.new(sep.outputs["Z"], sky_mask.inputs["Fac"])
    nt.links.new(star_ramp.outputs["Color"], star_mul.inputs[6])
    nt.links.new(sky_mask.outputs["Color"], star_mul.inputs[7])
    nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], sky_add.inputs[6])
    nt.links.new(star_mul.outputs[2], sky_add.inputs[7])
    nt.links.new(sky_add.outputs[2], bg.inputs["Color"])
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

    # Build seamless smooth curved Beam ribbons (Aurora Borealis curtains + Beacon Lighthouse beam)
    for b_idx, b in enumerate(data.get("beams", [])):
        is_beacon_beam = b.get("name") == "BeaconSpotlightBeam"
        p0 = rbx_vec(b["p0"])
        p1 = rbx_vec(b["p1"])
        w0 = float(b.get("width0", 20.0))
        w1 = float(b.get("width1", 20.0))
        c0 = float(b.get("curve0", 0.0))
        c1 = float(b.get("curve1", 0.0))
        ctrl1 = p0.lerp(p1, 0.33) + Vector((0.0, -c0 * 0.45, c0 * 0.32))
        ctrl2 = p0.lerp(p1, 0.67) + Vector((0.0, -c1 * 0.45, c1 * 0.28))

        segs = 20 if is_beacon_beam else 44
        bm = bmesh.new()
        uv_layer = bm.loops.layers.uv.new("UVMap")
        cols = []
        for s in range(segs + 1):
            t = s / segs
            mt = 1.0 - t
            center = (
                (mt**3) * p0
                + 3 * (mt**2) * t * ctrl1
                + 3 * mt * (t**2) * ctrl2
                + (t**3) * p1
            )
            if is_beacon_beam:
                h = w0 * mt + w1 * t
                v_bot = bm.verts.new(center + Vector((0.0, 0.0, -h * 0.5)))
                v_top = bm.verts.new(center + Vector((0.0, 0.0, h * 0.5)))
            else:
                h = (w0 * mt + w1 * t) * (0.65 + 0.35 * math.sin(t * math.pi))
                v_bot = bm.verts.new(center + Vector((0.0, 0.0, -h * 0.42)))
                v_top = bm.verts.new(center + Vector((0.0, -h * 0.25, h * 0.72)))
            cols.append((v_bot, v_top, t))

        for s in range(segs):
            b0, t0, u0 = cols[s]
            b1, t1, u1 = cols[s + 1]
            face = bm.faces.new((b0, b1, t1, t0))
            face.smooth = True
            uvs = [(u0, 0.0), (u1, 0.0), (u1, 1.0), (u0, 1.0)]
            for loop, uv in zip(face.loops, uvs):
                loop[uv_layer].uv = uv

        mesh = bpy.data.meshes.new(f"BeamMesh_{b_idx}")
        bm.to_mesh(mesh)
        bm.free()

        mat = bpy.data.materials.new(f"M_Beam_{b_idx}")
        mat.use_nodes = True
        nt = mat.node_tree
        nt.nodes.clear()
        out_n = nt.nodes.new("ShaderNodeOutputMaterial")
        trans_n = nt.nodes.new("ShaderNodeBsdfTransparent")
        em_n = nt.nodes.new("ShaderNodeEmission")
        mix_n = nt.nodes.new("ShaderNodeMixShader")

        uv_n = nt.nodes.new("ShaderNodeUVMap")
        uv_n.uv_map = "UVMap"
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(uv_n.outputs["UV"], sep.inputs["Vector"])

        col_ramp = nt.nodes.new("ShaderNodeValToRGB")
        c_a = b["colorA"]
        c_b = b["colorB"]
        if is_beacon_beam:
            col_ramp.color_ramp.elements[0].color = (
                srgb_to_linear(c_a[0]),
                srgb_to_linear(c_a[1]),
                srgb_to_linear(c_a[2]),
                1.0,
            )
            col_ramp.color_ramp.elements[1].color = (
                srgb_to_linear(c_b[0]),
                srgb_to_linear(c_b[1]),
                srgb_to_linear(c_b[2]),
                1.0,
            )
            nt.links.new(sep.outputs["X"], col_ramp.inputs["Fac"])
            nt.links.new(col_ramp.outputs["Color"], em_n.inputs["Color"])
            em_n.inputs["Strength"].default_value = 2.0
        else:
            # Authentic Northern Lights vertical spectral shift:
            # luminous emerald base -> electric arctic-cyan heart -> ethereal amethyst-violet crown
            col_ramp.color_ramp.elements[0].position = 0.08
            col_ramp.color_ramp.elements[0].color = (
                srgb_to_linear(c_a[0]),
                srgb_to_linear(c_a[1]),
                srgb_to_linear(c_a[2]),
                1.0,
            )
            mid_el = col_ramp.color_ramp.elements.new(0.45)
            mid_el.color = (
                srgb_to_linear(c_b[0]),
                srgb_to_linear(c_b[1]),
                srgb_to_linear(c_b[2]),
                1.0,
            )
            col_ramp.color_ramp.elements[2].position = 0.88
            col_ramp.color_ramp.elements[2].color = (
                srgb_to_linear(0.58),
                srgb_to_linear(0.42),
                srgb_to_linear(0.98),
                1.0,
            )
            nt.links.new(sep.outputs["Y"], col_ramp.inputs["Fac"])
            nt.links.new(col_ramp.outputs["Color"], em_n.inputs["Color"])
            em_n.inputs["Strength"].default_value = 2.65

        u_fade = nt.nodes.new("ShaderNodeValToRGB")
        if is_beacon_beam:
            u_fade.color_ramp.elements[0].position = 0.0
            u_fade.color_ramp.elements[0].color = (1.0, 1.0, 1.0, 1.0)
            u_fade.color_ramp.elements[1].position = 1.0
            u_fade.color_ramp.elements[1].color = (0.0, 0.0, 0.0, 1.0)
        else:
            u_fade.color_ramp.elements[0].position = 0.0
            u_fade.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
            e_mid = u_fade.color_ramp.elements.new(0.5)
            e_mid.color = (1.0, 1.0, 1.0, 1.0)
            u_fade.color_ramp.elements[2].position = 1.0
            u_fade.color_ramp.elements[2].color = (0.0, 0.0, 0.0, 1.0)
        nt.links.new(sep.outputs["X"], u_fade.inputs["Fac"])

        v_fade = nt.nodes.new("ShaderNodeValToRGB")
        v_fade.color_ramp.elements[0].position = 0.0
        v_fade.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
        v_peak = v_fade.color_ramp.elements.new(0.5 if is_beacon_beam else 0.18)
        v_peak.color = (1.0, 1.0, 1.0, 1.0)
        v_fade.color_ramp.elements[2].position = 1.0
        v_fade.color_ramp.elements[2].color = (0.0, 0.0, 0.0, 1.0)
        nt.links.new(sep.outputs["Y"], v_fade.inputs["Fac"])

        mul1 = nt.nodes.new("ShaderNodeMath")
        mul1.operation = "MULTIPLY"
        nt.links.new(u_fade.outputs["Color"], mul1.inputs[0])
        nt.links.new(v_fade.outputs["Color"], mul1.inputs[1])

        if is_beacon_beam:
            mul2 = nt.nodes.new("ShaderNodeMath")
            mul2.operation = "MULTIPLY"
            mul2.inputs[1].default_value = 0.22
            nt.links.new(mul1.outputs["Value"], mul2.inputs[0])
            final_fac = mul2.outputs["Value"]
        else:
            # Vertical shimmering aurora ray striations (classic Nordic curtain folds!)
            wave_n = nt.nodes.new("ShaderNodeTexWave")
            wave_n.wave_type = "BANDS"
            wave_n.bands_direction = "X"
            wave_n.inputs["Scale"].default_value = 18.0
            wave_n.inputs["Distortion"].default_value = 5.5
            wave_n.inputs["Detail"].default_value = 3.0
            nt.links.new(uv_n.outputs["UV"], wave_n.inputs["Vector"])

            ray_map = nt.nodes.new("ShaderNodeMapRange")
            ray_map.inputs["From Min"].default_value = 0.0
            ray_map.inputs["From Max"].default_value = 1.0
            ray_map.inputs["To Min"].default_value = 0.42
            ray_map.inputs["To Max"].default_value = 1.0
            nt.links.new(wave_n.outputs["Fac"], ray_map.inputs["Value"])

            mul_ray = nt.nodes.new("ShaderNodeMath")
            mul_ray.operation = "MULTIPLY"
            nt.links.new(mul1.outputs["Value"], mul_ray.inputs[0])
            nt.links.new(ray_map.outputs["Result"], mul_ray.inputs[1])

            mul2 = nt.nodes.new("ShaderNodeMath")
            mul2.operation = "MULTIPLY"
            mul2.inputs[1].default_value = 0.44 if b_idx <= 1 else 0.30
            nt.links.new(mul_ray.outputs["Value"], mul2.inputs[0])
            final_fac = mul2.outputs["Value"]

        nt.links.new(final_fac, mix_n.inputs["Fac"])
        nt.links.new(trans_n.outputs["BSDF"], mix_n.inputs[1])
        nt.links.new(em_n.outputs["Emission"], mix_n.inputs[2])
        nt.links.new(mix_n.outputs["Shader"], out_n.inputs["Surface"])

        mesh.materials.append(mat)
        obj = bpy.data.objects.new(b["name"], mesh)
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
            [-8.5, 11.4, 34.0],
            [1.0, 12.2, -2.0],
            84.0,
            "blizzard_night",
            False,
        ),
        (
            "06_nutcracker",
            "6. Corrupted Nutcracker",
            [17.5, 5.4, -2.0],
            [26.0, 6.4, -24.0],
            64.0,
            "blizzard_night",
            True,
        ),
    ]

    extra_shots = [
        (
            "07_brazier_closeup",
            "7. Center Brazier Close-Up",
            [hx - 9.2, hy + 5.8, hz + 10.6],
            [hx, hy + 3.4, hz],
            58.0,
            "twilight",
            False,
        ),
        (
            "08_nutcracker_back",
            "8. Corrupted Nutcracker Back 3/4",
            [35.0, 7.0, -33.0],
            [26.0, 5.8, -24.0],
            66.0,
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

    for slug, label, eye, target, fov, mood, use_rim in extra_shots:
        if not only_filter or (slug not in only_filter and not any(slug.startswith(f) for f in only_filter)):
            continue
        out_file = OUT_DIR / f"{slug}.png"
        apply_mood(mood_rig, mood, use_rim)
        look_at_camera(cam_obj, rbx_vec(eye), rbx_vec(target), fov)
        scene.render.filepath = str(out_file)
        bpy.ops.render.render(write_still=True)
        print(f"Rendered {out_file.relative_to(REPO_ROOT)}")

    (OUT_DIR / "shots.json").write_text(json.dumps(manifest, indent=2))


if __name__ == "__main__":
    main()
