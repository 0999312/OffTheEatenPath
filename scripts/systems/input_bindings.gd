class_name InputBindings
extends RefCounted
## 键位与手柄绑定：运行时改 InputMap，存 user://settings.cfg 的 [input] 段。
##
## 为什么不做成 autoload：这里只有静态查表与 InputMap 读写，没有生命周期；
## 设置页、启动流程与测试都直接调用静态方法，少一个单例。
##
## 每个动作在键盘/手柄各有一份覆盖；没有键 = 没自定义过，空数组 = 玩家主动解绑。
## 默认值不写死在代码里，而是在 GameBootstrap 补完 A/B 之后从 InputMap 抓一份，
## 这样「恢复默认」不会和 project.godot 或手柄初始化逻辑各说各话。

const DEVICE_KEYBOARD := "keyboard"
const DEVICE_GAMEPAD := "gamepad"
const KEY_BINDINGS := "bindings"

## 会出现在设置页的动作。顺序 = 面板组在前、通用操作在后。
## label 是 i18n key，冲突提示里用得到。
## 手柄按钮显示名。引擎的 as_text() 会写成「Joypad Button 0 (A)」，
## 在 150px 的按钮里放不下，这里只取常用键的短名；其余回落到 as_text。
const JOY_BUTTON_NAMES := {
	JOY_BUTTON_A: "A",
	JOY_BUTTON_B: "B",
	JOY_BUTTON_X: "X",
	JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back",
	JOY_BUTTON_GUIDE: "Guide",
	JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "D-Pad Up",
	JOY_BUTTON_DPAD_DOWN: "D-Pad Down",
	JOY_BUTTON_DPAD_LEFT: "D-Pad Left",
	JOY_BUTTON_DPAD_RIGHT: "D-Pad Right",
}

const ACTIONS := [
	{"id": "panel_craft", "label": "ui.craft.title"},
	{"id": "panel_research", "label": "ui.research.title"},
	{"id": "panel_catalog", "label": "ui.catalog.title"},
	{"id": "panel_facility", "label": "ui.facility.title"},
	{"id": "panel_merchant", "label": "ui.merchant.title"},
	{"id": "panel_mail", "label": "ui.mail.title"},
	{"id": "panel_orders", "label": "ui.order.title"},
	{"id": "panel_settings", "label": "ui.settings.title"},
	{"id": "panel_warehouse", "label": "ui.warehouse.title"},
	{"id": "ui_accept", "label": "ui.settings.action_accept"},
	{"id": "ui_cancel", "label": "ui.settings.action_cancel"},
	{"id": "ui_up", "label": "ui.settings.action_up"},
	{"id": "ui_down", "label": "ui.settings.action_down"},
	{"id": "ui_left", "label": "ui.settings.action_left"},
	{"id": "ui_right", "label": "ui.settings.action_right"},
	{"id": "ui_focus_next", "label": "ui.settings.action_focus_next"},
	{"id": "ui_focus_prev", "label": "ui.settings.action_focus_prev"},
]

## 启动时抓下来的默认事件（序列化后的 dictionary），reset_all 用
static var _defaults: Dictionary = {}
static var _defaults_ready := false


## 抓当前 InputMap 的默认值。必须在 GameBootstrap 补完 A/B 之后调用。
static func capture_defaults() -> void:
	_defaults.clear()
	for spec in ACTIONS:
		var action := String(spec["id"])
		if not InputMap.has_action(action):
			continue
		var keyboard: Array = []
		var gamepad: Array = []
		for event in InputMap.action_get_events(action):
			if event is InputEventKey:
				keyboard.append(_to_data(event))
			elif event is InputEventJoypadButton or event is InputEventJoypadMotion:
				gamepad.append(_to_data(event))
		_defaults[action] = {
			DEVICE_KEYBOARD: keyboard,
			DEVICE_GAMEPAD: gamepad,
		}
	_defaults_ready = true


## 把玩家保存过的覆盖应用到 InputMap。只动有覆盖的那一侧，鼠标事件不碰。
static func apply_saved() -> void:
	if not _defaults_ready:
		capture_defaults()
	var saved := _saved_bindings()
	for spec in ACTIONS:
		var action := String(spec["id"])
		var per_value: Variant = saved.get(action, {})
		if not per_value is Dictionary:
			continue
		var per: Dictionary = per_value
		if per.has(DEVICE_KEYBOARD):
			_replace_device(action, DEVICE_KEYBOARD, _as_data_array(per[DEVICE_KEYBOARD]))
		if per.has(DEVICE_GAMEPAD):
			_replace_device(action, DEVICE_GAMEPAD, _as_data_array(per[DEVICE_GAMEPAD]))


## 写入一个绑定并立即生效。返回 {ok, conflict_action}。
static func set_binding(action: StringName, device: String, event: InputEvent) -> Dictionary:
	var id := String(action)
	if not is_managed(id) or not _valid_device(device):
		return {"ok": false, "conflict_action": ""}
	var data := _to_data(event)
	if data.is_empty() or not _data_matches_device(data, device):
		return {"ok": false, "conflict_action": ""}
	var conflict := _find_conflict(id, device, data)
	if not conflict.is_empty():
		return {"ok": false, "conflict_action": conflict}
	var saved := _saved_bindings()
	var per_value: Variant = saved.get(id, {})
	var per: Dictionary = per_value if per_value is Dictionary else {}
	per[device] = [data]
	saved[id] = per
	SettingsStore.set_value(SettingsStore.SECTION_INPUT, KEY_BINDINGS, saved)
	_replace_device(id, device, [data])
	return {"ok": true, "conflict_action": ""}


## 主动解绑：持久化空数组，并把这一侧的事件全部移除。
static func clear_binding(action: StringName, device: String) -> void:
	var id := String(action)
	if not is_managed(id) or not _valid_device(device):
		return
	var saved := _saved_bindings()
	var per_value: Variant = saved.get(id, {})
	var per: Dictionary = per_value if per_value is Dictionary else {}
	per[device] = []
	saved[id] = per
	SettingsStore.set_value(SettingsStore.SECTION_INPUT, KEY_BINDINGS, saved)
	_replace_device(id, device, [])


## 清掉所有覆盖，把键盘/手柄恢复成启动时抓到的默认值。
static func reset_all() -> void:
	if not _defaults_ready:
		return
	SettingsStore.erase_section(SettingsStore.SECTION_INPUT)
	for spec in ACTIONS:
		var action := String(spec["id"])
		var per_value: Variant = _defaults.get(action, {})
		if not per_value is Dictionary:
			continue
		var per: Dictionary = per_value
		_replace_device(action, DEVICE_KEYBOARD, _as_data_array(per.get(DEVICE_KEYBOARD, [])))
		_replace_device(action, DEVICE_GAMEPAD, _as_data_array(per.get(DEVICE_GAMEPAD, [])))


## 这个动作在这一侧是否被玩家改过（含主动解绑成空数组）
static func has_saved_override(action: StringName, device: String) -> bool:
	var per_value: Variant = _saved_bindings().get(String(action), {})
	return per_value is Dictionary and per_value.has(device)


static func is_managed(action: StringName) -> bool:
	var id := String(action)
	for spec in ACTIONS:
		if String(spec["id"]) == id:
			return true
	return false


## 给设置页用的本地化动作名；不在管理表里的返回动作 id 本身。
static func label_for(action: StringName) -> String:
	var id := String(action)
	for spec in ACTIONS:
		if String(spec["id"]) == id:
			return I18n.t(String(spec["label"]))
	return id


## 当前 InputMap 里这一侧的事件（显示与测试都靠它）
static func device_events(action: StringName, device: String) -> Array:
	var result: Array = []
	var id := String(action)
	if not InputMap.has_action(id):
		return result
	for event in InputMap.action_get_events(id):
		if _event_is_device(event, device):
			result.append(event)
	return result


## 一行的显示文案：多个默认事件用「 / 」连接，最多显示三个再加 +N。
static func describe_binding(action: StringName, device: String) -> String:
	var labels: Array[String] = []
	for event in device_events(action, device):
		var text := describe_event(event)
		if not text.is_empty() and not labels.has(text):
			labels.append(text)
	if labels.is_empty():
		return ""
	if labels.size() <= 3:
		return " / ".join(PackedStringArray(labels))
	return "%s / %s / %s +%d" % [labels[0], labels[1], labels[2], labels.size() - 3]


static func describe_event(event: InputEvent) -> String:
	if event is InputEventKey:
		var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		var text := OS.get_keycode_string(code)
		if code == KEY_KP_ENTER:
			text = "Num Enter"
		if text.is_empty():
			text = event.as_text()
		var prefix := ""
		if event.ctrl_pressed:
			prefix += "Ctrl+"
		if event.alt_pressed:
			prefix += "Alt+"
		if event.shift_pressed:
			prefix += "Shift+"
		if event.meta_pressed:
			prefix += "Meta+"
		return prefix + text
	if event is InputEventJoypadButton:
		var text: String = String(JOY_BUTTON_NAMES.get(event.button_index, ""))
		if text.is_empty():
			text = event.as_text()
		return text if not text.is_empty() else "Btn %d" % event.button_index
	if event is InputEventJoypadMotion:
		return _describe_axis(event)
	return ""


# ─── 内部 ───


static func _saved_bindings() -> Dictionary:
	var value: Variant = SettingsStore.get_value(SettingsStore.SECTION_INPUT, KEY_BINDINGS, {})
	return value if value is Dictionary else {}


static func _valid_device(device: String) -> bool:
	return device == DEVICE_KEYBOARD or device == DEVICE_GAMEPAD


static func _event_is_device(event: InputEvent, device: String) -> bool:
	if device == DEVICE_KEYBOARD:
		return event is InputEventKey
	if device == DEVICE_GAMEPAD:
		# 左摇杆方向是 InputEventJoypadMotion，和 D-pad 一样属于手柄操作；
		# 只改按钮会留下旧的摇杆事件，出现「改了键却还在走」的幽灵输入。
		return event is InputEventJoypadButton or event is InputEventJoypadMotion
	return false


static func _data_matches_device(data: Dictionary, device: String) -> bool:
	if device == DEVICE_KEYBOARD:
		return String(data.get("type", "")) == "key"
	if device == DEVICE_GAMEPAD:
		var kind := String(data.get("type", ""))
		return kind == "joy" or kind == "joy_axis"
	return false


## 只在设置页管理的动作之间查冲突。引擎自带的 ui_text_* / ui_select 有合法重叠
## （例如 ui_accept 与 ui_text_submit 都含 Enter），拿它们当冲突会误伤。
static func _find_conflict(action: String, device: String, data: Dictionary) -> String:
	for spec in ACTIONS:
		var other := String(spec["id"])
		if other == action:
			continue
		for event in device_events(other, device):
			if _matches(event, data):
				return other
	return ""


static func _matches(event: InputEvent, data: Dictionary) -> bool:
	var type := String(data.get("type", ""))
	if type == "key" and event is InputEventKey:
		var use_physical := bool(data.get("physical", true))
		var code := int(data.get("code", 0))
		var event_code := 0
		if use_physical and event.physical_keycode != 0:
			event_code = event.physical_keycode
		elif not use_physical and event.keycode != 0:
			event_code = event.keycode
		elif event.physical_keycode != 0:
			event_code = event.physical_keycode
		else:
			event_code = event.keycode
		if event_code != code:
			return false
		return (
			event.shift_pressed == bool(data.get("shift", false))
			and event.ctrl_pressed == bool(data.get("ctrl", false))
			and event.alt_pressed == bool(data.get("alt", false))
			and event.meta_pressed == bool(data.get("meta", false))
		)
	if type == "joy" and event is InputEventJoypadButton:
		return event.button_index == int(data.get("button", -1))
	if type == "joy_axis" and event is InputEventJoypadMotion:
		return (
			event.axis == int(data.get("axis", -1))
			and is_equal_approx(event.axis_value, float(data.get("value", 0.0)))
		)
	return false


static func _replace_device(action: String, device: String, entries: Array) -> void:
	if not InputMap.has_action(action):
		return
	for event in InputMap.action_get_events(action):
		if _event_is_device(event, device):
			InputMap.action_erase_event(action, event)
	for entry in entries:
		if entry is Dictionary:
			var event := _to_event(entry)
			if event != null:
				InputMap.action_add_event(action, event)


static func _to_data(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var use_physical: bool = event.physical_keycode != 0
		var code: int = event.physical_keycode if use_physical else event.keycode
		if code == 0:
			return {}
		return {
			"type": "key",
			"code": code,
			"physical": use_physical,
			"shift": event.shift_pressed,
			"ctrl": event.ctrl_pressed,
			"alt": event.alt_pressed,
			"meta": event.meta_pressed,
		}
	if event is InputEventJoypadButton:
		return {"type": "joy", "button": int(event.button_index)}
	if event is InputEventJoypadMotion:
		if absf(event.axis_value) < 0.5:
			return {}
		# 摇杆/扳机只存方向，避免玩家轻推 0.6 之后必须推过同一阈值才触发。
		return {"type": "joy_axis", "axis": int(event.axis), "value": 1.0 if event.axis_value > 0.0 else -1.0}
	return {}


static func _to_event(data: Dictionary) -> InputEvent:
	var type := String(data.get("type", ""))
	if type == "key":
		var key := InputEventKey.new()
		var code := int(data.get("code", 0))
		if bool(data.get("physical", true)):
			key.physical_keycode = code
		else:
			key.keycode = code
		key.shift_pressed = bool(data.get("shift", false))
		key.ctrl_pressed = bool(data.get("ctrl", false))
		key.alt_pressed = bool(data.get("alt", false))
		key.meta_pressed = bool(data.get("meta", false))
		key.device = -1
		return key
	if type == "joy":
		var joy := InputEventJoypadButton.new()
		joy.button_index = int(data.get("button", 0))
		joy.device = -1
		return joy
	if type == "joy_axis":
		var motion := InputEventJoypadMotion.new()
		motion.axis = int(data.get("axis", 0))
		motion.axis_value = float(data.get("value", 0.0))
		motion.device = -1
		return motion
	return null


static func _describe_axis(event: InputEventJoypadMotion) -> String:
	var value := event.axis_value
	if absf(value) < 0.5:
		return ""
	if event.axis == JOY_AXIS_TRIGGER_LEFT:
		return "LT"
	if event.axis == JOY_AXIS_TRIGGER_RIGHT:
		return "RT"
	var arrow := "→"
	if event.axis == 1 or event.axis == 3:
		arrow = "↓" if value > 0.0 else "↑"
	else:
		arrow = "→" if value > 0.0 else "←"
	var stick := "R-Stick" if event.axis >= 2 else "L-Stick"
	return "%s %s" % [stick, arrow]


static func _as_data_array(value: Variant) -> Array:
	return value if value is Array else []
