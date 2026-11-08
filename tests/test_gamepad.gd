extends GutTest
## 手柄映射：A/B 接进框架的确认/返回动作，且重复装配不会越加越多。


func test_joypad_a_and_b_are_mapped_to_accept_and_cancel() -> void:
	assert_true(_has_button(&"ui_accept", JOY_BUTTON_A), "ui_accept 没有接手柄 A")
	assert_true(_has_button(&"ui_cancel", JOY_BUTTON_B), "ui_cancel 没有接手柄 B")


func test_joypad_events_reach_the_actions() -> void:
	var accept := InputEventJoypadButton.new()
	accept.button_index = JOY_BUTTON_A
	accept.pressed = true
	accept.device = 0
	assert_true(InputMap.event_is_action(accept, &"ui_accept"), "手柄 A 不触发 ui_accept")
	var cancel := InputEventJoypadButton.new()
	cancel.button_index = JOY_BUTTON_B
	cancel.pressed = true
	cancel.device = 0
	assert_true(InputMap.event_is_action(cancel, &"ui_cancel"), "手柄 B 不触发 ui_cancel")


func test_binding_is_idempotent() -> void:
	var before := InputMap.action_get_events(&"ui_accept").size()
	GameBootstrap._ensure_gamepad_bindings()
	assert_eq(InputMap.action_get_events(&"ui_accept").size(), before, "重复装配重复添加了按钮")


func _has_button(action: StringName, button: JoyButton) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and event.button_index == button and event.device == -1:
			return true
	return false
