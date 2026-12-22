// Snow caps of buildings, plants and furniture: no instance uniform here, see
// snow_cap_car.gdshader.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
#include "res://assets/shaders/snow_cap.gdshaderinc"
