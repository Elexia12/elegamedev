class_name Phys
## Shared physics helpers. Everything that pulls on something (hands, winch cables,
## jets) goes through `push`, so rigid bodies, swinging machines (Swivel), the gate and
## bolted-down cargo all answer to the same forces.

const WORLD := 1
const CREW := 2
const PROPS := 4
const MACHINES := 8
const LIMBS := 16
const SOLID := WORLD | CREW | PROPS


## Force `f` (N) on `body` at the global point `p`.
static func push(body: Node3D, f: Vector3, p: Vector3) -> void:
	if body.has_method("tug") and body.tug(f, p):
		return
	var rb := body as RigidBody3D
	if rb and not rb.freeze:
		rb.sleeping = false
		rb.apply_force(f, p - rb.global_position)


static func velocity_at(body: Node3D, p: Vector3) -> Vector3:
	if body.has_method("point_velocity"):
		return body.point_velocity(p)
	var rb := body as RigidBody3D
	if rb == null or rb.freeze:
		return Vector3.ZERO
	return rb.linear_velocity + rb.angular_velocity.cross(p - rb.to_global(rb.center_of_mass))


## How easily a force along `n` at `p` moves that spot: 1 / the mass it "feels". Off-centre
## grips feel lighter, because the body turns too. Zero = immovable. Springs size their gain
## by this, or they overshoot and shake.
static func inv_mass_at(body: Node3D, p: Vector3, n: Vector3) -> float:
	if body.has_method("inv_mass"):
		var m: float = body.inv_mass(p, n)
		if m >= 0.0:
			return m
	var rb := body as RigidBody3D
	if rb == null or rb.freeze:
		return 0.0
	var rn := (p - rb.to_global(rb.center_of_mass)).cross(n)
	return 1.0 / rb.mass + rn.dot(rb.get_inverse_inertia_tensor() * rn)


## A spring-damper force pulling `p` on a body by `err`, critically damped-ish at `w` rad/s.
static func spring(err: Vector3, rel_vel: Vector3, inv_m: float, w: float, cap: float) -> Vector3:
	if inv_m <= 0.0:
		return Vector3.ZERO
	return ((err * w * w - rel_vel * 1.7 * w) / inv_m).limit_length(cap)


## The turn from `from` to `to` as an axis times an angle.
static func turn_between(from: Basis, to: Basis) -> Vector3:
	var q := (to * from.inverse()).get_rotation_quaternion()
	if q.w < 0.0:
		q = -q
	var v := Vector3(q.x, q.y, q.z)
	var s := v.length()
	return Vector3.ZERO if s < 0.0001 else v / s * 2.0 * atan2(s, q.w)
