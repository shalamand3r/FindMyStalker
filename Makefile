TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = FindMyStalker FindMyStalkerApp
FindMyStalker_FILES = Tweak.x FMSHistory.m FMSPreferences.m
FindMyStalker_CFLAGS = -fobjc-arc
FindMyStalker_FRAMEWORKS = Contacts CoreLocation UserNotifications

FindMyStalkerApp_FILES = app/FMSApp.x app/FMSBoxes.m app/FMSFriend.m app/FMSLooks.m app/FMSPages.m app/FMSPin.m app/FMSSettingsPage.m app/FMSViews.m FMSHistory.m FMSPreferences.m
FindMyStalkerApp_CFLAGS = -fobjc-arc
FindMyStalkerApp_FRAMEWORKS = UIKit QuartzCore Contacts CoreLocation MapKit

TOOL_NAME = findmystalker
findmystalker_FILES = findmystalker.c
findmystalker_INSTALL_PATH = /usr/bin

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/tool.mk

after-stage::
	# Do not depend on the checkout's umask: searchpartyd and Find My must be able to read these.
	chmod 755 $(THEOS_STAGING_DIR)/Library/MobileSubstrate/DynamicLibraries/*.dylib
	chmod 644 $(THEOS_STAGING_DIR)/Library/MobileSubstrate/DynamicLibraries/*.plist
