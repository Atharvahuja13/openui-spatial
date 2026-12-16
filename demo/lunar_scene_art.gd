extends RefCounted

## Authentic geometry, physically shaded materials, and authored composition.
## No screenshots or labels from a design mockup are baked into the interface.

static func environment(root: Node3D) -> void:
	var world := WorldEnvironment.new()
	world.name = "LunarLight"
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("#10141b")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("#d6e4f2")
	e.ambient_light_energy = 0.27
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world.environment = e
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "LowLunarSun"
	sun.position = Vector3(-5.2, 6.1, 3.6)
	sun.light_color = Color("#f2f5f9")
	sun.light_energy = 1.32
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	sun.directional_shadow_blend_splits = true
	root.add_child(sun)
	sun.look_at(Vector3.ZERO, Vector3.UP)
	var bounce := OmniLight3D.new()
	bounce.name = "RegolithBounce"
	bounce.position = Vector3(4.1, 1.25, 2.6)
	bounce.light_color = Color("#c1d3e5")
	bounce.light_energy = 0.45
	bounce.omni_range = 11.0
	root.add_child(bounce)

	var soil := mat("#9ca7b7", 0.98)
	var albedo := "res://assets/lunar_regolith/albedo_1k.jpg"
	var generated := "res://assets/lunar_regolith/regolith_albedo.png"
	# The import keeps the original albedo and builds mipmaps. Load the
	# texture resource normally so this path also works inside an export.
	var source: Texture2D = null
	if ResourceLoader.exists(generated):
		source = load(generated) as Texture2D
	var uses_generated := source != null
	soil.albedo_texture = source if uses_generated else load(albedo)
	if uses_generated:
		soil.albedo_color = Color("#b7bac0")
	soil.normal_enabled = true
	soil.normal_texture = load("res://assets/lunar_regolith/normal_gl_1k.png")
	soil.normal_scale = 0.22 if uses_generated else 0.36
	soil.roughness_texture = load("res://assets/lunar_regolith/roughness_1k.jpg")
	soil.uv1_scale = Vector3(1.0, 1.0, 1.0)
	soil.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	soil.vertex_color_use_as_albedo = true
	var ground := MeshInstance3D.new()
	ground.name = "MoonSurface"
	ground.mesh = terrain()
	ground.material_override = soil
	root.add_child(ground)
	place_rocks(root)


static func height(x: float, z: float) -> float:
	var flat := smoothstep(2.5, 5.9, Vector2(x, z).length())
	var lit := 0.17 * sin(0.81 * x - 0.58 * z) + 0.07 * cos(1.71 * x + 0.71 * z)
	lit += 0.045 * cos(4.8 * x - 2.6 * z) + 0.032 * sin(6.3 * x + 5.7 * z)
	var bowl := Vector2(x + 3.2, z + 3.65).length()
	lit += 0.16 * exp(-pow((bowl - 1.55) / 0.38, 2.0)) - 0.21 * exp(-pow(bowl / 1.1, 2.0))
	lit += 1.9 * exp(-pow((z + 16.0 + 1.8 * sin(0.29 * x + 0.4)) / 3.5, 2.0)) * (0.72 + 0.17 * sin(x * 0.88 + 1.0) + 0.11 * cos(x * 0.46))
	lit += 3.2 * exp(-pow((z + 26.0 + 2.2 * sin(0.16 * x)) / 5.4, 2.0)) * (0.65 + 0.24 * sin(x * 0.38) + 0.10 * cos(x * 0.91))
	return -0.025 + lit * flat


static func terrain() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 164
	var nz := 134
	var step := 0.35
	for zi in range(nz + 1):
		var z := -36.0 + float(zi) * step
		for xi in range(nx + 1):
			var x := -0.5 * float(nx) * step + float(xi) * step
			var dhx := (height(x + 0.12, z) - height(x - 0.12, z)) / 0.24
			var dhz := (height(x, z + 0.12) - height(x, z - 0.12)) / 0.24
			var tone := 0.79 + 0.13 * cos(x * .38 + z * .51) * sin(z * .43 - .8) + 0.06 * sin(x * 2.2 - z * .85)
			st.set_color(Color(tone, tone, tone, 1.0))
			st.set_normal(Vector3(-dhx, 1.0, -dhz).normalized())
			st.set_uv(Vector2(x, z) * 0.55)
			st.add_vertex(Vector3(x, height(x, z), z))
	for zi in nz:
		for xi in nx:
			var a := zi * (nx + 1) + xi
			var b := a + 1
			var c := a + nx + 1
			var d := c + 1
			for i: int in [a, b, c, b, d, c]:
				st.add_index(i)
	st.generate_tangents()
	return st.commit()


static func place_rocks(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 228184
	var variants: Array[ArrayMesh] = []
	for choice in range(4):
		var hull := SurfaceTool.new()
		hull.begin(Mesh.PRIMITIVE_TRIANGLES)
		var top := Vector3(.11, .64, -.10) * (1.0 + choice * .1)
		var top_ring: Array[Vector3] = []
		var low_ring: Array[Vector3] = []
		hull.set_smooth_group(0)
		for i in range(11):
			var a := float(i) * TAU / 11.0 + rng.randf_range(-.12, .12)
			var dir := Vector3(cos(a), 0, sin(a))
			var r := rng.randf_range(.65, .99)
			top_ring.append(dir * r * .79 + Vector3(0, rng.randf_range(.27, .54), 0))
			low_ring.append(dir * r + Vector3(0, rng.randf_range(-.13, .06), 0))
		for i in range(11):
			var j := (i + 1) % 11
			for tri in [[top, top_ring[i], top_ring[j]], [top_ring[i], low_ring[i], top_ring[j]], [top_ring[j], low_ring[i], low_ring[j]]]:
				for point: Vector3 in tri:
					hull.set_uv(Vector2(point.x + .42 * point.y, point.z + .21 * point.y) * .29)
					hull.add_vertex(point)
		hull.generate_normals()
		hull.generate_tangents()
		var model := hull.commit()
		var material := mat(["#73777b", "#838385", "#656970", "#777778"][choice], .98)
		material.albedo_texture = load("res://assets/lunar_regolith/albedo_1k.jpg")
		material.normal_enabled = true
		material.normal_texture = load("res://assets/lunar_regolith/normal_gl_1k.png")
		material.normal_scale = .23
		material.uv1_triplanar = true
		material.uv1_world_triplanar = true
		material.uv1_scale = Vector3(.85,.85,.85)
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		model.surface_set_material(0, material)
		variants.append(model)
	for choice in variants.size():
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = variants[choice]
		var stones: Array[Transform3D] = []
		for index in range(107):
			var x := rng.randf_range(-17.0, 17.0)
			var z := rng.randf_range(-22.0, 7.2)
			if Vector2(x - 1.55, z).length() < 1.52:
				continue
			var size := 0.038 + pow(rng.randf(), 3.0) * 0.39
			var basis := Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled(Vector3(size * rng.randf_range(0.8, 1.4), size, size))
			stones.append(Transform3D(basis, Vector3(x, height(x, z) - .018, z)))
		multi.instance_count = stones.size()
		for i in range(stones.size()):
			multi.set_instance_transform(i, stones[i])
		var model := MultiMeshInstance3D.new()
		model.name = "BrokenRegolith_%d" % choice
		model.multimesh = multi
		root.add_child(model)
	var boulder_positions := [Vector3(-3.65,0,-1.20), Vector3(3.85,0,-1.55), Vector3(3.28,0,-4.2), Vector3(-4.65,0,-6.5), Vector3(5.45,0,-7.3), Vector3(-.45,0,-6.6)]
	for i in range(boulder_positions.size()):
		var p: Vector3 = boulder_positions[i]
		p.y = height(p.x, p.z) - 0.045
		var rock := piece(root, "BasaltOutcrop%d" % i, variants[i % variants.size()], p, null)
		var s := [0.65, 0.70, 1.15, 0.94, 1.3, 0.46][i] as float
		rock.scale = Vector3(s * 1.48, s, s)
		rock.rotation.y = float(i) * 1.22


static func build_vehicle(root: Node3D) -> Dictionary:
	var rover := Node3D.new()
	rover.name = "ARES_Rover"
	rover.position = Vector3(1.39, 0.0, -0.05)
	rover.rotation_degrees.y = -34
	root.add_child(rover)
	var silver := mat("#acb7bd", .37, .37)
	var cool := mat("#384658", .43, .33)
	var cobalt := mat("#253447", .47, .27)
	var steel := mat("#909699", .31, .58)
	var dark := mat("#22262a", .55, .33)
	var rubber := mat("#252627", .89)
	var tread := mat("#363735", .82)
	var bolt := mat("#a4a39c", .29, .48)
	var gold := mat("#a98752", .44, .52)
	var solar := mat("#172c42", .24, .44)
	var lens := mat("#0b1b26", .18, .31)
	var dark_lens := mat("#09141b", .23, .55)
	var cyan := emit("#7de5dd", .8)
	var amber := emit("#ffb650", .55)
	var ivory := emit("#cacbc5", .30)
	var casing := mat("#a6adb0", .62, .12)

	rounded(rover, "SealedChassis", Vector3(1.35,.39,1.70), Vector3(0,.62,-.05), silver, .09)
	rounded(rover, "LowerRailFrame", Vector3(1.27,.15,1.62), Vector3(0,.424,-.05), dark,.043)
	rounded(rover, "InstrumentDeck", Vector3(1.23,.10,1.52), Vector3(0,.84,-.08), cobalt,.035)
	rounded(rover, "FrontShield", Vector3(1.14,.26,.17), Vector3(0,.63,.855), cool,.045)
	rounded(rover, "RearHatch", Vector3(1.05,.19,.10), Vector3(0,.63,-.906), dark,.034)
	rounded(rover, "SpectrometerHousing", Vector3(.63,.19,.48), Vector3(-.27,.986,-.49), casing,.04)
	rounded(rover, "AntennaTray", Vector3(.43,.12,.48), Vector3(.36,.95,-.52), silver,.04)
	for i in range(5):
		rounded(rover, "CoolerVane", Vector3(.36,.026,.028), Vector3(-.30,1.089,-.66+float(i)*.085), dark,.008)
	for side: float in [-1.0,1.0]:
		rounded(rover, "SideShield", Vector3(.075,.24,1.23), Vector3(side*.679,.67,-.04), cool,.021)
		rounded(rover, "Heatpipe", Vector3(.055,.051,1.20), Vector3(side*.699,.817,-.038), steel,.013)
		for k in range(5):
			rounded(rover, "SideVane", Vector3(.026,.105,.026), Vector3(side*.723,.67,-.38+float(k)*.13), steel,.006)
		for z: float in [-.63,.58]:
			cyl(rover,"CaseFastener",.026,.015,Vector3(side*.722,.748,z),bolt).rotation.z=PI*.5
		bar(rover, "RockerBogie", Vector3(side*.54,.55,-.70), Vector3(side*.89,.33,.72), .045, dark)
		for sign_z: float in [-1.0, 1.0]:
			bar(rover, "SuspensionWishbone", Vector3(side*.60,.50,sign_z*.38), Vector3(side*.77,.31,sign_z*.81), .038, steel)
			bar(rover, "ShockPiston", Vector3(side*.60,.71,sign_z*.50), Vector3(side*.78,.35,sign_z*.70), .027, silver)
			bar(rover, "ShockCylinder", Vector3(side*.60,.71,sign_z*.50), Vector3(side*.69,.52,sign_z*.61), .044, dark)
		bar(rover, "CableHarness", Vector3(side*.685,.79,-.72), Vector3(side*.69,.83,.38), .014, rubber)
		rounded(rover, "FrontLightFrame", Vector3(.21,.117,.095), Vector3(side*.45,.72,.944), dark,.022)
		rounded(rover, "FrontLightDiffuser", Vector3(.15,.062,.02), Vector3(side*.45,.724,.993), ivory,.011)
		rounded(rover, "AmberStatusLight", Vector3(.073,.047,.02), Vector3(side*.45,.56,.946), amber,.01)
	rounded(rover, "EquipmentBadge", Vector3(.25,.076,.03), Vector3(.0,.706,.95), silver,.01)
	var nameplate := Label3D.new()
	nameplate.name = "ChassisMarking"
	nameplate.text = "ARES 07"
	nameplate.font_size = 31
	nameplate.pixel_size = .002
	nameplate.modulate = Color("#202630")
	nameplate.outline_size = 0
	nameplate.position = Vector3(.0,.706,.977)
	rover.add_child(nameplate)

	var wheels: Array[MeshInstance3D] = []
	for side: float in [-1.0,1.0]:
		for z: float in [-.82,.0,.74]:
			wheels.append(wheel(rover, Vector3(side*.85,.315,z), side, rubber,tread, steel,dark,bolt))
	rounded(rover, "PanelTray", Vector3(.79,.035,.62), Vector3(.27,.905,.32), steel,.014)
	for col in range(4):
		for line in range(3):
			rounded(rover, "PhotovoltaicCell", Vector3(.186,.014,.191), Vector3(.27 + (float(col)-1.5)*.195,.93,.32+(float(line)-1.0)*.200), solar,.005)
	for i in range(2):
		bar(rover,"MastCrossbrace",Vector3(-.42 + float(i)*.19,.86,-.13),Vector3(-.31,1.20,-.19),.018,steel)
	cyl(rover, "MastBaseCollar", .13, .10, Vector3(-.31,.955,-.17),dark)
	cyl(rover, "ActuatorMastLower", .039, .42, Vector3(-.31,1.16,-.17),steel)
	cyl(rover, "ActuatorMastUpper", .028, .32, Vector3(-.31,1.45,-.17),silver)
	cyl(rover, "MastGimbal", .055, .093, Vector3(-.31,1.617,-.17),cobalt)
	bar(rover,"CommunicationsAntenna",Vector3(.43,.995,-.57),Vector3(.51,1.52,-.68),.011,dark)
	cyl(rover, "AntennaTip", .016, .046, Vector3(.51,1.515,-.682),ivory)
	var scan := Node3D.new()
	scan.name = "RotatingScanner"
	scan.position = Vector3(-.31,1.67,-.17)
	rover.add_child(scan)
	rounded(scan, "StereoNavHousing", Vector3(.45,.157,.195), Vector3.ZERO,cool,.032)
	rounded(scan, "InstrumentShroud", Vector3(.41,.022,.16), Vector3(0,.086,-.02),silver,.009)
	for eye: float in [-.142,.142]:
		cyl(scan,"NavCamBezel",.047,.035,Vector3(eye,-.007,.105),steel).rotation.x=PI*.5
		cyl(scan,"StereoOptic",.030,.022,Vector3(eye,-.007,.125),dark_lens).rotation.x=PI*.5
		cyl(scan,"StereoGlass",.020,.008,Vector3(eye,-.008,.139),lens).rotation.x=PI*.5
	rounded(scan,"ScannerStatus",Vector3(.078,.014,.012),Vector3(0,.023,.114),cyan,.004)
	var scanner_light := OmniLight3D.new()
	scanner_light.name = "ScannerGlow"
	scanner_light.position = Vector3(.0,.02,.22)
	scanner_light.light_color = Color("#72e2f0")
	scanner_light.light_energy = .95
	scanner_light.omni_range = 1.0
	scanner_light.visible = false
	scan.add_child(scanner_light)
	var sample_arm := Node3D.new()
	sample_arm.name = "SamplingArm"
	rover.add_child(sample_arm)
	rounded(sample_arm, "ShoulderHousing", Vector3(.28,.18,.22), Vector3(.35,.54,1.00),cool,.043)
	bar(sample_arm, "SamplingBoomA", Vector3(.35,.53,.99),Vector3(.44,.42,1.26), .046, silver)
	bar(sample_arm, "SamplingBoomB", Vector3(.44,.42,1.26),Vector3(.55,.27,1.38), .033, steel)
	rounded(sample_arm, "SampleCup", Vector3(.137,.105,.16), Vector3(.55,.24,1.40),gold,.025)
	var note := Label3D.new()
	note.name = "MissionNote3D"
	note.text = "FIELD NOTE  /  awaiting stream"
	note.font_size = 36
	note.pixel_size = .00255
	note.modulate = Color("#edffff")
	note.outline_size = 3
	note.outline_modulate = Color("#111d28")
	note.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	note.position = Vector3(1.07,.263,1.25)
	note.no_depth_test = true
	rover.add_child(note)
	_note_badge_plates(note)
	set_note(note, "awaiting stream")
	return {"rover":rover, "wheels":wheels, "scanner":scan, "light":scanner_light, "note":note}


static func _note_badge_plates(note: Label3D) -> void:
	for plate_name in ["BadgeOutline","BadgeFill"]:
		var plate := QuadMesh.new()
		plate.size = Vector2(1.1,.150)
		var style := StandardMaterial3D.new()
		style.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		style.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		style.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		style.no_depth_test = true
		style.render_priority = -3 if plate_name == "BadgeOutline" else -2
		style.albedo_color = Color("#526978") if plate_name == "BadgeOutline" else Color("#101922f4")
		var node := piece(note,plate_name,plate,Vector3.ZERO,style)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func set_note(note: Label3D, value: String) -> void:
	var content := value.strip_edges()
	if content.length() > 24:
		content = content.left(23) + "…"
	note.text = "FIELD NOTE  /  " + content
	var width := clampf(float(note.text.length())*.053, .94, 1.98)
	var border := note.get_node("BadgeOutline") as MeshInstance3D
	var fill := note.get_node("BadgeFill") as MeshInstance3D
	(border.mesh as QuadMesh).size = Vector2(width + .026,.165)
	(fill.mesh as QuadMesh).size = Vector2(width + .014,.153)


static func wheel(root:Node3D, at:Vector3, side:float, tire:Material, tread:Material, steel:Material, dark:Material, bolt_mat:Material) -> MeshInstance3D:
	var tire_body := CylinderMesh.new()
	tire_body.top_radius = .296
	tire_body.bottom_radius = .296
	tire_body.height = .249
	tire_body.radial_segments = 40
	tire_body.rings = 2
	var body := piece(root, "Wheel", tire_body, at, tire)
	body.rotation.z = PI *.5
	var shoulder := TorusMesh.new()
	shoulder.inner_radius = .236
	shoulder.outer_radius = .315
	shoulder.rings = 40
	shoulder.ring_segments = 10
	for y: float in [-.117,.117]:
		piece(body, "WheelShoulder", shoulder, Vector3(0,y,0), tire)
	var y_out := -side
	cyl(body,"HubFlange",.183,.026,Vector3(0,y_out*.136,0),steel)
	cyl(body,"HubWell",.147,.016,Vector3(0,y_out*.154,0),dark)
	cyl(body,"AxleCap",.072,.036,Vector3(0,y_out*.173,0),steel)
	for i in range(6):
		var theta := float(i)*TAU/6.0
		cyl(body,"HubBolts",.014,.021,Vector3(cos(theta)*.116,y_out*.168,sin(theta)*.116),bolt_mat)
	var block := BoxMesh.new()
	block.size = Vector3(.047,.077,.024)
	block.material = tread
	var tm := MultiMesh.new()
	tm.transform_format = MultiMesh.TRANSFORM_3D
	tm.mesh = block
	tm.instance_count = 64
	for i in range(32):
		for track in range(2):
			var theta := (float(i) + .30 * float(track)) * TAU / 32.0
			var basis := Basis(Vector3.UP,theta) * Basis(Vector3.FORWARD, .15 if track == 0 else -.15)
			tm.set_instance_transform(i*2+track, Transform3D(basis, Basis(Vector3.UP,theta)*Vector3(0, -.055+float(track)*.11,.302)))
	var tread_blocks := MultiMeshInstance3D.new()
	tread_blocks.name = "ChevronTreads"
	tread_blocks.multimesh = tm
	body.add_child(tread_blocks)
	return body


static func panel_frame(parent: Node3D, size: Vector2) -> void:
	var backing := mat("#101822",.79)
	backing.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rounded(parent,"InstrumentFrame",Vector3(size.x+.10,size.y+.10,.047),Vector3(0,0,-.035),backing,.023).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var edge := mat("#5c778d",.76)
	edge.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for y: float in [-1.0,1.0]:
		rounded(parent,"FrameEdge",Vector3(size.x+.035,.012,.014),Vector3(0,y*(size.y*.5+.025),-.004),edge,.005).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for x: float in [-1.0,1.0]:
		rounded(parent,"FrameEdge",Vector3(.012,size.y+.034,.014),Vector3(x*(size.x*.5+.026),0,-.004),edge,.005).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func rounded(parent: Node3D,n:String,s:Vector3,p:Vector3,m:Material,r:float)->MeshInstance3D:
	return piece(parent,n,rounded_mesh(s,r),p,m)


static func rounded_mesh(s:Vector3,r:float)->ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := s * .5
	var radius := minf(r, minf(half.x,minf(half.y,half.z)) * .93)
	var core := half - Vector3.ONE * radius
	for axis in range(3):
		var a := (axis + 1)%3
		var b := (axis + 2)%3
		var coords_a := [-half[a], -half[a]+radius*.34, -core[a], core[a], half[a]-radius*.34, half[a]]
		var coords_b := [-half[b], -half[b]+radius*.34, -core[b], core[b], half[b]-radius*.34, half[b]]
		for face:float in [-1.0,1.0]:
			for row in range(5):
				for col in range(5):
					var indices := [Vector2i(col,row),Vector2i(col+1,row),Vector2i(col,row+1),Vector2i(col+1,row+1)]
					var pts: Array[Vector3]=[]
					var ns: Array[Vector3]=[]
					for idx:Vector2i in indices:
						var v:=Vector3.ZERO
						v[axis]=face*half[axis]
						v[a]=coords_a[idx.x]
						v[b]=coords_b[idx.y]
						var origin := v.clamp(-core,core)
						var normal := (v-origin).normalized()
						pts.append(origin+normal*radius)
						ns.append(normal)
					var order := [0,2,1,1,2,3] if face>0 else [0,1,2,1,3,2]
					for idx:int in order:
						st.set_normal(ns[idx])
						st.add_vertex(pts[idx])
	return st.commit()


static func bar(parent:Node3D,n:String,a:Vector3,b:Vector3,r:float,m:Material)->MeshInstance3D:
	var inst := cyl(parent,n,r,a.distance_to(b),(a+b)*.5,m)
	var direction := (b-a).normalized()
	inst.quaternion = Quaternion(Vector3.UP,direction)
	return inst


static func cyl(parent:Node3D,n:String,r:float,h:float,p:Vector3,m:Material)->MeshInstance3D:
	var mesh:=CylinderMesh.new()
	mesh.top_radius=r
	mesh.bottom_radius=r
	mesh.height=h
	mesh.radial_segments=20
	return piece(parent,n,mesh,p,m)


static func piece(parent:Node3D,n:String,mesh:Mesh,p:Vector3,m:Material)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name=n
	node.mesh=mesh
	node.position=p
	node.material_override=m
	parent.add_child(node,true)
	return node


static func mat(hex:String,roughness:float,metallic:=0.0)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=Color(hex)
	m.roughness=roughness
	m.metallic=metallic
	return m


static func emit(hex:String,energy:float)->StandardMaterial3D:
	var m:=mat(hex,.31)
	m.emission_enabled=true
	m.emission=Color(hex)
	m.emission_energy_multiplier=energy
	return m
