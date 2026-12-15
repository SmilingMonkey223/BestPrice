class_name SimRng
extends RefCounted

## Deterministic 32-bit xorshift PRNG with lossless integer state serialization.

var _state: int = 0x9E3779B9


func _init(seed_val: int = 1337) -> void:
	init(seed_val)


func init(seed_val: int) -> void:
	var s: int = seed_val & 0xFFFFFFFF
	if s == 0:
		s = 0x9E3779B9
	_state = s


func get_state() -> int:
	return _state & 0xFFFFFFFF


func set_state(s: int) -> void:
	var masked: int = s & 0xFFFFFFFF
	if masked == 0:
		masked = 0x9E3779B9
	_state = masked


func next_u32() -> int:
	var x: int = _state & 0xFFFFFFFF
	if x == 0:
		x = 0x9E3779B9
	x = (x ^ ((x << 13) & 0xFFFFFFFF)) & 0xFFFFFFFF
	x = (x ^ ((x >> 17) & 0xFFFFFFFF)) & 0xFFFFFFFF
	x = (x ^ ((x << 5) & 0xFFFFFFFF)) & 0xFFFFFFFF
	_state = x
	return x


func next_float() -> float:
	return float(next_u32()) / 4294967296.0


func range_float(lo: float, hi: float) -> float:
	if hi <= lo:
		return lo
	return lo + next_float() * (hi - lo)


func range_int(lo: int, hi: int) -> int:
	if hi <= lo:
		return lo
	var span: int = hi - lo + 1
	return lo + int(next_u32() % span)


func chance(prob: float) -> bool:
	if prob <= 0.0:
		return false
	if prob >= 1.0:
		return true
	return next_float() < prob


func pick_weighted(weights: Array) -> int:
	if weights.is_empty():
		return -1
	var total: float = 0.0
	for w in weights:
		var wf: float = float(w)
		if wf > 0.0:
			total += wf
	if total <= 0.0:
		return 0
	var roll: float = next_float() * total
	var acc: float = 0.0
	for i in range(weights.size()):
		var wf: float = maxf(0.0, float(weights[i]))
		acc += wf
		if roll < acc:
			return i
	return weights.size() - 1
