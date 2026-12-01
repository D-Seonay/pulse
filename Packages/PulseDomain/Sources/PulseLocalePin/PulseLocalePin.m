// Tests seulement : fixe le français et la région France dans le processus de test, quelle que soit la langue du Mac ou du
// simulateur. Les tests vérifient des textes français ; sans ce réglage, un Mac en anglais lirait les catalogues en anglais.
// La langue des catalogues n'obéit pas aux préférences posées une fois le processus lancé (elle est lue au démarrage de l'outil
// de test, avant le chargement des tests) : la recherche d'une chaîne sans langue imposée est donc redirigée vers le français,
// ou vers la langue posée pour le fil courant (`PulseLocalePinSetThreadLanguage`).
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

static NSArray *PulseLocalePinPreferred(NSBundle *bundle, SEL selector) {
    NSString *language = PulseLocalePinLanguage();
    if ([bundle.localizations containsObject:language]) {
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
