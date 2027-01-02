class_name TouchControls
extends Control
## On-screen controls for Android, fully multi-touch. Everything is drawn here, so a thumb can
## hold a stick while another taps a button.
##
## Top right: CAMERA (cycles views), GUNNER (pilot -> left gun -> right gun) and MENU, which
## opens the helicopter functions panel down the right side, in tabs: FLIGHT (engine, hover,
## assist, tilt, gear, fuel, FIRE EXT), DOORS, CREW (troops, gunners, wingmen, swap), LIGHTS and
## GAME (replay, reset). On/off functions show a lamp; ones with a value show it under the name.
## During an engine fire MENU, the FLIGHT tab and FIRE EXT flash red (ENGINE on the Huey, which
## can only shut down), and MENU opens straight on that tab. Drag anywhere else to look around.
## Throttle slider (far left): collective. Put your thumb anywhere on it; it stays where you leave it.
## Pedal bar (bottom left): slide left or right to yaw; springs back to centre.
## Cyclic: tilt the phone (TILT on). Turning TILT on takes the way you are holding the phone
## right then as centre. A square indicator bottom right shows the tilt. Only when tilt is off,
## or the phone has no motion sensor, does a cyclic thumbstick appear there instead.
## At a door gun, a round AIM stick takes that place (with the round FIRE button above it).
## The pilot's weapons: one round FIRE button just left of the tilt indicator, under the right thumb,
## named after the weapon it fires, and with more than one weapon a smaller WEAPON button beside it: tap
## for the next one, hold for the list of all. Flying only (not at a door gun, hidden while the menu is open).
## Hold FIRE to ripple rockets or keep the gun firing, tap for one pair.
## Helicopters and aeroplanes have their own layout (`craft`), and the player can move, resize and hide
## the buttons (HudLayout, LayoutEditor). In a full cockpit what has a switch there is not in the MENU (`in_pit`).
## TILT SETUP in the menu opens a panel for sensitivity, dead zone, response curve, smoothing,
## inverting, gyro steering and vibration; the choices are saved on the phone. Close to the ground a hover box shows the drift
## and the radar altitude.

signal action(id: String)
## TILT SETUP was closed with DONE (the settings are saved by then).
signal setup_closed

## The always-visible buttons, top right, left to right.
const TOP_BUTTONS := [
	["view", "CAMERA"],
	["gunner", "GUNNER"],
	["sight", "SIGHT"],
	["menu", "MENU"],
]
## The menu's tabs, left to right: id, label. A tab with nothing to show on this aircraft is left out.
const MENU_TABS := [
	["fly", "FLIGHT"],
	["doors", "DOORS"],
	["crew", "CREW"],
	["sensors", "SENSORS"],
	["lights", "LIGHTS"],
	["game", "GAME"],
]
## The helicopter functions in the side menu: id, label, tab. Two columns per tab, in this order.
const MENU_ITEMS := [
	["engine", "ENGINE", "fly"],
	["hover", "AUTO HOVER", "fly"],
	["assist", "ASSIST: ON", "fly"],
	["tilt", "TILT", "fly"],
	["gear", "GEAR: DOWN", "fly"],
	["flaps", "FLAPS: UP", "fly"],
	["air_brake", "SPEED BRAKES: IN", "fly"],
	["drag_chute", "DRAG CHUTE: PACKED", "fly"],
	["fuel_load", "FUEL LOAD 100%", "fly"],
	["fire_ext", "FIRE EXT", "fly"],
	["tilt_setup", "TILT SETUP", "fly"],
	["fine_aim", "FINE AIM", "fly"],
	["g_effects", "G EFFECTS: ON", "fly"],
	["door_cockpit_l", "COCKPIT L", "doors"],
	["door_cockpit_r", "COCKPIT R", "doors"],
	["door_cabin_l", "CABIN L", "doors"],
	["door_cabin_r", "CABIN R", "doors"],
	["door_rear", "REAR DOORS", "doors"],
	["doors_all", "ALL DOORS", "doors"],
	["hoist", "HOIST", "doors"],
	["defense_map", "MAP AND ORDERS", "crew"],
	["team", "TAKE ALONG: NOBODY", "crew"],
	["drop", "DROP TROOPS", "crew"],
	["crew", "GUNNERS: FREE", "crew"],
	["roster", "MY CREW", "crew"],
	["wingmen", "WINGMEN", "crew"],
	["hangar", "SWAP AIRCRAFT", "crew"],
	["troops", "REQUEST TROOPS", "crew"],
	["seat", "FLY MY OWN", "crew"],
	["marine", "PLAY AS MARINE", "crew"],
	["walk", "GET OUT ON FOOT", "crew"],
	["jump", "PLAY AS PARATROOPER", "crew"],
	["tank", "DRIVE THE ABRAMS", "crew"],
	["drill", "VEHICLE DRILL", "crew"],
	["sling", "SLING LOAD: NONE", "crew"],
	["cargo", "CARGO: NONE", "crew"],
	["dropzone", "DROP ZONE: NONE", "crew"],
	["airlift", "CALL C-130", "crew"],
	["soviet_lift", "WATCH THE MI-6", "crew"],
	["air_strike", "SOVIET AIR STRIKE", "crew"],
	["nato_strike", "NATO AIR STRIKE", "crew"],
	["air_combat", "AIR COMBAT", "crew"],
	["radar_drill", "RADAR PRACTICE", "crew"],
	["station", "GUNNER SIGHT", "sensors"],
	["flir", "FLIR", "sensors"],
	["fcr", "FCR RADAR", "sensors"],
	["display_zoom", "DISPLAY ZOOM", "sensors"],
	["flares_auto", "FLARES: AUTO", "sensors"],
	["jam_auto", "JAMMER: AUTO", "sensors"],
	["ir_jam", "INFRARED JAMMER", "sensors"],
	["voice", "VOICE WARNINGS: ON", "sensors"],
	["lights", "NAV LIGHTS", "lights"],
	["landing_light", "LANDING LT", "lights"],
	["nvg", "NVG", "lights"],
	["illum", "ILLUM FLARE", "lights"],
	["practice", "PRACTICE ENEMIES", "game"],
	["replay", "REPLAY", "game"],
	["reset", "RESET", "game"],
]
## Menu items that switch something on and off: they show an ON/OFF lamp (from `lit`).
## (GEAR, GUNNERS and ASSIST show their state as a value instead: "GEAR: DOWN", "GUNNERS: HOLD",
## "ASSIST: AGILE".)
const TOGGLES := {"engine": true, "hover": true, "tilt": true, "fine_aim": true,
	"door_cockpit_l": true, "door_cockpit_r": true, "door_cabin_l": true, "door_cabin_r": true,
	"door_rear": true, "hoist": true, "lights": true, "landing_light": true, "nvg": true,
	"station": true, "ir_jam": true, "flir": true, "fcr": true, "display_zoom": true}
## A line under a function's name saying what it does (shown when the buttons are tall enough).
const MENU_HINTS := {
	"engine": "start / shut down", "hover": "hold height and spot", "tilt": "fly by tilting the phone",
	"fire_ext": "pull the fire handle", "tilt_setup": "sensitivity, curve, centre", "fine_aim": "FIRE steadies the nose",
	"flaps": "half to take off, full to land", "air_brake": "slow down, dive steeply", "drag_chute": "stops you on the runway",
	"doors_all": "open / close every door", "hoist": "rescue winch", "drop": "squad out at the LZ", "defense_map": "send help to a position", "team": "they get out where you land",
	"roster": "who flies with you", "hangar": "at the base", "troops": "at the base", "seat": "co-op, land first", "marine": "AI crew flies, you ride in back", "walk": "walk, take a vehicle", "jump": "a C-130 takes you up", "tank": "M1A1 at the base", "drill": "they drive and fire", "sling": "what to lift next", "cargo": "what goes in the hold", "dropzone": "yellow smoke marks it", "airlift": "cargo to the drop zone", "soviet_lift": "from the ground: a camera on it", "air_strike": "they practise on the range", "nato_strike": "they practise on the range", "air_combat": "F-15s against MiG-29s", "station": "gunner's seat and screen",
	"flir": "thermal picture, white hot", "fcr": "radar boxes the targets", "display_zoom": "your eye up to the screen",
	"landing_light": "searchlight ahead", "nvg": "night vision goggles", "illum": "parachute flare",
	"flares_auto": "missile warner throws flares", "jam_auto": "against gun radars", "ir_jam": "misleads heat seekers", "voice": "the cockpit speaks up", "g_effects": "hard turns can black you out", "radar_drill": "Shilkas track you, no live fire", "practice": "pick who you fight", "replay": "watch the last minute", "reset": "back to the base",
}
## The tilt setup panel's buttons: id, label. Handled here, not sent to the helicopter.
const CAL_ITEMS := [
	["cal_sens_down", "-"], ["cal_sens_up", "+"],
	["cal_dead_down", "-"], ["cal_dead_up", "+"],
	["cal_curve_down", "-"], ["cal_curve_up", "+"],
	["cal_smooth_down", "-"], ["cal_smooth_up", "+"],
	["cal_inv_pitch", "INVERT PITCH"], ["cal_inv_roll", "INVERT ROLL"],
	["cal_gyro", "GYRO STEERING"], ["cal_haptics", "VIBRATION"],
	["cal_centre", "CENTRE NOW"], ["cal_done", "DONE"],
]
const SETTINGS_PATH := "user://controls.cfg"
## Tilt RESPONSE choices: how soft the stick is round the centre (share of the squared term).
## 0 = straight line; the old fixed curve was 0.65 (SOFT), still the default.
const CURVES := [[0.0, "LINEAR"], [0.35, "MEDIUM"], [0.65, "SOFT"], [0.85, "EXTRA SOFT"]]
## Tilt SMOOTHING choices: how fast the stick follows the phone (1/s, without / with the gyro).
## Less smoothing = quicker but shakier; more = steadier but a little lag.
const SMOOTHING := [[22.0, 50.0, "LOW"], [12.0, 30.0, "MEDIUM"], [6.0, 14.0, "HIGH"]]
## The pedal bar is soft round the centre too, for holding a heading in the hover.
const PEDAL_CURVE := 0.5

# Outputs, read every frame by the helicopter and the camera.
## What the lever and the pedal bar are called in this aircraft.
var lever_name := "COLL"
var pedal_name := "PEDALS"
var collective := 0.0
var pedals := 0.0
var cyclic := Vector2.ZERO
var look_delta := Vector2.ZERO

# Tilt steering.
var tilt_enabled := true
var tilt_max_deg := 25.0          # phone tilt for full cyclic
var tilt_deadzone_deg := 2.5
var tilt_pitch_sign := 1.0        # flip if tilting the top of the phone away pitches the nose up
var tilt_roll_sign := 1.0         # flip if tilting right rolls left
var tilt_curve := 2               # index into CURVES
var tilt_smoothing := 1           # index into SMOOTHING
var tilt := Vector2.ZERO          # current tilt input, same axes as cyclic
var tilt_available := false       # a motion sensor has reported
var _tilt_ref := Vector3.ZERO
var _tilt_calibrate := true
var _roll_axis := 0               # which device axis runs across the screen (picked at calibration)
## Blend the gyroscope in: the gravity sensor alone lags a little; the gyro reacts at once.
var gyro_enabled := true
var gyro_available := false
var _g_est := Vector3.ZERO
var _g_prev := Vector3.ZERO
var _gyro_err := [0.002, 0.0]    # running error for gyro sign +1 / -1 (Godot flips some axes on Android)
## The helicopter's ASSIST mode, "on" / "agile" / "off": kept here so it is saved with the rest.
var assist_mode := "on"
## Phone vibration on touchdowns, gunfire, hits (read by Haptics).
var haptics_enabled := true
var calib_open := false
## Only the tilt setup panel, for the main menu: no flight controls drawn or touchable.
var setup_only := false
## Close to the ground (set by the helicopter, empty to hide): alt_ft, drift (Vector2 m/s,
## x right, y forward), vs_fpm, hover (auto hover on).
var landing_aid := {}
## After a crash (set by the helicopter, empty to hide): title, text, continue (the aircraft can
## still fly, so KEEP FLYING is offered next to OK).
var crash_dialog := {}
## Bailed out after a crash (EvadeDirector): DownedMarine and MarineControls take over; only the radio messages are
## drawn here, and every touch that reaches us looks around.
var on_foot := false

## At a door gun (set by GunControls): the right stick aims the gun, and tilt stops flying.
var gunner_mode := false
## True while looking through the gunner sight camera (also sets gunner_mode: the AI pilot flies).
var sight_mode := false
## In the sight: darken everything outside a round view (full-screen sight). Off where the
## picture is on the gunner's screen in the cockpit (SightControls sets it).
var sight_mask := true
var aim_stick := Vector2.ZERO     # x right, y up, -1..1
## Co-op: another player flies and we ride as the gunner. No flight controls, and only these in the menu.
var crew_seat := false
const CREW_SEAT_ITEMS := ["seat", "station", "flir", "fcr", "display_zoom", "nvg"]

## Rocket fire button (set by the helicopter): shown when the aircraft has pods.
var rockets_fitted := false
var rockets_left := 0
## True while a finger holds the rocket fire button (the helicopter fires pairs while it is).
var rocket_trigger := false
var _rocket_touch := -1
## The pilot's other weapons and the round buttons beside them: id -> {"label", "count", "hue"}; where each
## one is: HudLayout. A press emits action(id); weapon_trigger[id] stays true while held.
var weapon_buttons := {}
## Those that share the one FIRE button, in the order WEAPON goes through them.
const ARMS := ["rockets", "cannon", "missile", "bomb"]
## A jet's own list (JetWeapons), [id, name, left] each, and the one picked: then FIRE is "jet_fire".
var jet_arms: Array = []
var jet_arm := ""
## The weapon FIRE has on a helicopter; "" = the first it carries.
var arm := ""
var arms_open := false             # the list WEAPON shows while held
const HOLD_LIST := 0.35            # s on WEAPON until the list opens
var _arms_touch := -1
var _arms_t := 0.0
var _arms_over := ""               # the line under the finger that holds the list open
## "heli" or "jet": whose layout the screen has (HudLayout.PAGES).
var craft := "heli"
## What the full cockpit in front of you has a working switch for: these buttons go meanwhile (FullPit).
var in_pit := {}
var weapon_trigger := {}
var _weapon_touch := {}      # id -> touch index
## The guided missile's sight in screen pixels; Vector2.INF = not shown.
var missile_sight := Vector2.INF
## The rocket cursor in the pilot's helmet display (ihadss or topowl), where a pair fired now would
## burst, and the slant range to it in metres (-1 = they don't come down: aiming too high).
var helmet_mark := Vector2.INF
var helmet_style := ""
var helmet_range := -1.0
## Fine aim: while a pilot weapon's fire button is held, the nose holds where it was and further
## tilt moves it only FINE_AIM_GAIN as much, so small corrections walk the nose onto a target.
## On release it blends back to normal tilt over FINE_AIM_BLEND seconds. MENU > FINE AIM.
const FINE_AIM_GAIN := 0.4
const FINE_AIM_BLEND := 0.35
var fine_aim_enabled := true
var fine_aim_active := false
var _fine_hold := Vector2.ZERO
var _fine_blend := 0.0

## Which buttons show as lit: id -> bool. Set by the helicopter.
var lit := {}
## Button labels that change with state, id -> text (CAMERA: CHASE, GUNNER: LEFT...).
var labels := {}
## Button ids to leave out (GUNNER when the model has no door guns).
## SWAP AIRCRAFT and REQUEST TROOPS show only while landed at the base; the night items only at dusk and night.
var hidden_buttons := {"flaps": true, "air_brake": true, "drag_chute": true, "defense_map": true, "team": true, "hangar": true, "troops": true, "seat": true, "marine": true, "walk": true, "jump": true, "tank": true, "drill": true, "sling": true, "cargo": true, "dropzone": true, "airlift": true, "soviet_lift": true, "air_strike": true, "nato_strike": true, "air_combat": true, "radar_drill": true, "practice": true, "nvg": true, "landing_light": true, "illum": true}
## Buttons flashing red for attention (MENU and FIRE EXT during an engine fire): id -> true.
var alert := {}
var _blink := 0.0
var menu_open := false
## The menu's header: the aircraft's name and a status line (the helicopter sets them).
var menu_title := ""
var menu_status := ""
## The menu tab showing (a MENU_TABS id). Opening the menu during an alert jumps to its tab.
var menu_tab := "fly"
## Lines of HUD text shown along the bottom centre. Set by the helicopter.
var hud_lines: PackedStringArray = []
var message := ""
var _message_time := 0.0

var _slider_touch := -1
var _pedal_touch := -1
var _right_touch := -1
var _look_touches := {}            # index -> last position
## A full cockpit under the fingers (PitTouch): asked about a touch nothing else on the screen took.
var pit: Object
var _pinch := 1.0                  # how two looking fingers spread since it was last taken
var _pressed_button := {}          # touch index -> button id
var _font: Font


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MenuCanvas.ui_font()
	load_settings()


func load_settings(path: String = SETTINGS_PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	tilt_max_deg = clampf(cfg.get_value("tilt", "max_deg", tilt_max_deg), 10.0, 45.0)
	tilt_deadzone_deg = clampf(cfg.get_value("tilt", "deadzone_deg", tilt_deadzone_deg), 0.0, 8.0)
	tilt_pitch_sign = 1.0 if cfg.get_value("tilt", "pitch_sign", 1.0) >= 0.0 else -1.0
	tilt_roll_sign = 1.0 if cfg.get_value("tilt", "roll_sign", 1.0) >= 0.0 else -1.0
	gyro_enabled = cfg.get_value("tilt", "gyro", gyro_enabled)
	fine_aim_enabled = cfg.get_value("tilt", "fine_aim", fine_aim_enabled)
	tilt_curve = clampi(int(cfg.get_value("tilt", "curve", tilt_curve)), 0, CURVES.size() - 1)
	tilt_smoothing = clampi(int(cfg.get_value("tilt", "smoothing", tilt_smoothing)), 0, SMOOTHING.size() - 1)
	haptics_enabled = cfg.get_value("feel", "haptics", haptics_enabled)
	var am := str(cfg.get_value("flight", "assist", assist_mode))
	assist_mode = am if am in ["on", "agile", "off"] else "on"


func save_settings(path: String = SETTINGS_PATH) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("tilt", "max_deg", tilt_max_deg)
	cfg.set_value("tilt", "deadzone_deg", tilt_deadzone_deg)
	cfg.set_value("tilt", "pitch_sign", tilt_pitch_sign)
	cfg.set_value("tilt", "roll_sign", tilt_roll_sign)
	cfg.set_value("tilt", "gyro", gyro_enabled)
	cfg.set_value("tilt", "fine_aim", fine_aim_enabled)
	cfg.set_value("tilt", "curve", tilt_curve)
	cfg.set_value("tilt", "smoothing", tilt_smoothing)
	cfg.set_value("feel", "haptics", haptics_enabled)
	cfg.set_value("flight", "assist", assist_mode)
	cfg.save(path)


## Cyclic from the phone's tilt relative to how it was held when TILT was turned on.
## x: +1 right roll (right edge down), y: +1 forward (top edge tipped away from you).
func _update_tilt(delta: float) -> void:
	if not tilt_enabled:
		tilt = Vector2.ZERO
		return
	var g := Input.get_gravity()
	if g.length() < 1.0:
		g = Input.get_accelerometer()
	if g.length() < 1.0:
		tilt = Vector2.ZERO        # no sensor (desktop), or sensors not enabled in project.godot
		return
	tilt_available = true
	g = _with_gyro(g.normalized(), Input.get_gyroscope(), delta)
	if _tilt_calibrate:
		_tilt_ref = g
		_tilt_calibrate = false
		# the axis carrying less gravity while held normally is the one across the screen
		_roll_axis = 0 if absf(g.x) <= absf(g.y) else 1
		if maxf(absf(g.x), absf(g.y)) < 0.3:
			_roll_axis = 0    # held nearly flat: no telling, so x (Godot turns the axes to the screen)
	# Pitch: the signed angle of gravity in the plane of the screen's up axis and the screen
	# normal, so tipping either way from the centre gives opposite signs, even when the phone
	# is held near upright. +pitch = top tipped away = the screen turns to face more upward.
	# Godot hands us real gravity (it flips Android's reading), so the screen faces up when
	# z < 0, always. This used to be re-learned from the sensor, which flipped the moment the
	# screen tipped past vertical toward you: from then on pulling back read as pushing, so
	# both ways pitched the same way.
	var u := 1 - _roll_axis
	var down := _ref_down_sign(u)
	var pitch := wrapf(atan2(-g.z, g[u] * down) - atan2(-_tilt_ref.z, _tilt_ref[u] * down), -PI, PI)
	var roll := asin(clampf(g[_roll_axis], -1.0, 1.0)) - asin(clampf(_tilt_ref[_roll_axis], -1.0, 1.0))
	var want := Vector2(_shape(roll) * tilt_roll_sign, _shape(pitch) * tilt_pitch_sign)
	# with the gyro the reading is already clean, so less smoothing (less lag)
	var sm: Array = SMOOTHING[tilt_smoothing]
	tilt = tilt.lerp(want, 1.0 - exp(-delta * float(sm[1] if gyro_available and gyro_enabled else sm[0])))


## Which way gravity ran along the screen's up axis when centred: -1 when the top of the
## screen was up. Held nearly flat that reading is noise, so trust the usual way up then.
func _ref_down_sign(u: int) -> float:
	if absf(_tilt_ref[u]) < 0.15:
		return -1.0
	return signf(_tilt_ref[u])


## Complementary filter: turn the last estimate of "down" by the gyro's rotation (instant), then
## pull it toward the gravity sensor (no drift): gently while turning, quickly once still. Which way the gyro axes turn differs
## between platforms, so the sign that predicts the gravity sensor best is used.
func _with_gyro(g: Vector3, w: Vector3, dt: float) -> Vector3:
	if not gyro_enabled or dt <= 0.0 or (w.length_squared() < 1e-8 and not gyro_available):
		_g_est = g
		_g_prev = g
		return g
	gyro_available = true
	if _g_est == Vector3.ZERO:
		_g_est = g
		_g_prev = g
	if w.length() > 0.3:
		for i in 2:
			var s := 1.0 if i == 0 else -1.0
			var pred := (_g_prev - s * w.cross(_g_prev) * dt).normalized()
			_gyro_err[i] = _gyro_err[i] * 0.99 + pred.distance_to(g)
	_g_prev = g
	var gs := 1.0 if _gyro_err[0] < _gyro_err[1] else -1.0
	_g_est = (_g_est - gs * w.cross(_g_est) * dt).normalized()
	# while turning, trust the gyro (the gravity sensor lags); held still, settle on the sensor
	var tau := 0.5 if w.length() > 0.2 else 0.08
	_g_est = _g_est.lerp(g, 1.0 - exp(-dt / tau)).normalized()
	return _g_est


func _shape(angle: float) -> float:
	var d := rad_to_deg(angle)
	var mag := clampf(maxf(absf(d) - tilt_deadzone_deg, 0.0) / (tilt_max_deg - tilt_deadzone_deg), 0.0, 1.0)
	return signf(d) * response(mag)


## The RESPONSE curve, 0..1 in and out: gentle near the centre for fine hover work, full
## deflection at the end.
func response(mag: float, curve: float = -1.0) -> float:
	var e: float = CURVES[tilt_curve][0] if curve < 0.0 else curve
	return (1.0 - e) * mag + e * mag * mag


## Cyclic: the phone's tilt, or the fallback stick. Nothing while at a door gun (the
## autopilot holds a level hover and the heading).
func cyclic_input() -> Vector2:
	if gunner_mode:
		return Vector2.ZERO
	return (cyclic + aim_tilt()).limit_length(1.0)


## The tilt as it steers: during fine aim, the held tilt plus a fraction of any change since.
func aim_tilt() -> Vector2:
	if _fine_blend <= 0.0:
		return tilt
	return tilt.lerp(_fine_hold + (tilt - _fine_hold) * FINE_AIM_GAIN, _fine_blend)


## True while a finger holds ROCKETS or one of the pilot's other weapon buttons.
func fire_held() -> bool:
	if rocket_trigger:
		return true
	for wid: String in weapon_trigger:
		if weapon_trigger[wid]:
			return true
	return false


func _update_fine_aim(delta: float) -> void:
	var want := fine_aim_enabled and tilt_enabled and not gunner_mode and fire_held()
	if want and not fine_aim_active:
		_fine_hold = aim_tilt()     # hold the nose where it is now (no jump if still blending out)
		_fine_blend = 1.0
	fine_aim_active = want
	if not want:
		_fine_blend = maxf(_fine_blend - delta / FINE_AIM_BLEND, 0.0)


## The round thumbstick bottom right: the gun aim stick at a door gun, or the cyclic stick
## when there is no tilt steering.
func stick_shown() -> bool:
	return gunner_mode or (not crew_seat and (not tilt_enabled or not tilt_available))


func set_tilt(on: bool) -> void:
	tilt_enabled = on
	_tilt_calibrate = on
	tilt = Vector2.ZERO


## Take the way the phone is held right now as centre.
func recentre() -> void:
	_tilt_calibrate = true
	_g_est = Vector3.ZERO


func open_calibration(on: bool) -> void:
	calib_open = on
	menu_open = false
	z_index = 10 if on else 0    # over the squad and gunner text while the panel is open
	if not on:
		save_settings()
		setup_closed.emit()


func _calib_action(id: String) -> void:
	match id:
		"cal_sens_down": tilt_max_deg = clampf(tilt_max_deg + 3.0, 10.0, 45.0)    # less sensitive
		"cal_sens_up": tilt_max_deg = clampf(tilt_max_deg - 3.0, 10.0, 45.0)
		"cal_dead_down": tilt_deadzone_deg = clampf(tilt_deadzone_deg - 0.5, 0.0, 8.0)
		"cal_dead_up": tilt_deadzone_deg = clampf(tilt_deadzone_deg + 0.5, 0.0, 8.0)
		"cal_curve_down": tilt_curve = maxi(tilt_curve - 1, 0)
		"cal_curve_up": tilt_curve = mini(tilt_curve + 1, CURVES.size() - 1)
		"cal_smooth_down": tilt_smoothing = maxi(tilt_smoothing - 1, 0)
		"cal_smooth_up": tilt_smoothing = mini(tilt_smoothing + 1, SMOOTHING.size() - 1)
		"cal_inv_pitch": tilt_pitch_sign = -tilt_pitch_sign
		"cal_inv_roll": tilt_roll_sign = -tilt_roll_sign
		"cal_gyro": gyro_enabled = not gyro_enabled
		"cal_haptics":
			haptics_enabled = not haptics_enabled
			if haptics_enabled:
				Haptics.buzz(250, 1.0)
		"cal_centre":
			if not tilt_enabled:
				set_tilt(true)
			recentre()
			show_message("CENTRED on how you hold the phone now", 1.5)
		"cal_done": open_calibration(false)
	tilt_deadzone_deg = minf(tilt_deadzone_deg, tilt_max_deg - 5.0)


func _calib_lit(id: String) -> bool:
	match id:
		"cal_inv_pitch": return tilt_pitch_sign < 0.0
		"cal_inv_roll": return tilt_roll_sign < 0.0
		"cal_gyro": return gyro_enabled
		"cal_haptics": return haptics_enabled
	return false


func show_message(text: String, seconds: float = 3.0) -> void:
	message = text
	_message_time = seconds


func _process(delta: float) -> void:
	_blink = fmod(_blink + delta, 0.8)
	_update_tilt(delta)
	_update_fine_aim(delta)
	if arms_open and not weapon_button_shown("weapon"):
		arms_open = false
	if _arms_touch != -1 and not weapon_button_shown("weapon"):
		_arms_touch = -1
	if _arms_touch != -1 and not arms_open:
		_arms_t += delta
		if _arms_t >= HOLD_LIST:
			arms_open = true
			if haptics_enabled: Haptics.buzz(20, 0.4)
	# a Control under a CanvasLayer has no parent Control to size it, so fill the screen here
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0.0:
			message = ""
	# text and outlines are the dearest part of the screen: 30 times a second is plenty, unless
	# a finger is on a control
	_redraw_t -= delta
	if _redraw_t <= 0.0 or _touched():
		_redraw_t = REDRAW_EVERY
		queue_redraw()


const REDRAW_EVERY := 1.0 / 31.0
var _redraw_t := 0.0


func _touched() -> bool:
	return _slider_touch != -1 or _pedal_touch != -1 or _right_touch != -1 or _arms_touch != -1 or not _pressed_button.is_empty()


# --- layout ------------------------------------------------------------------------------
func _place(id: String) -> Rect2:
	return HudLayout.place(craft, id, size, hidden_buttons)

func _off(id: String) -> bool:
	return HudLayout.hidden(craft, id)

func _stick() -> Rect2:
	return HudLayout.place("gun", "aim", size) if gunner_mode else _place("tilt")

func _stick_radius() -> float:
	return _stick().size.x * 0.5

## The collective slider's track, as a rect. 0 % at the bottom, 100 % at the top.
func _slider_rect() -> Rect2:
	return _place("power")

## The pedal bar: centre and half-length.
func _pedal_center() -> Vector2:
	return _place("pedals").get_center()

func _pedal_half() -> float:
	return _place("pedals").size.x * 0.5

func _right_center() -> Vector2:
	return _stick().get_center()

## The round FIRE button: left of the tilt indicator (or cyclic stick), right thumb.
func rocket_center() -> Vector2:
	return weapon_center("rockets")

func rocket_radius() -> float:
	return weapon_radius("rockets")

func _flying_buttons() -> bool:
	return not gunner_mode and not menu_open and not calib_open and crash_dialog.is_empty() and not setup_only

## The weapons FIRE can have, [id, name, left] each.
func arms() -> Array:
	if not jet_arms.is_empty():
		return jet_arms
	var out := []
	for id: String in ARMS:
		if id == "rockets":
			if rockets_fitted: out.append([id, "ROCKETS", rockets_left])
		elif weapon_buttons.has(id):
			out.append([id, weapon_buttons[id].get("label", id.to_upper()), weapon_buttons[id].get("count", 0)])
	return out

func arm_now() -> String:
	if not jet_arms.is_empty():
		return jet_arm
	var all := arms()
	for a: Array in all:
		if a[0] == arm: return arm
	return all[0][0] if not all.is_empty() else ""

## Another weapon for FIRE. What was firing stops.
func pick_arm(id: String) -> void:
	if not jet_arms.is_empty():
		action.emit("pick_" + id)
		return
	if id != arm_now():
		_rocket_touch = -1
		rocket_trigger = false
		for w: String in ARMS:
			_weapon_touch.erase(w)
			weapon_trigger.erase(w)
	arm = id

func next_arm() -> void:
	if not jet_arms.is_empty():
		action.emit("jet_weapon")
		return
	var all := arms()
	for i in all.size():
		if all[i][0] == arm_now():
			pick_arm(all[(i + 1) % all.size()][0])
			return

func rocket_button_shown() -> bool:
	return rockets_fitted and arm_now() == "rockets" and _flying_buttons()

## The button a weapon has on the screen: they share FIRE.
func _spot(id: String) -> String:
	return "fire" if id in ARMS or id == "jet_fire" else ("cargo_drop" if id == "para_drop" else id)       # never both

func weapon_center(id: String) -> Vector2:
	return _place(_spot(id)).get_center()

func weapon_radius(id: String) -> float:
	return _place(_spot(id)).size.x * 0.5

func weapon_button_shown(id: String) -> bool:
	if not _flying_buttons() or _off(_spot(id)) or in_pit.has(id):
		return false
	if id == "weapon":
		return arms().size() > 1
	return weapon_buttons.has(id) and (id not in ARMS or arm_now() == id)

## The list of weapons, over the WEAPON button: one line each.
func _arms_rect(i: int) -> Rect2:
	var n := arms().size()
	var b := _place("weapon")
	var s := Vector2(210.0, 54.0)
	var all := Vector2(s.x, n * (s.y + 6.0) - 6.0)
	var at := Vector2(b.get_center().x - s.x * 0.5, b.position.y - all.y - 14.0)
	if at.y < 8.0:
		at = Vector2(b.position.x - s.x - 14.0, b.get_center().y - all.y * 0.5)
	at = at.clamp(Vector2(8, 8), (size - all - Vector2(8, 8)).max(Vector2(8, 8)))
	return Rect2(at + Vector2(0, i * (s.y + 6.0)), s)

func _arm_at(p: Vector2) -> String:
	var all := arms()
	for i in all.size():
		if _arms_rect(i).grow(3.0).has_point(p): return all[i][0]
	return ""

func _button_h() -> float:
	return clampf(size.y * 0.075, 40.0, 60.0)

## Every button on screen right now: [id, label, rect].
func _buttons() -> Array:
	if calib_open:
		return _calib_buttons()
	if on_foot:
		return []
	var out := []
	var h := _button_h()
	for b in TOP_BUTTONS:
		if not hidden_buttons.has(b[0]) and not _off(b[0]) and (craft != "jet" or b[0] in ["view", "menu"]):
			out.append([b[0], labels.get(b[0], b[1]), _place(b[0])])
	if not crash_dialog.is_empty():
		var cr := crash_rect()
		var by := cr.end.y - h - 14.0
		var row := [["crash_ok", "OK, RESTART"]]
		if crash_dialog.get("bail", false):
			row.push_front(["crash_bail", "BAIL OUT"])
		if crash_dialog.get("continue", false):
			row.append(["crash_continue", "KEEP FLYING"])
		if not hidden_buttons.has("replay"):
			row.append(["crash_replay", "REPLAY"])
		var bgap := 12.0
		var bw := minf(200.0, (cr.size.x - 28.0 - bgap * (row.size() - 1)) / row.size())
		var bx := cr.get_center().x - (bw * row.size() + bgap * (row.size() - 1)) * 0.5
		for i in row.size():
			out.append([row[i][0], row[i][1], Rect2(bx + i * (bw + bgap), by, bw, h)])
	if menu_open:
		out.append_array(_menu_buttons())
	return out

## The crash message, top centre, clear of the flight controls.
func crash_rect() -> Rect2:
	var w := clampf(size.x * 0.4, 460.0, 640.0)
	return Rect2((size.x - w) * 0.5, size.y * 0.14, w, clampf(size.y * 0.3, 190.0, 240.0))


## The tilt setup panel, centred.
func calib_rect() -> Rect2:
	var w := clampf(size.x * 0.56, 560.0, 900.0)
	var h := size.y * 0.86
	return Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)


## Rows inside the panel: 0 title, 1 sensitivity, 2 dead zone, 3 response, 4 smoothing,
## 5 invert, 6 gyro/vibration, 7 centre/done.
const CALIB_ROWS := 8
const CALIB_VALUE_ROWS := 4      # rows 1-4 have - / + buttons

func _calib_row(i: int) -> Rect2:
	var p := calib_rect()
	var pad := 18.0
	var rh := (p.size.y - pad * 2.0) / CALIB_ROWS
	return Rect2(p.position.x + pad, p.position.y + pad + rh * i, p.size.x * 0.62 - pad, rh)


func _calib_buttons() -> Array:
	var out := []
	var bh := minf(clampf(size.y * 0.075, 40.0, 58.0), _calib_row(1).size.y * 0.86)
	for i in CAL_ITEMS.size():
		var id: String = CAL_ITEMS[i][0]
		var r: Rect2
		if i < CALIB_VALUE_ROWS * 2:
			var row := _calib_row(1 + i / 2)
			var bw := bh * 1.3
			var x := row.end.x - bw if i % 2 == 1 else row.end.x - bw * 2.0 - row.size.x * 0.32
			r = Rect2(x, row.position.y + (row.size.y - bh) * 0.5, bw, bh)
		else:
			var row := _calib_row(1 + CALIB_VALUE_ROWS + (i - CALIB_VALUE_ROWS * 2) / 2)
			var bw := (row.size.x - 10.0) * 0.5
			r = Rect2(row.position.x + (i % 2) * (bw + 10.0), row.position.y + (row.size.y - bh) * 0.5, bw, bh)
		out.append([id, CAL_ITEMS[i][1], r])
	return out


## The open menu's area, so other controls can stay out of it.
func menu_rect() -> Rect2:
	if not menu_open:
		return Rect2()
	return _menu_panel()

func _is_menu_item(id: String) -> bool:
	for it in MENU_ITEMS:
		if it[0] == id:
			return true
	return false

## The tabs with something to show on this aircraft right now.
func menu_tabs() -> Array:
	var out := []
	for t in MENU_TABS:
		if not _tab_items(t[0]).is_empty():
			out.append(t)
	return out

func _tab_items(tab: String) -> Array:
	var out := []
	for it in MENU_ITEMS:
		if it[2] == tab and not gone(it[0]) and (not crew_seat or it[0] in CREW_SEAT_ITEMS):
			out.append(it)
	return out

## Not in the menu now: the aircraft has no such thing, or the cockpit has the switch for it.
func gone(id: String) -> bool:
	return hidden_buttons.has(id) or in_pit.has(id)

func _tab_of(id: String) -> String:
	for it in MENU_ITEMS:
		if it[0] == id:
			return it[2]
	return ""

## Shows a tab (an empty or unknown one falls back to the first that has items).
func set_menu_tab(tab: String) -> void:
	menu_tab = tab
	_fix_menu_tab()

func _fix_menu_tab() -> void:
	var tabs := menu_tabs()
	if tabs.is_empty() or tabs.any(func(t): return t[0] == menu_tab):
		return
	menu_tab = tabs[0][0]

## Opening the menu while something flashes for attention shows the tab that has it.
func _open_menu() -> void:
	menu_open = true
	for id: String in alert:
		if alert[id] and _is_menu_item(id) and not gone(id):
			menu_tab = _tab_of(id)
			break
	_fix_menu_tab()

# Menu geometry: a panel down the right side under the top row, tabs across its top, then the
# tab's functions in two columns of big buttons.
func _menu_metrics() -> Dictionary:
	var gap := 8.0
	var pw := clampf(size.x * 0.26, 340.0, 460.0)
	var tab_h := _button_h()
	var item_h := clampf(size.y * 0.088, 48.0, 76.0)
	var top := gap * 1.5 + _button_h() + 10.0
	var head_h := 34.0 if menu_title != "" else 0.0
	return {"gap": gap, "pad": 10.0, "w": pw, "x": size.x - gap - pw, "top": top, "tab_h": tab_h, "item_h": item_h, "head_h": head_h}

func _menu_panel() -> Rect2:
	var m := _menu_metrics()
	var rows := 1
	for t in menu_tabs():
		rows = maxi(rows, (_tab_items(t[0]).size() + 1) / 2)
	var h: float = m.pad * 2.0 + m.head_h + m.tab_h + 12.0 + rows * (m.item_h + m.gap) - m.gap
	return Rect2(m.x, m.top, m.w, h)

func _menu_buttons() -> Array:
	_fix_menu_tab()
	var out := []
	var m := _menu_metrics()
	var p := _menu_panel()
	var tabs := menu_tabs()
	var inner: float = p.size.x - m.pad * 2.0
	var tw: float = (inner - 4.0 * (tabs.size() - 1)) / maxf(tabs.size(), 1)
	for i in tabs.size():
		out.append(["tab_" + tabs[i][0], tabs[i][1], Rect2(p.position.x + m.pad + i * (tw + 4.0), p.position.y + m.pad + m.head_h, tw, m.tab_h)])
	var items := _tab_items(menu_tab)
	var iw: float = (inner - m.gap) * 0.5
	var y0: float = p.position.y + m.pad + m.head_h + m.tab_h + 12.0
	for i in items.size():
		var r := Rect2(p.position.x + m.pad + (i % 2) * (iw + m.gap), y0 + (i / 2) * (m.item_h + m.gap), iw, m.item_h)
		out.append([items[i][0], labels.get(items[i][0], items[i][1]), r])
	return out

# --- input -------------------------------------------------------------------------------
## The game stops (pause menu, replay, another app in front): fingers lifted meanwhile are never
## reported here, so let go of everything now.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_DISABLED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release_all()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touch_down(t.index, t.position)
		else:
			_touch_up(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_touch_move(d.index, d.position)


func _touch_down(index: int, p: Vector2) -> void:
	if setup_only and not calib_open:
		return
	if on_foot:
		_look_touches[index] = p
		return
	if arms_open:                       # the list stands open: a line picks, anywhere else shuts it
		var hit := _arm_at(p)
		arms_open = false
		if hit != "":
			pick_arm(hit)
		_pressed_button[index] = ""
		return
	for b in _buttons():
		if (b[2] as Rect2).grow(5.0).has_point(p):
			_pressed_button[index] = b[0]
			if b[0] == "menu":
				if menu_open:
					menu_open = false
				else:
					_open_menu()
			elif (b[0] as String).begins_with("tab_"):
				menu_tab = (b[0] as String).substr(4)
			elif b[0] == "tilt_setup":
				open_calibration(true)
			elif b[0] == "fine_aim":
				fine_aim_enabled = not fine_aim_enabled
				save_settings()
				show_message("FINE AIM ON: holding FIRE steadies the nose" if fine_aim_enabled else "FINE AIM OFF", 2.0)
			elif (b[0] as String).begins_with("cal_"):
				_calib_action(b[0])
			else:
				action.emit(b[0])
			return
	if calib_open:
		return    # the panel takes the whole screen's attention
	if menu_open and menu_rect().has_point(p):
		return    # a gap inside the panel
	if _rocket_touch == -1 and rocket_button_shown() and p.distance_to(rocket_center()) < rocket_radius() * 1.15:
		_rocket_touch = index
		rocket_trigger = true
		action.emit("rockets")     # one pair at once, even on a quick tap
		return
	if _arms_touch == -1 and weapon_button_shown("weapon") and p.distance_to(weapon_center("weapon")) < weapon_radius("weapon") * 1.15:
		_arms_touch = index
		_arms_t = 0.0
		_arms_over = ""
		return
	for wid: String in weapon_buttons:
		if not _weapon_touch.has(wid) and weapon_button_shown(wid) and p.distance_to(weapon_center(wid)) < weapon_radius(wid) * 1.15:
			_weapon_touch[wid] = index
			weapon_trigger[wid] = true
			action.emit(wid)
			return
	var r := _stick_radius()
	if _slider_touch == -1 and not sight_mode and not crew_seat and _slider_rect().grow_individual(30, 20, 40, 20).has_point(p):
		_slider_touch = index
		_touch_move(index, p)
		return
	var pc := _pedal_center()
	if _pedal_touch == -1 and not sight_mode and not crew_seat and not _off("pedals") and absf(p.y - pc.y) < 60.0 and absf(p.x - pc.x) < _pedal_half() + 30.0:
		_pedal_touch = index
		_touch_move(index, p)
		return
	if _right_touch == -1 and stick_shown() and p.distance_to(_right_center()) < r * 1.6:
		_right_touch = index
		_touch_move(index, p)
		return
	if pit and pit.touch_down(index, p):
		return
	_look_touches[index] = p


## The cockpit gives a finger back: it was a look round, not a switch.
func look_with(index: int, p: Vector2) -> void:
	_look_touches[index] = p


## How far two fingers moved apart since the last call: below 1 looks closer.
func take_pinch() -> float:
	var x := _pinch
	_pinch = 1.0
	return x


func _touch_move(index: int, p: Vector2) -> void:
	var r := _stick_radius()
	if index == _arms_touch:
		_arms_over = _arm_at(p) if arms_open else ""
	elif index == _slider_touch:
		var sr := _slider_rect()
		collective = clampf((sr.end.y - p.y) / sr.size.y, 0.0, 1.0)
	elif index == _pedal_touch:
		var pm := clampf((p.x - _pedal_center().x) / _pedal_half(), -1.0, 1.0)
		pedals = signf(pm) * response(absf(pm), PEDAL_CURVE)
	elif index == _right_touch:
		var v := (p - _right_center()) / r
		if v.length() > 1.0:
			v = v.normalized()
		if gunner_mode:
			aim_stick = Vector2(v.x, -v.y)
		else:
			# the fallback cyclic stick gets the same RESPONSE curve as the tilt
			cyclic = Vector2(signf(v.x) * response(absf(v.x)), -signf(v.y) * response(absf(v.y)))
	elif _look_touches.has(index):
		var by: Vector2 = p - (_look_touches[index] as Vector2)
		if _look_touches.size() == 2 and pit:
			var other: Vector2 = _look_touches.values()[0 if _look_touches.keys()[1] == index else 1]
			var gap := other.distance_to(p)
			if gap > 20.0:
				_pinch *= clampf(other.distance_to(_look_touches[index]) / gap, 0.5, 2.0)
			by *= 0.5
		look_delta += by
		_look_touches[index] = p
	elif pit:
		pit.touch_move(index, p)


func _touch_up(index: int) -> void:
	if index == _arms_touch:
		_arms_touch = -1
		if not arms_open:
			next_arm()                  # a tap
		elif _arms_over != "":
			pick_arm(_arms_over)        # slid onto a line and let go; else the list stays for a tap
			arms_open = false
		_arms_over = ""
		return
	for wid: String in _weapon_touch.keys():
		if _weapon_touch[wid] == index:
			_weapon_touch.erase(wid)
			weapon_trigger[wid] = false
			return
	if index == _rocket_touch:
		_rocket_touch = -1
		rocket_trigger = false
	elif index == _slider_touch:
		_slider_touch = -1
	elif index == _pedal_touch:
		_pedal_touch = -1
		pedals = 0.0
	elif index == _right_touch:
		_right_touch = -1
		cyclic = Vector2.ZERO
		aim_stick = Vector2.ZERO
	if pit:
		pit.touch_up(index)
	_look_touches.erase(index)
	_pressed_button.erase(index)


## Every finger off: sticks and pedals centred, triggers let go (the collective stays where it is).
func release_all() -> void:
	for wid: String in _weapon_touch:
		weapon_trigger[wid] = false
	_weapon_touch.clear()
	_arms_touch = -1
	arms_open = false
	_rocket_touch = -1
	rocket_trigger = false
	_slider_touch = -1
	if _pedal_touch != -1:
		_pedal_touch = -1
		pedals = 0.0
	if _right_touch != -1:
		_right_touch = -1
		cyclic = Vector2.ZERO
		aim_stick = Vector2.ZERO
	_look_touches.clear()
	_pressed_button.clear()
	if pit:
		pit.release_all()


func take_look_delta() -> Vector2:
	var d := look_delta
	look_delta = Vector2.ZERO
	return d


func is_looking() -> bool:
	return not _look_touches.is_empty()


# --- drawing -----------------------------------------------------------------------------
func _draw() -> void:
	if setup_only:
		if calib_open:
			_draw_calib_panel()
			_draw_buttons()
			_draw_message()
		return
	if on_foot:
		_draw_message()
		return
	var r := _stick_radius()
	var ring := Color(1, 1, 1, 0.35)
	var fill := Color(0, 0, 0, 0.25)
	var knob := Color(1, 1, 1, 0.7)
	if sight_mode:
		if sight_mask:
			_draw_sight_mask()
	elif not crew_seat:
		_draw_flight_levers(ring, fill, knob)
	_draw_stick_and_weapons(r, ring, fill, knob)


## In the gunner sight: everything outside the round view dark, under the buttons and text.
func _draw_sight_mask() -> void:
	var c := size * 0.5
	var rad := size.y * 0.47
	var w := size.length()
	draw_arc(c, rad + w * 0.5, 0, TAU, 72, Color(0.02, 0.03, 0.02, 0.9), w)
	draw_arc(c, rad, 0, TAU, 96, Color(0, 0, 0, 1.0), 5.0)


func _draw_flight_levers(ring: Color, fill: Color, knob: Color) -> void:
	# throttle (collective) slider
	var sr := _slider_rect()
	_box(sr.grow(3.0), Color(0.05, 0.065, 0.065, 0.5), Color(1, 1, 1, 0.4), 2, 12)
	var fill_h := sr.size.y * collective
	if fill_h > 2.0:
		_box(Rect2(sr.position.x, sr.end.y - fill_h, sr.size.x, fill_h), Color(0.98, 0.72, 0.24, 0.5), Color(0, 0, 0, 0), 0, 9)
	for k in range(1, 10):
		var ty := sr.end.y - sr.size.y * k / 10.0
		var tick := 0.45 if k == 5 else 0.25
		draw_line(Vector2(sr.position.x, ty), Vector2(sr.position.x + sr.size.x * tick, ty), ring, 2.0)
	var thumb_y := sr.end.y - fill_h
	var thumb := Rect2(sr.position.x - 8.0, thumb_y - 14.0, sr.size.x + 16.0, 28.0)
	_box(thumb, Color(1, 1, 1, 0.95) if _slider_touch != -1 else Color(0.93, 0.93, 0.9, 0.8), Color(0, 0, 0, 0.5), 2, 9)
	for k in 3:      # grip lines
		var gy := thumb_y - 5.0 + k * 5.0
		draw_line(Vector2(thumb.get_center().x - 12.0, gy), Vector2(thumb.get_center().x + 12.0, gy), Color(0, 0, 0, 0.4), 2.0)
	_text(Vector2(sr.position.x - 4.0, sr.position.y - 14.0), "%s  %d%%" % [lever_name, int(collective * 100.0)], 19)

	# pedal bar
	if _off("pedals"):
		return
	var pc := _pedal_center()
	var ph := _pedal_half()
	_box(Rect2(pc.x - ph, pc.y - 14.0, ph * 2.0, 28.0), Color(0.05, 0.065, 0.065, 0.5), Color(1, 1, 1, 0.4), 2, 14)
	draw_line(pc + Vector2(0, -18), pc + Vector2(0, 18), ring, 2.0)
	for s: float in [-1.0, 1.0]:      # which way it turns the nose
		var tip := pc + Vector2(s * (ph - 14.0), 0)
		draw_polyline(PackedVector2Array([tip + Vector2(-s * 6.0, -7.0), tip, tip + Vector2(-s * 6.0, 7.0)]), Color(1, 1, 1, 0.55), 3.0, true)
	_box(Rect2(pc + Vector2(pedals * ph - 14.0, -21.0), Vector2(28.0, 42.0)), Color(0.93, 0.93, 0.9, 0.8), Color(0, 0, 0, 0.5), 2, 9)
	_text(pc + Vector2(-ph, -24.0), pedal_name, 17)


func _draw_stick_and_weapons(r: float, ring: Color, fill: Color, knob: Color) -> void:
	# bottom right: round stick (gun aim, or cyclic without tilt), else the square tilt indicator
	var rc := _right_center()
	if stick_shown():
		draw_circle(rc, r, fill)
		draw_arc(rc, r, 0, TAU, 48, ring, 2.0)
		var sv := aim_stick if gunner_mode else cyclic_input()
		draw_circle(rc + Vector2(sv.x, -sv.y) * r, r * 0.32, knob)
		_text(rc + Vector2(-r, r + 22), "AIM" if gunner_mode else ("YOKE" if lever_name == "POWER" else "CYCLIC"), 19)
	elif not crew_seat and not _off("tilt"):
		var half := r * 0.7
		var box := Rect2(rc - Vector2(half, half), Vector2(half, half) * 2.0)
		draw_rect(box, fill, true)
		draw_rect(box, ring, false, 2.0)
		draw_line(rc - Vector2(half, 0), rc + Vector2(half, 0), Color(ring, 0.2), 1.0)
		draw_line(rc - Vector2(0, half), rc + Vector2(0, half), Color(ring, 0.2), 1.0)
		var at := aim_tilt()
		var tp := rc + Vector2(at.x, -at.y) * half
		draw_rect(Rect2(tp - Vector2(9, 9), Vector2(18, 18)), knob, true)
		if fine_aim_active:
			draw_rect(Rect2(tp - Vector2(15, 15), Vector2(30, 30)), Color(0.55, 1.0, 0.45, 0.9), false, 2.0)
			_text(box.position + Vector2(0, box.size.y + 22), "FINE AIM", 19, Color(0.55, 1.0, 0.45))
		else:
			_text(box.position + Vector2(0, box.size.y + 22), "TILT", 19)

	if rocket_button_shown():
		_draw_rocket_button()
	elif _rocket_touch != -1:
		_rocket_touch = -1          # hidden under a finger (menu, gunner): stop firing
		rocket_trigger = false
	for wid: String in weapon_buttons:
		if weapon_button_shown(wid):
			_draw_weapon_button(wid)
		elif _weapon_touch.has(wid):
			_weapon_touch.erase(wid)
			weapon_trigger[wid] = false
	if weapon_button_shown("weapon"):
		_draw_round(weapon_center("weapon"), "WEAPON", -1, Color(1.0, 0.72, 0.2), _arms_touch != -1, arms_open, weapon_radius("weapon"))
	if not gunner_mode and not calib_open and crash_dialog.is_empty():
		_draw_sights()

	if not landing_aid.is_empty() and not calib_open and not sight_mode:
		_draw_landing_aid()
	_draw_rest()
	if arms_open:
		_draw_arms()


## The list of weapons: the picked one amber, how much is left on the right.
func _draw_arms() -> void:
	var all := arms()
	for i in all.size():
		var box := _arms_rect(i)
		var on: bool = all[i][0] == arm_now()
		var empty: bool = int(all[i][2]) == 0
		var bg := Color(0.95, 0.65, 0.15, 0.95) if on else Color(0.06, 0.08, 0.08, 0.88)
		if _arms_over == all[i][0]:
			bg = bg.lightened(0.25)
		_box(box, bg, Color(1, 1, 1, 0.3), 2, 10)
		var ink := Color(0.05, 0.05, 0.05) if on else (Color(1, 1, 1, 0.45) if empty else Color.WHITE)
		draw_string(_ui(), box.position + Vector2(16, 35), all[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, ink)
		var n := "EMPTY" if empty else str(all[i][2])
		var w := _ui().get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(_ui(), Vector2(box.end.x - 16.0 - w, box.position.y + 34.0), n, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)


func _draw_rest() -> void:
	# buttons: the top-right row and, when open, the functions menu behind a panel
	if not crash_dialog.is_empty() and not calib_open:
		var cr := crash_rect()
		draw_rect(cr, Color(0.12, 0.03, 0.02, 0.85), true)
		draw_rect(cr, Color(1, 0.35, 0.25, 0.9), false, 3.0)
		var title: String = crash_dialog.get("title", "CRASHED")
		var tw0 := _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
		_text(Vector2(cr.get_center().x - tw0 * 0.5, cr.position.y + 48.0), title, 34, Color(1, 0.4, 0.3))
		var body: String = crash_dialog.get("text", "")
		var tw1 := _font.get_string_size(body, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		_text(Vector2(cr.get_center().x - tw1 * 0.5, cr.position.y + 84.0), body, 22)
		var hint := "Press OK to restart" + (", or keep flying if it still can" if crash_dialog.get("continue", false) else "")
		if crash_dialog.get("bail", false):
			hint = "BAIL OUT and evade on foot until the rescue comes, or OK to restart"
		var hint_col := Color(1, 1, 1, 0.75)
		if crash_dialog.has("squad"):
			# what happened to the troops in the back takes the hint's place (the buttons say it)
			hint = str(crash_dialog["squad"])
			hint_col = Color(1, 0.8, 0.4)
		var tw2 := _font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		_text(Vector2(cr.get_center().x - tw2 * 0.5, cr.position.y + 110.0), hint, 18, hint_col)
		if crash_dialog.has("crew"):
			# who of the crew came through; three names get long, so the letters shrink to fit
			var crew_line := str(crash_dialog["crew"])
			var fs := 18
			while fs > 11 and _font.get_string_size(crew_line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > cr.size.x - 24.0:
				fs -= 1
			var tw3 := _font.get_string_size(crew_line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			_text(Vector2(cr.get_center().x - tw3 * 0.5, cr.position.y + 133.0), crew_line, fs, Color(1, 0.62, 0.5))
	if calib_open:
		_draw_calib_panel()
	_draw_buttons()

	# HUD text
	var y := size.y - 18.0 - 22.0 * (hud_lines.size() - 1)
	for line in hud_lines:
		var w := _font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		_text(Vector2((size.x - w) * 0.5, y), line, 22)
		y += 22.0
	_draw_message()


func _draw_buttons() -> void:
	if menu_open and not calib_open:
		_draw_menu_panel()
	for b in _buttons():
		var id: String = b[0]
		if id.begins_with("tab_"):
			_draw_menu_tab(id, b[1], b[2])
		elif menu_open and _is_menu_item(id):
			_draw_menu_item(id, b[1], b[2])
		else:
			_draw_plain_button(id, b[1], b[2])


## A rounded box (StyleBoxFlat, made once per look and reused).
var _boxes := {}
func _box(rect: Rect2, bg: Color, border: Color, bw: int = 2, radius: int = 8) -> void:
	var key := "%s|%s|%d|%d" % [bg.to_html(), border.to_html(), bw, radius]
	var sb: StyleBoxFlat = _boxes.get(key)
	if sb == null:
		sb = StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(bw)
		sb.set_corner_radius_all(radius)
		sb.anti_aliasing = true
		if _boxes.size() > 64:
			_boxes.clear()
		_boxes[key] = sb
	draw_style_box(sb, rect)


func _ui() -> Font:
	if _ui_font == null:
		_ui_font = MenuCanvas.ui_font()
	return _ui_font
var _ui_font: Font


func _centered(rect: Rect2, s: String, fs: int, col: Color, dy: float = 0.0, x_off: float = 0.0) -> void:
	var f := _ui()
	var tw := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := rect.position + Vector2((rect.size.x - tw) * 0.5 + x_off, rect.size.y * 0.5 + fs * 0.36 + dy)
	draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


## Top row, crash message and tilt setup buttons.
func _draw_plain_button(id: String, label: String, rect: Rect2) -> void:
	var on: bool = menu_open if id == "menu" else (_calib_lit(id) if id.begins_with("cal_") else lit.get(id, false))
	var held := _pressed_button.values().has(id)
	var bg := Color(0.95, 0.65, 0.15, 0.9) if on else Color(0.08, 0.1, 0.09, 0.62)
	if alert.get(id, false):
		on = false
		bg = Color(0.85, 0.08, 0.05, 0.95 if _blink < 0.5 else 0.5)
	if held:
		bg = bg.lightened(0.25)
	_box(rect, bg, Color(1, 1, 1, 0.35), 2, 12)
	var col := Color(0.05, 0.05, 0.05) if on else Color.WHITE
	var fs := 30 if label.length() == 1 else 21
	if id in ["view", "gunner", "sight", "menu"]:
		fs = int(21.0 * clampf(HudLayout.scale_of(craft, id), 0.7, 1.5))
		while fs > 11 and _ui().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > rect.size.x - (44.0 if id == "menu" else 10.0):
			fs -= 1
	if id == "menu":
		# a menu icon (three bars) or, while open, a cross to close it
		label = "CLOSE" if menu_open else "MENU"
		var tw := _ui().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var ic := rect.get_center() + Vector2(-(tw + 30.0) * 0.5 + 8.0, 0.0)
		if menu_open:
			draw_line(ic + Vector2(-7, -7), ic + Vector2(7, 7), col, 3.0, true)
			draw_line(ic + Vector2(-7, 7), ic + Vector2(7, -7), col, 3.0, true)
		else:
			for k in 3:
				draw_line(ic + Vector2(-8, -7 + k * 7), ic + Vector2(8, -7 + k * 7), col, 3.0, true)
		_centered(rect, label, fs, col, 0.0, 15.0)
		return
	_centered(rect, label, fs, col)


func _draw_menu_panel() -> void:
	var p := _menu_panel()
	_box(p, Color(0.04, 0.05, 0.05, 0.82), Color(1, 1, 1, 0.16), 2, 12)
	var m := _menu_metrics()
	if m.head_h > 0.0:
		# header: the aircraft's name, its state on the right
		var hy: float = p.position.y + m.pad + 20.0
		draw_string(_ui(), Vector2(p.position.x + m.pad + 4.0, hy), menu_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 0.85, 0.4))
		var sw := _ui().get_string_size(menu_status, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(_ui(), Vector2(p.end.x - m.pad - 4.0 - sw, hy - 1.0), menu_status, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.7))
	var y: float = p.position.y + m.pad + m.head_h + m.tab_h + 6.0
	draw_line(Vector2(p.position.x + m.pad, y), Vector2(p.end.x - m.pad, y), Color(1, 1, 1, 0.12), 1.0)


func _draw_menu_tab(id: String, label: String, rect: Rect2) -> void:
	var tab := id.substr(4)
	var sel := tab == menu_tab
	var warn := false
	for it in _tab_items(tab):
		if alert.get(it[0], false):
			warn = true
	var bg := Color(0.95, 0.65, 0.15, 0.95) if sel else Color(1, 1, 1, 0.06)
	if warn and not sel:
		bg = Color(0.85, 0.08, 0.05, 0.95 if _blink < 0.5 else 0.5)
	_box(rect, bg, Color(0, 0, 0, 0), 0, 8)
	var fs := 17
	while fs > 11 and _ui().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > rect.size.x - 6.0:
		fs -= 1
	_centered(rect, label, fs, Color(0.05, 0.05, 0.05) if sel else Color(1, 1, 1, 0.8))


## A function button: toggles show an ON/OFF lamp; a label with a value ("WINGMEN: ESCORT",
## "FUEL LOAD 100%") shows the name small above the value.
func _draw_menu_item(id: String, label: String, rect: Rect2) -> void:
	var toggle := TOGGLES.has(id)
	var on: bool = toggle and bool(lit.get(id, false))
	var held := _pressed_button.values().has(id)
	var bg := Color(0.14, 0.17, 0.15, 0.95)
	var border := Color(1, 1, 1, 0.14)
	if on:
		bg = Color(0.13, 0.24, 0.14, 0.95)
		border = Color(0.45, 0.95, 0.45, 0.7)
	if alert.get(id, false):
		bg = Color(0.85, 0.08, 0.05, 0.95 if _blink < 0.5 else 0.55)
		border = Color(1, 0.6, 0.5, 0.9)
	if held:
		bg = bg.lightened(0.2)
	_box(rect, bg, border, 2, 10)
	var x_off := 0.0
	if toggle:
		# the lamp, left, with ON / OFF under it
		var lc := Vector2(rect.position.x + 22.0, rect.get_center().y - 6.0)
		if on:
			draw_circle(lc, 11.0, Color(0.4, 1.0, 0.45, 0.25))
		draw_circle(lc, 6.5, Color(0.4, 1.0, 0.45) if on else Color(0.32, 0.34, 0.33))
		var st := "ON" if on else "OFF"
		var sw := _ui().get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		draw_string(_ui(), Vector2(lc.x - sw * 0.5, lc.y + 22.0), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 12,
			Color(0.6, 1, 0.6) if on else Color(1, 1, 1, 0.45))
		x_off = 16.0
	var parts := _split_label(label)
	var hint: String = MENU_HINTS.get(id, "")
	if parts[1] == "" and hint != "" and rect.size.y >= 54.0:
		_centered(rect, parts[0], 18, Color.WHITE, -8.0, x_off)
		_centered(rect, hint, 11, Color(1, 1, 1, 0.5), 12.0, x_off)
	elif parts[1] == "":
		_centered(Rect2(rect.position, rect.size), parts[0], 19, Color.WHITE, 0.0, x_off)
	else:
		_centered(rect, parts[0], 13, Color(1, 1, 1, 0.6), -10.0, x_off)
		_centered(rect, parts[1], 20, Color(1, 0.85, 0.4), 11.0, x_off)


## "WINGMEN: ESCORT" -> [WINGMEN, ESCORT]; "FUEL LOAD 100%" -> [FUEL LOAD, 100%];
## "FIRE EXT 2/2" -> [FIRE EXT, 2/2]; anything else stays one line.
func _split_label(label: String) -> Array:
	var i := label.find(": ")
	if i > 0:
		return [label.substr(0, i), label.substr(i + 2)]
	var sp := label.rfind(" ")
	if sp > 0:
		var last := label.substr(sp + 1)
		if last.length() > 0 and last[0] >= "0" and last[0] <= "9":
			return [label.substr(0, sp), last]
	return [label, ""]


func _draw_rocket_button() -> void:
	_draw_round(rocket_center(), "ROCKETS", rockets_left, Color(0.95, 0.3, 0.2), _rocket_touch != -1, false, rocket_radius())


func _draw_weapon_button(id: String) -> void:
	var b: Dictionary = weapon_buttons[id]
	if id == "eject":
		_draw_eject(float(b.get("held", 0.0)))
		return
	var n: int = b.get("count", 0)
	# weapons red, the FLARE that saves you blue, a sight or other switch green
	var hue := Color(0.95, 0.3, 0.2)
	if id == "flare":
		hue = Color(0.35, 0.72, 1.0)
	elif n < 0:
		hue = Color(0.4, 0.85, 0.4)
	hue = b.get("hue", hue)
	# count -1: a toggle with no ammo count (the ATGM SIGHT), lit while on
	var on: bool = n < 0 and bool(lit.get(id, false))
	var call_out: bool = alert.get(id, false) and _blink < 0.4      # flashing: press me (FLARE when a missile is called)
	_draw_round(weapon_center(id), b.get("label", id.to_upper()), n, Color(1.0, 0.25, 0.1) if call_out else hue,
		_weapon_touch.has(id), on or call_out, weapon_radius(id))


## EJECT: dark glass inside a ring of yellow and black stripes that fills with red while it is held.
func _draw_eject(held: float) -> void:
	var c := weapon_center("eject")
	var rr := weapon_radius("eject")
	draw_circle(c, rr, Color(0.05, 0.05, 0.05, 0.6), true, -1.0, true)
	for i in 16:
		draw_arc(c, rr - 3.5, TAU * i / 16.0, TAU * (i + 1) / 16.0, 5, Color(0.98, 0.78, 0.08, 0.95) if i % 2 == 0 else Color(0.06, 0.06, 0.06, 0.95), 7.0, true)
	if held > 0.0:
		draw_circle(c, (rr - 8.0) * held, Color(0.95, 0.15, 0.1, 0.8), true, -1.0, true)
	var fs := int(clampf(rr * 0.42, 12.0, 22.0))
	_text(c + Vector2(-_font.get_string_size("EJECT", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, fs * 0.34), "EJECT", fs, Color(1.0, 0.86, 0.3))


## A round weapon button: dark glass inside a coloured ring, the name with the count under it.
## `n` below 0 shows no count.
func _draw_round(c: Vector2, label: String, n: int, hue: Color, held: bool, on: bool, rr: float) -> void:
	var empty := n == 0
	if empty:
		hue = Color(0.6, 0.6, 0.6)
		label = "EMPTY"
	draw_circle(c, rr, Color(0.05, 0.06, 0.06, 0.45), true, -1.0, true)
	draw_circle(c, rr - 5.0, Color(hue, 0.85 if on else (0.7 if held else 0.3)), true, -1.0, true)
	draw_arc(c, rr - 1.5, 0, TAU, 48, Color(hue.lightened(0.25), 0.95), 3.0, true)
	var k := clampf(rr / maxf(size.y * 0.095, 1.0), 0.7, 1.5)       # bigger buttons, bigger words
	var fs := int(21.0 * k)
	while fs > 13 and _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > rr * 1.7:
		fs -= 1
	var tw := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_text(c + Vector2(-tw * 0.5, 0.0 if n >= 0 else fs * 0.34), label, fs)
	if n < 0:
		return
	var t := str(n)
	var nw := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22.0 * k)).x
	_text(c + Vector2(-nw * 0.5, 23.0 * k), t, int(22.0 * k), Color(1, 0.85, 0.3))


## The missile sight (a cross: keep it on the target until the missile hits) and the helmet
## display's rocket cursor: the Apache's I-beam, the TopOwl's ring and dot.
func _draw_sights() -> void:
	var g := Color(0.55, 1.0, 0.45, 0.9)
	if missile_sight != Vector2.INF:
		var m := missile_sight
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(m + d * 10.0, m + d * 26.0, g, 2.0)
	if helmet_mark == Vector2.INF:
		return
	var c := helmet_mark
	var rc := Color(g, 0.45) if helmet_range < 0.0 else g
	if helmet_style == "ihadss":
		draw_line(c + Vector2(0, -20), c + Vector2(0, 20), rc, 2.0)
		draw_line(c + Vector2(-11, -20), c + Vector2(11, -20), rc, 2.0)
		draw_line(c + Vector2(-11, 20), c + Vector2(11, 20), rc, 2.0)
	else:
		draw_arc(c, 18.0, 0, TAU, 32, rc, 1.8)
		draw_circle(c, 2.2, rc)
	_sight_range(c + Vector2(0, 40.0), helmet_range, rc)


## "850 M" centred under the cursor; "HIGH" when the rounds won't come down in range.
func _sight_range(at: Vector2, metres: float, col: Color) -> void:
	var t := "HIGH" if metres < 0.0 else "%d M" % (roundi(metres / 10.0) * 10)
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	_text(at - Vector2(w * 0.5, 0.0), t, 18, col)


func _draw_message() -> void:
	if message != "" and crash_dialog.is_empty():
		var w2 := _font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
		_text(Vector2((size.x - w2) * 0.5, size.y * 0.3), message, 28, Color(1, 0.85, 0.3))


## Hover box: a dot for the drift over the ground (body axes, 5 m/s to the edge), a tape for the
## radar altitude up to 50 ft and the vertical speed.
func _draw_landing_aid() -> void:
	# beside the aircraft in the chase view; with a sling load on the other side, clear of GUN, ROCKETS and RELEASE
	var slung := landing_aid.has("load") or weapon_buttons.has("release")
	var c := Vector2(size.x * (0.32 if slung else 0.68), size.y * (0.62 if slung else 0.53))
	var half := size.y * 0.085
	var hover: bool = landing_aid.get("hover", false)
	var line := Color(0.45, 1.0, 0.55, 0.85) if hover else Color(1, 1, 1, 0.7)
	var box := Rect2(c - Vector2(half, half), Vector2(half, half) * 2.0)
	draw_rect(box, Color(0, 0, 0, 0.25), true)
	draw_rect(box, line, false, 2.0)
	draw_rect(Rect2(c - Vector2(half, half) * 0.2, Vector2(half, half) * 0.4), Color(line, 0.5), false, 1.0)
	var d: Vector2 = landing_aid.get("drift", Vector2.ZERO)
	var dp := c + Vector2(d.x, -d.y).limit_length(5.0) / 5.0 * half
	var dot_col := Color(0.45, 1.0, 0.55) if d.length() < 0.5 else (Color(1, 0.85, 0.3) if d.length() < 2.0 else Color(1, 0.35, 0.3))
	draw_line(c, dp, Color(dot_col, 0.7), 2.0)
	draw_circle(dp, 7.0, dot_col)
	_text(box.position + Vector2(0, -8), "AUTO HOVER" if hover else "DRIFT", 18, line)
	if landing_aid.has("load"):
		_draw_hook_aid(landing_aid["load"], c, half)
	# radar altitude tape 0..50 ft
	var alt: float = landing_aid.get("alt_ft", 0.0)
	var tape := Rect2(box.end.x + 12.0, box.position.y, 16.0, box.size.y)
	draw_rect(tape, Color(0, 0, 0, 0.25), true)
	draw_rect(tape, line, false, 2.0)
	var fh := tape.size.y * clampf(alt / 50.0, 0.0, 1.0)
	draw_rect(Rect2(tape.position.x, tape.end.y - fh, tape.size.x, fh), Color(line, 0.45), true)
	for ft in [10, 20, 30, 40]:
		var ty: float = tape.end.y - tape.size.y * ft / 50.0
		draw_line(Vector2(tape.position.x, ty), Vector2(tape.position.x + 6.0, ty), line, 1.0)
	var vs: float = landing_aid.get("vs_fpm", 0.0)
	var vs_col := Color(1, 0.35, 0.3) if vs < -500.0 else Color.WHITE
	_text(Vector2(tape.end.x + 6.0, tape.position.y + 14.0), "%d FT" % int(alt), 18)
	_text(Vector2(tape.end.x + 6.0, tape.position.y + 34.0), "%+d" % int(vs), 18, vs_col)


## Over a load to hook up: a square where it is from the hook (the box is HOOK_BOX metres to its edge),
## green in reach, how far to go and how long the man underneath still needs.
const HOOK_BOX := 10.0

func _draw_hook_aid(l: Dictionary, c: Vector2, half: float) -> void:
	var off: Vector2 = l["off"]                  # m: x right, y forward
	var p := c + (Vector2(off.x, -off.y) / HOOK_BOX).clamp(-Vector2.ONE, Vector2.ONE) * half
	var col := Color(0.45, 1.0, 0.55) if l["in_reach"] else Color(1, 0.85, 0.3)
	var s := half * 0.16
	draw_rect(Rect2(p - Vector2(s, s), Vector2(s, s) * 2.0), Color(col, 0.25), true)
	draw_rect(Rect2(p - Vector2(s, s), Vector2(s, s) * 2.0), col, false, 3.0)
	if float(l["done"]) > 0.0:
		draw_arc(p, s * 1.9, -PI * 0.5, -PI * 0.5 + TAU * float(l["done"]), 32, col, 5.0, true)
	_text(Vector2(c.x - half, c.y + half + 22.0), l["text"], 18, col)


func _draw_calib_panel() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35), true)
	var p := calib_rect()
	_box(p, Color(0.05, 0.065, 0.065, 0.94), Color(1, 1, 1, 0.16), 2, 16)
	var t := _calib_row(0)
	_text(t.position + Vector2(0, 30), "TILT SETUP", 36)
	_text(t.position + Vector2(0, 58), "Hold the phone the way you fly and tap CENTRE NOW.", 20, MenuCanvas.DIM)
	var rows := [
		["SENSITIVITY", "full stick at %d\u00b0" % int(tilt_max_deg)],
		["DEAD ZONE", "%.1f\u00b0" % tilt_deadzone_deg],
		["RESPONSE", CURVES[tilt_curve][1]],
		["SMOOTHING", SMOOTHING[tilt_smoothing][2]],
	]
	for i in rows.size():
		var r := _calib_row(1 + i)
		_text(r.position + Vector2(0, r.size.y * 0.5 + 8), rows[i][0], 23)
		var bh := minf(clampf(size.y * 0.075, 40.0, 58.0), _calib_row(1).size.y * 0.86)
		var vx := r.end.x - bh * 1.3 - r.size.x * 0.32 + 6.0
		_text(Vector2(vx, r.position.y + r.size.y * 0.5 + 8), rows[i][1], 21, MenuCanvas.AMBER)
	# live preview on the right: where the stick is right now
	var pr := Rect2(p.position.x + p.size.x * 0.66, p.position.y + 40.0, p.size.x * 0.3, p.size.x * 0.3)
	var pc := pr.get_center()
	_box(pr, Color(0, 0, 0, 0.4), Color(1, 1, 1, 0.3), 2, 12)
	draw_line(Vector2(pr.position.x, pc.y), Vector2(pr.end.x, pc.y), Color(1, 1, 1, 0.2), 1.0)
	draw_line(Vector2(pc.x, pr.position.y), Vector2(pc.x, pr.end.y), Color(1, 1, 1, 0.2), 1.0)
	var dz := pr.size.x * 0.5 * clampf(tilt_deadzone_deg / tilt_max_deg, 0.0, 1.0)
	draw_rect(Rect2(pc - Vector2(dz, dz), Vector2(dz, dz) * 2.0), Color(1, 1, 1, 0.25), false, 1.0)
	# the RESPONSE curve, phone tilt (across) against stick (up), from the centre outwards
	var curve := PackedVector2Array()
	for k in 21:
		var x := float(k) / 20.0
		curve.append(pc + Vector2(x, -response(x)) * pr.size.x * 0.5)
	draw_polyline(curve, Color(MenuCanvas.AMBER, 0.55), 3.0, true)
	var tp := pc + Vector2(tilt.x, -tilt.y) * pr.size.x * 0.5
	draw_circle(tp, 12.0, MenuCanvas.AMBER, true, -1.0, true)
	var state := "no motion sensor" if not tilt_available else ("tilt off" if not tilt_enabled else ("gyro + gravity" if gyro_available and gyro_enabled else "gravity sensor"))
	_text(Vector2(pr.position.x, pr.end.y + 30.0), "STICK  %+.2f  %+.2f" % [tilt.x, tilt.y], 20)
	_text(Vector2(pr.position.x, pr.end.y + 56.0), state, 19, Color(1, 1, 1, 0.7))
	_text(Vector2(pr.position.x, pr.end.y + 84.0), "Tip forward: nose down", 19, Color(1, 1, 1, 0.7))
	_text(Vector2(pr.position.x, pr.end.y + 108.0), "Tip right: bank right", 19, Color(1, 1, 1, 0.7))


func _text(at: Vector2, s: String, fs: int, col: Color = Color.WHITE) -> void:
	draw_string_outline(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
