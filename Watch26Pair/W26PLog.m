#import "W26PLog.h"
#include <roothide.h>
#include <fcntl.h>
#include <pthread.h>
#include <sys/stat.h>
#include <unistd.h>

#define W26PLogMaxRecordChars 16000
#define W26PChunk 800

// Creates the directory (0777: root daemons and mobile processes share it, each writes its own <process>.log) and
// checks the sandbox really lets us open a file there (access() can say yes where open() is still refused).
static BOOL W26PDirectoryIsWritable(NSString *candidate) {
	if (![[NSFileManager defaultManager] createDirectoryAtPath:candidate withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions: @0777} error:NULL]) return NO;
	NSString *probe = [candidate stringByAppendingPathComponent:@".probe"];
	int fd = open(probe.fileSystemRepresentation, O_WRONLY | O_CREAT, 0644);
	if (fd < 0) return NO;
	close(fd);
	unlink(probe.fileSystemRepresentation);
	return YES;
}

// Every record goes to both places:
//   1. /var/mobile/tmp/Watch26Pair (real system path), when the sandbox allows it;
//   2. the first writable jbroot directory (Caches, then Library/Watch26Pair/Logs, then /var/tmp).
static NSArray<NSString *> *W26PWritableDirectories(void) {
	static NSArray<NSString *> *directories;
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		NSMutableArray *found = [NSMutableArray array];
		NSString *real = @"/var/mobile/tmp/Watch26Pair";
		if (W26PDirectoryIsWritable(real)) [found addObject:real];
		else NSLog(@"[Watch26Pair] [log] %@ not writable from this process", real);
		for (NSString *candidate in @[ jbroot(@"/var/mobile/Library/Caches/Watch26Pair"), jbroot(@"/var/mobile/Library/Watch26Pair/Logs"), jbroot(@"/var/tmp/Watch26Pair") ]) {
			// rootless: jbroot() of these paths can resolve to the real path itself; do not write twice.
			if ([found containsObject:candidate]) continue;
			if (W26PDirectoryIsWritable(candidate)) {
				[found addObject:candidate];
				break;
			}
		}
		directories = found;
		NSLog(@"[Watch26Pair] [log] writing log to %@", found.count ? [found componentsJoinedByString:@" + "] : @"(nowhere, log file disabled)");
	});
	return directories;
}

static void W26PLogFileAppend(NSString *tag, NSString *text) {
	static dispatch_queue_t queue;
	static dispatch_once_t once;
	dispatch_once(&once, ^{ queue = dispatch_queue_create("com.qn.watch26pair.log", DISPATCH_QUEUE_SERIAL); });
	static NSDateFormatter *formatter;
	static dispatch_once_t formatterOnce;
	dispatch_once(&formatterOnce, ^{
		formatter = [NSDateFormatter new];
		formatter.dateFormat = @"yyyy-MM-dd HH:mm:ss.SSS";
	});
	NSString *time = [formatter stringFromDate:[NSDate date]];
	NSProcessInfo *info = [NSProcessInfo processInfo];
	if (text.length > W26PLogMaxRecordChars) text = [[text substringToIndex:W26PLogMaxRecordChars] stringByAppendingString:@"…"];
	NSString *thread = [NSThread isMainThread] ? @"main" : [NSString stringWithFormat:@"%p", (void *)pthread_self()];
	NSString *record = [NSString stringWithFormat:@"%@ %@[%d] {%@} [%@] %@\n", time, info.processName, info.processIdentifier, thread, tag, text];
	NSString *process = info.processName;
	dispatch_async(queue, ^{
		NSData *data = [record dataUsingEncoding:NSUTF8StringEncoding];
		for (NSString *directory in W26PWritableDirectories()) {
			NSString *path = [directory stringByAppendingPathComponent:[process stringByAppendingString:@".log"]];
			struct stat st;
			if (stat(path.fileSystemRepresentation, &st) == 0 && st.st_size >= W26PLogFileMaxBytes)
				rename(path.fileSystemRepresentation, [path stringByAppendingString:@".1"].fileSystemRepresentation);
			int fd = open(path.fileSystemRepresentation, O_WRONLY | O_APPEND | O_CREAT, 0644);
			if (fd < 0) continue;
			write(fd, data.bytes, data.length);
			close(fd);
		}
	});
}

void W26PLogWrite(NSString *tag, NSString *text) {
	// Split so unified logging does not truncate long lines.
	NSUInteger len = text.length, parts = MAX(1, (len + W26PChunk - 1) / W26PChunk);
	for (NSUInteger i = 0; i < parts; i++) {
		NSRange r = NSMakeRange(i * W26PChunk, MIN(W26PChunk, len - i * W26PChunk));
		NSLog(@"[Watch26Pair] [%@] (%lu/%lu) %@", tag, (unsigned long)i + 1, (unsigned long)parts, len ? [text substringWithRange:r] : @"");
	}
	W26PLogFileAppend(tag, text);
}

NSString *W26PHex(NSData *data) {
	if (!data) return @"(nil)";
	const uint8_t *bytes = data.bytes;
	NSMutableString *out = [NSMutableString stringWithCapacity:data.length * 3];
	for (NSUInteger i = 0; i < data.length; i++) [out appendFormat:i ? @" %02x" : @"%02x", bytes[i]];
	return [NSString stringWithFormat:@"<%lu: %@>", (unsigned long)data.length, out];
}
