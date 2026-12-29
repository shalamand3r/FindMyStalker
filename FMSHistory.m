#import "FMSHistory.h"
#import <Contacts/Contacts.h>
#import <fcntl.h>
#import <math.h>
#import <sys/file.h>
#import <sys/stat.h>
#import <unistd.h>

NSString *const FMSUnknownPerson = @"someone";
const NSTimeInterval FMSLookGap = 5 * 60;
static const NSUInteger FMSHistoryLimit = 1000;

NSString *FMSHistoryPath(void) {
    return @"/var/jb/var/mobile/Library/FindMyStalker/history.plist";
}

static NSString *FMSFoundPath(NSString *name) {
    return [FMSHistoryPath().stringByDeletingLastPathComponent stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"plist"]];
}

BOOL FMSSaveFound(NSString *name, NSArray *found) {
    NSString *path = FMSFoundPath(name);
    return FMSWithLock(path, ^BOOL {
        NSData *data = [NSPropertyListSerialization dataWithPropertyList:found format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
        BOOL saved = [data writeToFile:path options:NSDataWritingAtomic error:NULL];
        if (saved) chmod(path.fileSystemRepresentation, 0600);
        return saved;
    });
}

NSArray<NSDictionary *> *FMSReadFound(NSString *name) {
    NSMutableArray *found = [NSMutableArray array];
    for (NSDictionary *one in [NSArray arrayWithContentsOfFile:FMSFoundPath(name)]) {
        if ([one isKindOfClass:NSDictionary.class] && [one[@"id"] isKindOfClass:NSString.class] && [one[@"name"] isKindOfClass:NSString.class]) [found addObject:one];
    }
    return found;
}

static BOOL FMSIsNumber(id value) { return [value isKindOfClass:NSNumber.class] && isfinite([value doubleValue]); }

NSArray<NSDictionary *> *FMSReadHistory(NSString *path) {
    NSMutableArray *looks = [NSMutableArray array];
    for (NSDictionary *look in [NSArray arrayWithContentsOfFile:path]) {
        if (![look isKindOfClass:NSDictionary.class] || !FMSIsNumber(look[@"startedAt"]) || !FMSIsNumber(look[@"lastAt"])) continue;
        BOOL named = YES;
        for (NSString *key in @[@"id", @"who", @"name", @"kind"]) named = named && [look[key] isKindOfClass:NSString.class];
        if (named && [@[@"live", @"device"] containsObject:look[@"kind"]]) [looks addObject:look];
        if (looks.count == FMSHistoryLimit) break;
    }
    return looks;
}

BOOL FMSWithLock(NSString *path, BOOL (^work)(void)) {
    NSString *directory = path.stringByDeletingLastPathComponent;
    [NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions: @0700} error:NULL];
    int lock = open([path stringByAppendingString:@".lock"].fileSystemRepresentation, O_CREAT | O_RDWR | O_CLOEXEC, 0600);
    if (lock < 0) return NO;
    @try {
        return flock(lock, LOCK_EX) == 0 && work();
    } @finally {
        close(lock); // lets go of it too
    }
}

static BOOL FMSEditHistory(NSString *path, BOOL (^edit)(NSMutableArray<NSDictionary *> *history)) {
    return FMSWithLock(path, ^BOOL {
        NSMutableArray *history = [FMSReadHistory(path) mutableCopy];
        if (!edit(history)) return NO;
        NSData *data = [NSPropertyListSerialization dataWithPropertyList:history format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
        BOOL saved = [data writeToFile:path options:NSDataWritingAtomic error:NULL];
        if (saved) chmod(path.fileSystemRepresentation, 0600);
        return saved;
    });
}

static NSUInteger FMSIndexOfLook(NSArray<NSDictionary *> *history, NSString *lookID) {
    return [history indexOfObjectPassingTest:^BOOL(NSDictionary *look, __unused NSUInteger index, __unused BOOL *stop) { return [look[@"id"] isEqual:lookID]; }];
}

BOOL FMSAddLook(NSString *path, NSDictionary *look) {
    return FMSEditHistory(path, ^BOOL(NSMutableArray<NSDictionary *> *history) {
        [history insertObject:look atIndex:0];
        if (history.count > FMSHistoryLimit) [history removeLastObject];
        return YES;
    });
}

BOOL FMSUpdateLook(NSString *path, NSString *lookID, NSDictionary *changes) {
    return FMSEditHistory(path, ^BOOL(NSMutableArray<NSDictionary *> *history) {
        NSUInteger index = FMSIndexOfLook(history, lookID);
        if (index == NSNotFound) return NO; // removed meanwhile
        NSMutableDictionary *look = [history[index] mutableCopy];
        [look addEntriesFromDictionary:changes];
        history[index] = look;
        return YES;
    });
}

BOOL FMSRemoveLook(NSString *path, NSString *lookID) {
    return FMSEditHistory(path, ^BOOL(NSMutableArray<NSDictionary *> *history) {
        NSUInteger index = FMSIndexOfLook(history, lookID);
        if (index == NSNotFound) return NO;
        [history removeObjectAtIndex:index];
        return YES;
    });
}

BOOL FMSClearHistory(NSString *path) {
    return FMSEditHistory(path, ^BOOL(NSMutableArray *history) { [history removeAllObjects]; return YES; });
}

BOOL FMSForgetPlaces(NSString *path) {
    return FMSEditHistory(path, ^BOOL(NSMutableArray<NSDictionary *> *history) {
        for (NSUInteger i = 0; i < history.count; i++) {
            NSMutableDictionary *look = [history[i] mutableCopy];
            [look removeObjectsForKeys:@[@"latitude", @"longitude", @"accuracy", @"placeName", @"placeAddress"]];
            history[i] = look;
        }
        return YES;
    });
}

BOOL FMSAddServerIDs(NSString *path, NSDictionary<NSString *, NSString *> *serverIDs) {
    return FMSEditHistory(path, ^BOOL(NSMutableArray<NSDictionary *> *history) {
        BOOL changed = NO;
        for (NSUInteger i = 0; i < history.count; i++) {
            NSString *handle = [history[i][@"handle"] isKindOfClass:NSString.class] ? [history[i][@"handle"] lowercaseString] : nil;
            NSString *serverID = handle ? serverIDs[handle] : nil;
            if (!serverID || history[i][@"serverId"]) continue;
            NSMutableDictionary *look = [history[i] mutableCopy];
            look[@"serverId"] = serverID;
            history[i] = look;
            changed = YES;
        }
        return changed;
    });
}

BOOL FMSLookPlace(NSDictionary *look, double *latitude, double *longitude) {
    if (!FMSIsNumber(look[@"latitude"]) || !FMSIsNumber(look[@"longitude"])) return NO;
    double lat = [look[@"latitude"] doubleValue], lon = [look[@"longitude"] doubleValue];
    if (fabs(lat) > 90 || fabs(lon) > 180 || (lat == 0 && lon == 0)) return NO;
    if (latitude) *latitude = lat;
    if (longitude) *longitude = lon;
    return YES;
}

NSTimeInterval FMSLookDuration(NSDictionary *look) {
    double started = [look[@"startedAt"] doubleValue], last = [look[@"lastAt"] doubleValue], ended = FMSIsNumber(look[@"endedAt"]) ? [look[@"endedAt"] doubleValue] : 0;
    if (ended >= last && ended - last <= FMSLookGap) return MAX(0, ended - started);
    return last - started >= 30 ? last - started : 0;
}

BOOL FMSLookIsOpen(NSDictionary *look) {
    double last = [look[@"lastAt"] doubleValue], ended = FMSIsNumber(look[@"endedAt"]) ? [look[@"endedAt"] doubleValue] : 0;
    double quiet = NSDate.date.timeIntervalSince1970 - last;
    return ended < last && quiet > -60 && quiet < FMSLookGap;
}

NSString *FMSHandleText(NSString *handle) {
    CNPhoneNumber *number = [handle hasPrefix:@"+"] ? [CNPhoneNumber phoneNumberWithStringValue:handle] : nil;
    SEL formatted = NSSelectorFromString(@"formattedInternationalStringValue");
    return ([number respondsToSelector:formatted] ? [number valueForKey:NSStringFromSelector(formatted)] : nil) ?: handle;
}

static BOOL FMSHasContact(NSDictionary *look) { return ![look[@"who"] hasPrefix:@"+"] && ![look[@"who"] containsString:@"@"]; }

NSArray<NSDictionary *> *FMSMergePeople(NSArray<NSDictionary *> *history) {
    NSMutableDictionary<NSString *, NSDictionary *> *newest = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSDictionary *> *people = [NSMutableDictionary dictionary]; // by server id if a look by them has another name than the address it came from
    for (NSDictionary *look in history) {
        NSString *serverID = [look[@"serverId"] isKindOfClass:NSString.class] ? look[@"serverId"] : nil, *handle = look[@"alsoFrom"] ?: look[@"handle"];
        if (!serverID || ![handle isKindOfClass:NSString.class]) continue;
        if ([look[@"name"] caseInsensitiveCompare:handle] == NSOrderedSame || [look[@"name"] isEqual:FMSHandleText(handle)]) continue;
        if (!people[serverID] || (FMSHasContact(look) && !FMSHasContact(people[serverID]))) people[serverID] = look;
    }
    NSMutableArray *merged = [NSMutableArray array];
    for (NSDictionary *look in history) {
        NSString *handle = [look[@"handle"] isKindOfClass:NSString.class] ? [look[@"handle"] lowercaseString] : nil;
        NSDictionary *known = ([look[@"serverId"] isKindOfClass:NSString.class] ? people[look[@"serverId"]] : nil) ?: (handle ? newest[handle] : nil);
        NSString *who = known[@"who"] ?: look[@"who"], *name = known[@"name"] ?: FMSHandleText(look[@"name"]);
        NSMutableDictionary *renamed = [look mutableCopy];
        renamed[@"who"] = who;
        renamed[@"name"] = name;
        if (handle && !newest[handle]) newest[handle] = renamed;
        [merged addObject:renamed];
    }
    return merged;
}
