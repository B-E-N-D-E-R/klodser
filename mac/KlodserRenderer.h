#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

// Draws the falling bricks at any moment into any Metal texture. Used by the screensaver and by the check program.
@interface KlodserRenderer : NSObject
@property (class, readonly) NSArray<NSString *> *colours; // black, red, yellow, blue, green, white, multicolour
@property (nonatomic, copy) NSString *colour;
@property (readonly) double length;   // seconds from one build to the next
- (instancetype)initWithDevice:(id<MTLDevice>)device resources:(NSURL *)folder error:(NSError **)error;
- (void)draw:(id<MTLTexture>)target time:(double)time age:(double)age commands:(id<MTLCommandBuffer>)commands; // age: seconds since the picture came on
@end
