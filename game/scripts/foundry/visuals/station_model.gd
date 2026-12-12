class_name StationModel
## The shapes of a station made in Blender (tools/blender/foundry_kit.py): one GLB per station, one mesh
## per material of the game, each named after its part. The file carries no materials; the station puts
## its own on (the scans of StationKit), and every vertex holds the seed and grain axis the scan shaders
## read, as EnvMesh.merge writes them. Built in the station's own frame, so a part sits where it belongs
## when it is added under the station (or, for a part that moves, under a node at its pivot).

static var _cache := {}


## The parts of the model at `path`: name -> [Mesh, Transform3D in the model's frame]. Empty if the file
## is missing (the station then shows what it has without it).
static func parts(path: String) -> Dictionary:
	if _cache.has(path):
		return _cache[path]
	var out := {}
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("StationModel: cannot load %s" % path)
	else:
		var root := scene.instantiate() as Node3D
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var xf := mi.transform
			var up := mi.get_parent() as Node3D
			while up != null and up != root:
				xf = up.transform * xf
				up = up.get_parent() as Node3D
			out[String(mi.name)] = [mi.mesh, xf]
		root.free()
	_cache[path] = out
	return out


## Adds part `name` of `model` (from parts()) under `parent` with `material`. `at_pivot`: the part turns
## about its own origin and `parent` stands there, so the part goes in without its offset.
static func add(parent: Node3D, model: Dictionary, name: String, material: Material, at_pivot := false,
		shadows := true) -> MeshInstance3D:
	if not model.has(name):
		push_error("StationModel: no part %s" % name)
		return null
	var part: Array = model[name]
	return StationKit.add(parent, part[0], material, Transform3D() if at_pivot else part[1], shadows)


## Where part `name` has its origin in the model's frame (the pivot of a moving part).
static func pivot(model: Dictionary, name: String) -> Vector3:
	return (model[name][1] as Transform3D).origin if model.has(name) else Vector3.ZERO
