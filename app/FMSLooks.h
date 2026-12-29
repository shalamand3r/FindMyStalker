#import <Foundation/Foundation.h>
#import "../FMSHistory.h"
#import "../FMSPreferences.h"

FOUNDATION_EXPORT NSNotificationName const FMSLooksFound; // the tweak has answered find
FOUNDATION_EXPORT NSNotificationName const FMSLooksChanged; // new looks someone started or stopped looking or another setting

@interface FMSPerson : NSObject
@property (nonatomic, readonly, copy) NSString *serverID, *name; // the name is nil until they have looked
@property (nonatomic, readonly, copy) NSArray<NSDictionary *> *looks; // newest first
@property (nonatomic, readonly, copy) NSArray<NSNumber *> *days; // how often they looked on each of the last seven days today last
@property (nonatomic, readonly) NSInteger week; // all of those days
@property (nonatomic, readonly) BOOL isLooking;
@property (nonatomic, readonly) CGFloat headSize; // with big heads 1 is what apple draws
@property (nonatomic) BOOL alerts;
@end

@interface FMSLooks : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly, copy) NSArray<NSDictionary *> *all; // newest first
- (FMSPerson *)person:(NSString *)serverID;
@property (nonatomic, readonly) NSArray<FMSPerson *> *mostCurious; // whoever looked this week most looks first
@property (nonatomic, readonly) NSInteger today; // how many looks since midnight
- (void)find:(const char *)what; // fmsfindapps or fmsfindsharer
- (void)setSetting:(NSString *)key to:(id)value;
- (void)edit:(void (^)(NSString *path))change; // changes the history and catches up
@end
