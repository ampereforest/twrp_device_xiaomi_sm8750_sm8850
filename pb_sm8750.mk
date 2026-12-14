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
-include vendor/pb/config/version.mk

PRODUCT_PROPERTY_OVERRIDES += \
    ro.pb.version=PBRP-4.0-16.0-dada \
    ro.modversion=PBRP-16.0-dada

# Theme alignment for 1200x2670 punch-hole display
TW_STATUS_ICONS_ALIGN := center
