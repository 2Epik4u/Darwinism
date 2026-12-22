# Build for rootful (iOS 5-14, e.g. iPhone 7+ on iOS 10 meridianfix):
#   make package
#
# Build for rootless (iOS 15-16+):
#   THEOS_PACKAGE_SCHEME=rootless make package

TARGET := iphone:clang:latest:7.0
ARCHS := arm64

include $(THEOS)/makefiles/common.mk

TOOL_NAME := darwinism-import

darwinism-import_FILES := main.m
darwinism-import_FRAMEWORKS := Foundation CoreFoundation MediaPlayer
darwinism-import_CFLAGS := -fobjc-arc -Wno-deprecated-declarations
darwinism-import_CODESIGN_FLAGS := -Sentitlements.plist
darwinism-import_INSTALL_PATH := /usr/bin

include $(THEOS_MAKE_PATH)/tool.mk
