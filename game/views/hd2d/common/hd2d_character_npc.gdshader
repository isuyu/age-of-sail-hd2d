// 仅通过深度与贴图裁切的 NPC 像素写入模板，主角剪影跳过这些像素。
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

stencil_mode write, 1;
#include "res://game/views/hd2d/common/hd2d_character_surface.gdshaderinc"
