extends RefCounted
## Minimal deterministic command-based combat. Party HP is shared with the adventure.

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

func setup(party: Array[Dictionary], definition: Dictionary, rules: Dictionary) -> void:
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
	_select_living()
	message = "%s appears!" % enemy.name

func _select_living() -> void:
	while turn < members.size() and int(members[turn].hp) <= 0:
		turn += 1

func act(command: String) -> bool:
	if not outcome.is_empty() or turn >= members.size() or command not in ["attack", "defend"]:
		return false
	last_events.clear()
	var member := members[turn]
	if command == "attack":
		var power := 0
		for attribute: String in attack_attributes:
			power = maxi(power, int(member.attributes[attribute]))
		var damage := maxi(1, power - int(enemy.defense))
		enemy_hp = maxi(0, enemy_hp - damage)
		last_events.append({"kind": "attack", "actor": turn, "target": -1, "hp": enemy_hp})
		message = "%s hits for %d." % [member.class_name, damage]
	else:
		defended[turn] = true
		last_events.append({"kind": "defend", "actor": turn})
		message = "%s defends." % member.class_name
	if enemy_hp <= 0:
		outcome = "victory"
		message += " Victory!"
		return true
	turn += 1
	_select_living()
	if turn >= members.size():
		_enemy_turn()
	return true

func _enemy_turn() -> void:
	for i in members.size():
		var target := members[enemy_target]
		var index := enemy_target
		enemy_target = (enemy_target + 1) % members.size()
		if int(target.hp) <= 0:
			continue
		var damage := maxi(1, int(enemy.attack) - int(target.attributes[defense_attribute]))
		if defended.has(index):
			damage = maxi(1, int(ceil(damage / 2.0)))
		target.hp = maxi(0, int(target.hp) - damage)
		last_events.append({"kind": "attack", "actor": -1, "target": index, "hp": int(target.hp)})
		message += " %s hits %s for %d." % [enemy.name, target.class_name, damage]
		break
	defended.clear()
	turn = 0
	_select_living()
	if turn >= members.size():
		outcome = "defeat"
		message += " Party defeated."
