// hostcheck <file.saver> [settings.png]: loads the finished screensaver in two invisible windows, like a Mac with two screens, starts it, ends it and starts it again.
#import <AppKit/AppKit.h>
#import <ScreenSaver/ScreenSaver.h>
static int wrong = 0;
static void pass(double s) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; }
static double clockOf(NSView *v) { return [[v valueForKey:@"time"] doubleValue]; }
static void say(BOOL ok, NSString *what) { if (!ok) wrong++; printf("%s %s\n", ok ? "ok    " : "FAILED", what.UTF8String); }
int main(int argc, char **argv) { @autoreleasepool {
	if (argc < 2) { puts("hostcheck <file.saver> [settings.png]"); return 2; }
	[NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
	NSBundle *b = [NSBundle bundleWithPath:@(argv[1])]; NSError *e = nil;
	if (![b loadAndReturnError:&e]) { printf("NOT LOADED %s\n", e.description.UTF8String); return 1; }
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
		for (ScreenSaverView *v in views) [v performSelector:@selector(over:) withObject:nil];
		pass(2.5);
		for (int i = 0; i < 2; i++) say(![views[i] valueForKey:@"renderer"] && ![views[i] valueForKey:@"metal"], [NSString stringWithFormat:@"round %d, screen %d: lets go of everything at the end", round, i + 1]);
	}
	say([memory integerForKey:@"build"] > was.integerValue, @"every start shows a new build");
	if (was) [memory setObject:was forKey:@"build"]; else [memory removeObjectForKey:@"build"];
	NSWindow *first = views[0].configureSheet; say(first == views[0].configureSheet && first == views[1].configureSheet, @"settings: every view gives the same window");
	for (int turn = 1; turn <= 3; turn++) { // open the settings, press Done, and again from a new view, as System Settings does
		ScreenSaverView *v = [[b.principalClass alloc] initWithFrame:NSMakeRect(0, 0, 320, 180) isPreview:YES]; [((NSWindow *)windows[0]).contentView addSubview:v];
		NSWindow *w = v.configureSheet; __block int ended = 0; w.alphaValue = 0;
		[(NSWindow *)windows[0] beginSheet:w completionHandler:^(NSModalResponse r) { ended++; }]; pass(.6);
		BOOL open = w == first && w.visible && w.sheetParent == windows[0]; NSMutableArray<NSView *> *all = [NSMutableArray arrayWithObject:w.contentView]; NSButton *done = nil;
		for (NSUInteger i = 0; i < all.count; i++) { [all addObjectsFromArray:all[i].subviews]; if ([all[i] isKindOfClass:NSButton.class] && [((NSButton *)all[i]).title isEqual:@"Done"]) done = (NSButton *)all[i]; }
		if (turn == 2) [v configureSheet]; else [done performClick:nil]; // the second time it is left open and asked for again
		pass(.6); say(open && done && ended == 1 && !w.visible && !w.sheetParent, [NSString stringWithFormat:@"settings: open and close, time %d", turn]);
		[v removeFromSuperview];
	}
	NSWindow *s = views[0].configureSheet; NSRect f = s.frame; say(views[0].hasConfigureSheet && s, [NSString stringWithFormat:@"settings window, %.0f x %.0f", f.size.width, f.size.height]);
	if (argc > 2) { // a picture of the settings, drawn without showing them
		NSView *c = s.contentView; [c layoutSubtreeIfNeeded]; NSBitmapImageRep *p = [c bitmapImageRepForCachingDisplayInRect:c.bounds]; [c cacheDisplayInRect:c.bounds toBitmapImageRep:p];
		say([[p representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:@(argv[2]) atomically:YES], @"picture of the settings saved");
	}
	return wrong ? 1 : 0;
} }
