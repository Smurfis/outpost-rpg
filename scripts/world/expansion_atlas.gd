extends Window
signal destination(x: int,z: int)
const Data = preload("res://scripts/world/expansion_terrain_data.gd")
const PIXELS := 72
const SAFE := 999999999900000
var data := Data.new()
var cx: int
var cz: int
var stride := 256
var picture: TextureRect
var info: Label

func configure(seed_value: int,x: int,z: int) -> void:
	data = Data.new(seed_value)
	cx = x
	cz = z

func _ready() -> void:
	title = "Outpost world atlas"
	close_requested.connect(queue_free)
	var root := PanelContainer.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col := VBoxContainer.new()
	root.add_child(col)
	info = Label.new()
	col.add_child(info)
	picture = TextureRect.new()
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.custom_minimum_size.y = 120
	col.add_child(picture)
	var legend := Label.new()
	legend.text = "Blue ocean | Green forest | Sand desert | Grey mountains | White snow"
	col.add_child(legend)
	var row := HBoxContainer.new()
	col.add_child(row)
	_button(row,"W",func(): _pan(-1,0))
	_button(row,"E",func(): _pan(1,0))
	_button(row,"N",func(): _pan(0,-1))
	_button(row,"S",func(): _pan(0,1))
	_button(row,"Zoom +",_zoom_in)
	_button(row,"Zoom -",_zoom_out)
	_button(row,"Travel here",_travel)
	_refresh()

func _button(parent: HBoxContainer,label_text: String,action: Callable) -> void:
	var button := Button.new()
	button.text = label_text
	button.custom_minimum_size.y = 40
	button.pressed.connect(action)
	parent.add_child(button)

func _pan(dx: int,dz: int) -> void:
	cx = clampi(cx+dx*stride*36,-SAFE,SAFE)
	cz = clampi(cz+dz*stride*36,-SAFE,SAFE)
	_refresh()

func _refresh() -> void:
	var img := Image.create_empty(PIXELS,PIXELS,false,Image.FORMAT_RGB8)
	for z in range(PIXELS):
		for x in range(PIXELS):
			var sample := data.column(cx+(x-36)*stride,cz+(z-36)*stride)
			var color := data.color_at(sample)
			if int(sample["height"]) < Data.SEA: color = Color("#326d98")
			img.set_pixel(x,z,color)
	for i in range(-2,3):
		img.set_pixel(36+i,36,Color.WHITE)
		img.set_pixel(36,36+i,Color.WHITE)
	picture.texture = ImageTexture.create_from_image(img)
	var center := data.column(cx,cz)
	info.text = "Seed %d | %d blocks across | X %d Z %d | %s" % [data.geography.world_seed,PIXELS*stride,cx,cz,center["biome"]]

func _zoom_in() -> void:
	stride = maxi(16,stride >> 1)
	_refresh()

func _zoom_out() -> void:
	stride = mini(2048,stride*2)
	_refresh()

func _travel() -> void:
	destination.emit(cx,cz)
	queue_free()
