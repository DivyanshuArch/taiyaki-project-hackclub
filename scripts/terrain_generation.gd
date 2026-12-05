extends Node3D

@export_group("Player & Streaming")
@export var player: Node3D
@export var chunk_size: Vector2i = Vector2i(8, 8)
@export var render_distance: int = 3
@export_group("Tile Dimensions")
@export var tile_size: Vector3 = Vector3(2.0, 1.0, 2.0)

@export_group("Tile Models (.tscn)")
@export var top_layer_tile: PackedScene
@export var bottom_layer_tile: PackedScene
@export var stair_tile: PackedScene

@export_group("Terrain Shape")
@export var world_seed: int = 1337
@export var max_height_steps: int = 6

var noise := FastNoiseLite.new()
var active_chunks: Dictionary = {}
var last_player_chunk := Vector2i(999999, 999999)

func _ready() -> void:
	noise.seed = world_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.04

func _process(_delta: float) -> void:
	if not player:
		return

	var chunk_world_x := chunk_size.x * tile_size.x
	var chunk_world_z := chunk_size.y * tile_size.z

	var current_chunk := Vector2i(
		floori(player.global_position.x / chunk_world_x),
		floori(player.global_position.z / chunk_world_z)
	)

	if current_chunk != last_player_chunk:
		last_player_chunk = current_chunk
		_update_chunks(current_chunk)

func _update_chunks(center: Vector2i) -> void:
	var needed_chunks: Dictionary = {}

	for cx in range(center.x - render_distance, center.x + render_distance + 1):
		for cz in range(center.y - render_distance, center.y + render_distance + 1):
			var coord := Vector2i(cx, cz)
			needed_chunks[coord] = true

			if not active_chunks.has(coord):
				var chunk_node := _generate_chunk(coord)
				add_child(chunk_node)
				active_chunks[coord] = chunk_node

	for coord in active_chunks.keys():
		if not needed_chunks.has(coord):
			active_chunks[coord].queue_free()
			active_chunks.erase(coord)

func _get_height_at(gx: int, gz: int) -> int:
	var n := noise.get_noise_2d(gx, gz) # -1.0 to 1.0
	return clampi(int(((n + 1.0) * 0.5) * max_height_steps), 1, max_height_steps)

func _generate_chunk(chunk_coord: Vector2i) -> Node3D:
	var chunk_root := Node3D.new()
	chunk_root.name = "Chunk_%d_%d" % [chunk_coord.x, chunk_coord.y]

	var start_gx := chunk_coord.x * chunk_size.x
	var start_gz := chunk_coord.y * chunk_size.y

	for lx in chunk_size.x:
		for lz in chunk_size.y:
			var gx := start_gx + lx
			var gz := start_gz + lz
			var h := _get_height_at(gx, gz)


			if bottom_layer_tile:
				for y in range(0, h - 1):
					_spawn_tile(chunk_root, bottom_layer_tile, gx, y, gz, 0.0)


			var stair_rot := _get_stair_rotation(gx, gz, h)
			if stair_tile and not is_nan(stair_rot):
				_spawn_tile(chunk_root, stair_tile, gx, h - 1, gz, stair_rot)
			elif top_layer_tile:
				_spawn_tile(chunk_root, top_layer_tile, gx, h - 1, gz, 0.0)

	return chunk_root

func _spawn_tile(parent: Node3D, scene: PackedScene, gx: int, gy: int, gz: int, rot_y_deg: float) -> void:
	var instance := scene.instantiate() as Node3D
	instance.position = Vector3(
		gx * tile_size.x,
		gy * tile_size.y,
		gz * tile_size.z
	)
	instance.rotation_degrees.y = rot_y_deg
	parent.add_child(instance)

func _get_stair_rotation(gx: int, gz: int, current_h: int) -> float:

	var neighbors := [
		[0, -1, 0.0],    # North (-Z) is higher
		[1, 0, -90.0],   # East (+X) is higher
		[0, 1, 180.0],   # South (+Z) is higher
		[-1, 0, 90.0]    # West (-X) is higher
	]

	var higher_dir := NAN
	var higher_count := 0

	for n in neighbors:
		var nh := _get_height_at(gx + n[0], gz + n[1])
		if nh == current_h + 1:
			higher_dir = n[2]
			higher_count += 1

	# Only place a stair if exactly 1 neighbor is 1 step higher (avoids awkward corner stairs)
	if higher_count == 1:
		return higher_dir
	return NAN
