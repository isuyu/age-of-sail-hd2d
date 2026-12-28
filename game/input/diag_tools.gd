# 启动参数打开的诊断工具统一装配：输入诊断（InputDiag）与逐帧日志（FrameLog），都默认关闭。
class_name DiagTools
extends RefCounted


static func install(root: Window, platform: PlatformServices) -> void:
	var arguments: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
	InputDiag.install_from(arguments, OS.get_environment(InputDiag.ENV), root)
	FrameLog.install_from(arguments, OS.get_environment(FrameLog.ENV), root)
	var overlay := _mobile_overlay(platform, OS.is_debug_build(), OS.has_feature("mobile"))
	if overlay != null:
		root.add_child.call_deferred(overlay)


## 在构造前检查构建类型，发布包连 FPS 按钮和采样节点都不创建。
static func _mobile_overlay(
	platform: PlatformServices, debug_build: bool, mobile: bool
) -> MobileDiagnostics:
	return MobileDiagnostics.new(platform) if debug_build and mobile else null
