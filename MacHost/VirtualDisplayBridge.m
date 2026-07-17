#import "VirtualDisplayBridge.h"
#import <arpa/inet.h>
#import <sys/socket.h>
#import <sys/un.h>
#import <unistd.h>

@implementation IPDVirtualDisplay {
    CGVirtualDisplay *_display;
}

+ (nullable instancetype)createWidth:(NSUInteger)width height:(NSUInteger)height {
    if (!NSClassFromString(@"CGVirtualDisplay") ||
        !NSClassFromString(@"CGVirtualDisplayDescriptor") ||
        !NSClassFromString(@"CGVirtualDisplayMode")) {
        NSLog(@"iPadDisplay: CGVirtualDisplay runtime classes are unavailable");
        return nil;
    }

    CGVirtualDisplayDescriptor *descriptor = [[CGVirtualDisplayDescriptor alloc] init];
    descriptor.name = @"iPad Air";
    descriptor.vendorID = 0x1234;
    descriptor.productID = 0x1474;
    descriptor.serialNumber = arc4random_uniform(UINT32_MAX - 1) + 1;
    descriptor.sizeInMillimeters = CGSizeMake(198, 149);
    descriptor.maxPixelsWide = 8192;
    descriptor.maxPixelsHigh = 8192;
    descriptor.dispatchQueue = dispatch_get_main_queue();
    descriptor.terminationHandler = ^{};

    CGVirtualDisplay *display = nil;
    @try {
        display = [[CGVirtualDisplay alloc] initWithDescriptor:descriptor];
    } @catch (NSException *exception) {
        NSLog(@"iPadDisplay: virtual display exception: %@", exception.reason);
        return nil;
    }
    if (!display || display.displayID == 0) {
        NSLog(@"iPadDisplay: CGVirtualDisplay returned no display ID");
        return nil;
    }

    CGVirtualDisplayMode *mode = [[CGVirtualDisplayMode alloc]
        initWithWidth:width height:height refreshRate:60.0];
    CGVirtualDisplaySettings *settings = [[CGVirtualDisplaySettings alloc] init];
    settings.modes = @[mode];
    settings.hiDPI = 1;
    if (![display applySettings:settings]) {
        NSLog(@"iPadDisplay: applySettings failed for display %u", display.displayID);
        return nil;
    }
    NSLog(@"iPadDisplay: created virtual display %u", display.displayID);

    IPDVirtualDisplay *wrapper = [[IPDVirtualDisplay alloc] init];
    wrapper->_display = display;
    return wrapper;
}

- (CGDirectDisplayID)displayID { return _display ? _display.displayID : 0; }
- (void)invalidate { _display = nil; }
@end

typedef struct __attribute__((packed)) {
    uint32_t length;
    uint32_t version;
    uint32_t message;
    uint32_t tag;
} USBMuxHeader;

static BOOL writeAll(int fd, const void *bytes, size_t length) {
    const uint8_t *cursor = bytes;
    while (length > 0) {
        ssize_t n = write(fd, cursor, length);
        if (n <= 0) return NO;
        cursor += n;
        length -= (size_t)n;
    }
    return YES;
}

static BOOL readAll(int fd, void *bytes, size_t length) {
    uint8_t *cursor = bytes;
    while (length > 0) {
        ssize_t n = read(fd, cursor, length);
        if (n <= 0) return NO;
        cursor += n;
        length -= (size_t)n;
    }
    return YES;
}

static NSDictionary *sendPlist(int fd, NSDictionary *plist, uint32_t tag) {
    NSError *error = nil;
    NSData *payload = [NSPropertyListSerialization dataWithPropertyList:plist
        format:NSPropertyListXMLFormat_v1_0 options:0 error:&error];
    if (!payload || error) return nil;

    USBMuxHeader header = {
        .length = (uint32_t)(sizeof(USBMuxHeader) + payload.length),
        .version = 1,
        .message = 8,
        .tag = tag
    };
    if (!writeAll(fd, &header, sizeof(header)) ||
        !writeAll(fd, payload.bytes, payload.length)) return nil;

    USBMuxHeader response;
    if (!readAll(fd, &response, sizeof(response)) ||
        response.length < sizeof(response) || response.length > 1024 * 1024) return nil;
    NSMutableData *responseData = [NSMutableData dataWithLength:response.length - sizeof(response)];
    if (!readAll(fd, responseData.mutableBytes, responseData.length)) return nil;
    id object = [NSPropertyListSerialization propertyListWithData:responseData
        options:NSPropertyListImmutable format:nil error:nil];
    return [object isKindOfClass:[NSDictionary class]] ? object : nil;
}

static void setError(char *buffer, size_t length, NSString *message) {
    if (!buffer || length == 0) return;
    snprintf(buffer, length, "%s", message.UTF8String ?: "unknown error");
}

int IPDUSBMuxConnect(uint16_t port, char *errorBuffer, size_t errorBufferLength) {
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) { setError(errorBuffer, errorBufferLength, @"No se pudo abrir usbmuxd"); return -1; }

    struct sockaddr_un address = {0};
    address.sun_family = AF_UNIX;
    strlcpy(address.sun_path, "/var/run/usbmuxd", sizeof(address.sun_path));
    if (connect(fd, (struct sockaddr *)&address, sizeof(address)) != 0) {
        close(fd); setError(errorBuffer, errorBufferLength, @"usbmuxd no está disponible"); return -1;
    }

    NSDictionary *base = @{
        @"BundleID": @"com.pedroaqs.ipaddisplay.host",
        @"ClientVersionString": @"iPadDisplay 0.1",
        @"ProgName": @"iPadDisplay",
        @"kLibUSBMuxVersion": @3
    };
    NSMutableDictionary *listRequest = [base mutableCopy];
    listRequest[@"MessageType"] = @"ListDevices";
    NSDictionary *listResponse = sendPlist(fd, listRequest, 1);
    NSArray *devices = listResponse[@"DeviceList"];
    NSDictionary *selected = nil;
    for (NSDictionary *candidate in devices) {
        NSDictionary *properties = candidate[@"Properties"];
        if ([properties[@"ConnectionType"] isEqual:@"USB"]) { selected = candidate; break; }
    }
    if (!selected) {
        close(fd); setError(errorBuffer, errorBufferLength, @"No hay un iPad conectado y confiable por USB"); return -1;
    }

    NSMutableDictionary *connectRequest = [base mutableCopy];
    connectRequest[@"MessageType"] = @"Connect";
    connectRequest[@"DeviceID"] = selected[@"DeviceID"];
    connectRequest[@"PortNumber"] = @(htons(port));
    NSDictionary *connectResponse = sendPlist(fd, connectRequest, 2);
    if ([connectResponse[@"Number"] integerValue] != 0) {
        close(fd); setError(errorBuffer, errorBufferLength, @"La app del iPad aún no está escuchando"); return -1;
    }
    int one = 1;
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
    return fd;
}
