extends SceneTree

const AudioTeardown = preload("res://tests/support/audio_teardown.gd")

const Main = preload("res://games/demo/main.tscn")
const AdventureView = preload("res://engine/adventure/adventure_view.gd")
const SaveStore = preload("res://engine/adventure/save_store.gd")
const SkillDetails = preload("res://engine/presentation/skill_details.gd")
const Localization = preload("res://engine/content/game_localization.gd")

var checks := 0
var failures := 0

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: ", description)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := Main.instantiate()
	root.add_child(main)
	main.save_path = "user://language_test_%d.json" % OS.get_process_id()
	main.title_view.start_button.pressed.emit()
	check(main.language_view != null and main.party_view == null, "New game opens language selection before party")
	check(main.language_view.buttons.has_all(["en", "pt_br"]), "English and Portuguese choices available")
	main.language_view.buttons["en"].pressed.emit()
	var view: Control = main.party_view
	check(view != null and view.selectors.size() == 4 and view.cards.size() == 4, "Four selectable portrait cards")
	await process_frame
	var bounds: Rect2 = view.get_global_rect()
	check(bounds.encloses(view.details.get_global_rect()) and view.details.scroll_active, "Scrollable details stay inside canvas")
	for card: PanelContainer in view.cards:
		check(card.get_global_rect().size.y >= 48, "Card has touch-friendly size")
	_inspect_every_class(view, "Cost:")
	var selector: OptionButton = view.selectors[0]
	selector.select(7)
	selector.item_selected.emit(7)
	check(view.roster.choices[0] == "bard" and view.details.get_parsed_text().contains("Finale"), "Class selection shows final skill too")
	var start: Button = _button(view, "Begin adventure")
	check(start != null, "English start button")
	start.pressed.emit()
	check(main.party.size() == 4 and main.party[0].class_id == "bard", "Selected party retained")
	var world: AdventureView = main.active_view
	check(world.state.move(Vector2i.RIGHT), "Exploration started")
	main._open_title()
	main.title_view.start_button.pressed.emit()
	main.language_view.buttons["pt_br"].pressed.emit()
	view = main.party_view
	check(view.selectors[0].get_item_text(0) == "Guerreiro" and view.details.get_parsed_text().contains("Força"), "Portuguese class names and attributes")
	check(view.details.get_parsed_text().contains("Golpe Pesado") and view.details.get_parsed_text().contains("absorve"), "Portuguese skill names and compound effect explanation")
	_inspect_every_class(view, "Custo:")
	view.selectors[0].select(0)
	view.selectors[0].item_selected.emit(0)
	check(_button(view, "Voltar") != null and _button(view, "Começar aventura") != null, "Portuguese party actions")
	_button(view, "Começar aventura").pressed.emit()
	world = main.active_view
	check(world.state.catalog.locale == "pt_br" and world.state.members[0].class_name == "Guerreiro" and world.state.current_map().name == "Vila de Fernbrook", "Exploration and party use selected language")
	check(world.state.equipment.catalog["training_sword"].name == "Espada de Treino", "Equipment names localized")
	world._open_menu()
	world.panel.member_buttons[0].pressed.emit()
	check(_button(world.panel, "Ficha") != null and _button(world.panel, "Habilidades") != null and _button(world.panel, "Equipamentos") != null, "Character submenu is localized")
	var skills_button := _button(world.panel, "Habilidades")
	if skills_button != null:
		skills_button.pressed.emit()
		check(world.character_page == "skills", "Localized skill action opens the character skills")
	world._close_menu()
	var villagers := world.state.active_npcs()
	check(villagers.size() == 2 and villagers[0].definition.dialogue.begins_with("Que dia bonito"), "Villager dialogue is localized")
	var original_map: String = world.state.map_id
	var original_position: Vector2i = world.state.player
	world.state.map_id = "equipment_shop"
	world.state.player = Vector2i(3, 3)
	world._move(Vector2i.UP)
	check(world.overlay_buttons.action.text == "Ação" and not world.state.shop_pending, "Localized action button is required to talk")
	world.overlay_buttons.action.pressed.emit()
	check(world.state.shop_pending and world.header.text == "Mercador Alden" and world.state.shop.greeting.begins_with("Olá, viajantes!"), "Merchant name and dialogue are localized")
	var decline := _button(world.panel, "Não")
	check(decline != null and _button(world.panel, "Sim") != null, "Merchant choices localized")
	if decline != null:
		decline.pressed.emit()
	else:
		world.state.close_shop()
	world.state.map_id = original_map
	world.state.player = original_position
	world._refresh()
	check(SaveStore.write(main.save_path, main.game_data, world.state), "Portuguese save written")
	var snapshot := SaveStore.snapshot(main.game_data.id, world.state)
	check(snapshot.locale == "pt_br", "Save contains selected locale")
	snapshot.locale = "missing"
	check(SaveStore.restore(snapshot, main.source_game_data).is_empty(), "Unknown saved language rejected")
	main._open_title()
	main.title_view.start_button.pressed.emit()
	main.language_view.buttons["en"].pressed.emit()
	check(main.party_view.selectors[0].get_item_text(0) == "Warrior", "Switching back restores original English content")
	main._open_title()
	main.title_view.load_button.pressed.emit()
	world = main.active_view
	check(world.state.catalog.locale == "pt_br" and main.ui.text("attack") == "Atacar" and world.state.members[0].class_name == "Guerreiro", "Loading restores saved language rather than current preference")
	var canonical: Dictionary = main.source_game_data
	check(canonical.modules.party.classes[0].name == "Warrior", "Localization does not mutate canonical package")
	var invalid := canonical.duplicate(true)
	invalid.modules.presentation.language_choices.invalid = "Unsupported"
	check(not Localization.validate(invalid).is_empty(), "Runtime rejects unavailable language choice")
	invalid = canonical.duplicate(true)
	invalid.modules.presentation.content_locales.pt_br["class.unknown.name"] = "Unknown"
	check(not Localization.validate(invalid).is_empty(), "Runtime rejects unknown translation reference")
	DirAccess.remove_absolute(main.save_path)
	main.queue_free()
	await AudioTeardown.drain(self)
	print("%d party UI and language checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _inspect_every_class(view: Control, cost: String) -> void:
	for i in view.roster.config.classes.size():
		view.selectors[0].select(i)
		view.selectors[0].item_selected.emit(i)
		var job: Dictionary = view.roster.config.classes[i]
		var text: String = view.details.get_parsed_text()
		for skill: Dictionary in job.skills:
			var required := int(skill.required_level)
			var status: String = view.ui.text("skill_unlock", [required]) + " • " + view.ui.text("skill_unlocked" if required == 1 else "skill_locked")
			check(text.contains(skill.name + "\n" + status + "\n" + cost + " " + str(int(skill.combat.mp_cost))), "Skill level, status and cost: " + skill.id)
			check(SkillDetails.unlock_status(skill, view.ui, required).ends_with(view.ui.text("skill_unlocked")), "Unlock status changes at required level: " + skill.id)

func _button(view: Node, label: String) -> Button:
	if view is Button and view.text == label:
		return view
	for child in view.get_children():
		var result := _button(child, label)
		if result != null:
			return result
	return null
