class_name NovelActionIcons
extends RefCounted
## Small functional vector primitives shipped as part of the MIT addon.
## The original optional demo-art SVG set is not a runtime dependency.

const GLYPHS := {
	"skip":"<path d='M5 5l10 7-10 7zM18 5v14'/>",
	"fast":"<path d='M3 5l9 7-9 7zM12 5l9 7-9 7z'/>",
	"log":"<path d='M4 5h16v11h-8l-4 3v-3H4zM8 9h8M8 12h6'/>",
	"auto":"<path d='M19 9a7.5 7.5 0 1 0 0 6M19 4v5h-5M10 8l6 4-6 4z'/>",
	"auto_on":"<path d='M19 9a7.5 7.5 0 1 0 0 6M19 4v5h-5'/><path fill='white' d='M10 8l6 4-6 4z'/>",
	"more":"<circle cx='5' cy='12' r='1' fill='white'/><circle cx='12' cy='12' r='1' fill='white'/><circle cx='19' cy='12' r='1' fill='white'/>",
	"theme":"<path d='M4 5h16v14H4zM4 10h16M10 10v9'/>",
	"save":"<path d='M4 4h13l3 3v13H4zM8 4v6h8V4M8 20v-6h8v6'/>",
	"load":"<path d='M3 7h8l2 2h8l-2 10H4zM11 4v9m-3-3 3 3 3-3'/>",
	"home":"<path d='M3 11l9-7 9 7M6 10v10h12V10M10 20v-6h4v6'/>",
	"back":"<path d='M10 5l-7 7 7 7M3 12h17'/>",
	"close":"<path d='M6 6l12 12M18 6 6 18'/>",
	"pace":"<path d='M4 17a8 8 0 1 1 16 0H4zM12 15l4-6'/>",
	"checked":"<path d='M5 12l5 5L19 7'/>",
	"next":"<path d='M8.5 5.5l7 6.5-7 6.5'/>",
	"next_down":"<path d='M5.5 8.5l6.5 7 6.5-7'/>",
}

static var _textures: Dictionary = {}

static func symbol(key: String) -> Texture2D:
	if not GLYPHS.has(key):
		return null
	if not _textures.has(key):
		var image := Image.new()
		var style := "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24'><g fill='none' stroke='white' stroke-width='1.55' stroke-linecap='round' stroke-linejoin='round'>%s</g></svg>"
		if image.load_svg_from_string(style % GLYPHS[key],2.0) != OK:
			return null
		_textures[key] = ImageTexture.create_from_image(image)
	return _textures[key] as Texture2D
