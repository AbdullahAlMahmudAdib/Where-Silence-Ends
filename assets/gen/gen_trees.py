"""Blender 无头脚本：生成写实树 GLB 资产
用法: blender --background --python gen_trees.py
输出: ../trees/tree_XX.glb
"""
import bpy
import math
import random
import numpy as np
from mathutils import Quaternion

OUT_DIR = "E:/xiangjianxiaoxiang/trees"
# 用相对项目路径
import os
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "trees")
os.makedirs(OUT_DIR, exist_ok=True)

# ---------------- 工具 ----------------

def clear_scene():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat)
    for img in list(bpy.data.images):
        bpy.data.images.remove(img)


def make_image(name, w, h, rgba):
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels[:] = rgba.flatten().astype(np.float32)
    img.pack()
    return img


def bark_texture(seed):
    w = h = 512
    rng = np.random.default_rng(seed)
    y = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, w, dtype=np.float32)[None, :]
    n = rng.random((h, w)).astype(np.float32) * 0.08
    # 纵向裂纹：低频正弦扰动 + 随机相位
    cracks = np.abs(np.sin(x * 30.0 + rng.random() * 6.0)) * 0.5
    crack_mask = (cracks > 0.42).astype(np.float32)
    base = np.array([0.17, 0.115, 0.075], dtype=np.float32)
    img = np.zeros((h, w, 4), dtype=np.float32)
    img[:, :, :3] = base[None, None, :] + n[..., None]
    dark = np.array([0.05, 0.035, 0.025], dtype=np.float32)
    img[:, :, :3] = img[:, :, :3] * (1.0 - crack_mask[..., None] * 0.85) + dark[None, None, :] * crack_mask[..., None]
    img[:, :, 3] = 1.0
    return make_image("bark", w, h, img)


def leaf_texture(seed):
    w = h = 64
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:h, 0:w]
    cx, cy = w * 0.5, h * 0.62
    a, b = w * 0.46, h * 0.34
    d = ((xx - cx) / a) ** 2 + ((yy - cy) / b) ** 2
    leaf = (d <= 1.0)
    img = np.zeros((h, w, 4), dtype=np.float32)
    img[:, :, 0] = 0.13
    img[:, :, 1] = 0.20
    img[:, :, 2] = 0.10
    # 中脉
    vein = (np.abs(xx - cx) < 2) & leaf
    img[vein, :3] *= 0.55
    # 随机斑驳
    mottle = rng.random((h, w)) > 0.75
    img[mottle & leaf, :3] *= 0.8
    img[leaf, 3] = 1.0
    img[~leaf, 3] = 0.0
    return make_image("leaf", w, h, img)


def new_mat(name, color=None, tex=None, alpha=False):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    if tex is not None:
        img_node = mat.node_tree.nodes.new("ShaderNodeTexImage")
        img_node.image = tex
        mat.node_tree.links.new(img_node.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha:
            mat.node_tree.links.new(img_node.outputs["Alpha"], bsdf.inputs["Alpha"])
    if color is not None:
        bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = 1.0
    if alpha:
        mat.blend_method = 'BLEND'
        mat.show_transparent_back = False
        bsdf.inputs["Alpha"].default_value = 1.0
    return mat


def assign_mat(obj, mat):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)


def cone(radius1, radius2, depth, pos, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=radius1, radius2=radius2,
                                    depth=depth, location=pos)
    obj = bpy.context.object
    obj.rotation_euler = rot
    bpy.ops.object.shade_smooth()
    return obj


def cylinder(radius, depth, pos, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=radius, depth=depth, location=pos)
    obj = bpy.context.object
    obj.rotation_euler = rot
    bpy.ops.object.shade_smooth()
    return obj


def plane(size, pos, rot_euler):
    bpy.ops.mesh.primitive_plane_add(size=size, location=pos)
    obj = bpy.context.object
    obj.rotation_euler = rot_euler
    return obj


# ---------------- 树生成 ----------------

def make_tree(height, style, seed, bark_mat, leaf_mat):
    """style: 0 阔叶 / 1 松树 / 2 老树。返回枝干列表。"""
    rng = random.Random(seed)
    objs = []

    def branch(pos, direction, length, radius, depth, max_depth):
        # 本段枝干：锥台（圆台）
        obj = cone(radius, radius * 0.75, length, pos)
        # 对齐 +Z 到 direction
        up = np.array([0.0, 0.0, 1.0])
        d = np.array(direction)
        d = d / np.linalg.norm(d)
        axis = np.cross(up, d)
        ang = math.acos(np.clip(np.dot(up, d), -1, 1))
        if np.linalg.norm(axis) > 1e-6:
            quat = Quaternion((math.cos(ang / 2),) + tuple(axis / np.linalg.norm(axis) * math.sin(ang / 2)))
            obj.rotation_mode = 'QUATERNION'
            obj.rotation_quaternion = quat
        assign_mat(obj, bark_mat)
        objs.append(obj)
        end = np.array(pos) + d * length

        if depth <= 0:
            return end
        # 子枝
        n_children = rng.randint(2, 4) if depth > 1 else rng.randint(1, 3)
        for _ in range(n_children):
            # 偏转方向（向下生长的概率低）
            spread = rng.uniform(0.25, 0.5)
            az = rng.uniform(0, math.tau)
            nd = d + np.array([math.sin(spread) * math.cos(az), math.sin(spread) * math.sin(az), math.cos(spread) - 1.0])
            nd = nd / np.linalg.norm(nd)
            branch(end, nd, length * rng.uniform(0.6, 0.78), radius * rng.uniform(0.55, 0.7), depth - 1, max_depth)
        return end

    trunk_top = height * (0.42 if style == 1 else 0.5)
    if style == 1:
        # 松树：直主干 + 层状轮生枝
        trunk = cone(height * 0.055, height * 0.045, trunk_top, (0, 0, 0))
        assign_mat(trunk, bark_mat)
        objs.append(trunk)
        layers = 4
        for li in range(layers):
            y = trunk_top * (0.2 + 0.8 * li / layers)
            nb = rng.randint(3, 4)
            for _ in range(nb):
                az = rng.uniform(0, math.tau)
                # 轮生枝略向上
                nd = np.array([math.cos(az) * 0.35, math.sin(az) * 0.35, 0.5])
                nd = nd / np.linalg.norm(nd)
                bl = height * rng.uniform(0.16, 0.24) * (1.0 - li / layers * 0.5)
                branch(np.array([0.0, 0.0, y]), nd, bl, height * 0.02, 0, 2)
    elif style == 2:
        # 老树：歪干 + 粗壮分枝 + 疏冠
        lean = rng.uniform(-0.18, 0.18)
        trunk = cone(height * 0.075, height * 0.06, trunk_top, (lean * height * 0.3, 0, 0), (0, lean * 0.3, 0))
        assign_mat(trunk, bark_mat)
        objs.append(trunk)
        for _ in range(rng.randint(3, 5)):
            az = rng.uniform(0, math.tau)
            nd = np.array([math.cos(az) * 0.5, math.sin(az) * 0.5, 0.45])
            nd = nd / np.linalg.norm(nd)
            branch(np.array([lean * height * 0.3, 0.0, trunk_top * 0.7]), nd,
                   height * rng.uniform(0.18, 0.28), height * 0.03, 0, 2)
    else:
        # 阔叶：主干分叉 + 大冠
        branch(np.array([0.0, 0.0, 0.0]), np.array([0.0, 0.0, 1.0]), trunk_top,
               height * 0.05, 0, 3)
    return objs


def add_solid_crown(height, style, seed, crown_mat):
    """树冠实心主体：2-4 个椭球（阔叶/老树），颜色足够亮、球足够大，与树干连成一体"""
    rng = random.Random(seed + 555)
    objs = []
    if style == 1:
        return objs  # 松树已有实心锥体
    cz = height * 0.5
    cr = height * 0.33
    n = 3 if style == 2 else 4
    for _ in range(n):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, location=(0, 0, 0))
        sp = bpy.context.object
        r = cr * rng.uniform(0.75, 1.05)
        sp.scale = (r, r * rng.uniform(0.85, 1.1), r * rng.uniform(0.7, 1.0))
        sp.location = (rng.uniform(-0.08, 0.08) * height,
                       rng.uniform(-0.08, 0.08) * height,
                       cz + rng.uniform(-0.05, 0.2) * height)
        assign_mat(sp, crown_mat)
        bpy.ops.object.shade_smooth()
        objs.append(sp)
    return objs


def add_canopy(height, style, seed, leaf_mat):
    """树冠叶片：在树冠区域撒叶面片（加密、改小、带倾斜角）"""
    rng = random.Random(seed + 999)
    objs = []
    n_leaves = int(height * 18)  # 每米 18 片
    if style == 1:
        # 松树：锥形分布
        for _ in range(n_leaves):
            t = rng.random()
            r = height * 0.34 * (1.0 - t * 0.85)
            a = rng.uniform(0, math.tau)
            pos = (math.cos(a) * r * rng.uniform(0.5, 1.0),
                   math.sin(a) * r * rng.uniform(0.5, 1.0),
                   height * 0.42 + t * height * 0.55 + rng.uniform(-0.04, 0.04))
            sz = rng.uniform(0.2, 0.42)
            p = plane(sz, pos, (rng.uniform(-0.8, 0.3), a, rng.uniform(-0.5, 0.5)))
            assign_mat(p, leaf_mat)
            objs.append(p)
    else:
        # 阔叶/老树：椭球壳层（中心沿 Z 轴，与树干一致）
        cx = 0.0
        cz = height * 0.52
        cr = height * (0.36 if style == 0 else 0.32)
        for _ in range(n_leaves):
            az = rng.uniform(0, math.tau)
            phi = math.acos(rng.uniform(-1, 1))
            rr = cr * rng.uniform(1.0, 1.28)  # 在实心冠表面外侧
            pos = (cx + math.sin(phi) * math.cos(az) * rr,
                   math.sin(phi) * math.sin(az) * rr,
                   cz + abs(math.cos(phi)) * rr * 0.85)
            sz = rng.uniform(0.28, 0.5)
            # 叶片略倾斜、随机朝向
            p = plane(sz, pos, (rng.uniform(-0.9, 0.4), rng.uniform(0, math.tau), rng.uniform(-0.5, 0.5)))
            assign_mat(p, leaf_mat)
            objs.append(p)
    return objs


def export_tree(style, seed, height, path):
    clear_scene()
    bark_tex = bark_texture(seed)
    leaf_tex = leaf_texture(seed + 7)
    bark_mat = new_mat("bark", tex=bark_tex)
    leaf_mat = new_mat("leaf", tex=leaf_tex, alpha=True)
    crown_mat = new_mat("crown", color=(0.16, 0.24, 0.13))  # 亮一点的墨绿，夜里可见
    make_tree(height, style, seed, bark_mat, leaf_mat)
    add_solid_crown(height, style, seed, crown_mat)
    add_canopy(height, style, seed, leaf_mat)
    # 合并所有网格
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = "Tree"
    # 关键：烘焙掉 join 带来的位移/缩放（否则 GLB 根节点带非均匀缩放与平移）
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # 树沿 Blender Z 生长：平移网格使根部（Z 最小处）贴到 y=0 地面
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    minz = min(v.co.z for v in bm.verts)
    if minz < -0.001:
        bmesh.ops.translate(bm, vec=(0, 0, -minz), verts=bm.verts)
    bm.to_mesh(obj.data)
    bm.free()
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True)
    print("EXPORTED", path)


def main():
    variants = [
        # (style, seed, height)
        (0, 11, 10.5), (0, 12, 8.5), (0, 13, 12.0), (0, 14, 9.5),
        (1, 21, 11.0), (1, 22, 9.0), (1, 23, 13.0),
        (2, 31, 8.0), (2, 32, 9.5), (2, 33, 7.0),
    ]
    for i, (style, seed, h) in enumerate(variants):
        export_tree(style, seed, h, os.path.join(OUT_DIR, f"tree_{i:02d}.glb"))
    print("ALL TREES DONE")


if __name__ == "__main__":
    main()
