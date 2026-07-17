#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

// Undocumented CoreGraphics classes. The declarations are adapted from the
// GPL-3.0 SimpleDisplay project. They are resolved by the Objective-C runtime.
@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(NSUInteger)width height:(NSUInteger)height refreshRate:(double)refreshRate;
@end

@interface CGVirtualDisplaySettings : NSObject
@property(nonatomic, strong) NSArray<CGVirtualDisplayMode *> *modes;
@property(nonatomic) NSUInteger hiDPI;
@property(nonatomic) NSUInteger rotation;
@end

@interface CGVirtualDisplayDescriptor : NSObject
@property(nonatomic, copy) NSString *name;
@property(nonatomic) uint32_t vendorID;
@property(nonatomic) uint32_t productID;
@property(nonatomic) uint32_t serialNumber;
@property(nonatomic) CGSize sizeInMillimeters;
@property(nonatomic) NSUInteger maxPixelsWide;
@property(nonatomic) NSUInteger maxPixelsHigh;
@property(nonatomic, strong) dispatch_queue_t dispatchQueue;
@property(nonatomic, copy, nullable) void (^terminationHandler)(void);
@end

@interface CGVirtualDisplay : NSObject
- (nullable instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
@property(nonatomic, readonly) CGDirectDisplayID displayID;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end

@interface IPDVirtualDisplay : NSObject
+ (nullable instancetype)createWidth:(NSUInteger)width height:(NSUInteger)height;
@property(nonatomic, readonly) CGDirectDisplayID displayID;
- (void)invalidate;
@end

FOUNDATION_EXPORT int IPDUSBMuxConnect(uint16_t port, char *errorBuffer, size_t errorBufferLength);

NS_ASSUME_NONNULL_END
