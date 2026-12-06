// Only compiled when FMI_DEBUG=1 (see Makefile).

#import "Log.h"

static NSString *gLogPath;
static dispatch_queue_t gLogQueue;

void FMILogInit(void) {
    gLogQueue = dispatch_queue_create("com.qn.findmyinspector.log", DISPATCH_QUEUE_SERIAL);
    gLogPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"FMI.log"];
}

void FMILog(NSString *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSDate *now = [NSDate date];
    dispatch_async(gLogQueue, ^{
        static NSDateFormatter *tsFormatter;
        if (!tsFormatter) {
            tsFormatter = [NSDateFormatter new];
            tsFormatter.dateFormat = @"yyyy-MM-dd HH:mm:ss.SSS";
        }
        NSString *line = [NSString stringWithFormat:@"%@ %@\n", [tsFormatter stringFromDate:now], msg];
        NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:gLogPath];
        if (!fh) {
            [[NSFileManager defaultManager] createFileAtPath:gLogPath contents:nil attributes:nil];
            fh = [NSFileHandle fileHandleForWritingAtPath:gLogPath];
        }
        [fh seekToEndOfFile];
        [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
        [fh closeFile];
    });
}
