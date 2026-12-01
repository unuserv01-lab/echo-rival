# EchoHighScore — local high score for ECHO//RIVAL (Swarm C).
#
# Storage: user://highscore.save (ConfigFile, one int + one date string).
# On the web export user:// maps to IndexedDB; persistence across reloads is
# verified by the packaging swarm and reported honestly (see README.md).
# No network, no leaderboard — GDD §10.
class_name EchoHighScore

const SAVE_PATH := "user://highscore.save"


static func load_high_score() -> Dictionary:
	var cfg := ConfigFile.new()
	var err := cfg.load(SAVE_PATH)
	if err != OK:
		return {"score": 0, "date": ""}
	return {
		"score": int(cfg.get_value("highscore", "score", 0)),
		"date": String(cfg.get_value("highscore", "date", "")),
	}


static func save_high_score(score: int) -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value("highscore", "score", int(score))
	cfg.set_value("highscore", "date", Time.get_date_string_from_system())
	return cfg.save(SAVE_PATH) == OK


# Returns true when `score` beats the stored best AND stores it.
static func record_score(score: int) -> bool:
	var best: int = load_high_score()["score"]
	if int(score) > best:
		return save_high_score(score)
	return false


static func is_new_best(score: int) -> bool:
	return int(score) > int(load_high_score()["score"])
