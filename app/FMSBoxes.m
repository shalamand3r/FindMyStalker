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
    FMSRow *_nobody;
}

- (instancetype)init {
    if (!(self = [super initWithSymbol:@"eye.fill" color:UIColor.systemIndigoColor title:@"Who’s Looking"])) return nil;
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
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:FMSLooksChanged object:nil];
    [self refresh];
    return self;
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
    _nobody.hidden = shown.count > 0;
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
