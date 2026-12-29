#import <ScreenSaver/ScreenSaver.h>
#import <QuartzCore/QuartzCore.h>
#import "KlodserRenderer.h"

static NSString *const CHANGED = @"KlodserColourChanged";
// Plain user defaults, not ScreenSaverDefaults: those keep a copy in each process, and the preview and the real screensaver can run in different ones.
static NSUserDefaults *settings(void) { static NSUserDefaults *d; return d ?: (d = [[NSUserDefaults alloc] initWithSuiteName:@"io.github.b-e-n-d-e-r.klodser"]); }
static NSString *chosen(void) { return [settings() stringForKey:@"colour"] ?: @"black"; }

// The settings: seven bricks to choose from.
@interface KlodserSettings : NSObject
@property (readonly) NSWindow *window;
@end
@implementation KlodserSettings { NSArray<NSButton *> *_buttons; }
+ (NSColor *)plastic:(NSString *)name {
	unsigned hex = [@{@"black": @0x17191C, @"red": @0xD0121B, @"yellow": @0xFFD400, @"blue": @0x0F5FC4, @"green": @0x0E8A3A, @"white": @0xF4F1EA}[name] unsignedIntValue];
	return [NSColor colorWithSRGBRed:(hex >> 16) / 255.0 green:(hex >> 8 & 255) / 255.0 blue:(hex & 255) / 255.0 alpha:1];
}
+ (NSImage *)brick:(NSString *)name on:(BOOL)on { // a brick seen from above, with a ring round the chosen one
	return [NSImage imageWithSize:NSMakeSize(76, 50) flipped:NO drawingHandler:^BOOL(NSRect r) {
		NSColor *c = [self plastic:name], *line = [NSColor.labelColor colorWithAlphaComponent:.25];
		NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(8, 9, 60, 32) xRadius:3 yRadius:3]; [c setFill]; [p fill];
		NSArray *all = @[@"red", @"yellow", @"green", @"blue"]; BOOL many = [name isEqual:@"multicolour"]; // four stripes of colour
		if (many) { [NSGraphicsContext saveGraphicsState]; [p addClip]; for (int i = 0; i < 4; i++) { [[self plastic:all[i]] setFill]; NSRectFill(NSMakeRect(8 + 15 * i, 9, 15, 32)); } [NSGraphicsContext restoreGraphicsState]; }
		[line setStroke]; [p stroke];
		for (int i = 0; i < 8; i++) {
			NSBezierPath *s = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(11 + 15 * (i % 4), 12 + 15 * (i / 4), 9, 9)];
			if (many) c = [self plastic:all[i % 4]];
			[[c blendedColorWithFraction:.16 ofColor:NSColor.whiteColor] setFill]; [s fill]; [[c blendedColorWithFraction:.3 ofColor:NSColor.blackColor] setStroke]; s.lineWidth = .75; [s stroke];
		}
		if (on) { p = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(3, 4, 70, 42) xRadius:7 yRadius:7]; p.lineWidth = 2.5; [NSColor.controlAccentColor setStroke]; [p stroke]; }
		return YES;
	}];
}
- (instancetype)init {
	if (!(self = [super init])) return nil;
	NSMutableArray *b = [NSMutableArray new];
	for (NSString *n in KlodserRenderer.colours) {
		NSButton *k = [NSButton buttonWithTitle:n.capitalizedString target:self action:@selector(pick:)];
		k.bordered = NO; k.identifier = n; k.imagePosition = NSImageAbove; [k setButtonType:NSButtonTypeMomentaryChange]; [b addObject:k];
	}
	_buttons = b;
	NSStackView *row = [NSStackView stackViewWithViews:b]; row.spacing = 10;
	NSTextField *text = [NSTextField labelWithString:@"Brick colour"]; text.font = [NSFont boldSystemFontOfSize:13];
	NSTextField *note = [NSTextField labelWithString:@"The room takes the colour of the bricks. Multicolour uses the white room."]; note.textColor = NSColor.secondaryLabelColor;
	NSButton *done = [NSButton buttonWithTitle:@"Done" target:self action:@selector(done:)]; done.keyEquivalent = @"\r";
	NSStackView *end = [NSStackView stackViewWithViews:@[[NSView new], done]]; end.distribution = NSStackViewDistributionFill; // the empty view keeps Done on the right
	NSStackView *all = [NSStackView stackViewWithViews:@[text, note, row, end]]; all.orientation = NSUserInterfaceLayoutOrientationVertical; all.alignment = NSLayoutAttributeLeading; all.spacing = 12;
	all.edgeInsets = NSEdgeInsetsMake(20, 20, 20, 20); [all setCustomSpacing:4 afterView:text]; [all setCustomSpacing:18 afterView:row];
	_window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 560, 200) styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:YES];
	_window.title = @"Klodser"; _window.releasedWhenClosed = NO; _window.contentView = all;
	[end.widthAnchor constraintEqualToAnchor:row.widthAnchor].active = YES; [all.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:20].active = YES;
	[self mark]; [_window setContentSize:all.fittingSize]; // the pictures come first, as they decide the size
	return self;
}
- (void)mark {
	NSString *now = chosen();
	for (NSButton *k in _buttons) { BOOL on = [k.identifier isEqual:now]; k.image = [KlodserSettings brick:k.identifier on:on]; k.accessibilityValue = on ? @"chosen" : @""; }
}
- (void)pick:(NSButton *)sender { // the preview changes at once
	[settings() setObject:sender.identifier forKey:@"colour"]; [self mark];
	[NSNotificationCenter.defaultCenter postNotificationName:CHANGED object:nil];
}
- (void)done:(id)sender {
	if (_window.sheetParent) [_window.sheetParent endSheet:_window]; else [NSApp endSheet:_window];
	[_window orderOut:nil];
}
@end

@interface KlodserView : ScreenSaverView
@end

enum { UNKNOWN, PREVIEW, REAL };
static CFTimeInterval started; // when a view here last heard that the screensaver starts
@implementation KlodserView {
	CAMetalLayer *_metal; KlodserRenderer *_renderer; id<MTLCommandQueue> _queue; CADisplayLink *_link;
	double _time, _age; NSInteger _build; CFTimeInterval _last; BOOL _wanted, _failed, _over; int _kind;
}

- (instancetype)initWithFrame:(NSRect)frame isPreview:(BOOL)preview {
	if (!(self = [super initWithFrame:frame isPreview:preview])) return nil;
	_kind = started && CACurrentMediaTime() - started > 0.4 ? PREVIEW : UNKNOWN;
	self.animationTimeInterval = 3600;  // the display link below does the timing
	self.wantsLayer = YES;
	// Since macOS 14 the system often forgets to call stopAnimation and keeps old copies around.
	// The last two messages say the screensaver is over, so an old copy lets go of everything it holds.
	NSDistributedNotificationCenter *c = NSDistributedNotificationCenter.defaultCenter;
	[c addObserver:self selector:@selector(began:) name:@"com.apple.screensaver.didstart" object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
	for (NSString *n in @[@"com.apple.screensaver.willstop", @"com.apple.screensaver.didstop"])
		[c addObserver:self selector:@selector(over:) name:n object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
	[NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:CHANGED object:nil];
	return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; [NSDistributedNotificationCenter.defaultCenter removeObserver:self]; [_link invalidate]; }

- (CALayer *)makeBackingLayer {
	_metal = [CAMetalLayer layer]; _metal.device = MTLCreateSystemDefaultDevice(); _metal.pixelFormat = MTLPixelFormatBGRA8Unorm;
	_metal.framebufferOnly = YES; _metal.opaque = YES; _metal.contentsGravity = kCAGravityResize; _metal.backgroundColor = CGColorGetConstantColor(kCGColorBlack);
	CGColorSpaceRef s = CGColorSpaceCreateWithName(kCGColorSpaceSRGB); _metal.colorspace = s; CGColorSpaceRelease(s);
	return _metal;
}
- (BOOL)isOpaque { return YES; }
- (BOOL)hasConfigureSheet { return YES; }
- (NSWindow *)configureSheet {
	// One window for the whole process. System Settings holds on to the first one it gets, and it makes a new view after the settings close,
	// so a window for each view, or a new one each time, leaves the Options button dead until System Settings is restarted.
	static KlodserSettings *shared; if (!shared) shared = [KlodserSettings new];
	if (shared.window.sheetParent) [shared done:nil]; // left open
	[shared mark]; return shared.window;
}
- (void)changed:(NSNotification *)note { _renderer.colour = chosen(); }
- (void)animateOneFrame {}
- (void)drawRect:(NSRect)rect { [NSColor.blackColor setFill]; NSRectFill(rect); }

// Start and stop can not be trusted. On macOS 27 each of them goes to every view in the process. System Settings makes a new preview when the settings close, and
// sends a start for it and then a stop for the old one, so the new one is never started. The end of the screensaver stops the preview too. So the view looks
// for itself: a second after anything happened to it, it plays if it is on show. If not, it lets go of everything, and looks again every second.
- (void)startAnimation { [super startAnimation]; BOOL was = _over; _over = NO; [self play]; if (was) [self lookSoon]; } // the start can come after the end, if that was quick
- (void)stopAnimation { [super stopAnimation]; _wanted = NO; _link.paused = YES; _over = _kind == REAL; [self lookSoon]; }
- (void)viewDidMoveToWindow {
	[super viewDidMoveToWindow]; if (!self.window) { [_link invalidate]; _link = nil; }
	if (self.window && _wanted) [self play]; else [self lookSoon]; // one that was started before it came here plays, on show or not
}
- (void)play { [self dontLook]; _wanted = YES; _link.paused = NO; [self run]; }
- (void)look { if (!_over && self.window.visible) { [self play]; return; } if (_renderer) [self rest]; if (!_over && self.window) [self lookSoon]; }
- (void)lookSoon { [self dontLook]; [self performSelector:@selector(look) withObject:nil afterDelay:1]; }
- (void)dontLook { [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(look) object:nil]; }
// At the end the real screensaver is over for good, on show or not, but the preview is not. Nothing says which is which, but the real ones are made about 0.2 s
// after the message that the screensaver starts. So a view that is there when that message comes, or is made long after it, is the preview.
- (void)began:(NSNotification *)note { started = CACurrentMediaTime(); if (_kind == UNKNOWN) _kind = PREVIEW; }
- (void)over:(NSNotification *)note { if (_kind == UNKNOWN) _kind = REAL; if (_kind == REAL) _over = YES; [self lookSoon]; }
- (void)setFrameSize:(NSSize)size { [super setFrameSize:size]; [self run]; }

- (void)run {
	if (!_wanted || _failed || _link || !self.window || self.bounds.size.width < 1 || self.bounds.size.height < 1) return;
	if (!self.wantsLayer) self.wantsLayer = YES;
	if (!_metal) return;
	if (!_renderer) {
		NSError *error = nil;
		_renderer = [[KlodserRenderer alloc] initWithDevice:_metal.device resources:[NSBundle bundleForClass:self.class].resourceURL error:&error];
		if (!_renderer) { NSLog(@"Klodser could not start: %@", error); _failed = YES; return; }
		_queue = [_metal.device newCommandQueue];
		_renderer.colour = chosen(); _age = 0;
		_build = MAX(0, [settings() integerForKey:@"build"]); _time = _build * _renderer.length + 1e-6; // every start shows a new build
		if (self.bounds.size.width >= 400) [settings() setInteger:_build + 1 forKey:@"build"];
	}
	_last = 0;
	_link = [self displayLinkWithTarget:self selector:@selector(step:)];
	_link.preferredFrameRateRange = CAFrameRateRangeMake(30, 60, 60);
	[_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)rest { _wanted = NO; [_link invalidate]; _link = nil; _renderer = nil; _queue = nil; self.wantsLayer = NO; self.layer = nil; _metal = nil; }

- (void)step:(CADisplayLink *)link {
	CFTimeInterval now = link.targetTimestamp, d = now - _last;
	if (_last > 0) _time += d > 0.25 ? 1 / 60.0 : MAX(d, 0);  // after a pause, carry on where it was
	_age += _last > 0 ? MIN(MAX(now - _last, 0), 1 / 30.0) : 0; _last = now;
	NSInteger build = _time / _renderer.length;
	if (build != _build) { _build = build; if (self.bounds.size.width >= 400) [settings() setInteger:MAX(build + 1, [settings() integerForKey:@"build"]) forKey:@"build"]; }
	NSSize px = [self convertSizeToBacking:self.bounds.size];
	double k = MIN(1, sqrt(14745600.0 / (px.width * px.height)));  // up to 5K; larger screens get a 5K picture
	CGSize size = CGSizeMake(MAX(1, round(px.width * k)), MAX(1, round(px.height * k)));
	if (!CGSizeEqualToSize(_metal.drawableSize, size)) _metal.drawableSize = size;
	@autoreleasepool {
		id<CAMetalDrawable> drawable = [_metal nextDrawable]; if (!drawable) return;
		id<MTLCommandBuffer> commands = [_queue commandBuffer];
		[_renderer draw:drawable.texture time:_time age:_age commands:commands];
		[commands presentDrawable:drawable]; [commands commit];
	}
}
@end
