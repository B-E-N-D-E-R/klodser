// check <resources folder> <output folder> [look.txt]: draws a few moments to PNG, measures how much work a frame is,
// and compares the pictures with those of the web version (tests/look.txt). Shows nothing on screen.
#import <AppKit/AppKit.h>
#import "KlodserRenderer.h"
static BOOL save(id<MTLTexture> t, NSString *path) {
	NSUInteger w = t.width, h = t.height; NSMutableData *d = [NSMutableData dataWithLength:w * h * 4];
	[t getBytes:d.mutableBytes bytesPerRow:w * 4 fromRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0];
	CGColorSpaceRef s = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
	CGContextRef c = CGBitmapContextCreate(d.mutableBytes, w, h, 8, w * 4, s, kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little); CGImageRef i = CGBitmapContextCreateImage(c);
	NSData *png = [[[NSBitmapImageRep alloc] initWithCGImage:i] representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
	CGImageRelease(i); CGContextRelease(c); CGColorSpaceRelease(s); return [png writeToFile:path atomically:YES];
}
// The largest and the average difference (of 255) over 16 x 9 squares, between a 1920 x 1080 picture and a line of look.txt.
static double compare(id<MTLTexture> t, NSString *look, double *mean) {
	NSMutableData *d = [NSMutableData dataWithLength:1920 * 1080 * 4]; const uint8_t *p = d.bytes; double worst = 0, all = 0;
	[t getBytes:d.mutableBytes bytesPerRow:1920 * 4 fromRegion:MTLRegionMake2D(0, 0, 1920, 1080) mipmapLevel:0];
	for (int j = 0; j < 9; j++) for (int i = 0; i < 16; i++) for (int c = 0; c < 3; c++) {
		double s = 0; for (int y = 0; y < 120; y++) for (int x = 0; x < 120; x++) s += p[((j * 120 + y) * 1920 + i * 120 + x) * 4 + 2 - c];
		unsigned want = 0; [[NSScanner scannerWithString:[look substringWithRange:NSMakeRange(((j * 16 + i) * 3 + c) * 2, 2)]] scanHexInt:&want];
		double off = fabs(s / 14400 - want); worst = MAX(worst, off); all += off;
	}
	*mean = all / 432; return worst;
}
int main(int argc, char **argv) { @autoreleasepool {
	if (argc < 3) { puts("check <resources> <out>"); return 2; }
	id<MTLDevice> dev = MTLCreateSystemDefaultDevice(); NSError *err = nil;
	CFTimeInterval t0 = CACurrentMediaTime();
	KlodserRenderer *r = [[KlodserRenderer alloc] initWithDevice:dev resources:[NSURL fileURLWithPath:@(argv[1])] error:&err];
	if (!r) { printf("FAILED: %s\n", err.description.UTF8String); return 1; }
	printf("%s, start %.0f ms, loop %.1f s\n", dev.name.UTF8String, (CACurrentMediaTime() - t0) * 1e3, r.length);
	id<MTLCommandQueue> q = [dev newCommandQueue];
	int wrong = 0, sizes[3][2] = {{1920, 1080}, {3840, 2160}, {5120, 2880}};
	for (int k = 0; k < 3; k++) {
		MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:sizes[k][0] height:sizes[k][1] mipmapped:NO];
		d.usage = MTLTextureUsageRenderTarget; d.storageMode = MTLStorageModeShared; id<MTLTexture> t = [dev newTextureWithDescriptor:d];
		double cpu = 0, gpu = 0, worst = 0; int n = 0;
		for (double time = 0.5; time < r.length; time += r.length / 120) { @autoreleasepool {
			id<MTLCommandBuffer> c = [q commandBuffer]; CFTimeInterval a = CACurrentMediaTime(); [r draw:t time:time age:9 commands:c]; double used = CACurrentMediaTime() - a;
			[c commit]; [c waitUntilCompleted]; if (c.error) { printf("GPU error: %s\n", c.error.description.UTF8String); return 1; }
			double g = c.GPUEndTime - c.GPUStartTime; cpu += used; gpu += g; worst = MAX(worst, g); n++; } }
		printf("%dx%d: cpu %.2f ms, gpu %.2f ms a frame, slowest %.2f ms\n", sizes[k][0], sizes[k][1], cpu / n * 1e3, gpu / n * 1e3, worst * 1e3);
		if (k == 0 && argc > 3) for (NSString *line in [[NSString stringWithContentsOfFile:@(argv[3]) encoding:NSUTF8StringEncoding error:nil] componentsSeparatedByString:@"\n"]) {
			NSArray<NSString *> *w = [line componentsSeparatedByString:@" "]; if (w.count != 3 || w[2].length != 864) continue;
			r.colour = w[0]; id<MTLCommandBuffer> c = [q commandBuffer]; [r draw:t time:w[1].doubleValue age:9 commands:c]; [c commit]; [c waitUntilCompleted];
			double mean, worst = compare(t, w[2], &mean); BOOL same = worst < 6 && mean < 1.5; if (!same) wrong++;
			printf("%s %s at %s s looks like the web version: off by %.2f of 255, at most %.1f\n", same ? "ok    " : "FAILED", w[0].UTF8String, w[1].UTF8String, mean, worst);
		}
		if (k == 1) for (NSString *colour in KlodserRenderer.colours) {
			r.colour = colour;
			for (NSNumber *time in [colour isEqual:@"black"] ? @[@4.6, @17.3, @35] : @[@35]) {
				id<MTLCommandBuffer> c = [q commandBuffer]; [r draw:t time:time.doubleValue age:9 commands:c]; [c commit]; [c waitUntilCompleted];
				NSString *p = [NSString stringWithFormat:@"%s/%@-%@.png", argv[2], colour, time]; printf("%s %s, gpu %.2f ms\n", save(t, p) ? "saved" : "NOT SAVED", p.UTF8String, (c.GPUEndTime - c.GPUStartTime) * 1e3);
			}
		}
	}
	if (wrong) printf("%d pictures look different\n", wrong);
	return wrong ? 3 : 0;
} }
