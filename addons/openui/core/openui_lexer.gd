class_name OpenUILexer
extends RefCounted

const T = OpenUITokens.T

static func _is_alpha(c: String) -> bool:
	if c.is_empty():
		return false
	var code: int = c.unicode_at(0)
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 95

static func _is_alnum(c: String) -> bool:
	if c.is_empty():
		return false
	var code: int = c.unicode_at(0)
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or (code >= 48 and code <= 57) or code == 95

static func _is_digit(c: String) -> bool:
	if c.is_empty():
		return false
	var code: int = c.unicode_at(0)
	return code >= 48 and code <= 57

static func _is_upper(c: String) -> bool:
	if c.is_empty():
		return false
	var code: int = c.unicode_at(0)
	return code >= 65 and code <= 90

static func tokenize(src: String) -> Array:
	var tokens: Array = []
	var i: int = 0
	var n: int = src.length()

	while i < n:
		while i < n and (src[i] == " " or src[i] == "\t" or src[i] == "\r"):
			i += 1
		if i >= n:
			break

		var c: String = src[i]

		if c == "\n":
			tokens.append(OpenUITokens.tok(T.NEWLINE, null, i))
			i += 1
			continue

		match c:
			"(":
				tokens.append(OpenUITokens.tok(T.LPAREN))
				i += 1
				continue
			")":
				tokens.append(OpenUITokens.tok(T.RPAREN))
				i += 1
				continue
			"[":
				tokens.append(OpenUITokens.tok(T.LBRACK))
				i += 1
				continue
			"]":
				tokens.append(OpenUITokens.tok(T.RBRACK))
				i += 1
				continue
			"{":
				tokens.append(OpenUITokens.tok(T.LBRACE))
				i += 1
				continue
			"}":
				tokens.append(OpenUITokens.tok(T.RBRACE))
				i += 1
				continue
			",":
				tokens.append(OpenUITokens.tok(T.COMMA))
				i += 1
				continue
			":":
				tokens.append(OpenUITokens.tok(T.COLON))
				i += 1
				continue
			".":
				tokens.append(OpenUITokens.tok(T.DOT))
				i += 1
				continue
			"?":
				tokens.append(OpenUITokens.tok(T.QUESTION))
				i += 1
				continue
			"+":
				tokens.append(OpenUITokens.tok(T.PLUS))
				i += 1
				continue
			"*":
				tokens.append(OpenUITokens.tok(T.STAR))
				i += 1
				continue
			"%":
				tokens.append(OpenUITokens.tok(T.PERCENT))
				i += 1
				continue

		if c == "=":
			if i + 1 < n and src[i + 1] == "=":
				tokens.append(OpenUITokens.tok(T.EQ_EQ))
				i += 2
			else:
				tokens.append(OpenUITokens.tok(T.EQUALS))
				i += 1
			continue

		if c == "!":
			if i + 1 < n and src[i + 1] == "=":
				tokens.append(OpenUITokens.tok(T.NOT_EQ))
				i += 2
			else:
				tokens.append(OpenUITokens.tok(T.NOT_OP))
				i += 1
			continue

		if c == ">":
			if i + 1 < n and src[i + 1] == "=":
				tokens.append(OpenUITokens.tok(T.GREATER_EQ))
				i += 2
			else:
				tokens.append(OpenUITokens.tok(T.GREATER))
				i += 1
			continue

		if c == "<":
			if i + 1 < n and src[i + 1] == "=":
				tokens.append(OpenUITokens.tok(T.LESS_EQ))
				i += 2
			else:
				tokens.append(OpenUITokens.tok(T.LESS))
				i += 1
			continue

		if c == "&":
			tokens.append(OpenUITokens.tok(T.AND_OP))
			i += 2 if (i + 1 < n and src[i + 1] == "&") else 1
			continue

		if c == "|":
			tokens.append(OpenUITokens.tok(T.OR_OP))
			i += 2 if (i + 1 < n and src[i + 1] == "|") else 1
			continue

		# Line comments: // or #
		if c == "#" or (c == "/" and i + 1 < n and src[i + 1] == "/"):
			while i < n and src[i] != "\n":
				i += 1
			continue

		if c == "/":
			tokens.append(OpenUITokens.tok(T.SLASH))
			i += 1
			continue

		# Double-quoted string literal
		if c == '"':
			var start: int = i
			i += 1
			var is_closed: bool = false
			while i < n:
				if src[i] == "\\":
					i += 2
				elif src[i] == '"':
					i += 1
					is_closed = true
					break
				else:
					i += 1
			var raw_str: String = src.substr(start, i - start)
			var json_str: String = raw_str if is_closed else (raw_str + '"')
			var parsed = JSON.parse_string(json_str)
			if typeof(parsed) == TYPE_STRING:
				tokens.append(OpenUITokens.tok(T.STR, parsed))
			else:
				# Fallback unescape for incomplete/malformed escape during streaming
				var inner: String = raw_str
				if inner.begins_with('"'):
					inner = inner.substr(1)
				if is_closed and inner.ends_with('"'):
					inner = inner.substr(0, inner.length() - 1)
				tokens.append(OpenUITokens.tok(T.STR, inner))
			continue

		# Single-quoted string literal
		if c == "'":
			i += 1
			var res: String = ""
			while i < n:
				if src[i] == "\\":
					i += 1
					if i < n:
						var esc: String = src[i]
						if esc == "'":
							res += "'"
						elif esc == "\\":
							res += "\\"
						elif esc == "n":
							res += "\n"
						elif esc == "t":
							res += "\t"
						else:
							res += esc
						i += 1
				elif src[i] == "'":
					i += 1
					break
				else:
					res += src[i]
					i += 1
			tokens.append(OpenUITokens.tok(T.STR, res))
			continue

		# Minus: negative number literal or subtraction
		var neg_literal: bool = false
		if c == "-":
			var after_value: bool = false
			if tokens.size() > 0:
				var pt: int = tokens[tokens.size() - 1]["t"]
				after_value = pt in [
					T.NUM, T.STR, T.IDENT, T.TYPE, T.RPAREN, T.RBRACK,
					T.TRUE_LIT, T.FALSE_LIT, T.NULL_LIT, T.STATE_VAR, T.BUILTIN_CALL
				]
			if not after_value and i + 1 < n and _is_digit(src[i + 1]):
				neg_literal = true
			else:
				tokens.append(OpenUITokens.tok(T.MINUS))
				i += 1
				continue

		# Number literal
		if _is_digit(c) or neg_literal:
			var start_n: int = i
			if src[i] == "-":
				i += 1
			while i < n and _is_digit(src[i]):
				i += 1
			if i < n and src[i] == "." and i + 1 < n and _is_digit(src[i + 1]):
				i += 1
				while i < n and _is_digit(src[i]):
					i += 1
			if i < n and (src[i] == "e" or src[i] == "E"):
				i += 1
				if i < n and (src[i] == "+" or src[i] == "-"):
					i += 1
				while i < n and _is_digit(src[i]):
					i += 1
			var num_str: String = src.substr(start_n, i - start_n)
			var num_val: float = num_str.to_float()
			tokens.append(OpenUITokens.tok(T.NUM, num_val))
			continue

		# State variable: $identifier
		if c == "$" and i + 1 < n and _is_alpha(src[i + 1]):
			var start_s: int = i
			i += 1
			while i < n and _is_alnum(src[i]):
				i += 1
			tokens.append(OpenUITokens.tok(T.STATE_VAR, src.substr(start_s, i - start_s), start_s))
			continue

		# Identifier or keyword
		if _is_alpha(c):
			var start_id: int = i
			while i < n and _is_alnum(src[i]):
				i += 1
			var word: String = src.substr(start_id, i - start_id)
			if word == "true":
				tokens.append(OpenUITokens.tok(T.TRUE_LIT))
				continue
			if word == "false":
				tokens.append(OpenUITokens.tok(T.FALSE_LIT))
				continue
			if word == "null":
				tokens.append(OpenUITokens.tok(T.NULL_LIT))
				continue
			var kind: int = T.TYPE if _is_upper(c) else T.IDENT
			tokens.append(OpenUITokens.tok(kind, word, start_id))
			continue

		# @-prefixed builtin/function/action call
		if c == "@" and i + 1 < n and _is_alpha(src[i + 1]):
			i += 1
			var start_b: int = i
			while i < n and _is_alnum(src[i]):
				i += 1
			tokens.append(OpenUITokens.tok(T.BUILTIN_CALL, src.substr(start_b, i - start_b), start_b - 1))
			continue

		# Skip unrecognized character
		i += 1

	tokens.append(OpenUITokens.tok(T.EOF))
	return tokens
