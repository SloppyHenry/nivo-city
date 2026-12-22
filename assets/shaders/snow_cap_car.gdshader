// Snow caps of cars: the snow blows off while driving (snow_keep per instance).
// Godot has room for only a few thousand instances with instance uniforms; past that
// they read foreign values. So the many caps of the city go without (snow_cap.gdshader).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
instance uniform float snow_keep = 1.0;
// Clamped: a stray value would blow the cap up into beams.
#define SNOW_KEEP clamp(snow_keep, 0.0, 1.0)
#include "res://assets/shaders/snow_cap.gdshaderinc"
