extends SceneTree
## Strand-Paket für den Browser (scripts/beach_pack.gd): packt alle Dateien, die exclude_filter in export_presets.cfg aus der
## Spieldatei heraushält, samt ihren importierten Fassungen. Läuft im Web-Build nach dem Import, von Hand:
##   Godot --headless --path . -s tools/build_strand_pack.gd -- build/web/strand.pck

const DESKTOP_ONLY := "res://assets/buildings/relief/"     # Relief gibt es im Browser nicht (BeachProps.set_relief): in keinem der beiden Pakete


func _init() -> void:
	var out := OS.get_cmdline_user_args()[0]
	if not out.is_absolute_path():
		out = ProjectSettings.globalize_path("res://").path_join(out)
	var cfg := ConfigFile.new()
	cfg.load("res://export_presets.cfg")          # preset.0 = Web, muss dort das erste bleiben
	var filters := str(cfg.get_value("preset.0", "exclude_filter")).split(",", false)
	var pck := PCKPacker.new()
	var err := pck.pck_start(out)
	var count := 0
	var size := 0
	for f in _files("res://assets"):
		if not f.ends_with(".import"):
			continue
		var src := f.trim_suffix(".import")
		var hit := false
		for p in filters:
			hit = hit or src.trim_prefix("res://").match(p.strip_edges())
		if not hit or src.begins_with(DESKTOP_ONLY):
			continue
		var imp := ConfigFile.new()
		err = maxi(err, imp.load(f))
		err = maxi(err, pck.add_file(f, f))
		for d: String in imp.get_value("deps", "dest_files", []):
			if not FileAccess.file_exists(d):
				push_error("Nicht importiert: " + d)
				err = ERR_FILE_NOT_FOUND
				continue
			err = maxi(err, pck.add_file(d, d))
			size += FileAccess.open(d, FileAccess.READ).get_length()
		count += 1
	err = maxi(err, pck.flush())
	print("STRAND-PAKET %s: %d Dateien, %.1f MB" % [out, count, size / 1e6])
	quit(0 if err == OK and count > 0 else 1)


func _files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_files(dir.path_join(d)))
	return out
