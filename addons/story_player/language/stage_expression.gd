class_name NovelStageExpression
extends RefCounted
## stageScript 2: a small, closed expression grammar, never Godot eval.

const PRECEDENCE := {"or":1,"and":2,"==":3,"!=":3,"<":4,"<=":4,">":4,">=":4,"+":5,"-":5}
const LIMIT := 128
const NEST := 24
const MAX_NUMBER := 9007199254740991.0
var _tokens: Array[Dictionary] = []
var _at := 0
var _problem := {}

static func parse(source: String, column: int) -> Dictionary:
	var parser := NovelStageExpression.new()
	parser._lex(source,column)
	var tree := {}
	if parser._problem.is_empty():
		tree = parser._read(1,0)
		if parser._problem.is_empty() and parser._peek().kind != "eof":
			parser._fail(parser._peek().col,"Unexpected token '%s'." % parser._peek().value)
	return {"tree":tree,"error":parser._problem}

static func identifier(value: String) -> bool:
	return value.is_valid_unicode_identifier() and value not in ["true","false","and","or","not"]

func _fail(col: int, message: String) -> void:
	if _problem.is_empty():
		_problem = {"column":col,"message":message}

func _lex(source: String, column: int) -> void:
	var i := 0
	while i < source.length():
		if _tokens.size() >= LIMIT:
			_fail(column + i,"Expression has too many tokens.")
			return
		var c := source[i]
		if c in [" ","\t"]:
			i += 1
			continue
		var col := column + i
		if c == '"':
			var end := i + 1
			while end < source.length() and source[end] != '"':
				end += 2 if source[end] == "\\" else 1
			if end >= source.length():
				_fail(col,"Unclosed string literal.")
				return
			var json := JSON.new()
			if json.parse(source.substr(i,end-i+1)) != OK or not json.data is String:
				_fail(col,"Invalid quoted string.")
				return
			_tokens.append({"kind":"literal","value":json.data,"col":col})
			i = end + 1
			continue
		if c in ["(",")","+","-","=","!","<",">"]:
			var symbol := c
			if c in ["=","!","<",">"] and i + 1 < source.length() and source[i+1] == "=":
				symbol += "="
			if symbol in ["=","!"]:
				_fail(col,"Use == for equality and not for negation.")
				return
			_tokens.append({"kind":symbol,"value":symbol,"col":col})
			i += symbol.length()
			continue
		var start := i
		while i < source.length() and source[i] not in [" ","\t","(",")","+","-","=","!","<",">",'"']:
			i += 1
		var word := source.substr(start,i-start)
		if word in ["true","false"]:
			_tokens.append({"kind":"literal","value":word == "true","col":col})
		elif word in ["and","or","not"]:
			_tokens.append({"kind":word,"value":word,"col":col})
		elif word.is_valid_float():
			var number := float(word)
			if not is_finite(number) or absf(number) > MAX_NUMBER:
				_fail(col,"Numeric literal exceeds the supported range.")
				return
			_tokens.append({"kind":"literal","value":number,"col":col})
		elif identifier(word):
			_tokens.append({"kind":"name","value":word,"col":col})
		else:
			_fail(col,"Invalid expression token '%s'." % word)
			return
	_tokens.append({"kind":"eof","value":"","col":column + source.length()})

func _peek() -> Dictionary:
	return _tokens[mini(_at,_tokens.size()-1)]

func _take() -> Dictionary:
	var token := _peek()
	_at += 1
	return token

func _read(minimum: int, depth: int) -> Dictionary:
	var token := _take()
	if depth >= NEST:
		_fail(token.col,"Expression nesting limit exceeded.")
		return {}
	var left: Dictionary
	match token.kind:
		"literal","name":
			left = token
		"not","-":
			var right := _read(6,depth+1)
			left = {"kind":"unary","op":token.kind,"right":right,"col":token.col}
		"(":
			left = _read(1,depth+1)
			if _peek().kind != ")":
				_fail(_peek().col,"Missing closing parenthesis.")
				return {}
			_take()
		_:
			_fail(token.col,"Expected a value, variable, or parenthesized expression.")
			return {}
	while _problem.is_empty():
		var next := _peek()
		var precedence: int = PRECEDENCE.get(next.kind,0)
		if precedence < minimum:
			break
		_take()
		var right := _read(precedence+1,depth+1)
		left = {"kind":"binary","op":next.kind,"left":left,"right":right,"col":next.col}
	return left

static func evaluate(tree: Dictionary, variables: Dictionary, partial: bool = false) -> Dictionary:
	match tree.kind:
		"literal": return _value(tree.value)
		"name":
			if not variables.has(tree.value):
				return {"state":"unknown","name":tree.value,"column":tree.col} if partial else _error(tree,"Unknown variable '%s'." % tree.value)
			var value: Variant = variables[tree.value]
			if not (value is bool or value is String or (_number(value) and is_finite(float(value)) and absf(float(value)) <= MAX_NUMBER)):
				return _error(tree,"Variable '%s' is not a supported scalar." % tree.value)
			return _value(value)
		"unary":
			var right := evaluate(tree.right,variables,partial)
			if right.state != "value":
				return right
			if tree.op == "not":
				return _value(not right.value) if right.value is bool else _error(tree,"not requires a boolean.")
			return _value(-float(right.value)) if _number(right.value) else _error(tree,"Unary minus requires a number.")
		"binary":
			var left := evaluate(tree.left,variables,partial)
			if left.state != "value":
				return left
			if tree.op in ["and","or"]:
				if not left.value is bool:
					return _error(tree,"%s requires boolean operands." % tree.op)
				if (tree.op == "and" and not left.value) or (tree.op == "or" and left.value):
					return left
			var right := evaluate(tree.right,variables,partial)
			if right.state != "value":
				return right
			return _binary(tree,left.value,right.value)
	return _error(tree,"Invalid compiled expression.")

static func predicate(tree: Dictionary, variables: Dictionary, partial: bool = false) -> Dictionary:
	var result := evaluate(tree,variables,partial)
	return _error(tree,"A condition must evaluate to true or false.") if result.state == "value" and not result.value is bool else result

static func _binary(tree: Dictionary, a: Variant, b: Variant) -> Dictionary:
	var op: String = tree.op
	if op in ["and","or"]:
		return _value(b) if b is bool else _error(tree,"%s requires boolean operands." % op)
	var numbers := _number(a) and _number(b)
	if op in ["==","!="]:
		if not numbers and typeof(a) != typeof(b):
			return _error(tree,"Equality requires two values of the same type.")
		return _value((a == b) if op == "==" else (a != b))
	if not numbers:
		return _error(tree,"%s requires numbers." % op)
	match op:
		"<": return _value(a < b)
		"<=": return _value(a <= b)
		">": return _value(a > b)
		">=": return _value(a >= b)
	var result := float(a) + float(b) if op == "+" else float(a) - float(b)
	return _value(result) if is_finite(result) and absf(result) <= MAX_NUMBER else _error(tree,"Numeric result exceeds the supported range.")

static func _number(value: Variant) -> bool:
	return value is int or value is float

static func _value(value: Variant) -> Dictionary:
	return {"state":"value","value":value}

static func _error(tree: Dictionary, message: String) -> Dictionary:
	return {"state":"error","column":tree.get("col",1),"message":message}
