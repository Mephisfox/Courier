class_name GutTest
extends RefCounted
## @GenDomain: [addons][flat_gut][TestContract][Rev: 2] Assertions and per-test lifecycle state
## @GenChain: [test script] -> (assert / skip / cleanup) -> [FlatGutRunner result]
## @GenUnit: Return: Recorded assertion facts | SafeOverflow: Invalid cleanup callbacks are ignored and never become test authority
## @Invariant: Authority: One test instance's assertion state | LegalPath: Runner invokes hooks and test method | Never: Discover tests, launch processes, or mutate production ECS state

var _assertion_count := 0
var _failures: Array[String] = []
var _suite_skipped := false
var _test_skipped := false
var _skip_reason := ""
var _cleanup_callbacks: Array[Callable] = []


func begin_test() -> void:
	_assertion_count = 0
	_failures.clear()
	_test_skipped = false
	_skip_reason = ""


## 通用比较使用 assert_true / assert_false / assert_eq / assert_ne。
## 大小比较统一使用 assert_true(a > b, message)，不提供 assert_gt 等比较便利方法。
## 需要失败数值时，在 message 中包含实际值和阈值。
func assert_true(value: bool, message: String = "") -> void:
	_assertion_count += 1
	if not value:
		_record_failure(message if not message.is_empty() else "Expected true")


func assert_false(value: bool, message: String = "") -> void:
	_assertion_count += 1
	if value:
		_record_failure(message if not message.is_empty() else "Expected false")


func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	_assertion_count += 1
	if actual != expected:
		var detail := "Expected %s, got %s" % [str(expected), str(actual)]
		_record_failure(message if not message.is_empty() else detail)


func assert_ne(actual: Variant, expected: Variant, message: String = "") -> void:
	_assertion_count += 1
	if actual == expected:
		var detail := "Expected values to differ, both were %s" % str(actual)
		_record_failure(message if not message.is_empty() else detail)


## Compare an ordered trace with field subsets so tests can focus on ECA ordering and state.
func assert_facts(actual: Array, expected: Array) -> void:
	_assertion_count += 1
	for index in range(mini(actual.size(), expected.size())):
		var fact: Variant = actual[index]
		var fields: Variant = expected[index]
		if not fact is Dictionary or not fields is Dictionary:
			_record_failure("Fact %d must be a dictionary: expected %s, actual %s" % [index + 1, fields, fact])
			return
		for key in fields:
			if not fact.has(key) or fact[key] != fields[key]:
				_record_failure("Fact %d first differs at %s: expected %s, actual %s" % [
					index + 1, key, fields[key], fact
				])
				return
	if actual.size() != expected.size():
		var first_extra := mini(actual.size(), expected.size())
		var difference: Variant = actual[first_extra] if actual.size() > expected.size() else expected[first_extra]
		_record_failure("Fact %d is %s: %s (expected %d facts, observed %d)" % [
			first_extra + 1, "extra" if actual.size() > expected.size() else "missing", difference,
			expected.size(), actual.size()
		])


func fail(message: String) -> void:
	_assertion_count += 1
	_record_failure(message)


func skip_suite(reason: String = "") -> void:
	_suite_skipped = true
	_skip_reason = reason


func skip_test(reason: String = "") -> void:
	_test_skipped = true
	_skip_reason = reason


func register_cleanup(callback: Callable) -> void:
	if callback.is_valid():
		_cleanup_callbacks.append(callback)


func run_cleanups() -> void:
	while not _cleanup_callbacks.is_empty():
		var callback := _cleanup_callbacks.pop_back()
		var value: Variant = callback.call()
		if value is Signal:
			await value


func get_assertion_count() -> int:
	return _assertion_count


func get_failures() -> Array[String]:
	return _failures.duplicate()


func is_suite_skipped() -> bool:
	return _suite_skipped


func is_test_skipped() -> bool:
	return _test_skipped


func get_skip_reason() -> String:
	return _skip_reason


func _record_failure(message: String) -> void:
	_failures.append(message if not message.is_empty() else "Assertion failed")
