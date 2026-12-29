extends Node
class_name PixelAvatarUtil
## 本地图片 → 32×32 限色像素头像；输出 base64 PNG 字符串，可随座位配置 JSON 联机同步。

const PALETTE := [
	Color("12132B"), Color("24243A"), Color("353562"), Color("4E508A"),
	Color("9692B0"), Color("F8F3E0"), Color("FFFFFF"), Color("FFD166"),
	Color("D49230"), Color("FF9F45"), Color("E84855"), Color("FF8AB2"),
	Color("A06CD5"), Color("4ECDC4"), Color("6BCB77"), Color("2B1B36"),
	Color("4A2C3A"), Color("6E4238"), Color("96604A"), Color("C98C6A"),
	Color("E8B892"), Color("F6D4B0"), Color("8B5A3C"), Color("5C3A28"),
	Color("38302E"), Color("1F2A44"), Color("2E5266"), Color("3A7D7B"),
	Color("8A3C5C"), Color("C45A76"), Color("D8C2A0"), Color("7C8FA8"),
]


static func pixel_b64_from_file(path: String, size: int = 32) -> String:
	var img := Image.new()
	if img.load(path) != OK:
		return ""
	return encode_pixel_b64(img, size)


static func encode_pixel_b64(src: Image, size: int = 32) -> String:
	if src == null or src.is_empty():
		return ""
	var src_rgba: Image = src.duplicate() as Image
	src_rgba.convert(Image.FORMAT_RGBA8)
	var w: int = src_rgba.get_width()
	var h: int = src_rgba.get_height()
	if w <= 0 or h <= 0:
		return ""
	var side: int = mini(w, h)
	var img: Image = Image.create(side, side, false, Image.FORMAT_RGBA8)
	img.blit_rect(src_rgba, Rect2i(int((w - side) / 2.0), int((h - side) / 2.0), side, side), Vector2i.ZERO)
	img.resize(size, size, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGBA8)
	for y in range(size):
		for x in range(size):
			var c: Color = img.get_pixel(x, y)
			var best: Color = PALETTE[0]
			var best_d: float = 1.0e9
			for p in PALETTE:
				var dr: float = c.r - p.r
				var dg: float = c.g - p.g
				var db: float = c.b - p.b
				var d: float = dr * dr * 0.30 + dg * dg * 0.59 + db * db * 0.11
				if d < best_d:
					best_d = d
					best = p
			img.set_pixel(x, y, Color(best.r, best.g, best.b, c.a))
	return Marshalls.raw_to_base64(img.save_png_to_buffer())


static func texture_from_b64(b64: String) -> Texture2D:
	if b64.is_empty():
		return null
	var raw := Marshalls.base64_to_raw(b64)
	if raw.is_empty():
		return null
	var img := Image.new()
	if img.load_png_from_buffer(raw) != OK:
		return null
	return ImageTexture.create_from_image(img)
