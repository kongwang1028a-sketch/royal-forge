class_name Fighter
extends Node3D
## 玩家、敵人、同伴共用：平面位置、碰撞、受擊閃白。沒有用物理引擎，判定都是平面幾何。

var stage: Node3D
var radius: float = 0.4
var yaw: float = 0.0
var hp: float = 1.0
var max_hp: float = 1.0
var dead: bool = false
var flash: float = 0.0
var push: Vector3 = Vector3.ZERO


func forward() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))


func face(dir: Vector3, dt: float, rate: float = 12.0) -> void:
	if dir.length_squared() > 0.0001:
		yaw = rotate_toward(yaw, atan2(dir.x, dir.z), rate * dt)
		rotation.y = yaw


func snap_face(dir: Vector3) -> void:
	if dir.length_squared() > 0.0001:
		yaw = atan2(dir.x, dir.z)
		rotation.y = yaw


func shift(v: Vector3) -> void:
	position = stage.resolve(position + v, radius)


func flat_to(o: Vector3) -> Vector3:
	return Vector3(o.x - position.x, 0, o.z - position.z)


## 扇形判定，angle 是全角度
func in_arc(target: Vector3, target_r: float, reach: float, angle: float) -> bool:
	var d: Vector3 = flat_to(target)
	if d.length() > reach + target_r:
		return false
	if angle >= 360.0 or d.length() < target_r + 0.3:
		return true
	return absf(angle_difference(yaw, atan2(d.x, d.z))) <= deg_to_rad(angle / 2.0) + asin(minf(0.9, target_r / maxf(d.length(), 0.01)))


func knock(dt: float) -> void:
	if push.length_squared() > 0.001:
		shift(push * dt)
		push = push.lerp(Vector3.ZERO, 1.0 - exp(-9.0 * dt))
