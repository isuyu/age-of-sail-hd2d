# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE、ACC-X-STAGED-CANCEL
extends GutTest


## ACC-M06-SERVICE-C35
func test_version_bound_numbers_and_message_ids() -> void:
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/economy/facility_vectors.json")
	)
	var ranks: Array = oracle.rank_thresholds
	# 原版占卜表仅 0..7 与王命一致，保留原始证据，另核最高两阶。
	assert_eq(FacilityRules.rank_threshold(8), 40500)
	assert_eq(FacilityRules.rank_threshold(9), -1)
	for rank: int in 8:
		var threshold: int = ranks[rank]
		assert_eq(FacilityRules.rank_threshold(rank), threshold)
	for code: String in oracle.text_ids:
		var identifier: String = oracle.text_ids[code]
		assert_eq(String(FacilityText.message(code.to_int()).id), identifier)
	for row: Dictionary in oracle.quotes:
		var price: int = row.price
		var charm: int = row.charm
		var base: int = row.base
		var counter: int = row.counter
		assert_eq(FacilityRules.sale_quote(price), base)
		assert_eq(FacilityRules.counter_quote(base, charm), counter)
	for row: Dictionary in oracle.experience:
		var level: int = row.level
		var experience: int = row.exp
		var gap: int = row.gap
		assert_eq(FacilityRules.experience_gap(level, experience), gap)
