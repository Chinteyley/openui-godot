class_name OpenUITokens
extends RefCounted

enum T {
	IDENT,
	TYPE,
	STR,
	NUM,
	TRUE_LIT,
	FALSE_LIT,
	NULL_LIT,
	LPAREN,
	RPAREN,
	LBRACK,
	RBRACK,
	LBRACE,
	RBRACE,
	COMMA,
	COLON,
	EQUALS,
	NEWLINE,
	EOF,
	STATE_VAR,
	DOT,
	QUESTION,
	PLUS,
	MINUS,
	STAR,
	SLASH,
	PERCENT,
	EQ_EQ,
	NOT_EQ,
	GREATER,
	LESS,
	GREATER_EQ,
	LESS_EQ,
	AND_OP,
	OR_OP,
	NOT_OP,
	BUILTIN_CALL,
}

static func tok(t: int, v = null, start: int = -1) -> Dictionary:
	var d: Dictionary = {"t": t}
	if v != null:
		d["v"] = v
	if start >= 0:
		d["start"] = start
	return d
