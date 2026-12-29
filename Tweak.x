
#import <Foundation/Foundation.h>
#import <Contacts/Contacts.h>
#import <CoreLocation/CoreLocation.h>
#import <UserNotifications/UserNotifications.h>
#import <dispatch/dispatch.h>
#import <dlfcn.h>
#import <notify.h>
#import <objc/runtime.h>
#import <os/log.h>
#import <stdlib.h>
#import <string.h>
#import "FMSHistory.h"
#import "FMSPreferences.h"

#define FMS_ID "com.shalamand3r.findmystalker"
#define FMSDisguiseText @"Tap to see more."

typedef NS_ENUM(NSInteger, FMSLook) {
    FMSLookLive,   // they have you open on the map
    FMSLookDevice, // they have one of your devices open on the map
};

@interface FMFHandle : NSObject
@property (nonatomic, readonly) NSString *identifier; // phone number or email
@property (nonatomic, readonly) NSString *serverId;
@end

@interface FMFDevice : NSObject
@property (nonatomic, readonly) NSString *deviceName;
@property (nonatomic, readonly) BOOL isThisDevice;
@property (nonatomic, readonly) BOOL isCompanionDevice; // a watch or the iphone it belongs to
@end

@interface FMFSession : NSObject
+ (instancetype)sharedInstance;
- (void)getHandlesFollowingMyLocation:(void (^)(NSSet<FMFHandle *> *handles, NSError *error))completion;
- (void)getActiveLocationSharingDevice:(void (^)(FMFDevice *device, NSError *error))completion;
- (void)isMyLocationEnabled:(void (^)(BOOL enabled, NSError *error))completion;
@end

@interface LSApplicationRecord : NSObject
+ (NSEnumerator<LSApplicationRecord *> *)enumeratorWithOptions:(uint64_t)options;
- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier allowPlaceholder:(BOOL)allowPlaceholder error:(NSError **)error;
@property (readonly) NSString *bundleIdentifier;
@property (readonly) NSString *localizedName;
@property (readonly) NSURL *URL;
@property (readonly) NSArray<NSString *> *appTags;
@property (readonly) NSDictionary *iconDictionary;
@end

@interface UNNotificationIcon : NSObject
+ (instancetype)iconForApplicationIdentifier:(NSString *)identifier;
@end

@interface UNMutableNotificationContent (FindMyStalker)
- (void)setIcon:(UNNotificationIcon *)icon;
@end

@interface IDSAccount : NSObject
@property (nonatomic, readonly) NSArray<NSString *> *aliasStrings;
@end

@interface SPSecureLocation : NSObject
@property (nonatomic, readonly) double latitude;
@property (nonatomic, readonly) double longitude;
@property (nonatomic, readonly) double horizontalAccuracy;
@end

@interface UNUserNotificationCenter (FindMyStalker)
- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier;
- (void)replaceContentForRequestWithIdentifier:(NSString *)identifier replacementContent:(UNNotificationContent *)content completionHandler:(void (^)(NSError *error))completion;
@end

extern id os_transaction_create(const char *description) NS_RETURNS_RETAINED;

@interface FMSViewer : NSObject
@property (nonatomic, copy) NSString *handle;
@property (nonatomic, copy) NSString *serverId; // what find my calls this person
@property (nonatomic) FMSLook look;
@property (atomic) BOOL wasAccepted;
@property (nonatomic) BOOL isPush; // apples server named them by server id
@property (nonatomic) BOOL waited;
@property (nonatomic) BOOL startsLook; // only set for an address that nobody is known to have
@property (nonatomic) BOOL wasOnlyOne; // only one person could see your location when the signal came
@property (nonatomic, strong) NSDate *date;  // when the signal came the report can be later
@property (nonatomic, strong) NSDate *ended;
@property (nonatomic, copy) NSString *lookID; // set once it is in the history
@end

@implementation FMSViewer
@end

@interface FMSSignal : NSObject
@property (nonatomic, strong) NSDate *date;
@property (nonatomic, copy) NSString *serverId;
@property (nonatomic, copy) NSString *address; // instead of a server id if nobody is known to have it
@property (nonatomic) BOOL startsLook;         // not more of a look that goes on already
@property (nonatomic) BOOL isPush;
@end

@implementation FMSSignal
@end

@interface FMSSitting : NSObject
@property (nonatomic, copy) NSString *lookID;
@property (nonatomic, strong) NSDate *lastSignal;
@property (nonatomic, strong) NSDate *lastAlert;
@end

@implementation FMSSitting
@end

@interface FMSAlert : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, strong) UNMutableNotificationContent *content;
@property (nonatomic, strong) NSDate *date;
@end

@implementation FMSAlert
@end

static os_log_t fms_log;
static dispatch_queue_t fms_queue; // serial owns everything below
static NSMutableDictionary<NSString *, FMSSitting *> *fms_sittings;
static NSDate *fms_last_live;
static NSDictionary<NSString *, NSString *> *fms_server_ids; // by lowercase handle for everyone who can see your location
static NSMutableDictionary<NSString *, NSString *> *fms_linked; // the same for other addresses of theirs which fmfd doesnt list
static NSMutableDictionary<NSString *, NSDate *> *fms_seen;     // when someone last looked from an address that nobody is known to have
static NSMutableArray<FMSSignal *> *fms_signals;                // the live ones of the last half minute
static NSMutableDictionary<NSString *, NSDate *> *fms_named;    // when a push last named each server id whatever it was for
static NSMutableArray<FMSViewer *> *fms_unlinked;                // lately from an address nobody is known to have with only one person who can see you
static BOOL fms_linked_old_looks;
static NSDictionary *fms_last_place;
static NSDate *fms_last_place_date;
static NSMutableDictionary<NSString *, NSDate *> *fms_unplaced; // look ids still waiting for a position
static NSMutableArray<FMSAlert *> *fms_unmapped;                // alerts waiting for the same

#pragma mark - Who

static NSString *fms_handle_from_ids_address(NSString *address) {
    if (![address isKindOfClass:NSString.class]) return nil;
    if ([address hasPrefix:@"token:"]) {
        NSRange slash = [address rangeOfString:@"/"];
        if (slash.location == NSNotFound) return nil;
        address = [address substringFromIndex:NSMaxRange(slash)];
    }
    for (NSString *scheme in @[@"mailto:", @"tel:"]) {
        if ([address hasPrefix:scheme]) address = [address substringFromIndex:scheme.length];
    }
    BOOL usable = [address containsString:@"@"] || [address hasPrefix:@"+"];
    return usable ? address : nil;
}

static CNContact *fms_contact(NSString *handle) {
    if (!handle.length) return nil;
    @try {
        NSPredicate *match = [handle containsString:@"@"]
            ? [CNContact predicateForContactsMatchingEmailAddress:handle]
            : [CNContact predicateForContactsMatchingPhoneNumber:[CNPhoneNumber phoneNumberWithStringValue:handle]];
        NSArray *keys = @[[CNContactFormatter descriptorForRequiredKeysForStyle:CNContactFormatterStyleFullName], CNContactGivenNameKey];
        return [[CNContactStore new] unifiedContactsMatchingPredicate:match keysToFetch:keys error:NULL].firstObject;
    } @catch (NSException *exception) {
        os_log_error(fms_log, "Contact lookup failed: %{public}@", exception.name);
        return nil;
    }
}

static FMFSession *fms_session(void) {
    dlopen("/System/Library/PrivateFrameworks/FMF.framework/FMF", RTLD_LAZY);
    return [objc_lookUpClass("FMFSession") sharedInstance];
}

static NSSet<FMFHandle *> *fms_followers(void) {
    FMFSession *session = fms_session();
    if (![session respondsToSelector:@selector(getHandlesFollowingMyLocation:)]) return nil;

    __block NSSet *followers = nil;
    dispatch_semaphore_t answered = dispatch_semaphore_create(0);
    [session getHandlesFollowingMyLocation:^(NSSet *handles, __unused NSError *error) {
        followers = handles;
        dispatch_semaphore_signal(answered);
    }];
    if (dispatch_semaphore_wait(answered, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC)) != 0) return nil;
    NSMutableDictionary *ids = [NSMutableDictionary dictionary];
    for (FMFHandle *follower in followers) if (follower.identifier.length && follower.serverId.length) ids[follower.identifier.lowercaseString] = follower.serverId;
    if (ids.count || (followers && !followers.count)) fms_server_ids = ids;
    return followers;
}

static NSString *fms_server_id(NSString *handle) {
    handle = handle.lowercaseString;
    if (!handle) return nil;
    if (!fms_server_ids[handle]) fms_followers();
    NSString *serverId = fms_server_ids[handle] ?: fms_linked[handle];
    if (serverId) return serverId;
    NSString *contact = fms_contact(handle).identifier;
    NSMutableSet *people = [NSMutableSet set]; // or a couple shares one
    for (NSString *known in contact ? fms_server_ids : nil) {
        if ([fms_contact(known).identifier isEqual:contact]) [people addObject:fms_server_ids[known]];
    }
    if (people.count == 1) fms_linked[handle] = people.anyObject;
    return fms_linked[handle];
}

static NSArray<NSString *> *fms_handles_of_person(NSString *handle) {
    NSString *person = fms_server_id(handle);
    if (!person) return nil;
    fms_followers(); // brings fms_server_ids up to date if fmfd is stuck the earlier answer stays
    NSArray<NSString *> *listed = [[fms_server_ids allKeysForObject:person] sortedArrayUsingSelector:@selector(compare:)];
    return [listed arrayByAddingObjectsFromArray:[[fms_linked allKeysForObject:person] sortedArrayUsingSelector:@selector(compare:)]];
}

#pragma mark - Alerts

static UNUserNotificationCenter *fms_center(void) {
    return [[UNUserNotificationCenter alloc] initWithBundleIdentifier:@"com.apple.findmy"];
}

static UNMutableNotificationContent *fms_content(NSString *title, NSString *body) {
    UNMutableNotificationContent *content = [UNMutableNotificationContent new];
    content.title = title;
    content.body = body;
    content.threadIdentifier = @FMS_ID;
    content.interruptionLevel = UNNotificationInterruptionLevelTimeSensitive;
    content.sound = UNNotificationSound.defaultSound; // the one find mys own alerts have
    return content;
}

static void fms_post(NSString *identifier, UNNotificationContent *content) {
    id transaction = os_transaction_create(FMS_ID ".alert");
    [fms_center() addNotificationRequest:[UNNotificationRequest requestWithIdentifier:identifier content:content trigger:nil]
                   withCompletionHandler:^(NSError *error) {
        if (error) {
            os_log_error(fms_log, "Alert rejected: %{public}@ %ld", error.domain, (long)error.code);
        } else {
            os_log(fms_log, "Alert posted");
        }
        (void)transaction;
    }];
}

#pragma mark - Disguise

static LSApplicationRecord *fms_app(NSString *identifier) { // nil when it isnt installed
    Class records = objc_lookUpClass("LSApplicationRecord");
    if (!identifier.length || ![records instancesRespondToSelector:@selector(initWithBundleIdentifier:allowPlaceholder:error:)]) return nil;
    return [[records alloc] initWithBundleIdentifier:identifier allowPlaceholder:NO error:NULL];
}

static void fms_disguise(UNMutableNotificationContent *content, NSString *identifier, NSString *app, NSString *name) {
    content.title = name;
    content.body = FMSDisguiseText;
    content.categoryIdentifier = @"FMS_DISGUISE";
    content.threadIdentifier = identifier; // a stack of them would say find my
    content.icon = [objc_lookUpClass("UNNotificationIcon") iconForApplicationIdentifier:app];
}

static BOOL fms_can_disguise(void) {
    return [objc_lookUpClass("UNNotificationIcon") respondsToSelector:@selector(iconForApplicationIdentifier:)] && [UNMutableNotificationContent instancesRespondToSelector:@selector(setIcon:)];
}

static void fms_post_disguised(NSString *identifier, UNNotificationContent *content) {
    id transaction = os_transaction_create(FMS_ID ".disguise");
    UNUserNotificationCenter *center = fms_center();
    [center getNotificationCategoriesWithCompletionHandler:^(NSSet<UNNotificationCategory *> *types) {
        BOOL known = [[types valueForKey:@"identifier"] containsObject:content.categoryIdentifier];
        if (types.count && !known) { // find mys own have to stay and it can forget ours
            UNNotificationCategory *type = [UNNotificationCategory categoryWithIdentifier:content.categoryIdentifier actions:@[] intentIdentifiers:@[] hiddenPreviewsBodyPlaceholder:FMSDisguiseText options:UNNotificationCategoryOptionHiddenPreviewsShowTitle];
            [center setNotificationCategories:[types setByAddingObject:type]];
        }
        fms_post(identifier, content);
        (void)transaction;
    }];
}

static void fms_post_as_chosen(NSString *identifier, UNMutableNotificationContent *content) {
    NSString *disguise = FMSPreferences.current.disguise, *name = fms_can_disguise() ? fms_app(disguise).localizedName : nil;
    if (!name.length) return fms_post(identifier, content);
    fms_disguise(content, identifier, disguise, name);
    fms_post_disguised(identifier, content);
}

static BOOL fms_is_name_for_people(NSString *name) {
    if ([name containsString:@" "]) return YES;
    for (NSString *part in @[@"Service", @"Launcher", @"Server", @"UI", @"Alert"]) if ([name hasSuffix:part]) return NO;
    return YES;
}

static void fms_find_apps(void) {
    NSString *chosen = FMSPreferences.current.disguise; // stays in the list whatever its name is
    Class records = objc_lookUpClass("LSApplicationRecord");
    NSMutableArray<NSDictionary *> *shown = [NSMutableArray array], *hidden = [NSMutableArray array];
    if (fms_can_disguise() && [records respondsToSelector:@selector(enumeratorWithOptions:)]) {
        for (LSApplicationRecord *app in [records enumeratorWithOptions:0]) {
            NSString *identifier = app.bundleIdentifier, *name = app.localizedName;
            if (![identifier hasPrefix:@"com.apple."] || [identifier isEqual:@"com.apple.findmy"] || !name.length || !app.iconDictionary.count) continue;
            BOOL isHidden = [app.appTags containsObject:@"hidden"] || [app.appTags containsObject:@"SBInternalAppTag"] || [app.URL.path containsString:@"/CoreServices/"];
            if (isHidden && !fms_is_name_for_people(name) && ![identifier isEqual:chosen]) continue;
            [(isHidden ? hidden : shown) addObject:@{@"id": identifier, @"name": name, @"hidden": @(isHidden)}];
        }
    }
    NSSortDescriptor *byName = [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES selector:@selector(localizedCaseInsensitiveCompare:)], *byIdentifier = [NSSortDescriptor sortDescriptorWithKey:@"id" ascending:YES];
    [shown sortUsingDescriptors:@[byName, byIdentifier]];
    [hidden sortUsingDescriptors:@[byName, byIdentifier]];
    NSMutableSet *names = [NSMutableSet setWithObject:@"find my"];
    NSMutableArray *apps = [NSMutableArray array];
    for (NSDictionary *app in [shown arrayByAddingObjectsFromArray:hidden]) { // parts of an app have its name too
        if ([names containsObject:[app[@"name"] lowercaseString]] && ![app[@"id"] isEqual:chosen]) continue;
        [names addObject:[app[@"name"] lowercaseString]];
        [apps addObject:app];
    }
    if (FMSSaveFound(@"apps", apps)) notify_post(FMSFound);
}

#pragma mark - The device that shares

static void fms_find_sharer(void) {
    FMFSession *session = fms_session();
    if (![session respondsToSelector:@selector(getActiveLocationSharingDevice:)]) return;
    id transaction = os_transaction_create(FMS_ID ".sharer");
    [session getActiveLocationSharingDevice:^(FMFDevice *device, NSError *error) {
        if (error) return (void)transaction;
        void (^save)(BOOL) = ^(BOOL elsewhere) {
            dispatch_async(fms_queue, ^{
                if (FMSSaveFound(@"sharer", elsewhere ? @[@{@"id": @"elsewhere", @"name": device.deviceName ?: @""}] : @[])) notify_post(FMSFound);
                (void)transaction;
            });
        };
        BOOL elsewhere = device && !device.isThisDevice && !device.isCompanionDevice;
        if (!elsewhere || ![session respondsToSelector:@selector(isMyLocationEnabled:)]) return save(elsewhere);
        [session isMyLocationEnabled:^(BOOL enabled, NSError *failure) { if (!failure) save(enabled); }]; // it still knows the device while sharing is off
    }];
}

#pragma mark - Looks

static NSDictionary *fms_link(FMSViewer *viewer) {
    if (!viewer.handle) return @{@"aps": @{}, @"url": @"findmy://me"};
    NSString *handle = viewer.handle;
    if (viewer.serverId && !fms_server_ids[handle.lowercaseString]) handle = [fms_server_ids allKeysForObject:viewer.serverId].firstObject ?: handle;
    NSString *friend = [viewer.serverId ?: handle stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLHostAllowedCharacterSet];
    NSMutableDictionary *link = [@{@"aps": @{}, @"url": [@"findmy://friend/" stringByAppendingString:friend ?: @""], @"friendHandle": handle} mutableCopy];
    link[@"friendServerId"] = viewer.serverId;
    return link;
}

static void fms_add_map(UNMutableNotificationContent *content, NSDictionary *place) {
    CLLocationCoordinate2D spot;
    if (!FMSLookPlace(place, &spot.latitude, &spot.longitude)) return;
    CLLocationAccuracy accuracy = MAX(50, MIN(150, [place[@"accuracy"] doubleValue]));
    CLLocation *location = [[CLLocation alloc] initWithCoordinate:spot altitude:0 horizontalAccuracy:accuracy verticalAccuracy:-1 timestamp:NSDate.date];
    NSData *archive = [NSKeyedArchiver archivedDataWithRootObject:location requiringSecureCoding:YES error:NULL];
    if (!archive) return;
    NSMutableDictionary *info = [content.userInfo mutableCopy];
    info[@"fenceLocation"] = archive;
    content.userInfo = info;
    content.categoryIdentifier = @"GEOFENCE_TRIGGER";
}

static void fms_map_alerts(NSDictionary *place) {
    for (FMSAlert *alert in fms_unmapped) {
        if ([NSDate.date timeIntervalSinceDate:alert.date] > 120) continue;
        fms_add_map(alert.content, place);
        UNUserNotificationCenter *center = fms_center();
        if (![center respondsToSelector:@selector(replaceContentForRequestWithIdentifier:replacementContent:completionHandler:)]) break;
        id transaction = os_transaction_create(FMS_ID ".map");
        [center replaceContentForRequestWithIdentifier:alert.identifier replacementContent:alert.content completionHandler:^(NSError *error) {
            os_log(fms_log, "Map added to alert: %ld", (long)error.code);
            (void)transaction;
        }];
    }
    [fms_unmapped removeAllObjects];
}

static BOOL fms_wants_alert(FMSPreferences *preferences, FMSViewer *viewer, NSString *who) {
    if ([preferences hasMuted:@[who, viewer.handle.lowercaseString ?: who, viewer.serverId ?: who]]) return NO;
    NSString *key = viewer.look == FMSLookDevice ? @"DeviceAlerts" : @"LiveAlerts";
    return [[preferences valueForKeyName:key] boolValue];
}

static void fms_alert(FMSViewer *viewer, NSString *name, NSString *shortName) {
    BOOL isDevice = viewer.look == FMSLookDevice;
    NSString *target = isDevice ? @"one of your devices" : @"your location";
    NSString *identifier = [NSString stringWithFormat:@"%s.%@", FMS_ID, NSUUID.UUID.UUIDString];

    BOOL hidesName = FMSPreferences.current.hideNames;
    NSString *body = viewer.handle ? [NSString stringWithFormat:@"%@ has %@ open in Find My.", shortName, target] : @"Find My didn’t say who.";
    if (hidesName) body = @"Tap to see who."; // the same for a look without a name
    UNMutableNotificationContent *content = fms_content([NSString stringWithFormat:@"%@ is looking at %@", hidesName ? @"Someone" : name, target], body);
    content.userInfo = fms_link(viewer);

    BOOL isDisguised = fms_can_disguise() && fms_app(FMSPreferences.current.disguise);
    if (viewer.look == FMSLookLive && viewer.handle && !hidesName && !isDisguised) { // the map comes with buttons to call them
        if (fms_last_place && [NSDate.date timeIntervalSinceDate:fms_last_place_date] < 30) {
            fms_add_map(content, fms_last_place);
        } else {
            FMSAlert *alert = [FMSAlert new];
            alert.identifier = identifier;
            alert.content = content;
            alert.date = NSDate.date;
            [fms_unmapped filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(FMSAlert *old, __unused NSDictionary *bindings) { return [alert.date timeIntervalSinceDate:old.date] < 120; }]];
            [fms_unmapped addObject:alert];
        }
    }
    fms_post_as_chosen(identifier, content);
}

#pragma mark - History

static BOOL fms_update_look(NSString *lookID, NSDictionary *changes) {
    BOOL saved = FMSUpdateLook(FMSHistoryPath(), lookID, changes);
    if (saved) notify_post(FMSHistoryChanged);
    return saved;
}

static void fms_place_look(NSString *lookID) {
    if (!FMSPreferences.current.saveLocation) return;
    for (NSString *old in fms_unplaced.allKeys) if ([NSDate.date timeIntervalSinceDate:fms_unplaced[old]] > 120) [fms_unplaced removeObjectForKey:old];
    if (fms_last_place && [NSDate.date timeIntervalSinceDate:fms_last_place_date] < 30) {
        fms_update_look(lookID, fms_last_place);
    } else {
        fms_unplaced[lookID] = NSDate.date;
    }
}

static void fms_sent_place(NSDictionary *place) {
    fms_last_place = place; // for the map in an alert only save my location keeps it
    fms_last_place_date = NSDate.date;
    fms_map_alerts(place);
    BOOL saves = FMSPreferences.current.saveLocation;
    for (NSString *lookID in saves ? fms_unplaced : nil) {
        if ([NSDate.date timeIntervalSinceDate:fms_unplaced[lookID]] < 120) fms_update_look(lookID, place);
    }
    [fms_unplaced removeAllObjects];
}

static NSString *fms_kind(FMSLook look) {
    return look == FMSLookDevice ? @"device" : @"live";
}

static FMSSitting *fms_restored_sitting(NSString *who, NSString *serverId, FMSLook kind) {
    FMSSitting *sitting = [FMSSitting new];
    for (NSDictionary *look in FMSReadHistory(FMSHistoryPath())) {
        BOOL isTheirs = serverId && look[@"serverId"] ? [look[@"serverId"] isEqual:serverId] : [look[@"who"] isEqual:who];
        if (!isTheirs || ![look[@"kind"] isEqual:fms_kind(kind)]) continue;
        if (!sitting.lookID) {
            sitting.lookID = look[@"id"];
            sitting.lastSignal = [NSDate dateWithTimeIntervalSince1970:[look[@"lastAt"] doubleValue]];
        }
        if (!look[@"alertedAt"]) continue; // not every look alerts so the last alert can be further back
        sitting.lastAlert = [NSDate dateWithTimeIntervalSince1970:[look[@"alertedAt"] doubleValue]];
        break;
    }
    return sitting;
}

static NSDate *fms_restored_live(void) {
    double last = 0;
    for (NSDictionary *look in FMSReadHistory(FMSHistoryPath())) {
        if (look[@"handle"] && [look[@"kind"] isEqual:fms_kind(FMSLookLive)]) last = MAX(last, [look[@"lastAt"] doubleValue]);
    }
    return last ? [NSDate dateWithTimeIntervalSince1970:last] : nil;
}

static NSString *fms_record(FMSViewer *viewer, NSString *name, NSString *who, NSDate *lastAlert) {
    NSNumber *now = @(viewer.date.timeIntervalSince1970);
    NSMutableDictionary *look = [@{@"id": NSUUID.UUID.UUIDString, @"who": who, @"name": name, @"startedAt": now, @"lastAt": now,
                                   @"kind": fms_kind(viewer.look)} mutableCopy];
    look[@"handle"] = viewer.handle;
    look[@"serverId"] = viewer.serverId;
    if (lastAlert) look[@"alertedAt"] = @(lastAlert.timeIntervalSince1970); // the look that alerted may get deleted
    if (!FMSAddLook(FMSHistoryPath(), look)) {
        os_log_error(fms_log, "Couldn't save to history");
        return nil;
    }
    notify_post(FMSHistoryChanged);
    fms_place_look(look[@"id"]);
    return look[@"id"];
}

#pragma mark - Looks

static const NSTimeInterval FMSAddressWait = 10;

static void fms_note_signal(FMSViewer *viewer) {
    [fms_signals filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(FMSSignal *old, __unused NSDictionary *bindings) { return [viewer.date timeIntervalSinceDate:old.date] < 30; }]];
    FMSSignal *signal = [FMSSignal new];
    signal.date = viewer.date;
    signal.serverId = viewer.serverId;
    signal.isPush = viewer.isPush;
    if (!viewer.serverId) {
        signal.address = viewer.handle.lowercaseString;
        NSDate *last = fms_seen[signal.address];
        for (NSDictionary *look in last ? nil : FMSReadHistory(FMSHistoryPath())) {
            if (![look[@"kind"] isEqual:fms_kind(FMSLookLive)] || ![look[@"handle"] isKindOfClass:NSString.class] || [look[@"handle"] caseInsensitiveCompare:signal.address] != NSOrderedSame) continue;
            last = [NSDate dateWithTimeIntervalSince1970:[look[@"lastAt"] doubleValue]];
            break;
        }
        viewer.startsLook = signal.startsLook = !last || [viewer.date timeIntervalSinceDate:last] >= FMSLookGap;
        fms_seen[signal.address] = viewer.date;
    }
    if (viewer.isPush) {
        FMSSitting *sitting = fms_sittings[[NSString stringWithFormat:@"%@/%ld", viewer.serverId, (long)FMSLookLive]] ?: fms_restored_sitting(viewer.handle.lowercaseString, viewer.serverId, FMSLookLive);
        signal.startsLook = !sitting.lastSignal || [viewer.date timeIntervalSinceDate:sitting.lastSignal] >= FMSLookGap;
    }
    [fms_signals addObject:signal];
}

static NSString *fms_person_behind(FMSViewer *invite) {
    if (!invite.startsLook || -invite.date.timeIntervalSinceNow > 2 * FMSAddressWait) return nil;
    NSString *address = invite.handle.lowercaseString;
    NSMutableSet<NSString *> *people = [NSMutableSet set];
    BOOL cameAlong = NO;
    for (FMSSignal *signal in fms_signals) {
        NSTimeInterval apart = fabs([signal.date timeIntervalSinceDate:invite.date]);
        if (apart > FMSAddressWait || [signal.address isEqual:address]) continue;
        if (!signal.isPush) return nil;
        [people addObject:signal.serverId];
        if (signal.startsLook && apart < FMSAddressWait / 2) cameAlong = YES; // leaves time for signs of someone else
    }
    return cameAlong && people.count == 1 ? people.anyObject : nil;
}

static NSString *fms_only_person(FMSViewer *invite) {
    if (!invite.wasOnlyOne) return nil;
    NSMutableSet<NSString *> *people = [NSMutableSet set]; // someone can come or go during the wait
    for (FMFHandle *follower in fms_followers()) [people addObject:follower.serverId ?: @""];
    NSString *person = people.count == 1 ? people.anyObject : nil;
    BOOL wasNamed = NO;
    for (NSString *serverId in person.length ? fms_named : nil) {
        if (fabs([fms_named[serverId] timeIntervalSinceDate:invite.date]) > FMSLookGap) continue;
        if (![serverId isEqual:person]) return nil; // someone fmfd doesnt list
        wasNamed = YES;
    }
    NSString *contact = wasNamed ? fms_contact(invite.handle).identifier : nil;
    for (NSString *handle in contact ? [fms_server_ids allKeysForObject:person] : nil) {
        NSString *other = fms_contact(handle).identifier;
        if (other && ![other isEqual:contact]) return nil;
    }
    return wasNamed ? person : nil;
}

static CNContact *fms_identify(FMSViewer *viewer, NSString **who, NSString **name) {
    CNContact *contact = fms_contact(viewer.handle);
    NSString *known = viewer.handle; // without a contact the address find my lists stands for them
    if (!contact) {
        NSArray<NSString *> *handles = fms_handles_of_person(viewer.handle);
        for (NSString *handle in handles) if ((contact = fms_contact(handle))) break;
        known = handles.firstObject ?: known;
    }
    *who = contact.identifier ?: known.lowercaseString ?: FMSUnknownPerson;
    NSString *fullName = contact ? [CNContactFormatter stringFromContact:contact style:CNContactFormatterStyleFullName] : nil;
    *name = fullName.length ? fullName : (FMSHandleText(known) ?: @"Someone");
    return contact;
}

static void fms_join_looks(NSString *late, NSString *first, NSString *address) {
    NSMutableDictionary<NSString *, NSDictionary *> *looks = [NSMutableDictionary dictionary];
    for (NSDictionary *look in FMSReadHistory(FMSHistoryPath())) looks[look[@"id"]] = look;
    if (!looks[late] || !looks[first] || [late isEqual:first]) return;
    NSMutableDictionary *changes = [@{@"alsoFrom": address, @"addresses": [fms_linked allKeysForObject:fms_linked[address]],
                                      @"who": looks[late][@"who"], @"name": looks[late][@"name"]} mutableCopy];
    for (NSString *key in @[@"lastAt", @"endedAt", @"alertedAt"]) {
        double time = MAX([looks[late][key] doubleValue], [looks[first][key] doubleValue]);
        if (time) changes[key] = @(time);
    }
    if (!fms_update_look(first, changes)) return;
    FMSRemoveLook(FMSHistoryPath(), late);
    for (FMSViewer *viewer in fms_unlinked) if ([viewer.lookID isEqual:late]) viewer.lookID = first; // for when they stop
}

static void fms_link_address(FMSViewer *viewer, NSString *serverId) {
    NSString *address = viewer.handle.lowercaseString;
    viewer.serverId = fms_linked[address] = serverId;
    os_log(fms_log, "Linked another address to someone");
    NSString *late = viewer.lookID; // in the history already if the push came after the alert
    FMSSitting *theirs = late ? fms_restored_sitting(serverId, serverId, viewer.look) : nil;
    FMSAddServerIDs(FMSHistoryPath(), @{address: serverId});
    if (late) {
        NSString *who, *name;
        fms_identify(viewer, &who, &name);
        fms_update_look(late, @{@"who": who, @"name": name});
        if (theirs.lookID && fabs([theirs.lastSignal timeIntervalSinceDate:viewer.date]) <= FMSLookGap) fms_join_looks(late, theirs.lookID, address);
    }
    [fms_sittings removeObjectForKey:[NSString stringWithFormat:@"%@/%ld", serverId, (long)viewer.look]]; // the history knows of looks from this address too
    notify_post(FMSHistoryChanged);
}

static void fms_link_late(void) {
    for (FMSViewer *viewer in [fms_unlinked copy]) {
        BOOL isOver = -viewer.date.timeIntervalSinceNow > 3 * FMSAddressWait || fms_linked[viewer.handle.lowercaseString];
        NSString *person = isOver ? nil : fms_only_person(viewer);
        if (person) fms_link_address(viewer, person);
        if (person || isOver) [fms_unlinked removeObject:viewer];
    }
}

static void fms_report(FMSViewer *viewer);

static void fms_report_later(FMSViewer *viewer, NSTimeInterval wait) {
    viewer.waited = YES;
    id transaction = os_transaction_create(FMS_ID ".wait");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), fms_queue, ^{
        @try {
            fms_report(viewer);
        } @catch (NSException *exception) {
            os_log_error(fms_log, "Caught %{public}@", exception.name);
        }
        (void)transaction;
    });
}

static void fms_link_old_looks(void);

static void fms_report(FMSViewer *viewer) {
    if (!fms_linked_old_looks) fms_link_old_looks();
    FMSPreferences *preferences = FMSPreferences.current;
    NSDate *now = viewer.date;

    BOOL isLive = viewer.look == FMSLookLive;
    if (isLive && !viewer.handle) {
        if (!viewer.waited) {
            fms_report_later(viewer, 3);
            return;
        }
        if (!fms_last_live) fms_last_live = fms_restored_live();
        if (fms_last_live && [now timeIntervalSinceDate:fms_last_live] < 5 * 60) return;
    } else if (viewer.handle) {
        if (!viewer.serverId) viewer.serverId = fms_server_id(viewer.handle);
        if (isLive && !viewer.waited) {
            fms_last_live = now;
            fms_note_signal(viewer);
        }
        if (isLive && !viewer.serverId) {
            if (!viewer.waited) {
                viewer.wasOnlyOne = [NSSet setWithArray:fms_server_ids.allValues ?: @[]].count == 1;
                fms_report_later(viewer, FMSAddressWait);
                return;
            }
            NSString *person = fms_person_behind(viewer) ?: fms_only_person(viewer);
            if (person) fms_link_address(viewer, person);
            else if (viewer.wasOnlyOne) {
                fms_link_late(); // drops the old ones
                [fms_unlinked addObject:viewer];
            }
        }
    }
    NSString *who, *name;
    CNContact *contact = fms_identify(viewer, &who, &name);
    NSString *shortName = contact.givenName.length ? contact.givenName : name;

    NSString *person = viewer.serverId ?: who;
    NSString *key = [NSString stringWithFormat:@"%@/%ld", person, (long)viewer.look];
    FMSSitting *sitting = fms_sittings[key];
    if (!sitting) sitting = fms_sittings[key] = fms_restored_sitting(who, viewer.serverId, viewer.look);
    if (sitting.lastSignal && [now timeIntervalSinceDate:sitting.lastSignal] > FMSLookGap) sitting.lookID = nil;
    sitting.lastSignal = sitting.lastSignal ? [sitting.lastSignal laterDate:now] : now;

    BOOL goesOn = sitting.lookID && fms_update_look(sitting.lookID, @{@"lastAt": @(sitting.lastSignal.timeIntervalSince1970)});
    if (!goesOn) sitting.lookID = fms_record(viewer, name, who, sitting.lastAlert);
    viewer.lookID = sitting.lookID;
    NSString *address = viewer.handle.lowercaseString;
    if (goesOn && address && fms_linked[address]) fms_update_look(sitting.lookID, @{@"alsoFrom": address, @"addresses": [fms_linked allKeysForObject:fms_linked[address]], @"who": who, @"name": name}); // keeps the links
    if (sitting.lookID && viewer.ended) fms_update_look(sitting.lookID, @{@"endedAt": @(viewer.ended.timeIntervalSince1970)});

    BOOL isDue = !sitting.lastAlert || [now timeIntervalSinceDate:sitting.lastAlert] >= preferences.cooldown;
    BOOL alerts = isDue && fms_wants_alert(preferences, viewer, who);
    os_log(fms_log, "Look: kind %ld, in contacts %d, has handle %d, saved %d, alerts %d",
           (long)viewer.look, contact != nil, viewer.handle != nil, sitting.lookID != nil, alerts);
    if (!alerts) return;
    sitting.lastAlert = now;
    if (sitting.lookID) fms_update_look(sitting.lookID, @{@"alertedAt": @(now.timeIntervalSince1970)});
    fms_alert(viewer, name, shortName);
}

static void fms_report_status(void) {
    NSSet<FMFHandle *> *followers = fms_followers();
    NSMutableSet *people = [NSMutableSet set]; // one person can follow you with several handles
    for (FMFHandle *follower in followers) [people addObject:follower.serverId ?: follower.identifier ?: @""];

    NSString *body;
    if (!followers) {
        body = @"Couldn’t read who can see your location, so alerts may not have names.";
    } else if (people.count == 0) {
        body = @"Nobody can see your location in Find My right now.";
    } else if (people.count == 1) {
        body = @"1 person can see your location in Find My.";
    } else {
        body = [NSString stringWithFormat:@"%lu people can see your location in Find My.", (unsigned long)people.count];
    }
    UNMutableNotificationContent *content = fms_content(@"FindMyStalker is on", body); // it arrives the way real alerts do
    content.userInfo = @{@"aps": @{}, @"url": @"findmy://me"};
    fms_post_as_chosen(@FMS_ID ".status", content);
}

#pragma mark - Signals

static BOOL fms_is_own_handle(NSString *handle, IDSAccount *account) {
    if (!handle || ![account respondsToSelector:@selector(aliasStrings)]) return NO;
    for (NSString *alias in account.aliasStrings) {
        NSString *own = fms_handle_from_ids_address(alias);
        if (own && [own caseInsensitiveCompare:handle] == NSOrderedSame) return YES;
    }
    return NO;
}

static FMSViewer *fms_viewer_from_invite(NSString *fromID, NSData *context, IDSAccount *account) {
    NSArray *fields = context ? [NSPropertyListSerialization propertyListWithData:context options:0 format:NULL error:NULL] : nil;
    NSNumber *type = [fields isKindOfClass:NSArray.class] ? fields.firstObject : nil;
    NSInteger kind = [type isKindOfClass:NSNumber.class] ? type.integerValue : -1;
    if (kind != 1 && kind != 2) {
        os_log_error(fms_log, "Ignored invite with context type %ld", (long)kind);
        return nil;
    }
    FMSViewer *viewer = [FMSViewer new];
    viewer.handle = fms_handle_from_ids_address(fromID);
    viewer.look = kind == 2 ? FMSLookDevice : FMSLookLive;
    if (fms_is_own_handle(viewer.handle, account)) { // your own devices rarely show up here so an alert would say little
        if (viewer.look == FMSLookLive) dispatch_async(fms_queue, ^{ fms_last_live = NSDate.date; }); // nor should a copy without a name
        return nil;
    }
    return viewer;
}

static void fms_handle_command(NSData *data, NSDate *date) {
    NSDictionary *command = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    if (![command isKindOfClass:NSDictionary.class]) return;
    if (![(command[@"cmd"] ?: command[@"commandType"]) isEqual:@"START_LOCATE_COMMAND"]) return;

    NSString *mode = [command[@"mode"] isKindOfClass:NSString.class] ? [command[@"mode"] lowercaseString] : nil;
    NSArray *ids = [command[@"findMyIds"] isKindOfClass:NSArray.class] ? command[@"findMyIds"] : @[];
    NSUInteger listed = 0;
    for (NSString *serverId in ids) {
        if (![serverId isKindOfClass:NSString.class]) continue;
        fms_named[serverId] = date;
        if ([fms_server_ids allKeysForObject:serverId].count) listed++;
    }
    os_log(fms_log, "Locate command: mode %{public}@, %lu viewer IDs, %lu listed", mode ?: @"none", (unsigned long)ids.count, (unsigned long)listed);
    fms_link_late();
    if (![mode isEqualToString:@"live"]) return;

    NSMutableSet *reported = [NSMutableSet set];
    if (ids.count) fms_followers();
    NSDictionary<NSString *, NSString *> *known = fms_server_ids; // from an earlier answer if fmfd is stuck
    for (NSString *handle in [known.allKeys sortedArrayUsingSelector:@selector(compare:)]) { // the first one stands for them
        NSString *serverId = known[handle];
        if (![ids containsObject:serverId] || [reported containsObject:serverId]) continue;
        [reported addObject:serverId];

        FMSViewer *viewer = [FMSViewer new];
        viewer.handle = handle;
        viewer.serverId = serverId;
        viewer.isPush = ids.count == 1;
        viewer.date = date;
        viewer.look = FMSLookLive;
        fms_report(viewer);
    }

    if (reported.count == 0) {
        FMSViewer *viewer = [FMSViewer new];
        viewer.look = FMSLookLive;
        viewer.date = date;
        fms_report(viewer);
    }
}

static void fms_link_old_looks(void) {
    if (!fms_followers()) return; // tried again with the next look
    fms_linked_old_looks = YES;
    NSMutableDictionary *ids = [fms_server_ids mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableSet *tried = [NSMutableSet set];
    for (NSDictionary *look in FMSReadHistory(FMSHistoryPath())) {
        NSString *handle = [look[@"handle"] isKindOfClass:NSString.class] ? [look[@"handle"] lowercaseString] : nil, *serverId = look[@"serverId"], *other = look[@"alsoFrom"];
        BOOL isKnown = [serverId isKindOfClass:NSString.class] && [fms_server_ids allKeysForObject:serverId].count;
        if (isKnown && [other isKindOfClass:NSString.class] && !fms_server_ids[other]) ids[other] = fms_linked[other] = serverId;
        for (NSString *address in isKnown && [look[@"addresses"] isKindOfClass:NSArray.class] ? look[@"addresses"] : nil) {
            if ([address isKindOfClass:NSString.class] && !fms_server_ids[address]) ids[address] = fms_linked[address] = serverId;
        }
        if (!handle || ids[handle]) continue;
        if (isKnown) ids[handle] = fms_linked[handle] = serverId;
        else if (![tried containsObject:handle]) ids[handle] = fms_server_id(handle);
        [tried addObject:handle];
    }
    if (FMSAddServerIDs(FMSHistoryPath(), ids)) notify_post(FMSHistoryChanged);
    NSDictionary *muted = FMSPreferences.current.mutedPeople;
    for (NSString *handle in muted.count ? fms_server_ids : nil) {
        if (!muted[fms_server_ids[handle]]) [FMSPreferences addServerID:fms_server_ids[handle] toMuted:@[handle, fms_contact(handle).identifier ?: handle]];
    }
}

static void fms_async(dispatch_block_t work) {
    id transaction = os_transaction_create(FMS_ID ".work");
    dispatch_async(fms_queue, ^{
        @try {
            work();
        } @catch (NSException *exception) {
            os_log_error(fms_log, "Caught %{public}@", exception.name);
        }
        (void)transaction;
    });
}

#pragma mark - Hooks

static const void *kFMSViewerKey = &kFMSViewerKey;

%group Invites

%hook FMSMessagingServiceTrampoline

- (void)service:(id)service account:(IDSAccount *)account inviteReceivedForSession:(id)session fromID:(NSString *)fromID withContext:(NSData *)context {
    @try {
        FMSViewer *viewer = fms_viewer_from_invite(fromID, context, account);
        if (viewer) objc_setAssociatedObject(session, kFMSViewerKey, viewer, OBJC_ASSOCIATION_RETAIN);
    } @catch (NSException *exception) {
        os_log_error(fms_log, "Caught %{public}@", exception.name);
    }
    %orig;
}

%end

%hook IDSSession

- (void)acceptInvitationWithData:(NSData *)data {
    %orig;
    FMSViewer *viewer = objc_getAssociatedObject(self, kFMSViewerKey);
    if (!viewer || viewer.wasAccepted) return;
    viewer.wasAccepted = YES;
    viewer.date = NSDate.date;
    fms_async(^{ fms_report(viewer); });
}

%end

%end

%group SessionEnds

%hook FMSMessagingSessionTrampoline

- (void)sessionEnded:(id)session withReason:(unsigned int)reason error:(NSError *)error {
    %orig;
    FMSViewer *viewer = session ? objc_getAssociatedObject(session, kFMSViewerKey) : nil;
    NSDate *ended = NSDate.date;
    if (viewer) fms_async(^{
        viewer.ended = ended; // it may not be in the history yet
        if (viewer.lookID) fms_update_look(viewer.lookID, @{@"endedAt": @(ended.timeIntervalSince1970)});
    });
}

%end

%end

%group Places

%hook FMSSecureLocationsTrampoline

- (void)publishLocation:(SPSecureLocation *)location completion:(void (^)(NSError *error))completion {
    NSDictionary *place = nil;
    if (completion && [location isKindOfClass:objc_lookUpClass("SPSecureLocation")]) {
        place = @{@"latitude": @(location.latitude), @"longitude": @(location.longitude), @"accuracy": @(location.horizontalAccuracy)};
    }
    if (!FMSLookPlace(place, NULL, NULL)) {
        %orig;
        return;
    }
    %orig(location, ^(NSError *error) {
        completion(error);
        if (!error) fms_async(^{ fms_sent_place(place); });
    });
}

%end

%end

%group Commands

%hook FMSSecureLocationsTrampoline

- (void)receivedLocationCommand:(NSData *)command completion:(id)completion {
    NSData *copy = [command isKindOfClass:NSData.class] ? [command copy] : nil;
    %orig;
    NSDate *date = NSDate.date;
    if (copy) fms_async(^{ fms_handle_command(copy, date); });
}

%end

%end

static BOOL fms_has_method(Class cls, SEL selector) {
    return cls && class_getInstanceMethod(cls, selector);
}

%ctor {
    fms_log = os_log_create(FMS_ID, "runtime");
    if (strcmp(getprogname() ?: "", "searchpartyd") != 0) return;

    fms_queue = dispatch_queue_create(FMS_ID, dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    fms_sittings = [NSMutableDictionary dictionary];
    fms_unplaced = [NSMutableDictionary dictionary];
    fms_unmapped = [NSMutableArray array];
    fms_linked = [NSMutableDictionary dictionary];
    fms_signals = [NSMutableArray array];
    fms_seen = [NSMutableDictionary dictionary];
    fms_named = [NSMutableDictionary dictionary];
    fms_unlinked = [NSMutableArray array];
    fms_async(^{ fms_link_old_looks(); });

    Class messaging = objc_lookUpClass("_TtC12searchpartyd34MessagingServiceDelegateTrampoline");
    Class sessions = objc_lookUpClass("_TtC12searchpartyd34MessagingSessionDelegateTrampoline");
    Class locations = objc_lookUpClass("_TtC12searchpartyd25SecureLocationsTrampoline");
    BOOL invites = fms_has_method(messaging, @selector(service:account:inviteReceivedForSession:fromID:withContext:)) &&
                   fms_has_method(objc_lookUpClass("IDSSession"), @selector(acceptInvitationWithData:));
    BOOL commands = fms_has_method(locations, @selector(receivedLocationCommand:completion:));

    if (invites) %init(Invites, FMSMessagingServiceTrampoline = messaging);
    if (commands) %init(Commands, FMSSecureLocationsTrampoline = locations);

    BOOL ends = invites && fms_has_method(sessions, @selector(sessionEnded:withReason:error:));
    BOOL places = fms_has_method(locations, @selector(publishLocation:completion:));
    if (ends) %init(SessionEnds, FMSMessagingSessionTrampoline = sessions);
    if (places) %init(Places, FMSSecureLocationsTrampoline = locations);

    int apps, sharer;
    notify_register_dispatch(FMSFindApps, &apps, fms_queue, ^(__unused int t) { fms_find_apps(); });
    notify_register_dispatch(FMSFindSharer, &sharer, fms_queue, ^(__unused int t) { fms_find_sharer(); });

    int token;
    notify_register_dispatch(FMS_ID ".test", &token, dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^(__unused int t) {
        notify_post(FMS_ID ".test.reply");
        fms_async(^{ fms_report_status(); });
    });

    os_log_with_type(fms_log, invites && commands ? OS_LOG_TYPE_DEFAULT : OS_LOG_TYPE_ERROR,
                     "Loaded: live sessions %{public}s, locate commands %{public}s, session ends %{public}s, positions %{public}s",
                     invites ? "hooked" : "missing", commands ? "hooked" : "missing", ends ? "hooked" : "missing", places ? "hooked" : "missing");
}
