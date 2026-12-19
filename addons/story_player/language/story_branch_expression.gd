class_name NovelBranchExpression
extends RefCounted
## Typed, composable author-side construction of a stageScript expression.
var _source := ""

static func _make(source: String) -> NovelBranchExpression:
	var result := NovelBranchExpression.new()
	result._source = source
	return result

static func variable(name: String) -> NovelBranchExpression:
	return _make(name if NovelStageExpression.identifier(name) else "<invalid variable>")

static func constant(value: Variant) -> NovelBranchExpression:
	var scalar := value is bool or value is String or value is int or value is float
	return _make(JSON.stringify(value) if scalar else "<invalid scalar>")

static func raw(expression: String) -> NovelBranchExpression:
	return _make(expression)

func source() -> String:
	return _source

func _combine(operator: String, other: NovelBranchExpression) -> NovelBranchExpression:
	return _make("(%s %s %s)" % [_source,operator,other._source if other else "<invalid expression>"])

func equal_to(other: NovelBranchExpression) -> NovelBranchExpression: return _combine("==",other)
func unequal_to(other: NovelBranchExpression) -> NovelBranchExpression: return _combine("!=",other)
func greater_than(other: NovelBranchExpression) -> NovelBranchExpression: return _combine(">",other)
func at_least(other: NovelBranchExpression) -> NovelBranchExpression: return _combine(">=",other)
func less_than(other: NovelBranchExpression) -> NovelBranchExpression: return _combine("<",other)
func at_most(other: NovelBranchExpression) -> NovelBranchExpression: return _combine("<=",other)
func and_also(other: NovelBranchExpression) -> NovelBranchExpression: return _combine("and",other)
func or_else(other: NovelBranchExpression) -> NovelBranchExpression: return _combine("or",other)
func plus(other: NovelBranchExpression) -> NovelBranchExpression: return _combine("+",other)
func minus(other: NovelBranchExpression) -> NovelBranchExpression: return _combine("-",other)
func negated() -> NovelBranchExpression: return _make("not (%s)" % _source)
