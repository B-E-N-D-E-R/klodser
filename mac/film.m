// film <resources folder> <width> <height> <FPS> <second> <colour> <second> [<colour> <second> ...] [loop]
// Renders a film with the screensaver's own renderer, frame by frame, and writes it to standard output as raw rgba64le.
// Each colour runs from the second before it to the second after it and blends softly into the next. With loop, the end blends into the beginning.
// Every pixel is the average of at least four, which keeps the edges clean and the dark rooms smooth.
#import <AppKit/AppKit.h>
#import "KlodserRenderer.h"
static const double BLEND = 0.6; // seconds
static NSString *const MIX = @"#include <metal_stdlib>\nusing namespace metal;\n"
	"kernel void mix2(texture2d<float> a [[texture(0)]], texture2d<float> b [[texture(1)]], texture2d<float, access::write> to [[texture(2)]], constant float2 &c [[buffer(0)]], uint2 p [[thread_position_in_grid]]) {"
	" float4 s = 0; uint k = uint(c.y); for (uint y = 0; y < k; y++) for (uint x = 0; x < k; x++) { uint2 q = p * k + uint2(x, y); s += mix(a.read(q), b.read(q), c.x); } to.write(float4(s.rgb / (k * k), 1), p); }";
int main(int argc, char **argv) { @autoreleasepool {
	BOOL loop = argc > 1 && !strcmp(argv[argc - 1], "loop"); int looks = (argc - loop - 6) / 2; if (looks < 1) { fputs("film <resources> <width> <height> <FPS> <second> <colour> <second> [<colour> <second> ...] [loop]\n", stderr); return 2; }
	int w = atoi(argv[2]), h = atoi(argv[3]), k = MAX(2, 3840 / w); double fps = atof(argv[4]), first = atof(argv[5]), last = atof(argv[5 + 2 * looks]);
	id<MTLDevice> dev = MTLCreateSystemDefaultDevice(); id<MTLCommandQueue> q = [dev newCommandQueue]; NSError *e = nil;
	KlodserRenderer *r = [[KlodserRenderer alloc] initWithDevice:dev resources:[NSURL fileURLWithPath:@(argv[1])] error:&e];
	id<MTLComputePipelineState> mix = r ? [dev newComputePipelineStateWithFunction:[[dev newLibraryWithSource:MIX options:nil error:&e] newFunctionWithName:@"mix2"] error:&e] : nil;
	if (!mix) { fprintf(stderr, "%s\n", e.description.UTF8String); return 1; }
	id<MTLTexture> t[3]; for (int i = 0; i < 3; i++) {
		MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:i < 2 ? MTLPixelFormatBGRA8Unorm : MTLPixelFormatRGBA16Unorm width:i < 2 ? w * k : w height:i < 2 ? h * k : h mipmapped:NO];
		d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite; d.storageMode = i < 2 ? MTLStorageModePrivate : MTLStorageModeShared; t[i] = [dev newTextureWithDescriptor:d]; }
	NSMutableData *out = [NSMutableData dataWithLength:w * h * 8]; int look = 0, frames = round((last - first) * fps);
	for (int f = 0; f < frames; f++) { @autoreleasepool {
		double now = first + f / fps; while (look < looks - 1 && now >= atof(argv[7 + 2 * look])) look++;
		double since = now - atof(argv[5 + 2 * look]), left = last - now, x = 0, then = now; int other = look; // the look that is blended in or out, and how much of it is left
		if (look > 0 && since < BLEND) { other = look - 1; x = 1 - since / BLEND; } else if (loop && left < BLEND) { other = 0; x = 1 - left / BLEND; then = first - left; }
		id<MTLCommandBuffer> c = [q commandBuffer]; r.colour = @(argv[6 + 2 * look]); [r draw:t[0] time:now age:9 commands:c];
		if (x > 0) { r.colour = @(argv[6 + 2 * other]); [r draw:t[1] time:then age:9 commands:c]; }
		float set[2] = {x * x * (3 - 2 * x), k}; id<MTLComputeCommandEncoder> m = [c computeCommandEncoder]; [m setComputePipelineState:mix];
		for (int i = 0; i < 3; i++) [m setTexture:t[i] atIndex:i]; [m setBytes:set length:sizeof set atIndex:0]; [m dispatchThreads:MTLSizeMake(w, h, 1) threadsPerThreadgroup:MTLSizeMake(16, 16, 1)]; [m endEncoding];
		[c commit]; [c waitUntilCompleted]; if (c.error) { fprintf(stderr, "%s\n", c.error.description.UTF8String); return 1; }
		[t[2] getBytes:out.mutableBytes bytesPerRow:w * 8 fromRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0]; if (fwrite(out.bytes, 1, out.length, stdout) != out.length) return 1;
	} }
	return 0;
} }
