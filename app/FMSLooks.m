#import "FMSLooks.h"
#import <UIKit/UIKit.h>
#import <notify.h>

NSNotificationName const FMSLooksChanged = @"FMSLooksChanged";
NSNotificationName const FMSLooksFound = @"FMSLooksFound";

@implementation FMSPerson {
    NSArray<NSString *> *_names; // everything the history and the settings know them as
}

- (instancetype)initWithServerID:(NSString *)serverID looks:(NSArray<NSDictionary *> *)looks {
    if (!(self = [super init])) return nil;
    _serverID = [serverID copy];
    _looks = [looks copy];
    _name = [looks.firstObject[@"name"] copy];
    NSMutableOrderedSet *names = [NSMutableOrderedSet orderedSetWithObject:serverID];
    NSMutableArray *days = [@[@0, @0, @0, @0, @0, @0, @0] mutableCopy];
    NSCalendar *calendar = NSCalendar.currentCalendar;
    NSDate *today = [calendar startOfDayForDate:NSDate.date];
    for (NSDictionary *look in looks) {
        [names addObject:look[@"who"]];
        if ([look[@"handle"] isKindOfClass:NSString.class]) [names addObject:[look[@"handle"] lowercaseString]];
        if (FMSLookIsOpen(look)) _isLooking = YES;
        NSDate *day = [calendar startOfDayForDate:[NSDate dateWithTimeIntervalSince1970:[look[@"startedAt"] doubleValue]]];
        NSInteger ago = [calendar components:NSCalendarUnitDay fromDate:day toDate:today options:0].day;
        if (ago < 0 || ago > 6) continue;
        days[6 - ago] = @([days[6 - ago] integerValue] + 1);
        _week++;
    }
    _names = names.array;
    _days = [days copy];
    return self;
}

- (CGFloat)headSize {
    return 1 + MIN(1, MAX(0, self.week - 4) / 24.0);
}

- (BOOL)alerts { return ![FMSPreferences.current hasMuted:_names]; }
- (void)setAlerts:(BOOL)alerts { [FMSPreferences setMuted:!alerts people:_names serverID:self.serverID]; }

@end

@implementation FMSLooks {
    NSMutableDictionary<NSString *, FMSPerson *> *_people; // made when someone asks
    NSTimer *_expiry;
}

+ (instancetype)shared {
    static FMSLooks *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    [self load];
    __weak typeof(self) looks = self;
    int token, found;
    notify_register_dispatch(FMSFound, &found, dispatch_get_main_queue(), ^(__unused int t) { [NSNotificationCenter.defaultCenter postNotificationName:FMSLooksFound object:nil]; });
    notify_register_dispatch(FMSHistoryChanged, &token, dispatch_get_main_queue(), ^(__unused int t) { [looks catchUp]; });
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    for (NSNotificationName name in @[UIApplicationWillEnterForegroundNotification, NSCalendarDayChangedNotification]) {
        [center addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) { [looks catchUp]; }];
    }
    return self;
}

- (void)load {
    _all = FMSMergePeople(FMSReadHistory(FMSHistoryPath()));
    _people = [NSMutableDictionary dictionary];
    [_expiry invalidate];
    _expiry = nil;
    double next = 0;
    for (NSDictionary *look in _all) {
        if (!FMSLookIsOpen(look)) continue;
        double end = [look[@"lastAt"] doubleValue] + FMSLookGap;
        next = next ? MIN(next, end) : end;
    }
    __weak typeof(self) looks = self;
    if (next) _expiry = [NSTimer scheduledTimerWithTimeInterval:MAX(1, next - NSDate.date.timeIntervalSince1970 + 1) repeats:NO block:^(__unused NSTimer *timer) { [looks catchUp]; }];
}

- (void)catchUp {
    [self load];
    [NSNotificationCenter.defaultCenter postNotificationName:FMSLooksChanged object:self];
}

- (FMSPerson *)person:(NSString *)serverID {
    if (!serverID.length) return nil;
    FMSPerson *person = _people[serverID];
    if (person) return person;
    NSMutableSet *names = [NSMutableSet set];
    for (NSDictionary *look in _all) if ([look[@"serverId"] isEqual:serverID]) [names addObject:look[@"who"]];
    [names removeObject:FMSUnknownPerson];
    NSIndexSet *theirs = [_all indexesOfObjectsPassingTest:^BOOL(NSDictionary *look, __unused NSUInteger index, __unused BOOL *stop) { return look[@"serverId"] ? [look[@"serverId"] isEqual:serverID] : [names containsObject:look[@"who"]]; }];
    return _people[serverID] = [[FMSPerson alloc] initWithServerID:serverID looks:[_all objectsAtIndexes:theirs]];
}

- (NSArray<FMSPerson *> *)mostCurious {
    NSMutableArray<FMSPerson *> *people = [NSMutableArray array];
    for (NSString *serverID in [NSOrderedSet orderedSetWithArray:[_all valueForKey:@"serverId"]]) {
        FMSPerson *person = [serverID isKindOfClass:NSString.class] ? [self person:serverID] : nil;
        if (person.week) [people addObject:person];
    }
    [people sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(FMSPerson *a, FMSPerson *b) { return [@(b.week) compare:@(a.week)]; }];
    return people;
}

- (NSInteger)today {
    NSInteger today = 0;
    for (NSDictionary *look in _all) {
        if ([NSCalendar.currentCalendar isDateInToday:[NSDate dateWithTimeIntervalSince1970:[look[@"startedAt"] doubleValue]]]) today++;
    }
    return today;
}

- (void)find:(const char *)what { notify_post(what); }

- (void)setSetting:(NSString *)key to:(id)value {
    [FMSPreferences setValue:value forKeyName:key];
    [self catchUp];
}

- (void)edit:(void (^)(NSString *path))change {
    change(FMSHistoryPath());
    [self catchUp];
}

@end
