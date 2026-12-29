// hostcheck <file.saver> [settings.png]: loads the finished screensaver in two invisible windows, like a Mac with two screens, starts it, ends it and starts it again.
#import <AppKit/AppKit.h>
#import <ScreenSaver/ScreenSaver.h>
#import <QuartzCore/QuartzCore.h>
#import <Metal/Metal.h>
#import <objc/runtime.h>
static int wrong = 0;
static void pass(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static double clockOf(NSView *v) { return [[v valueForKey:@"time"] doubleValue]; }
static void say(BOOL ok, NSString *what) { if (!ok) wrong++; printf("%s %s\n", ok ? "ok    " : "FAILED", what.UTF8String); }
static NSMapTable<CALayer *, id<CAMetalDrawable>> *frames; static IMP next; // the newest frame of each layer
static id<CAMetalDrawable> newFrame(CAMetalLayer *l, SEL s) { l.framebufferOnly = NO; id<CAMetalDrawable> d = ((id<CAMetalDrawable> (*)(id, SEL))next)(l, s); if (d) [frames setObject:d forKey:l]; return d; }
static NSMapTable<id, NSMutableDictionary *> *asked; static IMP adder; // which messages each view listens to
static void newListener(id c, SEL s, id o, SEL what, NSString *name, id from, NSUInteger how) { ((void (*)(id, SEL, id, SEL, NSString *, id, NSUInteger))adder)(c, s, o, what, name, from, how); if (![asked objectForKey:o]) [asked setObject:[NSMutableDictionary new] forKey:o]; if (name) [asked objectForKey:o][name] = NSStringFromSelector(what); }
static void tell(NSView *v, NSString *event) { // gives one view a message of the screensaver, without sending it to the rest of the Mac
	NSString *s = [asked objectForKey:v][[@"com.apple.screensaver." stringByAppendingString:event]]; if (s) ((void (*)(id, SEL, id))[v methodForSelector:NSSelectorFromString(s)])(v, NSSelectorFromString(s), nil);
}
static double light(NSView *v) { // how bright the brightest spot above the caption is in a frame drawn from now on, 0 to 1; 0 if nothing is drawn
	CAMetalLayer *l = [v valueForKey:@"metal"]; if (!l) return 0; [frames removeObjectForKey:l]; pass(.3);
	id<MTLTexture> t = [frames objectForKey:l].texture; if (!t) return 0; NSUInteger row = t.width * 4; int most = 0;
	id<MTLBuffer> b = [t.device newBufferWithLength:row * t.height options:MTLResourceStorageModeShared]; id<MTLCommandBuffer> c = [[t.device newCommandQueue] commandBuffer]; id<MTLBlitCommandEncoder> e = [c blitCommandEncoder];
	[e copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(t.width, t.height, 1) toBuffer:b destinationOffset:0 destinationBytesPerRow:row destinationBytesPerImage:row * t.height]; [e endEncoding]; [c commit]; [c waitUntilCompleted];
	const unsigned char *p = b.contents; for (NSUInteger i = 0; i < row * (t.height * 3 / 4); i++) if (i % 4 < 3) most = MAX(most, p[i]);
	return most / 255.0;
}
// As in System Settings on macOS 27: a start or a stop goes to every view there is, and a view that comes later is started half a second after it comes, if the last word was start.
static NSMutableArray<ScreenSaverView *> *all; static BOOL going;
static void order(BOOL start) { going = start; for (ScreenSaverView *v in all.copy) if (start) [v startAnimation]; else [v stopAnimation]; }
static void tellAll(NSString *event) { for (ScreenSaverView *v in all.copy) tell(v, event); }
static ScreenSaverView *arrive(Class c, NSWindow *w) {
	ScreenSaverView *v = [[c alloc] initWithFrame:w.contentView.frame isPreview:NO]; [all addObject:v]; w.contentView = v; [w orderFrontRegardless];
	if (going) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 2), dispatch_get_main_queue(), ^{ [v startAnimation]; });
	return v;
}
int main(int argc, char **argv) { @autoreleasepool {
	if (argc < 2) { puts("hostcheck <file.saver> [settings.png]"); return 2; }
	[NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
	NSBundle *b = [NSBundle bundleWithPath:@(argv[1])]; NSError *e = nil;
	if (![b loadAndReturnError:&e]) { printf("NOT LOADED %s\n", e.description.UTF8String); return 1; }
	frames = [NSMapTable weakToStrongObjectsMapTable]; Method m = class_getInstanceMethod(CAMetalLayer.class, @selector(nextDrawable)); next = method_setImplementation(m, (IMP)newFrame);
	asked = [NSMapTable weakToStrongObjectsMapTable]; m = class_getInstanceMethod(NSDistributedNotificationCenter.class, @selector(addObserver:selector:name:object:suspensionBehavior:)); adder = method_setImplementation(m, (IMP)newListener);
	NSUserDefaults *memory = [[NSUserDefaults alloc] initWithSuiteName:b.bundleIdentifier]; NSNumber *was = [memory objectForKey:@"build"]; // put back at the end
	NSMutableArray<ScreenSaverView *> *views = [NSMutableArray new]; NSMutableArray *windows = [NSMutableArray new];
	for (NSValue *size in @[@(NSMakeSize(960, 540)), @(NSMakeSize(683, 512))]) {
		NSRect r = {NSZeroPoint, size.sizeValue};
		NSWindow *w = [[NSWindow alloc] initWithContentRect:r styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
		w.releasedWhenClosed = NO; w.alphaValue = 0; w.ignoresMouseEvents = YES;
		ScreenSaverView *v = [[b.principalClass alloc] initWithFrame:r isPreview:NO]; w.contentView = v; [w orderFrontRegardless]; [views addObject:v]; [windows addObject:w];
	}
	for (int round = 1; round <= 2; round++) {
		double start[2], moved[2];
		for (ScreenSaverView *v in views) [v startAnimation];
		pass(1); for (int i = 0; i < 2; i++) start[i] = clockOf(views[i]);
		pass(2); for (int i = 0; i < 2; i++) moved[i] = clockOf(views[i]) - start[i];
		for (int i = 0; i < 2; i++) say([views[i] valueForKey:@"renderer"] && fabs(moved[i] - 2) < .1, [NSString stringWithFormat:@"round %d, screen %d: runs, its clock moved %.2f s in 2 s", round, i + 1, moved[i]]);
		for (ScreenSaverView *v in views) { tell(v, @"willstop"); tell(v, @"didstop"); }
		pass(2.5);
		for (int i = 0; i < 2; i++) say(![views[i] valueForKey:@"renderer"] && ![views[i] valueForKey:@"metal"], [NSString stringWithFormat:@"round %d, screen %d: lets go of everything at the end", round, i + 1]);
	}
	say([memory integerForKey:@"build"] > was.integerValue, @"every start shows a new build");
	NSWindow *w0 = windows[0], *w1 = windows[1]; all = [NSMutableArray new]; [views removeAllObjects]; // the preview in w0, as large as a real one, and the real screensaver in w1
	order(YES); __block ScreenSaverView *shown = arrive(b.principalClass, w0); pass(1.5); double l = light(shown); say(l > .2, [NSString stringWithFormat:@"preview: plays when System Settings opens, light %.2f", l]);
	void (^done)(void) = ^{ order(YES); order(NO); [all removeObject:shown]; shown = arrive(b.principalClass, w0); }; // the settings close: start for the new one, stop for the old one, and then the new one comes
	void (^test)(NSString *) = ^(NSString *when) {
		tellAll(@"didstart"); order(YES); ScreenSaverView *real = arrive(b.principalClass, w1); pass(1.5); double during = light(real);
		tellAll(@"willstop"); order(NO); tellAll(@"didstop"); pass(.3); [w1 orderOut:nil]; pass(1.5); double after = light(shown); BOOL gone = ![real valueForKey:@"renderer"] && ![real valueForKey:@"metal"]; [all removeObject:real];
		say(during > .2 && after > .2 && gone, [NSString stringWithFormat:@"preview: plays on after the screensaver, %@, light %.2f, then %.2f", when, during, after]);
	};
	test(@"started from a new preview");
	for (int turn = 1; turn <= 3; turn++) { ScreenSaverView *old = shown; done(); pass(1.5); l = light(shown); say(l > .2 && ![old valueForKey:@"renderer"], [NSString stringWithFormat:@"preview: plays after a new colour, time %d, light %.2f", turn, l]); }
	test(@"after a new colour"); test(@"once more"); done(); pass(.2); test(@"started right after a new colour");
	order(YES); order(NO); tellAll(@"didstart"); order(YES); pass(.2); ScreenSaverView *real = arrive(b.principalClass, w1); pass(.7); [all removeObject:shown]; shown = arrive(b.principalClass, w0); pass(1); // the new one comes late, the screensaver runs already
	tellAll(@"willstop"); order(NO); tellAll(@"didstop"); pass(1.5); l = light(shown); say(l > .2 && ![real valueForKey:@"renderer"], [NSString stringWithFormat:@"preview: plays on after the screensaver, when it came while that ran, light %.2f", l]);
	order(YES); order(NO); pass(1.5); say(![real valueForKey:@"renderer"], @"the real one stays over when a new colour is chosen, even if its window is still there"); [all removeObject:real];
	tellAll(@"didstart"); order(YES); pass(.2); real = arrive(b.principalClass, w1); pass(.1); tellAll(@"willstop"); order(NO); tellAll(@"didstop"); pass(.5); [w1 orderOut:nil]; pass(1.5); l = light(shown); // ended before its late start
	say(l > .2 && ![real valueForKey:@"renderer"], [NSString stringWithFormat:@"a screensaver that ends at once lets go, and the preview plays on, light %.2f", l]); [all removeObject:real];
	tellAll(@"didstart"); tellAll(@"willstop"); tellAll(@"didstop"); [w0 orderOut:nil]; pass(1.5); say(![shown valueForKey:@"renderer"] && ![shown valueForKey:@"metal"], @"preview: lets go when it is no longer on show");
	[w0 orderFrontRegardless]; pass(2); l = light(shown); say(l > .2, [NSString stringWithFormat:@"preview: comes back when it is on show again, light %.2f", l]);
	w0.contentView = [NSView new]; pass(1.5); say(![shown valueForKey:@"renderer"], @"preview: lets go when it is taken away");
	[w1 orderOut:nil]; ScreenSaverView *early = [[b.principalClass alloc] initWithFrame:w1.contentView.frame isPreview:NO]; [early startAnimation]; w1.contentView = early; pass(1.5); [w1 orderFrontRegardless]; pass(.5); l = light(early);
	say(l > .2, [NSString stringWithFormat:@"a view that is started before it has a window, and shown late, plays, light %.2f", l]); [early stopAnimation];
	[views addObject:arrive(b.principalClass, w0)]; [views addObject:arrive(b.principalClass, w1)];
	NSWindow *first = views[0].configureSheet; say(first == views[0].configureSheet && first == views[1].configureSheet, @"settings: every view gives the same window");
	for (int turn = 1; turn <= 3; turn++) { // open the settings, press Done, and again from a new view, as System Settings does
		ScreenSaverView *v = [[b.principalClass alloc] initWithFrame:NSMakeRect(0, 0, 320, 180) isPreview:YES]; [((NSWindow *)windows[0]).contentView addSubview:v];
		NSWindow *w = v.configureSheet; __block int ended = 0; w.alphaValue = 0;
		[(NSWindow *)windows[0] beginSheet:w completionHandler:^(NSModalResponse r) { ended++; }]; pass(.6);
		BOOL open = w == first && w.visible && w.sheetParent == windows[0]; NSMutableArray<NSView *> *parts = [NSMutableArray arrayWithObject:w.contentView]; NSButton *ok = nil;
		for (NSUInteger i = 0; i < parts.count; i++) { [parts addObjectsFromArray:parts[i].subviews]; if ([parts[i] isKindOfClass:NSButton.class] && [((NSButton *)parts[i]).title isEqual:@"Done"]) ok = (NSButton *)parts[i]; }
		if (turn == 2) [v configureSheet]; else [ok performClick:nil]; // the second time it is left open and asked for again
		pass(.6); say(open && ok && ended == 1 && !w.visible && !w.sheetParent, [NSString stringWithFormat:@"settings: open and close, time %d", turn]);
		[v removeFromSuperview];
	}
	NSWindow *s = views[0].configureSheet; NSRect f = s.frame; say(views[0].hasConfigureSheet && s, [NSString stringWithFormat:@"settings window, %.0f x %.0f", f.size.width, f.size.height]);
	if (argc > 2) { // a picture of the settings, drawn without showing them
		NSView *c = s.contentView; [c layoutSubtreeIfNeeded]; NSBitmapImageRep *p = [c bitmapImageRepForCachingDisplayInRect:c.bounds]; [c cacheDisplayInRect:c.bounds toBitmapImageRep:p];
		say([[p representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:@(argv[2]) atomically:YES], @"picture of the settings saved");
	}
	if (was) [memory setObject:was forKey:@"build"]; else [memory removeObjectForKey:@"build"];
	return wrong ? 1 : 0;
} }
