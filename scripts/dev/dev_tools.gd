extends Node
## Developer helpers driven by user command-line arguments (the ones after `--`):
##   --screenshot=<path>   save a PNG of the window after a short warm-up, then quit.

const WARMUP_FRAMES := 30


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_take_screenshot(arg.trim_prefix("--screenshot="))


func _take_screenshot(path: String) -> void:
	for _frame in WARMUP_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(path)
	if err == OK:
		print("Screenshot saved: ", path)
	else:
		push_error("Screenshot failed (%s): %s" % [error_string(err), path])
	get_tree().quit(0 if err == OK else 1)
