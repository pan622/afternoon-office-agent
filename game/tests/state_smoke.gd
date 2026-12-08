extends Node

var failures := 0

func _ready() -> void:
	GameState.persistence_enabled = false
	GameState.state = GameState.default_state()
	GameState.state.coins = 1000
	GameState.rng.seed = 42

	_expect(GameState.apply_dialogue_success("dialogue-0"), "first dialogue should apply")
	_expect(not GameState.apply_dialogue_success("dialogue-0"), "duplicate request must not apply")
	for index in range(1, 12):
		GameState.apply_dialogue_success("dialogue-%d" % index)
	_expect(int(GameState.state.dialogue_affinity) == 50, "dialogue affinity must cap at 50")

	var coins_before := int(GameState.state.coins)
	var chest_result := GameState.open_chest("silver")
	_expect(chest_result.get("ok", false), "silver chest should open")
	_expect(int(GameState.state.coins) == coins_before - 30, "discounted chest price should be deducted once")
	_expect(chest_result.gift.id in GameState.state.collection_unlocked, "drawn gift should unlock catalog")
	GameState.state.coins = 100000
	for index in range(200):
		var silver_result := GameState.open_chest("silver")
		_expect(str(silver_result.gift.rarity) != "red", "silver chest must never draw red gifts")
		var legend_result := GameState.open_chest("legend")
		_expect(str(legend_result.gift.rarity) != "white", "legend chest must never draw white gifts")
	for index in range(14):
		GameState.record_chat("player-%d" % index, "owner-%d" % index)
	_expect(GameState.state.chat_history.size() == 10, "chat history must retain at most ten exchanges")
	GameState.state.chat_history = [
		{"player": "今天几月几号", "owner": "我这边看不到具体日期，你点开手机日历最准确。"},
		{"player": "你好", "owner": "你好，我在呢。"}
	]
	GameState._remove_obsolete_date_refusals()
	_expect(GameState.state.chat_history.size() == 1 and str(GameState.state.chat_history[0].player) == "你好", "obsolete date refusals must be removed without deleting normal chat")

	GameState.state.inventory["gift_red"] = 10
	var first_gift := GameState.give_gift("gift_red")
	_expect(int(first_gift.gain) == 16, "gift affinity should be doubled")
	for index in range(6):
		GameState.give_gift("gift_red")
	_expect(int(GameState.state.gift_affinity) == 50, "gift affinity must cap at 50")
	_expect(GameState.total_affinity() == 100, "total affinity must cap at 100")
	_expect(GameState.state.cg_unlocked.size() == 5, "all affinity CGs should unlock")
	_expect(GameState.state.pending_unlocks.any(func(entry): return str(entry.kind) == "return_gift"), "owner return gifts should wait for acceptance")
	GameState.record_owner_gift("return_20", "爪印小纸条")
	_expect(GameState.state.gift_history.size() == 1 and str(GameState.state.gift_history[0].date).length() == 10, "accepted owner gifts should store day precision")
	_expect("full_heart" in GameState.state.achievements, "full-heart achievement should unlock")

	for item in ContentDB.list("collections"):
		if item.category != "mystery":
			GameState.unlock_collection(item.id)
	_expect("collector" in GameState.state.achievements, "collector achievement should unlock")

	var awarded := GameState.award_minigame("run-1", 500, true)
	_expect(awarded == 180, "500 score should award 180 coins")
	_expect(GameState.award_minigame("run-1", 500, true) == 0, "duplicate run must not award coins")
	_expect("boss_win" in GameState.state.achievements, "boss achievement should unlock")
	_expect(GameState.award_minigame("run-1400", 1400, false) == 400, "1400 score should add 100 coins above the 1000-point baseline")
	_expect(GameState.award_minigame("run-1800", 1800, false) == 500, "each further 400 score should add another 100 coins")
	_expect(GameState.state.pending_unlocks.size() > 0, "unlock notifications should persist until displayed")

	if failures == 0:
		print("STATE_SMOKE_OK")
	get_tree().quit(failures)

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("STATE_SMOKE_FAILED: " + message)
