#
# Copyright (C) 2025-2026 The Android Open Source Project
# Copyright (C) 2026 PitchBlack Recovery Project
#
# SPDX-License-Identifier: Apache-2.0
#

DEVICE_PATH := device/xiaomi/sm8750

# Inherit from device.mk configuration
$(call inherit-product, $(DEVICE_PATH)/device.mk)

## Device identifier
PRODUCT_DEVICE := sm8750
PRODUCT_NAME := pb_sm8750
PRODUCT_BRAND := Xiaomi
PRODUCT_MANUFACTURER := Xiaomi
PRODUCT_MODEL := Xiaomi 15

# PitchBlack Recovery Project (PBRP-16.0) official version metadata
# (vendor/pb/config/version.mk sets ro.pb.version & ro.modversion)
-include vendor/pb/config/version.mk

# Theme alignment for 1200x2670 punch-hole display
TW_STATUS_ICONS_ALIGN := center
