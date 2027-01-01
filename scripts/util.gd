class_name Util
extends RefCounted
## Kleine Helfer für die einfache Platzhalter-Grafik.


static func mat(color: Color, roughness := 0.85, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


static func box(parent: Node, size: Vector3, center: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = material
	mi.position = center
	parent.add_child(mi)
	return mi


static func sphere(parent: Node, radius: float, center: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	mi.mesh = s
	mi.material_override = material
	mi.position = center
	parent.add_child(mi)
	return mi


## Zylinder von a nach b (Koordinaten im Raum des Elternknotens).
static func beam(parent: Node, a: Vector3, b: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = 1.0
	c.radial_segments = 8
	c.rings = 1
	mi.mesh = c
	mi.material_override = material
	parent.add_child(mi)
	place_beam(mi, a, b)
	return mi


## Transform für einen Einheitszylinder (Radius 1, Höhe 1) als Stab von a nach b.
static func beam_transform(a: Vector3, b: Vector3, radius: float) -> Transform3D:
	var axis := b - a
	var length := maxf(axis.length(), 0.0001)
	var up := axis / length
	var ref := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x := up.cross(ref).normalized()
	var z := x.cross(up)
	return Transform3D(Basis(x * radius, up * length, z * radius), (a + b) * 0.5)


static func place_beam(mi: Node3D, a: Vector3, b: Vector3) -> void:
	var axis := b - a
	var length := axis.length()
	if length < 0.0001:
		mi.visible = false
		return
	mi.visible = true
	var up := axis / length
	var ref := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x := up.cross(ref).normalized()
	var z := x.cross(up)
	mi.transform = Transform3D(Basis(x, up * length, z), (a + b) * 0.5)


## Spiegelung einer Reflection Probe dämpfen (v = 0 aus … 1 voll), das Umgebungslicht der Probe bleibt.
## Seit Godot 4.8 mischt `intensity` unter 1 den Himmel dazu (Metall im Shop wurde blau, Features nachts schwarz).
## Darum läuft die Probe voll, und eine etwas kleinere schwarze (kleinere kommen zuerst dran) nimmt den Rest weg.
## Compatibility (Web) kennt keine Reihenfolge und nur zwei Probes je Netz: dort dämpft der Shader (RADIANCE; feature_reflect, spiegel).
static func probe_dim(p: ReflectionProbe, v: float) -> void:
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		p.intensity = 1.0
		return
	var black := p.get_node_or_null("Schwarz") as ReflectionProbe
	if black == null:
		black = ReflectionProbe.new()
		black.name = "Schwarz"
		black.interior = true                            # ohne Himmel und ohne Netze: Hintergrundfarbe = schwarz (project.godot)
		black.cull_mask = 0
		black.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		black.size = p.size * 0.998
		black.blend_distance = p.blend_distance
		black.update_mode = ReflectionProbe.UPDATE_ONCE
		p.add_child(black)
	black.reflection_mask = p.reflection_mask
	black.intensity = 1.0 - minf(v, 1.0)
	p.intensity = maxf(v, 1.0)
