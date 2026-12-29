#import "FMSPreferences.h"
#import "FMSHistory.h"
#import <sys/stat.h>

static NSString *FMSSettingsPath(void) {
    return [FMSHistoryPath().stringByDeletingLastPathComponent stringByAppendingPathComponent:@"settings.plist"];
}

static NSDictionary *FMSDefaults(void) {
    return @{@"LiveAlerts": @YES, @"DeviceAlerts": @YES,
             @"HideNames": @NO, @"Disguise": @"", @"Cooldown": @300, @"SaveLocation": @YES, @"BigHeads": @YES, @"MutedPeople": @{}};
}

static NSMutableDictionary *FMSValidSettings(NSDictionary *found) {
    NSMutableDictionary *settings = [NSMutableDictionary dictionary];
    for (NSString *key in FMSDefaults()) {
        for (Class kind in @[NSNumber.class, NSString.class, NSDictionary.class]) {
            if ([FMSDefaults()[key] isKindOfClass:kind] && [found[key] isKindOfClass:kind]) settings[key] = found[key];
        }
    }
    return settings;
}

static BOOL FMSWriteSettings(NSDictionary *settings) {
    NSString *path = FMSSettingsPath();
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:settings format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];
    BOOL saved = [data writeToFile:path options:NSDataWritingAtomic error:NULL];
    if (saved) chmod(path.fileSystemRepresentation, 0600);
    return saved;
}

@implementation FMSPreferences {
    NSDictionary *_values;
}

+ (instancetype)current {
    NSMutableDictionary *values = [FMSDefaults() mutableCopy];
    [values addEntriesFromDictionary:FMSValidSettings([NSDictionary dictionaryWithContentsOfFile:FMSSettingsPath()])];
    FMSPreferences *preferences = [self new];
    preferences->_values = [values copy];
    return preferences;
}

static BOOL FMSEditSettings(BOOL (^edit)(NSMutableDictionary *settings)) {
    return FMSWithLock(FMSSettingsPath(), ^BOOL {
        NSMutableDictionary *settings = FMSValidSettings([NSDictionary dictionaryWithContentsOfFile:FMSSettingsPath()]);
        return edit(settings) && FMSWriteSettings(settings);
    });
}

+ (BOOL)setValue:(id)value forKeyName:(NSString *)key {
    if (!value || !FMSDefaults()[key]) return NO;
    return FMSEditSettings(^BOOL(NSMutableDictionary *settings) { settings[key] = value; return YES; });
}

- (id)valueForKeyName:(NSString *)key { return _values[key]; }
- (BOOL)hideNames { return [_values[@"HideNames"] boolValue]; }
- (NSString *)disguise { return _values[@"Disguise"]; }
- (BOOL)saveLocation { return [_values[@"SaveLocation"] boolValue]; }
- (BOOL)bigHeads { return [_values[@"BigHeads"] boolValue]; }
- (NSTimeInterval)cooldown { return MAX(60, MIN(86400, [_values[@"Cooldown"] doubleValue])); }

- (NSDictionary *)mutedPeople { return _values[@"MutedPeople"]; }
- (BOOL)hasMuted:(NSArray<NSString *> *)person {
    for (NSString *who in person) if (self.mutedPeople[who]) return YES;
    return NO;
}
+ (BOOL)setMuted:(BOOL)muted people:(NSArray<NSString *> *)person serverID:(NSString *)serverID {
    return FMSEditSettings(^BOOL(NSMutableDictionary *settings) {
        NSMutableDictionary *all = [settings[@"MutedPeople"] mutableCopy] ?: [NSMutableDictionary dictionary];
        for (NSString *who in person) {
            if (!muted && all[who]) [all removeObjectsForKeys:[all allKeysForObject:all[who]]];
            if (muted) all[who] = serverID;
        }
        settings[@"MutedPeople"] = all;
        return YES;
    });
}

+ (BOOL)addServerID:(NSString *)serverID toMuted:(NSArray<NSString *> *)person {
    return FMSEditSettings(^BOOL(NSMutableDictionary *settings) {
        NSMutableDictionary *all = [settings[@"MutedPeople"] mutableCopy];
        if (all[serverID]) return NO;
        for (NSString *who in person) if (all[who]) all[who] = all[serverID] = serverID;
        settings[@"MutedPeople"] = all;
        return all[serverID] != nil;
    });
}

@end
