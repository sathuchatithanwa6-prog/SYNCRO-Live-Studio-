extends Control

const MAP_DIR := "user://maps"
const MODEL_DIR := "user://models"
const MAP_EXT := ".syncromap"
const MODEL_EXT := ".syncromodel"
const COLORS := [Color("#8aa66b"), Color("#d8a36e"), Color("#6e9fc8"), Color("#bd86c9"), Color("#e0c65c"), Color("#e5e8ed"), Color("#343b49"), Color("#d66e72")]

var viewport: SubViewport
var viewport_container: SubViewportContainer
var world_root: Node3D
var camera: Camera3D
var map_name_input: LineEdit
var status_label: Label
var object_list: ItemList
var selection_label: Label
var rename_input: LineEdit
var color_picker: OptionButton
var map_objects: Array[Dictionary] = []
var selected: MeshInstance3D
var yaw := 0.0
var pitch := -0.55
var distance := 16.0
var drag := false
var last_pointer := Vector2.ZERO
var touch_points: Dictionary = {}
var touch_moved: Dictionary = {}
var pointer_moved := false
var undo_stack: Array[Dictionary] = []
var redo_stack: Array[Dictionary] = []
var pinch_distance := 0.0

func _ready() -> void:
	_build_ui()
	_new_map()
	_refresh_maps()
	_refresh_models()

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	add_child(root)
	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = "SYNCRO  /  LIVE-STUDIO"
	title.add_theme_font_size_override("font_size", 23)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var platform := Label.new()
	platform.text = "PC  •  ANDROID"
	platform.add_theme_color_override("font_color", Color("#77aee8"))
	header.add_child(platform)

	var mobile_layout := get_viewport_rect().size.x < 820.0
	var body: BoxContainer = VBoxContainer.new() if mobile_layout else HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	root.add_child(body)
	var side_scroll := ScrollContainer.new()
	side_scroll.custom_minimum_size = Vector2(0, 220) if mobile_layout else Vector2(265, 0)
	side_scroll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if mobile_layout else Control.SIZE_EXPAND_FILL
	body.add_child(side_scroll)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 6)
	side_scroll.add_child(side)

	_add_heading(side, "MAP")
	map_name_input = LineEdit.new()
	map_name_input.text = "My World"
	map_name_input.placeholder_text = "ชื่อแมพ"
	side.add_child(map_name_input)
	_add_button(side, "บันทึกแมพ", _save_map)
	_add_button(side, "แมพใหม่", _new_map)
	_add_heading(side, "CREATE PART")
	for item in [["Block","box"],["Sphere","sphere"],["Cylinder","cylinder"],["Capsule","capsule"],["Plane","plane"],["Cone","cone"],["Torus","torus"],["Tree","tree"],["Building","building"],["Spawn","spawn"]]:
		_add_button(side, "+  " + item[0], _add_object.bind(item[1]))
	_add_button(side, "+  Terrain Patch", _add_object.bind("terrain"))
	_add_heading(side, "OBJECT HIERARCHY")
	object_list = ItemList.new()
	object_list.custom_minimum_size.y = 145
	object_list.item_selected.connect(_on_object_selected)
	side.add_child(object_list)
	_add_button(side, "Duplicate", _duplicate_selected)
	_add_button(side, "Delete", _delete_selected)
	_add_heading(side, "MODEL BUILDER")
	selection_label = Label.new()
	selection_label.text = "ยังไม่ได้เลือกชิ้นส่วน"
	side.add_child(selection_label)
	rename_input = LineEdit.new()
	rename_input.placeholder_text = "ชื่อชิ้นส่วน / โมเดล"
	side.add_child(rename_input)
	_add_button(side, "เปลี่ยนชื่อ", _rename_selected)
	_add_button(side, "บันทึกเป็นโมเดลใช้ซ้ำ", _save_model)
	_add_heading(side, "MATERIAL")
	color_picker = OptionButton.new()
	for i in COLORS.size():
		color_picker.add_item("Color " + str(i + 1), i)
	color_picker.item_selected.connect(_on_color_selected)
	side.add_child(color_picker)
	_add_heading(side, "TRANSFORM")
	_add_transform_row(side, "Move X", Vector3(1,0,0), "move")
	_add_transform_row(side, "Move Y", Vector3(0,1,0), "move")
	_add_transform_row(side, "Move Z", Vector3(0,0,1), "move")
	_add_transform_row(side, "Rotate Y", Vector3(0,15,0), "rotate")
	_add_transform_row(side, "Scale", Vector3(0.2,0.2,0.2), "scale")
	_add_heading(side, "SAVED MODELS")
	var model_list := VBoxContainer.new()
	model_list.name = "ModelList"
	side.add_child(model_list)
	_add_heading(side, "SAVED MAPS")
	var saved_maps := VBoxContainer.new()
	saved_maps.name = "MapList"
	side.add_child(saved_maps)

	var editor := VBoxContainer.new()
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(editor)
	var toolbar := HBoxContainer.new()
	editor.add_child(toolbar)
	_add_toolbar_button(toolbar, "−", _zoom.bind(1.5))
	_add_toolbar_button(toolbar, "+", _zoom.bind(-1.5))
	_add_toolbar_button(toolbar, "Reset Camera", _reset_camera)
	var hint := Label.new()
	hint.text = "Drag: orbit  •  Wheel / pinch: zoom"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	toolbar.add_child(hint)
	_add_toolbar_button(toolbar, "Undo", _undo)
	_add_toolbar_button(toolbar, "Redo", _redo)
	var view_container := SubViewportContainer.new()
	viewport_container = view_container
	view_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view_container.stretch = true
	view_container.mouse_filter = Control.MOUSE_FILTER_STOP
	view_container.gui_input.connect(_on_view_input)
	editor.add_child(view_container)
	viewport = SubViewport.new()
	viewport.size = Vector2i(1000, 700)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.physics_object_picking = true
	view_container.add_child(viewport)
	status_label = Label.new()
	status_label.text = "Ready"
	root.add_child(status_label)

func _add_heading(parent: VBoxContainer, value: String) -> void:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color("#82b5ec"))
	parent.add_child(label)

func _add_button(parent: VBoxContainer, value: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 34
	button.pressed.connect(callback)
	parent.add_child(button)

func _add_toolbar_button(parent: HBoxContainer, value: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = value
	button.pressed.connect(callback)
	parent.add_child(button)

func _add_transform_row(parent: VBoxContainer, label: String, vector: Vector3, mode: String) -> void:
	var row := HBoxContainer.new()
	var text_label := Label.new()
	text_label.text = label
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_label)
	var minus := Button.new()
	minus.text = "−"
	minus.pressed.connect(_transform.bind(mode, -vector))
	row.add_child(minus)
	var plus := Button.new()
	plus.text = "+"
	plus.pressed.connect(_transform.bind(mode, vector))
	row.add_child(plus)
	parent.add_child(row)

func _new_map() -> void:
	if world_root != null:
		world_root.queue_free()
	world_root = Node3D.new()
	world_root.name = "MapWorld"
	viewport.add_child(world_root)
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a8bdd5")
	env_node.environment = env
	world_root.add_child(env_node)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55,-35,0)
	world_root.add_child(sun)
	camera = Camera3D.new()
	camera.current = true
	world_root.add_child(camera)
	yaw = 0.0
	pitch = -0.55
	distance = 16.0
	_update_camera()
	map_objects.clear()
	undo_stack.clear()
	redo_stack.clear()
	selected = null
	_add_object("plane")
	undo_stack.clear()
	redo_stack.clear()
	_refresh_object_list()
	status_label.text = "New map created"

func _make_mesh(kind: String) -> Mesh:
	match kind:
		"box", "building": return BoxMesh.new()
		"sphere": return SphereMesh.new()
		"cylinder", "spawn": return CylinderMesh.new()
		"capsule": return CapsuleMesh.new()
		"plane": return PlaneMesh.new()
		"cone":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.5
			return cone
		"torus": return TorusMesh.new()
		"tree":
			var tree := CylinderMesh.new()
			tree.top_radius = 0.0
			tree.bottom_radius = 0.5
			return tree
		"terrain":
			return _make_terrain_mesh()
	return BoxMesh.new()

func _make_terrain_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var resolution := 32
	var extent := 12.0
	for z in range(resolution):
		for x in range(resolution):
			var x0 := -extent + (float(x) / resolution) * extent * 2.0
			var x1 := -extent + (float(x + 1) / resolution) * extent * 2.0
			var z0 := -extent + (float(z) / resolution) * extent * 2.0
			var z1 := -extent + (float(z + 1) / resolution) * extent * 2.0
			var a := _terrain_point(x0, z0)
			var b := _terrain_point(x1, z0)
			var d := _terrain_point(x1, z1)
			var e := _terrain_point(x0, z1)
			surface.add_vertex(a)
			surface.add_vertex(e)
			surface.add_vertex(b)
			surface.add_vertex(b)
			surface.add_vertex(e)
			surface.add_vertex(d)
	surface.generate_normals()
	return surface.commit()

func _terrain_point(x: float, z: float) -> Vector3:
	var height := sin(x * 0.34) * cos(z * 0.29) * 0.65 + sin((x + z) * 0.17) * 0.22
	return Vector3(x, height, z)

func _default_position(kind: String) -> Vector3:
	if kind == "plane": return Vector3(0,-0.15,0)
	if kind == "spawn": return Vector3(0,0.15,0)
	return Vector3(randf_range(-5,5), 1.0, randf_range(-5,5))

func _add_object(kind: String) -> void:
	if world_root == null: return
	_record_history()
	var node := MeshInstance3D.new()
	node.mesh = _make_mesh(kind)
	node.name = kind.capitalize() + "_" + str(map_objects.size()+1)
	node.set_meta("syncro_type", kind)
	node.position = _default_position(kind)
	if kind == "plane":
		(node.mesh as PlaneMesh).size = Vector2(24,24)
	if kind == "tree":
		node.scale = Vector3(1.1,2.5,1.1)
	if kind == "building":
		node.scale = Vector3(1.5,1.5,1.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLORS[0] if kind == "plane" else COLORS[1]
	mat.roughness = 0.82
	node.material_override = mat
	world_root.add_child(node)
	_add_pick_collision(node, kind)
	map_objects.append(_serialize(node, kind))
	_select_node(node)
	_refresh_object_list()
	status_label.text = "Added " + kind

func _serialize(node: MeshInstance3D, kind: String = "") -> Dictionary:
	var color := Color.WHITE
	if node.material_override is StandardMaterial3D:
		color = (node.material_override as StandardMaterial3D).albedo_color
	return {"name":node.name,"type":kind if kind != "" else str(node.get_meta("syncro_type","box")),"position":[node.position.x,node.position.y,node.position.z],"rotation":[node.rotation_degrees.x,node.rotation_degrees.y,node.rotation_degrees.z],"scale":[node.scale.x,node.scale.y,node.scale.z],"color":color.to_html(true)}

func _refresh_object_list() -> void:
	if object_list == null: return
	object_list.clear()
	for child in world_root.get_children():
		if child is MeshInstance3D:
			object_list.add_item(child.name)
			if child == selected:
				object_list.select(object_list.item_count-1)

func _on_object_selected(index: int) -> void:
	var nodes := _get_mesh_nodes()
	if index >= 0 and index < nodes.size():
		_select_node(nodes[index])

func _get_mesh_nodes() -> Array[MeshInstance3D]:
	var result: Array[MeshInstance3D] = []
	if world_root:
		for child in world_root.get_children():
			if child is MeshInstance3D: result.append(child)
	return result

func _select_node(node: MeshInstance3D) -> void:
	selected = node
	if selection_label:
		selection_label.text = "Selected: " + node.name
		rename_input.text = node.name
	_refresh_object_list()

func _duplicate_selected() -> void:
	if not is_instance_valid(selected): return
	_record_history()
	var copy := selected.duplicate() as MeshInstance3D
	copy.name = selected.name + "_Copy"
	copy.set_meta("syncro_type", str(selected.get_meta("syncro_type","box")))
	copy.position += Vector3(1.5,0,1.5)
	world_root.add_child(copy)
	map_objects.append(_serialize(copy))
	_select_node(copy)
	status_label.text = "Duplicated"

func _delete_selected() -> void:
	if not is_instance_valid(selected): return
	_record_history()
	var old := selected
	selected = null
	old.queue_free()
	map_objects = []
	for node in _get_mesh_nodes():
		if node != old: map_objects.append(_serialize(node))
	selection_label.text = "No selection"
	_refresh_object_list()
	status_label.text = "Deleted"

func _rename_selected() -> void:
	if not is_instance_valid(selected): return
	var value := rename_input.text.strip_edges()
	if value.is_empty(): return
	_record_history()
	selected.name = value
	_sync_objects()
	_refresh_object_list()
	selection_label.text = "Selected: " + value

func _on_color_selected(index: int) -> void:
	if not is_instance_valid(selected): return
	_record_history()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLORS[index]
	mat.roughness = 0.82
	selected.material_override = mat
	_sync_objects()

func _transform(mode: String, amount: Vector3) -> void:
	if not is_instance_valid(selected): return
	_record_history()
	match mode:
		"move": selected.position += amount
		"rotate": selected.rotation_degrees += amount
		"scale": selected.scale = Vector3(maxf(0.1,selected.scale.x+amount.x),maxf(0.1,selected.scale.y+amount.y),maxf(0.1,selected.scale.z+amount.z))
	_sync_objects()

func _sync_objects() -> void:
	map_objects.clear()
	for node in _get_mesh_nodes(): map_objects.append(_serialize(node))
	_refresh_object_list()

func _save_map() -> void:
	var name := map_name_input.text.strip_edges()
	if name.is_empty(): status_label.text = "Enter a map name"; return
	_sync_objects()
	var data := {"format":"syncro-map","version":2,"name":name,"objects":map_objects}
	if _write_json(MAP_DIR, _safe_name(name)+MAP_EXT, data):
		status_label.text = "Saved map: " + name
		_refresh_maps()

func _load_map(file_name: String) -> void:
	var data: Variant = _read_json(MAP_DIR.path_join(file_name))
	if not data is Dictionary or not data.get("objects") is Array:
		status_label.text = "Invalid map file"; return
	_new_map()
	for node in _get_mesh_nodes():
		world_root.remove_child(node)
		node.free()
	map_objects.clear()
	for item in data.objects:
		if item is Dictionary: _create_from_data(item)
	map_name_input.text = str(data.get("name","Loaded Map"))
	_sync_objects()
	status_label.text = "Loaded map: " + map_name_input.text

func _create_from_data(data: Dictionary) -> MeshInstance3D:
	var kind := str(data.get("type","box"))
	var node := MeshInstance3D.new()
	node.name = str(data.get("name",kind))
	node.set_meta("syncro_type", kind)
	node.mesh = _make_mesh(kind)
	node.position = _vec(data.get("position",[0,0,0]))
	node.rotation_degrees = _vec(data.get("rotation",[0,0,0]))
	node.scale = _vec(data.get("scale",[1,1,1]))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(str(data.get("color","#d8a36e")))
	node.material_override = mat
	world_root.add_child(node)
	_add_pick_collision(node, kind)
	return node

func _add_pick_collision(node: MeshInstance3D, kind: String) -> void:
	var body := StaticBody3D.new()
	body.name = "PickBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	match kind:
		"sphere":
			var shape := SphereShape3D.new()
			shape.radius = 0.6
			collision.shape = shape
		"capsule":
			var shape := CapsuleShape3D.new()
			shape.radius = 0.5
			shape.height = 2.0
			collision.shape = shape
		"cylinder", "cone", "spawn", "tree":
			var shape := CylinderShape3D.new()
			shape.radius = 0.6
			shape.height = 1.5
			collision.shape = shape
		"torus":
			var shape := SphereShape3D.new()
			shape.radius = 1.0
			collision.shape = shape
		"terrain":
			collision.shape = node.mesh.create_trimesh_shape()
		"plane":
			var shape := BoxShape3D.new()
			shape.size = Vector3(24.0, 0.12, 24.0)
			collision.shape = shape
		_:
			var shape := BoxShape3D.new()
			shape.size = Vector3.ONE
			collision.shape = shape
	body.add_child(collision)
	node.add_child(body)

func _save_model() -> void:
	if not is_instance_valid(selected): status_label.text = "Select a part first"; return
	var name := rename_input.text.strip_edges()
	if name.is_empty(): name = selected.name
	var data := {"format":"syncro-model","version":1,"object":_serialize(selected)}
	if _write_json(MODEL_DIR,_safe_name(name)+MODEL_EXT,data):
		status_label.text = "Saved reusable model: " + name
		_refresh_models()

func _load_model(file_name: String) -> void:
	var data: Variant = _read_json(MODEL_DIR.path_join(file_name))
	if not data is Dictionary or not data.get("object") is Dictionary: return
	var node := _create_from_data(data.object)
	node.position += Vector3(1.5,0,1.5)
	_select_node(node)
	_sync_objects()
	status_label.text = "Model inserted"

func _refresh_maps() -> void:
	var list := find_child("MapList",true,false) as VBoxContainer
	if list == null: return
	for child in list.get_children(): child.queue_free()
	for file_name in _list_files(MAP_DIR,MAP_EXT):
		_add_button(list,file_name.trim_suffix(MAP_EXT),_load_map.bind(file_name))

func _refresh_models() -> void:
	var list := find_child("ModelList",true,false) as VBoxContainer
	if list == null: return
	for child in list.get_children(): child.queue_free()
	for file_name in _list_files(MODEL_DIR,MODEL_EXT):
		_add_button(list,file_name.trim_suffix(MODEL_EXT),_load_model.bind(file_name))

func _list_files(path: String, ext: String) -> PackedStringArray:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	var result := PackedStringArray()
	var dir := DirAccess.open(path)
	if dir == null: return result
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.ends_with(ext): result.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	result.sort()
	return result

func _write_json(folder: String, file_name: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var file := FileAccess.open(folder.path_join(file_name),FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(data,"\t"))
	file.close()
	return true

func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path): return null
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null: return null
	var value: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return value

func _safe_name(value: String) -> String:
	var out := ""
	for i in value.to_lower().strip_edges().replace(" ","_").length():
		var c := value.to_lower().strip_edges().replace(" ","_")[i]
		if c.is_valid_identifier() or c == "_" or c == "-": out += c
	return out if out != "" else "untitled"

func _vec(value: Variant) -> Vector3:
	if value is Array and value.size() >= 3: return Vector3(float(value[0]),float(value[1]),float(value[2]))
	return Vector3.ZERO

func _zoom(amount: float) -> void:
	distance = clampf(distance+amount,4.0,42.0)
	_update_camera()

func _reset_camera() -> void:
	yaw = 0.0
	pitch = -0.55
	distance = 16.0
	_update_camera()

func _update_camera() -> void:
	if not is_instance_valid(camera): return
	var direction := Vector3(sin(yaw)*cos(pitch),-sin(pitch),cos(yaw)*cos(pitch))
	camera.position = direction*distance
	camera.look_at(Vector3.ZERO,Vector3.UP)

func _on_view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				drag = true
				pointer_moved = false
				last_pointer = event.position
			else:
				if drag and not pointer_moved:
					_pick_object(event.position)
				drag = false
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP: _zoom(-1.0)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN: _zoom(1.0)
	elif event is InputEventMouseMotion and drag:
		var delta: Vector2 = event.position-last_pointer
		last_pointer = event.position
		if delta.length() > 4.0:
			pointer_moved = true
			_orbit(delta)
	elif event is InputEventScreenTouch:
		if event.pressed:
			touch_points[event.index] = event.position
			touch_moved[event.index] = false
		else:
			if not bool(touch_moved.get(event.index, false)):
				_pick_object(event.position)
			touch_points.erase(event.index)
			touch_moved.erase(event.index)
		if touch_points.size() == 1:
			last_pointer = event.position
			pinch_distance = 0.0
		elif touch_points.size() == 2:
			var points := touch_points.values()
			pinch_distance = points[0].distance_to(points[1])
	elif event is InputEventScreenDrag:
		if touch_points.size() == 1:
			if event.relative.length() > 4.0:
				touch_moved[event.index] = true
				_orbit(event.relative)
		elif touch_points.size() >= 2:
			touch_moved[event.index] = true
			touch_points[event.index] = event.position
			var points := touch_points.values()
			var current: float = (points[0] as Vector2).distance_to(points[1] as Vector2)
			if pinch_distance > 0.0: _zoom((pinch_distance-current)*0.025)
			pinch_distance = current

func _pick_object(pointer: Vector2) -> void:
	if not is_instance_valid(camera) or not is_instance_valid(viewport_container):
		return
	var view_size := viewport_container.size
	if view_size.x <= 0.0 or view_size.y <= 0.0:
		return
	var viewport_pointer := pointer * Vector2(viewport.size) / view_size
	var origin := camera.project_ray_origin(viewport_pointer)
	var direction := camera.project_ray_normal(viewport_pointer)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 1000.0)
	query.collision_mask = 1
	var hit := viewport.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var body := hit.get("collider") as Node
	if is_instance_valid(body) and body.get_parent() is MeshInstance3D:
		_select_node(body.get_parent() as MeshInstance3D)

func _record_history() -> void:
	var snapshot_objects: Array[Dictionary] = []
	var selected_index := -1
	var nodes := _get_mesh_nodes()
	for i in nodes.size():
		snapshot_objects.append(_serialize(nodes[i]))
		if nodes[i] == selected:
			selected_index = i
	undo_stack.append({"objects": snapshot_objects, "selected": selected_index})
	if undo_stack.size() > 50:
		undo_stack.pop_front()
	redo_stack.clear()

func _undo() -> void:
	_apply_history(undo_stack, redo_stack, "Undo")

func _redo() -> void:
	_apply_history(redo_stack, undo_stack, "Redo")

func _apply_history(source: Array[Dictionary], destination: Array[Dictionary], label: String) -> void:
	if source.is_empty():
		status_label.text = "ไม่มีรายการให้ " + label
		return
	var current_objects: Array[Dictionary] = []
	var current_selected := -1
	var current_nodes := _get_mesh_nodes()
	for i in current_nodes.size():
		current_objects.append(_serialize(current_nodes[i]))
		if current_nodes[i] == selected:
			current_selected = i
	destination.append({"objects": current_objects, "selected": current_selected})
	var snapshot: Dictionary = source.pop_back()
	for node in _get_mesh_nodes():
		world_root.remove_child(node)
		node.queue_free()
	map_objects.clear()
	for item in snapshot.get("objects", []):
		if item is Dictionary:
			_create_from_data(item)
	var restored_nodes := _get_mesh_nodes()
	var selected_index := int(snapshot.get("selected", -1))
	if selected_index >= 0 and selected_index < restored_nodes.size():
		_select_node(restored_nodes[selected_index])
	else:
		selected = null
		selection_label.text = "ยังไม่ได้เลือกชิ้นส่วน"
	_sync_objects()
	status_label.text = label + " สำเร็จ"

func _orbit(delta: Vector2) -> void:
	yaw -= delta.x*0.008
	pitch = clampf(pitch+delta.y*0.006,-1.35,-0.08)
	_update_camera()
