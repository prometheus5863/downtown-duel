extends MeshInstance3D
## Water of a river: a ribbon along `points` (x, y, z), shallow enough to wade. UV.x = -1..1 across, UV.y = metres along.

@export var points: PackedVector3Array = []
@export var width := 9.0
@export var material: Material


func _ready() -> void:
	var c := Curve3D.new()
	for i in points.size():
		var t := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]) / 6.0
		c.add_point(points[i], -t, t)
	var ln := c.get_baked_length()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var steps := int(ln / 4.0)
	for i in steps + 1:
		var d := ln * i / steps
		var p := c.sample_baked(d)
		var f := c.sample_baked(minf(d + 1.0, ln)) - c.sample_baked(maxf(d - 1.0, 0.0))
		var side := Vector3(-f.z, 0, f.x).normalized() * width * 0.5 * (1.0 + 0.18 * sin(d * 0.07) + 0.1 * sin(d * 0.19))
		for s in [-1.0, 1.0]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(s, d))
			st.add_vertex(p + side * s)
	mesh = st.commit()
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
