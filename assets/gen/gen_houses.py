"""Blender 无头脚本：生成中国农村民居 GLB 资产
用法: blender --background --python gen_houses.py
输出: ../houses/house_XX.glb
"""
import bpy
import math
import random
import os
import numpy as np

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "houses")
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


def wall_white_texture(seed):
    w = h = 512
    rng = np.random.default_rng(seed)
    y = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, w, dtype=np.float32)[None, :]
    n = rng.random((h, w)).astype(np.float32) * 0.05
    stain = np.abs(np.sin(x * 8.0 + rng.random() * 3.0)) * 0.5
    stain_mask = (stain > 0.4).astype(np.float32)
    img = np.zeros((h, w, 4), dtype=np.float32)
    base = np.array([0.82, 0.80, 0.77], dtype=np.float32)
    img[:, :, :3] = base[None, None, :] + n[..., None]
    dark = np.array([0.55, 0.53, 0.51], dtype=np.float32)
    img[:, :, :3] = img[:, :, :3] * (1.0 - stain_mask[..., None] * 0.5) + dark[None, None, :] * stain_mask[..., None]
    # 墙根苔藓
    moss = (y > 0.93).astype(np.float32) * (rng.random((h, w)) > 0.4).astype(np.float32)
    moss_c = np.array([0.35, 0.42, 0.28], dtype=np.float32)
    img[:, :, :3] = img[:, :, :3] * (1.0 - moss[..., None]) + moss_c[None, None, :] * moss[..., None]
    img[:, :, 3] = 1.0
    return make_image("wall_white", w, h, img)


def brick_texture(seed):
    w, h = 512, 512
    rng = np.random.default_rng(seed)
    img = np.zeros((h, w, 4), dtype=np.float32)
    n = rng.random((h, w)).astype(np.float32)
    base = np.array([0.42, 0.41, 0.43], dtype=np.float32)
    img[:, :, :3] = base[None, None, :] + (n * 0.12)[..., None]
    # 砖缝网格
    yy, xx = np.mgrid[0:h, 0:w]
    row = (yy // 24).astype(int)
    off = ((row % 2) * 28).astype(int)
    lx = (xx + off) % 56
    ly = yy % 24
    joint = (lx < 2) | (lx > 53) | (ly < 2) | (ly > 21)
    img[joint, :3] = 0.05
    # 随机砖色差异
    shade = rng.random((h // 24, w // 56 + 1)).astype(np.float32) * 0.3
    for r in range(h // 24):
        for c in range(w // 56 + 1):
            m = (row == r) & (np.floor((xx + off) / 56).astype(int) == c)
            img[m, :3] += shade[r, c]
    # 苔藓
    moss = rng.random((h, w)) > 0.92
    img[moss, :3] = np.array([0.25, 0.32, 0.2], dtype=np.float32)
    img[:, :, 3] = 1.0
    return make_image("brick", w, h, img)


def roof_tile_texture(seed):
    w, h = 512, 256
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:h, 0:w]
    ridge = np.abs(np.sin(np.pi * (xx % 52) / 26.0))
    n = rng.random((h, w)).astype(np.float32) * 0.06
    img = np.zeros((h, w, 4), dtype=np.float32)
    base = np.array([0.16, 0.165, 0.175], dtype=np.float32)
    img[:, :, :3] = base[None, None, :] + n[..., None]
    img[:, :, :3] *= (0.85 + ridge * 0.25)[..., None]
    row = yy // 26
    off = ((row % 2) * 26).astype(int)
    lx = (xx + off) % 52
    ly = yy % 26
    joint = (lx < 2) | (ly < 2)
    img[joint, :3] *= 0.35
    img[:, :, 3] = 1.0
    return make_image("roof", w, h, img)


def wood_texture(seed):
    w, h = 256, 256
    rng = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:h, 0:w]
    n = rng.random((h, w)).astype(np.float32) * 0.05
    grain = np.abs(np.sin(yy * 0.6 + xx * 0.03 + rng.random() * 4)) * 0.08
    img = np.zeros((h, w, 4), dtype=np.float32)
    base = np.array([0.24, 0.155, 0.105], dtype=np.float32)
    img[:, :, :3] = base[None, None, :] + n[..., None] - grain[..., None]
    img[:, :, 3] = 1.0
    return make_image("wood", w, h, img)


def new_mat(name, tex=None, color=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    if tex is not None:
        img_node = mat.node_tree.nodes.new("ShaderNodeTexImage")
        img_node.image = tex
        mat.node_tree.links.new(img_node.outputs["Color"], bsdf.inputs["Base Color"])
    if color is not None:
        bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = 0.95
    return mat


def assign_mat(obj, mat):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)


def box(size, pos=(0, 0, 0), rot=(0, 0, 0), mat=None, name=None):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=pos)
    obj = bpy.context.object
    obj.scale = size
    if name:
        obj.name = name
    if rot != (0, 0, 0):
        obj.rotation_euler = rot
    if mat is not None:
        assign_mat(obj, mat)
    return obj


def plane(size, pos, rot, mat):
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=pos)
    obj = bpy.context.object
    obj.scale = size
    obj.rotation_euler = rot
    assign_mat(obj, mat)
    return obj


# ---------------- 房屋生成 ----------------

def make_house(w, d, floors, brick, seed):
    """中国农村民居。尺寸：面宽 w、进深 d、层数 floors。"""
    rng = random.Random(seed)
    floor_h = 3.3
    wall_h = floor_h * floors
    roof_h = 2.0 + w * 0.09

    wall_tex = brick_texture(seed) if brick else wall_white_texture(seed)
    wall_mat = new_mat("wall", tex=wall_tex)
    roof_tex = roof_tile_texture(seed)
    roof_mat = new_mat("roof", tex=roof_tex)
    wood_mat = new_mat("wood", tex=wood_texture(seed))
    dark_mat = new_mat("dark", color=(0.12, 0.115, 0.125))
    stone_mat = new_mat("stone", color=(0.38, 0.38, 0.4))

    # ---- 墙体 ----
    body = box((d, wall_h, w), (0, wall_h * 0.5, 0), mat=wall_mat, name="body")
    # 勒脚
    box((d + 0.15, 0.7, w + 0.15), (0, 0.35, 0), mat=dark_mat, name="skirting")

    # ---- 双坡屋顶（bmesh 挤出坡面）----
    ew = d + 1.2  # 出檐后的进深
    ez = w + 1.8  # 出檐后的面宽
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, wall_h + roof_h * 0.5, 0))
    roof = bpy.context.object
    roof.name = "roof"
    roof.scale = (ew, roof_h, ez)
    # 进入编辑模式：把顶面两边向中间收拢形成坡
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='DESELECT')
    bpy.ops.object.mode_set(mode='OBJECT')
    mesh = roof.data
    # 顶部 4 个顶点（y 最大面）
    top_ys = [v for v in mesh.vertices if abs(v.co.y - 0.5) < 1e-4]
    mid_ys = [v for v in mesh.vertices if abs(v.co.y) < 1e-4]
    # 坡面：顶面顶点向 x=0 收拢，形成屋脊线
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(mesh)
    for v in bm.verts:
        if abs(v.co.y - 0.5) < 1e-4:
            v.co.x *= 0.18  # 屋脊收窄
    bm.to_mesh(mesh)
    bm.free()
    bpy.ops.object.mode_set(mode='OBJECT')
    assign_mat(roof, roof_mat)
    bpy.ops.object.shade_smooth()

    # 屋脊瓦条
    ridge = box((0.5, 0.22, ez + 0.2), (0, wall_h + roof_h, 0), mat=dark_mat, name="ridge")
    # 屋脊两端翘角
    for side in [-1, 1]:
        tip = box((0.14, 0.4, 0.9), (0, wall_h + roof_h + 0.18, side * (ez * 0.5 - 0.1)),
                  rot=(0, 0, math.radians(35) * -side), mat=dark_mat, name="tip")
    # 屋脊中堆
    box((0.5, 0.42, 0.3), (0, wall_h + roof_h + 0.35, 0), mat=dark_mat, name="finial")

    # ---- 门窗（贴墙）----
    front = -d * 0.5
    # 正门
    door = box((0.14, 2.3, 1.5), (front - 0.06, 1.15, 0), mat=wood_mat, name="door")
    for s in [-1, 1]:
        box((0.16, 2.5, 0.16), (front - 0.06, 1.25, s * 0.85), mat=wood_mat)
    box((0.16, 0.18, 1.75), (front - 0.06, 2.45, 0), mat=wood_mat)
    # 门楼（门上方小披檐）
    hood = box((1.3, 0.75, 2.6), (front - 0.55, wall_h * 0.88, 0), mat=roof_mat, name="hood")

    # 窗户
    glass_tex = None  # 玻璃用纯色带发光？GLB 无 emissive 需 KHR——用亮黄纯色近似
    glass_mat = new_mat("glass", color=(1.0, 0.78, 0.42))
    win_zs = [w * 0.28, -w * 0.28]
    for fl in range(floors):
        wy = fl * floor_h + 1.8
        for wz in win_zs:
            # 窗框
            box((0.12, 1.7, 1.5), (front - 0.05, wy, wz), mat=wood_mat)
            # 玻璃（窗内，微凹；朝向 -x 即朝向路）
            plane((1.1, 1.3, 1.0), (front - 0.1, wy, wz), (0, -math.pi / 2, 0), glass_mat)
            # 窗棂
            for gx in [-0.35, 0.0, 0.35]:
                box((0.06, 1.35, 0.05), (front - 0.08, wy, wz + gx), mat=wood_mat)
            box((0.06, 0.05, 1.2), (front - 0.08, wy + 0.15, wz), mat=wood_mat)
            # 窗台
            box((0.3, 0.08, 1.7), (front - 0.2, wy - 0.95, wz), mat=stone_mat)

    # 二层阳台（两层且半数）
    if floors == 2 and rng.random() < 0.5:
        bw = w * 0.6
        deck = box((1.6, 0.16, bw), (front + 0.85, floor_h + 1.15, 0), mat=wood_mat, name="deck")
        for y in [0.3, 0.95]:
            box((0.1, 0.1, bw), (front + 0.85, floor_h + 1.15 + y, 0), mat=wood_mat)
        n_posts = int(bw / 0.8)
        for i in range(n_posts):
            box((0.08, 1.05, 0.08), (front + 0.85, floor_h + 1.15 + 0.52, -bw * 0.5 + bw * (i + 0.5) / n_posts), mat=wood_mat)
        # 阳台门
        box((0.12, 2.2, 1.3), (front + 0.02, floor_h + 1.15, 0), mat=wood_mat)
        # 晾衣杆
        box((0.08, 0.08, w * 0.8), (front + 1.5, floor_h + 1.75, 0), mat=wood_mat)

    # 石阶
    for st_i in range(2):
        box((0.55, 0.16, 2.4 - st_i * 0.5), (front - 0.5 - st_i * 0.55, 0.16 + st_i * 0.16, 0), mat=stone_mat)

    # 烟囱
    if rng.random() < 0.4:
        box((0.75, 1.5, 0.75), (-d * 0.25, wall_h + roof_h * 0.5, -w * 0.32), mat=wall_mat, name="chimney")


def export_house(w, d, floors, brick, seed, path):
    clear_scene()
    make_house(w, d, floors, brick, seed)
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = "House"
    # 关键：烘焙掉 join 带来的位移/缩放（否则 GLB 根节点带非均匀缩放与平移）
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # Blender→glTF 转换只把 Z 轴转到 Y；房屋当前高沿 Y，先绕 X 转 90° 让高沿 Z
    obj.rotation_euler = (math.radians(90), 0, 0)
    bpy.ops.object.transform_apply(rotation=True)
    # 平移网格使墙脚（Z 最小处，现在是高度方向）贴到 z=0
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
        # (w, d, floors, brick, seed)
        (12.0, 8.0, 1, False, 41),   # 白墙一层
        (13.5, 8.5, 2, True, 42),    # 青砖两层
        (11.5, 7.5, 1, True, 43),    # 青砖一层
        (14.0, 9.0, 2, False, 44),   # 白墙两层
        (12.5, 8.0, 2, True, 45),    # 青砖两层带阳台
        (11.0, 7.5, 1, False, 46),   # 白墙一层小户
    ]
    for i, (w, d, fl, br, sd) in enumerate(variants):
        export_house(w, d, fl, br, sd, os.path.join(OUT_DIR, f"house_{i:02d}.glb"))
    print("ALL HOUSES DONE")


if __name__ == "__main__":
    main()
