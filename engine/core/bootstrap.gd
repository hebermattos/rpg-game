extends Control

const WorldView = preload("res://engine/world/world_view.gd")
const ManifestLoader = preload("res://engine/content/manifest_loader.gd")

@export_file("*.json") var manifest_path: String

func _ready() -> void:
	var result := ManifestLoader.load_manifest(manifest_path)
	if not result.ok:
		%Status.text = "Configuration error\n" + "\n".join(result.errors)
		push_error(%Status.text)
		if DisplayServer.get_name() == "headless":
			get_tree().quit(1)
		return
	%Status.text = "%s\nEngine foundation ready" % result.data.title
	if result.data.modules.has("world"):
		%Status.hide()
		var view := WorldView.new()
		add_child(view)
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		view.setup(result.data.modules.world.rows, result.data.title)
	print("Loaded game package: ", result.data.id)
