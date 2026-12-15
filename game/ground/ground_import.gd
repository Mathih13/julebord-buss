@tool
extends EditorScenePostImport
## GROUND module. Godot runs this when it imports city.glb (see import_script/path in city.glb.import).
## It adds facade coordinates and smooth normals to the meshes. See ground_bake.gd. The geometry, the node
## names and the collision shapes stay as the importer made them.

const Bake := preload("res://ground/ground_bake.gd")


func _post_import(scene: Node) -> Object:
	var route: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/route.json"))
	Bake.bake_city(scene, route)
	return scene
