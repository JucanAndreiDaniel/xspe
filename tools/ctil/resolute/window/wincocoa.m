/* SPDX-License-Identifier: GPL-3.0-or-later
 * AppKit owns the main thread. The presenter sees only the layer and drawables. [COCOA]
 */
#if defined(__APPLE__) && defined(CTIL_WINDOW_COCOA)
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <IOSurface/IOSurface.h>
#include <pthread.h>
#include <time.h>
#ifndef CTIL_WINDOW_NO_VULKAN
#define VK_USE_PLATFORM_METAL_EXT 1
#include <vulkan/vulkan.h>
#endif
#include "window.h"

/* Borderless fullscreen windows must still take keyboard focus. */
@interface XSPEHostWindow : NSWindow
@end
@implementation XSPEHostWindow
- (BOOL)canBecomeKeyWindow { return YES; }
@end

static NSWindow *windows[CTIL_WIN_N];
static CALayer *layers[CTIL_WIN_N];
static CAMetalLayer *metal[CTIL_WIN_N];
static BOOL pace[CTIL_WIN_N];
static NSRect frames[CTIL_WIN_N];
static const NSWindowStyleMask windowStyle = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
	NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable;

uint64_t CTIL_N(win_now_ns)(void)
{
	return clock_gettime_nsec_np(CLOCK_MONOTONIC);
}

/* One outstanding update per window. A completion block retains its own delegate, so a late
 * presentation after close cannot stamp a new window in the same slot. */
@interface XSPECocoaWindow : NSObject <NSWindowDelegate>
{
@public
	uint32_t index;
	uint64_t stamp, count;
	id link;
	id<CAMetalDrawable> pending;
}
@end

@implementation XSPECocoaWindow
- (BOOL)windowShouldClose:(NSWindow *)sender
{
	(void)sender;
	CTIL_N(win_note)(index, CTIL_WIN_EV_CLOSE, 0, CTIL_N(win_now_ns)());
	return NO;
}
@end
static XSPECocoaWindow *owners[CTIL_WIN_N];

#if __has_include(<QuartzCore/CAMetalDisplayLink.h>)
#import <QuartzCore/CAMetalDisplayLink.h>
API_AVAILABLE(macos(14.0))
@interface XSPECocoaWindow (Display) <CAMetalDisplayLinkDelegate>
@end
@implementation XSPECocoaWindow (Display)
- (void)metalDisplayLink:(CAMetalDisplayLink *)sender needsUpdate:(CAMetalDisplayLinkUpdate *)update API_AVAILABLE(macos(14.0))
{
	(void)sender;
	@synchronized(self) {
		[pending release];
		pending = [update.drawable retain];
	}
}
@end
#endif

/* Called after the presenter sets the device. The main pump starts the link. */
void *CTIL_N(win_cocoa_drawable)(uint32_t w)
{
	XSPECocoaWindow *owner = owners[CTIL_WIN_I(w)];
	if (!owner)
		return NULL;
	id<CAMetalDrawable> drawable;
	@synchronized(owner) {
		drawable = [owner->pending autorelease];
		owner->pending = nil;
		if (!drawable && owner->link)
			return NULL;
	}
	if (!drawable)
		drawable = [metal[CTIL_WIN_I(w)] nextDrawable];
	[drawable addPresentedHandler:^(id<MTLDrawable> shown) {
		if (shown.presentedTime > 0) {
			double age = CACurrentMediaTime() - shown.presentedTime;
			uint64_t now = CTIL_N(win_now_ns)();
			@synchronized(owner) {
				owner->stamp = age > 0 ? now - (uint64_t)(age * 1e9) : now;
				owner->count++;
			}
		}
	}];
	return drawable;
}

static void feedback(uint32_t i)
{
	XSPECocoaWindow *owner = owners[i];
	@synchronized(owner) {
#if __has_include(<QuartzCore/CAMetalDisplayLink.h>)
		if (@available(macOS 14.0, *)) {
			if (pace[i] && metal[i].device && !owner->link && CTIL_N(win).present[i] != CTIL_WIN_IMMEDIATE) {
				CAMetalDisplayLink *link = [[CAMetalDisplayLink alloc] initWithMetalLayer:metal[i]];
				link.delegate = owner;
				[link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
				owner->link = link;
			}
		}
#endif
		if (owner->count)
			CTIL_N(win_vsync)(i, owner->stamp, owner->count);
	}
}

static void stop_link(XSPECocoaWindow *owner)
{
	@synchronized(owner) {
		[owner->link invalidate];
		[owner->link release];
		owner->link = nil;
		[owner->pending release];
		owner->pending = nil;
	}
}

static uint32_t packed(NSSize size)
{
	return (uint32_t)size.width | (uint32_t)size.height << 16;
}

int CTIL_N(win_available)(void)
{
	@autoreleasepool {
		return pthread_main_np() && NSScreen.mainScreen != nil;
	}
}

uint32_t CTIL_N(win_display)(void)
{
	@autoreleasepool {
		if (pthread_main_np())
			CTIL_N(win).display = packed(NSScreen.mainScreen.visibleFrame.size);
		return CTIL_N(win).display;
	}
}

static void observe(uint32_t i)
{
	NSWindow *window = windows[i];
	NSView *view = window.contentView;
	NSSize size = [view convertRectToBacking:view.bounds].size;
	uint64_t ns = CTIL_N(win_now_ns)();
	CGFloat scale = window.backingScaleFactor;
	if (layers[i].contentsScale != scale)
		layers[i].contentsScale = scale;
	CTIL_N(win_note)(i, CTIL_WIN_EV_SCALE, (uint32_t)(scale * 65536), ns);
	if (CTIL_N(win_note)(i, CTIL_WIN_EV_RESIZE, packed(size), ns) && metal[i])
		metal[i].drawableSize = size;
	CTIL_N(win_note)(i, CTIL_WIN_EV_FOCUS, window.isKeyWindow, ns);
	CTIL_N(win_note)(i, CTIL_WIN_EV_MINIMISE, window.isMiniaturized, ns);
	if (@available(macOS 12.0, *))
		CTIL_N(win_note)(i, CTIL_WIN_EV_REFRESH, (uint32_t)window.screen.maximumFramesPerSecond * 1000, ns);
}

static void mode(uint32_t i, uint32_t wanted)
{
	NSWindow *window = windows[i];
	uint32_t old = CTIL_N(win).mode[i];
	if (old == wanted || wanted > CTIL_WIN_BORDERLESS)
		return;
	if (!old)
		frames[i] = window.frame;
	window.styleMask = wanted ? NSWindowStyleMaskBorderless : windowStyle;
	[window setFrame:wanted ? window.screen.frame : frames[i] display:YES];
	CTIL_N(win_note)(i, CTIL_WIN_EV_MODE, wanted, CTIL_N(win_now_ns)());
}

int CTIL_N(win_open)(uint32_t w, uint32_t width, uint32_t height, uint32_t flags)
{
	if (w >= CTIL_WIN_N || !width || !height || !CTIL_N(win_available)() || windows[w])
		return -1;
	@autoreleasepool {
		static int launched;
		if (!launched) {
			[NSApplication sharedApplication];
			[NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
			[NSApp finishLaunching];
			launched = 1;
		}
		NSWindow *window = [[XSPEHostWindow alloc] initWithContentRect:NSMakeRect(0, 0, width, height)
			styleMask:windowStyle backing:NSBackingStoreBuffered defer:NO];
		if (!window)
			return -1;
		windows[w] = window;
		pace[w] = (flags & CTIL_WIN_OPEN_METAL) != 0;
		owners[w] = [XSPECocoaWindow new];
		owners[w]->index = w;
		window.delegate = owners[w];
		window.releasedWhenClosed = NO;
		window.opaque = YES;
		window.backgroundColor = NSColor.blackColor;
		window.title = @CTIL_NAME;
		if (flags & (CTIL_WIN_OPEN_METAL | CTIL_WIN_OPEN_VULKAN)) {
			CAMetalLayer *layer = [CAMetalLayer layer];
			layer.displaySyncEnabled = YES;
			layer.maximumDrawableCount = 3;
			layer.allowsNextDrawableTimeout = YES;
			layer.framebufferOnly = YES;
			layers[w] = metal[w] = layer;
		} else {
			layers[w] = [CALayer layer];
			layers[w].contentsGravity = kCAGravityResizeAspect;
		}
		layers[w].opaque = YES;
		window.contentView.layer = layers[w];
		window.contentView.wantsLayer = YES;
		[window center];
#if CTIL_WIN_N > 1 && CTIL_SCREENS > 1
		int32_t x, y;
		CTIL_N(win_place)(w, width, height, &x, &y);
		[window setFrameTopLeftPoint:NSMakePoint(x, NSMaxY(window.screen.visibleFrame) - y)];
#endif
		CTIL_N(win_reset)(w);
		CTIL_N(win).flags[w] = CTIL_WIN_OPEN;
		if (flags & CTIL_WIN_OPEN_FULLSCREEN) {
			CTIL_N(win).want[CTIL_WIN_WANT_MODE][w] = CTIL_WIN_BORDERLESS;
			mode(w, CTIL_WIN_BORDERLESS);
		}
		[window makeKeyAndOrderFront:nil];
		observe(w);
		return 0;
	}
}

static void wants(uint32_t i)
{
	struct ctil_window_state *s = &CTIL_N(win);
	NSWindow *window = windows[i];
	uint32_t fit = s->want[CTIL_WIN_WANT_FIT][i];
	mode(i, s->want[CTIL_WIN_WANT_MODE][i]);
	if (fit && !s->mode[i]) {
		NSSize limit = [window contentRectForFrameRect:window.screen.visibleFrame].size;
		CGFloat width = fit & 65535, height = fit >> 16;
		if (width && height) {
			CGFloat factor = MIN(1, MIN(limit.width / width, limit.height / height));
			[window setContentSize:NSMakeSize(width * factor, height * factor)];
		}
		s->want[CTIL_WIN_WANT_FIT][i] = 0;
	}
	if (pace[i]) {
		BOOL sync = s->want[CTIL_WIN_WANT_PRESENT][i] != CTIL_WIN_IMMEDIATE;
		if (!sync)
			stop_link(owners[i]);
		metal[i].displaySyncEnabled = sync;
		s->present[i] = sync ? CTIL_WIN_FIFO : CTIL_WIN_IMMEDIATE;
	}
}

/* Cursor association and hide depth are process-wide. Restore both on focus loss. */
static void cursor(void)
{
	static uint32_t current;
	struct ctil_window_state *s = &CTIL_N(win);
	uint32_t next = 0;
	for (uint32_t i = 0; i < CTIL_WIN_N; i++) {
		uint32_t c = windows[i].isKeyWindow ? s->want[CTIL_WIN_WANT_CURSOR][i] : 0;
		s->flags[i] = (s->flags[i] & ~(CTIL_WIN_CURSOR_HIDDEN | CTIL_WIN_CURSOR_CAPTURED)) |
			(c & 1 ? CTIL_WIN_CURSOR_HIDDEN : 0) | (c & 2 ? CTIL_WIN_CURSOR_CAPTURED : 0);
		next |= c;
	}
	if ((current ^ next) & 1) {
		if (next & 1)
			[NSCursor hide];
		else
			[NSCursor unhide];
	}
	if ((current ^ next) & 2)
		CGAssociateMouseAndMouseCursorPosition(!(next & 2));
	current = next;
}

uint32_t CTIL_N(win_pump)(void)
{
	if (!pthread_main_np())
		return 0;
	@autoreleasepool {
		struct ctil_window_state *s = &CTIL_N(win);
		uint32_t head = s->head, serial = s->want_serial;
		CTIL_N(win_note_injected)();
		/* Service display-link sources even when no input arrives. */
		if (NSApp)
			CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0, true);
		NSEvent *event;
		while ((event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:nil
			inMode:NSDefaultRunLoopMode dequeue:YES]))
			[NSApp sendEvent:event];
		for (uint32_t i = 0; i < CTIL_WIN_N; i++) {
			if (!windows[i])
				continue;
			if (serial != s->applied)
				wants(i);
			if (s->title_serial[i] != s->title_applied[i]) {
				s->title_applied[i] = s->title_serial[i];
				windows[i].title = [NSString stringWithUTF8String:s->title[i]] ?: @"";
			}
			observe(i);
			feedback(i);
		}
		s->applied = serial;
		cursor();
		return s->head - head;
	}
}

void CTIL_N(host_main_pump)(void)
{
	CTIL_N(win_pump)();
}

/* Packed rows are part of win_pic_begin's ABI. Never write the displayed surface or one
 * still held by the compositor. A saturated pool applies back pressure by refusing a frame. */
enum { slots = 3 };
static IOSurfaceRef pool[CTIL_WIN_N][slots], writing[CTIL_WIN_N], shown[CTIL_WIN_N];

static BOOL matches(IOSurfaceRef surface, uint32_t width, uint32_t height)
{
	return surface && IOSurfaceGetWidth(surface) == width && IOSurfaceGetHeight(surface) == height &&
		IOSurfaceGetBytesPerRow(surface) == width * 4;
}

uint32_t *CTIL_N(win_pic_begin)(uint32_t w, uint32_t width, uint32_t height)
{
	if (w >= CTIL_WIN_N || !layers[w] || metal[w] || !width || !height || width > 16384 || height > 16384)
		return NULL;
	if (writing[w]) {
		if (matches(writing[w], width, height))
			return IOSurfaceGetBaseAddress(writing[w]);
		IOSurfaceUnlock(writing[w], 0, NULL);
		writing[w] = NULL;
	}
	@autoreleasepool {
		for (unsigned j = 0; j < slots; j++) {
			IOSurfaceRef surface = pool[w][j];
			if (surface && (surface == shown[w] || IOSurfaceIsInUse(surface)))
				continue;
			if (!matches(surface, width, height)) {
				if (surface)
					CFRelease(surface);
				NSDictionary *properties = @{
					(id)kIOSurfaceWidth: @(width), (id)kIOSurfaceHeight: @(height),
					(id)kIOSurfaceBytesPerElement: @4, (id)kIOSurfaceBytesPerRow: @(width * 4),
					(id)kIOSurfacePixelFormat: @((uint32_t)'BGRA')
				};
				pool[w][j] = surface = IOSurfaceCreate((CFDictionaryRef)properties);
			}
			if (!matches(surface, width, height) || IOSurfaceLock(surface, 0, NULL))
				continue;
			writing[w] = surface;
			return IOSurfaceGetBaseAddress(surface);
		}
		return NULL;
	}
}

int CTIL_N(win_pic_show)(uint32_t w, uint32_t width, uint32_t height)
{
	if (w >= CTIL_WIN_N || !writing[w])
		return -1;
	IOSurfaceRef surface = writing[w];
	writing[w] = NULL;
	if (IOSurfaceUnlock(surface, 0, NULL) || !matches(surface, width, height))
		return -1;
	@autoreleasepool {
		[CATransaction begin];
		[CATransaction setDisableActions:YES];
		layers[w].contents = (id)surface;
		[CATransaction commit];
		shown[w] = surface;
	}
	return 0;
}

void CTIL_N(win_close)(uint32_t w)
{
	if (!pthread_main_np() || w >= CTIL_WIN_N || !windows[w])
		return;
	@autoreleasepool {
		stop_link(owners[w]);
		windows[w].delegate = nil;
		[windows[w] close];
		[windows[w] release];
		[owners[w] release];
		owners[w] = nil;
		windows[w] = nil;
		layers[w] = metal[w] = nil;
		if (writing[w])
			IOSurfaceUnlock(writing[w], 0, NULL);
		writing[w] = shown[w] = NULL;
		for (unsigned j = 0; j < slots; j++) {
			if (pool[w][j])
				CFRelease(pool[w][j]);
			pool[w][j] = NULL;
		}
		CTIL_N(win).flags[w] &= ~CTIL_WIN_OPEN;
		cursor();
	}
}

void *CTIL_N(win_native)(uint32_t w, uint32_t what)
{
	if (w >= CTIL_WIN_N)
		return NULL;
	switch (what) {
	case CTIL_WIN_NATIVE_NSWINDOW: return windows[w];
	case CTIL_WIN_NATIVE_NSVIEW: return windows[w].contentView;
	case CTIL_WIN_NATIVE_CAMETALLAYER: return metal[w];
	default: return NULL;
	}
}

int CTIL_N(win_metal_layer)(uint32_t w, void **out)
{
	*out = CTIL_N(win_native)(w, CTIL_WIN_NATIVE_CAMETALLAYER);
	return *out ? 0 : -1;
}

#ifndef CTIL_WINDOW_NO_VULKAN
const char *const *CTIL_N(win_vk_extensions)(uint32_t *count)
{
	static const char *const names[] = { VK_KHR_SURFACE_EXTENSION_NAME, VK_EXT_METAL_SURFACE_EXTENSION_NAME };
	*count = 2;
	return names;
}

int CTIL_N(win_vk_surface)(uint32_t w, VkInstance instance, VkSurfaceKHR *surface)
{
	PFN_vkCreateMetalSurfaceEXT create = (PFN_vkCreateMetalSurfaceEXT)vkGetInstanceProcAddr(instance, "vkCreateMetalSurfaceEXT");
	VkMetalSurfaceCreateInfoEXT info = { .sType = VK_STRUCTURE_TYPE_METAL_SURFACE_CREATE_INFO_EXT,
		.pLayer = CTIL_N(win_native)(w, CTIL_WIN_NATIVE_CAMETALLAYER) };
	return create && info.pLayer && create(instance, &info, NULL, surface) == VK_SUCCESS ? 0 : -1;
}
#endif
#endif
