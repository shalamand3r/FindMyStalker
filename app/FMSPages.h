#import <UIKit/UIKit.h>
#import "FMSLooks.h"

@interface FMSPage : UITableViewController
- (void)reload;
@end

@interface FMSCell : UITableViewCell
@property (nonatomic, copy) dispatch_block_t action;
+ (instancetype)cellWithTitle:(NSString *)title value:(NSString *)value;
+ (instancetype)buttonWithTitle:(NSString *)title color:(UIColor *)color action:(dispatch_block_t)action;
+ (instancetype)switchWithTitle:(NSString *)title on:(BOOL)on changed:(void (^)(UISwitch *toggle))changed;
@end

@interface FMSSection : NSObject
@property (nonatomic, copy) NSString *header, *footer;
@property (nonatomic, copy) NSArray<FMSCell *> *cells;
+ (instancetype)header:(NSString *)header cells:(NSArray<FMSCell *> *)cells footer:(NSString *)footer;
@end

@interface FMSCellPage : FMSPage // shows the cells it is given for pages with only a few
@property (nonatomic, copy) NSArray<FMSSection *> *sections;
@end

@interface FMSHistoryPage : FMSPage
- (instancetype)initWithPerson:(NSString *)serverID; // nil for everyone
@end

@interface FMSLookPage : FMSCellPage
- (instancetype)initWithLook:(NSDictionary *)look;
@end

@interface FMSSettingsPage : FMSCellPage
@end

@interface FMSDisguisePage : FMSCellPage
@end

void FMSOpenPage(FMSPage *page, UIView *from); // in a sheet over find my
void FMSClosePage(UIWindow *window);
void FMSAsk(UIViewController *page, id source, NSString *question, NSString *action, NSString *otherwise, dispatch_block_t handler);
