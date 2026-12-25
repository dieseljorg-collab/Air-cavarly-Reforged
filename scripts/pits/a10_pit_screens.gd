class_name A10PitScreens
extends A10Screens
## The A-10's displays in flight: the head-up display seen from where the head is now, and the picture of the
## Maverick under the wing.

var sys: A10PitSystems
var cam: HeliCamera


func refresh(dt: float) -> void:
	s = sys.jet                                    # a new one after each cold start
	eye = cam.cockpit_eye + cam.lean - A10PitModel.PLACE
	if tv_live():
		var h := cam.target
		var from := h.global_transform * Vector3(-3.63, 1.15, -1.7)
		tv_cam.look_at_from_position(from, from - h.global_basis.z * 100.0 - h.global_basis.y * 4.0, h.global_basis.y)
	super(dt)
