// Tests only: pins French and the France region in the test process, whatever the language of the Mac or the
// simulator. The tests check French texts; without this setting, an English Mac would read the catalogs in English.
// The catalog language does not obey preferences set after the process has started (it is read when the test tool
// starts, before the tests load): a string lookup with no imposed language is therefore redirected to French, or to the
// language set for the current thread (`PulseLocalePinSetThreadLanguage`).
#import "PulseLocalePin.h"
#import <objc/runtime.h>

static NSString *const PulseLocalePinThreadKey = @"PulseLocalePin.language";
static IMP originalLookup;
static IMP originalPreferred;

void PulseLocalePinSetThreadLanguage(NSString *language) {
    NSMutableDictionary *dictionary = NSThread.currentThread.threadDictionary;
    if (language) {
        dictionary[PulseLocalePinThreadKey] = language;
    } else {
        [dictionary removeObjectForKey:PulseLocalePinThreadKey];
    }
}

static NSString *PulseLocalePinLanguage(void) {
    return NSThread.currentThread.threadDictionary[PulseLocalePinThreadKey] ?: @"fr";
}

typedef NSString *(*LookupFunction)(id, SEL, NSString *, NSString *, NSString *, NSArray *);

static NSString *PulseLocalePinLookup(NSBundle *bundle, SEL selector, NSString *key, NSString *value, NSString *table,
                                      NSArray *localizations) {
    NSString *language = PulseLocalePinLanguage();
    if (localizations == nil && [bundle.localizations containsObject:language]) {
        localizations = @[ language ];
    }
    return ((LookupFunction)originalLookup)(bundle, selector, key, value, table, localizations);
}

typedef NSArray *(*PreferredFunction)(id, SEL);

// The main bundle answers with the pinned language even when it carries no such localization. On a simulator the package
// tests run inside Apple's `xctest` tool, whose only declared localization is English: without this, the app's locale would
// follow the tool and read English while the catalogs stay French (#97).
static NSArray *PulseLocalePinPreferred(NSBundle *bundle, SEL selector) {
    NSString *language = PulseLocalePinLanguage();
    if (bundle == NSBundle.mainBundle || [bundle.localizations containsObject:language]) {
        return @[ language ];
    }
    return ((PreferredFunction)originalPreferred)(bundle, selector);
}

__attribute__((constructor)) static void PulseLocalePinInstall(void) {
    [NSUserDefaults.standardUserDefaults setVolatileDomain:@{ @"AppleLanguages" : @[ @"fr-FR" ], @"AppleLocale" : @"fr_FR" }
                                                   forName:NSArgumentDomain];
    Method lookup = class_getInstanceMethod(NSBundle.class, NSSelectorFromString(@"_localizedStringForKey:value:table:localizations:"));
    if (lookup) {
        originalLookup = method_setImplementation(lookup, (IMP)PulseLocalePinLookup);
    }
    Method preferred = class_getInstanceMethod(NSBundle.class, @selector(preferredLocalizations));
    originalPreferred = method_setImplementation(preferred, (IMP)PulseLocalePinPreferred);
}
