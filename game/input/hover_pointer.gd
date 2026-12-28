# 悬停只用显示服务支持的鼠标。触屏模拟的点击仍走原输入事件，不留在地图上。
class_name HoverPointer
extends RefCounted

## 显示后端在启动时确定，离屏用例可模拟无鼠标后端。
static var has_mouse: bool = DisplayServer.has_feature(DisplayServer.FEATURE_MOUSE)


static func position(viewport: Viewport, fallback: Vector2 = Vector2.INF) -> Vector2:
	return viewport.get_mouse_position() if has_mouse else fallback
