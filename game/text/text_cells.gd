# 文本格绘制与分句。只在设施对白中着色经纬度，不更改原文字串或控制符位置。
extends RefCounted


static func draw(
	body: RichTextLabel, lines: Array[Array], keep_word: String, facility: bool
) -> String:
	var rendered := ""
	var row: int = 0
	# 分句后原文换行仍占用游标，但下一拍不为它留一行空白。
	while facility and row < lines.size() and lines[row].is_empty():
		row += 1
	var first := row
	while row < lines.size():
		if row > first:
			rendered += "\n"
			body.add_text("\n")
		if TextTable.is_row(lines[row]):
			# RC-208：连续的制表行画成一张表，栏位对齐不靠比例字体的空格。
			var end: int = row
			while end < lines.size() and TextTable.is_row(lines[end]):
				end += 1
			rendered += TextTable.draw(body, lines.slice(row, end))
			row = end
			continue
		var coordinates := coordinate_cells(TextTable._plain(lines[row])) if facility else {}
		var start := -1 if keep_word.is_empty() else TextTable._plain(lines[row]).find(keep_word)
		for index: int in lines[row].size():
			var cell: Dictionary = lines[row][index]
			var character: String = cell["text"]
			var ink: Color = cell["color"]
			body.push_color(Color("962d15") if coordinates.has(index) else ink)
			if start >= 0 and index > start and index < start + keep_word.length():
				body.add_text(DisplayFormat.WORD_JOINER)
			body.add_text(character)
			body.pop()
			rendered += character
		row += 1
	return rendered


## 一句允许带引号和连续叹号。“但是，”之类的分段仍接在同一拍。
static func sentence_end(text: String, at: int) -> bool:
	if at <= 0 or at >= text.length() or text[at] in "。․！？!?」』”":
		return false
	var index := at - 1
	while index > 0 and text[index] in "」』”":
		index -= 1
	return text[index] in "。․！？!?" and not text.substr(at).strip_edges().is_empty()


static func sentences(text: String) -> PackedStringArray:
	var pieces := PackedStringArray()
	var start := 0
	for i in text.length():
		if sentence_end(text, i):
			pieces.append(text.substr(start, i - start).strip_edges())
			start = i
	pieces.append(text.substr(start).strip_edges())
	return pieces


static func coordinate_cells(text: String) -> Dictionary:
	var result: Dictionary = {}
	for direction: String in ["北纬", "南纬", "东经", "西经", "北緯", "南緯", "東經", "西經"]:
		var start := text.find(direction)
		if start < 0:
			continue
		var end := start + 2
		while end < text.length() and text[end] in " 　0123456789０１２３４５６７８９°度":
			end += 1
		for i in range(start, end):
			result[i] = true
	return result


## 设施菜单只留最后一句问候。前面的句子按原控制符逐拍等待，不改写文本或丢失等待。
static func until_last_sentence(box: GameTextBox) -> void:
	if not is_instance_valid(box) or not box.active or box._text == null:
		return
	var page := box._text
	var start := 0
	for i in page.text.length():
		if sentence_end(page.text, i):
			start = i
	while (
		is_instance_valid(box)
		and box.is_inside_tree()
		and box.active
		and box._text == page
		and (box._cursor < start or box._between_sentences)
	):
		await box.get_tree().process_frame
