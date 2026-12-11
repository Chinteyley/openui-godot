class_name OpenUIExpressions
extends RefCounted

const T = OpenUITokens.T

const PREC_TERNARY := 1
const PREC_OR := 2
const PREC_AND := 3
const PREC_EQ := 4
const PREC_CMP := 5
const PREC_ADD := 6
const PREC_MUL := 7
const PREC_UNARY := 8
const PREC_MEMBER := 9

var _tokens: Array
var _pos: int = 0

static func parse_expression(tokens: Array) -> Dictionary:
	var p := OpenUIExpressions.new()
	p._tokens = tokens
	p._pos = 0
	return p._parse_expr(0)

static func is_ast_node(v) -> bool:
	return typeof(v) == TYPE_DICTIONARY and v.has("k") and typeof(v["k"]) == TYPE_STRING

static func is_runtime_expr(node: Dictionary) -> bool:
	var k: String = node.get("k", "")
	return k in ["StateRef", "RuntimeRef", "BinOp", "UnaryOp", "Ternary", "Member", "Index", "Assign"]

static func literal_value(node: Dictionary) -> Dictionary:
	# Returns {"ok": true, "v": value} for literals, or {"ok": false} for dynamic expressions
	var k: String = node.get("k", "")
	match k:
		"Str", "Num", "Bool":
			return {"ok": true, "v": node["v"]}
		"Null":
			return {"ok": true, "v": null}
		"Arr":
			var out: Array = []
			for el in node["els"]:
				var r := literal_value(el)
				if not r["ok"]:
					return {"ok": false}
				out.append(r["v"])
			return {"ok": true, "v": out}
		"Obj":
			var out: Dictionary = {}
			for entry in node["entries"]:
				var r := literal_value(entry[1])
				if not r["ok"]:
					return {"ok": false}
				out[entry[0]] = r["v"]
			return {"ok": true, "v": out}
		_:
			return {"ok": false}

static func to_literal_ast(value) -> Dictionary:
	match typeof(value):
		TYPE_NIL:
			return {"k": "Null"}
		TYPE_BOOL:
			return {"k": "Bool", "v": value}
		TYPE_INT, TYPE_FLOAT:
			return {"k": "Num", "v": float(value)}
		TYPE_STRING:
			return {"k": "Str", "v": value}
		TYPE_ARRAY:
			var els: Array = []
			for item in value:
				els.append(to_literal_ast(item))
			return {"k": "Arr", "els": els}
		TYPE_DICTIONARY:
			var entries: Array = []
			for key in value.keys():
				entries.append([str(key), to_literal_ast(value[key])])
			return {"k": "Obj", "entries": entries}
		_:
			return {"k": "Null"}

static func walk_ast(node, visitor: Callable) -> void:
	if not is_ast_node(node):
		return
	visitor.call(node)
	match node["k"]:
		"Arr":
			for el in node["els"]:
				walk_ast(el, visitor)
		"Obj":
			for entry in node["entries"]:
				walk_ast(entry[1], visitor)
		"Comp":
			for arg in node["args"]:
				walk_ast(arg, visitor)
		"BinOp":
			walk_ast(node["left"], visitor)
			walk_ast(node["right"], visitor)
		"UnaryOp":
			walk_ast(node["operand"], visitor)
		"Ternary":
			walk_ast(node["cond"], visitor)
			walk_ast(node["then"], visitor)
			walk_ast(node["else"], visitor)
		"Member":
			walk_ast(node["obj"], visitor)
		"Index":
			walk_ast(node["obj"], visitor)
			walk_ast(node["index"], visitor)
		"Assign":
			walk_ast(node["value"], visitor)

func _cur() -> Dictionary:
	if _pos < _tokens.size():
		return _tokens[_pos]
	return OpenUITokens.tok(T.EOF)

func _peek(offset: int) -> Dictionary:
	var idx := _pos + offset
	if idx >= 0 and idx < _tokens.size():
		return _tokens[idx]
	return OpenUITokens.tok(T.EOF)

func _adv() -> Dictionary:
	var tok := _cur()
	_pos += 1
	return tok

func _eat(kind: int) -> void:
	if _cur()["t"] == kind:
		_pos += 1

func _infix_prec(tok: Dictionary) -> int:
	match tok["t"]:
		T.QUESTION: return PREC_TERNARY
		T.OR_OP: return PREC_OR
		T.AND_OP: return PREC_AND
		T.EQ_EQ, T.NOT_EQ: return PREC_EQ
		T.GREATER, T.LESS, T.GREATER_EQ, T.LESS_EQ: return PREC_CMP
		T.PLUS, T.MINUS: return PREC_ADD
		T.STAR, T.SLASH, T.PERCENT: return PREC_MUL
		T.DOT, T.LBRACK: return PREC_MEMBER
		_: return 0

func _parse_expr(min_prec: int) -> Dictionary:
	var left := _parse_prefix()
	while _infix_prec(_cur()) > min_prec:
		left = _parse_infix(left)
	return left

func _parse_prefix() -> Dictionary:
	var tok := _cur()
	var tt: int = tok["t"]

	if tt == T.STR:
		_adv()
		return {"k": "Str", "v": tok["v"]}
	if tt == T.NUM:
		_adv()
		return {"k": "Num", "v": tok["v"]}
	if tt == T.TRUE_LIT:
		_adv()
		return {"k": "Bool", "v": true}
	if tt == T.FALSE_LIT:
		_adv()
		return {"k": "Bool", "v": false}
	if tt == T.NULL_LIT:
		_adv()
		return {"k": "Null"}
	if tt == T.LBRACK:
		return _parse_arr()
	if tt == T.LBRACE:
		return _parse_obj()

	if tt == T.STATE_VAR:
		var name: String = tok["v"]
		_adv()
		if _cur()["t"] == T.EQUALS:
			_adv()
			var val := _parse_expr(0)
			return {"k": "Assign", "target": name, "value": val}
		return {"k": "StateRef", "n": name}

	if tt == T.TYPE:
		var name: String = tok["v"]
		if _peek(1)["t"] == T.LPAREN and ((not OpenUIBuiltins.is_builtin(name)) or name == "Action"):
			return _parse_comp()
		_adv()
		return {"k": "Ref", "n": name}

	if tt == T.BUILTIN_CALL:
		if _peek(1)["t"] == T.LPAREN:
			var call := _parse_comp()
			if call.get("k") == "Comp" and not OpenUIBuiltins.is_builtin(call["name"]):
				call["fn"] = true
			return call
		_adv()
		return {"k": "Ref", "n": tok["v"]}

	if tt == T.IDENT:
		_adv()
		return {"k": "Ref", "n": tok["v"]}

	if tt == T.NOT_OP:
		_adv()
		return {"k": "UnaryOp", "op": "!", "operand": _parse_expr(PREC_UNARY)}

	if tt == T.MINUS:
		_adv()
		return {"k": "UnaryOp", "op": "-", "operand": _parse_expr(PREC_UNARY)}

	if tt == T.LPAREN:
		_adv()
		var inner := _parse_expr(0)
		_eat(T.RPAREN)
		return inner

	_adv()
	return {"k": "Null"}

func _parse_infix(left: Dictionary) -> Dictionary:
	var tok := _cur()
	var tt: int = tok["t"]

	if tt == T.QUESTION:
		_adv()
		var then_br := _parse_expr(0)
		_eat(T.COLON)
		var else_br := _parse_expr(PREC_TERNARY - 1)
		return {"k": "Ternary", "cond": left, "then": then_br, "else": else_br}

	if tt == T.DOT:
		_adv()
		var field_tok := _cur()
		var field_name: String = ""
		if field_tok["t"] in [T.IDENT, T.TYPE, T.BUILTIN_CALL]:
			field_name = str(field_tok["v"])
			_adv()
		elif field_tok["t"] == T.NUM:
			var nv = field_tok["v"]
			field_name = str(int(nv)) if float(int(nv)) == float(nv) else str(nv)
			_adv()
		elif field_tok["t"] == T.TRUE_LIT:
			field_name = "true"
			_adv()
		elif field_tok["t"] == T.FALSE_LIT:
			field_name = "false"
			_adv()
		elif field_tok["t"] == T.NULL_LIT:
			field_name = "null"
			_adv()
		return {"k": "Member", "obj": left, "field": field_name}

	if tt == T.LBRACK:
		_adv()
		var idx := _parse_expr(0)
		_eat(T.RBRACK)
		return {"k": "Index", "obj": left, "index": idx}

	var prec := _infix_prec(tok)
	var op := ""
	match tt:
		T.OR_OP: op = "||"
		T.AND_OP: op = "&&"
		T.EQ_EQ: op = "=="
		T.NOT_EQ: op = "!="
		T.GREATER: op = ">"
		T.LESS: op = "<"
		T.GREATER_EQ: op = ">="
		T.LESS_EQ: op = "<="
		T.PLUS: op = "+"
		T.MINUS: op = "-"
		T.STAR: op = "*"
		T.SLASH: op = "/"
		T.PERCENT: op = "%"
	_adv()
	var right := _parse_expr(prec)
	return {"k": "BinOp", "op": op, "left": left, "right": right}

func _parse_comp() -> Dictionary:
	var name: String = _adv()["v"]
	_eat(T.LPAREN)
	var args: Array = []
	while _cur()["t"] != T.RPAREN and _cur()["t"] != T.EOF:
		args.append(_parse_expr(0))
		if _cur()["t"] == T.COMMA:
			_adv()
		else:
			break
	_eat(T.RPAREN)
	return {"k": "Comp", "name": name, "args": args}

func _parse_arr() -> Dictionary:
	_eat(T.LBRACK)
	var els: Array = []
	while _cur()["t"] != T.RBRACK and _cur()["t"] != T.EOF:
		var before := _pos
		els.append(_parse_expr(0))
		_eat(T.COMMA)
		if _pos == before:
			break
	_eat(T.RBRACK)
	return {"k": "Arr", "els": els}

func _parse_obj() -> Dictionary:
	_eat(T.LBRACE)
	var entries: Array = []
	while _cur()["t"] != T.RBRACE and _cur()["t"] != T.EOF:
		var ktok := _cur()
		var key: String = ""
		if ktok["t"] == T.STATE_VAR:
			key = str(ktok["v"]).substr(1)
			_adv()
		elif ktok["t"] in [T.STR, T.IDENT, T.TYPE, T.BUILTIN_CALL]:
			key = str(ktok["v"])
			_adv()
		elif ktok["t"] == T.NUM:
			var nv = ktok["v"]
			key = str(int(nv)) if float(int(nv)) == float(nv) else str(nv)
			_adv()
		elif ktok["t"] == T.TRUE_LIT:
			key = "true"
			_adv()
		elif ktok["t"] == T.FALSE_LIT:
			key = "false"
			_adv()
		elif ktok["t"] == T.NULL_LIT:
			key = "null"
			_adv()
		else:
			break
		_eat(T.COLON)
		var val := _parse_expr(0)
		entries.append([key, val])
		if _cur()["t"] == T.COMMA:
			_adv()
		else:
			break
	_eat(T.RBRACE)
	return {"k": "Obj", "entries": entries}
