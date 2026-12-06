TARGET = iphone:clang:16.5:16.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = FindMy

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = FindMyInspector
FindMyInspector_FILES = Tweak.x ViewModelFix.m
FindMyInspector_CFLAGS = -fobjc-arc

ifeq ($(FMI_DEBUG),1)
FindMyInspector_FILES += Log.m DebugNetwork.x DebugBeacon.m
FindMyInspector_CFLAGS += -DFMI_DEBUG
endif

include $(THEOS)/makefiles/tweak.mk
