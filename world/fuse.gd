class_name Fuse
extends MeshInstance3D
## 把一個角色的所有零件合成一個網格，用骨架帶動，一次就畫完。
## 原本的零件節點留著當關節：動畫照樣轉它們，這裡每格把位置抄進骨架。

static var _cache: Dictionary = {}      # 造型 → 合併好的網格
var skel: RID
var parts: Array = []                   # [節點, 起始骨頭, 布料或 null]
var root: Node3D


static func make(root_: Node3D, nodes: Array, key: String, box: AABB) -> Fuse:
	var f: Fuse = Fuse.new()
	f.root = root_
	var n: int = 0
	for m: MeshInstance3D in nodes:
		var rig: ClothRig = m.get_parent() as ClothRig
		f.parts.append([m, n, rig])
		n += rig.def.bones if rig else 1
	if not _cache.has(key):
		_cache[key] = _bake(nodes, f.parts)
	f.mesh = _cache[key]
	f.skel = RenderingServer.skeleton_create()
	RenderingServer.skeleton_allocate_data(f.skel, n)
	f.custom_aabb = box
	root_.add_child(f)
	return f


static func _bake(nodes: Array, list: Array) -> ArrayMesh:
	var out: ArrayMesh = ArrayMesh.new()
	for glow: bool in [false, true]:
		var v: PackedVector3Array = PackedVector3Array()
		var nr: PackedVector3Array = PackedVector3Array()
		var c: PackedColorArray = PackedColorArray()
		var a: PackedVector2Array = PackedVector2Array()
		var b: PackedVector2Array = PackedVector2Array()
		var ix: PackedInt32Array = PackedInt32Array()
		var bi: PackedInt32Array = PackedInt32Array()
		var bw: PackedFloat32Array = PackedFloat32Array()
		for q: int in nodes.size():
			for s: Array in (nodes[q] as MeshInstance3D).get_meta("surfs"):
				if s[1] != glow:
					continue
				var arr: Array = s[0]
				var base: int = v.size()
				var cnt: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				v.append_array(arr[Mesh.ARRAY_VERTEX])
				nr.append_array(arr[Mesh.ARRAY_NORMAL])
				c.append_array(arr[Mesh.ARRAY_COLOR])
				if not glow:
					a.append_array(arr[Mesh.ARRAY_TEX_UV])
					b.append_array(arr[Mesh.ARRAY_TEX_UV2])
				for i: int in arr[Mesh.ARRAY_INDEX]:
					ix.append(base + i)
				var first: int = list[q][1]
				if arr[Mesh.ARRAY_BONES] != null:
					for i: int in arr[Mesh.ARRAY_BONES]:
						bi.append(first + i)
					bw.append_array(arr[Mesh.ARRAY_WEIGHTS])
				else:
					var one: PackedInt32Array = PackedInt32Array([first, first, first, first])
					var w: PackedFloat32Array = PackedFloat32Array([1.0, 0.0, 0.0, 0.0])
					for i: int in cnt:
						bi.append_array(one)
						bw.append_array(w)
		if v.is_empty():
			continue
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nr
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = ix
		if not glow:
			arr[Mesh.ARRAY_TEX_UV] = a
			arr[Mesh.ARRAY_TEX_UV2] = b
		arr[Mesh.ARRAY_BONES] = bi
		arr[Mesh.ARRAY_WEIGHTS] = bw
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, Sculpt.glow_mat() if glow else Sculpt.body_mat())
	return out


func _ready() -> void:
	_attach()


## MeshInstance3D 每次進入場景都會把骨架設回自己的（空的），所以打鐵後回到店裡要重新接上
func _attach() -> void:
	if is_inside_tree():
		RenderingServer.instance_attach_skeleton(get_instance(), skel)
		pose()


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE and skel.is_valid():
		_attach()
		_attach.call_deferred()
	if what == NOTIFICATION_PREDELETE and skel.is_valid():
		RenderingServer.free_rid(skel)


const GONE: Transform3D = Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

## 每格呼叫：關節的位置抄進骨架
func pose() -> void:
	if not is_inside_tree():
		return
	var inv: Transform3D = root.global_transform.affine_inverse()
	for p: Array in parts:
		var m: MeshInstance3D = p[0]
		var x: Transform3D = inv * m.global_transform if m.is_visible_in_tree() else GONE
		var at: int = p[1]
		RenderingServer.skeleton_bone_set_transform(skel, at, x)
		if p[2]:
			var b: Array[Transform3D] = (p[2] as ClothRig).bones
			for i: int in range(1, b.size()):
				RenderingServer.skeleton_bone_set_transform(skel, at + i, x * b[i])


## 掉落的零件需要單獨的網格
static func solo(m: MeshInstance3D) -> Mesh:
	if not m.has_meta("surfs"):
		return m.mesh
	return Sculpt.build(m.get_meta("surfs"))
