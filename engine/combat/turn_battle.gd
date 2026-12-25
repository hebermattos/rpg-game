extends RefCounted
## Minimal deterministic command-based combat. Party HP is shared with the adventure.

const Consumables = preload("res://engine/party/consumables.gd")
const EnemyTargeting = preload("res://engine/combat/enemy_targeting.gd")
const BattleModifiers = preload("res://engine/combat/battle_modifiers.gd")
const SkillEffects = preload("res://engine/combat/skill_effects.gd")
const TextCatalog = preload("res://engine/content/text_catalog.gd")
var catalog: RefCounted = TextCatalog.new()

var members: Array[Dictionary]
const MAX_ENEMIES := 9
var enemies: Array[Dictionary] = []
var enemy_health: Array[int] = []
var selected_enemy := 0
# Compatibility accessors for single-enemy callers and the current target.
var enemy: Dictionary:
	get: return enemies[selected_enemy]
var enemy_hp: int:
	get: return enemy_health[selected_enemy]
	set(value): enemy_health[selected_enemy] = value

func select_enemy(index: int) -> bool:
	if index < 0 or index >= enemies.size() or enemy_health[index] <= 0 or not outcome.is_empty():
		return false
	selected_enemy = index
	return true

func _select_enemy() -> void:
	if enemy_hp > 0:
		return
	for i in enemy_health.size():
		if enemy_health[i] > 0:
			selected_enemy = i
			return

func _all_enemies_defeated() -> bool:
	return not enemy_health.any(func(value: int) -> bool: return value > 0)
var attack_attributes: Array
var defense_attribute: String
var turn := 0
var outcome := ""
var message := ""
var defended: Dictionary = {}
var enemy_ai := EnemyTargeting.new()
var last_events: Array[Dictionary] = []
var skill_uses: Dictionary = {}
var shields: Dictionary = {}
var modifiers := BattleModifiers.new()
var equipment: RefCounted
var formation: Dictionary = {}

func _attributes(member: Dictionary) -> Dictionary:
	return equipment.effective_attributes(member) if equipment != null else member.attributes

func setup(party: Array[Dictionary], definition: Dictionary, rules: Dictionary, localization: RefCounted = null, equipment_service: RefCounted = null) -> void:
	setup_group(party, [definition], rules, localization, equipment_service)

func setup_group(party: Array[Dictionary], definitions: Array, rules: Dictionary, localization: RefCounted = null, equipment_service: RefCounted = null) -> void:
	assert(not definitions.is_empty() and definitions.size() <= MAX_ENEMIES)
	equipment = equipment_service
	formation = rules.get("formation", {})
	if localization != null:
		catalog = localization
	members = party
	enemies.clear()
	enemy_health.clear()
	selected_enemy = 0
	for definition: Dictionary in definitions:
		enemies.append(definition.duplicate(true))
		enemy_health.append(int(definition.hp))
	attack_attributes = rules.attack_attributes
	defense_attribute = rules.defense_attribute
	turn = 0
	outcome = ""
	defended.clear()
	enemy_ai.reset()
	last_events.clear()
	skill_uses.clear()
	shields.clear()
	modifiers.clear()
	_select_living()
	message = catalog.text("enemy_appears", [enemy.name]) if enemies.size() == 1 else catalog.text("enemy_group_appears", [enemies.size()])
	if turn >= members.size():
		outcome = "defeat"
		message += catalog.text("defeat")

func _select_living() -> void:
	while turn < members.size() and int(members[turn].hp) <= 0:
		turn += 1

## Remaining uses are tracked per member and reset each encounter.
func remaining_uses(slot: int, skill: Dictionary) -> int:
	if slot < 0 or slot >= members.size() or not skill.get("combat") is Dictionary or not skill.has("id"):
		return 0
	return maxi(0, int(skill.combat.get("uses", 0)) - int(skill_uses.get("%d:%s" % [slot, skill.id], 0)))

func _heal_target() -> int:
	var target := -1
	var lowest := 1.0
	for i in members.size():
		var member := members[i]
		var ratio := float(member.hp) / maxf(1.0, float(member.max_hp))
		if ratio > 0.0 and ratio < lowest:
			target = i
			lowest = ratio
	return target

func available_skills() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if turn < 0 or turn >= members.size() or not outcome.is_empty():
		return result
	for skill: Dictionary in members[turn].get("skills", []):
		if skill.has("combat") and int(skill.get("required_level", 1)) <= int(members[turn].get("level", 1)):
			result.append(skill)
	return result

func can_use(skill: Dictionary) -> bool:
	if not skill in available_skills() or int(members[turn].get("mp", 0)) < int(skill.combat.get("mp_cost", 0)) or (not skill.combat.has("mp_cost") and remaining_uses(turn, skill) <= 0):
		return false
	if skill.combat.has("effects"):
		for effect: Dictionary in skill.combat.effects:
			if not _effect_targets(effect).is_empty():
				return true
		return false
	return skill.combat.kind != "heal" or _heal_target() >= 0

func can_use_item(id: String, target: int) -> bool:
	if equipment == null or not outcome.is_empty() or turn < 0 or turn >= members.size() or target < 0 or target >= members.size():
		return false
	return int(equipment.inventory.get(id, 0)) > 0 and Consumables.can_use(equipment.catalog.get(id, {}), members[target], modifiers, target)

func act(command: String) -> bool:
	if not outcome.is_empty() or turn < 0 or turn >= members.size():
		return false
	var chosen: Dictionary = {}
	var item_id := ""
	var item_target := -1
	if command.begins_with("item:"):
		var parts := command.split(":")
		if parts.size() != 3 or not parts[2].is_valid_int() or not can_use_item(parts[1], int(parts[2])):
			return false
		item_id = parts[1]
		item_target = int(parts[2])
	elif command.begins_with("skill:"):
		for skill in available_skills():
			if command == "skill:" + skill.id and can_use(skill):
				chosen = skill
				break
		if chosen.is_empty():
			return false
	elif command not in ["attack", "defend"]:
		return false
	last_events.clear()
	var member := members[turn]
	var event := {"actor": turn, "class_id": member.get("class_id", "")}
	if not item_id.is_empty():
		var result := Consumables.use(equipment, item_id, members[item_target], modifiers, item_target)
		if result.is_empty():
			return false
		var hp_changed: bool = result.type in ["heal", "revive"]
		event.merge({"kind": "heal" if hp_changed else "item_use", "target": item_target, "hp": int(members[item_target].hp)})
		message = catalog.text("item_used", [result.name, members[item_target].class_name])
	elif not chosen.is_empty():
		var key := "%d:%s" % [turn, chosen.id]
		skill_uses[key] = int(skill_uses.get(key, 0)) + 1
		var rules: Dictionary = chosen.combat
		if rules.has("mp_cost"):
			member.mp = int(member.mp) - int(rules.mp_cost)
		var attributes := _attributes(member)
		event["skill_id"] = chosen.id
		if rules.has("effects"):
			_apply_effects(chosen, member, attributes)
			event.clear()
		elif rules.kind == "heal":
			var power := int(attributes[rules.attribute]) + int(rules.bonus)
			var target := _heal_target()
			var ally := members[target]
			var restored := mini(int(ally.max_hp) - int(ally.hp), modifiers.healing(power, turn))
			ally.hp = int(ally.hp) + restored
			event.merge({"kind": "heal", "target": target, "hp": int(ally.hp)})
			message = catalog.text("skill_heal", [member.class_name, chosen.name, ally.class_name, restored])
		else:
			var power := int(attributes[rules.attribute]) + int(rules.bonus)
			var damage := _row_damage(maxi(1, power - int(enemy.defense)), member, _skill_ranged(member, rules.attribute), false)
			damage = modifiers.damage(damage, turn, -1 - selected_enemy)
			enemy_hp = maxi(0, enemy_hp - damage)
			if enemy_hp == 0:
				modifiers.clear_actor(-1 - selected_enemy)
			event.merge({"kind": "attack", "target": -1 - selected_enemy, "hp": enemy_hp})
			message = catalog.text("skill_damage", [member.class_name, chosen.name, damage])
	elif command == "attack":
		var power := 0
		var attributes := _attributes(member)
		for attribute: String in attack_attributes:
			power = maxi(power, int(attributes[attribute]))
		var damage := _row_damage(maxi(1, power - int(enemy.defense)), member, _weapon_ranged(member), false)
		damage = modifiers.damage(damage, turn, -1 - selected_enemy)
		enemy_hp = maxi(0, enemy_hp - damage)
		if enemy_hp == 0:
			modifiers.clear_actor(-1 - selected_enemy)
		event.merge({"kind": "attack", "target": -1 - selected_enemy, "hp": enemy_hp})
		message = catalog.text("hit", [member.class_name, damage])
	else:
		defended[turn] = true
		event["kind"] = "defend"
		message = catalog.text("defends", [member.class_name])
	if not event.is_empty():
		last_events.append(event)
	if _all_enemies_defeated():
		outcome = "victory"
		message += catalog.text("victory")
		return true
	_select_enemy()
	turn += 1
	_select_living()
	if turn >= members.size():
		_enemy_turn()
	return true

func _effect_targets(effect: Dictionary) -> Array[int]:
	var targets: Array[int] = []
	if effect.target == "all_enemies":
		for slot in enemies.size():
			if enemy_health[slot] > 0:
				targets.append(-1 - slot)
		return targets
	for target: int in SkillEffects.targets(effect, members, turn):
		if target >= 0:
			targets.append(target)
		elif enemy_hp > 0:
			targets.append(-1 - selected_enemy)
	return targets

func _apply_modifier(effect: Dictionary, skill: Dictionary, member: Dictionary) -> void:
	for target: int in _effect_targets(effect):
		modifiers.apply(target, effect)
		var name: String = enemies[-1 - target].name if target < 0 else members[target].class_name
		var stat: String = catalog.text("modifier_stat_" + effect.stat)
		message += catalog.text("modifier_applied", [name, stat, "+" if effect.type == "buff" else "-", effect.percent, effect.rounds])
		last_events.append({"actor": turn, "class_id": member.get("class_id", ""), "skill_id": skill.id, "kind": "modifier", "target": target})

func _apply_periodic(target: int, condition: String, damage: int, rounds: int) -> void:
	modifiers.apply_periodic(target, condition, damage, rounds)
	var name: String = enemies[-1 - target].name if target < 0 else members[target].class_name
	message += catalog.text("periodic_applied", [name, BattleModifiers.condition_label(condition, catalog), damage, rounds])

func _tick_periodic() -> void:
	for tick: Dictionary in modifiers.periodic_ticks():
		var target: int = tick.actor
		var before: int = enemy_health[-1 - target] if target < 0 else int(members[target].hp)
		if before <= 0:
			continue
		var damage := mini(before, int(tick.damage))
		var hp := before - damage
		var name: String
		if target < 0:
			enemy_health[-1 - target] = hp
			name = enemies[-1 - target].name
		else:
			members[target].hp = hp
			name = members[target].class_name
		if hp == 0:
			modifiers.clear_actor(target)
		last_events.append({"kind": "periodic_damage", "actor": target, "target": target, "hp": hp, "condition": tick.condition})
		message += catalog.text("periodic_damage", [name, damage, BattleModifiers.condition_label(tick.condition, catalog)])

func _apply_effects(skill: Dictionary, member: Dictionary, attributes: Dictionary) -> void:
	message = ""
	for effect: Dictionary in skill.combat.effects:
		if BattleModifiers.is_modifier(effect):
			_apply_modifier(effect, skill, member)
			continue
		var power := SkillEffects.power(effect, {"attributes": attributes})
		if effect.type == "damage_over_time":
			for target: int in _effect_targets(effect):
				_apply_periodic(target, effect.condition, power, int(effect.rounds))
				last_events.append({"actor": turn, "class_id": member.get("class_id", ""), "skill_id": skill.id, "kind": "modifier", "target": target})
			continue
		for target: int in _effect_targets(effect):
			for hit in int(effect.get("hits", 1)):
				if target < 0:
					if enemy_hp <= 0:
						break
					var damage := power if effect.type == "true_damage" else maxi(1, power - int(enemy.defense))
					damage = _row_damage(damage, member, _skill_ranged(member, effect.attribute), false)
					damage = mini(enemy_hp, modifiers.damage(damage, turn, target, effect.type == "true_damage"))
					enemy_hp -= damage
					if enemy_hp == 0:
						modifiers.clear_actor(target)
					last_events.append({"actor": turn, "class_id": member.get("class_id", ""), "skill_id": skill.id, "kind": "attack", "target": -1 - selected_enemy, "hp": enemy_hp})
					message += catalog.text("skill_damage", [member.class_name, skill.name, damage])
				else:
					var ally := members[target]
					if effect.type == "shield":
						shields[target] = int(shields.get(target, 0)) + power
						message += catalog.text("skill_shield", [ally.class_name, power])
					else:
						var restored := mini(int(ally.max_hp) - int(ally.hp), modifiers.healing(power, turn))
						ally.hp = int(ally.hp) + restored
						last_events.append({"actor": turn, "class_id": member.get("class_id", ""), "skill_id": skill.id, "kind": "heal", "target": target, "hp": int(ally.hp)})
						message += catalog.text("skill_heal", [member.class_name, skill.name, ally.class_name, restored])

func _enemy_turn() -> void:
	var targets := enemy_ai.weighted_targets(members, formation)
	var defenses: Dictionary = {}
	for slot in enemies.size():
		if targets.is_empty():
			break
		if enemy_health[slot] <= 0:
			continue
		var index := enemy_ai.next_target(targets)
		# Attributes cannot change during an enemy turn; HP and shields can.
		if not defenses.has(index):
			defenses[index] = int(_attributes(members[index])[defense_attribute])
		_enemy_action(slot, index, defenses[index])
		if int(members[index].hp) <= 0:
			targets = enemy_ai.weighted_targets(members, formation)
	defended.clear()
	# A defeated party cannot continue to resolve combat. Otherwise all active
	# conditions tick together at the end of the round, before outcome checks.
	if members.any(func(member: Dictionary) -> bool: return int(member.hp) > 0):
		_tick_periodic()
	modifiers.end_round()
	turn = 0
	_select_living()
	if turn >= members.size():
		outcome = "defeat"
		message += catalog.text("defeat")
	elif _all_enemies_defeated():
		outcome = "victory"
		message += catalog.text("victory")
	else:
		_select_enemy()

func _enemy_action(slot: int, index: int, defense: int) -> void:
	var attacker := enemies[slot]
	var target := members[index]
	var damage := _row_damage(maxi(1, int(attacker.attack) - defense), target, attacker.id in formation.get("ranged_enemies", []), true)
	damage = modifiers.damage(damage, -1 - slot, index)
	if defended.has(index):
		damage = maxi(1, int(ceil(damage / 2.0)))
	var absorbed := mini(damage, int(shields.get(index, 0)))
	shields[index] = int(shields.get(index, 0)) - absorbed
	damage -= absorbed
	target.hp = maxi(0, int(target.hp) - damage)
	if target.hp == 0:
		modifiers.clear_actor(index)
	last_events.append({"kind": "attack", "actor": -1 - slot, "target": index, "hp": int(target.hp), "appearance": attacker.get("appearance", "")})
	message += catalog.text("enemy_hit", [attacker.name, target.class_name, damage])
	var on_hit: Dictionary = attacker.get("on_hit_damage_over_time", {})
	if damage > 0 and int(target.hp) > 0 and not on_hit.is_empty():
		var periodic_damage := maxi(1, roundi(float(attacker.attack) * float(on_hit.attack_percent) / 100.0))
		_apply_periodic(index, on_hit.condition, periodic_damage, int(on_hit.rounds))
		last_events.append({"kind": "condition_applied", "actor": -1 - slot, "target": index, "condition": on_hit.condition})

func _weapon_ranged(member: Dictionary) -> bool:
	if equipment == null:
		return false
	var id: String = member.get("equipment", {}).get("main_hand", "")
	return equipment.catalog.get(id, {}).get("subtype", "") in formation.get("ranged_weapon_subtypes", [])

func _skill_ranged(member: Dictionary, attribute: String) -> bool:
	return attribute in formation.get("magic_attributes", []) or _weapon_ranged(member)

func _row_damage(damage: int, member: Dictionary, ranged: bool, incoming: bool) -> int:
	if ranged or member.get("row", "front") != "back":
		return damage
	var key := "back_melee_incoming" if incoming else "back_melee_outgoing"
	return maxi(1, roundi(damage * float(formation.get(key, 1.0))))
