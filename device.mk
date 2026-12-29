# Copyright (C) 2024 The Android Open Source Project
# SPDX-License-Identifier: Apache-2.0

LOCAL_PATH := device/infinix/X6851B

PRODUCT_SOONG_NAMESPACES += $(LOCAL_PATH)

# A/B
AB_OTA_POSTINSTALL_CONFIG += \
    RUN_POSTINSTALL_system=true \
    POSTINSTALL_PATH_system=system/bin/otapreopt_script \
    FILESYSTEM_TYPE_system=ext4 \
    POSTINSTALL_OPTIONAL_system=true

PRODUCT_PACKAGES += \
    otapreopt_script

# API
PRODUCT_SHIPPING_API_LEVEL := 36

# X6851B's Android 16 kernel uses 4 KB pages (android16-...-4k). API 36
# defaults to enforcing 16 KB max-page-size alignment on prebuilt ELFs, which
# rejects the legacy 4 KB-aligned TeamWin magisk-prebuilt binaries
# (magiskboot/resetprop). They are fine on a 4 KB-page kernel, so relax the
# check for this product.
PRODUCT_CHECK_PREBUILT_MAX_PAGE_SIZE := false

# Boot Control HAL (AIDL) — stock HAL lives in frag0 platform; recovery builds
# its own copies under recovery/root/system/bin/hw.
PRODUCT_PACKAGES += \
    android.hardware.boot@1.2-mtkimpl \
    android.hardware.boot@1.2-mtkimpl.recovery \
    bootctrl.mt6855 \
    bootctrl.mt6855.recovery

# Dynamic Partitions
PRODUCT_USE_DYNAMIC_PARTITIONS := true

# Fastbootd
PRODUCT_PACKAGES += \
    android.hardware.fastboot@1.0-impl-mock \
    fastbootd

# VNDK
PRODUCT_TARGET_VNDK_VERSION := 36

# Update Engine
PRODUCT_PACKAGES += \
    update_engine \
    update_verifier \
    update_engine_sideload

# task_profiles.json for the recovery ramdisk. bootable/recovery builds it
# (TWRP_REQUIRED_MODULES) but its copy into recovery/root is commented out.
# Without it libprocessgroup aborts logd ("Failed to read task profiles from
# /etc/task_profiles.json").
PRODUCT_COPY_FILES += \
    system/core/libprocessgroup/profiles/task_profiles.json:$(TARGET_COPY_OUT_RECOVERY)/root/system/etc/task_profiles.json

# NOTE: All other device files live under recovery/root/ and are automatically
# copied into the recovery ramdisk by build/core/Makefile line 2881
# (cp -rf $(TARGET_DEVICE_DIR)/recovery/root $(TARGET_RECOVERY_OUT)/), which
# runs after OrangeFox_vendor.sh and before mkbootfs. No additional
# PRODUCT_COPY_FILES staging is needed except task_profiles.json above.
