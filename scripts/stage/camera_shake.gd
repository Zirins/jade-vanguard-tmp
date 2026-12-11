class_name ShakeCamera
extends Camera2D

@export var decay := 1.35
@export var max_offset := Vector2(14, 8)
@export var max_roll := 0.07

var strength := 1.0
var trauma := 0.0
var follow := Vector2.ZERO

var _t := 0.0


func _ready() -> void:
	ignore_rotation = false
	make_current()


func snap_to(point: Vector2) -> void:
	follow = point
	global_position = point
	offset = Vector2.ZERO
	rotation = 0.0


func set_manual_target(point: Vector2, instant: bool = false) -> void:
	follow = point
	if instant:
		global_position = point


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func _process(delta: float) -> void:
	var blend: float = 1.0 - exp(-16.0 * delta)
	global_position = global_position.lerp(follow, blend)
	if trauma <= 0.0:
		offset = Vector2.ZERO
		rotation = 0.0
		return
	var real_dt: float = delta / maxf(Engine.time_scale, 0.0001)
	trauma = maxf(trauma - decay * real_dt, 0.0)
	var shake: float = trauma * trauma * strength
	_t += real_dt * 30.0
	offset = Vector2(max_offset.x * shake * sin(_t * 1.7), max_offset.y * shake * sin(_t * 2.3))
	rotation = max_roll * shake * sin(_t * 1.1)
	if trauma == 0.0:
		offset = Vector2.ZERO
		rotation = 0.0
