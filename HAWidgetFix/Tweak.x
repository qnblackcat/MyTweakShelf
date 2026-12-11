// Home Assistant's widget reads `Current` (a swift-dependencies @Dependency, which binds a TaskLocal)
// directly inside a withTaskGroup body when fetching entity states times out
// (WidgetTimelineProviderSupport.fetchStates). The Swift runtime aborts on that.
//
// TaskLocal.withValue has the check inlined: it calls this reporter and then carries on if it returns.
// The binding here is synchronous and spawns no child task, so skipping the abort is safe.
// This silences the check for the whole process, so the filter must stay limited to the widget.

#import <Foundation/Foundation.h>

#ifdef HAWF_DEBUG
static void HAWFLog(NSString *message) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"HASSWidgetFix.log"];
    NSString *line = [NSString stringWithFormat:@"%@ [%d] %@\n", [NSDate date], getpid(), message];
    NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!handle) {
        [line writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
        return;
    }
    [handle seekToEndOfFile];
    [handle writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
    [handle closeFile];
}
#else
#define HAWFLog(...)
#endif

%hookf(void, reportIllegalBinding, const unsigned char *file, uintptr_t fileLength, bool fileIsASCII, uintptr_t line) {
    HAWFLog(([NSString stringWithFormat:@"suppressed task-local abort at %.*s:%lu",
              (int)fileLength, file, (unsigned long)line]));
}

%ctor {
    MSImageRef image = MSGetImageByName("/usr/lib/swift/libswift_Concurrency.dylib");
    void *symbol = image ? MSFindSymbol(image, "_swift_task_reportIllegalTaskLocalBindingWithinWithTaskGroup") : NULL;
    HAWFLog(([NSString stringWithFormat:@"loaded, image=%p symbol=%p", image, symbol]));
    if (symbol) {
        %init(reportIllegalBinding = symbol);
    }
}
