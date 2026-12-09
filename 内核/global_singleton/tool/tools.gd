class_name Tools
extends Object

## 检查字符是否在一个范围内
static func in_char_to_char(ch: String, minc: String, maxc: String) -> bool:
	if ch.length() != 1:
		return false
	var cmp_char = ord(ch)
	var cmpA_char = ord(minc)
	var cmpB_char = ord(maxc)
	return (cmp_char >= cmpA_char and cmp_char <= cmpB_char)
	# 0x41-0x5A = A-Z, 0x61-0x7A = a-z

static func get_char_set(s:String) -> String:
	var c1: int = 0
	var c2: int = 0
	var level: int = 0
	var character_set: String = ''
	for ch in s:
		match level:
			0:
				c1 = ord(ch)
				level += 1
			1:
				if ch != '-': return ''
				level += 1
			2:
				c2 = ord(ch)
				for num in range(c1, c2+1):
					character_set += char(num)
				level = 0
	return character_set
