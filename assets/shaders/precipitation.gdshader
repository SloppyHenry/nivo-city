// Rain streaks and snow flakes (WeatherPrecipitation). Anything below the topmost surface of
// the height map from above (SnowShelter) is dropped: it stays dry in buildings, tunnels, under
// bridges and canopies.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

global uniform sampler2D snow_shelter_map : filter_nearest;
global uniform vec4 snow_shelter_rect;

uniform vec4 tint : source_color = vec4(1.0);
// Streaks turn upright towards the camera, flakes keep their pose.
uniform bool streak = false;
// Distance over which particles fade in: right in front of the lens they read as big blocks.
uniform vec2 near_fade = vec2(1.5, 5.0);
// Drops and flakes may sink this far (m) into a roof before they vanish.
const float SINK = 0.35;

varying float v_fade;

bool is_covered(vec3 at) {
	vec2 uv = (at.xz - snow_shelter_rect.xy) / snow_shelter_rect.z;
	if (snow_shelter_rect.w == 0.0 || any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return false;
	}
	float top = snow_shelter_rect.w - textureLod(snow_shelter_map, uv, 0.0).r * 600.0;
	return at.y < top - SINK;
}

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	if (streak) {
		vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
		vec3 front = cross(side, vec3(0.0, 1.0, 0.0));
		MODELVIEW_MATRIX = VIEW_MATRIX
				* mat4(vec4(side, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(front, 0.0), vec4(at, 1.0));
	}
	v_fade = smoothstep(near_fade.x, near_fade.y, distance(at, CAMERA_POSITION_WORLD));
	if (v_fade <= 0.0 || is_covered(at)) {
		VERTEX = vec3(0.0);
		v_fade = 0.0;
	}
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a * v_fade;
}
