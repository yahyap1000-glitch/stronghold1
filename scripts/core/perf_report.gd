class_name PerfReport
extends RefCounted
## Builds the Markdown performance report from benchmark results.
## The 60 FPS verdict is derived from the measured numbers only.

static func device_info() -> Dictionary:
	return {
		"os": OS.get_name(),
		"model": OS.get_model_name(),
		"cpu": OS.get_processor_name(),
		"cores": OS.get_processor_count(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"renderer": str(ProjectSettings.get_setting("rendering/renderer/rendering_method")),
		"driver": str(RenderingServer.get_video_adapter_api_version()),
		"screen": str(DisplayServer.window_get_size()),
		"godot": Engine.get_version_info()["string"],
		"headless": DisplayServer.get_name() == "headless",
		"max_fps_setting": int(ProjectSettings.get_setting("application/run/max_fps")),
	}


static func is_software_renderer() -> bool:
	var g := RenderingServer.get_video_adapter_name().to_lower()
	return DisplayServer.get_name() == "headless" or g.contains("llvmpipe") or g.contains("swiftshader") or g.contains("software")


static func verdict(fps: float, low1: float) -> String:
	# A software rasteriser or headless run is NOT a device measurement: never claim 60 FPS from it.
	if is_software_renderer():
		return "software renderer - not a device result"
	if fps >= 58.0 and low1 >= 45.0:
		return "60 FPS achieved (measured)"
	if fps >= 50.0:
		return "near 60 (not claimed)"
	if fps >= 30.0:
		return "playable, below 60"
	return "below 30"


static func build_markdown(results: Array) -> String:
	var d := device_info()
	var s := "# Performance report - The Strongest Fortress\n\n"
	s += "Device: %s | OS: %s | CPU: %s (%d cores) | GPU: %s | Renderer: %s | Godot %s\n\n" % [d["model"], d["os"], d["cpu"], d["cores"], d["gpu"], d["renderer"], d["godot"]]
	if d["headless"]:
		s += "> WARNING: headless run - no real rendering. FPS reflects simulation + script cost only.\n\n"
	elif is_software_renderer():
		s += "> WARNING: software OpenGL (" + str(d["gpu"]) + "). These numbers are NOT valid as phone/GPU performance and must not be used to claim 60 FPS.\n\n"
	s += "| Scenario | Profile | Avg FPS | 1% low | p95 frame ms | Frames >33ms | Static RAM MB | Tex MB | CPU % of device | Load ms | Sim ms/frame | Draw-build ms/frame | Draw calls | Stable | Verdict |\n"
	s += "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|\n"
	for r in results:
		var c: Dictionary = r["capture"]
		var m: Dictionary = r["memory"]
		var stable: bool = r["validate"] == "" and int(r["stuck_in_obstacle"]) == 0
		s += "| %s | %s | %.1f | %.1f | %.1f | %.1f%% | %.0f | %.0f | %.0f | %.0f | %.2f | %.2f | %d | %s | %s |\n" % [
			r["name"], r["profile"], float(c.get("avg_fps", 0.0)), float(c.get("low1_fps", 0.0)), float(c.get("p95_ms", 0.0)),
			float(c.get("frames_over_33ms_pct", 0.0)), float(m["static_mb"]), float(m["texture_mb"]),
			float(c.get("cpu_pct_of_device", -1.0)), float(r["load_ms"]), float(r["avg_sim_ms_per_frame"]), float(r["avg_draw_build_ms_per_frame"]), int(m["draw_calls"]), "yes" if stable else "NO", verdict(float(c.get("avg_fps", 0.0)), float(c.get("low1_fps", 0.0)))]
	return s
