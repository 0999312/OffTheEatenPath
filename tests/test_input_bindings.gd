extends GutTest
## 输入重绑定：改键立即进 InputMap、写进 settings.cfg 的 [input] 段；
## 冲突拒绝、主动清除、恢复默认；手柄自定义不被 GameBootstrap 的 A/B 补齐覆盖。

const TEST_SETTINGS_PATH := "user://__test_input_bindings.cfg"

var _original_path: String


func before_each() -> void:
	_original_path = SettingsStore.path
	SettingsStore.path = TEST_SETTINGS_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))
	InputBindings.capture_defaults()


func after_each() -> void:
	InputBindings.reset_all()
	SettingsStore.path = _original_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))
	InputBindings.capture_defaults()


func test_registry_covers_panels_and_navigation() -> void:
	assert_true(InputBindings.is_managed(&"panel_craft"), "灶台应有可改键位")
	assert_true(InputBindings.is_managed(&"panel_orders"), "订单板应有可改键位")
	assert_true(InputBindings.is_managed(&"ui_focus_next"), "焦点下一个应有可改键位")
	assert_false(InputBindings.is_managed(&"ui_back"), "右键返回固定，不参与重绑定")
	assert_eq(InputBindings.ACTIONS.size(), 17, "注册表数量变了要同步设置页与文档")
	assert_false(InputBindings.label_for(&"panel_craft").is_empty(), "动作名要有本地化文案")


func test_keyboard_rebind_persists_and_replaces_old_event() -> void:
	assert_true(InputMap.has_action("panel_craft"), "动作应存在")
	var result := InputBindings.set_binding(&"panel_craft", InputBindings.DEVICE_KEYBOARD, _key(KEY_K))
	assert_true(bool(result.get("ok", false)), "K 应该能绑给灶台")
	assert_true(_has_key(&"panel_craft", KEY_K), "InputMap 没换成 K")
	assert_false(_has_key(&"panel_craft", KEY_C), "旧的 C 应该被移除")
	assert_true(InputBindings.has_saved_override(&"panel_craft", InputBindings.DEVICE_KEYBOARD), "覆盖没写进 settings.cfg")
	assert_eq(InputBindings.describe_binding(&"panel_craft", InputBindings.DEVICE_KEYBOARD), "K", "按钮显示应更新")


func test_saved_binding_reapplies_after_restart() -> void:
	InputBindings.set_binding(&"panel_craft", InputBindings.DEVICE_KEYBOARD, _key(KEY_K))
	# 模拟重启：InputMap 回到工程默认，再由 apply_saved() 回放 settings.cfg
	for event in InputMap.action_get_events(&"panel_craft"):
		if event is InputEventKey:
			InputMap.action_erase_event(&"panel_craft", event)
	assert_false(_has_key(&"panel_craft", KEY_K), "重启前不应还留着自定义键")
	InputBindings.apply_saved()
	assert_true(_has_key(&"panel_craft", KEY_K), "重启后没有回放保存的 K")
	assert_false(_has_key(&"panel_craft", KEY_C), "回放后不应同时保留默认 C")


func test_conflict_is_rejected_without_touching_old_binding() -> void:
	var result := InputBindings.set_binding(&"panel_craft", InputBindings.DEVICE_KEYBOARD, _key(KEY_V))
	assert_false(bool(result.get("ok", false)), "V 已被图鉴占用，应该拒绝")
	assert_eq(String(result.get("conflict_action", "")), "panel_catalog", "应指出占用动作")
	assert_true(_has_key(&"panel_craft", KEY_C), "冲突不应改掉原来的 C")
	assert_false(_has_key(&"panel_craft", KEY_V), "冲突键不应写进灶台")


func test_clear_binding_removes_device_events() -> void:
	InputBindings.clear_binding(&"panel_craft", InputBindings.DEVICE_KEYBOARD)
	assert_false(_has_key(&"panel_craft", KEY_C), "清除后不应再有 C")
	assert_eq(InputBindings.device_events(&"panel_craft", InputBindings.DEVICE_KEYBOARD).size(), 0, "键盘侧应为空")
	assert_true(InputBindings.has_saved_override(&"panel_craft", InputBindings.DEVICE_KEYBOARD), "主动解绑也要记住")
	assert_eq(InputBindings.describe_binding(&"panel_craft", InputBindings.DEVICE_KEYBOARD), "", "空绑定显示为空，由设置页换成「未设置」")


func test_reset_all_restores_defaults_and_erases_section() -> void:
	InputBindings.set_binding(&"panel_craft", InputBindings.DEVICE_KEYBOARD, _key(KEY_K))
	InputBindings.reset_all()
	assert_true(_has_key(&"panel_craft", KEY_C), "恢复默认后 C 应该回来")
	assert_false(_has_key(&"panel_craft", KEY_K), "自定义的 K 应该消失")
	assert_false(SettingsStore.has_value(SettingsStore.SECTION_INPUT, InputBindings.KEY_BINDINGS), "[input] 段应该被清掉")


func test_gamepad_rebind_survives_bootstrap_ab_fill() -> void:
	var result := InputBindings.set_binding(&"ui_accept", InputBindings.DEVICE_GAMEPAD, _joy(JOY_BUTTON_X))
	assert_true(bool(result.get("ok", false)), "X 应该能绑给确认")
	GameBootstrap._ensure_gamepad_bindings()
	assert_true(_has_button(&"ui_accept", JOY_BUTTON_X), "自定义 X 被 A/B 补齐覆盖了")
	assert_false(_has_button(&"ui_accept", JOY_BUTTON_A), "补齐逻辑不应再塞回 A")


func test_capture_defaults_contains_ab_after_bootstrap() -> void:
	InputBindings.reset_all()
	assert_true(_has_button(&"ui_accept", JOY_BUTTON_A), "默认应包含手柄 A")
	assert_true(_has_button(&"ui_cancel", JOY_BUTTON_B), "默认应包含手柄 B")


func test_default_direction_has_dpad_and_stick() -> void:
	InputBindings.reset_all()
	assert_true(_has_button(&"ui_up", JOY_BUTTON_DPAD_UP), "默认方向应含 D-pad 上")
	assert_true(_has_axis(&"ui_up", JOY_AXIS_LEFT_Y, -1.0), "默认方向应含左摇杆上")
	var text := InputBindings.describe_binding(&"ui_up", InputBindings.DEVICE_GAMEPAD)
	assert_string_contains(text, "L-Stick", "摇杆方向要有可读文案：%s" % text)


func test_gamepad_axis_rebind_removes_default_stick_events() -> void:
	var result := InputBindings.set_binding(&"ui_up", InputBindings.DEVICE_GAMEPAD, _joy(JOY_BUTTON_X))
	assert_true(bool(result.get("ok", false)), "上方向应该能改到手柄 X")
	assert_true(_has_button(&"ui_up", JOY_BUTTON_X), "新手柄键没写进去")
	assert_false(_has_button(&"ui_up", JOY_BUTTON_DPAD_UP), "旧 D-pad 事件应移除")
	assert_false(_has_axis(&"ui_up", JOY_AXIS_LEFT_Y, -1.0), "旧左摇杆事件应移除，避免改键后仍在走")
	assert_eq(InputBindings.describe_binding(&"ui_up", InputBindings.DEVICE_GAMEPAD), "X", "按钮显示应更新")


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	event.device = -1
	return event


func _joy(button: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	event.device = -1
	return event


func _has_key(action: StringName, code: Key) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key := event as InputEventKey
			if key.physical_keycode == code or key.keycode == code:
				return true
	return false


func _has_button(action: StringName, button: JoyButton) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and event.button_index == button:
			return true
	return false


func _has_axis(action: StringName, axis: JoyAxis, value: float) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadMotion:
			var motion := event as InputEventJoypadMotion
			if motion.axis == axis and is_equal_approx(motion.axis_value, value):
				return true
	return false
