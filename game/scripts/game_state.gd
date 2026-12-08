extends Node

signal changed
signal unlocked(kind: String, item_id: String)

const SAVE_PATH := "user://save_v1.json"
const SAVE_VERSION := 1
var rng := RandomNumberGenerator.new()
var state: Dictionary = {}
var persistence_enabled := true

func _ready() -> void:
	rng.randomize()
	load_game()

func default_state() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"player_position": {"x": 430.0, "y": 405.0},
		"coins": int(ContentDB.setting("starter_coins", 100)),
		"dialogue_affinity": 0,
		"gift_affinity": 0,
		"inventory": {},
		"collection_unlocked": [],
		"cg_unlocked": [],
		"thresholds_claimed": [],
		"achievements": [],
		"processed_requests": [],
		"chat_history": [],
		"gift_history": [],
		"processed_minigames": [],
		"minigame_high_score": 0,
		"pending_unlocks": []
	}

func load_game() -> void:
	state = default_state()
	if FileAccess.file_exists(SAVE_PATH):
		var parsed = JSON.parse_string(FileAccess.open(SAVE_PATH, FileAccess.READ).get_as_text())
		if parsed is Dictionary:
			for key in state.keys():
				if parsed.has(key):
					state[key] = parsed[key]
	_remove_obsolete_date_refusals()
	_check_unlocks(false)

func _remove_obsolete_date_refusals() -> void:
	var history: Array = state.get("chat_history", [])
	var filtered: Array = []
	for exchange in history:
		var player_text := str(exchange.get("player", ""))
		var owner_text := str(exchange.get("owner", ""))
		var was_date_question := ("今天" in player_text or "现在" in player_text) and ("几号" in player_text or "日期" in player_text)
		var was_obsolete_refusal := "看不到" in owner_text or "手机日历" in owner_text or "看手机" in owner_text
		if not (was_date_question and was_obsolete_refusal):
			filtered.append(exchange)
	if filtered.size() != history.size():
		state.chat_history = filtered
		save_game()

func save_game() -> void:
	if not persistence_enabled:
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("存档暂时无法写入：%s" % FileAccess.get_open_error())
		return
	file.store_string(JSON.stringify(state, "  "))

func total_affinity() -> int:
	return min(100, int(state.dialogue_affinity) + int(state.gift_affinity))

func apply_dialogue_success(request_id: String) -> bool:
	if request_id in state.processed_requests:
		return false
	state.processed_requests.append(request_id)
	state.dialogue_affinity = min(50, int(state.dialogue_affinity) + 5)
	_commit()
	return true

func record_chat(player_text: String, owner_text: String) -> void:
	var history: Array = state.get("chat_history", [])
	history.append({
		"player": player_text,
		"owner": owner_text,
		"date": Time.get_date_string_from_system(),
		"timestamp": Time.get_date_string_from_system()
	})
	while history.size() > 10:
		history.pop_front()
	state.chat_history = history
	_commit()

func record_owner_gift(gift_id: String, gift_name: String) -> void:
	var history: Array = state.get("gift_history", [])
	var today := Time.get_date_string_from_system()
	var exists := history.any(func(entry): return str(entry.get("gift_id", "")) == gift_id)
	if not exists:
		history.append({"gift_id": gift_id, "name": gift_name, "date": today})
	state.gift_history = history
	save_game()

func give_gift(gift_id: String) -> Dictionary:
	var count := int(state.inventory.get(gift_id, 0))
	if count <= 0:
		return {"ok": false, "message": "没有这件礼物。"}
	var gift := ContentDB.find("gifts", gift_id)
	if gift.is_empty():
		return {"ok": false, "message": "礼物配置不存在。"}
	state.inventory[gift_id] = count - 1
	var before := int(state.gift_affinity)
	state.gift_affinity = min(50, before + int(gift.affinity) * 2)
	_commit()
	return {"ok": true, "gain": int(state.gift_affinity) - before, "name": gift.name}

func open_chest(chest_id: String) -> Dictionary:
	var chest := ContentDB.find("chests", chest_id)
	if chest.is_empty():
		return {"ok": false, "message": "箱子不存在。"}
	if int(state.coins) < int(chest.price):
		return {"ok": false, "message": "狗狗币不足。"}
	# Draw the quality first so adding more gifts to one quality never changes
	# the configured red/gold/purple/white probabilities.
	var available_rarities: Array = []
	var rarity_total := 0.0
	for rarity in chest.weights:
		var rarity_weight := float(chest.weights.get(rarity, 0))
		if rarity_weight <= 0:
			continue
		var has_gift := ContentDB.list("gifts").any(func(gift): return str(gift.rarity) == str(rarity))
		if has_gift:
			available_rarities.append({"rarity": str(rarity), "weight": rarity_weight})
			rarity_total += rarity_weight
	if available_rarities.is_empty():
		return {"ok": false, "message": "箱子没有可抽取内容。"}
	var rarity_roll := rng.randf_range(0.0, rarity_total)
	var selected_rarity := str(available_rarities.back().rarity)
	for entry in available_rarities:
		rarity_roll -= float(entry.weight)
		if rarity_roll <= 0:
			selected_rarity = str(entry.rarity)
			break

	# Within the selected quality, previously obtained individual gifts have
	# one third of the weight of gifts that have not been obtained yet.
	var candidates: Array = []
	var gift_total := 0.0
	for gift in ContentDB.list("gifts"):
		if str(gift.rarity) != selected_rarity:
			continue
		var gift_weight := 1.0 / 3.0 if gift.id in state.collection_unlocked else 1.0
		candidates.append({"gift": gift, "weight": gift_weight})
		gift_total += gift_weight
	var gift_roll := rng.randf_range(0.0, gift_total)
	var selected: Dictionary = candidates.back().gift
	for candidate in candidates:
		gift_roll -= float(candidate.weight)
		if gift_roll <= 0:
			selected = candidate.gift
			break
	state.coins = int(state.coins) - int(chest.price)
	state.inventory[selected.id] = int(state.inventory.get(selected.id, 0)) + 1
	unlock_collection(selected.id)
	_commit()
	return {"ok": true, "gift": selected}

func unlock_collection(item_id: String, emit_event := true) -> void:
	if item_id not in state.collection_unlocked:
		state.collection_unlocked.append(item_id)
		if emit_event:
			_publish_unlock("collection", item_id)
			_check_collector()

func discover(item_id: String) -> bool:
	if item_id in state.collection_unlocked:
		return false
	unlock_collection(item_id)
	_commit()
	return true

func award_minigame(run_id: String, score: int, boss_defeated: bool) -> int:
	if run_id in state.processed_minigames:
		return 0
	state.processed_minigames.append(run_id)
	state.minigame_high_score = max(int(state.minigame_high_score), score)
	var coins := 20
	for tier in ContentDB.data.get("minigame", {}).get("coin_tiers", []):
		if score >= int(tier.score):
			coins = int(tier.coins)
	if score > 1000:
		coins += int(floor(float(score - 1000) / 400.0)) * 100
	state.coins = int(state.coins) + coins
	if boss_defeated:
		unlock_achievement("boss_win")
	_commit()
	return coins

func unlock_achievement(achievement_id: String, emit_event := true) -> void:
	if achievement_id not in state.achievements:
		state.achievements.append(achievement_id)
		if emit_event:
			_publish_unlock("achievement", achievement_id)

func _check_unlocks(emit_events := true) -> void:
	var affinity := total_affinity()
	for threshold in [20, 40, 60, 80, 100]:
		if affinity >= threshold and threshold not in state.thresholds_claimed:
			state.thresholds_claimed.append(threshold)
			var cg_id := "cg_%d" % threshold
			var return_id := "return_%d" % threshold
			state.cg_unlocked.append(cg_id)
			if emit_events:
				_publish_unlock("cg", cg_id)
			if return_id not in state.collection_unlocked:
				state.collection_unlocked.append(return_id)
				if emit_events:
					_publish_unlock("return_gift", return_id)
	if affinity >= 100:
		unlock_achievement("full_heart", emit_events)

func _check_collector() -> void:
	for item in ContentDB.list("collections"):
		if item.category != "mystery" and item.id not in state.collection_unlocked:
			return
	unlock_achievement("collector")

func _commit() -> void:
	_check_unlocks()
	save_game()
	changed.emit()

func _publish_unlock(kind: String, item_id: String) -> void:
	var pending: Array = state.get("pending_unlocks", [])
	var exists := pending.any(func(entry): return str(entry.get("kind", "")) == kind and str(entry.get("id", "")) == item_id)
	if not exists:
		pending.append({"kind": kind, "id": item_id})
	state.pending_unlocks = pending
	unlocked.emit(kind, item_id)

func pending_unlocks() -> Array:
	return state.get("pending_unlocks", []).duplicate(true)

func consume_unlock(kind: String, item_id: String) -> void:
	var pending: Array = state.get("pending_unlocks", [])
	for index in range(pending.size() - 1, -1, -1):
		var entry: Dictionary = pending[index]
		if str(entry.get("kind", "")) == kind and str(entry.get("id", "")) == item_id:
			pending.remove_at(index)
	state.pending_unlocks = pending
	save_game()
