#import <Foundation/Foundation.h>

@interface FMSPreferences : NSObject
+ (instancetype)current; // a fresh snapshot
+ (BOOL)setValue:(id)value forKeyName:(NSString *)key;
- (id)valueForKeyName:(NSString *)key; // livealerts devicealerts hidenames disguise cooldown savelocation bigheads or mutedpeople
@property (nonatomic, readonly) BOOL hideNames;
@property (nonatomic, readonly) NSString *disguise; // the app alerts should look like empty for find my
@property (nonatomic, readonly) BOOL saveLocation;
@property (nonatomic, readonly) BOOL bigHeads;
@property (nonatomic, readonly) NSTimeInterval cooldown;
@property (nonatomic, readonly) NSDictionary<NSString *, NSString *> *mutedPeople; // any of those to their server id which they share
- (BOOL)hasMuted:(NSArray<NSString *> *)person;
+ (BOOL)addServerID:(NSString *)serverID toMuted:(NSArray<NSString *> *)person; // if one of those is muted without it
+ (BOOL)setMuted:(BOOL)muted people:(NSArray<NSString *> *)person serverID:(NSString *)serverID;
@end
