#!/usr/bin/env python3
"""Patch bootable/recovery/gui2/gui2_input.cpp for Tap-to-Wake (KEY_WAKEUP / KEY_GOTO / screen-off touch)."""
import os
import sys

def main():
    if len(sys.argv) != 2:
        sys.exit(f"Usage: {sys.argv[0]} <bootable/recovery>")
    inp = os.path.join(sys.argv[1], "gui2", "gui2_input.cpp")
    src = open(inp, "r", encoding="utf-8").read()

    if "KEY_WAKEUP" in src and "screen_off_input && primary_index >= 0" in src:
        print("gui2_input.cpp already patched for DT2W")
        return

    # 1. Handle KEY_WAKEUP / KEY_GOTO in process_key_event
    old_key = """static void process_key_event(const input_event& event) {
  if (event.type != EV_KEY || event.value == 2) return;"""
    new_key = """static void process_key_event(const input_event& event) {
  if (event.type != EV_KEY || event.value == 2) return;

  if (event.code == KEY_WAKEUP || event.code == KEY_GOTO) {
    if (screen_off_input && event.value != 0) {
      queue_key_action(gui2_key_action::TOGGLE_SCREEN);
    }
    return;
  }"""
    assert old_key in src, "process_key_event anchor not found"
    src = src.replace(old_key, new_key, 1)

    # 2. Wake cleanly on screen-off touch contact without passing a click to LVGL
    old_touch = """    if (primary_index >= 0) {
      primary_touch_id = touch_events[primary_index].id;
      pointer_state.point = gesture_touches[primary_index].point;
      pointer_state.state = LV_INDEV_STATE_PRESSED;
    }"""
    new_touch = """    if (screen_off_input && primary_index >= 0) {
      queue_key_action(gui2_key_action::TOGGLE_SCREEN);
    }

    if (primary_index >= 0) {
      primary_touch_id = touch_events[primary_index].id;
      pointer_state.point = gesture_touches[primary_index].point;
      pointer_state.state = LV_INDEV_STATE_PRESSED;
    }"""
    assert old_touch in src, "consume_touch_frame anchor not found"
    src = src.replace(old_touch, new_touch, 1)

    # 3. Also wake on legacy EV_ABS touch while screen_off_input
    old_abs = """          pointer_state.state = event.code == 1 ? LV_INDEV_STATE_PRESSED : LV_INDEV_STATE_RELEASED;
        }
        input_activity = true;"""
    new_abs = """          pointer_state.state = event.code == 1 ? LV_INDEV_STATE_PRESSED : LV_INDEV_STATE_RELEASED;
        }
        if (screen_off_input && pointer_state.state == LV_INDEV_STATE_PRESSED) {
          queue_key_action(gui2_key_action::TOGGLE_SCREEN);
        }
        input_activity = true;"""
    assert old_abs in src, "EV_ABS anchor not found"
    src = src.replace(old_abs, new_abs, 1)

    open(inp, "w", encoding="utf-8").write(src)
    print("Patched gui2_input.cpp cleanly for Tap-to-Wake (DT2W)")

if __name__ == "__main__":
    main()
