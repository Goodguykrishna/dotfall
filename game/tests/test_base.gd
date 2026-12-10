extends Node
## Base for test suites. Use check(cond, msg); failures are collected per test.

var failures: Array[String] = []


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)
