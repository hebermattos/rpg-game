extends Control

const WorldView = preload("res://engine/world/world_view.gd")
const AdventureView = preload("res://engine/adventure/adventure_view.gd")
const PartyView = preload("res://engine/party/party_view.gd")
const ManifestLoader = preload("res://engine/content/manifest_loader.gd")

@export_file("*.json") var manifest_path: String
var game_data: Dictionary
var party: Array[Dictionary] = []
var party_view: Control

func _ready() -> void:
	var result := ManifestLoader.load_manifest(manifest_path)
	if not result.ok:
		%Status.text = "Configuration error\n" + "\n".join(result.errors)
		push_error(%Status.text)
		if DisplayServer.get_name() == "headless":
			get_tree().quit(1)
		return
	game_data = result.data
	%Status.text = "%s\nEngine foundation ready" % game_data.title
	if game_data.modules.has("party"):
		%Status.hide()
		var view := PartyView.new()
		party_view = view
		add_child(view)
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		view.setup(game_data.modules.party, game_data.title, game_data.modules.get("adventure", {}).get("visuals", {}))
		view.confirmed.connect(_party_confirmed)
	else:
		_open_world()
	print("Loaded game package: ", game_data.id)

func _party_confirmed(members: Array[Dictionary]) -> void:
	party = members
	party_view.hide()
	party_view.queue_free()
	party_view = null
	_open_world()

func _open_world() -> void:
	if game_data.modules.has("adventure"):
		%Status.hide()
		var adventure := AdventureView.new()
		add_child(adventure)
		adventure.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		adventure.setup(game_data.modules.adventure, party)
	elif game_data.modules.has("world"):
		%Status.hide()
		var view := WorldView.new()
		add_child(view)
		view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		view.setup(game_data.modules.world.rows, game_data.title, party)
	else:
		%Status.show()
