DYLIB_NAME = WeTypeLiquidGlass.dylib
ADDON_NAME = WeTypeBetterAddon.dylib
BUILD_DIR  = build
OUT_DYLIB  = $(BUILD_DIR)/$(DYLIB_NAME)
OUT_ADDON  = $(BUILD_DIR)/$(ADDON_NAME)

SRCS = \
	src/WTLGConfig.m \
	src/WTLGKeyboardClassifier.m \
	src/WTLGReturnIcons.m \
	src/WTLGSettingsPanel.m \
	src/WTLGStyler.m \
	src/WTLGInspector.m \
	src/WTLGAppGroupFix.m \
	src/WTLGHooks.m

ADDON_SRCS = \
	addon/WTBAHooks.m

CC = xcrun -sdk iphoneos clang
BASE_CFLAGS = \
	-arch arm64 \
	-mios-version-min=15.0 \
	-fobjc-arc \
	-fapplication-extension \
	-dynamiclib \
	-O2 \
	-Wall \
	-Wno-deprecated-declarations

CFLAGS = $(BASE_CFLAGS) -install_name @rpath/$(DYLIB_NAME)
ADDON_CFLAGS = $(BASE_CFLAGS) -install_name @rpath/$(ADDON_NAME)

FRAMEWORKS = -framework Foundation -framework UIKit -framework QuartzCore -framework CoreGraphics

.PHONY: all clean verify

all: $(OUT_DYLIB) $(OUT_ADDON)

$(OUT_DYLIB): $(SRCS)
	@mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) $(FRAMEWORKS) $(SRCS) -o $(OUT_DYLIB)
	codesign --force --sign - $(OUT_DYLIB)
	@echo "==> Built: $(OUT_DYLIB)"
	@otool -L $(OUT_DYLIB)

$(OUT_ADDON): $(ADDON_SRCS) addon/WTBAIconsData.h
	@mkdir -p $(BUILD_DIR)
	$(CC) $(ADDON_CFLAGS) $(FRAMEWORKS) $(ADDON_SRCS) -o $(OUT_ADDON)
	codesign --force --sign - $(OUT_ADDON)
	@echo "==> Built: $(OUT_ADDON)"
	@otool -L $(OUT_ADDON)

verify: $(OUT_DYLIB) $(OUT_ADDON)
	@file $(OUT_DYLIB) $(OUT_ADDON)
	@otool -L $(OUT_DYLIB) $(OUT_ADDON)

clean:
	rm -rf $(BUILD_DIR)
