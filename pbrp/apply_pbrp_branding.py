#!/usr/bin/env python3
"""Apply authentic PitchBlack Recovery Project (PBRP-16.0) OLED theme, splash,
and branding cleanly onto twrp-16.0 bootable/recovery (LVGL gui2) while keeping
100% of Android 16/17 ColorOS 17 decryption and SM8750 hardware support intact."""
from __future__ import annotations

import pathlib
import re
import sys


def replace_exact(path: pathlib.Path, pairs: list[tuple[str, str]]) -> None:
    text = path.read_text(encoding="utf-8")
    for old, new in pairs:
        if old not in text:
            raise RuntimeError(f"[{path}] expected snippet not found:\n{old}")
        text = text.replace(old, new, 1)
    path.write_text(text, encoding="utf-8")


def patch_ui_metrics(root: pathlib.Path) -> None:
    p = root / "gui2/core/ui_metrics.cpp"
    replace_exact(p, [
        ("p.card_color = lv_color_hex(0x252525);", "p.card_color = lv_color_hex(0x111111);"),
        ("p.nav_color = lv_color_hex(0x252525);", "p.nav_color = lv_color_hex(0x0C0C0C);"),
        ("p.outline = lv_color_hex(0x3B3B3B);", "p.outline = lv_color_hex(0x242424);"),
        ("p.accent_soft = lv_color_hex(0x9BC5E9);", "p.accent_soft = lv_color_hex(0xFF6F60);"),
        ("p.accent_surface = lv_color_hex(0x0E1B2E);", "p.accent_surface = lv_color_hex(0x2A0E0E);"),
        ("p.key_panel = lv_color_hex(0x141414);", "p.key_panel = lv_color_hex(0x080808);"),
        ("p.key_fill = lv_color_hex(0x3C3C3C);", "p.key_fill = lv_color_hex(0x1C1C1C);"),
        ("p.key_pressed = lv_color_hex(0x585858);", "p.key_pressed = lv_color_hex(0xE53935);"),
        ("p.accent = lv_color_hex(dark ? 0x347FF1 : 0x3482FF);", "p.accent = lv_color_hex(dark ? 0xE53935 : 0xD32F2F);"),
    ])
    print(f"[PBRP] patched OLED PitchBlack palette: {p}")


def patch_splash(root: pathlib.Path) -> None:
    p = root / "gui2/shell/splash.cpp"
    text = p.read_text(encoding="utf-8")
    if "constexpr uint32_t kFill = 0x8E8E93;" not in text:
        raise RuntimeError(f"[{p}] kFill constant not found")
    text = text.replace(
        "constexpr uint32_t kFill = 0x8E8E93;",
        "constexpr uint32_t kFill = 0xE53935;",
        1,
    )
    pattern = re.compile(
        r"// Letters pop in one after another.*?void create_logo\(lv_obj_t\* root, const gui2_core::ui_metrics& metrics\) \{.*?\n\}\n\n\}  // namespace",
        re.DOTALL,
    )
    if not pattern.search(text):
        raise RuntimeError(f"[{p}] create_logo block not found")

    replacement = """void finish_pbrp_intro(lv_anim_t*) {
  intro_finished = true;
}

// PitchBlack Recovery Project (PBRP-16.0) OLED splash emblem.
void create_logo(lv_obj_t* root, const gui2_core::ui_metrics& metrics) {
  intro_finished = false;
  arrow = nullptr;

  lv_obj_t* box = lv_obj_create(root);
  lv_obj_set_size(box, metrics.width * 84 / 100, LV_SIZE_CONTENT);
  gui2_core::set_surface_style(box, lv_color_hex(0x000000), LV_OPA_TRANSP);
  lv_obj_set_style_pad_all(box, 0, LV_PART_MAIN);
  lv_obj_set_style_pad_row(box, gui2_core::ui_px(22), LV_PART_MAIN);
  lv_obj_set_layout(box, LV_LAYOUT_FLEX);
  lv_obj_set_flex_flow(box, LV_FLEX_FLOW_COLUMN);
  lv_obj_set_flex_align(box, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_CENTER);
  gui2_core::disable_scrolling(box);
  lv_obj_align(box, LV_ALIGN_TOP_MID, 0, metrics.height * 34 / 100);
  lv_obj_set_style_opa(box, LV_OPA_TRANSP, LV_PART_MAIN);

  const lv_font_t* title_font = metrics.brand_font != nullptr ? metrics.brand_font : metrics.text_font;
  const lv_font_t* sub_font = metrics.status_font != nullptr ? metrics.status_font : metrics.text_font;

  lv_obj_t* title = create_label(box, title_font, 0xFFFFFF, "PBRP");
  lv_obj_set_style_text_letter_space(title, gui2_core::ui_px(12), LV_PART_MAIN);

  lv_obj_t* bar = lv_obj_create(box);
  lv_obj_set_size(bar, metrics.width * 24 / 100, std::max(4, gui2_core::ui_px(8)));
  gui2_core::set_surface_style(bar, lv_color_hex(0xE53935), LV_OPA_COVER);
  lv_obj_set_style_radius(bar, LV_RADIUS_CIRCLE, LV_PART_MAIN);
  lv_obj_set_style_pad_all(bar, 0, LV_PART_MAIN);
  gui2_core::disable_scrolling(bar);

  lv_obj_t* sub = create_label(box, sub_font, 0xB8B8BE, "PITCHBLACK RECOVERY");
  lv_obj_set_style_text_letter_space(sub, gui2_core::ui_px(4), LV_PART_MAIN);

  animate(box, set_opacity, LV_OPA_TRANSP, LV_OPA_COVER, 480, 120,
          lv_anim_path_ease_out, finish_pbrp_intro);
}

}  // namespace"""
    text = pattern.sub(replacement, text, count=1)
    p.write_text(text, encoding="utf-8")
    print(f"[PBRP] patched OLED PBRP splash: {p}")


def patch_branding(root: pathlib.Path) -> None:
    vh = root / "variables.h"
    replace_exact(vh, [
        ('#define TW_MAIN_VERSION_STR       "3.7.1_16"', '#define TW_MAIN_VERSION_STR       "PBRP-4.0_16"'),
        ('#define TW_RECOVERY_NAME            "TWRP"', '#define TW_RECOVERY_NAME            "PBRP"'),
    ])
    print(f"[PBRP] patched version strings: {vh}")

    en = root / "gui2/i18n/en.cpp"
    text = en.read_text(encoding="utf-8")
    count = text.count("YARP")
    if count == 0:
        raise RuntimeError(f"[{en}] expected YARP strings not found")
    en.write_text(text.replace("YARP", "PBRP"), encoding="utf-8")
    print(f"[PBRP] replaced {count} YARP brand strings with PBRP in {en}")


def main() -> int:
    if len(sys.argv) != 2:
        print(f"Usage: {sys.argv[0]} <path-to-bootable/recovery>", file=sys.stderr)
        return 2
    root = pathlib.Path(sys.argv[1])
    patch_ui_metrics(root)
    patch_splash(root)
    patch_branding(root)
    print("[PBRP] ALL PBRP-16.0 branding & OLED theme patches applied cleanly!")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
