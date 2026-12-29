#import "FMSPages.h"
#import "FMSViews.h"
#import <CoreLocation/CoreLocation.h>
#import <MapKit/MapKit.h>

#pragma mark - Shared

void FMSOpenPage(FMSPage *page, UIView *from) {
    UIViewController *top = from.window.rootViewController;
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    __weak UIViewController *weakPage = page;
    page.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone primaryAction:[UIAction actionWithHandler:^(__unused UIAction *action) { [weakPage dismissViewControllerAnimated:YES completion:nil]; }]];
    [top presentViewController:[[UINavigationController alloc] initWithRootViewController:page] animated:YES completion:nil];
}

void FMSClosePage(UIWindow *window) {
    for (UIViewController *below = window.rootViewController; below.presentedViewController; below = below.presentedViewController) {
        UINavigationController *shown = (id)below.presentedViewController;
        if (![shown isKindOfClass:UINavigationController.class] || ![shown.viewControllers.firstObject isKindOfClass:FMSPage.class]) continue;
        [below dismissViewControllerAnimated:NO completion:nil];
        return;
    }
}

void FMSAsk(UIViewController *page, id source, NSString *question, NSString *action, NSString *otherwise, dispatch_block_t handler) {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:nil message:question preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:action style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *chosen) { handler(); }]];
    [sheet addAction:[UIAlertAction actionWithTitle:otherwise style:UIAlertActionStyleCancel handler:nil]];
    if ([source isKindOfClass:UIBarButtonItem.class]) {
        sheet.popoverPresentationController.barButtonItem = source;
    } else {
        UIView *view = source ?: page.view;
        sheet.popoverPresentationController.sourceView = view;
        sheet.popoverPresentationController.sourceRect = view.bounds;
    }
    [page presentViewController:sheet animated:YES completion:nil];
}

@implementation FMSPage {
    BOOL _behind, _quiet;
}

- (instancetype)init { return [super initWithStyle:UITableViewStyleInsetGrouped]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.backButtonDisplayMode = UINavigationItemBackButtonDisplayModeMinimal;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(looksChanged) name:FMSLooksChanged object:nil];
    [self reload];
}

- (void)viewWillAppear:(BOOL)animated {
    if (_behind) [self catchUp]; // first so the row that led away still lets go of its highlight
    [super viewWillAppear:animated];
}

- (void)looksChanged {
    if (self.viewIfLoaded.window && !self.tableView.editing && !_quiet) [self catchUp];
    else _behind = YES;
}

- (void)catchUp {
    _behind = NO;
    NSIndexPath *selected = self.tableView.indexPathForSelectedRow;
    [self reload];
    if (selected && selected.section < self.tableView.numberOfSections && selected.row < [self.tableView numberOfRowsInSection:selected.section]) {
        [self.tableView selectRowAtIndexPath:selected animated:NO scrollPosition:UITableViewScrollPositionNone];
    }
}

- (void)quietly:(dispatch_block_t)work {
    _quiet = YES;
    work();
    _quiet = NO;
}

- (void)tableView:(__unused UITableView *)table didEndEditingRowAtIndexPath:(__unused NSIndexPath *)place {
    if (!_behind) return;
    __weak typeof(self) page = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC * 6 / 10), dispatch_get_main_queue(), ^{ [page catchUpIfBehind]; });
}

- (void)catchUpIfBehind { if (_behind) [self looksChanged]; }

- (void)reload { [self.tableView reloadData]; }

- (void)showEmpty:(BOOL)empty {
    self.tableView.backgroundView = nil;
    if (!empty) return;
    UIImageView *image = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"eye" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:48]]];
    image.tintColor = UIColor.secondaryLabelColor;
    UILabel *heading = [UILabel new], *sentence = [UILabel new];
    heading.text = @"No Looks Yet";
    heading.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleTitle2] scaledFontForFont:[UIFont systemFontOfSize:22 weight:UIFontWeightBold]];
    sentence.text = @"When someone picks you in Find My, it appears here.";
    sentence.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    sentence.textColor = UIColor.secondaryLabelColor;
    heading.textAlignment = sentence.textAlignment = NSTextAlignmentCenter;
    heading.numberOfLines = sentence.numberOfLines = 0;
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[image, heading, sentence]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 3;
    [stack setCustomSpacing:15 afterView:image];
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *background = [UIView new];
    [background addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:background.leadingAnchor constant:40], [stack.trailingAnchor constraintEqualToAnchor:background.trailingAnchor constant:-40],
        [stack.centerYAnchor constraintEqualToAnchor:background.safeAreaLayoutGuide.centerYAnchor]]];
    self.tableView.backgroundView = background;
}

@end

@implementation FMSCell

+ (instancetype)cellWithTitle:(NSString *)title value:(NSString *)value {
    FMSCell *cell = [[self alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    UIListContentConfiguration *content = UIListContentConfiguration.valueCellConfiguration;
    content.text = title;
    content.secondaryText = value;
    cell.contentConfiguration = content;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

+ (instancetype)buttonWithTitle:(NSString *)title color:(UIColor *)color action:(dispatch_block_t)action {
    FMSCell *cell = [self cellWithTitle:title value:nil];
    UIListContentConfiguration *content = (id)cell.contentConfiguration;
    content.textProperties.color = color;
    cell.contentConfiguration = content;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.accessibilityTraits |= UIAccessibilityTraitButton;
    cell.action = action;
    return cell;
}

+ (instancetype)switchWithTitle:(NSString *)title on:(BOOL)on changed:(void (^)(UISwitch *toggle))changed {
    FMSCell *cell = [self cellWithTitle:title value:nil];
    UISwitch *toggle = [[UISwitch alloc] initWithFrame:CGRectZero primaryAction:[UIAction actionWithHandler:^(UIAction *action) { changed(action.sender); }]];
    toggle.on = on;
    toggle.accessibilityLabel = title;
    cell.accessoryView = toggle;
    return cell;
}

@end

@implementation FMSSection
+ (instancetype)header:(NSString *)header cells:(NSArray<FMSCell *> *)cells footer:(NSString *)footer {
    FMSSection *section = [self new];
    section.header = header;
    section.cells = cells;
    section.footer = footer;
    return section;
}
@end

@implementation FMSCellPage
- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)table { return self.sections.count; }
- (NSInteger)tableView:(__unused UITableView *)table numberOfRowsInSection:(NSInteger)section { return self.sections[section].cells.count; }
- (NSString *)tableView:(__unused UITableView *)table titleForHeaderInSection:(NSInteger)section { return self.sections[section].header; }
- (NSString *)tableView:(__unused UITableView *)table titleForFooterInSection:(NSInteger)section { return self.sections[section].footer; }
- (UITableViewCell *)tableView:(__unused UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)place { return self.sections[place.section].cells[place.row]; }
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)place {
    [table deselectRowAtIndexPath:place animated:YES];
    dispatch_block_t action = self.sections[place.section].cells[place.row].action;
    if (action) action();
}
@end

#pragma mark - Look history

@interface FMSLookCell : UITableViewCell
@property (nonatomic, readonly) FMSRow *row;
@end

@implementation FMSLookCell

- (instancetype)initWithStyle:(__unused UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier])) return nil;
    _row = [FMSRow new];
    _row.hidesLine = YES;
    _row.userInteractionEnabled = NO;
    _row.translatesAutoresizingMaskIntoConstraints = NO;
    self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    [self.contentView addSubview:_row];
    [NSLayoutConstraint activateConstraints:@[
        [_row.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor], [_row.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:8],
        [_row.topAnchor constraintEqualToAnchor:self.contentView.topAnchor], [_row.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor]]];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat inset = _row.picture.hidden ? 16 : 16 + _row.picture.image.size.width + 10;
    if (self.separatorInset.left != inset) self.separatorInset = UIEdgeInsetsMake(0, inset, 0, 0);
}

- (BOOL)isAccessibilityElement { return YES; }
- (NSString *)accessibilityLabel { return _row.accessibilityLabel; }

@end

@implementation FMSHistoryPage {
    NSString *_serverID;
    NSMutableArray<NSMutableArray<NSDictionary *> *> *_days;
    UIBarButtonItem *_clear;
}

- (instancetype)initWithPerson:(NSString *)serverID {
    if ((self = [super init])) _serverID = [serverID copy];
    return self;
}

- (void)viewDidLoad {
    [self.tableView registerClass:FMSLookCell.class forCellReuseIdentifier:@"Look"];
    if (!_serverID) {
        self.title = @"Look History";
        _clear = [[UIBarButtonItem alloc] initWithTitle:@"Clear" style:UIBarButtonItemStylePlain target:self action:@selector(askToClear:)];
        self.navigationItem.leftBarButtonItem = _clear;
    }
    [super viewDidLoad];
}

- (void)reload {
    FMSLooks *looks = FMSLooks.shared;
    FMSPerson *person = [looks person:_serverID];
    if (_serverID) self.title = person.name ?: @"Looks";
    _days = [NSMutableArray array];
    NSDate *day = nil;
    for (NSDictionary *look in _serverID ? person.looks : looks.all) {
        NSDate *started = [NSDate dateWithTimeIntervalSince1970:[look[@"startedAt"] doubleValue]];
        if (!day || ![NSCalendar.currentCalendar isDate:started inSameDayAsDate:day]) {
            [_days addObject:[NSMutableArray array]];
            day = started;
        }
        [_days.lastObject addObject:look];
    }
    [super reload];
    [self showWhatIsLeft];
}

- (void)showWhatIsLeft {
    _clear.enabled = _days.count > 0;
    [self showEmpty:!_days.count];
}

- (void)askToClear:(UIBarButtonItem *)button {
    FMSAsk(self, button, @"This removes every look from this iPhone.", @"Clear History", @"Cancel", ^{ [FMSLooks.shared edit:^(NSString *path) { FMSClearHistory(path); }]; });
}

- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)table { return _days.count; }
- (NSInteger)tableView:(__unused UITableView *)table numberOfRowsInSection:(NSInteger)section { return _days[section].count; }
- (NSString *)tableView:(__unused UITableView *)table titleForHeaderInSection:(NSInteger)section {
    return FMSDateText([_days[section].firstObject[@"startedAt"] doubleValue], NSDateFormatterMediumStyle, NSDateFormatterNoStyle);
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)place {
    FMSLookCell *cell = [table dequeueReusableCellWithIdentifier:@"Look" forIndexPath:place];
    FMSRow *row = cell.row;
    NSDictionary *look = _days[place.section][place.row];
    row.picture.hidden = _serverID != nil;
    row.picture.image = _serverID ? nil : FMSLookPicture(look, 40);
    row.title.text = !_serverID ? look[@"name"] : FMSLookIsOpen(look) ? @"Looking now" : FMSKindTitle(look);
    row.detail.text = FMSLookDetail(look, !_serverID);
    row.value.text = FMSDateText([look[@"startedAt"] doubleValue], NSDateFormatterNoStyle, NSDateFormatterShortStyle);
    [row textChanged];
    return cell;
}

- (void)tableView:(__unused UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)place {
    [self.navigationController pushViewController:[[FMSLookPage alloc] initWithLook:_days[place.section][place.row]] animated:YES];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)table trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)place {
    NSDictionary *look = _days[place.section][place.row];
    UIContextualAction *delete = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Delete" handler:^(__unused UIContextualAction *action, __unused UIView *view, void (^done)(BOOL)) {
        done(YES);
        for (NSUInteger day = 0; day < self->_days.count; day++) {
            NSUInteger row = [self->_days[day] indexOfObjectIdenticalTo:look];
            if (row == NSNotFound) continue;
            [self->_days[day] removeObjectAtIndex:row];
            if (self->_days[day].count) {
                [table deleteRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:row inSection:day]] withRowAnimation:UITableViewRowAnimationAutomatic];
            } else {
                [self->_days removeObjectAtIndex:day];
                [table deleteSections:[NSIndexSet indexSetWithIndex:day] withRowAnimation:UITableViewRowAnimationAutomatic];
            }
            break;
        }
        [self showWhatIsLeft];
        [self quietly:^{ [FMSLooks.shared edit:^(NSString *path) { FMSRemoveLook(path, look[@"id"]); }]; }];
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[delete]];
}

@end

#pragma mark - One look

static const CGFloat FMSMapHeight = 200;

@interface FMSMapCell : FMSCell
@property (nonatomic) CLLocationCoordinate2D spot;
@end

@implementation FMSMapCell {
    UIImageView *_map;
    UIView *_dot;
    UILabel *_problem;
    MKMapSnapshotter *_snapshotter;
    CGFloat _drawnWidth;
}

- (instancetype)initWithStyle:(__unused UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier])) return nil;
    CGRect bounds = self.contentView.bounds;
    _map = [[UIImageView alloc] initWithFrame:bounds];
    _problem = [[UILabel alloc] initWithFrame:bounds];
    _map.autoresizingMask = _problem.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _map.contentMode = UIViewContentModeScaleAspectFill;
    _map.clipsToBounds = YES;
    _map.backgroundColor = UIColor.tertiarySystemFillColor;

    _dot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 24, 24)];
    _dot.center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
    _dot.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    _dot.hidden = YES; // until there is a map below it
    _dot.backgroundColor = UIColor.systemBlueColor;
    _dot.layer.cornerRadius = 12;
    _dot.layer.borderWidth = 3;
    _dot.layer.borderColor = UIColor.whiteColor.CGColor;
    _dot.layer.shadowOpacity = .3;
    _dot.layer.shadowRadius = 4;
    _dot.layer.shadowOffset = CGSizeMake(0, 1);

    _problem.textAlignment = NSTextAlignmentCenter;
    _problem.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    _problem.textColor = UIColor.secondaryLabelColor;
    for (UIView *view in @[_map, _problem, _dot]) [self.contentView addSubview:view];
    NSLayoutConstraint *height = [self.contentView.heightAnchor constraintEqualToConstant:FMSMapHeight];
    height.priority = 999;
    height.active = YES;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Map of where you were";
    self.accessibilityHint = @"Opens Apple Maps";
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    if (width <= 1 || fabs(width - _drawnWidth) < .5) return;
    _drawnWidth = width;
    [self draw];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if (_drawnWidth && [self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previous]) [self draw];
}

- (void)draw {
    MKMapSnapshotOptions *options = [MKMapSnapshotOptions new];
    options.region = MKCoordinateRegionMakeWithDistance(self.spot, 400, 400);
    options.size = CGSizeMake(_drawnWidth, FMSMapHeight);
    options.traitCollection = self.traitCollection;
    [_snapshotter cancel];
    _snapshotter = [[MKMapSnapshotter alloc] initWithOptions:options];
    __weak typeof(self) weakSelf = self;
    __weak MKMapSnapshotter *shot = _snapshotter;
    [_snapshotter startWithCompletionHandler:^(MKMapSnapshot *snapshot, __unused NSError *error) {
        typeof(self) cell = weakSelf;
        if (cell && shot && cell->_snapshotter == shot) [cell show:snapshot.image]; // not one that was cancelled
    }];
}

- (void)show:(UIImage *)map {
    if (map) _map.image = map;
    _dot.hidden = !_map.image;
    _problem.text = _map.image ? nil : @"Map Unavailable";
}

- (void)dealloc { [_snapshotter cancel]; }

@end

@implementation FMSLookPage {
    NSDictionary *_look;
    FMSMapCell *_map;
    CLGeocoder *_geocoder;
}

- (instancetype)initWithLook:(NSDictionary *)look {
    if ((self = [super init])) _look = [look copy];
    return self;
}

- (void)dealloc { [_geocoder cancelGeocode]; }

- (void)viewDidLoad {
    self.title = _look[@"name"];
    UIImageView *face = [[UIImageView alloc] initWithImage:FMSLookPicture(_look, 84)];
    face.contentMode = UIViewContentModeCenter;
    face.frame = CGRectMake(0, 0, 0, 84 + 32);
    self.tableView.tableHeaderView = face;
    [super viewDidLoad];
}

- (void)reload {
    for (NSDictionary *look in FMSLooks.shared.all) if ([look[@"id"] isEqual:_look[@"id"]]) _look = look;
    NSMutableArray<FMSSection *> *sections = [NSMutableArray array];
    CLLocationCoordinate2D spot;
    if (FMSLookPlace(_look, &spot.latitude, &spot.longitude)) {
        __weak typeof(self) page = self;
        if (!_map) {
            _map = [FMSMapCell new]; // kept because drawing it again would flicker
            _map.spot = spot;
            _map.action = ^{ [page openInMaps]; };
        }
        NSMutableArray *cells = [@[_map] mutableCopy];
        if ([_look[@"placeName"] length]) {
            FMSCell *place = [FMSCell cellWithTitle:nil value:nil];
            UIListContentConfiguration *content = UIListContentConfiguration.subtitleCellConfiguration;
            content.text = _look[@"placeName"];
            content.secondaryText = _look[@"placeAddress"];
            content.secondaryTextProperties.color = UIColor.secondaryLabelColor;
            place.contentConfiguration = content;
            [cells addObject:place];
        } else {
            [self findPlaceName:spot];
        }
        [cells addObject:[FMSCell buttonWithTitle:@"Open in Maps" color:UIColor.systemBlueColor action:^{ [page openInMaps]; }]];
        [sections addObject:[FMSSection header:@"What They Saw" cells:cells footer:self.placeNote]];
    }
    [sections addObject:[FMSSection header:nil cells:self.facts footer:self.explanation]];
    __weak typeof(self) page = self;
    __block __weak FMSCell *delete = nil;
    FMSCell *button = [FMSCell buttonWithTitle:@"Delete Look" color:UIColor.systemRedColor action:^{ [page askToDeleteFrom:delete]; }];
    delete = button;
    [sections addObject:[FMSSection header:nil cells:@[button] footer:nil]];
    self.sections = sections;
    [super reload];
}

- (NSArray<FMSCell *> *)facts {
    NSMutableArray *facts = [@[[FMSCell cellWithTitle:@"Type" value:FMSKindTitle(_look)],
        [FMSCell cellWithTitle:@"Time" value:FMSDateText([_look[@"startedAt"] doubleValue], NSDateFormatterMediumStyle, NSDateFormatterShortStyle)]] mutableCopy];
    NSString *time = FMSLookIsOpen(_look) ? @"Looking now" : FMSLookTimeText(_look), *handle = FMSHandleText(_look[@"alsoFrom"] ?: _look[@"handle"]);
    if (time) [facts addObject:[FMSCell cellWithTitle:@"Duration" value:time]];
    if (handle && ![handle isEqual:_look[@"name"]]) [facts addObject:[FMSCell cellWithTitle:@"From" value:handle]];
    return facts;
}

- (NSString *)explanation {
    if ([_look[@"who"] isEqual:FMSUnknownPerson]) return @"Find My didn’t say who.";
    return [_look[@"kind"] isEqual:@"device"] ? @"They had one of your devices open on the map." : @"They had you open on the map.";
}

- (NSString *)placeNote {
    NSString *about = @"";
    double accuracy = [_look[@"accuracy"] doubleValue];
    if (accuracy > 0) {
        NSMeasurementFormatter *formatter = [NSMeasurementFormatter new];
        formatter.unitOptions = NSMeasurementFormatterUnitOptionsNaturalScale;
        formatter.numberFormatter.maximumFractionDigits = 0;
        about = [NSString stringWithFormat:@", accurate to about %@", [formatter stringFromMeasurement:[[NSMeasurement alloc] initWithDoubleValue:accuracy unit:NSUnitLength.meters]]];
    }
    return [NSString stringWithFormat:@"The location Find My sent out around the time of this look%@.", about];
}

- (void)findPlaceName:(CLLocationCoordinate2D)spot {
    if (_geocoder) return;
    _geocoder = [CLGeocoder new];
    NSString *lookID = _look[@"id"];
    [_geocoder reverseGeocodeLocation:[[CLLocation alloc] initWithLatitude:spot.latitude longitude:spot.longitude] completionHandler:^(NSArray<CLPlacemark *> *places, __unused NSError *error) {
        CLPlacemark *place = places.firstObject;
        if (!place.name.length) return;
        NSMutableDictionary *found = [@{@"placeName": place.name} mutableCopy];
        NSString *address = place.locality ?: place.administrativeArea;
        if (address.length && ![address isEqual:place.name]) found[@"placeAddress"] = address;
        [FMSLooks.shared edit:^(NSString *path) { FMSUpdateLook(path, lookID, found); }];
    }];
}

- (void)openInMaps {
    CLLocationCoordinate2D spot = _map.spot;
    MKMapItem *item = [[MKMapItem alloc] initWithPlacemark:[[MKPlacemark alloc] initWithCoordinate:spot]];
    item.name = @"Where You Were";
    [item openInMapsWithLaunchOptions:nil];
}

- (void)askToDeleteFrom:(UIView *)source {
    NSString *lookID = _look[@"id"];
    FMSAsk(self, source, nil, @"Delete Look", @"Cancel", ^{
        if (self.navigationController.viewControllers.count > 1) [self.navigationController popViewControllerAnimated:YES];
        else [self dismissViewControllerAnimated:YES completion:nil];
        [FMSLooks.shared edit:^(NSString *path) { FMSRemoveLook(path, lookID); }];
    });
}

@end
