# OrangeFox Recovery board config for Infinix Note 40 Pro+ 5G (X6851B, MT6855, Android 16)
# Scratch build using stock A16 vendor_boot.img as structural base.
# A16 flashing: flash only vendor_boot_a/vendor_boot_b — never vbmeta, never wipe /data.

DEVICE_PATH := device/infinix/X6851B

BUILD_BROKEN_ELF_PREBUILT_PRODUCT_COPY_FILES := true

# Arch — MT6855: 2x Cortex-A76 + 6x Cortex-A55 (6 nm)
TARGET_ARCH := arm64
TARGET_ARCH_VARIANT := armv8-a
TARGET_CPU_ABI := arm64-v8a
TARGET_CPU_ABI2 :=
TARGET_CPU_VARIANT := generic
TARGET_CPU_VARIANT_RUNTIME := cortex-a76
TARGET_SUPPORTS_64_BIT_APPS := true

TARGET_2ND_ARCH := arm
TARGET_2ND_ARCH_VARIANT := armv8-a
TARGET_2ND_CPU_ABI := armeabi-v7a
TARGET_2ND_CPU_ABI2 := armeabi
TARGET_2ND_CPU_VARIANT := generic
TARGET_2ND_CPU_VARIANT_RUNTIME := cortex-a55

# Platform
TARGET_BOARD_PLATFORM := mt6855
TARGET_BOOTLOADER_BOARD_NAME := mt6855

# Kernel — TARGET_NO_KERNEL: stock vendor_boot provides the kernel / DTB / bootconfig.
# We only ship the prebuilt DTB so mkbootimg can embed it verbatim.
BOARD_BOOT_HEADER_VERSION := 4
BOARD_VENDOR_BOOT_HEADER_VERSION := 4
BOARD_MKBOOTIMG_ARGS += --header_version 4 --dtb $(TARGET_PREBUILT_DTB)
BOARD_MKBOOTIMG_ARGS += --kernel_offset $(BOARD_KERNEL_OFFSET)
BOARD_MKBOOTIMG_ARGS += --ramdisk_offset $(BOARD_RAMDISK_OFFSET)
BOARD_MKBOOTIMG_ARGS += --tags_offset $(BOARD_TAGS_OFFSET)
BOARD_MKBOOTIMG_ARGS += --dtb_offset $(BOARD_DTB_OFFSET)
BOARD_KERNEL_PAGESIZE := 4096
BOARD_RAMDISK_USE_LZ4 := true
BOARD_KERNEL_BASE        := 0x00000000
BOARD_KERNEL_OFFSET      := 0x40000000
BOARD_RAMDISK_OFFSET     := 0x66f00000
BOARD_TAGS_OFFSET        := 0x47c80000
BOARD_DTB_OFFSET         := 0x47c80000
TARGET_NO_KERNEL := true
BOARD_KERNEL_IMAGE_NAME := Image
TARGET_PREBUILT_DTB := $(DEVICE_PATH)/prebuilt/dtb/x6851b.dtb
TARGET_RECOVERY_FSTAB := $(DEVICE_PATH)/recovery/root/system/etc/recovery.fstab

# CMDLINE — stock vendor_boot cmdline area (kernel cmdline comes from boot/LK)
BOARD_KERNEL_CMDLINE := bootopt=64S3,32N2,64N2 bootconfig

# Recovery in vendor_boot (GKI v4)
BOARD_MOVE_RECOVERY_RESOURCES_TO_VENDOR_BOOT := true
BOARD_USES_VENDOR_BOOT := true
BOARD_INCLUDE_RECOVERY_RAMDISK_IN_VENDOR_BOOT := true
BOARD_RECOVERYIMAGE_PARTITION_SIZE := 104857600
BOARD_VENDOR_BOOTIMAGE_PARTITION_SIZE := 67108864

# Partitions (from live device by-name layout)
AB_OTA_UPDATER := true
AB_OTA_PARTITIONS := boot dtbo vendor_boot init_boot vbmeta vbmeta_system vbmeta_vendor

BOARD_SUPER_PARTITION_GROUPS := infinix_dynamic_partitions
BOARD_INFINIX_DYNAMIC_PARTITIONS_PARTITION_LIST := system system_ext vendor product odm vendor_dlkm odm_dlkm system_dlkm
BOARD_INFINIX_DYNAMIC_PARTITIONS_SIZE := 12884901888
BOARD_SUPER_PARTITION_SIZE := 12884901888

# Dynamic partition image types. board_config.mk requires a
# BOARD_<PART>IMAGE_FILE_SYSTEM_TYPE for every partition whose
# TARGET_COPY_OUT_<PART> equals its canonical path. The VENDOR_DLKM /
# ODM_DLKM / SYSTEM_DLKM outputs are left at their defaults (under
# vendor/ and system/), exactly like the degas reference build.
BOARD_USES_VENDORIMAGE := true
BOARD_VENDORIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_SYSTEMIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_PRODUCTIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_SYSTEM_EXTIMAGE_FILE_SYSTEM_TYPE := ext4
BOARD_SYSTEMIMAGE_PARTITION_RESERVED_SIZE := 104857600
BOARD_VENDORIMAGE_PARTITION_RESERVED_SIZE := 104857600
TARGET_COPY_OUT_VENDOR := vendor
TARGET_COPY_OUT_PRODUCT := product
TARGET_COPY_OUT_SYSTEM_EXT := system_ext

# TWRP / OrangeFox settings
TW_THEME := portrait_hdpi
TW_FRAMERATE := 60
TW_DEVICE_VERSION := X6851B-a16
RECOVERY_SDCARD_ON_DATA := true
TARGET_RECOVERY_PIXEL_FORMAT := BGRA_8888
TW_BRIGHTNESS_PATH := "/sys/class/leds/lcd-backlight/brightness"
TW_MAX_BRIGHTNESS := 5119
TW_DEFAULT_BRIGHTNESS := 669
BOARD_HAS_MTK_HARDWARE := true
TW_INPUT_BLACKLIST := "hbtp_vm"

# Battery — read sysfs directly (legacy) so battery reads work reliably in recovery.
TW_USE_LEGACY_BATTERY_SERVICES := true
TW_CUSTOM_BATTERY_PATH := /sys/class/power_supply/battery

# SEPOLICY
BOARD_SEPOLICY_DIRS += $(DEVICE_PATH)/sepolicy

# Encryption — FBE v2 + metadata encryption, Trustonic TEE. Bring-up only; metadata
# decryption is attempted via x6851b_prepdecrypt.sh + mcDriverDaemon + TEE services.
TW_INCLUDE_CRYPTO := true
TW_INCLUDE_CRYPTO_FBE := true
TW_INCLUDE_FBE_METADATA_DECRYPT := true
BOARD_USES_METADATA_PARTITION := true
TW_USE_FSCRYPT_POLICY := 2
OF_FIX_DECRYPTION_ON_DATA_MEDIA := 1
TW_SKIP_ADDITIONAL_FSTAB := true

# USB — exclude OrangeFox default usb init (legacy android_usb) and MTP for bring-up.
# adb-first ConfigFS path from init.recovery.mt6855.rc / init.recovery.usb.rc.
TW_EXCLUDE_DEFAULT_USB_INIT := true
TW_EXCLUDE_MTP := true

# Debug / logging
TWRP_INCLUDE_LOGCAT := true
TARGET_USES_LOGD := true
TW_INCLUDE_RESETPROP := true
TW_INCLUDE_LIBRESETROP := true
TW_INCLUDE_LPTOOLS := true
TW_USE_TOOLBOX := true
TW_EXCLUDE_APEX := true

# OrangeFox vars (exported from vendorsetup.sh; read by vendor/recovery/OrangeFox_A16.sh)
OF_MAINTAINER := Unofficial
OF_FORCE_PREBUILT_KERNEL := 1
OF_USE_LZ4_COMPRESSION := 1
OF_USE_MAGISKBOOT := 1
OF_USE_MAGISKBOOT_FOR_ALL_PATCHES := 1
OF_NO_REFLASH_CURRENT_ORANGEFOX := 1
OF_DONT_KEEP_LOG_HISTORY := 1
OF_LOOP_DEVICE_ERRORS_TO_LOG := 1
OF_ENABLE_LPTOOLS := 1
# No torch/flashlight LED class is exposed in recovery (flashlights_tran /
# flashlight_core have no driver bound; /sys/class/leds has no led:torch_*).
# Disable OrangeFox's flashlight button so it never prints
# "Flashlight file not found!" when tapped.
OF_FLASHLIGHT_ENABLE := 0

# Screen: 1080x2436, density 480
OF_SCREEN_H := 2436
OF_STATUS_H := 96
OF_STATUS_INDENT_LEFT := 48
OF_STATUS_INDENT_RIGHT := 48
OF_CLOCK_POS := 1
OF_ALLOW_DISABLE_NAVBAR := 0

# AVB — disabled at runtime (Fenrir LK bypass); keep vbmeta flags untouched (0).
# The repack script relocates the stock AVB0 + AVBf footer verbatim.
BOARD_AVB_ENABLE := false

# Stamp eng bring-up props into prop.default after the recovery root is
# assembled (device root overlay already applied at Makefile line 2881) and
# before mkbootfs. Runs once per build; arg = TARGET_RECOVERY_ROOT_OUT.
BOARD_RECOVERY_IMAGE_PREPARE = $(DEVICE_PATH)/stamp-recovery-props.sh $(TARGET_RECOVERY_ROOT_OUT)
