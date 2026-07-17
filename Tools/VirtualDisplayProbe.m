#import <Foundation/Foundation.h>
#import "../MacHost/VirtualDisplayBridge.h"

int main(void) {
    @autoreleasepool {
        IPDVirtualDisplay *display = [IPDVirtualDisplay createWidth:1024 height:768];
        if (!display) {
            fprintf(stderr, "PROBE_FAILED\n");
            return 2;
        }
        printf("PROBE_OK displayID=%u\n", display.displayID);
        fflush(stdout);
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:10.0]];
        [display invalidate];
        return 0;
    }
}
