shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// 主角在前时覆盖后方 NPC 留下的模板，保证遮挡重绘与绘制顺序无关。
stencil_mode write, 0;
#include "res://game/views/hd2d/common/hd2d_character_surface.gdshaderinc"
