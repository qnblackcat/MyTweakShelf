// File logger (tmp/FMI.log inside the Find My app's data container).
// Debug builds only (FMI_DEBUG); in release builds the calls compile to nothing.

#import <Foundation/Foundation.h>

#ifdef FMI_DEBUG
void FMILogInit(void);
void FMILog(NSString *fmt, ...) NS_FORMAT_FUNCTION(1, 2);
#else
#define FMILogInit() ((void)0)
#define FMILog(...) ((void)0)
#endif
