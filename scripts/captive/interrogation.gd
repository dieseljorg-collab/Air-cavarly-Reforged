class_name Interrogation
extends RefCounted
## The rules of the questioning, without scene nodes (ports to Unity as a plain class). The map from the cockpit has
## given the enemy the positions already. Then three questions; to each the prisoner tells the truth, lies, or says
## nothing. Saying nothing costs nerve, and with no nerve left the next silence breaks. A lie may be believed; when it
## is not, it costs nerve, he asks the same again, and no second lie is possible.

const QUESTIONS := ["tank", "air", "fly"]
const NERVE := 2
const LIE := 0.60                    # chance that he believes the first lie
const LIE_AGAIN := 0.15              # less for every lie before
const LIE_PHOTOS := 0.25             # and less when they have photographs of the positions

var photos := false
var nerve := NERVE
var index := 0                       # of the question now asked
var can_lie := true
var lies := 0
## What they know at the end: question -> true.
var told := {}
var fooled := {}


func question() -> String:
	return QUESTIONS[index] if index < QUESTIONS.size() else ""


func over() -> bool:
	return index >= QUESTIONS.size()


func lie_chance() -> float:
	return maxf(LIE - LIE_AGAIN * lies - (LIE_PHOTOS if photos else 0.0), 0.1)


## how: "truth", "lie" or "silent"; roll: 0..1, chance for a lie. What came of it: "told", "believed", "caught",
## "held" or "broke". After "caught" the same question comes again.
func answer(how: String, roll: float) -> String:
	var q := question()
	if q == "":
		return ""
	var out := "told"
	match how:
		"lie":
			if not can_lie:
				return ""
			var good := roll < lie_chance()
			lies += 1
			if not good:
				can_lie = false
				nerve = maxi(nerve - 1, 0)
				return "caught"
			fooled[q] = true
			out = "believed"
		"silent":
			if nerve > 0:
				nerve -= 1
				out = "held"
			else:
				told[q] = true
				out = "broke"
		_:
			told[q] = true
	can_lie = true
	index += 1
	return out


## The whole of it for whoever plans the next attack: {positions, tank, air, fly} -> bool.
func knowledge() -> Dictionary:
	return {"positions": true, "tank": told.has("tank"), "air": told.has("air"), "fly": told.has("fly")}
