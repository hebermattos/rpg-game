extends RefCounted
## Minimal deterministic command-based combat. Party HP is shared with the adventure.

const SkillEffects = preload("res://engine/combat/skill_effects.gd")
const TextCatalog = preload("res://engine/content/text_catalog.gd")
var catalog: RefCounted = TextCatalog.new()

var members: Array[Dictionary]
var enemy: Dictionary
var enemy_hp: int
var attack_attributes: Array
var defense_attribute: String
var turn := 0
var outcome := ""
var message := ""
var defended: Dictionary = {}
var enemy_target := 0
var last_events: Array[Dictionary] = []
var skill_uses: Dictionary = {}
var shields: Dictionary = {}
var equipment: RefCounted

func _attributes(member: Dictionary) -> Dictionary:
	return equipment.effective_attributes(member) if equipment != null else member.attributes

func setup(party: Array[Dictionary], definition: Dictionary, rules: Dictionary, localization: RefCounted = null, equipment_service: RefCounted = null) -> void:
	equipment = equipment_service
	if localization != null:
		catalog = localization
	members = party
	enemy = definition.duplicate(true)
	enemy_hp = int(enemy.hp)
	attack_attributes = rules.attack_attributes
	defense_attribute = rules.defense_attribute
	turn = 0
	outcome = ""
	defended.clear()
	enemy_target = 0
	last_events.clear()
	skill_uses.clear()
	shields.clear()
	_select_living()
	message = catalog.text("enemy_appears", [enemy.name])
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
			if not SkillEffects.targets(effect, members, turn).is_empty():
				return true
		return false
	return skill.combat.kind != "heal" or _heal_target() >= 0

func act(command: String) -> bool:
	if not outcome.is_empty() or turn < 0 or turn >= members.size():
		return false
	var chosen: Dictionary = {}
	if command.begins_with("skill:"):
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
	if not chosen.is_empty():
		var key := "%d:%s" % [turn, chosen.id]
		skill_uses[key] = int(skill_uses.get(key, 0)) + 1
		var rules: Dictionary = chosen.combat
		if rules.has("mp_cost"):
			member.mp = int(member.mp) - int(rules.mp_cost)
		var power := int(_attributes(member)[rules.attribute]) + int(rules.bonus)
		event["skill_id"] = chosen.id
		if rules.has("effects"):
			_apply_effects(chosen, member)
			event.clear()
		elif rules.kind == "heal":
			var target := _heal_target()
			var ally := members[target]
			var restored := mini(int(ally.max_hp) - int(ally.hp), maxi(1, power))
			ally.hp = int(ally.hp) + restored
			event.merge({"kind": "heal", "target": target, "hp": int(ally.hp)})
			message = catalog.text("skill_heal", [member.class_name, chosen.name, ally.class_name, restored])
		else:
			var damage := maxi(1, power - int(enemy.defense))
			enemy_hp = maxi(0, enemy_hp - damage)
			event.merge({"kind": "attack", "target": -1, "hp": enemy_hp})
			message = catalog.text("skill_damage", [member.class_name, chosen.name, damage])
	elif command == "attack":
		var power := 0
		for attribute: String in attack_attributes:
			power = maxi(power, int(_attributes(member)[attribute]))
		var damage := maxi(1, power - int(enemy.defense))
		enemy_hp = maxi(0, enemy_hp - damage)
		event.merge({"kind": "attack", "target": -1, "hp": enemy_hp})
		message = catalog.text("hit", [member.class_name, damage])
	else:
		defended[turn] = true
		event["kind"] = "defend"
		message = catalog.text("defends", [member.class_name])
	if not event.is_empty():
		last_events.append(event)
	if enemy_hp <= 0:
		outcome = "victory"
		message += catalog.text("victory")
		return true
	turn += 1
	_select_living()
	if turn >= members.size():
		_enemy_turn()
	return true

func _apply_effects(skill: Dictionary, member: Dictionary) -> void:
	message = ""
	for effect: Dictionary in skill.combat.effects:
		var power := SkillEffects.power(effect, {"attributes": _attributes(member)})
		for target: int in SkillEffects.targets(effect, members, turn):
			for hit in int(effect.get("hits", 1)):
				if target == -1:
					var damage := power if effect.type == "true_damage" else maxi(1, power - int(enemy.defense))
					damage = mini(enemy_hp, damage)
					enemy_hp -= damage
					last_events.append({"actor": turn, "class_id": member.get("class_id", ""), "skill_id": skill.id, "kind": "attack", "target": -1, "hp": enemy_hp})
					message += catalog.text("skill_damage", [member.class_name, skill.name, damage])
				else:
					var ally := members[target]
					if effect.type == "shield":
						shields[target] = int(shields.get(target, 0)) + power
						message += catalog.text("skill_shield", [ally.class_name, power])
					else:
						var restored := mini(int(ally.max_hp) - int(ally.hp), power)
						ally.hp = int(ally.hp) + restored
						last_events.append({"actor": turn, "class_id": member.get("class_id", ""), "skill_id": skill.id, "kind": "heal", "target": target, "hp": int(ally.hp)})
						message += catalog.text("skill_heal", [member.class_name, skill.name, ally.class_name, restored])

func _enemy_turn() -> void:
	for i in members.size():
		var target := members[enemy_target]
		var index := enemy_target
		enemy_target = (enemy_target + 1) % members.size()
		if int(target.hp) <= 0:
			continue
		var damage := maxi(1, int(enemy.attack) - int(_attributes(target)[defense_attribute]))
		if defended.has(index):
			damage = maxi(1, int(ceil(damage / 2.0)))
		var absorbed := mini(damage, int(shields.get(index, 0)))
		shields[index] = int(shields.get(index, 0)) - absorbed
		damage -= absorbed
		target.hp = maxi(0, int(target.hp) - damage)
		last_events.append({"kind": "attack", "actor": -1, "target": index, "hp": int(target.hp), "appearance": enemy.get("appearance", "")})
		message += catalog.text("enemy_hit", [enemy.name, target.class_name, damage])
		break
	defended.clear()
	turn = 0
	_select_living()
	if turn >= members.size():
		outcome = "defeat"
		message += catalog.text("defeat")
