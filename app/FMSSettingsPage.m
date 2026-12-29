#import "FMSPages.h"
#import "FMSViews.h"

#pragma mark - Big Heads

@interface FMSHeadsCell : FMSCell
- (void)setBig:(BOOL)big animated:(BOOL)animated;
@end

@implementation FMSHeadsCell {
    CALayer *_map;
    NSMutableArray<UIView *> *_heads;
    NSArray<NSNumber *> *_sizes;
}

static const CGFloat FMSHeadsHeight = 122;

static UIView *FMSHead(UIImage *face) {
    UIView *head = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 44, 44)];
    head.backgroundColor = UIColor.whiteColor;
    head.layer.cornerRadius = 22;
    head.layer.shadowOpacity = .2;
    head.layer.shadowRadius = 3;
    head.layer.shadowOffset = CGSizeMake(0, 1);
    head.layer.shadowPath = [UIBezierPath bezierPathWithOvalInRect:head.bounds].CGPath;
    UIImageView *picture = [[UIImageView alloc] initWithImage:face];
    picture.frame = CGRectInset(head.bounds, 2, 2);
    picture.contentMode = UIViewContentModeScaleAspectFill;
    [head addSubview:picture];
    return head;
}

static NSArray<UIImage *> *FMSSampleFaces(NSUInteger count) {
    NSMutableArray<NSString *> *faces = [@[@"👩🏻‍🦰", @"👨🏾‍🦱", @"👵🏼", @"🧔🏽", @"👱🏼‍♀️", @"👩🏿‍🦱", @"👴🏻", @"👧🏽", @"👨🏻‍🎤", @"👩🏽‍🚀", @"🕵🏼‍♂️", @"🧕🏽"] mutableCopy];
    NSMutableArray<UIColor *> *colors = [@[UIColor.systemPinkColor, UIColor.systemOrangeColor, UIColor.systemYellowColor, UIColor.systemMintColor, UIColor.systemBlueColor, UIColor.systemPurpleColor] mutableCopy];
    NSMutableArray<UIImage *> *pictures = [NSMutableArray array];
    CGRect circle = CGRectMake(0, 0, 80, 80);
    for (NSUInteger i = 0; i < count; i++) {
        NSString *face = faces[arc4random_uniform((uint32_t)faces.count)];
        UIColor *color = colors[arc4random_uniform((uint32_t)colors.count)];
        [faces removeObject:face];
        [colors removeObject:color];
        [pictures addObject:[[[UIGraphicsImageRenderer alloc] initWithSize:circle.size] imageWithActions:^(UIGraphicsImageRendererContext *context) {
            [[UIBezierPath bezierPathWithOvalInRect:circle] addClip];
            [UIColor.whiteColor setFill];
            [context fillRect:circle];
            [[color colorWithAlphaComponent:.4] setFill];
            UIRectFillUsingBlendMode(circle, kCGBlendModeNormal);
            NSDictionary *style = @{NSFontAttributeName: [UIFont systemFontOfSize:52]};
            CGSize size = [face sizeWithAttributes:style];
            [face drawAtPoint:CGPointMake((80 - size.width) / 2, (80 - size.height) / 2) withAttributes:style];
        }]];
    }
    return pictures;
}

- (instancetype)initWithStyle:(__unused UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier])) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    self.contentView.clipsToBounds = YES;
    _map = [CALayer layer];
    [self.contentView.layer addSublayer:_map];
    _heads = [NSMutableArray array];
    NSArray<FMSPerson *> *people = FMSLooks.shared.mostCurious;
    if (people.firstObject.headSize > 1) {
        NSMutableArray *sizes = [NSMutableArray array];
        for (FMSPerson *person in [people subarrayWithRange:NSMakeRange(0, MIN(people.count, 3))]) {
            [_heads addObject:FMSHead(FMSLookPicture(person.looks.firstObject, 80))];
            [sizes addObject:@(person.headSize)];
        }
        _sizes = sizes;
    } else { // nobody would change yet so show what will happen
        for (UIImage *face in FMSSampleFaces(3)) [_heads addObject:FMSHead(face)];
        _sizes = @[@1.8, @1.4, @1];
    }
    for (UIView *head in _heads) [self.contentView addSubview:head];
    NSLayoutConstraint *height = [self.contentView.heightAnchor constraintEqualToConstant:FMSHeadsHeight];
    height.priority = 999;
    height.active = YES;
    self.isAccessibilityElement = NO;
    self.accessibilityElementsHidden = YES;
    return self;
}

- (void)setBig:(BOOL)big animated:(BOOL)animated {
    void (^resize)(void) = ^{
        for (NSUInteger i = 0; i < self->_heads.count; i++) {
            CGFloat size = big ? self->_sizes[i].doubleValue : 1;
            self->_heads[i].transform = CGAffineTransformMakeScale(size, size);
        }
    };
    if (!animated || UIAccessibilityIsReduceMotionEnabled()) resize();
    else [UIView animateWithDuration:.55 delay:0 usingSpringWithDamping:.55 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:resize completion:nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    if (!CGSizeEqualToSize(_map.frame.size, size)) [self drawMap:size];
    static const CGPoint all[] = {{.5, .52}, {.8, .5}, {.2, .54}}, pair[] = {{.35, .52}, {.67, .5}}; // the biggest first
    for (NSUInteger i = 0; i < _heads.count; i++) {
        CGPoint place = _heads.count == 2 ? pair[i] : all[i];
        _heads[i].center = CGPointMake(size.width * place.x, size.height * place.y);
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (_map.frame.size.width) [self drawMap:_map.frame.size];
}

- (void)drawMap:(CGSize)size {
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    UIColor *(^gray)(CGFloat) = ^(CGFloat white) { return [UIColor colorWithWhite:white alpha:1]; };
    UIColor *land = dark ? gray(.17) : [UIColor colorWithRed:.95 green:.94 blue:.91 alpha:1];
    UIColor *park = dark ? [UIColor colorWithRed:.14 green:.24 blue:.17 alpha:1] : [UIColor colorWithRed:.81 green:.91 blue:.76 alpha:1];
    UIColor *water = dark ? [UIColor colorWithRed:.12 green:.2 blue:.3 alpha:1] : [UIColor colorWithRed:.66 green:.84 blue:.95 alpha:1];
    UIColor *road = dark ? gray(.29) : UIColor.whiteColor, *highway = dark ? [UIColor colorWithRed:.45 green:.36 blue:.17 alpha:1] : [UIColor colorWithRed:1 green:.85 blue:.54 alpha:1];
    CGFloat width = size.width, height = size.height;
    UIImage *image = [[[UIGraphicsImageRenderer alloc] initWithSize:size] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [land setFill];
        [context fillRect:(CGRect){CGPointZero, size}];
        [park setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(-20, height * .62, width * .3, height) cornerRadius:14] fill];
        [water setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(width * .72, -height * .75, width * .5, height * 1.1)] fill];
        void (^line)(CGPoint, CGPoint, CGFloat, UIColor *) = ^(CGPoint from, CGPoint to, CGFloat thickness, UIColor *color) {
            UIBezierPath *path = [UIBezierPath bezierPath];
            [path moveToPoint:CGPointMake(from.x * width, from.y * height)];
            [path addLineToPoint:CGPointMake(to.x * width, to.y * height)];
            path.lineWidth = thickness;
            [color setStroke];
            [path stroke];
        };
        line(CGPointMake(0, .34), CGPointMake(1, .02), 5, road);
        line(CGPointMake(0, .8), CGPointMake(1, .52), 7, road);
        line(CGPointMake(.1, 0), CGPointMake(.07, 1), 3, road);
        line(CGPointMake(.36, 0), CGPointMake(.31, 1), 6, road);
        line(CGPointMake(.66, 0), CGPointMake(.7, 1), 4, road);
        line(CGPointMake(.9, 0), CGPointMake(.95, 1), 3, road);
        line(CGPointMake(.4, 0), CGPointMake(.62, 1), 8, highway);
    }];
    [CATransaction begin];
    CATransaction.disableActions = YES;
    _map.frame = (CGRect){CGPointZero, size};
    _map.contents = (id)image.CGImage;
    [CATransaction commit];
}

@end

#pragma mark - Source code

@interface FMSGitHubCell : FMSCell
@end

@implementation FMSGitHubCell {
    UIImageView *_picture;
    UIActivityIndicatorView *_spinner;
    NSURLSessionTask *_task;
    int _failures;
}

static UIImage *FMSGitHubPicture;
static BOOL FMSGitHubPictureIsCurrent;

- (instancetype)initWithStyle:(__unused UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier])) return nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:nil usingBlock:^(__unused NSNotification *note) { FMSGitHubPictureIsCurrent = NO; }];
    });
    UILabel *title = [UILabel new];
    title.text = @"GitHub";
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    title.adjustsFontForContentSizeCategory = YES;
    title.textColor = UIColor.systemBlueColor;
    _picture = [UIImageView new];
    _picture.layer.cornerRadius = 7;
    _picture.layer.cornerCurve = kCACornerCurveContinuous;
    _picture.clipsToBounds = YES;
    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    for (UIView *view in @[_picture, _spinner, title]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:view];
    }
    UILayoutGuide *margins = self.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_picture.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor], [_picture.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        [_picture.widthAnchor constraintEqualToConstant:29], [_picture.heightAnchor constraintEqualToConstant:29],
        [_spinner.centerXAnchor constraintEqualToAnchor:_picture.centerXAnchor], [_spinner.centerYAnchor constraintEqualToAnchor:_picture.centerYAnchor],
        [title.leadingAnchor constraintEqualToAnchor:_picture.trailingAnchor constant:15], [title.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
        [title.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:12], [title.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-12]]];
    self.accessibilityTraits |= UIAccessibilityTraitButton;
    self.accessibilityLabel = title.text;
    self.isAccessibilityElement = YES;
    self.action = ^{ [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"https://github.com/shalamand3r/FindMyStalker"] options:@{} completionHandler:nil]; };
    [self show];
    return self;
}

- (void)show {
    _picture.image = FMSGitHubPicture;
    FMSGitHubPicture ? [_spinner stopAnimating] : [_spinner startAnimating];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self load];
}

- (void)load {
    if (FMSGitHubPictureIsCurrent || _task) return;
    NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    configuration.URLCache = nil;
    configuration.HTTPCookieStorage = nil;
    configuration.waitsForConnectivity = YES;
    configuration.timeoutIntervalForRequest = 15;
    configuration.timeoutIntervalForResource = 60;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:configuration];
    __weak typeof(self) weakSelf = self;
    _task = [session dataTaskWithURL:[NSURL URLWithString:@"https://github.com/shalamand3r.png?size=120"] completionHandler:^(NSData *data, __unused NSURLResponse *response, NSError *error) {
        UIImage *picture = data && !error ? [UIImage imageWithData:data] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf loaded:picture]; });
    }];
    [_task resume];
    [session finishTasksAndInvalidate];
}

- (void)loaded:(UIImage *)picture {
    _task = nil;
    if (picture) {
        FMSGitHubPicture = picture;
        FMSGitHubPictureIsCurrent = YES;
        [self show];
        return;
    }
    _failures = MIN(_failures + 1, 5);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (1 << _failures) * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (weakSelf.window) [weakSelf load];
    });
}

- (void)dealloc { [_task cancel]; }

@end

#pragma mark - Disguise As

@interface UIImage (FindMyStalker)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)identifier format:(int)format scale:(CGFloat)scale;
@end

@implementation FMSDisguisePage {
    NSArray<NSDictionary *> *_found, *_apps; // the ones to show nil until their icons are there
    NSDictionary<NSString *, UIImage *> *_icons;
    NSMutableDictionary<NSString *, FMSCell *> *_choices; // by identifier empty for none
}

- (void)viewDidLoad {
    self.title = @"Disguise As";
    [super viewDidLoad];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(found) name:FMSLooksFound object:nil];
    [self found];
    [FMSLooks.shared find:FMSFindApps];
}

- (void)looksChanged {}

- (void)found {
    NSArray<NSDictionary *> *found = FMSReadFound(@"apps");
    if ([found isEqual:_found]) return;
    _found = found;
    NSString *chosen = FMSPreferences.current.disguise;
    CGFloat scale = UIScreen.mainScreen.scale;
    if (![UIImage respondsToSelector:@selector(_applicationIconImageForBundleIdentifier:format:scale:)]) return [self show:found icons:nil of:found];
    __weak typeof(self) page = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *blank = UIImagePNGRepresentation([UIImage _applicationIconImageForBundleIdentifier:@"none" format:0 scale:scale]);
        NSMutableArray *apps = [NSMutableArray array];
        NSMutableDictionary *icons = [NSMutableDictionary dictionary];
        for (NSDictionary *app in found) {
            UIImage *icon = [UIImage _applicationIconImageForBundleIdentifier:app[@"id"] format:0 scale:scale];
            if ((!icon || [UIImagePNGRepresentation(icon) isEqual:blank]) && ![app[@"id"] isEqual:chosen]) continue; // looks like no app at all
            [apps addObject:app];
            icons[app[@"id"]] = icon;
        }
        dispatch_async(dispatch_get_main_queue(), ^{ [page show:apps icons:icons of:found]; });
    });
}

- (void)show:(NSArray<NSDictionary *> *)apps icons:(NSDictionary<NSString *, UIImage *> *)icons of:(NSArray *)found {
    if (found != _found) return; // there is a newer list
    _apps = apps;
    _icons = icons;
    [self reload];
}

- (FMSCell *)choice:(NSString *)identifier name:(NSString *)name {
    __weak typeof(self) page = self;
    FMSCell *cell = [FMSCell buttonWithTitle:name color:UIColor.labelColor action:^{ [page choose:identifier]; }];
    UIListContentConfiguration *content = (id)cell.contentConfiguration;
    content.image = _icons[identifier];
    cell.contentConfiguration = content;
    return _choices[identifier] = cell;
}

- (void)reload {
    _choices = [NSMutableDictionary dictionary];
    NSMutableArray *shown = [NSMutableArray array], *hidden = [NSMutableArray array];
    for (NSDictionary *app in _apps) [([app[@"hidden"] isEqual:@YES] ? hidden : shown) addObject:[self choice:app[@"id"] name:app[@"name"]]];
    NSMutableArray *sections = [NSMutableArray arrayWithObject:[FMSSection header:nil cells:@[[self choice:@"" name:@"None"]] footer:@"Alerts get the app’s name and icon, and only say “Tap to see more.” Tapping one still opens Find My."]];
    if (shown.count) [sections addObject:[FMSSection header:@"Apps" cells:shown footer:nil]];
    if (hidden.count) [sections addObject:[FMSSection header:@"Hidden Apps" cells:hidden footer:@"These come with iOS, but aren’t on your Home Screen."]];
    self.sections = sections;
    [self showChoice];
    [super reload];
}

- (void)showChoice {
    NSString *chosen = FMSPreferences.current.disguise;
    if (_apps && !_choices[chosen]) chosen = @""; // it isnt installed anymore
    for (NSString *identifier in _choices) {
        BOOL isChosen = [identifier isEqual:chosen];
        FMSCell *cell = _choices[identifier];
        cell.accessoryType = isChosen ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        if (isChosen) cell.accessibilityTraits |= UIAccessibilityTraitSelected;
        else cell.accessibilityTraits &= ~UIAccessibilityTraitSelected;
    }
}

- (void)choose:(NSString *)identifier {
    [FMSLooks.shared setSetting:@"Disguise" to:identifier];
    [self showChoice];
}

@end

#pragma mark - Look Settings

@implementation FMSSettingsPage {
    FMSCell *_disguise;
}

- (void)viewDidLoad {
    self.title = @"Look Settings";
    [super viewDidLoad];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(showDisguise) name:FMSLooksFound object:nil];
    [FMSLooks.shared find:FMSFindApps];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self showDisguise];
}

- (void)showDisguise {
    NSString *name = @"None", *chosen = FMSPreferences.current.disguise;
    if (chosen.length) for (NSDictionary *app in FMSReadFound(@"apps")) if ([app[@"id"] isEqual:chosen]) name = app[@"name"];
    UIListContentConfiguration *content = (id)_disguise.contentConfiguration;
    content.secondaryText = name;
    _disguise.contentConfiguration = content;
}

- (void)looksChanged {}

- (FMSCell *)alertSwitch:(NSString *)title key:(NSString *)key {
    return [FMSCell switchWithTitle:title on:[[FMSPreferences.current valueForKeyName:key] boolValue] changed:^(UISwitch *toggle) { [FMSLooks.shared setSetting:key to:@(toggle.on)]; }];
}

- (void)reload {
    FMSPreferences *preferences = FMSPreferences.current;
    FMSHeadsCell *heads = [FMSHeadsCell new];
    [heads setBig:preferences.bigHeads animated:NO];
    __weak typeof(self) page = self;
    _disguise = [FMSCell buttonWithTitle:@"Disguise As" color:UIColor.labelColor action:^{ [page.navigationController pushViewController:[FMSDisguisePage new] animated:YES]; }];
    _disguise.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    [self showDisguise];
    self.sections = @[
        [FMSSection header:@"Alert Me About" cells:@[
            [self alertSwitch:@"Live Looks" key:@"LiveAlerts"], [self alertSwitch:@"Device Looks" key:@"DeviceAlerts"]]
            footer:@"You’re alerted when someone picks you, or one of your devices, in Find My."],
        [FMSSection header:nil cells:@[[self alertSwitch:@"Hide Names" key:@"HideNames"]] footer:@"Alerts say “Someone” instead of their name, in case others can see your screen. Look History still shows who it was."],
        [FMSSection header:nil cells:@[_disguise] footer:@"Makes alerts look like they’re from another app."],
        [FMSSection header:nil cells:@[[self waitCell:preferences.cooldown]] footer:@"How long to wait before alerting you about the same person again."],
        [FMSSection header:nil cells:@[[FMSCell switchWithTitle:@"Save My Location" on:preferences.saveLocation changed:^(UISwitch *toggle) { [page saveLocationChanged:toggle]; }]]
            footer:@"Remembers where you were, so you can see what they saw. Saved only on this iPhone."],
        [FMSSection header:nil cells:@[heads, [FMSCell switchWithTitle:@"Big Heads" on:preferences.bigHeads changed:^(UISwitch *toggle) {
            [heads setBig:toggle.on animated:YES];
            [FMSLooks.shared setSetting:@"BigHeads" to:@(toggle.on)];
        }]] footer:@"The more someone looks, the bigger they get on the map."],
        [FMSSection header:nil cells:@[[FMSCell buttonWithTitle:@"Customize Find My Notifications" color:UIColor.systemBlueColor action:^{ [page openNotificationSettings]; }]] footer:nil],
        [FMSSection header:@"Source Code" cells:@[[FMSGitHubCell new]] footer:nil]];
    [super reload];
}

- (FMSCell *)waitCell:(NSTimeInterval)current {
    NSArray<NSNumber *> *waits = @[@60, @300, @900, @1800, @3600, @86400];
    NSArray<NSString *> *titles = @[@"1 Minute", @"5 Minutes", @"15 Minutes", @"30 Minutes", @"1 Hour", @"1 Day"];
    NSMutableArray *choices = [NSMutableArray array];
    __block __weak UIButton *chosen = nil;
    for (NSUInteger i = 0; i < waits.count; i++) {
        UIAction *choice = [UIAction actionWithTitle:titles[i] image:nil identifier:nil handler:^(__unused UIAction *action) {
            [FMSLooks.shared setSetting:@"Cooldown" to:waits[i]];
            dispatch_async(dispatch_get_main_queue(), ^{ // the title has changed by then
                chosen.accessibilityValue = titles[i];
                if ([chosen.superview isKindOfClass:UIStackView.class]) return; // that makes room itself
                chosen.bounds = (CGRect){CGPointZero, chosen.intrinsicContentSize};
                [chosen.superview setNeedsLayout];
            });
        }];
        choice.state = waits[i].doubleValue == current ? UIMenuElementStateOn : UIMenuElementStateOff;
        [choices addObject:choice];
    }
    UIButtonConfiguration *look = UIButtonConfiguration.plainButtonConfiguration;
    look.contentInsets = NSDirectionalEdgeInsetsMake(6, 8, 6, 0);
    look.baseForegroundColor = UIColor.secondaryLabelColor;
    look.titleLineBreakMode = NSLineBreakByTruncatingTail;
    UIButton *button = [UIButton buttonWithConfiguration:look primaryAction:nil];
    chosen = button;
    button.menu = [UIMenu menuWithChildren:choices];
    button.showsMenuAsPrimaryAction = YES;
    button.changesSelectionAsPrimaryAction = YES;
    button.accessibilityLabel = @"Alert Again After";
    NSUInteger now = [waits indexOfObject:@(current)];
    if (now != NSNotFound) button.accessibilityValue = titles[now];
    FMSCell *cell = [FMSCell cellWithTitle:@"Alert Again After" value:nil];
    if (!UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory)) {
        [button sizeToFit];
        cell.accessoryView = button;
        return cell;
    }
    UILabel *title = [UILabel new];
    title.text = @"Alert Again After";
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    title.adjustsFontForContentSizeCategory = YES;
    title.numberOfLines = 0;
    look.contentInsets = NSDirectionalEdgeInsetsMake(6, 0, 6, 0);
    button.configuration = look;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[title, button]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentLeading;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    cell.contentConfiguration = nil;
    [cell.contentView addSubview:stack];
    UILayoutGuide *margins = cell.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor], [stack.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:margins.topAnchor], [stack.bottomAnchor constraintEqualToAnchor:margins.bottomAnchor]]];
    return cell;
}

- (void)saveLocationChanged:(UISwitch *)toggle {
    [FMSLooks.shared setSetting:@"SaveLocation" to:@(toggle.on)];
    if (toggle.on) return;
    for (NSDictionary *look in FMSLooks.shared.all) {
        if (!FMSLookPlace(look, NULL, NULL)) continue;
        FMSAsk(self, toggle, @"Locations already in your history stay until you remove them.", @"Remove Saved Locations", @"Keep", ^{ [FMSLooks.shared edit:^(NSString *path) { FMSForgetPlaces(path); }]; });
        return;
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (previous && ![self.traitCollection.preferredContentSizeCategory isEqual:previous.preferredContentSizeCategory]) [self reload]; // the button keeps its size otherwise
}

- (void)openNotificationSettings {
    NSString *address = @"prefs:root=NOTIFICATIONS_ID&path=com.apple.findmy"; // what find mys own button opens
    if (@available(iOS 15.4, *)) address = UIApplicationOpenNotificationSettingsURLString;
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:address] options:@{} completionHandler:nil];
}

@end
