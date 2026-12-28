# 需求：REQ-M06-BANK   验收：ACC-M06-BANK、ACC-X-STAGED-CANCEL
extends GutTest


## ACC-M06-BANK-C01、ACC-M06-BANK-C02、ACC-M06-BANK-C03
## ACC-M06-BANK-C04
func test_frozen_bank_amounts_encodings_limits_and_messages() -> void:
	var document: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/economy/bank.json")
	)
	var cases: Array = document["cases"]
	for row: Dictionary in cases:
		var before: Array[int] = []
		before.assign(_ints(row, "before"))
		var command: int = row["command"]
		var rank: int = row["rank"]
		var plan: Dictionary = BankRules.offer(command, before[0], before[1], before[2], rank)
		var limit: int = plan["limit"]
		var expected_limit: int = row["limit"]
		assert_eq(limit, expected_limit)
		var messages: Array[int] = []
		messages.assign(_ints(plan, "messages"))
		var after: Array[int] = before.duplicate()
		var amount: int = row["input"]
		if limit >= 0 and not row["cancelled"] and amount > 0:
			var result: Dictionary = BankRules.commit(
				command, before[0], before[1], before[2], amount, rank
			)
			after.assign(_ints(result, "state"))
			messages.append_array(_ints(result, "messages"))
		var expected: Array[int] = []
		expected.assign(_ints(row, "after"))
		assert_eq(after, expected)
		expected.assign(_ints(row, "messages"))
		assert_eq(messages, expected)


## ACC-M06-BANK-C06
func test_same_debt_different_encoding_preserves_loan_gate() -> void:
	assert_eq(BankRules.balance(-9, 0), BankRules.balance(-10, 100))
	var first: Dictionary = BankRules.offer(BankRules.BORROW, 1000000, -9, 0, 0)
	var second: Dictionary = BankRules.offer(BankRules.BORROW, 1000000, -10, 100, 0)
	var first_limit: int = first["limit"]
	var second_limit: int = second["limit"]
	assert_eq(first_limit, 100)
	assert_eq(second_limit, -1)


func _ints(row: Dictionary, key: String) -> Array[int]:
	var source: Array = row[key]
	var result: Array[int] = []
	result.assign(source)
	return result


func test_large_deposits_and_monthly_interest() -> void:
	for row: Array in [
		[3276800, 3375104], [5000000, 5150000], [9999999, 10000000], [10000000, 10000000]
	]:
		var amount: int = row[0]
		var settled: int = row[1]
		var paid: Dictionary = BankRules.commit(BankRules.DEPOSIT, amount, 0, 0, amount, 0)
		var values: Array[int] = _ints(paid, "state")
		assert_eq(values, [0, IntOps.div_trunc(amount, 100), amount % 100])
		assert_eq(BankRules.balance(values[1], values[2]), amount)
		assert_eq(BankRules.monthly_interest(values[1], values[2]), settled - amount)
		var taken: Dictionary = BankRules.commit(
			BankRules.WITHDRAW, 0, values[1], values[2], amount, 0
		)
		assert_eq(_ints(taken, "state"), [amount, 0, 0])
	assert_eq(IntOps.s32(10000000 * NationCalendarRules.DEPOSIT_RATE), 30000000)
	assert_eq(_ints(BankRules.offer(BankRules.DEPOSIT, 2000, 100000, 0, 0), "messages"), [101])
	var room: int = BankRules.offer(BankRules.DEPOSIT, 2000, 10000, 0, 0).limit
	var excess: bool = BankRules.commit(BankRules.DEPOSIT, 2000, 99999, 99, 2, 0).committed
	assert_eq(room, 2000)
	assert_false(excess)
	assert_eq(NationCalendarRules.bank(-10000, 0), Vector2i(-10000, 0))
	var loan: int = BankRules.offer(BankRules.BORROW, 0, 0, 0, 10).limit
	var overdrawn: bool = BankRules.commit(BankRules.BORROW, 0, -10000, 0, 1, 10).committed
	assert_eq(loan, 1000000)
	assert_false(overdrawn)
