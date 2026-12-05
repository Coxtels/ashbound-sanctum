"""
Ashbound Sanctum (v0.4b) — Procedural Low-Poly Dark Gothic 3D Asset Generator
Generates 5 glTF/Roblox-ready low-poly stylized assets in Blender 4.x / 5.x:
  1. GothicPillar (~1.1m x 1.1m x 4.6m)
  2. GothicFence  (~3.6m x 0.45m x 2.5m)
  3. ArcaneAltar  (~2.4m x 2.4m x 2.1m)
  4. HollowThrall (~1.1m x 0.8m x 1.75m)
  5. AshWraith    (~0.95m x 0.75m x 1.6m, floating hem slightly above Z=0.15m)

Exports each asset individually centered at (0, 0, 0) to assets/exports/<Name>.glb
and saves the organized master editable scene to assets/blender/ashbound_master.blend.
"""

from __future__ import annotations

import math
import os
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector


# ---------------------------------------------------------------------------
# Configuration & Paths
# ---------------------------------------------------------------------------

def resolve_project_root() -> Path:
    """Resolve Ashbound Sanctum project root reliably in MCP or CLI runs."""
    if "__file__" in globals():
        candidate = Path(__file__).resolve().parents[2]
        if (candidate / "CONTEXT.md").exists():
            return candidate
    env_root = os.environ.get("ASHBOUND_PROJECT_ROOT")
    if env_root:
        return Path(env_root)
    return Path(r"D:\Projects\Roblox_Game\ashbound-sanctum")


PROJECT_ROOT = resolve_project_root()
BLENDER_DIR = PROJECT_ROOT / "assets" / "blender"
EXPORTS_DIR = PROJECT_ROOT / "assets" / "exports"
MASTER_BLEND_PATH = BLENDER_DIR / "ashbound_master.blend"

# (Collection/Export Name, target lowest Z in meters, showcase X offset in master .blend)
ASSET_SPECS = [
    ("GothicPillar", 0.0, -5.2),
    ("GothicFence", 0.0, -2.0),
    ("ArcaneAltar", 0.0, 1.8),
    ("HollowThrall", 0.0, 4.2),
    ("AshWraith", 0.16, 5.9),
]


# ---------------------------------------------------------------------------
# Color & glTF-Safe Material Helpers
# ---------------------------------------------------------------------------

def srgb_channel_to_linear(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def hex_to_linear_rgba(hex_color: str, alpha: float = 1.0) -> Tuple[float, float, float, float]:
    h = hex_color.strip().lstrip("#")
    r = srgb_channel_to_linear(int(h[0:2], 16) / 255.0)
    g = srgb_channel_to_linear(int(h[2:4], 16) / 255.0)
    b = srgb_channel_to_linear(int(h[4:6], 16) / 255.0)
    return (r, g, b, alpha)


def create_pbr_material(
    name: str,
    base_hex: str,
    roughness: float = 0.75,
    metallic: float = 0.0,
    emission_hex: Optional[str] = None,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    """Create a flat glTF-safe Principled BSDF material (no procedural nodes)."""
    mat = bpy.data.materials.new(name=name)
    if not mat.use_nodes:
        mat.use_nodes = True

    nodes = mat.node_tree.nodes
    bsdf = next((n for n in nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        bsdf = nodes.new("ShaderNodeBsdfPrincipled")

    base_rgba = hex_to_linear_rgba(base_hex)
    bsdf.inputs["Base Color"].default_value = base_rgba
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic

    if emission_hex is not None and emission_strength > 0.0:
        em_rgba = hex_to_linear_rgba(emission_hex)
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = em_rgba
        elif "Emission" in bsdf.inputs:
            bsdf.inputs["Emission"].default_value = em_rgba
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    else:
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = 0.0

    # Set viewport solid-mode color too for clarity in Blender Solid view
    mat.diffuse_color = base_rgba
    return mat


def build_material_library() -> Dict[str, bpy.types.Material]:
    return {
        "DarkStone": create_pbr_material("Mat_DarkGothicStone", "#2B2A35", roughness=0.84, metallic=0.04),
        "SlateStone": create_pbr_material("Mat_WeatheredSlate", "#444354", roughness=0.75, metallic=0.06),
        "WroughtIron": create_pbr_material("Mat_DarkWroughtIron", "#3B3E4B", roughness=0.38, metallic=0.84),
        "AgedGold": create_pbr_material("Mat_AgedGold", "#C9A45C", roughness=0.34, metallic=0.88),
        "ArcanePurple": create_pbr_material(
            "Mat_ArcanePurpleGlow",
            "#A864FF",
            roughness=0.22,
            metallic=0.10,
            emission_hex="#A864FF",
            emission_strength=2.4,
        ),
        "ThrallCloth": create_pbr_material("Mat_ThrallClothAsh", "#25222D", roughness=0.90, metallic=0.02),
        "AncientArmor": create_pbr_material("Mat_AncientIronArmor", "#4B4B59", roughness=0.45, metallic=0.78),
        "TarnishedBronze": create_pbr_material("Mat_TarnishedBronze", "#8E7349", roughness=0.42, metallic=0.82),
        "HollowEye": create_pbr_material(
            "Mat_HollowEyeGlow",
            "#EAE0FF",
            roughness=0.18,
            metallic=0.0,
            emission_hex="#DEC9FF",
            emission_strength=3.2,
        ),
        "WraithCloak": create_pbr_material("Mat_WraithCloak", "#1F1B27", roughness=0.86, metallic=0.05),
        "WraithCrimsonTrim": create_pbr_material("Mat_WraithCrimsonTrim", "#6A1A28", roughness=0.64, metallic=0.18),
        "WraithCrimsonGlow": create_pbr_material(
            "Mat_WraithCrimsonGlow",
            "#FF2E43",
            roughness=0.20,
            metallic=0.0,
            emission_hex="#FF2E43",
            emission_strength=2.6,
        ),
    }


# ---------------------------------------------------------------------------
# Scene & Collection Management
# ---------------------------------------------------------------------------

def clear_scene() -> None:
    """Reset the Blender scene cleanly for deterministic generation."""
    if bpy.context.active_object and bpy.context.active_object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")

    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)

    for col in list(bpy.data.collections):
        bpy.data.collections.remove(col)

    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh, do_unlink=True)

    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat, do_unlink=True)

    for light in list(bpy.data.lights):
        bpy.data.lights.remove(light, do_unlink=True)

    for cam in list(bpy.data.cameras):
        bpy.data.cameras.remove(cam, do_unlink=True)

    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0


def get_or_create_collection(name: str) -> bpy.types.Collection:
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def finalize_bmesh_object(
    bm: bmesh.types.BMesh,
    name: str,
    collection: bpy.types.Collection,
    material: bpy.types.Material,
) -> bpy.types.Object:
    """Clean geometry, fix normals, apply flat shading, and link to collection."""
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0002)

    loose_verts = [v for v in bm.verts if not v.link_faces]
    if loose_verts:
        bmesh.ops.delete(bm, geom=loose_verts, context="VERTS")

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])

    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    if len(mesh.polygons) > 0:
        mesh.polygons.foreach_set("use_smooth", [False] * len(mesh.polygons))
    mesh.update()

    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(material)
    collection.objects.link(obj)
    return obj


# ---------------------------------------------------------------------------
# BMesh Low-Poly Geometry Primitives & Sculpting Helpers
# ---------------------------------------------------------------------------

def _bevel_subset(
    bm: bmesh.types.BMesh,
    edges: Sequence[bmesh.types.BMEdge],
    offset: float,
    segments: int = 1,
) -> None:
    if offset <= 0.0 or not edges:
        return
    valid_edges = [e for e in edges if e.is_valid]
    if not valid_edges:
        return
    bmesh.ops.bevel(
        bm,
        geom=valid_edges,
        offset=offset,
        offset_type="OFFSET",
        segments=segments,
        profile=0.5,
        affect="EDGES",
        clamp_overlap=True,
    )


def add_loft(
    bm: bmesh.types.BMesh,
    rings: Sequence[Sequence[Vector]],
    cap_start: bool = True,
    cap_end: bool = True,
    bevel: float = 0.0,
    bevel_caps_only: bool = False,
) -> List[bmesh.types.BMVert]:
    """Loft equal-length 3D vertex rings into a clean low-poly solid."""
    assert len(rings) >= 2
    n = len(rings[0])
    bm_rings: List[List[bmesh.types.BMVert]] = []
    all_verts: List[bmesh.types.BMVert] = []

    for ring in rings:
        assert len(ring) == n
        row = [bm.verts.new(Vector(p)) for p in ring]
        bm_rings.append(row)
        all_verts.extend(row)

    new_faces: List[bmesh.types.BMFace] = []
    for r_idx in range(len(bm_rings) - 1):
        r0 = bm_rings[r_idx]
        r1 = bm_rings[r_idx + 1]
        for i in range(n):
            j = (i + 1) % n
            try:
                f = bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
                new_faces.append(f)
            except ValueError:
                pass

    cap_edges: List[bmesh.types.BMEdge] = []
    if cap_start and n >= 3:
        try:
            f_start = bm.faces.new(list(reversed(bm_rings[0])))
            new_faces.append(f_start)
            cap_edges.extend(f_start.edges)
        except ValueError:
            pass
    if cap_end and n >= 3:
        try:
            f_end = bm.faces.new(list(bm_rings[-1]))
            new_faces.append(f_end)
            cap_edges.extend(f_end.edges)
        except ValueError:
            pass

    if new_faces:
        bmesh.ops.recalc_face_normals(bm, faces=new_faces)

    if bevel > 0.0:
        if bevel_caps_only:
            _bevel_subset(bm, list(set(cap_edges)), bevel, segments=1)
        else:
            edges = list({e for f in new_faces if f.is_valid for e in f.edges})
            _bevel_subset(bm, edges, bevel, segments=1)

    return all_verts


def make_regular_ring(
    sides: int,
    rx: float,
    ry: Optional[float],
    z: float,
    angle_offset: float = 0.0,
    center: Tuple[float, float] = (0.0, 0.0),
) -> List[Vector]:
    ry_val = rx if ry is None else ry
    cx, cy = center
    pts: List[Vector] = []
    for i in range(sides):
        a = angle_offset + (2.0 * math.pi * i / sides)
        pts.append(Vector((cx + math.cos(a) * rx, cy + math.sin(a) * ry_val, z)))
    return pts


def make_chamfered_rect_ring(
    width_x: float,
    depth_y: float,
    z: float,
    chamfer: float,
    center: Tuple[float, float] = (0.0, 0.0),
) -> List[Vector]:
    """8-vertex octagon shaped like a chamfered rectangle."""
    hx = width_x * 0.5
    hy = depth_y * 0.5
    c = min(chamfer, hx * 0.48, hy * 0.48)
    cx, cy = center
    coords = [
        (hx - c, -hy),
        (hx, -hy + c),
        (hx, hy - c),
        (hx - c, hy),
        (-hx + c, hy),
        (-hx, hy - c),
        (-hx, -hy + c),
        (-hx + c, -hy),
    ]
    return [Vector((cx + x, cy + y, z)) for x, y in coords]


def add_box(
    bm: bmesh.types.BMesh,
    size_x: float,
    size_y: float,
    size_z: float,
    center: Tuple[float, float, float] = (0.0, 0.0, 0.0),
    rot_euler: Tuple[float, float, float] = (0.0, 0.0, 0.0),
    bevel: float = 0.0,
    bevel_caps_only: bool = False,
    taper_top: Tuple[float, float] = (1.0, 1.0),
) -> List[bmesh.types.BMVert]:
    """Create a beveled and optionally top-tapered box."""
    hx = size_x * 0.5
    hy = size_y * 0.5
    hz = size_z * 0.5
    tx, ty = taper_top

    r0 = [
        Vector((-hx, -hy, -hz)),
        Vector((hx, -hy, -hz)),
        Vector((hx, hy, -hz)),
        Vector((-hx, hy, -hz)),
    ]
    r1 = [
        Vector((-hx * tx, -hy * ty, hz)),
        Vector((hx * tx, -hy * ty, hz)),
        Vector((hx * tx, hy * ty, hz)),
        Vector((-hx * tx, hy * ty, hz)),
    ]
    mat = Matrix.Translation(Vector(center)) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    r0 = [mat @ p for p in r0]
    r1 = [mat @ p for p in r1]
    return add_loft(bm, [r0, r1], cap_start=True, cap_end=True, bevel=bevel, bevel_caps_only=bevel_caps_only)


def add_prism(
    bm: bmesh.types.BMesh,
    sides: int,
    r_bottom: float,
    r_top: float,
    z0: float,
    z1: float,
    angle_offset: float = 0.0,
    center_xy: Tuple[float, float] = (0.0, 0.0),
    scale_xy: Tuple[float, float] = (1.0, 1.0),
    bevel: float = 0.0,
    bevel_caps_only: bool = True,
    rot_euler: Tuple[float, float, float] = (0.0, 0.0, 0.0),
) -> List[bmesh.types.BMVert]:
    """Create an N-sided prism/frustum with optional rotation & crisp bevel."""
    sx, sy = scale_xy
    mid_z = 0.5 * (z0 + z1)
    dz = z1 - z0
    r0 = make_regular_ring(sides, r_bottom * sx, r_bottom * sy, -dz * 0.5, angle_offset)
    r1 = make_regular_ring(sides, r_top * sx, r_top * sy, dz * 0.5, angle_offset)
    mat = Matrix.Translation(Vector((center_xy[0], center_xy[1], mid_z))) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4()
    r0 = [mat @ p for p in r0]
    r1 = [mat @ p for p in r1]
    return add_loft(bm, [r0, r1], cap_start=True, cap_end=True, bevel=bevel, bevel_caps_only=bevel_caps_only)


def add_polygonal_ring_border(
    bm: bmesh.types.BMesh,
    sides: int,
    r_inner: float,
    r_outer: float,
    z0: float,
    z1: float,
    angle_offset: float = 0.0,
    bevel_top: float = 0.0,
) -> None:
    """Create a true hollow polygonal trim ring (exposes inner dark stone cleanly!)."""
    out_lo = [bm.verts.new(p) for p in make_regular_ring(sides, r_outer, r_outer, z0, angle_offset)]
    out_hi = [bm.verts.new(p) for p in make_regular_ring(sides, r_outer, r_outer, z1, angle_offset)]
    in_lo = [bm.verts.new(p) for p in make_regular_ring(sides, r_inner, r_inner, z0, angle_offset)]
    in_hi = [bm.verts.new(p) for p in make_regular_ring(sides, r_inner, r_inner, z1, angle_offset)]

    faces = []
    top_edges = []
    for i in range(sides):
        j = (i + 1) % sides
        # Outer vertical face
        faces.append(bm.faces.new((out_lo[i], out_lo[j], out_hi[j], out_hi[i])))
        # Inner vertical face
        faces.append(bm.faces.new((in_lo[j], in_lo[i], in_hi[i], in_hi[j])))
        # Top annular strip
        f_top = bm.faces.new((out_hi[i], out_hi[j], in_hi[j], in_hi[i]))
        faces.append(f_top)
        # Bottom annular strip
        faces.append(bm.faces.new((in_lo[i], in_lo[j], out_lo[j], out_lo[i])))

        # Outer top edge for subtle bevel
        e_outer = bm.edges.get((out_hi[i], out_hi[j]))
        if e_outer:
            top_edges.append(e_outer)

    bmesh.ops.recalc_face_normals(bm, faces=faces)
    if bevel_top > 0.0 and top_edges:
        _bevel_subset(bm, top_edges, bevel_top, segments=1)


def add_bipyramid(
    bm: bmesh.types.BMesh,
    sides: int,
    radius: float,
    z_bottom: float,
    z_waist_low: float,
    z_waist_high: float,
    z_top: float,
    center_xy: Tuple[float, float] = (0.0, 0.0),
    scale_xy: Tuple[float, float] = (1.0, 1.0),
    angle_offset: float = 0.0,
    rot_euler: Tuple[float, float, float] = (0.0, 0.0, 0.0),
) -> None:
    """Create a sharp faceted double-pointed arcane crystal."""
    sx, sy = scale_xy
    mid_z = 0.5 * (z_bottom + z_top)
    mat = Matrix.Translation(Vector((center_xy[0], center_xy[1], mid_z))) @ Euler(rot_euler, "XYZ").to_matrix().to_4x4()

    v_bot = bm.verts.new(mat @ Vector((0.0, 0.0, z_bottom - mid_z)))
    v_top = bm.verts.new(mat @ Vector((0.0, 0.0, z_top - mid_z)))

    ring_lo = [
        bm.verts.new(mat @ p)
        for p in make_regular_ring(sides, radius * 0.94 * sx, radius * 0.94 * sy, z_waist_low - mid_z, angle_offset)
    ]
    ring_hi = [
        bm.verts.new(mat @ p)
        for p in make_regular_ring(sides, radius * sx, radius * sy, z_waist_high - mid_z, angle_offset)
    ]

    faces = []
    for i in range(sides):
        j = (i + 1) % sides
        faces.append(bm.faces.new((v_bot, ring_lo[j], ring_lo[i])))
        faces.append(bm.faces.new((ring_lo[i], ring_lo[j], ring_hi[j], ring_hi[i])))
        faces.append(bm.faces.new((ring_hi[i], ring_hi[j], v_top)))

    bmesh.ops.recalc_face_normals(bm, faces=faces)


def add_curved_tube(
    bm: bmesh.types.BMesh,
    points: Sequence[Vector],
    radii: Sequence[Tuple[float, float]],
    sides: int = 4,
    angle_offset: float = math.pi / 4.0,
    cap_start: bool = True,
    cap_end: bool = True,
) -> None:
    """Sweep a low-poly cross section cleanly along a 3D polyline."""
    rings: List[List[Vector]] = []
    num_pts = len(points)
    for idx, pt in enumerate(points):
        if idx == 0:
            tangent = (points[1] - points[0]).normalized()
        elif idx == num_pts - 1:
            tangent = (points[-1] - points[-2]).normalized()
        else:
            tangent = (points[idx + 1] - points[idx - 1]).normalized()

        up_ref = Vector((0.0, 0.0, 1.0))
        if abs(tangent.dot(up_ref)) > 0.95:
            up_ref = Vector((0.0, 1.0, 0.0))
        side_x = tangent.cross(up_ref).normalized()
        side_y = side_x.cross(tangent).normalized()

        rx, ry = radii[idx]
        ring: List[Vector] = []
        for s in range(sides):
            a = angle_offset + 2.0 * math.pi * s / sides
            offset = side_x * (math.cos(a) * rx) + side_y * (math.sin(a) * ry)
            ring.append(pt + offset)
        rings.append(ring)

    add_loft(bm, rings, cap_start=cap_start, cap_end=cap_end, bevel=0.0)


def add_radial_arch_arm(
    bm: bmesh.types.BMesh,
    angle_rad: float,
    profile_rz_w_t: Sequence[Tuple[float, float, float, float]],
) -> None:
    """Build a twist-free curved gothic blade/arm strictly inside its radial vertical plane."""
    radial = Vector((math.cos(angle_rad), math.sin(angle_rad), 0.0))
    lateral = Vector((-math.sin(angle_rad), math.cos(angle_rad), 0.0))

    pts = [radial * r + Vector((0.0, 0.0, z)) for r, z, _, _ in profile_rz_w_t]
    rings: List[List[Vector]] = []
    n = len(pts)

    for i, (r, z, half_w, half_t) in enumerate(profile_rz_w_t):
        if i == 0:
            tang = (pts[1] - pts[0]).normalized()
        elif i == n - 1:
            tang = (pts[-1] - pts[-2]).normalized()
        else:
            tang = (pts[i + 1] - pts[i - 1]).normalized()

        # In-plane normal strictly perpendicular to tangent & lateral -> zero twist!
        in_plane_n = lateral.cross(tang).normalized()
        c = pts[i]
        # 4-sided diamond/beveled blade profile (sharp outer & inner gothic spine)
        ring = [
            c + in_plane_n * half_t,
            c + lateral * half_w,
            c - in_plane_n * half_t,
            c - lateral * half_w,
        ]
        rings.append(ring)

    add_loft(bm, rings, cap_start=True, cap_end=True)


# ---------------------------------------------------------------------------
# Asset 1: GothicPillar (~1.1m x 1.1m x 4.6m)
# ---------------------------------------------------------------------------

def build_gothic_pillar(mats: Dict[str, bpy.types.Material]) -> List[bpy.types.Object]:
    col = get_or_create_collection("GothicPillar")
    bm_stone = bmesh.new()
    bm_slate = bmesh.new()
    bm_rune = bmesh.new()

    oct_rot = math.pi / 8.0

    # --- Stepped Stone Base (Z = 0.0 to 0.72m) ---
    r_b0 = make_chamfered_rect_ring(1.10, 1.10, 0.00, 0.14)
    r_b1 = make_chamfered_rect_ring(1.06, 1.06, 0.28, 0.13)
    add_loft(bm_stone, [r_b0, r_b1], cap_start=True, cap_end=True, bevel=0.018, bevel_caps_only=True)

    r_s0 = make_chamfered_rect_ring(0.92, 0.92, 0.27, 0.14)
    r_s1 = make_chamfered_rect_ring(0.86, 0.86, 0.50, 0.14)
    add_loft(bm_slate, [r_s0, r_s1], cap_start=True, cap_end=True, bevel=0.016, bevel_caps_only=True)

    add_prism(bm_stone, 8, 0.44, 0.36, 0.49, 0.72, angle_offset=oct_rot, bevel=0.015, bevel_caps_only=True)

    # --- Fluted Octagonal Pillar Shaft (Z = 0.70m to 3.78m) ---
    def make_fluted_ring(z: float, r_outer: float, r_inner: float, chip_idx: int = -1, chip_depth: float = 0.0) -> List[Vector]:
        pts: List[Vector] = []
        for i in range(16):
            a = oct_rot + (2.0 * math.pi * i / 16.0)
            r = r_outer if (i % 2 == 0) else r_inner
            if i == chip_idx:
                r -= chip_depth
            pts.append(Vector((math.cos(a) * r, math.sin(a) * r, z)))
        return pts

    shaft_rings = [
        make_fluted_ring(0.70, 0.355, 0.295),
        make_fluted_ring(1.55, 0.345, 0.285),
        make_fluted_ring(2.12, 0.335, 0.280),
        make_fluted_ring(2.42, 0.330, 0.275),
        make_fluted_ring(3.15, 0.320, 0.268, chip_idx=2, chip_depth=0.055),
        make_fluted_ring(3.38, 0.315, 0.265, chip_idx=2, chip_depth=0.070),
        make_fluted_ring(3.78, 0.310, 0.262),
    ]
    add_loft(bm_stone, shaft_rings, cap_start=True, cap_end=True)

    # Masonry drum rings (slate trim collars along shaft)
    add_prism(bm_slate, 8, 0.375, 0.375, 1.48, 1.59, angle_offset=oct_rot, bevel=0.014, bevel_caps_only=True)
    add_prism(bm_slate, 8, 0.370, 0.370, 2.06, 2.15, angle_offset=oct_rot, bevel=0.012, bevel_caps_only=True)
    add_prism(bm_slate, 8, 0.370, 0.370, 2.38, 2.47, angle_offset=oct_rot, bevel=0.012, bevel_caps_only=True)
    add_prism(bm_slate, 8, 0.355, 0.355, 3.68, 3.84, angle_offset=oct_rot, bevel=0.015, bevel_caps_only=True)

    # --- Emissive Purple Rune Ring with Carved Dark Stone Mullions (Z = 2.15m to 2.38m) ---
    # Glowing inner arcane band
    add_prism(bm_rune, 8, 0.338, 0.338, 2.15, 2.38, angle_offset=oct_rot)
    # 8 dark stone corner ribs framing the rune band into 8 carved glowing rune tablets
    for i in range(8):
        a = oct_rot + (2.0 * math.pi * i / 8.0)
        mx = math.cos(a) * 0.342
        my = math.sin(a) * 0.342
        add_box(
            bm_slate,
            size_x=0.065,
            size_y=0.065,
            size_z=0.25,
            center=(mx, my, 2.265),
            rot_euler=(0.0, 0.0, a),
        )
    # 8 raised glowing diamond arcane sigils on each flat tablet face
    for i in range(8):
        a = 2.0 * math.pi * i / 8.0
        rx = math.cos(a) * 0.326
        ry = math.sin(a) * 0.326
        add_bipyramid(
            bm_rune,
            sides=4,
            radius=0.045,
            z_bottom=2.175,
            z_waist_low=2.255,
            z_waist_high=2.275,
            z_top=2.355,
            center_xy=(rx, ry),
            scale_xy=(0.8, 0.8),
            angle_offset=a,
        )

    # --- Cracked & Slightly Tilted Gothic Capital (Z = 3.82m to 4.60m) ---
    add_prism(bm_stone, 8, 0.33, 0.51, 3.82, 4.24, angle_offset=oct_rot, bevel=0.016, bevel_caps_only=True)

    for i in range(4):
        a = math.pi / 4.0 + i * (math.pi / 2.0)
        bx = math.cos(a) * 0.41
        by = math.sin(a) * 0.41
        add_box(
            bm_slate,
            size_x=0.22,
            size_y=0.16,
            size_z=0.34,
            center=(bx, by, 4.08),
            rot_euler=(0.0, -0.22, a),
            bevel=0.012,
            taper_top=(1.15, 1.05),
        )

    # Upper abacus split into fractured, subtly tilted stone slabs
    add_box(
        bm_stone,
        size_x=0.98,
        size_y=0.72,
        size_z=0.26,
        center=(-0.03, 0.12, 4.42),
        rot_euler=(0.065, -0.055, 0.02),
        bevel=0.020,
        taper_top=(1.04, 1.02),
    )
    add_box(
        bm_slate,
        size_x=0.56,
        size_y=0.34,
        size_z=0.24,
        center=(-0.22, -0.34, 4.38),
        rot_euler=(-0.11, -0.09, -0.08),
        bevel=0.018,
        taper_top=(1.02, 0.96),
    )
    add_box(
        bm_stone,
        size_x=0.36,
        size_y=0.30,
        size_z=0.19,
        center=(0.30, -0.33, 4.34),
        rot_euler=(-0.14, 0.12, 0.06),
        bevel=0.015,
        taper_top=(0.92, 0.90),
    )

    return [
        finalize_bmesh_object(bm_stone, "GothicPillar_Stone", col, mats["DarkStone"]),
        finalize_bmesh_object(bm_slate, "GothicPillar_TrimStone", col, mats["SlateStone"]),
        finalize_bmesh_object(bm_rune, "GothicPillar_RuneRing", col, mats["ArcanePurple"]),
    ]


# ---------------------------------------------------------------------------
# Asset 2: GothicFence (~3.6m wide x 0.45m deep x 2.5m high)
# ---------------------------------------------------------------------------

def build_gothic_fence(mats: Dict[str, bpy.types.Material]) -> List[bpy.types.Object]:
    col = get_or_create_collection("GothicFence")
    bm_posts = bmesh.new()
    bm_caps = bmesh.new()
    bm_iron = bmesh.new()
    bm_gold = bmesh.new()

    # --- 2 Modular Stone End Posts at X = -1.58m and X = +1.58m ---
    for side in (-1.0, 1.0):
        px = side * 1.58
        r0 = make_chamfered_rect_ring(0.44, 0.44, 0.00, 0.045, center=(px, 0.0))
        r1 = make_chamfered_rect_ring(0.42, 0.42, 0.36, 0.045, center=(px, 0.0))
        add_loft(bm_posts, [r0, r1], cap_start=True, cap_end=True, bevel=0.014, bevel_caps_only=True)

        s0 = make_chamfered_rect_ring(0.34, 0.34, 0.35, 0.04, center=(px, 0.0))
        s1 = make_chamfered_rect_ring(0.32, 0.32, 2.06, 0.04, center=(px, 0.0))
        add_loft(bm_posts, [s0, s1], cap_start=True, cap_end=True, bevel=0.012, bevel_caps_only=True)

        add_box(bm_caps, 0.37, 0.37, 0.10, center=(px, 0.0, 1.18), bevel=0.012)

        c0 = make_chamfered_rect_ring(0.36, 0.36, 2.04, 0.04, center=(px, 0.0))
        c1 = make_chamfered_rect_ring(0.44, 0.44, 2.15, 0.045, center=(px, 0.0))
        c2 = make_chamfered_rect_ring(0.42, 0.42, 2.24, 0.045, center=(px, 0.0))
        add_loft(bm_caps, [c0, c1, c2], cap_start=True, cap_end=True)

        add_prism(
            bm_caps,
            sides=4,
            r_bottom=0.21,
            r_top=0.018,
            z0=2.23,
            z1=2.50,
            angle_offset=math.pi / 4.0,
            center_xy=(px, 0.0),
        )

    # Low stone curb sill between posts
    add_box(bm_posts, 2.86, 0.24, 0.24, center=(0.0, 0.0, 0.12), bevel=0.016, taper_top=(1.0, 0.90))

    # --- 2 Horizontal Wrought-Iron Rails ---
    for rz in (0.48, 1.90):
        add_box(bm_iron, 2.94, 0.072, 0.076, center=(0.0, 0.0, rz), bevel=0.010)
        for side in (-1.0, 1.0):
            add_box(bm_iron, 0.10, 0.13, 0.13, center=(side * 1.39, 0.0, rz), bevel=0.010)

    # --- 9 Vertical Spear-Tipped Wrought-Iron Bars ---
    num_bars = 9
    span_half = 1.20
    for i in range(num_bars):
        t = (i / (num_bars - 1)) * 2.0 - 1.0
        bx = t * span_half
        arch_boost = (1.0 - t * t) * 0.16
        bar_top_z = 2.05 + arch_boost
        spear_tip_z = bar_top_z + 0.24

        add_box(
            bm_iron,
            size_x=0.038,
            size_y=0.038,
            size_z=bar_top_z - 0.22,
            center=(bx, 0.0, 0.22 + (bar_top_z - 0.22) * 0.5),
            rot_euler=(0.0, 0.0, math.pi / 4.0),
        )

        add_prism(
            bm_gold,
            sides=4,
            r_bottom=0.038,
            r_top=0.038,
            z0=bar_top_z - 0.025,
            z1=bar_top_z + 0.025,
            angle_offset=math.pi / 4.0,
            center_xy=(bx, 0.0),
        )

        add_bipyramid(
            bm_iron,
            sides=4,
            radius=0.058,
            z_bottom=bar_top_z + 0.015,
            z_waist_low=bar_top_z + 0.062,
            z_waist_high=bar_top_z + 0.088,
            z_top=spear_tip_z,
            center_xy=(bx, 0.0),
            scale_xy=(1.05, 0.65),
            angle_offset=0.0,
        )

    # Central gothic diamond crest & wrought-iron cross brace
    add_bipyramid(
        bm_gold,
        sides=4,
        radius=0.14,
        z_bottom=0.98,
        z_waist_low=1.17,
        z_waist_high=1.21,
        z_top=1.40,
        center_xy=(0.0, 0.0),
        scale_xy=(1.0, 0.42),
        angle_offset=0.0,
    )
    for ang in (0.68, -0.68):
        add_box(bm_iron, 0.034, 0.042, 0.62, center=(0.0, 0.0, 1.19), rot_euler=(0.0, ang, 0.0))

    return [
        finalize_bmesh_object(bm_posts, "GothicFence_Posts", col, mats["DarkStone"]),
        finalize_bmesh_object(bm_caps, "GothicFence_PostCaps", col, mats["SlateStone"]),
        finalize_bmesh_object(bm_iron, "GothicFence_Ironwork", col, mats["WroughtIron"]),
        finalize_bmesh_object(bm_gold, "GothicFence_GoldAccents", col, mats["AgedGold"]),
    ]


# ---------------------------------------------------------------------------
# Asset 3: ArcaneAltar (~2.4m x 2.4m x 2.1m)
# ---------------------------------------------------------------------------

def build_arcane_altar(mats: Dict[str, bpy.types.Material]) -> List[bpy.types.Object]:
    col = get_or_create_collection("ArcaneAltar")
    bm_stone = bmesh.new()
    bm_arms = bmesh.new()
    bm_gold = bmesh.new()
    bm_crystal = bmesh.new()

    oct_rot = math.pi / 8.0
    cos8 = math.cos(math.pi / 8.0)

    # --- Two-Tier Octagonal Dais (Z = 0.0 to 0.38m) ---
    # Tier 1 octagonal dais (2.40m x 2.40m)
    add_prism(bm_stone, 8, 1.20 / cos8, 1.16 / cos8, 0.00, 0.19, angle_offset=oct_rot, bevel=0.022, bevel_caps_only=True)
    # Tier 2 octagonal step (1.88m x 1.88m) — dark stone exposed cleanly on top!
    add_prism(bm_stone, 8, 0.94 / cos8, 0.91 / cos8, 0.18, 0.375, angle_offset=oct_rot, bevel=0.020, bevel_caps_only=True)

    # Hollow aged-gold octagonal border molding framing Tier 2 outer perimeter
    add_polygonal_ring_border(
        bm_gold,
        sides=8,
        r_inner=0.83 / cos8,
        r_outer=0.935 / cos8,
        z0=0.335,
        z1=0.388,
        angle_offset=oct_rot,
        bevel_top=0.008,
    )

    # --- Dark Stone Octagonal Podium (Z = 0.36m to 1.12m) ---
    add_prism(bm_stone, 8, 0.64 / cos8, 0.45 / cos8, 0.36, 0.56, angle_offset=oct_rot, bevel=0.016, bevel_caps_only=True)
    add_prism(bm_stone, 8, 0.43 / cos8, 0.47 / cos8, 0.54, 0.95, angle_offset=oct_rot)
    add_prism(bm_stone, 8, 0.47 / cos8, 0.65 / cos8, 0.93, 1.125, angle_offset=oct_rot, bevel=0.016, bevel_caps_only=True)

    # 4 Diagonal Buttress Ribs on the Podium
    for i in range(4):
        a = math.pi / 4.0 + i * (math.pi / 2.0)
        bx = math.cos(a) * 0.50
        by = math.sin(a) * 0.50
        add_box(
            bm_stone,
            size_x=0.22,
            size_y=0.16,
            size_z=0.70,
            center=(bx, by, 0.72),
            rot_euler=(0.0, 0.12, a),
            bevel=0.014,
            taper_top=(0.82, 0.90),
        )

    # --- Aged Gold (#C9A45C) Hollow Border Moldings & Sigil Accents ---
    # Hollow octagonal cornice gold trim framing the dark stone altar tabletop!
    add_polygonal_ring_border(
        bm_gold,
        sides=8,
        r_inner=0.56 / cos8,
        r_outer=0.675 / cos8,
        z0=1.06,
        z1=1.14,
        angle_offset=oct_rot,
        bevel_top=0.010,
    )
    # Hollow inner rune-well gold bezel around the center of the dark stone tabletop
    add_polygonal_ring_border(
        bm_gold,
        sides=8,
        r_inner=0.27,
        r_outer=0.35,
        z0=1.11,
        z1=1.155,
        angle_offset=oct_rot,
        bevel_top=0.006,
    )
    # Lower podium waist gold collar ring
    add_polygonal_ring_border(
        bm_gold,
        sides=8,
        r_inner=0.41 / cos8,
        r_outer=0.475 / cos8,
        z0=0.53,
        z1=0.59,
        angle_offset=oct_rot,
        bevel_top=0.006,
    )
    # 4 Cardinal vertical gold sigil plaques on front/back/left/right podium faces
    for i in range(4):
        a = i * (math.pi / 2.0)
        px = math.cos(a) * 0.468
        py = math.sin(a) * 0.468
        add_box(
            bm_gold,
            size_x=0.055,
            size_y=0.18,
            size_z=0.34,
            center=(px, py, 0.76),
            rot_euler=(0.0, 0.0, a),
            bevel=0.008,
            taper_top=(0.85, 0.72),
        )

    # --- 4 Twist-Free Curving Gothic Cradle Arms ---
    for i in range(4):
        a = math.pi / 4.0 + i * (math.pi / 2.0)
        dir_xy = Vector((math.cos(a), math.sin(a), 0.0))

        # (radius, height Z, lateral half-width, radial half-thickness)
        arm_profile = [
            (0.55, 1.03, 0.056, 0.068),
            (0.68, 1.24, 0.052, 0.064),
            (0.75, 1.48, 0.046, 0.056),
            (0.66, 1.72, 0.038, 0.046),
            (0.49, 1.90, 0.026, 0.032),
            (0.31, 1.98, 0.008, 0.010),
        ]
        add_radial_arch_arm(bm_arms, a, arm_profile)

        # Gold clasp band gripping the outer knee of each curving arm
        knee_pt = dir_xy * 0.72 + Vector((0.0, 0.0, 1.42))
        add_box(
            bm_gold,
            size_x=0.135,
            size_y=0.125,
            size_z=0.085,
            center=(knee_pt.x, knee_pt.y, knee_pt.z),
            rot_euler=(0.0, 0.22, a),
            bevel=0.008,
        )

    # --- Floating Faceted Octagonal Arcane Crystal (#A864FF) ---
    add_bipyramid(
        bm_crystal,
        sides=8,
        radius=0.22,
        z_bottom=1.24,
        z_waist_low=1.55,
        z_waist_high=1.78,
        z_top=2.10,
        center_xy=(0.0, 0.0),
        angle_offset=oct_rot,
    )

    # 4 small orbiting floating crystal shards around waist
    for i in range(4):
        a = i * (math.pi / 2.0) + 0.18
        sr = 0.34
        sx = math.cos(a) * sr
        sy = math.sin(a) * sr
        sz = 1.62 + (0.05 if i % 2 == 0 else -0.05)
        add_bipyramid(
            bm_crystal,
            sides=4,
            radius=0.038,
            z_bottom=sz - 0.11,
            z_waist_low=sz - 0.02,
            z_waist_high=sz + 0.02,
            z_top=sz + 0.12,
            center_xy=(sx, sy),
            rot_euler=(0.15 * math.sin(a), -0.15 * math.cos(a), a),
        )

    return [
        finalize_bmesh_object(bm_stone, "ArcaneAltar_Dais", col, mats["DarkStone"]),
        finalize_bmesh_object(bm_arms, "ArcaneAltar_Arms", col, mats["WroughtIron"]),
        finalize_bmesh_object(bm_gold, "ArcaneAltar_GoldTrim", col, mats["AgedGold"]),
        finalize_bmesh_object(bm_crystal, "ArcaneAltar_Crystal", col, mats["ArcanePurple"]),
    ]


# ---------------------------------------------------------------------------
# Asset 4: HollowThrall (~1.1m x 0.8m x 1.75m, facing -Y)
# ---------------------------------------------------------------------------

def build_hollow_thrall(mats: Dict[str, bpy.types.Material]) -> List[bpy.types.Object]:
    col = get_or_create_collection("HollowThrall")
    bm_body = bmesh.new()
    bm_armor = bmesh.new()
    bm_trim = bmesh.new()
    bm_eyes = bmesh.new()

    # --- Grounded Boots & Bent Heavy Warrior Legs (Z = 0.0 to 0.82m) ---
    leg_configs = [
        (-0.20, -0.05, 0.06),
        (0.20, 0.07, -0.08),
    ]
    for lx, ly, yaw in leg_configs:
        add_box(
            bm_armor,
            size_x=0.18,
            size_y=0.29,
            size_z=0.14,
            center=(lx, ly - 0.04, 0.07),
            rot_euler=(0.0, 0.0, yaw),
            bevel=0.014,
            bevel_caps_only=True,
            taper_top=(0.86, 0.80),
        )
        shin_pts = [
            Vector((lx, ly + 0.01, 0.12)),
            Vector((lx * 1.02, ly - 0.06, 0.45)),
        ]
        add_curved_tube(bm_body, shin_pts, [(0.082, 0.092), (0.092, 0.102)], sides=6)

        add_box(
            bm_armor,
            size_x=0.155,
            size_y=0.175,
            size_z=0.26,
            center=(lx * 1.02, ly - 0.06, 0.36),
            rot_euler=(-0.18, 0.0, yaw),
            bevel=0.012,
            bevel_caps_only=True,
            taper_top=(1.10, 1.05),
        )

        thigh_pts = [
            Vector((lx * 1.02, ly - 0.06, 0.43)),
            Vector((lx * 0.90, 0.09, 0.80)),
        ]
        add_curved_tube(bm_body, thigh_pts, [(0.098, 0.108), (0.118, 0.128)], sides=6)

    # --- Pelvis, Tattered Loincloth & Hunched Segmented Torso ---
    add_box(bm_body, 0.42, 0.27, 0.22, center=(0.0, 0.08, 0.82), bevel=0.016, bevel_caps_only=True)

    add_box(bm_body, 0.25, 0.055, 0.36, center=(0.0, -0.08, 0.62), rot_euler=(-0.14, 0.0, 0.0), taper_top=(1.15, 1.0))
    add_box(bm_body, 0.29, 0.055, 0.38, center=(0.0, 0.23, 0.61), rot_euler=(0.14, 0.0, 0.0), taper_top=(1.10, 1.0))

    torso_rings = [
        make_regular_ring(8, 0.21, 0.16, 0.86, angle_offset=math.pi / 8.0, center=(0.0, 0.08)),
        make_regular_ring(8, 0.28, 0.22, 1.12, angle_offset=math.pi / 8.0, center=(0.0, 0.00)),
        make_regular_ring(8, 0.34, 0.25, 1.38, angle_offset=math.pi / 8.0, center=(0.0, -0.06)),
        make_regular_ring(8, 0.24, 0.18, 1.54, angle_offset=math.pi / 8.0, center=(0.0, -0.05)),
    ]
    add_loft(bm_body, torso_rings, cap_start=True, cap_end=True)

    # --- Layered Ancient Iron Cuirass, Hunched Back Ridge & Waist Belt ---
    add_box(
        bm_armor,
        size_x=0.54,
        size_y=0.38,
        size_z=0.38,
        center=(0.0, -0.06, 1.27),
        rot_euler=(-0.32, 0.0, 0.0),
        bevel=0.022,
        taper_top=(1.16, 1.10),
    )
    add_box(
        bm_armor,
        size_x=0.44,
        size_y=0.31,
        size_z=0.22,
        center=(0.0, 0.03, 1.00),
        rot_euler=(-0.18, 0.0, 0.0),
        bevel=0.016,
        bevel_caps_only=True,
        taper_top=(1.10, 1.05),
    )
    # Hunched spine ridge plates along upper back (+Y)
    for idx, (bz, by, pitch) in enumerate([(1.48, 0.16, 0.48), (1.30, 0.23, 0.25), (1.12, 0.22, 0.10)]):
        add_box(
            bm_armor,
            size_x=0.23 - idx * 0.03,
            size_y=0.14,
            size_z=0.18,
            center=(0.0, by, bz),
            rot_euler=(pitch, 0.0, 0.0),
            bevel=0.012,
            bevel_caps_only=True,
            taper_top=(0.82, 0.72),
        )

    # Bronze prisoner belt, buckle & hip tassets
    add_box(bm_trim, 0.48, 0.33, 0.082, center=(0.0, 0.05, 0.88))
    add_box(bm_trim, 0.15, 0.075, 0.125, center=(0.0, -0.13, 0.88), bevel=0.010, bevel_caps_only=True)
    for side in (-1.0, 1.0):
        add_box(
            bm_armor,
            size_x=0.13,
            size_y=0.23,
            size_z=0.25,
            center=(side * 0.25, 0.05, 0.78),
            rot_euler=(0.0, side * -0.18, 0.0),
            bevel=0.012,
            bevel_caps_only=True,
        )

    # --- Massive Hulking Ancient Pauldrons (~1.10m total span!) ---
    for side in (-1.0, 1.0):
        h_offset = 0.03 if side < 0 else -0.01
        roll = side * (0.28 if side < 0 else 0.34)
        add_box(
            bm_armor,
            size_x=0.31,
            size_y=0.37,
            size_z=0.27,
            center=(side * 0.36, -0.05, 1.44 + h_offset),
            rot_euler=(-0.22, roll, side * -0.10),
            bevel=0.026,
            taper_top=(0.76, 0.82),
        )
        add_box(
            bm_armor,
            size_x=0.27,
            size_y=0.33,
            size_z=0.13,
            center=(side * 0.40, -0.05, 1.29 + h_offset),
            rot_euler=(-0.18, side * 0.36, side * -0.08),
            bevel=0.014,
            bevel_caps_only=True,
        )
        add_box(
            bm_trim,
            size_x=0.075,
            size_y=0.32,
            size_z=0.085,
            center=(side * 0.35, -0.05, 1.565 + h_offset),
            rot_euler=(-0.22, roll, side * -0.10),
            taper_top=(0.55, 0.85),
        )

    # --- Heavy Hung Arms, Iron Gauntlets & Broken Prisoner Shackles ---
    arm_configs = [
        (-1.0, -0.10, -0.30, 0.62),
        (1.0, -0.04, -0.22, 0.56),
    ]
    for side, elbow_y, hand_y, hand_z in arm_configs:
        shoulder_pt = Vector((side * 0.35, -0.05, 1.32))
        elbow_pt = Vector((side * 0.41, elbow_y, 0.96))
        wrist_pt = Vector((side * 0.37, hand_y, hand_z + 0.14))

        add_curved_tube(bm_body, [shoulder_pt, elbow_pt, wrist_pt], [(0.095, 0.095), (0.090, 0.095), (0.082, 0.088)], sides=6)

        bracer_mid = elbow_pt.lerp(wrist_pt, 0.52)
        add_box(
            bm_armor,
            size_x=0.18,
            size_y=0.19,
            size_z=0.27,
            center=(bracer_mid.x, bracer_mid.y, bracer_mid.z),
            rot_euler=(-0.50, side * -0.12, 0.0),
            bevel=0.014,
            bevel_caps_only=True,
            taper_top=(1.05, 1.05),
        )

        add_box(
            bm_armor,
            size_x=0.175,
            size_y=0.21,
            size_z=0.20,
            center=(side * 0.36, hand_y - 0.03, hand_z),
            rot_euler=(-0.26, side * -0.10, side * 0.12),
            bevel=0.016,
            bevel_caps_only=True,
            taper_top=(0.90, 0.92),
        )

        # Prisoner wrist shackle ring + broken chain link
        add_prism(
            bm_trim,
            sides=8,
            r_bottom=0.108,
            r_top=0.108,
            z0=hand_z + 0.09,
            z1=hand_z + 0.155,
            center_xy=(side * 0.37, hand_y + 0.01),
        )
        add_box(
            bm_trim,
            size_x=0.042,
            size_y=0.060,
            size_z=0.125,
            center=(side * 0.46, hand_y, hand_z + 0.02),
            rot_euler=(0.10, side * 0.25, 0.0),
        )

    # --- Forward-Jutting Cracked Ancient Helmet & Pale Emissive Eyes ---
    # Cleanly tucked prison neck-collar gorget (zero clipping through jaw!)
    add_prism(
        bm_trim,
        sides=8,
        r_bottom=0.155,
        r_top=0.135,
        z0=1.34,
        z1=1.44,
        center_xy=(0.0, -0.18),
        rot_euler=(-0.26, 0.0, 0.0),
    )

    # Dark inner head void backing so visor slit glows deeply
    add_box(
        bm_body,
        size_x=0.21,
        size_y=0.23,
        size_z=0.25,
        center=(0.0, -0.25, 1.53),
        rot_euler=(-0.12, 0.0, 0.0),
    )

    # Cracked Helmet: left intact crown + right fractured/tilted crown separated by diagonal crack
    add_box(
        bm_armor,
        size_x=0.175,
        size_y=0.31,
        size_z=0.19,
        center=(-0.065, -0.25, 1.63),
        rot_euler=(-0.10, -0.05, 0.03),
        bevel=0.022,
        taper_top=(0.74, 0.80),
    )
    add_box(
        bm_armor,
        size_x=0.13,
        size_y=0.29,
        size_z=0.16,
        center=(0.095, -0.24, 1.60),
        rot_euler=(-0.14, 0.18, -0.08),
        bevel=0.018,
        taper_top=(0.70, 0.78),
    )
    add_box(
        bm_armor,
        size_x=0.26,
        size_y=0.27,
        size_z=0.14,
        center=(0.0, -0.27, 1.43),
        rot_euler=(-0.14, 0.0, 0.0),
        bevel=0.016,
        bevel_caps_only=True,
        taper_top=(1.08, 1.04),
    )
    add_box(
        bm_armor,
        size_x=0.28,
        size_y=0.12,
        size_z=0.24,
        center=(0.0, -0.11, 1.51),
        rot_euler=(0.18, 0.0, 0.0),
        bevel=0.014,
        bevel_caps_only=True,
    )
    add_box(
        bm_trim,
        size_x=0.042,
        size_y=0.25,
        size_z=0.072,
        center=(-0.03, -0.25, 1.715),
        rot_euler=(-0.10, -0.06, 0.04),
        taper_top=(0.45, 0.75),
    )

    # --- 2 Pale White-Violet Emissive Eye Points facing -Y ---
    for side in (-1.0, 1.0):
        add_box(
            bm_eyes,
            size_x=0.052,
            size_y=0.042,
            size_z=0.030,
            center=(side * 0.062, -0.382, 1.535),
            rot_euler=(0.0, side * 0.16, side * -0.18),
        )

    return [
        finalize_bmesh_object(bm_body, "HollowThrall_Body", col, mats["ThrallCloth"]),
        finalize_bmesh_object(bm_armor, "HollowThrall_Armor", col, mats["AncientArmor"]),
        finalize_bmesh_object(bm_trim, "HollowThrall_Trim", col, mats["TarnishedBronze"]),
        finalize_bmesh_object(bm_eyes, "HollowThrall_Eyes", col, mats["HollowEye"]),
    ]


# ---------------------------------------------------------------------------
# Asset 5: AshWraith (~0.95m x 0.75m x 1.6m, hovering hem at Z = 0.16m, facing -Y)
# ---------------------------------------------------------------------------

def build_ash_wraith(mats: Dict[str, bpy.types.Material]) -> List[bpy.types.Object]:
    col = get_or_create_collection("AshWraith")
    bm_cloak = bmesh.new()
    bm_trim = bmesh.new()
    bm_core = bmesh.new()
    bm_eyes = bmesh.new()

    # --- Floating Slender Tapered Robe with Jagged Pointed Hem ---
    def make_wraith_ring(z: float, rx: float, ry: float, cy: float, jags: Sequence[float]) -> List[Vector]:
        pts: List[Vector] = []
        for i in range(8):
            a = math.pi / 8.0 + (2.0 * math.pi * i / 8.0)
            pts.append(Vector((math.cos(a) * rx, cy + math.sin(a) * ry, z + jags[i])))
        return pts

    zero_jags = [0.0] * 8
    hem_jags = [0.10, -0.02, 0.12, -0.08, 0.06, -0.14, 0.08, -0.04]

    robe_rings = [
        make_wraith_ring(0.30, 0.24, 0.24, 0.16, hem_jags),
        make_wraith_ring(0.56, 0.25, 0.22, 0.11, zero_jags),
        make_wraith_ring(0.88, 0.15, 0.13, 0.04, zero_jags),
        make_wraith_ring(1.18, 0.23, 0.17, -0.02, zero_jags),
        make_wraith_ring(1.38, 0.21, 0.16, -0.03, zero_jags),
    ]
    add_loft(bm_cloak, robe_rings, cap_start=True, cap_end=True)

    # Sharp pointed tattered cloak tails hanging below skirt (lowest tip at Z = 0.16m)
    tail_specs = [
        (0.00, 0.22, 0.34, 0.62, 0.16, 0.16),
        (-0.18, 0.12, 0.22, 0.68, 0.24, 0.13),
        (0.18, 0.12, 0.22, 0.68, 0.22, 0.13),
        (0.00, -0.06, 0.04, 0.72, 0.28, 0.12),
    ]
    for tx, yt, yb, zt, zb, tw in tail_specs:
        r_top = [
            Vector((tx - tw * 0.5, yt - 0.032, zt)),
            Vector((tx + tw * 0.5, yt - 0.032, zt)),
            Vector((tx + tw * 0.5, yt + 0.032, zt)),
            Vector((tx - tw * 0.5, yt + 0.032, zt)),
        ]
        r_mid = [
            Vector((tx - tw * 0.32, 0.5 * (yt + yb) - 0.022, 0.5 * (zt + zb))),
            Vector((tx + tw * 0.32, 0.5 * (yt + yb) - 0.022, 0.5 * (zt + zb))),
            Vector((tx + tw * 0.32, 0.5 * (yt + yb) + 0.022, 0.5 * (zt + zb))),
            Vector((tx - tw * 0.32, 0.5 * (yt + yb) + 0.022, 0.5 * (zt + zb))),
        ]
        r_tip = [
            Vector((tx - 0.010, yb - 0.008, zb)),
            Vector((tx + 0.010, yb - 0.008, zb)),
            Vector((tx + 0.010, yb + 0.008, zb)),
            Vector((tx - 0.010, yb + 0.008, zb)),
        ]
        add_loft(bm_cloak, [r_top, r_mid, r_tip], cap_start=True, cap_end=True)

    # --- Sharp Pointed Gothic Shoulder Mantle Blades (~0.95m width) ---
    for side in (-1.0, 1.0):
        mantle_pts = [
            Vector((side * 0.14, -0.02, 1.32)),
            Vector((side * 0.31, -0.02, 1.40)),
            Vector((side * 0.47, 0.04, 1.50)),
        ]
        add_curved_tube(
            bm_trim,
            mantle_pts,
            [(0.095, 0.125), (0.072, 0.105), (0.012, 0.018)],
            sides=4,
            angle_offset=math.pi / 4.0,
        )
        drape_pts = [
            Vector((side * 0.18, 0.02, 1.28)),
            Vector((side * 0.36, 0.06, 1.23)),
            Vector((side * 0.44, 0.13, 1.05)),
        ]
        add_curved_tube(
            bm_cloak,
            drape_pts,
            [(0.070, 0.095), (0.052, 0.075), (0.012, 0.016)],
            sides=4,
            angle_offset=math.pi / 4.0,
        )

    # --- Slender Swept Spectral Arms & Tapered Flowing Sleeve Wisps ---
    for side in (-1.0, 1.0):
        arm_pts = [
            Vector((side * 0.22, -0.03, 1.25)),
            Vector((side * 0.31, -0.14, 1.02)),
            Vector((side * 0.27, -0.32, 0.90)),
            Vector((side * 0.23, -0.39, 0.85)),
        ]
        add_curved_tube(
            bm_cloak,
            arm_pts,
            [(0.062, 0.068), (0.058, 0.072), (0.040, 0.052), (0.010, 0.012)],
            sides=4,
            angle_offset=math.pi / 4.0,
        )
        # Sleek swept tapered crimson sleeve wisp drifting down & back toward +Y!
        wisp_pts = [
            Vector((side * 0.30, -0.14, 1.00)),
            Vector((side * 0.31, -0.09, 0.84)),
            Vector((side * 0.29, 0.02, 0.65)),
        ]
        add_curved_tube(
            bm_trim,
            wisp_pts,
            [(0.024, 0.068), (0.018, 0.048), (0.006, 0.008)],
            sides=4,
            angle_offset=math.pi / 4.0,
        )

    # --- Peaked Pointed Gothic Hood / Cowl (Z = 1.32m to 1.76m) ---
    hood_rings = [
        make_regular_ring(6, 0.18, 0.20, 1.32, angle_offset=0.0, center=(0.0, -0.04)),
        [
            Vector((0.20, -0.05, 1.48)),
            Vector((0.15, -0.25, 1.50)),
            Vector((0.00, -0.31, 1.55)),
            Vector((-0.15, -0.25, 1.50)),
            Vector((-0.20, -0.05, 1.48)),
            Vector((0.00, 0.17, 1.45)),
        ],
        [
            Vector((0.13, 0.02, 1.63)),
            Vector((0.09, -0.14, 1.65)),
            Vector((0.00, -0.18, 1.67)),
            Vector((-0.09, -0.14, 1.65)),
            Vector((-0.13, 0.02, 1.63)),
            Vector((0.00, 0.21, 1.60)),
        ],
        make_regular_ring(6, 0.016, 0.020, 1.76, angle_offset=0.0, center=(0.0, 0.16)),
    ]
    add_loft(bm_cloak, hood_rings, cap_start=True, cap_end=True)

    # Sleek tapered crimson hood-rim piping following the cowl opening
    for side in (-1.0, 1.0):
        rim_pts = [
            Vector((side * 0.11, -0.18, 1.34)),
            Vector((side * 0.15, -0.24, 1.48)),
            Vector((side * 0.01, -0.30, 1.555)),
        ]
        add_curved_tube(bm_trim, rim_pts, [(0.022, 0.026), (0.024, 0.028), (0.012, 0.016)], sides=4)

    # Dark crimson chest cleft collar framing the glowing core
    add_bipyramid(
        bm_trim,
        sides=4,
        radius=0.145,
        z_bottom=0.90,
        z_waist_low=1.10,
        z_waist_high=1.18,
        z_top=1.36,
        center_xy=(0.0, -0.155),
        scale_xy=(1.0, 0.35),
        angle_offset=0.0,
    )

    # --- Glowing Crimson Chest Core (#FF2E43) ---
    add_bipyramid(
        bm_core,
        sides=6,
        radius=0.088,
        z_bottom=0.96,
        z_waist_low=1.10,
        z_waist_high=1.17,
        z_top=1.31,
        center_xy=(0.0, -0.195),
        scale_xy=(0.95, 0.62),
        angle_offset=0.0,
    )
    for side in (-1.0, 1.0):
        for rz, rx_off, ry_off, len_x in [(1.19, 0.125, -0.175, 0.085), (1.07, 0.105, -0.165, 0.070)]:
            add_box(
                bm_core,
                size_x=len_x,
                size_y=0.028,
                size_z=0.022,
                center=(side * rx_off, ry_off, rz),
                rot_euler=(0.0, side * 0.28, side * -0.35),
            )

    # --- 2 Sharp Slanted Glowing Crimson Eyes (#FF2E43) facing -Y ---
    for side in (-1.0, 1.0):
        add_box(
            bm_eyes,
            size_x=0.056,
            size_y=0.040,
            size_z=0.026,
            center=(side * 0.056, -0.245, 1.465),
            rot_euler=(0.0, side * -0.24, side * -0.22),
            taper_top=(0.82, 0.85),
        )

    return [
        finalize_bmesh_object(bm_cloak, "AshWraith_Cloak", col, mats["WraithCloak"]),
        finalize_bmesh_object(bm_trim, "AshWraith_Trim", col, mats["WraithCrimsonTrim"]),
        finalize_bmesh_object(bm_core, "AshWraith_Core", col, mats["WraithCrimsonGlow"]),
        finalize_bmesh_object(bm_eyes, "AshWraith_Eyes", col, mats["WraithCrimsonGlow"]),
    ]


# ---------------------------------------------------------------------------
# Normalization, Metrics, Export & Master Scene Arrangement
# ---------------------------------------------------------------------------

def compute_objects_bounds(objs: Sequence[bpy.types.Object]) -> Tuple[Vector, Vector]:
    min_v = Vector((math.inf, math.inf, math.inf))
    max_v = Vector((-math.inf, -math.inf, -math.inf))

    for obj in objs:
        if obj.type != "MESH":
            continue
        mw = obj.matrix_world
        for v in obj.data.vertices:
            wp = mw @ v.co
            min_v.x = min(min_v.x, wp.x)
            min_v.y = min(min_v.y, wp.y)
            min_v.z = min(min_v.z, wp.z)
            max_v.x = max(max_v.x, wp.x)
            max_v.y = max(max_v.y, wp.y)
            max_v.z = max(max_v.z, wp.z)

    return min_v, max_v


def count_triangles(objs: Sequence[bpy.types.Object]) -> int:
    total = 0
    for obj in objs:
        if obj.type != "MESH":
            continue
        obj.data.calc_loop_triangles()
        total += len(obj.data.loop_triangles)
    return total


def normalize_asset_at_origin(objs: Sequence[bpy.types.Object], target_min_z: float = 0.0) -> Dict[str, object]:
    """Center asset cleanly at X=0, Y=0, ground bottom to target_min_z, apply all transforms."""
    bpy.context.view_layer.update()
    min_v, max_v = compute_objects_bounds(objs)
    cx = 0.5 * (min_v.x + max_v.x)
    cy = 0.5 * (min_v.y + max_v.y)
    shift = Vector((-cx, -cy, target_min_z - min_v.z))

    for obj in objs:
        if obj.type != "MESH":
            continue
        obj.data.transform(Matrix.Translation(shift))
        obj.data.update()
        obj.location = (0.0, 0.0, 0.0)
        obj.rotation_euler = (0.0, 0.0, 0.0)
        obj.scale = (1.0, 1.0, 1.0)

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.context.view_layer.update()

    min_v, max_v = compute_objects_bounds(objs)
    dims = max_v - min_v
    tris = count_triangles(objs)

    return {
        "triangles": tris,
        "dims": (round(dims.x, 3), round(dims.y, 3), round(dims.z, 3)),
        "min": (round(min_v.x, 4), round(min_v.y, 4), round(min_v.z, 4)),
        "max": (round(max_v.x, 4), round(max_v.y, 4), round(max_v.z, 4)),
        "meshes": [o.name for o in objs],
    }


def export_asset_glb(objs: Sequence[bpy.types.Object], filepath: Path) -> int:
    """Export selected asset objects centered at (0, 0, 0) to binary GLB."""
    filepath.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]

    result = bpy.ops.export_scene.gltf(
        filepath=str(filepath),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_materials="EXPORT",
        export_apply=True,
        export_animations=False,
    )
    if "FINISHED" not in result or not filepath.exists():
        raise RuntimeError(f"Failed to export GLB: {filepath} (result={result})")
    return filepath.stat().st_size


def _aim_object_at(obj: bpy.types.Object, target: Vector) -> None:
    direction = target - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def setup_showcase_studio() -> None:
    """Create dark gothic studio lighting & showcase camera in a separate collection."""
    col = get_or_create_collection("StudioSetup")
    aim_center = Vector((0.35, 0.0, 1.90))

    world = bpy.context.scene.world
    if world is None:
        world = bpy.data.worlds.new("AshboundWorld")
        bpy.context.scene.world = world
    if not world.use_nodes:
        world.use_nodes = True
    bg = next((n for n in world.node_tree.nodes if n.type == "BACKGROUND"), None)
    if bg:
        bg.inputs["Color"].default_value = hex_to_linear_rgba("#161422")
        bg.inputs["Strength"].default_value = 0.85

    # Key light (cool moonlight from front-left)
    key_data = bpy.data.lights.new("KeyLight_Moon", type="AREA")
    key_data.energy = 1800.0
    key_data.size = 7.0
    key_data.color = (0.80, 0.86, 1.0)
    key_obj = bpy.data.objects.new("KeyLight_Moon", key_data)
    key_obj.location = (-6.0, -9.5, 8.2)
    _aim_object_at(key_obj, aim_center)
    col.objects.link(key_obj)

    # Warm gothic fill light (subtle torch amber from front-right)
    fill_data = bpy.data.lights.new("FillLight_Torch", type="AREA")
    fill_data.energy = 750.0
    fill_data.size = 6.0
    fill_data.color = (1.0, 0.84, 0.65)
    fill_obj = bpy.data.objects.new("FillLight_Torch", fill_data)
    fill_obj.location = (8.5, -8.0, 4.8)
    _aim_object_at(fill_obj, aim_center)
    col.objects.link(fill_obj)

    # Arcane purple rim light from rear to carve crisp bevel edges
    rim_data = bpy.data.lights.new("RimLight_Arcane", type="AREA")
    rim_data.energy = 1200.0
    rim_data.size = 11.0
    rim_data.color = (0.74, 0.50, 1.0)
    rim_obj = bpy.data.objects.new("RimLight_Arcane", rim_data)
    rim_obj.location = (0.4, 8.5, 5.8)
    _aim_object_at(rim_obj, aim_center)
    col.objects.link(rim_obj)

    # Showcase camera framing the entire 5-asset lineup cleanly with generous margins
    cam_data = bpy.data.cameras.new("ShowcaseCamera")
    cam_data.lens = 36.0
    cam_obj = bpy.data.objects.new("ShowcaseCamera", cam_data)
    cam_obj.location = (0.35, -15.6, 3.85)
    _aim_object_at(cam_obj, Vector((0.35, 0.0, 2.05)))
    col.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj


def main() -> Dict[str, Dict[str, object]]:
    BLENDER_DIR.mkdir(parents=True, exist_ok=True)
    EXPORTS_DIR.mkdir(parents=True, exist_ok=True)

    clear_scene()
    mats = build_material_library()

    builders = {
        "GothicPillar": build_gothic_pillar,
        "GothicFence": build_gothic_fence,
        "ArcaneAltar": build_arcane_altar,
        "HollowThrall": build_hollow_thrall,
        "AshWraith": build_ash_wraith,
    }

    report: Dict[str, Dict[str, object]] = {}
    asset_objects: Dict[str, List[bpy.types.Object]] = {}

    # 1. Build, normalize at (0,0,0), verify < 2000 tris, and export each GLB cleanly
    for asset_name, target_min_z, _showcase_x in ASSET_SPECS:
        objs = builders[asset_name](mats)
        asset_objects[asset_name] = objs

        metrics = normalize_asset_at_origin(objs, target_min_z=target_min_z)
        if metrics["triangles"] >= 2000:
            raise ValueError(f"{asset_name} exceeded 2000 tris limit: {metrics['triangles']}")

        glb_path = EXPORTS_DIR / f"{asset_name}.glb"
        glb_size = export_asset_glb(objs, glb_path)
        metrics["glb_path"] = str(glb_path)
        metrics["glb_bytes"] = glb_size
        report[asset_name] = metrics

    # 2. Arrange all 5 collections side-by-side in master .blend for clean inspection & editing
    for asset_name, _target_min_z, showcase_x in ASSET_SPECS:
        for obj in asset_objects[asset_name]:
            obj.location.x = showcase_x

    setup_showcase_studio()
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.update()

    # 3. Save editable master .blend file
    bpy.ops.wm.save_as_mainfile(filepath=str(MASTER_BLEND_PATH))

    print("=== ASHBOUND SANCTUM v0.4b ASSET GENERATION REPORT ===")
    for name, info in report.items():
        dx, dy, dz = info["dims"]
        min_z = info["min"][2]
        max_z = info["max"][2]
        print(
            f"  {name:14s} | Tris: {info['triangles']:4d} | "
            f"Dims (m): {dx:.2f} x {dy:.2f} x {dz:.2f} | "
            f"Z: [{min_z:.2f}, {max_z:.2f}] | "
            f"GLB: {info['glb_bytes']:,} bytes"
        )
    print(f"  Master .blend saved: {MASTER_BLEND_PATH} ({MASTER_BLEND_PATH.stat().st_size:,} bytes)")
    return report


if __name__ == "__main__":
    main()
