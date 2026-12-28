#import "KlodserRenderer.h"
#import <JavaScriptCore/JavaScriptCore.h>
#import <CoreText/CoreText.h>

enum { UNIFORMS = 436, MAX_GLYPHS = 100, ATLAS_W = 2048, ATLAS_H = 1024, SHADOW_W = 256 };
typedef struct { float at[4], uv[4], a; } Glyph;                    // 36 bytes, as in the shader
typedef struct { float x, y, w, h, advance, base; } Slot;

// The timing, the drops and the caption come from core.js, the same file the web page runs.
static NSString *const GLUE =
	@"var ROOM, ROOMPIC, U32 = new Float32Array(436), CAP = new Float32Array(500), INFO = new Float32Array(5), KEYS = {}, NAMES = Klodser.words;"
	 "NAMES.forEach(function (w, i) { KEYS[w[0] + '|' + w[1]] = i; });"
	 "function enter(n) { ROOM = ROOMS[n]; ROOMPIC = Klodser.grow(ROOM); }"
	 "function go(t, w, h, age) { var f = Klodser.frame(t, w, h, ROOM, { age: age }), n = 0; U32.set(f.U);"
	 " f.caption.forEach(function (g) { if (n > 99) return; CAP[5 * n] = KEYS[g.s + '|' + g.size]; CAP[5 * n + 1] = g.x; CAP[5 * n + 2] = g.y; CAP[5 * n + 3] = g.a; CAP[5 * n + 4] = g.tab ? (g.s === ',' ? .29 : .6) * g.size : 0; n++; });"
	 " INFO[0] = f.n; INFO[1] = n; INFO.set(f.ink, 2); }"
	 "var MESH = Klodser.mesh(), MV = new Float32Array(MESH.v), MI = new Uint16Array(MESH.i);";

@implementation KlodserRenderer {
	id<MTLDevice> _device;
	id<MTLRenderPipelineState> _shadow, _soften, _room, _brick, _text;
	id<MTLDepthStencilState> _nearer, _behind, _always;
	id<MTLTexture> _bg, _raw, _vis, _atlas, _msaa, _depth;
	id<MTLBuffer> _corners, _index;
	NSUInteger _indexCount;
	JSContext *_js; JSValue *_go;
	CTFontDescriptorRef _face; CGContextRef _paper;
	Slot _slots[64]; float _scale;
}

- (void)dealloc { if (_face) CFRelease(_face); if (_paper) CGContextRelease(_paper); }

- (void *)bytes:(NSString *)name length:(NSUInteger *)length {
	JSValueRef e = NULL; JSContextRef c = _js.JSGlobalContextRef; JSObjectRef o = JSValueToObject(c, _js[name].JSValueRef, &e);
	if (length) *length = JSObjectGetTypedArrayByteLength(c, o, &e);
	return JSObjectGetTypedArrayBytesPtr(c, o, &e);
}

- (id<MTLRenderPipelineState>)pipe:(id<MTLLibrary>)lib v:(NSString *)v f:(NSString *)f format:(MTLPixelFormat)format samples:(int)samples blend:(BOOL)blend error:(NSError **)error {
	MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
	d.vertexFunction = [lib newFunctionWithName:v]; d.fragmentFunction = [lib newFunctionWithName:f];
	d.rasterSampleCount = samples; d.colorAttachments[0].pixelFormat = format;
	if (samples > 1) d.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float;
	if (blend) {
		MTLRenderPipelineColorAttachmentDescriptor *a = d.colorAttachments[0]; a.blendingEnabled = YES;
		a.sourceRGBBlendFactor = MTLBlendFactorSourceAlpha; a.destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
		a.sourceAlphaBlendFactor = MTLBlendFactorZero; a.destinationAlphaBlendFactor = MTLBlendFactorOne;
	}
	return [_device newRenderPipelineStateWithDescriptor:d error:error];
}

- (id<MTLDepthStencilState>)depth:(MTLCompareFunction)f write:(BOOL)write {
	MTLDepthStencilDescriptor *d = [MTLDepthStencilDescriptor new]; d.depthCompareFunction = f; d.depthWriteEnabled = write;
	return [_device newDepthStencilStateWithDescriptor:d];
}

- (id<MTLTexture>)texture:(MTLPixelFormat)format w:(NSUInteger)w h:(NSUInteger)h usage:(MTLTextureUsage)usage {
	MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:w height:h mipmapped:NO]; d.usage = usage;
	return [_device newTextureWithDescriptor:d];
}

- (instancetype)initWithDevice:(id<MTLDevice>)device resources:(NSURL *)folder error:(NSError *__autoreleasing *)error {
	if (!(self = [super init]) || !device) return nil;
	_device = device;
	NSString *(^read)(NSString *) = ^(NSString *n) { return [NSString stringWithContentsOfURL:[folder URLByAppendingPathComponent:n] encoding:NSUTF8StringEncoding error:error]; };
	NSString *shaders = read(@"shaders.metal"), *core = read(@"core.js"), *rooms = read(@"rooms.js");
	if (!shaders || !core || !rooms) return nil;

	_js = [JSContext new];
	__block NSString *fault = nil;
	_js.exceptionHandler = ^(JSContext *c, JSValue *e) { fault = [NSString stringWithFormat:@"%@ (line %@)", e, e[@"line"]]; NSLog(@"Klodser: %@", fault); };
	[_js evaluateScript:core]; [_js evaluateScript:rooms]; [_js evaluateScript:GLUE];
	_go = _js[@"go"]; _length = [_js evaluateScript:@"Klodser.LENGTH"].toDouble;
	if (fault) { if (error) *error = [NSError errorWithDomain:@"KlodserRenderer" code:1 userInfo:@{NSLocalizedDescriptionKey: fault}]; return nil; }

	MTLCompileOptions *options = [MTLCompileOptions new]; options.fastMathEnabled = YES;
	id<MTLLibrary> lib = [device newLibraryWithSource:shaders options:options error:error];
	if (!lib) return nil;
	if (!(_shadow = [self pipe:lib v:@"fullV" f:@"shadowF" format:MTLPixelFormatRGBA8Unorm samples:1 blend:NO error:error])) return nil;
	if (!(_soften = [self pipe:lib v:@"fullV" f:@"softF" format:MTLPixelFormatRGBA8Unorm samples:1 blend:NO error:error])) return nil;
	if (!(_room = [self pipe:lib v:@"fullV" f:@"roomF" format:MTLPixelFormatBGRA8Unorm samples:4 blend:NO error:error])) return nil;
	if (!(_brick = [self pipe:lib v:@"brickV" f:@"brickF" format:MTLPixelFormatBGRA8Unorm samples:4 blend:NO error:error])) return nil;
	if (!(_text = [self pipe:lib v:@"textV" f:@"textF" format:MTLPixelFormatBGRA8Unorm samples:4 blend:YES error:error])) return nil;
	_nearer = [self depth:MTLCompareFunctionLess write:YES]; _behind = [self depth:MTLCompareFunctionLessEqual write:NO]; _always = [self depth:MTLCompareFunctionAlways write:NO];

	self.colour = @"black"; NSUInteger w = _bg.width, h = _bg.height, n = 0;
	if (!w) { if (error) *error = [NSError errorWithDomain:@"KlodserRenderer" code:2 userInfo:@{NSLocalizedDescriptionKey: @"rooms.js is damaged"}]; return nil; }
	_raw = [self texture:MTLPixelFormatRGBA8Unorm w:SHADOW_W h:(SHADOW_W * h + w / 2) / w usage:MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget];
	_vis = [self texture:MTLPixelFormatRGBA8Unorm w:SHADOW_W h:(SHADOW_W * h + w / 2) / w usage:MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget];
	_atlas = [self texture:MTLPixelFormatR8Unorm w:ATLAS_W h:ATLAS_H usage:MTLTextureUsageShaderRead];

	void *p = [self bytes:@"MV" length:&n]; _corners = [device newBufferWithBytes:p length:n options:MTLResourceStorageModeShared];
	p = [self bytes:@"MI" length:&n]; _index = [device newBufferWithBytes:p length:n options:MTLResourceStorageModeShared]; _indexCount = n / 2;

	NSArray *faces = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)[folder URLByAppendingPathComponent:@"Figtree-Medium.ttf"]));
	_face = faces.count ? (CTFontDescriptorRef)CFRetain((__bridge CFTypeRef)faces[0]) : CTFontDescriptorCreateWithNameAndSize(CFSTR("HelveticaNeue-Medium"), 0);
	CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray(); _paper = CGBitmapContextCreate(NULL, ATLAS_W, ATLAS_H, 8, ATLAS_W, gray, (CGBitmapInfo)kCGImageAlphaNone); CGColorSpaceRelease(gray);
	CGContextSetShouldSmoothFonts(_paper, false); CGContextSetGrayFillColor(_paper, 1, 1);
	return self;
}

+ (NSArray<NSString *> *)colours { return @[@"black", @"red", @"yellow", @"blue", @"green", @"white", @"multicolour"]; }

- (void)setColour:(NSString *)colour {
	if (![KlodserRenderer.colours containsObject:colour]) colour = @"black";
	if ([colour isEqual:_colour]) return;
	_colour = [colour copy]; [_js[@"enter"] callWithArguments:@[colour]];
	NSUInteger w = [_js evaluateScript:@"ROOM.w"].toUInt32, h = [_js evaluateScript:@"ROOM.h"].toUInt32, n = 0;
	const float *pic = [self bytes:@"ROOMPIC" length:&n]; if (!pic || !w || n < w * h * 16) return;
	NSMutableData *half = [NSMutableData dataWithLength:w * h * 8]; __fp16 *to = half.mutableBytes;
	for (NSUInteger i = 0; i < w * h * 4; i++) to[i] = pic[i];
	id<MTLTexture> t = [self texture:MTLPixelFormatRGBA16Float w:w h:h usage:MTLTextureUsageShaderRead]; // a new one, as the last picture may still be in use
	[t replaceRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0 withBytes:half.bytes bytesPerRow:w * 8]; _bg = t;
}

// Every word and digit the caption can need, drawn once for the size of the picture.
- (void)lettersAt:(float)scale {
	if (scale == _scale) return;
	_scale = scale; float X = 2, Y = 2, row = 0; NSUInteger i = 0; CGContextClearRect(_paper, CGRectMake(0, 0, ATLAS_W, ATLAS_H));
	for (NSArray *word in _js[@"NAMES"].toArray) {
		if (i >= 64) break;
		double px = [word[1] doubleValue] * scale; CTFontRef font = CTFontCreateWithFontDescriptor(_face, px, NULL);
		NSAttributedString *str = [[NSAttributedString alloc] initWithString:word[0] attributes:@{(id)kCTFontAttributeName: (__bridge id)font, (id)kCTForegroundColorFromContextAttributeName: @YES}];
		CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)str);
		float advance = CTLineGetTypographicBounds(line, NULL, NULL, NULL), W = ceilf(advance) + 4, H = ceil(px * 1.35), base = round(px);
		if (X + W > ATLAS_W - 2) { X = 2; Y += row + 2; row = 0; }
		CGContextSetTextPosition(_paper, X + 2, ATLAS_H - (Y + base)); CTLineDraw(line, _paper);
		_slots[i++] = (Slot){X, Y, W, H, advance, base}; X += W + 2; row = MAX(row, H);
		CFRelease(line); CFRelease(font);
	}
	[_atlas replaceRegion:MTLRegionMake2D(0, 0, ATLAS_W, ATLAS_H) mipmapLevel:0 withBytes:CGBitmapContextGetData(_paper) bytesPerRow:ATLAS_W];
}

- (void)draw:(id<MTLTexture>)target time:(double)time age:(double)age commands:(id<MTLCommandBuffer>)commands {
	NSUInteger W = target.width, H = target.height;
	if (_msaa.width != W || _msaa.height != H) {
		MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:target.pixelFormat width:W height:H mipmapped:NO];
		d.textureType = MTLTextureType2DMultisample; d.sampleCount = 4; d.usage = MTLTextureUsageRenderTarget;
		d.storageMode = [_device supportsFamily:MTLGPUFamilyApple1] ? MTLStorageModeMemoryless : MTLStorageModePrivate; // lives only inside the chip
		_msaa = [_device newTextureWithDescriptor:d]; d.pixelFormat = MTLPixelFormatDepth32Float; _depth = [_device newTextureWithDescriptor:d];
	}
	[_go callWithArguments:@[@(time), @(W), @(H), @(age)]];
	const float *info = [self bytes:@"INFO" length:NULL], *cap = [self bytes:@"CAP" length:NULL];
	NSUInteger bricks = info[0], glyphs = MIN((NSUInteger)info[1], MAX_GLYPHS); float ink[4] = {info[2], info[3], info[4], 1};
	float U[UNIFORMS]; memcpy(U, [self bytes:@"U32" length:NULL], sizeof U);

	MTLRenderPassDescriptor *p; id<MTLRenderCommandEncoder> e;
	for (int pass = 0; pass < 2; pass++) { // the shadow on the floor in a small picture, then the same smoothed
		p = [MTLRenderPassDescriptor new];
		p.colorAttachments[0].texture = pass ? _vis : _raw; p.colorAttachments[0].loadAction = MTLLoadActionDontCare; p.colorAttachments[0].storeAction = MTLStoreActionStore;
		e = [commands renderCommandEncoderWithDescriptor:p];
		[e setRenderPipelineState:pass ? _soften : _shadow]; [e setFragmentBytes:U length:sizeof U atIndex:0]; [e setFragmentTexture:pass ? _raw : _bg atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3]; [e endEncoding];
	}

	p = [MTLRenderPassDescriptor new];
	p.colorAttachments[0].texture = _msaa; p.colorAttachments[0].resolveTexture = target;
	p.colorAttachments[0].loadAction = MTLLoadActionDontCare; p.colorAttachments[0].storeAction = MTLStoreActionMultisampleResolve;
	p.depthAttachment.texture = _depth; p.depthAttachment.loadAction = MTLLoadActionClear; p.depthAttachment.clearDepth = 1; p.depthAttachment.storeAction = MTLStoreActionDontCare;
	e = [commands renderCommandEncoderWithDescriptor:p];
	[e setFrontFacingWinding:MTLWindingCounterClockwise]; [e setFragmentBytes:U length:sizeof U atIndex:0]; [e setFragmentTexture:_bg atIndex:0]; [e setFragmentTexture:_vis atIndex:1];
	if (bricks) {
		[e setRenderPipelineState:_brick]; [e setDepthStencilState:_nearer]; [e setCullMode:MTLCullModeBack];
		[e setVertexBytes:U length:sizeof U atIndex:0]; [e setVertexBuffer:_corners offset:0 atIndex:1];
		[e drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:_indexCount indexType:MTLIndexTypeUInt16 indexBuffer:_index indexBufferOffset:0 instanceCount:bricks];
	}
	[e setCullMode:MTLCullModeNone]; [e setRenderPipelineState:_room]; [e setDepthStencilState:_behind];
	[e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
	float s = MAX(W / 1920.0, MIN(W / 470.0, H / 1000.0)); s = roundf(s * 100) / 100; [self lettersAt:s];
	if (glyphs) {
		Glyph g[MAX_GLYPHS];
		for (NSUInteger i = 0; i < glyphs; i++) {
			const float *c = cap + 5 * i; const Slot *k = &_slots[MIN((int)c[0], 63)];
			float x = c[1] * s - 2, y = c[2] * s; if (c[4] > 0) x += (c[4] * s - k->advance) / 2;
			g[i] = (Glyph){{x / W * 2 - 1, (y + k->base) / H * 2 - 1, (x + k->w) / W * 2 - 1, (y + k->base - k->h) / H * 2 - 1},
						   {k->x / ATLAS_W, k->y / ATLAS_H, (k->x + k->w) / ATLAS_W, (k->y + k->h) / ATLAS_H}, c[3]};
		}
		[e setRenderPipelineState:_text]; [e setDepthStencilState:_always]; [e setVertexBytes:g length:glyphs * sizeof(Glyph) atIndex:1]; [e setFragmentTexture:_atlas atIndex:0]; [e setFragmentBytes:ink length:sizeof ink atIndex:0];
		[e drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:glyphs];
	}
	[e endEncoding];
}
@end
