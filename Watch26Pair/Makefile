TARGET = iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = nanoregistryd terminusd Bridge

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = Watch26Pair

Watch26Pair_FILES = Registry.x Terminus.x W26PLog.m W26PAdvert.m W26PShared.m W26PIKE.m
Watch26Pair_FRAMEWORKS = Foundation CoreBluetooth
Watch26Pair_CFLAGS = -fobjc-arc

# Verbose file + console log (see W26PLog.h) and terminusd IKE instrumentation are ON by default while this is a
# research build. Turn them off with `make package W26P_DEBUG=0`.
W26P_DEBUG ?= 1
ifeq ($(W26P_DEBUG),1)
Watch26Pair_CFLAGS += -DW26P_DEBUG=1
endif

include $(THEOS_MAKE_PATH)/tweak.mk
