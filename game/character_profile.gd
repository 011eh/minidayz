class_name CharacterProfile
extends Resource

const WHITE_ID := 1
const LAST_ID := 15
const PROFILE_NAMES := ["white", "yellow", "black", "redneck", "doc", "boxer", "maniac", "biker", "bandit",
	"hanzo", "survivalist", "veteran", "kate", "jasmine", "aika"]

@export var character_id := WHITE_ID
@export var display_name := "White"
@export var skin: Texture2D
@export var starting_items: Array[CharacterStartingItem] = []
@export var perks: Array[StringName] = []

static func for_id(id: int) -> CharacterProfile:
	if id < WHITE_ID or id > LAST_ID:
		return null
	return load("res://game/characters/%s.tres" % PROFILE_NAMES[id - WHITE_ID]) as CharacterProfile

func create_items() -> Array[Item]:
	var result: Array[Item] = []
	for entry in starting_items:
		if entry == null:
			return []
		var item := entry.create_item()
		if item == null:
			return []
		result.append(item)
	return result
