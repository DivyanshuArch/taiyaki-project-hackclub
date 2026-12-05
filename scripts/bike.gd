extends RigidBody3D

@export var top_speed := 30.0
@export var push_force := 3000.0
@export var turn_speed := 2.4
@export var turn_smooth := 10.0
@export var side_grip := 10.0
@export var hop_power := 820.0
@export var lean_angle := 32.0

@export var cam_y := 18.0
@export var cam_z := 8.0
@export var cam_lag := 8.0
@export var cam_lead := 0.25
@export var cam_tilt := -65.0
@export var cam_lock := true
@export var fov_min := 65.0
@export var fov_max := 76.0

#AUTO acelleration
@export var  auto_accelerate := true
@export var brake_paush_mult := 0.65




@onready var mesh: Node3D = get_node_or_null("BikeMesh")
@onready var cam: Camera3D = get_viewport().get_camera_3d()

var yaw := 0.0
var yaw_vel := 0.0
var lean := 0.0
var cam_pos := Vector3.ZERO
var cam_ready := false

func _ready() -> void:
	can_sleep = false
	linear_damp = 0.5
	angular_damp = 8.0
	axis_lock_angular_x = true
	axis_lock_angular_y = true
	axis_lock_angular_z = true
	yaw = rotation.y

	if cam:
		cam.top_level = true
		cam.fov = fov_min
		cam_pos = global_position + Vector3(0.0, cam_y, cam_z)
		cam.global_position = cam_pos
		cam_ready = true

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step

	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0.0, 0.2, 0.0),
		global_position + Vector3(0.0, -1.2, 0.0),
		collision_mask,
		[self]
	)
	var on_ground := state.get_contact_count() > 0 or not space.intersect_ray(ray).is_empty()

	var break_held = Input.is_action_just_pressed("down")
	var steer := Input.get_axis("right", "left")

	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw)).normalized()
	var right := Vector3(cos(yaw), 0.0, -sin(yaw)).normalized()
	var fwd_speed := state.linear_velocity.dot(fwd)

	if on_ground:
		var drive_dir = 0.0
		if auto_accelerate:
			drive_dir = -brake_paush_mult if break_held else 1.0
		else:
			drive_dir = Input.get_axis("down", "up")

		if absf(fwd_speed) < top_speed:
			state.apply_central_force(fwd * drive_dir * push_force)


		var side_speed := state.linear_velocity.dot(right)
		state.apply_central_force(-right * side_speed * side_grip * mass)

		var speed_mult := clampf(absf(fwd_speed) / 4.0, 0.25, 1.0)
		yaw_vel = lerpf(yaw_vel, steer * turn_speed * speed_mult, turn_smooth * dt)
		yaw = wrapf(yaw + yaw_vel * dt, -PI, PI)

		if Input.is_action_just_pressed("ui_accept"):
			if state.linear_velocity.y < 0.0:
				state.linear_velocity.y = 0.0
			state.apply_central_impulse(Vector3.UP * hop_power)
	else:
		yaw_vel = lerpf(yaw_vel, 0.0, turn_smooth *dt)


	state.angular_velocity = Vector3.ZERO
	var xf := state.transform
	xf.basis = Basis(Vector3.UP, yaw)
	state.transform = xf

	if mesh:
			var ratio := clampf(absf(fwd_speed) / top_speed, 0.0, 1.0)
			var target_lean := deg_to_rad(steer * lean_angle * clampf(ratio + 0.2, 0.0, 1.0)) if on_ground else 0.0
			lean = lerp_angle(lean, target_lean, 10.0 * dt)
			mesh.rotation.z = lean

	if cam:
		if not cam_ready:
			cam_pos = global_position + Vector3(0.0, cam_y, cam_z)
			cam_ready = true

		var flat_vel := Vector3(state.linear_velocity.x, 0.0, state.linear_velocity.z)
		var look_offset := flat_vel * cam_lead
		var target_pos := global_position + look_offset + Vector3(0.0, cam_y, cam_z)
		cam_pos = cam_pos.lerp(target_pos, cam_lag * dt)
		cam.global_position = cam_pos

		if cam_lock:
			cam.rotation = Vector3(deg_to_rad(cam_tilt), 0.0, 0.0)
		else:
			cam.look_at(global_position + look_offset * 0.5, Vector3.UP)

		var speed_t := clampf(absf(fwd_speed) / top_speed, 0.0, 1.0)
		cam.fov = lerpf(cam.fov, lerpf(fov_min, fov_max, speed_t), 6.0 * dt)
