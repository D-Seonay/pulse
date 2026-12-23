#import <Foundation/Foundation.h>

/// The language of catalog strings for the current thread, instead of the French pinned for tests; `nil` goes back to French.
void PulseLocalePinSetThreadLanguage(NSString *_Nullable language);
