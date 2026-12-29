// Moving parts of a subway car. The whole car is one mesh; the second UV map holds the number of
// the part a point belongs to: 1-4 door leaves (left a, left b, right a, right b), 10-15 and
// 20-25 tilting sashes left and right, 30 and 31 levers of the cab, 40 the bellows.

const float SLIDE = 0.65;
const float TILT = 0.61;
const vec2 HINGE = vec2(1.17, 2.49);
const vec2 LEVER = vec2(1.70, -6.85);

// All materials of a car share its instance values, so each one has a fixed place: here 0-7,
// neon 8, LED ceiling 9-11.
/// Doors left and right, 0 closed to 1 open.
instance uniform vec2 doors : instance_index(0) = vec2(0.0);
/// Sashes, 0 closed to 1 tilted: left 0-3, right 0-3, then left 4 and 5, right 4 and 5.
instance uniform vec4 sashes_left : instance_index(1) = vec4(0.0);
instance uniform vec4 sashes_right : instance_index(2) = vec4(0.0);
instance uniform vec4 sashes_rest : instance_index(3) = vec4(0.0);
/// Levers of the cab: power and brake (rad).
instance uniform vec2 levers : instance_index(4) = vec2(0.0);
/// Bellows: place of the next car's end seen from this one (rows of the matrix).
instance uniform vec4 next_x : instance_index(5) = vec4(1.0, 0.0, 0.0, 0.0);
instance uniform vec4 next_y : instance_index(6) = vec4(0.0, 1.0, 0.0, 0.0);
instance uniform vec4 next_z : instance_index(7) = vec4(0.0, 0.0, 1.0, 0.0);

vec2 turned(vec2 p, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void move_part(int part, inout vec3 at, inout vec3 normal, inout vec3 tangent) {
	if (part == 0) {
		return;
	}
	if (part < 5) {
		at.z += SLIDE * (part < 3 ? doors.x : doors.y) * (part % 2 == 1 ? 1.0 : -1.0);
	} else if (part < 30) {
		bool right = part >= 20;
		int n = part % 10;
		float open = n > 3 ? sashes_rest[n - 4 + (right ? 2 : 0)] : (right ? sashes_right[n] : sashes_left[n]);
		float side = right ? 1.0 : -1.0;
		vec2 hinge = vec2(side * HINGE.x, HINGE.y);
		float a = side * TILT * open;
		at.xy = turned(at.xy - hinge, a) + hinge;
		normal.xy = turned(normal.xy, a);
		tangent.xy = turned(tangent.xy, a);
	} else if (part < 40) {
		float a = part == 30 ? levers.x : levers.y;
		at.yz = turned(at.yz - LEVER, a) + LEVER;
		normal.yz = turned(normal.yz, a);
		tangent.yz = turned(tangent.yz, a);
	} else {
		float t = smoothstep(-0.3, 0.3, at.z);
		vec4 p = vec4(at, 1.0);
		at = mix(at, vec3(dot(next_x, p), dot(next_y, p), dot(next_z, p)), t);
		vec4 n = vec4(normal, 0.0);
		normal = normalize(mix(normal, vec3(dot(next_x, n), dot(next_y, n), dot(next_z, n)), t));
	}
}
