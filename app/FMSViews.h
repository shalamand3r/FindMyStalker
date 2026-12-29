#import <UIKit/UIKit.h>
#import "FMSLooks.h"

#pragma mark - Wording

NSString *FMSKindTitle(NSDictionary *look); // live look or device look
NSString *FMSLookTimeText(NSDictionary *look); // how long someone looked or nil when nobody can tell
NSString *FMSLookDetail(NSDictionary *look, BOOL withKind); // such as live look · market st or without the kind 1m 9s · market st
NSString *FMSDateText(double when, NSDateFormatterStyle dateStyle, NSDateFormatterStyle timeStyle);
NSString *FMSWhenText(double when); // 642 pm yesterday tuesday or dec 12

#pragma mark - People

UIImage *FMSLookPicture(NSDictionary *look, CGFloat side);

#pragma mark - Cards

@interface FMSBox : UIView
@property (nonatomic, readonly) UIStackView *rows;
- (instancetype)initWithSymbol:(NSString *)symbol color:(UIColor *)color title:(NSString *)title;
@property (nonatomic, copy) NSString *value; // at the end of the titles line
@end

@interface FMSRow : UIControl
@property (nonatomic, readonly) UIImageView *picture; // hidden without an image
@property (nonatomic, readonly) UILabel *title, *detail, *value;
@property (nonatomic, readonly) UISwitch *toggle; // made when first used
@property (nonatomic) BOOL showsArrow, hidesLine;
@property (nonatomic, copy) dispatch_block_t action;
+ (instancetype)rowWithTitle:(NSString *)title;
- (void)textChanged; // after setting one of them in a table
@end

@interface FMSWeekChart : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *days; // today last
@end
