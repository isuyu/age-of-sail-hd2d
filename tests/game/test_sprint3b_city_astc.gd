# 验收：ACC-X-DEVICE、ACC-X-PORTABLE
# 只构造内存中的块链，不要求无头 GPU 支持压缩上传。
extends HdReleaseTest


func test_npot_chain_and_corrupt_header() -> void:
	var formats: Dictionary[int, Image.Format] = {4: Image.FORMAT_ASTC_4x4}
	# 257×255 的 9 级链，含 1×1 尾块。
	var data: PackedByteArray = "NK2ASTC1".to_ascii_buffer()
	data.append_array("0101ff0004090100".hex_decode())
	data.resize(16 + 88432)
	var image: Image = MobileMemoryBudget._astc_image(data, formats)
	assert_not_null(image)
	if image == null:
		return
	assert_eq(image.get_size(), Vector2i(257, 255))
	assert_eq(image.get_format(), Image.FORMAT_ASTC_4x4)
	assert_eq(image.get_mipmap_count(), 8)
	assert_eq(image.get_data_size(), 88432)
	assert_null(MobileMemoryBudget._astc_image(data.slice(0, data.size() - 1), formats))
	for index: int in [0, 8, 10, 12, 13, 14, 15]:
		var bad: PackedByteArray = data.duplicate()
		bad[index] += 1
		assert_null(MobileMemoryBudget._astc_image(bad, formats))


func test_painting_format_and_unsupported_blocks() -> void:
	var formats: Dictionary[int, Image.Format] = {8: Image.FORMAT_ASTC_8x8}
	var data: PackedByteArray = "NK2ASTC1".to_ascii_buffer()
	data.append_array("8007380406010100".hex_decode())
	data.resize(16 + 921600)
	assert_null(MobileMemoryBudget._astc_image(data, formats))
	data[12] = 8
	data.resize(16 + 518400)
	var image: Image = MobileMemoryBudget._astc_image(data, formats)
	assert_not_null(image)
	if image != null:
		assert_false(image.has_mipmaps())
		assert_eq(image.get_data_size(), 518400)
		assert_eq(image.get_format(), Image.FORMAT_ASTC_8x8)


func test_missing_blocks_fall_back_to_original() -> void:
	var art: ArtResolver = ArtResolver.new()
	art._budget.probe_astc(false)
	assert_true(art._budget._formats.is_empty())
	assert_null(art._budget.texture_astc("res://content/art/mobile_astc/missing"))
	var previous: bool = UiScale.mobile_layout
	UiScale.mobile_layout = true
	var texture: Texture2D = (
		art._load_image(ART_ROOT + "/shared/facilities/bank_0.png") as Texture2D
	)
	UiScale.mobile_layout = previous
	assert_not_null(texture)
	if texture != null:
		assert_false(texture.has_meta(&"astc_bytes"))
		assert_eq(art._budget._bytes, 1920 * 1080 * 4)


func test_compressed_budget_survives_weak_reuse() -> void:
	var budget: MobileMemoryBudget = MobileMemoryBudget.new()
	var cache: Dictionary = {}
	var texture: PlaceholderTexture2D = PlaceholderTexture2D.new()
	texture.size = Vector2(1920, 1080)
	texture.set_meta(&"astc_bytes", 921600)
	for i: int in 10:
		cache[str(i)] = texture
		budget.remember(str(i), texture, cache)
	assert_eq(cache.size(), 10)
	assert_eq(budget._bytes, 9216000)
	budget.trim(cache, {})
	assert_eq(budget._bytes, 0)
	assert_same(budget.lookup("0", cache), texture)
	assert_eq(budget._bytes, 921600)
