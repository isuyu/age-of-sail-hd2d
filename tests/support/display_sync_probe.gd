# #40 只检测与刷新节拍相符的现象；不声称测得合成器/驱动的真实呈现模式。
extends RefCounted


static func analyze(frames: Array[float], refresh_hz: float) -> Dictionary:
	var result: Dictionary = {
		"display_sync_limited": null,
		"status": "unknown",
		"refresh_hz": refresh_hz,
		"method": "refresh_cadence_v1",
		"aligned_frames": 0,
		"aligned_time_fraction": 0.0,
		"locked_windows": 0,
	}
	if refresh_hz <= 0 or frames.size() < 30:
		return result
	var period: float = 1000.0 / refresh_hz
	var aligned: int = 0
	var aligned_ms: float = 0
	var total_ms: float = 0
	var window: Array[float] = []
	var window_ms: float = 0
	var locked_windows: int = 0
	for value: float in frames:
		if value <= 0 or not is_finite(value):
			return result
		total_ms += value
		window_ms += value
		window.append(value)
		if _aligned(value, period):
			aligned += 1
			aligned_ms += value
		if window_ms >= 1000.0:
			window.sort()
			if window.size() >= 15 and _aligned(window[(window.size() - 1) / 2], period):
				locked_windows += 1
			window.clear()
			window_ms = 0
	var ordered: Array[float] = frames.duplicate()
	ordered.sort()
	var limited: bool = (
		_aligned(ordered[(ordered.size() - 1) / 2], period)
		or locked_windows > 0
		or (aligned >= 30 and aligned_ms / total_ms >= 0.1)
	)
	result["display_sync_limited"] = limited
	result["status"] = "suspected_sync_limit" if limited else "not_detected"
	result["aligned_frames"] = aligned
	result["aligned_time_fraction"] = aligned_ms / total_ms
	result["locked_windows"] = locked_windows
	return result


static func _aligned(value: float, period: float) -> bool:
	# 允许最多四个刷新周期，容差4%；这只是保守筛查，可能包含恰好同频的负载。
	var multiple: int = roundi(value / period)
	return multiple >= 1 and multiple <= 4 and absf(value - period * multiple) <= period * 0.04
