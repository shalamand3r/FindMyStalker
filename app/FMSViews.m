#import "FMSViews.h"
#import <Contacts/Contacts.h>

#pragma mark - Wording

NSString *FMSKindTitle(NSDictionary *look) {
    return [look[@"kind"] isEqual:@"device"] ? @"Device Look" : @"Live Look";
}

NSString *FMSLookTimeText(NSDictionary *look) {
    static NSDateComponentsFormatter *formatter;
    if (!formatter) {
        formatter = [NSDateComponentsFormatter new];
        formatter.unitsStyle = NSDateComponentsFormatterUnitsStyleAbbreviated;
        formatter.allowedUnits = NSCalendarUnitDay | NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond;
        formatter.maximumUnitCount = 2;
    }
    NSTimeInterval seconds = FMSLookDuration(look);
    return seconds >= 1 ? [formatter stringFromTimeInterval:seconds] : nil;
}

NSString *FMSDateText(double when, NSDateFormatterStyle dateStyle, NSDateFormatterStyle timeStyle) {
    static NSDateFormatter *formatter;
    if (!formatter) {
        formatter = [NSDateFormatter new];
        formatter.doesRelativeDateFormatting = YES;
    }
    formatter.dateStyle = dateStyle;
    formatter.timeStyle = timeStyle;
    return [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:when]];
}

NSString *FMSWhenText(double when) {
    NSCalendar *calendar = NSCalendar.currentCalendar;
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:when];
    if ([calendar isDateInToday:date]) return FMSDateText(when, NSDateFormatterNoStyle, NSDateFormatterShortStyle);
    if ([calendar isDateInYesterday:date]) return FMSDateText(when, NSDateFormatterMediumStyle, NSDateFormatterNoStyle);
    NSInteger ago = [calendar components:NSCalendarUnitDay fromDate:[calendar startOfDayForDate:date] toDate:[calendar startOfDayForDate:NSDate.date] options:0].day;
    NSDateFormatter *formatter = [NSDateFormatter new];
    [formatter setLocalizedDateFormatFromTemplate:ago >= 0 && ago < 7 ? @"EEEE" : @"MMMd"];
    return [formatter stringFromDate:date];
}

NSString *FMSLookDetail(NSDictionary *look, BOOL withKind) {
    NSMutableArray *parts = [NSMutableArray array];
    BOOL isOpen = FMSLookIsOpen(look);
    if (withKind) [parts addObject:isOpen ? @"Looking now" : FMSKindTitle(look)];
    else if (isOpen) [parts addObject:FMSKindTitle(look)];
    NSString *time = isOpen ? nil : FMSLookTimeText(look), *place = look[@"placeName"];
    if (time && !(withKind && place)) [parts addObject:time]; // all three dont fit on a line
    if (place) [parts addObject:place];
    return parts.count ? [parts componentsJoinedByString:@" · "] : nil;
}

#pragma mark - Pictures

static CNContact *FMSContact(NSString *who) {
    if (!who || [CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] != CNAuthorizationStatusAuthorized) return nil;
    static CNContactStore *store;
    if (!store) store = [CNContactStore new];
    return [store unifiedContactWithIdentifier:who keysToFetch:@[CNContactThumbnailImageDataKey, CNContactGivenNameKey, CNContactFamilyNameKey] error:NULL];
}

static NSString *FMSInitials(CNContact *contact, NSString *name) {
    NSPersonNameComponents *parts = nil;
    if (contact.givenName.length || contact.familyName.length) {
        parts = [NSPersonNameComponents new];
        parts.givenName = contact.givenName;
        parts.familyName = contact.familyName;
    } else if (name && ![name containsString:@"@"] && ![name hasPrefix:@"+"]) { // not an address or a number
        parts = [[NSPersonNameComponentsFormatter new] personNameComponentsFromString:name];
    }
    NSString *initials = parts ? [NSPersonNameComponentsFormatter localizedStringFromPersonNameComponents:parts style:NSPersonNameComponentsFormatterStyleAbbreviated options:0] : nil;
    return initials.length <= 3 ? initials : nil; // arabic has none and the whole name comes back
}

static UIImage *FMSPicture(NSString *who, NSString *name, CGFloat side) {
    static NSCache<NSString *, UIImage *> *pictures;
    if (!pictures) {
        pictures = [NSCache new];
        [NSNotificationCenter.defaultCenter addObserver:pictures selector:@selector(removeAllObjects) name:CNContactStoreDidChangeNotification object:nil];
    }
    NSString *key = [NSString stringWithFormat:@"%.0f %@ %@", side, who, name];
    UIImage *picture = [pictures objectForKey:key];
    if (picture) return picture;

    CNContact *contact = FMSContact(who);
    UIImage *photo = contact.thumbnailImageData ? [UIImage imageWithData:contact.thumbnailImageData] : nil;
    NSString *initials = photo ? nil : FMSInitials(contact, name);
    CGRect circle = CGRectMake(0, 0, side, side);
    picture = [[[UIGraphicsImageRenderer alloc] initWithSize:circle.size] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [[UIBezierPath bezierPathWithOvalInRect:circle] addClip];
        if (photo) {
            CGFloat scale = side / MIN(photo.size.width, photo.size.height);
            CGSize size = CGSizeMake(photo.size.width * scale, photo.size.height * scale);
            [photo drawInRect:CGRectMake((side - size.width) / 2, (side - size.height) / 2, size.width, size.height)];
            return;
        }
        NSArray *grays = @[(id)[UIColor colorWithRed:.647 green:.671 blue:.725 alpha:1].CGColor, (id)[UIColor colorWithRed:.518 green:.537 blue:.576 alpha:1].CGColor];
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient = CGGradientCreateWithColors(space, (CFArrayRef)grays, NULL);
        CGContextDrawLinearGradient(context.CGContext, gradient, CGPointZero, CGPointMake(0, side), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
        if (initials.length) {
            UIFontDescriptor *rounded = [[UIFont systemFontOfSize:side * .45 weight:UIFontWeightMedium].fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
            NSDictionary *style = @{NSFontAttributeName: [UIFont fontWithDescriptor:rounded size:0], NSForegroundColorAttributeName: UIColor.whiteColor};
            CGSize size = [initials sizeWithAttributes:style];
            [initials drawAtPoint:CGPointMake((side - size.width) / 2, (side - size.height) / 2) withAttributes:style];
        } else {
            UIImage *person = [[UIImage systemImageNamed:@"person.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:side * .55]] imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
            [person drawAtPoint:CGPointMake((side - person.size.width) / 2, (side - person.size.height) / 2)];
        }
    }];
    [pictures setObject:picture forKey:key];
    return picture;
}

UIImage *FMSLookPicture(NSDictionary *look, CGFloat side) {
    BOOL named = ![look[@"who"] isEqual:FMSUnknownPerson];
    return FMSPicture(named ? look[@"who"] : nil, named ? look[@"name"] : nil, side);
}

#pragma mark - Boxes

static const CGFloat FMSBoxMargin = 16, FMSIconSide = 98 / 3.0;

static UILabel *FMSLabel(UIFontTextStyle style, UIColor *color) {
    UILabel *label = [UILabel new];
    label.font = [UIFont preferredFontForTextStyle:style];
    label.textColor = color;
    label.numberOfLines = 0;
    label.adjustsFontForContentSizeCategory = YES;
    return label;
}

static UIView *FMSLine(void) {
    UIView *line = [UIView new];
    line.backgroundColor = UIColor.quaternaryLabelColor;
    line.translatesAutoresizingMaskIntoConstraints = NO;
    [line.heightAnchor constraintEqualToConstant:1 / UIScreen.mainScreen.scale].active = YES;
    return line;
}

static UIImage *FMSIcon(NSString *name, UIColor *color) {
    UIImage *symbol = [[UIImage systemImageNamed:name withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold]] imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    CGRect circle = CGRectMake(0, 0, FMSIconSide, FMSIconSide);
    return [[[UIGraphicsImageRenderer alloc] initWithSize:circle.size] imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
        [color setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectInset(circle, 2, 2)] fill]; // apples have this much room around them
        [symbol drawAtPoint:CGPointMake((FMSIconSide - symbol.size.width) / 2, (FMSIconSide - symbol.size.height) / 2)];
    }];
}

static BOOL FMSIsLargeText(UIView *view) {
    return UIContentSizeCategoryIsAccessibilityCategory(view.traitCollection.preferredContentSizeCategory);
}

@implementation FMSBox {
    UILabel *_value;
    UIStackView *_header;
}

- (instancetype)initWithSymbol:(NSString *)symbol color:(UIColor *)color title:(NSString *)title {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.backgroundColor = [UIColor colorWithDynamicProvider:^(UITraitCollection *traits) { return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? UIColor.tertiarySystemFillColor : UIColor.whiteColor; }];
    self.layer.cornerRadius = 10;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;

    UIImageView *icon = [[UIImageView alloc] initWithImage:FMSIcon(symbol, color)];
    UILabel *name = FMSLabel(UIFontTextStyleHeadline, UIColor.labelColor);
    name.text = title;
    name.accessibilityTraits |= UIAccessibilityTraitHeader;
    _value = FMSLabel(UIFontTextStyleBody, UIColor.secondaryLabelColor);
    [name setContentHuggingPriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];
    _header = [[UIStackView alloc] initWithArrangedSubviews:@[name, _value]];
    _rows = [UIStackView new];
    _rows.axis = UILayoutConstraintAxisVertical;
    UIView *line = FMSLine();
    for (UIView *view in @[icon, _header, line, _rows]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:view];
    }
    NSLayoutConstraint *bottom = [_rows.bottomAnchor constraintEqualToAnchor:self.bottomAnchor];
    bottom.priority = 999; // a stack view hides it by making it 0 high
    [NSLayoutConstraint activateConstraints:@[
        [icon.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:FMSBoxMargin], [icon.topAnchor constraintEqualToAnchor:self.topAnchor constant:13],
        [_header.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:FMSBoxMargin], [_header.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-FMSBoxMargin],
        [_header.topAnchor constraintEqualToAnchor:icon.bottomAnchor constant:50 / 3.0],
        [line.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:FMSBoxMargin], [line.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [line.topAnchor constraintEqualToAnchor:_header.bottomAnchor constant:16],
        [_rows.topAnchor constraintEqualToAnchor:line.bottomAnchor], bottom,
        [_rows.leadingAnchor constraintEqualToAnchor:self.leadingAnchor], [_rows.trailingAnchor constraintEqualToAnchor:self.trailingAnchor]]];
    [self placeValue];
    return self;
}

- (void)placeValue {
    BOOL large = FMSIsLargeText(self);
    _header.axis = large ? UILayoutConstraintAxisVertical : UILayoutConstraintAxisHorizontal;
    _header.alignment = large ? UIStackViewAlignmentFill : UIStackViewAlignmentFirstBaseline;
    _header.spacing = large ? 2 : 12;
    _value.textAlignment = large ? NSTextAlignmentNatural : self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft ? NSTextAlignmentLeft : NSTextAlignmentRight;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self placeValue];
}

- (NSString *)value { return _value.text; }
- (void)setValue:(NSString *)value { _value.text = value; }

@end

@implementation FMSRow {
    UIStackView *_line, *_text;
    UIImageView *_arrow;
    UIView *_separator;
}

@synthesize toggle = _toggle;

+ (instancetype)rowWithTitle:(NSString *)title {
    FMSRow *row = [self new];
    row.title.text = title;
    return row;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _picture = [UIImageView new];
    _picture.hidden = YES;
    _title = FMSLabel(UIFontTextStyleBody, UIColor.labelColor);
    _detail = FMSLabel(UIFontTextStyleSubheadline, UIColor.secondaryLabelColor);
    _value = FMSLabel(UIFontTextStyleBody, UIColor.secondaryLabelColor);
    UIImageSymbolConfiguration *small = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleBody scale:UIImageSymbolScaleSmall];
    _arrow = [[UIImageView alloc] initWithImage:[[UIImage systemImageNamed:@"chevron.forward" withConfiguration:small] imageByApplyingSymbolConfiguration:[UIImageSymbolConfiguration configurationWithWeight:UIImageSymbolWeightSemibold]]];
    _arrow.tintColor = UIColor.tertiaryLabelColor;
    _arrow.hidden = YES;
    for (UIView *view in @[_arrow, _picture]) {
        [view setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [view setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    }
    _text = [[UIStackView alloc] initWithArrangedSubviews:@[_title, _detail]];
    _text.axis = UILayoutConstraintAxisVertical;
    _text.spacing = 2;
    _line = [[UIStackView alloc] initWithArrangedSubviews:@[_picture, _text, _value, _arrow]];
    _line.alignment = UIStackViewAlignmentCenter;
    _line.spacing = 10;
    _separator = FMSLine();
    _line.translatesAutoresizingMaskIntoConstraints = NO;
    _line.userInteractionEnabled = NO;
    [self addSubview:_line];
    [self addSubview:_separator];
    NSLayoutConstraint *height = [self.heightAnchor constraintGreaterThanOrEqualToConstant:154 / 3.0];
    NSLayoutConstraint *top = [_line.topAnchor constraintGreaterThanOrEqualToAnchor:self.topAnchor constant:10];
    height.priority = top.priority = 999; // a stack view hides it by making it 0 high
    [NSLayoutConstraint activateConstraints:@[height, top,
        [_line.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:FMSBoxMargin], [_line.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-FMSBoxMargin],
        [_line.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [_separator.leadingAnchor constraintEqualToAnchor:_text.leadingAnchor], [_separator.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_separator.bottomAnchor constraintEqualToAnchor:self.bottomAnchor]]];
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    self.isAccessibilityElement = YES;
    [self placeValue];
    return self;
}

- (void)placeValue {
    BOOL large = FMSIsLargeText(self);
    [_value setContentHuggingPriority:large ? UILayoutPriorityDefaultLow : UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_value setContentCompressionResistancePriority:large ? UILayoutPriorityDefaultHigh : UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    if (large) [_text addArrangedSubview:_value];
    else [_line insertArrangedSubview:_value atIndex:[_line.arrangedSubviews indexOfObject:_text] + 1];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (![self.traitCollection.preferredContentSizeCategory isEqual:previous.preferredContentSizeCategory]) [self placeValue];
}

- (UISwitch *)toggle {
    if (_toggle) return _toggle;
    _toggle = [UISwitch new];
    [_line addArrangedSubview:_toggle];
    _line.userInteractionEnabled = YES;
    self.isAccessibilityElement = NO;
    [_toggle setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [_toggle setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    return _toggle;
}

- (void)textChanged {
    _detail.hidden = !_detail.text.length;
    _value.hidden = !_value.text.length;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    if (_detail.hidden == (_detail.text.length > 0) || _value.hidden == (_value.text.length > 0)) [self textChanged];
    _toggle.accessibilityLabel = _title.text;
    [super layoutSubviews];
}

- (void)setShowsArrow:(BOOL)shows { _arrow.hidden = !shows; }
- (BOOL)showsArrow { return !_arrow.hidden; }
- (void)setHidesLine:(BOOL)hides { _separator.hidden = hides; }
- (BOOL)hidesLine { return _separator.hidden; }

- (void)tapped { if (self.action) self.action(); }

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    UIColor *color = highlighted && self.action ? UIColor.quaternarySystemFillColor : nil;
    [UIView animateWithDuration:highlighted ? 0 : .3 animations:^{ self.backgroundColor = color; }];
}

- (UIAccessibilityTraits)accessibilityTraits { return self.action ? UIAccessibilityTraitButton : UIAccessibilityTraitStaticText; }
- (NSString *)accessibilityLabel {
    NSMutableArray *parts = [NSMutableArray array];
    for (UILabel *label in @[_title, _detail, _value]) if (label.text.length) [parts addObject:label.text];
    return [parts componentsJoinedByString:@", "];
}
- (BOOL)accessibilityActivate {
    if (!self.action) return NO;
    self.action();
    return YES;
}

@end

#pragma mark - Chart

@implementation FMSWeekChart {
    NSMutableArray<UIView *> *_bars;
    NSMutableArray<UILabel *> *_letters;
}

static const CGFloat FMSBarHeight = 56, FMSEmptyBar = 4;

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _bars = [NSMutableArray array];
    _letters = [NSMutableArray array];
    for (int i = 0; i < 7; i++) {
        UIView *bar = [UIView new];
        bar.layer.cornerCurve = kCACornerCurveContinuous;
        UILabel *letter = [UILabel new];
        letter.font = [UIFont systemFontOfSize:12];
        letter.textColor = UIColor.secondaryLabelColor;
        letter.textAlignment = NSTextAlignmentCenter;
        [_bars addObject:bar];
        [_letters addObject:letter];
        [self addSubview:bar];
        [self addSubview:letter];
    }
    self.isAccessibilityElement = YES;
    return self;
}

- (CGSize)intrinsicContentSize { return CGSizeMake(UIViewNoIntrinsicMetric, 14 + FMSBarHeight + 6 + 15 + 12); }

- (void)setDays:(NSArray<NSNumber *> *)days {
    _days = [days copy];
    NSCalendar *calendar = NSCalendar.currentCalendar;
    NSMutableArray *said = [NSMutableArray array];
    for (NSUInteger i = 0; i < 7; i++) {
        NSDate *day = [calendar dateByAddingUnit:NSCalendarUnitDay value:(NSInteger)i - 6 toDate:NSDate.date options:0];
        NSInteger weekday = [calendar component:NSCalendarUnitWeekday fromDate:day] - 1;
        _letters[i].text = calendar.veryShortStandaloneWeekdaySymbols[weekday];
        NSInteger looks = days[i].integerValue;
        _bars[i].backgroundColor = !looks ? UIColor.quaternaryLabelColor : i == 6 ? UIColor.systemIndigoColor : [UIColor.systemIndigoColor colorWithAlphaComponent:.4];
        [said addObject:[NSString stringWithFormat:@"%@ %ld", calendar.standaloneWeekdaySymbols[weekday], (long)looks]];
    }
    self.accessibilityLabel = @"Looks in the last seven days";
    self.accessibilityValue = [said componentsJoinedByString:@", "];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat most = MAX(1, [[_days valueForKeyPath:@"@max.self"] doubleValue]);
    CGFloat slot = (self.bounds.size.width - 2 * FMSBoxMargin + 14) / 7; // the outer bars end where the text does
    BOOL mirrored = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    for (NSUInteger i = 0; i < 7; i++) {
        CGFloat x = FMSBoxMargin + slot * (mirrored ? 6 - i : i), looks = i < _days.count ? _days[i].doubleValue : 0;
        CGFloat height = looks ? MAX(8, FMSBarHeight * looks / most) : FMSEmptyBar;
        _bars[i].frame = CGRectMake(x, 14 + FMSBarHeight - height, slot - 14, height);
        _letters[i].frame = CGRectMake(x, 14 + FMSBarHeight + 6, slot - 14, 15);
        _bars[i].layer.cornerRadius = MIN(4, height / 2);
    }
}

@end
