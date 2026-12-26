class_name Background
## Loads scenes while the game goes on: ask for one early, and fetch it when you need it.
## (In the first moments after the game starts, Godot 4.8 gets stuck for good if anything is
## loaded like this, for instance when you run a room from the editor. So then it isn't.)

const STARTED := 5  # frames


static func ask_for(path: String) -> void:
	if Engine.get_process_frames() >= STARTED:
		ResourceLoader.load_threaded_request(path)


## Not asked for counts as ready: then fetching it loads it right there.
static func is_ready(path: String) -> bool:
	return ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS


## Waits for it if it isn't ready yet.
static func fetch(path: String) -> Resource:
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return load(path)
	return ResourceLoader.load_threaded_get(path)
