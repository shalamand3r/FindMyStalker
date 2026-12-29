#import "FMSBoxes.h"
#import "FMSPages.h"

static void FMSShowLook(FMSRow *row, NSDictionary *look, BOOL withName) {
    row.title.text = withName ? look[@"name"] : FMSLookIsOpen(look) ? @"Looking now" : FMSKindTitle(look);
    row.detail.text = FMSLookDetail(look, withName);
    row.value.text = FMSWhenText([look[@"startedAt"] doubleValue]);
    [row textChanged];
}

#pragma mark - A person's card

@implementation FMSPersonBox {
    FMSWeekChart *_chart;
    NSArray<FMSRow *> *_recent;
    FMSRow *_alerts, *_all;
}

- (instancetype)init {
    if (!(self = [super initWithSymbol:@"eye.fill" color:UIColor.systemIndigoColor title:@"Looks"])) return nil;
    _chart = [FMSWeekChart new];
    [self.rows addArrangedSubview:_chart];
    _recent = @[[FMSRow new], [FMSRow new]];
    for (FMSRow *row in _recent) [self.rows addArrangedSubview:row];
    __weak typeof(self) box = self;
    _alerts = [FMSRow rowWithTitle:@"Notify Me"];
    [_alerts.toggle addAction:[UIAction actionWithHandler:^(UIAction *action) { [box setAlerts:((UISwitch *)action.sender).on]; }] forControlEvents:UIControlEventValueChanged];
    [self.rows addArrangedSubview:_alerts];
    _all = [FMSRow rowWithTitle:@"Show All Looks"];
    _all.title.textColor = UIColor.systemBlueColor;
    _all.hidesLine = YES;
    _all.action = ^{ [box openHistory]; };
    [self.rows addArrangedSubview:_all];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:FMSLooksChanged object:nil];
    self.hidden = YES; // until it is known who this is
    return self;
}

- (void)setServerID:(NSString *)serverID {
    if ([serverID isEqual:_serverID] || serverID == _serverID) return;
    _serverID = [serverID copy];
    [self refresh];
}

- (void)refresh {
    FMSPerson *person = [FMSLooks.shared person:_serverID];
    self.hidden = !person;
    if (!person) return;
    self.value = person.week ? [NSString stringWithFormat:@"%ld this week", (long)person.week] : @"None this week";
    _chart.days = person.days;
    NSArray<NSDictionary *> *looks = person.looks;
    for (NSUInteger i = 0; i < _recent.count; i++) {
        NSDictionary *look = i < looks.count ? looks[i] : nil;
        _recent[i].hidden = !look;
        if (!look) continue;
        FMSShowLook(_recent[i], look, NO);
        __weak typeof(self) box = self;
        _recent[i].action = ^{ FMSOpenPage([[FMSLookPage alloc] initWithLook:look], box); };
    }
    _alerts.toggle.on = person.alerts;
    _all.hidden = !person.looks.count;
    _alerts.hidesLine = _all.hidden;
}

- (void)setAlerts:(BOOL)alerts { [FMSLooks.shared person:_serverID].alerts = alerts; }
- (void)openHistory { FMSOpenPage([[FMSHistoryPage alloc] initWithPerson:_serverID], self); }

@end

#pragma mark - The Me tab

@implementation FMSMeBox {
    NSArray<FMSRow *> *_people;
    FMSRow *_nobody, *_elsewhere;
    BOOL _isAsking;
}

- (instancetype)init {
    if (!(self = [super initWithSymbol:@"eye.fill" color:UIColor.systemIndigoColor title:@"Who’s Looking"])) return nil;
    _elsewhere = [FMSRow new];
    _elsewhere.picture.image = [UIImage systemImageNamed:@"exclamationmark.triangle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24]];
    _elsewhere.picture.tintColor = UIColor.systemYellowColor;
    _elsewhere.picture.hidden = NO;
    [self.rows addArrangedSubview:_elsewhere];
    _people = @[[FMSRow new], [FMSRow new], [FMSRow new]];
    for (FMSRow *row in _people) {
        row.showsArrow = YES;
        [self.rows addArrangedSubview:row];
    }
    _nobody = [FMSRow rowWithTitle:@"No Looks Yet"];
    _nobody.detail.text = @"When someone picks you in Find My, it appears here.";
    [self.rows addArrangedSubview:_nobody];
    __weak typeof(self) box = self;
    FMSRow *history = [FMSRow rowWithTitle:@"Look History"], *settings = [FMSRow rowWithTitle:@"Look Settings"];
    history.action = ^{ FMSOpenPage([[FMSHistoryPage alloc] initWithPerson:nil], box); };
    settings.action = ^{ FMSOpenPage([FMSSettingsPage new], box); };
    history.showsArrow = settings.showsArrow = settings.hidesLine = YES;
    [self.rows addArrangedSubview:history];
    [self.rows addArrangedSubview:settings];
    for (NSNotificationName name in @[FMSLooksChanged, FMSLooksFound]) [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:name object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(findSharer) name:UIApplicationWillEnterForegroundNotification object:nil];
    [self refresh];
    return self;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self findSharer];
}

- (void)findSharer { if (self.window) [FMSLooks.shared find:FMSFindSharer]; }

- (void)showSharer:(NSString *)device {
    _elsewhere.hidden = !device;
    if (!device) return;
    NSString *here = [UIDevice.currentDevice.model componentsSeparatedByString:@" "].firstObject, *button = [NSString stringWithFormat:@"Use This %@ as My Location", here];
    button = [NSBundle.mainBundle localizedStringForKey:[@"ME_TAB_CHANGE_ME_DEVICE_" stringByAppendingString:here.uppercaseString] value:button table:nil]; // what find mys own button says
    _elsewhere.title.text = [NSString stringWithFormat:@"Not Sharing From This %@", here];
    _elsewhere.detail.text = [NSString stringWithFormat:@"You share your location from %@, so live looks only alert you there. Install FindMyStalker on it, or tap “%@” below.", device.length ? device : @"another device", button];
    [_elsewhere textChanged];
    [self askSoon];
}

- (void)askSoon { // until they have changed it
    if (_isAsking || !self.window) return;
    _isAsking = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [weakSelf askAgain]; });
}

- (void)askAgain {
    _isAsking = NO;
    [self findSharer];
    if (!_elsewhere.hidden) [self askSoon];
}

- (void)refresh {
    FMSLooks *looks = FMSLooks.shared;
    NSInteger today = looks.today;
    self.value = today ? [NSString stringWithFormat:@"%ld today", (long)today] : @"None today";
    NSMutableArray<NSDictionary *> *shown = [NSMutableArray array];
    NSMutableSet *names = [NSMutableSet set];
    for (NSDictionary *look in looks.all) {
        if (!FMSLookIsOpen(look) || [names containsObject:look[@"who"]]) continue;
        [names addObject:look[@"who"]];
        [shown addObject:look];
    }
    if (!shown.count && looks.all.count) [shown addObject:looks.all.firstObject];
    [self showSharer:FMSReadFound(@"sharer").firstObject[@"name"]];
    _nobody.hidden = shown.count > 0 || !_elsewhere.hidden;
    for (NSUInteger i = 0; i < _people.count; i++) {
        NSDictionary *look = i < shown.count ? shown[i] : nil;
        FMSRow *row = _people[i];
        row.hidden = !look;
        if (!look) continue;
        FMSShowLook(row, look, YES);
        row.picture.image = FMSLookPicture(look, 40);
        row.picture.hidden = NO;
        __weak typeof(self) box = self;
        row.action = ^{ [box open:look]; };
    }
}

- (void)open:(NSDictionary *)look {
    UIApplication *app = UIApplication.sharedApplication;
    NSString *serverID = [look[@"serverId"] isKindOfClass:NSString.class] ? [look[@"serverId"] stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLHostAllowedCharacterSet] : nil;
    NSURL *card = serverID ? [NSURL URLWithString:[@"findmy://friend/" stringByAppendingString:serverID]] : nil;
    if (card && [app.delegate respondsToSelector:@selector(application:openURL:options:)]) [app.delegate application:app openURL:card options:@{}];
    else FMSOpenPage([[FMSLookPage alloc] initWithLook:look], self);
}

@end
