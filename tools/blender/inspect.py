import bpy, sys
path = sys.argv[sys.argv.index("--")+1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)
for o in bpy.data.objects:
    print("OBJ", o.type, o.name, "parent=", o.parent.name if o.parent else None, "dims=", tuple(round(d,2) for d in o.dimensions))
print("ACTIONS", len(bpy.data.actions))
for a in bpy.data.actions:
    print("  ", a.name, tuple(a.frame_range))
print("ENGINES", [e for e in bpy.types.RenderEngine.__subclasses__()])
import bpy
print("ENGINE ENUM", [i.identifier for i in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items])
