class_name OpenUIStatements
extends RefCounted

const T = OpenUITokens.T

static func auto_close(input: String) -> Dictionary:
	var stack: Array[String] = []
	var in_str: String = ""
	var esc: bool = false

	for i in range(input.length()):
		var c: String = input[i]
		if esc:
			esc = false
			continue
		if c == "\\" and not in_str.is_empty():
			esc = true
			continue
		if not in_str.is_empty():
			if c == in_str:
				in_str = ""
			continue
		if c == '"' or c == "'":
			in_str = c
			continue
		if c == "(" or c == "[" or c == "{":
			stack.append(c)
		elif c == ")" and stack.size() > 0 and stack[stack.size() - 1] == "(":
			stack.pop_back()
		elif c == "]" and stack.size() > 0 and stack[stack.size() - 1] == "[":
			stack.pop_back()
		elif c == "}" and stack.size() > 0 and stack[stack.size() - 1] == "{":
			stack.pop_back()

	var was_incomplete: bool = (not in_str.is_empty()) or stack.size() > 0
	if not was_incomplete:
		return {"text": input, "was_incomplete": false}

	var out: String = input
	if not in_str.is_empty():
		if esc:
			out += "\\"
		out += in_str
	for j in range(stack.size() - 1, -1, -1):
		var opener: String = stack[j]
		out += ")" if opener == "(" else ("]" if opener == "[" else "}")

	return {"text": out, "was_incomplete": true}

static func split(tokens: Array) -> Array:
	var stmts: Array = []
	var pos: int = 0
	var count: int = tokens.size()

	while pos < count:
		while pos < count and tokens[pos]["t"] == T.NEWLINE:
			pos += 1
		if pos >= count or tokens[pos]["t"] == T.EOF:
			break

		var tok: Dictionary = tokens[pos]
		var tt_id: int = tok["t"]
		if tt_id != T.IDENT and tt_id != T.TYPE and tt_id != T.STATE_VAR:
			while pos < count and tokens[pos]["t"] != T.NEWLINE and tokens[pos]["t"] != T.EOF:
				pos += 1
			continue

		var id: String = tok["v"]
		var stmt_start: int = tok.get("start", -1)
		pos += 1

		if pos >= count or tokens[pos]["t"] != T.EQUALS:
			while pos < count and tokens[pos]["t"] != T.NEWLINE and tokens[pos]["t"] != T.EOF:
				pos += 1
			continue
		pos += 1

		var expr: Array = []
		var depth: int = 0
		var ternary_depth: int = 0
		var stmt_end: int = -1

		while pos < count and tokens[pos]["t"] != T.EOF:
			var tt: int = tokens[pos]["t"]
			if tt == T.NEWLINE and depth <= 0 and ternary_depth <= 0:
				var peek: int = pos + 1
				while peek < count and tokens[peek]["t"] == T.NEWLINE:
					peek += 1
				var next_t: int = tokens[peek]["t"] if peek < count else T.EOF
				if next_t == T.QUESTION or (next_t == T.COLON and ternary_depth > 0):
					pos += 1
					continue
				stmt_end = tokens[pos].get("start", -1)
				break
			if tt == T.LPAREN or tt == T.LBRACK or tt == T.LBRACE:
				depth += 1
			elif tt == T.RPAREN or tt == T.RBRACK or tt == T.RBRACE:
				depth = maxi(0, depth - 1)
			elif tt == T.QUESTION and depth == 0:
				ternary_depth += 1
			elif tt == T.COLON and depth == 0 and ternary_depth > 0:
				ternary_depth -= 1

			if tt != T.NEWLINE:
				expr.append(tokens[pos])
			pos += 1

		if expr.size() > 0:
			expr.append(OpenUITokens.tok(T.EOF))
			stmts.append({
				"id": id,
				"id_token_type": tt_id,
				"tokens": expr,
				"start": stmt_start,
				"end": stmt_end,
			})

	return stmts
