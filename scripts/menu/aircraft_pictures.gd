class_name AircraftPictures
extends RefCounted
## Small pictures of the aircraft for the menus, made from the game's own models by
## tools/aircraft_pictures.gd. Run that again for a new or changed aircraft.

const DIR := "res://assets/ui/aircraft/"


## Null when nobody has made one yet: the menus draw an icon then.
static func of(id: String) -> Texture2D:
	var path := DIR + id + ".webp"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null
