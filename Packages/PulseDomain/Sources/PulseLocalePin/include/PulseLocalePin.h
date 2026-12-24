#import <Foundation/Foundation.h>

/// The catalog string language for the current thread, in place of the French pinned for tests; `nil` goes back to French.
void PulseLocalePinSetThreadLanguage(NSString *_Nullable language);
