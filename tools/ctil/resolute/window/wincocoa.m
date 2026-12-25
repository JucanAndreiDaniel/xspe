/* SPDX-License-Identifier: GPL-3.0-or-later
 * AppKit owns the main thread. The presenter sees only the layer and drawables. [COCOA]
 */
#if defined(__APPLE__) && defined(CTIL_WINDOW_COCOA)
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <IOSurface/IOSurface.h>
#include <pthread.h>
#include <time.h>
#include <stdio.h>
#include <stdlib.h>
#include "cocoapic.h"
#ifndef CTIL_WINDOW_NO_VULKAN
#define VK_USE_PLATFORM_METAL_EXT 1
#include <vulkan/vulkan.h>
#endif
#include "window.h"

#ifdef CTIL_COCOA_INPUT
void CTIL_N(cocoa_input_key)(uint16_t keycode, int down, uint64_t ns);
void CTIL_N(cocoa_input_flags)(uint64_t flags, uint16_t keycode, uint64_t ns);
void CTIL_N(cocoa_input_focus_lost)(uint64_t ns);
void CTIL_N(cocoa_input_ptr_motion)(uint32_t w, int32_t x, int32_t y, uint64_t ns);
void CTIL_N(cocoa_input_ptr_button)(uint32_t button, int down, uint64_t ns);
#endif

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

static void stop_link(XSPECocoaWindow *owner);
static void observe(uint32_t i);

@implementation XSPECocoaWindow
- (void)dealloc
{
	stop_link(self);
	[super dealloc];
}
- (BOOL)windowShouldClose:(NSWindow *)sender
{
	(void)sender;
	CTIL_N(win_note)(index, CTIL_WIN_EV_CLOSE, 0, CTIL_N(win_now_ns)());
	return NO;
}
- (void)windowDidResize:(NSNotification *)notification
{
	(void)notification;
	if (index < CTIL_WIN_N && windows[index])
		observe(index);
}
- (void)windowDidChangeBackingProperties:(NSNotification *)notification
{
	(void)notification;
	if (index < CTIL_WIN_N && windows[index])
		observe(index);
}
- (void)windowDidResignKey:(NSNotification *)notification
{
	(void)notification;
#ifdef CTIL_COCOA_INPUT
	CTIL_N(cocoa_input_focus_lost)(CTIL_N(win_now_ns)());
#endif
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
	id<CAMetalDrawable> previous;
	@synchronized(self) {
		if (sender != link)
			return;
		previous = pending;
		pending = [update.drawable retain];
	}
	[previous release];
}
@end
#endif

/* Called after the presenter sets the device. The main pump starts the link. */
void *CTIL_N(win_cocoa_drawable)(uint32_t w)
{
	if (w >= CTIL_WIN_N)
		return NULL;
	/* Snapshot both objects before close can detach this slot. nextDrawable may wait,
	 * so never hold either lock while asking the layer for a drawable. */
	XSPECocoaWindow *owner;
	CAMetalLayer *layer;
	@synchronized([XSPECocoaWindow class]) {
		if (!owners[w] || !metal[w])
			return NULL;
		owner = [owners[w] retain];
		layer = [metal[w] retain];
	}
	id<CAMetalDrawable> drawable;
	@synchronized(owner) {
		drawable = [owner->pending autorelease];
		owner->pending = nil;
	}
	if (!drawable)
		drawable = [layer nextDrawable];
	[drawable addPresentedHandler:^(id<MTLDrawable> shown) {
		if (shown.presentedTime > 0) {
			double age = (CACurrentMediaTime() - shown.presentedTime) * 1e9;
			uint64_t now = CTIL_N(win_now_ns)();
			@synchronized(owner) {
				owner->stamp = age >= (double)now ? 0 : now - (age > 0 ? (uint64_t)age : 0);
				owner->count++;
			}
		}
	}];
	[layer release];
	[owner release];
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
	id link;
	id<CAMetalDrawable> pending;
	@synchronized(owner) {
		link = owner->link;
		pending = owner->pending;
		owner->link = nil;
		owner->pending = nil;
	}
	[link invalidate];
	[link release];
	[pending release];
}

static uint32_t packed(NSSize size)
{
	if (!(size.width > 0 && size.height > 0))
		return 0;
	uint32_t width = (uint32_t)MIN(size.width + 0.5, 65535);
	uint32_t height = (uint32_t)MIN(size.height + 0.5, 65535);
	return width && height ? width | (height << 16) : 0;
}

static int failed(uint32_t w, const char *reason)
{
	fprintf(stderr, "window: cocoa slot %u: %s\n", w, reason);
	return -1;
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
	CTIL_N(win_note)(i, CTIL_WIN_EV_SCALE, (uint32_t)(scale * 65536.0 + 0.5), ns);
	CTIL_N(win_note)(i, CTIL_WIN_EV_MAXIMISE, window.isZoomed, ns);
	uint32_t pixels = packed(size);
	if (pixels && CTIL_N(win_note)(i, CTIL_WIN_EV_RESIZE, pixels, ns) && metal[i])
		metal[i].drawableSize = size;
	CTIL_N(win_note)(i, CTIL_WIN_EV_FOCUS, window.isKeyWindow, ns);
	CTIL_N(win_note)(i, CTIL_WIN_EV_MINIMISE, window.isMiniaturized, ns);
	if (@available(macOS 12.0, *)) {
		NSScreen *screen = window.screen ?: NSScreen.mainScreen;
		NSInteger hz = screen.maximumFramesPerSecond;
		if (hz > 0)
			CTIL_N(win_note)(i, CTIL_WIN_EV_REFRESH, (uint32_t)hz * 1000, ns);
	}
}

static void title(uint32_t i)
{
	struct ctil_window_state *s = &CTIL_N(win);
	s->title_applied[i] = s->title_serial[i];
	windows[i].title = s->title_serial[i] ? ([NSString stringWithUTF8String:s->title[i]] ?: @"") : @CTIL_NAME;
}

static void mode(uint32_t i, uint32_t wanted)
{
	NSWindow *window = windows[i];
	uint32_t old = CTIL_N(win).mode[i];
	if (old == wanted || wanted > CTIL_WIN_BORDERLESS)
		return;
	NSScreen *screen = window.screen ?: NSScreen.mainScreen;
	NSRect frame = wanted ? screen.frame : frames[i];
	if (!packed(frame.size))
		return;
	if (!old)
		frames[i] = window.frame;
	window.styleMask = wanted ? NSWindowStyleMaskBorderless : windowStyle;
	if (!wanted)
		title(i);
	CTIL_N(win_note)(i, CTIL_WIN_EV_MODE, wanted, CTIL_N(win_now_ns)());
	[window setFrame:frame display:YES];
}

static void wants(uint32_t i);

int CTIL_N(win_open)(uint32_t w, uint32_t width, uint32_t height, uint32_t flags)
{
	if (w >= CTIL_WIN_N || !width || !height || !CTIL_N(win_available)() || windows[w])
		return failed(w, "open requires a free slot, positive size and a main-thread display");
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
			return failed(w, "NSWindow allocation failed");
		windows[w] = window;
		pace[w] = (flags & CTIL_WIN_OPEN_METAL) != 0;
		XSPECocoaWindow *owner = [XSPECocoaWindow new];
		owner->index = w;
		window.delegate = owner;
		window.releasedWhenClosed = NO;
		window.acceptsMouseMovedEvents = YES;
		window.opaque = YES;
		window.backgroundColor = NSColor.blackColor;
		title(w);
		if (flags & (CTIL_WIN_OPEN_METAL | CTIL_WIN_OPEN_VULKAN)) {
			CAMetalLayer *layer = [CAMetalLayer layer];
			layer.displaySyncEnabled = YES;
			layer.maximumDrawableCount = 3;
			layer.allowsNextDrawableTimeout = YES;
			layer.framebufferOnly = YES;
			layers[w] = layer;
		} else {
			layers[w] = [CALayer layer];
			layers[w].contentsGravity = kCAGravityResizeAspect;
		}
		layers[w].opaque = YES;
		window.contentView.layer = layers[w];
		window.contentView.wantsLayer = YES;
		@synchronized([XSPECocoaWindow class]) {
			metal[w] = flags & (CTIL_WIN_OPEN_METAL | CTIL_WIN_OPEN_VULKAN) ? (CAMetalLayer *)layers[w] : nil;
			owners[w] = owner;
		}
		[window center];
#if CTIL_WIN_N > 1 && CTIL_SCREENS > 1
		int32_t x, y;
		CTIL_N(win_place)(w, width, height, &x, &y);
		NSScreen *screen = window.screen ?: NSScreen.mainScreen;
		NSRect visible = screen.visibleFrame;
		if (packed(visible.size))
			[window setFrameTopLeftPoint:NSMakePoint(NSMinX(visible) + x, NSMaxY(visible) - y)];
#endif
		CTIL_N(win_reset)(w);
		CTIL_N(win).flags[w] = CTIL_WIN_OPEN;
		if (flags & CTIL_WIN_OPEN_FULLSCREEN) {
			CTIL_N(win).want[CTIL_WIN_WANT_MODE][w] = CTIL_WIN_BORDERLESS;
			mode(w, CTIL_WIN_BORDERLESS);
		}
		/* A pump with this slot closed may already have consumed the global serial. */
		wants(w);
		[window makeKeyAndOrderFront:nil];
		if (@available(macOS 14.0, *))
			[NSApp activate];
		else
			[NSApp activateIgnoringOtherApps:YES];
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
		if (!(s->flags[i] & CTIL_WIN_MAXIMISED)) {
			NSScreen *screen = window.screen ?: NSScreen.mainScreen;
			NSSize limit = [window contentRectForFrameRect:screen.visibleFrame].size;
			CGFloat width = fit & 65535, height = fit >> 16;
			if (width && height && limit.width > 0 && limit.height > 0) {
				CGFloat factor = MIN(1, MIN(limit.width / width, limit.height / height));
				[window setContentSize:NSMakeSize(width * factor, height * factor)];
			}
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

#ifdef CTIL_COCOA_INPUT
static int cocoa_event_slot(NSWindow *win)
{
	if (!win)
		return -1;
	for (uint32_t i = 0; i < CTIL_WIN_N; i++)
		if (windows[i] == win)
			return (int)i;
	return -1;
}

static void cocoa_event_pointer(NSWindow *win, uint32_t slot, NSEvent *event, uint64_t ns)
{
	NSView *view = win.contentView;
	NSPoint pt = [view convertPoint:event.locationInWindow fromView:nil];
	NSPoint bp = [view convertPointToBacking:pt];
	NSSize bs = [view convertRectToBacking:view.bounds].size;
	int32_t px = (int32_t)(bp.x + 0.5);
	int32_t py = (int32_t)(bs.height - bp.y + 0.5);
	CTIL_N(cocoa_input_ptr_motion)(slot, px, py, ns);
}

static BOOL cocoa_dispatch_input(NSEvent *event)
{
	NSEventType type = event.type;
	uint64_t ns = CTIL_N(win_now_ns)();
	switch (type) {
	case NSEventTypeKeyDown:
		if (!event.isARepeat)
			CTIL_N(cocoa_input_key)(event.keyCode, 1, ns);
		return (event.modifierFlags & NSEventModifierFlagCommand) != 0 ? NO : YES;
	case NSEventTypeKeyUp:
		CTIL_N(cocoa_input_key)(event.keyCode, 0, ns);
		return YES;
	case NSEventTypeFlagsChanged:
		CTIL_N(cocoa_input_flags)((uint64_t)event.modifierFlags, event.keyCode, ns);
		return NO;
	case NSEventTypeMouseMoved:
	case NSEventTypeLeftMouseDragged:
	case NSEventTypeRightMouseDragged:
	case NSEventTypeOtherMouseDragged: {
		int slot = cocoa_event_slot(event.window);
		if (slot >= 0)
			cocoa_event_pointer(event.window, (uint32_t)slot, event, ns);
		return NO;
	}
	case NSEventTypeLeftMouseDown:
	case NSEventTypeLeftMouseUp:
	case NSEventTypeRightMouseDown:
	case NSEventTypeRightMouseUp:
	case NSEventTypeOtherMouseDown:
	case NSEventTypeOtherMouseUp: {
		int slot = cocoa_event_slot(event.window);
		int is_other = (type == NSEventTypeOtherMouseDown || type == NSEventTypeOtherMouseUp);
		uint32_t btn;
		int down = (type == NSEventTypeLeftMouseDown || type == NSEventTypeRightMouseDown ||
			    type == NSEventTypeOtherMouseDown);
		if (is_other && event.buttonNumber != 2)
			return NO;
		btn = (type == NSEventTypeLeftMouseDown || type == NSEventTypeLeftMouseUp) ? 0u
		    : (type == NSEventTypeRightMouseDown || type == NSEventTypeRightMouseUp) ? 1u : 2u;
		if (slot >= 0) {
			cocoa_event_pointer(event.window, (uint32_t)slot, event, ns);
			CTIL_N(cocoa_input_ptr_button)(btn, down, ns);
		}
		return NO;
	}
	default:
		return NO;
	}
}
#endif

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
			CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0, false);
		NSEvent *event;
		while ((event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:nil
			inMode:NSDefaultRunLoopMode dequeue:YES])) {
#ifdef CTIL_COCOA_INPUT
			if (cocoa_dispatch_input(event))
				continue;
#endif
			[NSApp sendEvent:event];
		}
		for (uint32_t i = 0; i < CTIL_WIN_N; i++) {
			if (!windows[i])
				continue;
			if (serial != s->applied)
				wants(i);
			if (s->title_serial[i] != s->title_applied[i])
				title(i);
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

static uint32_t *staging[CTIL_WIN_N];
static size_t capacity[CTIL_WIN_N];

static BOOL matches(IOSurfaceRef surface, uint32_t width, uint32_t height, size_t stride)
{
	return surface && IOSurfaceGetWidth(surface) == width && IOSurfaceGetHeight(surface) == height &&
		IOSurfaceGetBytesPerRow(surface) == stride;
}

/* The caller writes through the returned pointer between begin and show. Keep the entire
 * lifetime on the main thread with win_close, including the stores outside these calls. */
uint32_t *CTIL_N(win_pic_begin)(uint32_t w, uint32_t width, uint32_t height)
{
	if (!pthread_main_np() || w >= CTIL_WIN_N || !layers[w] || metal[w] ||
	    !width || !height || width > 16384 || height > 16384)
		return NULL;
	size_t row = (size_t)width * 4;
	size_t stride = cocoa_stride(width, IOSurfaceGetPropertyAlignment(kIOSurfaceBytesPerRow));
	if (writing[w]) {
		if (matches(writing[w], width, height, stride))
			return stride == row ? IOSurfaceGetBaseAddress(writing[w]) : staging[w];
		IOSurfaceUnlock(writing[w], 0, NULL);
		writing[w] = NULL;
	}
	if (stride != row && capacity[w] < row * height) {
		uint32_t *pixels = realloc(staging[w], row * height);
		if (!pixels)
			return NULL;
		staging[w] = pixels;
		capacity[w] = row * height;
	}
	@autoreleasepool {
		for (unsigned j = 0; j < slots; j++) {
			IOSurfaceRef surface = pool[w][j];
			if (surface && (surface == shown[w] || IOSurfaceIsInUse(surface)))
				continue;
			if (!matches(surface, width, height, stride)) {
				if (surface)
					CFRelease(surface);
				pool[w][j] = NULL;
				NSDictionary *properties = @{
					(id)kIOSurfaceWidth: @(width), (id)kIOSurfaceHeight: @(height),
					(id)kIOSurfaceBytesPerElement: @4, (id)kIOSurfaceBytesPerRow: @(stride),
					(id)kIOSurfacePixelFormat: @((uint32_t)'BGRA')
				};
				surface = IOSurfaceCreate((CFDictionaryRef)properties);
				if (!matches(surface, width, height, stride)) {
					if (surface)
						CFRelease(surface);
					return NULL;
				}
				pool[w][j] = surface;
			}
			if (IOSurfaceLock(surface, 0, NULL))
				continue;
			writing[w] = surface;
			return stride == row ? IOSurfaceGetBaseAddress(surface) : staging[w];
		}
		return NULL;
	}
}

int CTIL_N(win_pic_show)(uint32_t w, uint32_t width, uint32_t height)
{
	if (!pthread_main_np() || w >= CTIL_WIN_N || !writing[w])
		return failed(w, "show requires a picture begun on the main thread");
	IOSurfaceRef surface = writing[w];
	writing[w] = NULL;
	size_t stride = IOSurfaceGetBytesPerRow(surface);
	size_t row = (size_t)width * 4;
	if (width != IOSurfaceGetWidth(surface) || height != IOSurfaceGetHeight(surface)) {
		IOSurfaceUnlock(surface, 0, NULL);
		return failed(w, "picture dimensions changed before show");
	}
	if (stride != row)
		cocoa_copy_rows(IOSurfaceGetBaseAddress(surface), stride, staging[w], row, height);
	if (IOSurfaceUnlock(surface, 0, NULL))
		return failed(w, "IOSurfaceUnlock failed");
	@autoreleasepool {
		[CATransaction begin];
		[CATransaction setDisableActions:YES];
		layers[w].contents = (id)surface;
		[CATransaction commit];
		[CATransaction flush];
		shown[w] = surface;
	}
	return 0;
}

void CTIL_N(win_close)(uint32_t w)
{
	if (!pthread_main_np() || w >= CTIL_WIN_N || !windows[w])
		return;
	@autoreleasepool {
		XSPECocoaWindow *owner;
		@synchronized([XSPECocoaWindow class]) {
			owner = owners[w];
			owners[w] = nil;
			metal[w] = nil;
		}
		stop_link(owner);
		windows[w].delegate = nil;
		[windows[w] close];
		[windows[w] release];
		[owner release];
		windows[w] = nil;
		layers[w] = nil;
		CTIL_N(win).want[CTIL_WIN_WANT_MODE][w] = CTIL_WIN_WINDOWED;
		if (writing[w])
			IOSurfaceUnlock(writing[w], 0, NULL);
		writing[w] = shown[w] = NULL;
		free(staging[w]);
		staging[w] = NULL;
		capacity[w] = 0;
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
	return *out ? 0 : failed(w, "no Metal layer");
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
	if (!create || !info.pLayer)
		return failed(w, "VK_EXT_metal_surface or Metal layer unavailable");
	VkResult result = create(instance, &info, NULL, surface);
	if (result != VK_SUCCESS) {
		fprintf(stderr, "window: cocoa slot %u: vkCreateMetalSurfaceEXT returned %d\n", w, (int)result);
		return -1;
	}
	return 0;
}
#endif
#endif
