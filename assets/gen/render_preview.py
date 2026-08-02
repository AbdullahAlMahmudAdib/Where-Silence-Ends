"""Blender 无头渲染树 GLB 预览图"""
import bpy
import os

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "previews")
os.makedirs(OUT, exist_ok=True)
TREES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "trees")

# 清空默认场景
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)

# 相机
cam_data = bpy.data.cameras.new("preview_cam")
cam = bpy.data.objects.new("preview_cam", cam_data)
bpy.context.scene.collection.objects.link(cam)
cam.location = (6.5, -4.5, 3.2)
cam.rotation_euler = (1.25, 0, 0.9)
bpy.context.scene.camera = cam
print("CAMERA SET:", bpy.context.scene.camera.name)

sun_data = bpy.data.lights.new("sun", 'SUN')
sun = bpy.data.objects.new("sun", sun_data)
bpy.context.scene.collection.objects.link(sun)
sun.rotation_euler = (0.7, 0, -0.6)
sun_data.energy = 2.0

for name in ["tree_00", "tree_01", "tree_02", "tree_04", "tree_05", "tree_07"]:
    # 只删除网格对象（保留相机和灯光）
    for obj in list(bpy.context.scene.objects):
        obj.select_set(obj.type == 'MESH')
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=os.path.join(TREES, name + ".glb"))
    obj = bpy.context.selected_objects[0]
    obj.location = (0, 0, 0)
    # 地面
    bpy.ops.mesh.primitive_plane_add(size=16, location=(0, 0, 0))
    bpy.context.object.scale = (1, 1, 0.02)
    bpy.context.scene.render.engine = 'BLENDER_EEVEE'
    bpy.context.scene.render.resolution_x = 720
    bpy.context.scene.render.resolution_y = 900
    bpy.context.scene.render.image_settings.file_format = 'PNG'
    bpy.context.scene.render.filepath = os.path.join(OUT, name + ".png")
    print("SCENE IS:", bpy.context.scene.name, "CAM:", bpy.context.scene.camera)
    bpy.ops.render.render(scene=bpy.context.scene.name, write_still=True)
    print("RENDERED", name)
print("PREVIEWS DONE")
