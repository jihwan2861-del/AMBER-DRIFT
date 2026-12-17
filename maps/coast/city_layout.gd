extends RefCounted
## M03 flight plan in the same X/Z coordinates as the briefing relief.
const Coast := preload("res://maps/coast/coast_layout.gd")
const CENTER := Coast.TOWN
const ENTRY := CENTER+Vector2(0,1000)
const BOSS_TIME := 150.0 # seconds before the flagship slips away
const ORBIT := 270.0
const ALTITUDE := 2000.0
