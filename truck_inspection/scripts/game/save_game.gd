## The saved game: user://savegame.cfg (ConfigFile text, like user://settings.cfg; the settings
## and the control layout stay in their own files).
##
## Safety:
##  * versioned ([meta] version); a save from a NEWER version is read (known parts) and its
##    unknown sections and keys are written back unchanged;
##  * a checksum over the data: a damaged or hand-edited file is not trusted;
##  * written to savegame.cfg.tmp first and read back; the good old file becomes savegame.cfg.bak;
##    then the new file replaces savegame.cfg (rename) - a crash at any moment leaves a good file;
##  * damaged file -> the .bak (or a complete .tmp) is used;
##  * EVERYTHING damaged -> the game is NOT reset: nothing is written in this session (the
##    files stay as they are for a later fix), the caller warns the player;
##  * a new save (with the 50 000) only when there is no save file at all.
class_name SaveGame
extends RefCounted

const VERSION := 1
const DEFAULT_PATH := "user://savegame.cfg"
const DATA_SECTIONS := ["economy", "ownership", "truck", "position", "settings"] ## "settings": phase C (limiter)

enum Status { NEW, LOADED, RECOVERED_BACKUP, RECOVERED_TEMP, DAMAGED }

var path := DEFAULT_PATH
var status := Status.NEW
var read_only := false ## true after Status.DAMAGED: this session never writes
var file_version := VERSION ## version of the file that was read
var writes := 0 ## successful writes in this session (tests)
var last_error := ""
var _raw := ConfigFile.new() ## last good file: unknown sections / keys are kept from it


func _init(p_path := DEFAULT_PATH) -> void:
	path = p_path


func bak_path() -> String:
	return path + ".bak"


func tmp_path() -> String:
	return path + ".tmp"


## Reads the save. Returns the data sections ({} for a new game) and sets `status`.
func load_game() -> Dictionary:
	read_only = false
	var main_exists := FileAccess.file_exists(path)
	var bak_exists := FileAccess.file_exists(bak_path())
	var tmp_exists := FileAccess.file_exists(tmp_path())
	if not main_exists and not bak_exists and not tmp_exists:
		status = Status.NEW
		_raw = ConfigFile.new()
		return {}
	for src: Array in [[path, Status.LOADED], [bak_path(), Status.RECOVERED_BACKUP], [tmp_path(), Status.RECOVERED_TEMP]]:
		if not FileAccess.file_exists(src[0]):
			continue
		var cfg := _read_verified(src[0])
		if cfg != null:
			status = src[1]
			_raw = cfg
			file_version = int(cfg.get_value("meta", "version", 0))
			var out := {}
			for s in DATA_SECTIONS:
				out[s] = _section(cfg, s)
			return out
	status = Status.DAMAGED
	read_only = true
	last_error = "every save file is damaged"
	push_warning("SaveGame: %s (%s) - nothing will be written this session" % [last_error, path])
	return {}


## Writes the data sections. False (file untouched) when read-only or anything fails.
func write_game(data: Dictionary) -> bool:
	if read_only:
		last_error = "read-only (damaged save kept as it is)"
		return false
	var cfg := ConfigFile.new()
	# keep what this version does not know (newer save or other sections)
	for s in _raw.get_sections():
		for k in _raw.get_section_keys(s):
			cfg.set_value(s, k, _raw.get_value(s, k))
	for s in DATA_SECTIONS:
		if data.has(s):
			for k: Variant in data[s]:
				cfg.set_value(s, str(k), data[s][k])
	var now := int(Time.get_unix_time_from_system())
	cfg.set_value("meta", "version", maxi(VERSION, file_version))
	if not cfg.has_section_key("meta", "created"):
		cfg.set_value("meta", "created", now)
	cfg.set_value("meta", "saved", now)
	cfg.set_value("meta", "checksum", _checksum(cfg))
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	# 1. the new file next to the old one, read back and verified
	var err := cfg.save(tmp_path())
	if err != OK or _read_verified(tmp_path()) == null:
		last_error = "could not write %s (%s)" % [tmp_path(), error_string(err)]
		return false
	# 2. the current good file becomes the backup (a damaged one is not kept as backup)
	if FileAccess.file_exists(path) and _read_verified(path) != null:
		var e2 := DirAccess.copy_absolute(path, bak_path())
		if e2 != OK:
			last_error = "could not keep the backup (%s)" % error_string(e2)
			return false
	# 3. the new file takes the place of the old one
	var e3 := DirAccess.rename_absolute(tmp_path(), path)
	if e3 != OK and FileAccess.file_exists(path) and FileAccess.file_exists(bak_path()):
		# (platforms whose rename does not replace a file: the backup is safe, swap in two steps)
		DirAccess.remove_absolute(path)
		e3 = DirAccess.rename_absolute(tmp_path(), path)
	if e3 != OK:
		last_error = "could not replace the save (%s)" % error_string(e3)
		return false
	_raw = cfg
	file_version = int(cfg.get_value("meta", "version", VERSION))
	writes += 1
	return true


func _section(cfg: ConfigFile, s: String) -> Dictionary:
	var d := {}
	if cfg.has_section(s):
		for k in cfg.get_section_keys(s):
			d[k] = cfg.get_value(s, k)
	return d


func _read_verified(p: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	if cfg.load(p) != OK:
		return null
	if not cfg.has_section_key("meta", "version") or not cfg.has_section_key("meta", "checksum"):
		return null
	if typeof(cfg.get_value("meta", "version")) != TYPE_INT or int(cfg.get_value("meta", "version")) < 1:
		return null
	if str(cfg.get_value("meta", "checksum")) != _checksum(cfg):
		return null
	return cfg


## SHA-256 over every section except [meta] checksum, in a fixed order.
static func _checksum(cfg: ConfigFile) -> String:
	var parts := PackedStringArray()
	var secs := Array(cfg.get_sections())
	secs.sort()
	for s: String in secs:
		var keys := Array(cfg.get_section_keys(s))
		keys.sort()
		for k: String in keys:
			if s == "meta" and k == "checksum":
				continue
			parts.append("%s/%s=%s" % [s, k, var_to_str(cfg.get_value(s, k))])
	return "\n".join(parts).sha256_text()
