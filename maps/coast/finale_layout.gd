extends RefCounted
## M05 approach and initial contact. The relief and the sortie share X/Z.
const Coast := preload("res://maps/coast/coast_layout.gd")
const CLOUD_LINE := 1925.0
const RUN := 265.0
const ENTRY := Coast.STORY_ENTRY+Vector2(0,RUN)
const START_HEIGHT := CLOUD_LINE-50.0
const ALTITUDE := CLOUD_LINE+75.0
const START_AHEAD := 140.0
const CONTACT := Coast.STORY_ENTRY+Vector2.UP*START_AHEAD
