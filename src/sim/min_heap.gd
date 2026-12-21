class_name MinHeap
extends RefCounted
## Binärer Min-Heap für Prioritätswarteschlangen (Wegfindung).

var _keys := PackedFloat32Array()
var _vals := PackedInt32Array()


func size() -> int:
	return _keys.size()


func is_empty() -> bool:
	return _keys.is_empty()


func push(key: float, val: int) -> void:
	_keys.append(key)
	_vals.append(val)
	var i := _keys.size() - 1
	while i > 0:
		var parent := (i - 1) >> 1
		if _keys[parent] <= _keys[i]:
			break
		_swap(i, parent)
		i = parent


## Gibt den Wert mit dem kleinsten Schlüssel zurück und entfernt ihn.
func pop() -> int:
	var top := _vals[0]
	var last := _keys.size() - 1
	_keys[0] = _keys[last]
	_vals[0] = _vals[last]
	_keys.resize(last)
	_vals.resize(last)
	var i := 0
	var n := last
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var m := i
		if l < n and _keys[l] < _keys[m]:
			m = l
		if r < n and _keys[r] < _keys[m]:
			m = r
		if m == i:
			break
		_swap(i, m)
		i = m
	return top


func _swap(a: int, b: int) -> void:
	var k := _keys[a]
	_keys[a] = _keys[b]
	_keys[b] = k
	var v := _vals[a]
	_vals[a] = _vals[b]
	_vals[b] = v
