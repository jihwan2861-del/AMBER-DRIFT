extends Node3D
## Imported models face +X. Keep the boss origin in flight coordinates (-Z).
const FLAGSHIP := preload("res://fleet/models/flagship_sf70.glb")
const STEP := 0.4
var bounds: AABB
var grid: Vector2i
var lower := PackedFloat32Array()
var upper := PackedFloat32Array()

func build(paint: StandardMaterial3D) -> void:
	var hull := mount(FLAGSHIP, Vector3(48,41,42),1.6)
	paint.albedo_texture = hull.get_active_material(0).albedo_texture
	paint.metallic = 0.18
	paint.roughness = 0.52
	hull.material_override = paint

func mount(asset: PackedScene, fit: Vector3, lift: float) -> MeshInstance3D:
	var scene := asset.instantiate() as Node3D
	add_child(scene)
	scene.transform = Transform3D(Basis(Vector3.UP,PI*0.5).scaled(fit),Vector3.UP*lift)
	var hull := scene.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
	hull.layers = 2
	_bake(hull.mesh,scene.transform*hull.transform)
	return hull

# Project each triangle once. Empty cells between outriggers remain passable.
func _bake(mesh: Mesh, pose: Transform3D) -> void:
	bounds = pose*mesh.get_aabb()
	grid = Vector2i(ceilf(bounds.size.x/STEP),ceilf(bounds.size.z/STEP))
	lower.resize(grid.x*grid.y)
	upper.resize(lower.size())
	lower.fill(INF)
	upper.fill(-INF)
	var faces := pose*mesh.get_faces()
	for i in range(0,faces.size(),3):
		var a := faces[i]
		var b := faces[i+1]
		var c := faces[i+2]
		var p := _cell(a)
		var q := _cell(b)
		var r := _cell(c)
		var lo := Vector2i(p.min(q).min(r).floor()).max(Vector2i.ZERO)
		var hi := Vector2i(p.max(q).max(r).floor()).min(grid-Vector2i.ONE)
		var det := (q-p).cross(r-p)
		if absf(det)<0.000001: continue
		for z in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var v := Vector2(x+0.5,z+0.5)-p
				var u := v.cross(r-p)/det
				var w := (q-p).cross(v)/det
				if u<0 or w<0 or u+w>1: continue
				var y := a.y+(b.y-a.y)*u+(c.y-a.y)*w
				var index := x+z*grid.x
				lower[index] = minf(lower[index],y)
				upper[index] = maxf(upper[index],y)

func _cell(p: Vector3) -> Vector2:
	return Vector2(p.x-bounds.position.x,p.z-bounds.position.z)/STEP

func contains_point(point: Vector3) -> bool:
	var cell := Vector2i(_cell(point).floor())
	if not Rect2i(Vector2i.ZERO,grid).has_point(cell): return false
	var index := cell.x+cell.y*grid.x
	return point.y>=lower[index]-0.25 and point.y<=upper[index]+0.25
