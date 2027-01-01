extends SceneTree
## A full cockpit on its own, seated in its aircraft in daylight, with every instrument given a
## reading: for checking the model against photographs. Writes /tmp/shots/<id>_<view>.png.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . --resolution 1280x720 --script res://tools/pit_model_shots.gd -- uh60 [view ...]

## view: eye, target, fov (the aircraft's own frame: x right, y up, -z forward)
const VIEWS := {
	"uh60": {
		"photo": [Vector3(-0.02, 1.62, -2.05), Vector3(0.0, 1.27, -3.6), 62.0],
		"pilot": [Vector3(0.58, 1.86, -2.89), Vector3(0.45, 1.3, -3.6), 85.0],
		"right": [Vector3(0.45, 1.55, -3.05), Vector3(0.45, 1.30, -3.6), 52.0],
		"centre": [Vector3(0.0, 1.55, -3.0), Vector3(0.0, 1.29, -3.6), 48.0],
		"console": [Vector3(0.12, 1.75, -2.95), Vector3(0.0, 1.05, -3.15), 62.0],
		"console2": [Vector3(0.12, 1.7, -2.5), Vector3(0.0, 1.0, -2.85), 55.0],
		"over": [Vector3(0.05, 1.62, -2.80), Vector3(0.0, 2.19, -2.86), 60.0],
		"quad": [Vector3(0.30, 1.86, -2.75), Vector3(0.0, 2.1, -3.05), 50.0],
	},
	"uh1b": {
		"photo": [Vector3(0.0, 1.72, -1.95), Vector3(0.0, 1.45, -2.82), 70.0],
		"pilot": [Vector3(0.55, 1.95, -2.10), Vector3(0.40, 1.45, -2.82), 85.0],
		"right": [Vector3(0.38, 1.62, -2.40), Vector3(0.36, 1.46, -2.82), 62.0],
		"centre": [Vector3(0.0, 1.62, -2.40), Vector3(0.0, 1.47, -2.82), 60.0],
		"left": [Vector3(-0.36, 1.62, -2.40), Vector3(-0.36, 1.46, -2.82), 60.0],
		"ped": [Vector3(0.0, 1.72, -2.38), Vector3(0.0, 1.21, -2.58), 60.0],
		"ped2": [Vector3(0.0, 1.65, -2.1), Vector3(0.0, 1.14, -2.27), 55.0],
		"over": [Vector3(0.0, 1.66, -2.02), Vector3(0.0, 2.185, -2.14), 60.0],
		"near": [Vector3(0.36, 1.45, -2.64), Vector3(0.36, 1.42, -2.82), 62.0],
		"near2": [Vector3(0.0, 1.45, -2.60), Vector3(0.0, 1.45, -2.82), 70.0],
		"coll": [Vector3(0.45, 1.75, -2.0), Vector3(0.25, 1.33, -2.42), 50.0],
	},
	"uh1y": {
		"photo": [Vector3(0.0, 1.85, -2.35), Vector3(0.0, 1.30, -3.4), 68.0],
		"pilot": [Vector3(0.50, 1.96, -2.70), Vector3(0.30, 1.32, -3.4), 85.0],
		"right": [Vector3(0.44, 1.62, -3.0), Vector3(0.44, 1.35, -3.45), 62.0],
		"centre": [Vector3(0.0, 1.62, -3.05), Vector3(0.0, 1.28, -3.42), 60.0],
		"keys": [Vector3(0.0, 1.50, -3.02), Vector3(0.0, 1.05, -3.28), 50.0],
		"console": [Vector3(0.0, 1.62, -2.85), Vector3(0.0, 0.98, -3.0), 56.0],
		"console2": [Vector3(0.0, 1.55, -2.45), Vector3(0.0, 0.95, -2.68), 60.0],
		"over": [Vector3(0.0, 1.60, -2.55), Vector3(0.0, 2.1, -2.76), 62.0],
		"coll": [Vector3(0.55, 1.75, -2.45), Vector3(0.20, 1.25, -2.88), 50.0],
	},
	"bo105": {
		"photo": [Vector3(-0.12, 1.62, -1.15), Vector3(0.08, 1.22, -1.9), 66.0],
		"pilot": [Vector3(0.415, 1.735, -1.21), Vector3(0.20, 1.30, -1.9), 85.0],
		"top": [Vector3(0.10, 1.48, -1.50), Vector3(0.10, 1.44, -1.9), 58.0],
		"low": [Vector3(0.02, 1.24, -1.50), Vector3(0.0, 1.13, -1.87), 58.0],
		"wing": [Vector3(0.36, 1.50, -1.45), Vector3(0.30, 1.42, -1.9), 50.0],
		"deck": [Vector3(0.05, 1.30, -1.52), Vector3(0.0, 0.97, -1.71), 58.0],
		"dop": [Vector3(0.08, 1.24, -1.30), Vector3(0.03, 0.92, -1.42), 58.0],
		"radio": [Vector3(0.08, 1.24, -1.10), Vector3(0.03, 0.91, -1.22), 58.0],
		"over": [Vector3(0.0, 1.50, -1.10), Vector3(0.0, 1.88, -1.16), 62.0],
		"coll": [Vector3(0.10, 1.40, -1.62), Vector3(0.20, 1.0, -1.36), 58.0],
		"mag": [Vector3(0.10, 1.76, -1.72), Vector3(0.0, 1.70, -2.0), 58.0],
		"back": [Vector3(0.35, 1.95, -0.45), Vector3(0.05, 1.15, -1.7), 60.0],
	},
	"ah64": {
		"photo": [Vector3(0.0, 2.34, -0.95), Vector3(0.0, 1.88, -1.84), 66.0],
		"pilot": [Vector3(0.0, 2.47, -1.08), Vector3(0.0, 2.05, -1.84), 85.0],
		"edge_r": [Vector3(0.2, 2.3, -1.25), Vector3(0.55, 2.02, -1.85), 50.0],
		"edge_l": [Vector3(-0.2, 2.3, -1.25), Vector3(-0.5, 2.02, -1.85), 50.0],
		"panel": [Vector3(0.0, 2.18, -1.25), Vector3(0.0, 1.95, -1.84), 62.0],
		"left": [Vector3(-0.24, 2.12, -1.40), Vector3(-0.28, 1.90, -1.84), 58.0],
		"mid": [Vector3(0.0, 2.10, -1.42), Vector3(0.0, 1.92, -1.84), 54.0],
		"right": [Vector3(0.24, 2.10, -1.42), Vector3(0.26, 1.92, -1.84), 54.0],
		"caution": [Vector3(0.34, 2.05, -1.35), Vector3(0.36, 1.72, -1.74), 40.0],
		"con1": [Vector3(-0.40, 2.12, -1.56), Vector3(-0.41, 1.72, -1.66), 58.0],
		"con2": [Vector3(-0.38, 2.12, -1.30), Vector3(-0.43, 1.74, -1.37), 58.0],
		"con3": [Vector3(-0.38, 2.10, -1.05), Vector3(-0.43, 1.77, -1.10), 58.0],
		"rcon1": [Vector3(0.44, 2.02, -1.44), Vector3(0.48, 1.62, -1.52), 58.0],
		"rcon2": [Vector3(0.44, 2.06, -1.08), Vector3(0.48, 1.66, -1.16), 62.0],
		"ped": [Vector3(0.03, 1.98, -1.42), Vector3(0.0, 1.60, -1.76), 62.0],
		"breakers": [Vector3(0.12, 2.45, -1.28), Vector3(-0.33, 2.76, -1.28), 74.0],
		"side": [Vector3(0.62, 2.55, -0.85), Vector3(-0.35, 1.80, -1.60), 60.0],
		"side2": [Vector3(-0.40, 2.60, -0.80), Vector3(0.40, 1.75, -1.55), 60.0],
		"hood": [Vector3(0.30, 2.50, -1.20), Vector3(0.0, 2.10, -1.90), 55.0],
		"coll": [Vector3(-0.05, 2.15, -1.05), Vector3(-0.30, 1.80, -1.22), 50.0],
	},
	"ch47": {
		"photo": [Vector3(0.0, 2.52, -5.50), Vector3(0.0, 1.98, -6.68), 66.0],
		"pilot": [Vector3(0.55, 2.552, -6.10), Vector3(0.30, 1.98, -6.70), 85.0],
		"right": [Vector3(0.50, 2.22, -6.18), Vector3(0.49, 2.07, -6.70), 58.0],
		"left": [Vector3(-0.50, 2.22, -6.18), Vector3(-0.49, 2.07, -6.70), 58.0],
		"centre": [Vector3(0.0, 2.22, -6.18), Vector3(0.0, 2.07, -6.70), 52.0],
		"head": [Vector3(0.02, 2.12, -6.20), Vector3(0.0, 1.76, -6.62), 52.0],
		"low": [Vector3(0.05, 2.12, -5.95), Vector3(0.0, 1.60, -6.30), 56.0],
		"low2": [Vector3(0.05, 2.10, -5.72), Vector3(0.0, 1.57, -6.00), 56.0],
		"over": [Vector3(0.0, 2.44, -5.85), Vector3(0.0, 3.0, -5.96), 62.0],
		"over_l": [Vector3(-0.10, 2.64, -5.93), Vector3(-0.12, 3.0, -6.02), 56.0],
		"over_r": [Vector3(0.12, 2.62, -5.86), Vector3(0.12, 3.0, -5.96), 62.0],
		"thrust": [Vector3(0.50, 2.35, -5.98), Vector3(0.22, 1.80, -6.35), 46.0],
	},
	"ch53": {
		"photo": [Vector3(0.0, 2.70, -4.55), Vector3(0.0, 1.95, -5.62), 70.0],
		"pilot": [Vector3(0.56, 2.525, -5.05), Vector3(0.30, 1.98, -5.64), 85.0],
		"right": [Vector3(0.515, 2.12, -5.12), Vector3(0.515, 1.99, -5.63), 52.0],
		"left": [Vector3(-0.515, 2.12, -5.12), Vector3(-0.515, 1.99, -5.63), 52.0],
		"centre": [Vector3(0.0, 2.12, -5.12), Vector3(0.0, 1.99, -5.63), 52.0],
		"head": [Vector3(0.0, 2.10, -5.22), Vector3(0.0, 1.69, -5.52), 46.0],
		"low": [Vector3(0.0, 2.12, -5.02), Vector3(0.0, 1.59, -5.20), 48.0],
		"low2": [Vector3(0.0, 2.10, -4.72), Vector3(0.0, 1.57, -4.82), 50.0],
		"over": [Vector3(0.0, 2.36, -4.86), Vector3(0.0, 2.95, -4.97), 58.0],
		"brake": [Vector3(0.05, 2.40, -4.55), Vector3(0.25, 2.85, -4.95), 60.0],
		"coll": [Vector3(0.50, 2.20, -4.70), Vector3(0.26, 1.80, -5.05), 46.0],
		"side": [Vector3(-0.62, 2.60, -4.60), Vector3(0.30, 1.90, -5.55), 72.0],
	},
	"c130": {
		"photo": [Vector3(0.0, 3.60, -8.75), Vector3(0.0, 3.20, -10.4), 78.0],
		"pilot": [Vector3(-0.62, 3.63, -9.77), Vector3(-0.40, 3.10, -10.47), 85.0],
		"left": [Vector3(-0.615, 3.22, -9.82), Vector3(-0.615, 3.08, -10.47), 56.0],
		"right": [Vector3(0.615, 3.22, -9.82), Vector3(0.615, 3.08, -10.47), 56.0],
		"centre": [Vector3(0.0, 3.25, -9.80), Vector3(0.0, 3.08, -10.47), 58.0],
		"engines": [Vector3(-0.08, 3.18, -10.02), Vector3(-0.10, 3.09, -10.47), 58.0],
		"gear": [Vector3(0.27, 3.18, -10.02), Vector3(0.27, 3.06, -10.47), 60.0],
		"quad": [Vector3(0.0, 3.40, -9.42), Vector3(0.0, 2.93, -9.88), 50.0],
		"quad_side": [Vector3(0.62, 3.42, -9.65), Vector3(0.0, 2.95, -9.90), 50.0],
		"ped1": [Vector3(0.0, 3.32, -9.38), Vector3(0.0, 2.78, -9.52), 48.0],
		"ped2": [Vector3(0.0, 3.32, -9.05), Vector3(0.0, 2.77, -9.18), 48.0],
		"over": [Vector3(0.0, 3.40, -9.72), Vector3(0.0, 4.07, -10.02), 72.0],
		"over_l": [Vector3(-0.32, 3.56, -9.78), Vector3(-0.34, 4.07, -10.02), 62.0],
		"over_r": [Vector3(0.32, 3.56, -9.78), Vector3(0.34, 4.07, -10.02), 62.0],
		"hood": [Vector3(0.35, 3.95, -9.60), Vector3(0.0, 3.45, -10.45), 60.0],
		"side": [Vector3(-0.75, 3.85, -9.10), Vector3(0.40, 3.0, -10.3), 72.0],
	},
	"mi8": {
		"photo": [Vector3(0.0, 2.42, -3.25), Vector3(0.0, 2.12, -4.6), 88.0],
		"pilot": [Vector3(-0.56, 2.28, -4.19), Vector3(-0.40, 1.95, -4.85), 85.0],
		"left": [Vector3(-0.625, 1.98, -4.28), Vector3(-0.625, 1.90, -4.85), 50.0],
		"right": [Vector3(0.625, 1.98, -4.28), Vector3(0.625, 1.90, -4.85), 50.0],
		"centre": [Vector3(0.0, 2.05, -4.35), Vector3(0.0, 1.56, -4.72), 50.0],
		"over_c": [Vector3(0.0, 2.28, -3.98), Vector3(0.0, 2.72, -4.29), 58.0],
		"over_l": [Vector3(-0.38, 2.26, -4.02), Vector3(-0.47, 2.65, -4.28), 58.0],
		"over_r": [Vector3(0.38, 2.26, -4.02), Vector3(0.47, 2.65, -4.28), 58.0],
		"brk_l": [Vector3(-0.24, 2.34, -3.82), Vector3(-0.24, 2.81, -3.96), 60.0],
		"brk_r": [Vector3(0.24, 2.34, -3.82), Vector3(0.24, 2.81, -3.96), 60.0],
		"side_l": [Vector3(-0.56, 2.15, -3.95), Vector3(-0.83, 2.58, -3.92), 64.0],
		"side_r": [Vector3(0.12, 2.36, -3.72), Vector3(0.76, 2.56, -3.96), 48.0],
		"rear_r": [Vector3(0.36, 2.40, -3.75), Vector3(1.0, 2.40, -3.62), 56.0],
		"aux_r": [Vector3(0.68, 1.95, -4.36), Vector3(0.95, 1.58, -4.48), 58.0],
		"coll": [Vector3(-0.56, 2.15, -4.02), Vector3(-0.92, 1.62, -4.25), 60.0],
		"brake": [Vector3(-0.1, 2.15, -4.02), Vector3(-0.28, 1.5, -4.35), 60.0],
		"cocks": [Vector3(-0.22, 2.42, -3.45), Vector3(-0.22, 2.80, -3.76), 50.0],
		"side": [Vector3(0.15, 2.30, -3.60), Vector3(-0.75, 2.35, -4.5), 80.0],
	},
	"f15": {
		"pilot": [Vector3(0.0, 3.45, -6.08), Vector3(0.0, 3.13, -6.7), 80.0],
		"panel": [Vector3(0.0, 3.36, -6.12), Vector3(0.0, 2.94, -6.68), 56.0],
		"mid": [Vector3(0.0, 3.25, -6.36), Vector3(0.0, 3.08, -6.72), 46.0],
		"tl": [Vector3(-0.20, 3.22, -6.40), Vector3(-0.23, 3.07, -6.72), 44.0],
		"tr": [Vector3(0.24, 3.22, -6.40), Vector3(0.24, 3.05, -6.72), 44.0],
		"bl": [Vector3(-0.22, 3.10, -6.36), Vector3(-0.23, 2.88, -6.67), 44.0],
		"bm": [Vector3(0.0, 3.10, -6.36), Vector3(0.0, 2.88, -6.67), 44.0],
		"br": [Vector3(0.24, 3.10, -6.36), Vector3(0.24, 2.88, -6.67), 44.0],
		"cl": [Vector3(-0.30, 2.98, -6.34), Vector3(-0.35, 2.69, -6.62), 40.0],
		"cr": [Vector3(0.30, 2.98, -6.34), Vector3(0.36, 2.72, -6.64), 40.0],
		"ped": [Vector3(0.0, 2.95, -6.38), Vector3(0.0, 2.62, -6.60), 44.0],
		"cl1": [Vector3(-0.33, 3.08, -6.30), Vector3(-0.34, 2.66, -6.38), 44.0, Vector3(0, 0, -1)],
		"cl2": [Vector3(-0.33, 3.12, -5.98), Vector3(-0.34, 2.66, -6.06), 44.0, Vector3(0, 0, -1)],
		"cl3": [Vector3(-0.33, 3.12, -5.66), Vector3(-0.34, 2.66, -5.74), 44.0, Vector3(0, 0, -1)],
		"cr1": [Vector3(0.33, 3.08, -6.30), Vector3(0.34, 2.66, -6.38), 44.0, Vector3(0, 0, -1)],
		"cr2": [Vector3(0.33, 3.12, -5.98), Vector3(0.34, 2.66, -6.06), 44.0, Vector3(0, 0, -1)],
		"cr3": [Vector3(0.33, 3.12, -5.66), Vector3(0.34, 2.66, -5.74), 44.0, Vector3(0, 0, -1)],
		"look_l": [Vector3(0.0, 3.45, -6.08), Vector3(-0.34, 2.68, -6.2), 74.0],
		"look_r": [Vector3(0.0, 3.45, -6.08), Vector3(0.34, 2.68, -6.2), 74.0],
		"grips": [Vector3(-0.10, 3.10, -5.98), Vector3(-0.41, 2.72, -6.24), 40.0],
		"stick": [Vector3(0.20, 3.05, -5.95), Vector3(0.0, 2.72, -6.38), 50.0],
		"back": [Vector3(0.30, 3.75, -6.85), Vector3(0.0, 2.9, -5.75), 66.0],
		"hood": [Vector3(0.35, 3.62, -6.05), Vector3(0.0, 3.2, -6.75), 56.0],
		"arch": [Vector3(0.0, 3.45, -6.08), Vector3(0.0, 3.52, -6.85), 60.0],
	},
	"su24": {
		"pilot": [Vector3(-0.36, 3.42, -7.58), Vector3(-0.30, 3.00, -8.20), 86.0],
		"wide": [Vector3(0.00, 3.42, -7.25), Vector3(0.00, 2.92, -8.20), 84.0],
		"p1": [Vector3(-0.50, 3.15, -7.74), Vector3(-0.52, 2.92, -8.18), 56.0],
		"p2": [Vector3(-0.33, 3.12, -7.76), Vector3(-0.33, 2.92, -8.18), 50.0],
		"c1": [Vector3(-0.05, 3.15, -7.76), Vector3(-0.05, 2.92, -8.18), 52.0],
		"c2": [Vector3(0.12, 3.12, -7.76), Vector3(0.12, 2.90, -8.18), 48.0],
		"n1": [Vector3(0.34, 3.15, -7.74), Vector3(0.34, 2.92, -8.18), 50.0],
		"n2": [Vector3(0.54, 3.15, -7.74), Vector3(0.56, 2.92, -8.18), 50.0],
		"ls": [Vector3(-0.50, 3.05, -7.78), Vector3(-0.72, 2.82, -8.08), 44.0],
		"rs": [Vector3(0.50, 3.05, -7.78), Vector3(0.72, 2.82, -8.08), 44.0],
		"cl1": [Vector3(-0.50, 3.16, -7.80), Vector3(-0.66, 2.64, -7.90), 56.0],
		"cl2": [Vector3(-0.50, 3.16, -7.48), Vector3(-0.66, 2.60, -7.55), 56.0],
		"wl": [Vector3(-0.25, 3.10, -7.70), Vector3(-0.75, 2.78, -7.75), 60.0],
		"cr1": [Vector3(0.50, 3.16, -7.80), Vector3(0.66, 2.64, -7.90), 56.0],
		"cr2": [Vector3(0.50, 3.16, -7.48), Vector3(0.66, 2.60, -7.55), 56.0],
		"wr": [Vector3(0.25, 3.10, -7.70), Vector3(0.75, 2.78, -7.75), 60.0],
		"cc": [Vector3(0.00, 3.20, -7.55), Vector3(0.00, 2.60, -7.82), 50.0],
		"sight": [Vector3(-0.22, 3.40, -7.65), Vector3(-0.36, 3.28, -8.22), 44.0],
		"stick": [Vector3(-0.15, 3.15, -7.62), Vector3(-0.36, 2.72, -7.92), 50.0],
		"look_l": [Vector3(-0.36, 3.42, -7.58), Vector3(-0.75, 2.75, -7.85), 80.0],
		"look_r": [Vector3(-0.36, 3.42, -7.58), Vector3(0.60, 2.85, -8.00), 80.0],
		"back": [Vector3(0.10, 3.55, -8.25), Vector3(-0.10, 2.80, -7.30), 76.0],
		"hood": [Vector3(-0.75, 3.65, -7.40), Vector3(-0.10, 3.10, -8.30), 60.0],
		"hood2": [Vector3(0.00, 3.42, -7.60), Vector3(0.45, 3.15, -8.25), 50.0],
		"ped": [Vector3(-0.36, 3.00, -7.70), Vector3(-0.36, 2.63, -8.20), 50.0],
	},
	"tornado": {
		"pilot": [Vector3(0.000, 3.180, -4.950), Vector3(0.000, 2.780, -5.600), 86.0],
		"panel": [Vector3(0.000, 3.080, -5.000), Vector3(0.000, 2.680, -5.550), 60.0],
		"tl": [Vector3(-0.100, 2.960, -5.300), Vector3(-0.200, 2.760, -5.570), 52.0],
		"tr": [Vector3(0.100, 2.960, -5.300), Vector3(0.200, 2.760, -5.570), 52.0],
		"tm": [Vector3(0.000, 2.960, -5.300), Vector3(0.000, 2.840, -5.600), 50.0],
		"mid": [Vector3(0.000, 2.780, -5.280), Vector3(0.000, 2.640, -5.530), 50.0],
		"low": [Vector3(0.000, 2.700, -5.200), Vector3(0.000, 2.400, -5.470), 56.0],
		"ql": [Vector3(-0.120, 2.930, -5.200), Vector3(-0.380, 2.640, -5.480), 54.0],
		"qr": [Vector3(0.120, 2.930, -5.200), Vector3(0.380, 2.640, -5.480), 54.0],
		"cl1": [Vector3(-0.180, 2.840, -5.250), Vector3(-0.360, 2.400, -5.250), 50.0, Vector3(0, 0, -1)],
		"cl2": [Vector3(-0.180, 2.840, -4.900), Vector3(-0.360, 2.400, -4.900), 50.0, Vector3(0, 0, -1)],
		"cl3": [Vector3(-0.180, 2.840, -4.550), Vector3(-0.360, 2.400, -4.550), 50.0, Vector3(0, 0, -1)],
		"cr1": [Vector3(0.180, 2.840, -5.250), Vector3(0.360, 2.400, -5.250), 50.0, Vector3(0, 0, -1)],
		"cr2": [Vector3(0.180, 2.840, -4.900), Vector3(0.360, 2.400, -4.900), 50.0, Vector3(0, 0, -1)],
		"cr3": [Vector3(0.180, 2.840, -4.550), Vector3(0.360, 2.400, -4.550), 50.0, Vector3(0, 0, -1)],
		"wl": [Vector3(0.050, 2.930, -5.000), Vector3(-0.550, 2.500, -5.050), 70.0],
		"wr": [Vector3(-0.050, 2.930, -5.000), Vector3(0.550, 2.500, -5.050), 70.0],
		"look_l": [Vector3(0.020, 3.180, -4.950), Vector3(-0.400, 2.600, -5.200), 80.0],
		"look_r": [Vector3(-0.020, 3.180, -4.950), Vector3(0.400, 2.600, -5.200), 80.0],
		"grips": [Vector3(-0.05, 2.80, -4.75), Vector3(-0.37, 2.42, -5.08), 44.0],
		"handle": [Vector3(0.05, 2.95, -5.1), Vector3(0.42, 2.72, -5.28), 44.0],
		"seat": [Vector3(0.18, 3.05, -5.35), Vector3(0.0, 2.45, -5.0), 56.0],
		"stick": [Vector3(0.160, 2.930, -4.950), Vector3(0.000, 2.430, -5.300), 52.0],
		"back": [Vector3(0.280, 3.260, -5.420), Vector3(0.000, 2.630, -4.550), 66.0],
		"hood": [Vector3(0.330, 3.300, -4.900), Vector3(0.000, 2.930, -5.650), 58.0],
		"arch": [Vector3(0.000, 3.180, -4.950), Vector3(0.000, 3.150, -5.700), 84.0],
		"open": [Vector3(-2.4, 4.3, -7.6), Vector3(0, 2.9, -5.0), 40.0],
		"shield": [Vector3(-0.050, 3.100, -5.150), Vector3(-0.340, 2.880, -5.580), 46.0],
		"shieldr": [Vector3(0.050, 3.100, -5.150), Vector3(0.340, 2.880, -5.580), 46.0],
	},
	"rf4": {
		"pilot": [Vector3(0.0, 3.08, -5.55), Vector3(0.0, 2.72, -6.25), 84.0],
		"photo": [Vector3(0.02, 3.20, -5.62), Vector3(0.0, 2.68, -6.27), 74.0],
		"panel": [Vector3(0.0, 2.99, -5.72), Vector3(0.0, 2.66, -6.27), 56.0],
		"tl": [Vector3(-0.10, 2.90, -5.98), Vector3(-0.17, 2.78, -6.30), 50.0],
		"tr": [Vector3(0.14, 2.88, -5.98), Vector3(0.19, 2.76, -6.30), 50.0],
		"ml": [Vector3(-0.20, 2.76, -5.98), Vector3(-0.22, 2.64, -6.28), 50.0],
		"mid": [Vector3(0.02, 2.74, -5.98), Vector3(0.02, 2.62, -6.26), 50.0],
		"mr": [Vector3(0.20, 2.76, -5.98), Vector3(0.22, 2.62, -6.26), 50.0],
		"ped": [Vector3(0.0, 2.66, -5.94), Vector3(0.0, 2.37, -6.19), 46.0],
		"sl": [Vector3(-0.28, 2.74, -5.92), Vector3(-0.35, 2.45, -6.22), 50.0],
		"sr": [Vector3(0.28, 2.74, -5.92), Vector3(0.35, 2.45, -6.22), 50.0],
		"cl1": [Vector3(-0.35, 2.82, -5.95), Vector3(-0.355, 2.38, -5.96), 46.0, Vector3(0, 0, -1)],
		"cl2": [Vector3(-0.35, 2.82, -5.62), Vector3(-0.355, 2.38, -5.63), 46.0, Vector3(0, 0, -1)],
		"cl3": [Vector3(-0.35, 2.82, -5.30), Vector3(-0.355, 2.38, -5.31), 46.0, Vector3(0, 0, -1)],
		"cr1": [Vector3(0.35, 2.82, -5.95), Vector3(0.355, 2.38, -5.96), 46.0, Vector3(0, 0, -1)],
		"cr2": [Vector3(0.35, 2.82, -5.62), Vector3(0.355, 2.38, -5.63), 46.0, Vector3(0, 0, -1)],
		"cr3": [Vector3(0.35, 2.82, -5.30), Vector3(0.355, 2.38, -5.31), 46.0, Vector3(0, 0, -1)],
		"wl": [Vector3(0.10, 2.86, -5.70), Vector3(-0.42, 2.56, -5.85), 66.0],
		"wr": [Vector3(-0.10, 2.86, -5.70), Vector3(0.42, 2.56, -5.85), 66.0],
		"look_l": [Vector3(0.0, 3.08, -5.55), Vector3(-0.36, 2.45, -5.85), 80.0],
		"look_r": [Vector3(0.0, 3.08, -5.55), Vector3(0.36, 2.45, -5.85), 80.0],
		"grips": [Vector3(-0.08, 2.74, -5.42), Vector3(-0.38, 2.40, -5.74), 44.0],
		"stick": [Vector3(0.18, 2.86, -5.45), Vector3(0.0, 2.40, -5.88), 50.0],
		"back": [Vector3(0.24, 3.10, -6.02), Vector3(0.0, 2.60, -5.0), 70.0],
		"hood": [Vector3(0.28, 3.20, -5.50), Vector3(0.0, 2.85, -6.30), 56.0],
		"arch": [Vector3(0.0, 3.08, -5.55), Vector3(0.0, 3.06, -6.25), 84.0],
		"open": [Vector3(-2.6, 4.3, -8.2), Vector3(0, 2.8, -5.4), 42.0],
	},
	"mig29": {
		"pilot": [Vector3(0.0, 3.02, -4.58), Vector3(0.0, 2.66, -5.2), 86.0],
		"panel": [Vector3(0.0, 2.94, -4.68), Vector3(0.0, 2.58, -5.18), 62.0],
		"tl": [Vector3(-0.18, 2.84, -4.86), Vector3(-0.27, 2.66, -5.16), 50.0],
		"tm": [Vector3(-0.08, 2.70, -4.84), Vector3(-0.10, 2.56, -5.18), 46.0],
		"tr": [Vector3(0.16, 2.72, -4.84), Vector3(0.19, 2.58, -5.18), 46.0],
		"hudb": [Vector3(0.0, 2.95, -4.86), Vector3(0.0, 2.78, -5.2), 52.0],
		"hdd": [Vector3(0.2, 2.9, -4.86), Vector3(0.23, 2.75, -5.2), 44.0],
		"slim": [Vector3(-0.16, 2.72, -4.72), Vector3(-0.33, 2.45, -5.08), 46.0],
		"nav": [Vector3(0.12, 2.68, -4.76), Vector3(0.31, 2.40, -5.08), 42.0],
		"tlp": [Vector3(0.12, 2.84, -4.78), Vector3(0.35, 2.62, -5.12), 44.0],
		"ped": [Vector3(0.0, 2.62, -4.86), Vector3(0.0, 2.36, -5.14), 44.0],
		"cl1": [Vector3(-0.12, 2.72, -4.85), Vector3(-0.36, 2.26, -4.85), 46.0],
		"cl2": [Vector3(-0.12, 2.72, -4.55), Vector3(-0.36, 2.26, -4.55), 46.0],
		"wl": [Vector3(0.0, 2.72, -4.62), Vector3(-0.44, 2.44, -4.62), 62.0],
		"cr1": [Vector3(0.12, 2.72, -4.88), Vector3(0.36, 2.26, -4.88), 46.0],
		"cr2": [Vector3(0.12, 2.72, -4.55), Vector3(0.36, 2.26, -4.55), 46.0],
		"wr": [Vector3(0.0, 2.66, -4.70), Vector3(0.44, 2.42, -4.70), 62.0],
		"look_l": [Vector3(0.04, 3.02, -4.58), Vector3(-0.40, 2.4, -4.86), 78.0],
		"look_r": [Vector3(-0.04, 3.02, -4.58), Vector3(0.40, 2.4, -4.86), 78.0],
		"stick": [Vector3(0.16, 2.7, -4.55), Vector3(0.0, 2.35, -4.95), 50.0],
		"back": [Vector3(0.28, 3.1, -5.05), Vector3(0.0, 2.4, -4.2), 66.0],
		"hood": [Vector3(0.33, 3.15, -4.5), Vector3(0.0, 2.75, -5.3), 60.0],
	},
	"su17": {
		"pilot": [Vector3(0.0, 3.1, -5.18), Vector3(0.0, 2.74, -5.8), 86.0],
		"panel": [Vector3(0.0, 3.02, -5.28), Vector3(0.0, 2.66, -5.78), 62.0],
		"tl": [Vector3(-0.18, 2.92, -5.46), Vector3(-0.27, 2.74, -5.76), 50.0],
		"tm": [Vector3(-0.08, 2.78, -5.44), Vector3(-0.1, 2.64, -5.78), 46.0],
		"tr": [Vector3(0.16, 2.8, -5.44), Vector3(0.19, 2.66, -5.78), 46.0],
		"hudb": [Vector3(0.0, 3.03, -5.46), Vector3(0.0, 2.86, -5.8), 52.0],
		"tv": [Vector3(0.2, 2.98, -5.46), Vector3(0.23, 2.83, -5.8), 44.0],
		"lp": [Vector3(-0.16, 2.8, -5.32), Vector3(-0.33, 2.53, -5.68), 46.0],
		"rp": [Vector3(0.12, 2.76, -5.36), Vector3(0.31, 2.48, -5.68), 42.0],
		"tlp": [Vector3(0.12, 2.92, -5.38), Vector3(0.35, 2.7, -5.72), 44.0],
		"ped": [Vector3(0.0, 2.7, -5.46), Vector3(0.0, 2.44, -5.74), 44.0],
		"cl1": [Vector3(-0.12, 2.8, -5.45), Vector3(-0.36, 2.34, -5.45), 46.0],
		"cl2": [Vector3(-0.12, 2.8, -5.15), Vector3(-0.36, 2.34, -5.15), 46.0],
		"wl": [Vector3(0.0, 2.8, -5.22), Vector3(-0.44, 2.52, -5.22), 62.0],
		"cr1": [Vector3(0.12, 2.8, -5.48), Vector3(0.36, 2.34, -5.48), 46.0],
		"cr2": [Vector3(0.12, 2.8, -5.15), Vector3(0.36, 2.34, -5.15), 46.0],
		"wr": [Vector3(0.0, 2.74, -5.3), Vector3(0.44, 2.5, -5.3), 62.0],
		"look_l": [Vector3(0.04, 3.1, -5.18), Vector3(-0.4, 2.48, -5.46), 78.0],
		"look_r": [Vector3(-0.04, 3.1, -5.18), Vector3(0.4, 2.48, -5.46), 78.0],
		"stick": [Vector3(0.16, 2.78, -5.15), Vector3(0.0, 2.43, -5.55), 50.0],
		"back": [Vector3(0.28, 3.18, -5.65), Vector3(0.0, 2.48, -4.8), 66.0],
		"hood": [Vector3(0.33, 3.23, -5.1), Vector3(0.0, 2.83, -5.9), 60.0],
	},
	"mig23": {
		"pilot": [Vector3(0.0, 2.665, -4.48), Vector3(0.0, 2.43, -5.10), 86.0],
		"panel": [Vector3(0.0, 2.600, -4.62), Vector3(0.0, 2.40, -5.10), 62.0],
		"ped": [Vector3(0.0, 2.50, -4.70), Vector3(0.0, 2.10, -5.05), 56.0],
		"look_l": [Vector3(0.0, 2.665, -4.48), Vector3(-0.32, 2.20, -4.76), 80.0],
		"look_r": [Vector3(0.0, 2.665, -4.48), Vector3(0.32, 2.20, -4.76), 80.0],
		"wl": [Vector3(0.10, 2.60, -4.60), Vector3(-0.34, 2.36, -4.92), 60.0],
		"wr": [Vector3(-0.10, 2.60, -4.60), Vector3(0.34, 2.36, -4.92), 60.0],
		"rear_l": [Vector3(0.10, 2.66, -4.55), Vector3(-0.34, 2.30, -4.45), 62.0],
		"rear_r": [Vector3(-0.10, 2.66, -4.55), Vector3(0.34, 2.30, -4.45), 62.0],
		"stick": [Vector3(0.16, 2.42, -4.55), Vector3(0.0, 2.10, -4.85), 50.0],
		"back": [Vector3(0.22, 2.72, -4.95), Vector3(0.0, 2.25, -4.30), 70.0],
	},
	"f104": {
		"pilot": [Vector3(0.000, 2.265, -5.500), Vector3(0.000, 2.020, -6.150), 86.0],
		"front": [Vector3(0.000, 2.265, -5.500), Vector3(0.000, 2.160, -6.150), 80.0],
		"panel": [Vector3(0.000, 2.160, -5.640), Vector3(0.000, 2.055, -6.110), 60.0],
		"tl": [Vector3(-0.130, 2.130, -5.820), Vector3(-0.190, 2.070, -6.110), 50.0],
		"tm": [Vector3(0.000, 2.130, -5.820), Vector3(0.000, 2.080, -6.110), 50.0],
		"tr": [Vector3(0.130, 2.130, -5.820), Vector3(0.190, 2.070, -6.110), 50.0],
		"ll": [Vector3(-0.130, 2.000, -5.820), Vector3(-0.160, 1.900, -6.110), 48.0],
		"rad": [Vector3(0.000, 1.980, -5.800), Vector3(0.000, 1.870, -6.100), 50.0],
		"lr": [Vector3(0.130, 2.000, -5.820), Vector3(0.160, 1.900, -6.110), 48.0],
		"spw": [Vector3(0.050, 1.900, -5.840), Vector3(0.000, 1.760, -6.060), 44.0],
		"sl": [Vector3(-0.160, 2.000, -5.680), Vector3(-0.320, 1.820, -6.000), 56.0],
		"sr": [Vector3(0.160, 2.000, -5.680), Vector3(0.320, 1.820, -6.000), 56.0],
		"cl1": [Vector3(-0.280, 1.960, -5.700), Vector3(-0.300, 1.650, -5.720), 56.0, Vector3(0, 0, -1)],
		"cl2": [Vector3(-0.280, 1.960, -5.420), Vector3(-0.300, 1.650, -5.440), 56.0, Vector3(0, 0, -1)],
		"cr1": [Vector3(0.280, 1.960, -5.700), Vector3(0.300, 1.650, -5.720), 56.0, Vector3(0, 0, -1)],
		"cr2": [Vector3(0.280, 1.960, -5.400), Vector3(0.300, 1.650, -5.420), 56.0, Vector3(0, 0, -1)],
		"look_l": [Vector3(0.000, 2.265, -5.500), Vector3(-0.320, 1.700, -5.780), 80.0],
		"look_r": [Vector3(0.000, 2.265, -5.500), Vector3(0.320, 1.700, -5.780), 80.0],
		"wl": [Vector3(0.100, 2.180, -5.520), Vector3(-0.340, 1.980, -5.850), 60.0],
		"wr": [Vector3(-0.100, 2.180, -5.520), Vector3(0.340, 1.980, -5.850), 60.0],
		"stick": [Vector3(0.160, 2.000, -5.640), Vector3(0.000, 1.650, -5.920), 50.0],
		"grip": [Vector3(-0.100, 1.960, -5.500), Vector3(-0.280, 1.740, -5.720), 50.0],
		"back": [Vector3(0.220, 2.300, -6.000), Vector3(0.000, 1.850, -5.350), 70.0],
		"freq": [Vector3(-0.22, 2.17, -5.84), Vector3(-0.275, 2.135, -6.09), 34.0],
		"hood": [Vector3(0.280, 2.500, -5.550), Vector3(0.000, 2.100, -6.200), 56.0],
	},
	"f16": {
		"pilot": [Vector3(0.0, 2.76, -4.30), Vector3(0.0, 2.45, -4.92), 85.0],
		"panel": [Vector3(0.0, 2.72, -4.32), Vector3(0.0, 2.24, -4.90), 56.0],
		"icp": [Vector3(0.0, 2.52, -4.62), Vector3(0.0, 2.36, -4.92), 50.0],
		"left": [Vector3(-0.22, 2.42, -4.50), Vector3(-0.23, 2.27, -4.90), 48.0],
		"right": [Vector3(0.22, 2.42, -4.50), Vector3(0.23, 2.27, -4.90), 48.0],
		"ped": [Vector3(0.0, 2.45, -4.50), Vector3(0.0, 2.17, -4.86), 44.0],
		"laux": [Vector3(-0.24, 2.48, -4.55), Vector3(-0.32, 2.09, -4.70), 52.0],
		"raux": [Vector3(0.20, 2.48, -4.55), Vector3(0.32, 2.09, -4.70), 52.0],
		"cl1": [Vector3(-0.20, 2.42, -4.42), Vector3(-0.32, 2.04, -4.42), 52.0, Vector3(-1, 0, 0)],
		"cl2": [Vector3(-0.20, 2.42, -4.10), Vector3(-0.32, 2.04, -4.10), 52.0, Vector3(-1, 0, 0)],
		"cl3": [Vector3(-0.20, 2.42, -3.85), Vector3(-0.32, 2.04, -3.85), 52.0, Vector3(-1, 0, 0)],
		"cr1": [Vector3(0.20, 2.42, -4.28), Vector3(0.32, 2.04, -4.28), 52.0, Vector3(1, 0, 0)],
		"cr2": [Vector3(0.20, 2.42, -4.00), Vector3(0.32, 2.04, -4.00), 52.0, Vector3(1, 0, 0)],
		"look_l": [Vector3(0.0, 2.76, -4.30), Vector3(-0.32, 2.08, -4.35), 70.0],
		"look_r": [Vector3(0.0, 2.76, -4.30), Vector3(0.32, 2.08, -4.35), 70.0],
		"grip": [Vector3(-0.05, 2.55, -4.12), Vector3(-0.34, 2.14, -4.46), 44.0],
		"stick": [Vector3(0.05, 2.55, -4.12), Vector3(0.32, 2.16, -4.48), 44.0],
		"back": [Vector3(0.30, 3.05, -4.95), Vector3(0.0, 2.2, -4.15), 66.0],
		"hood": [Vector3(0.35, 3.0, -4.35), Vector3(0.0, 2.5, -4.95), 56.0],
	},
}
var id := "uh60"


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := Array(OS.get_cmdline_user_args())
	if not args.is_empty():
		id = args.pop_front()
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	var def := AircraftDef.by_id(id)
	var heli := (load(def.model_path) as PackedScene).instantiate() as Node3D
	root.add_child(heli)
	for n in def.full_pit_hides + Array(def.cockpit_hide) + ["UH60_Glass"]:
		var h := heli.find_child(n, true, false) as Node3D
		if h: h.visible = false
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup(id, load(PitModel.model_path(id)), load("res://models/pits/%s.png" % id))
	var val := {"displays": 1.0, "ias": 104.0, "ralt": 260.0, "alt": 1480.0, "vvi": 1.0, "pitch": 4.0, "roll": -8.0, "hsi_card": 40.0, "stab": 12.0,
		"nr": 100.0, "np1": 100.0, "np2": 99.0, "tq1": 62.0, "tq2": 60.0, "fuel1": 1100.0, "fuel2": 1080.0, "xm_t": 70.0, "xm_p": 50.0, "ot1": 80.0, "ot2": 84.0,
		"op1": 60.0, "op2": 58.0, "tgt1": 640.0, "tgt2": 652.0, "ng1": 91.0, "ng2": 92.0, "fuel_total": 2180.0, "clock_h": 14.0, "clock_m": 25.0, "ralt_dig": 260.0, "dme10": 63.0,
		"flares_left": 30.0, "chaff_left": 30.0, "baro": 2992.0, "aux_zero": 0.0, "brg1": 330.0, "p_hdg_bug": 20.0, "c_hdg_bug": 20.0, "p_course": 330.0, "c_course": 330.0,
		"n2": 66.0, "torque": 30.0, "n1": 91.0, "egt": 5.2, "fuel_psi": 18.0, "fuel_lb": 11.0, "eng_psi": 90.0, "eng_c": 75.0, "xm_psi": 50.0, "xm_c": 70.0, "load_m": 0.4, "load_s": 0.1, "volt_dc": 28.0, "volt_ac": 115.0,
		"brg2": 60.0, "obs": 300.0, "cdi": 0.3, "gs": -0.4, "cdi_to": 1.0, "slip": 0.2, "turn": 0.5, "clk_m": 25.0, "clk_h": 2.4, "clk_s": 40.0, "vhf_khz": 125675.0, "nav_khz": 11230.0, "uhf_khz": 25500.0, "adf_khz": 412.0, "uhf_ch": 1.0,
		"fm_d0": 3.0, "fm_d1": 6.0, "fm_d2": 0.0, "fm_d3": 5.0, "collective": 0.0}
	val["nr"] = 320.0 if id == "uh1b" else 100.0
	pit.pose_controls({"batt": 1.0, "gen1": 2.0, "gen2": 2.0, "pcl1": 1.0, "pcl2": 2.0}, 0.0)
	pit.pose_readings(val)
	var lit := {}
	if "moved" in args:                   # every control at its other end, every lamp lit: does anything run into something?
		args.erase("moved")
		var ends := {}
		for it: Dictionary in pit.items:
			if it.has("pos"): ends[it["id"]] = float(it["pos"].size() - 1) if float(it.get("start", 0)) < 0.5 else 0.0
			elif it["kind"] in ["button", "throttle"]: ends[it["id"]] = 1.0
			elif it["kind"] == "knob": ends[it["id"]] = 0.0 if float(it.get("start", 0)) > 0.5 else 1.0
			if it["kind"] == "lamp" or it.has("lamp"): lit[it.get("lamp", it["id"])] = 1.0
		for k: String in ends: pit.moved(k)
		for i in 40: pit.pose_controls(ends, 0.2)
	for k in ["C_APU_ON", "C_1_GEN", "C_BATT_LOW_CHARGE", "p_MC", "SAS1", "SAS2", "FPS", "TRIM", "BOOST", "C_PARKING_BRAKE_ON"]: lit[k] = 1.0
	pit.pose_lamps(lit)
	pit.light(Vector3.ZERO, Vector3(0.62, 1.0, 0.72))
	pit.flush()
	if pit.screens:
		pit.screens.material_override = StandardMaterial3D.new()
		(pit.screens.material_override as StandardMaterial3D).albedo_color = Color(0.02, 0.05, 0.03)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 150, 0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	root.add_child(sun)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.6, 0.72, 0.85)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.8, 0.86, 0.95)
	we.environment.ambient_light_energy = 0.9
	we.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(we)
	var cam := Camera3D.new()
	cam.near = 0.03
	root.add_child(cam)
	cam.current = true
	for v: String in VIEWS[id]:
		if not args.is_empty() and not v in args:
			continue
		var s: Array = VIEWS[id][v]
		cam.position = s[0]
		var up := Vector3.UP if absf((s[1] - s[0]).normalized().y) < 0.93 else Vector3(0, 0, 1)
		cam.look_at(s[1], s[3] if s.size() > 3 else up)
		cam.fov = s[2]
		for i in 3:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("/tmp/shots/%s_%s.png" % [id, v])
	quit()
