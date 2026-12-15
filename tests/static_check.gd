extends SceneTree

## Stage 1 static check: validates all src/data/*.json and compiles/loads all .gd and .tscn files.

func _initialize() -> void:
	var errors: Array[String] = []
	var json_count: int = 0
	var gd_count: int = 0
	var tscn_count: int = 0

	var data_files: Array[String] = _collect_files("res://src/data", ".json")
	for path in data_files:
		var f: FileAccess = FileAccess.open(path, FileAccess.READ)
		if f == null:
			errors.append("Failed to open JSON: %s" % path)
			continue
		var txt: String = f.get_as_text()
		var parsed: Variant = JSON.parse_string(txt)
		if parsed == null:
			errors.append("Invalid JSON syntax in: %s" % path)
			continue
		json_count += 1

	var gd_files: Array[String] = _collect_files("res://src", ".gd")
	gd_files.append_array(_collect_files("res://tests", ".gd"))
	for path in gd_files:
		if path == "res://tests/static_check.gd":
			continue
		var res: Resource = ResourceLoader.load(path)
		if res == null:
			errors.append("Failed to load GDScript: %s" % path)
			continue
		if res is GDScript and not res.can_instantiate():
			# Note: static/abstract or SceneTree scripts can still fail reload if syntax errors occurred,
			# check script source reload explicitly when needed.
			var err: int = res.reload(true)
			if err != OK:
				errors.append("GDScript compile error (%d) in: %s" % [err, path])
				continue
		gd_count += 1

	var tscn_files: Array[String] = _collect_files("res://src", ".tscn")
	for path in tscn_files:
		var packed: Resource = ResourceLoader.load(path)
		if packed == null:
			errors.append("Failed to load scene: %s" % path)
			continue
		tscn_count += 1

	if not errors.is_empty():
		for e in errors:
			printerr("STATIC CHECK FAIL: ", e)
		quit(1)
		return

	print("STATIC CHECK PASS: json=%d gd=%d tscn=%d" % [json_count, gd_count, tscn_count])
	quit(0)


func _collect_files(dir_path: String, ext: String) -> Array[String]:
	var out: Array[String] = []
	var da: DirAccess = DirAccess.open(dir_path)
	if da == null:
		return out
	da.list_dir_begin()
	var name: String = da.get_next()
	while name != "":
		if not name.begins_with("."):
			var full: String = dir_path.path_join(name)
			if da.current_is_dir():
				out.append_array(_collect_files(full, ext))
			elif name.ends_with(ext):
				out.append(full)
		name = da.get_next()
	da.list_dir_end()
	out.sort()
	return out
