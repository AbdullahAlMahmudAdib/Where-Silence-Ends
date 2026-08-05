// 主菜单标题"路灯照射"效果：文字像 3D 招牌一样被右侧路灯照亮。
// 亮度 = 文字色 × (冷色环境光 + 暖色路灯光 × 平方距离衰减)；
// 路灯能量/位置由 main_menu.gd 每帧更新（闪烁驱动）。
// 不用引擎 2D 光照（PointLight2D 对本构建的 Label 不生效，像素实测），shader 计算确定可控。
shader_type canvas_item;

uniform vec2 light_world_pos = vec2(0.0, 0.0);   // 路灯位置（画布空间坐标，main_menu.gd 每帧同步）
uniform float light_energy = 1.0;
uniform float light_radius = 736.0;
uniform vec3 light_color = vec3(1.0, 0.8, 0.55);
uniform vec3 ambient_color = vec3(0.62, 0.68, 0.80);
uniform float ambient_energy = 0.45;

void fragment() {
	// 实测：fragment 阶段的 VERTEX 是画布空间坐标（非控件局部坐标），直接与画布空间的灯坐标求距
	float d = distance(VERTEX.xy, light_world_pos);
	float falloff = clamp(1.0 - d / light_radius, 0.0, 1.0);
	falloff *= falloff;   // 平方衰减：灯芯近处亮、远处快速暗下
	vec3 lit = texture(TEXTURE, UV).rgb;
	vec3 total = ambient_color * ambient_energy + light_color * light_energy * falloff;
	COLOR = vec4(lit * clamp(total, vec3(0.0), vec3(1.0)), texture(TEXTURE, UV).a);
}
