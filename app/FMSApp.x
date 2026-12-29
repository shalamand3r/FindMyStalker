
#import <MapKit/MapKit.h>
#import "FMSBoxes.h"
#import "FMSFriend.h"
#import "FMSPages.h"
#import "FMSPin.h"

#pragma mark - A person's card

static NSString *fms_card_person(UIViewController *card) {
    for (UIViewController *controller = card; controller; controller = controller.parentViewController) {
        NSString *serverID = FMSStringIn(controller, "selectedPersonIdentifier");
        if (serverID) return serverID;
    }
    return nil;
}

static FMSPersonBox *fms_person_box(UIViewController *card) {
    UIStackView *stack = FMSObjectIn(card, "verticalStackView");
    if (![stack isKindOfClass:UIStackView.class]) return nil;
    for (UIView *view in stack.arrangedSubviews) if ([view isKindOfClass:FMSPersonBox.class]) return (id)view;
    return nil;
}

%group Card
%hook FMPersonDetailContentViewController

- (void)viewDidLoad {
    %orig;
    UIStackView *stack = FMSObjectIn(self, "verticalStackView");
    UIView *notifications = FMSObjectIn(self, "notifications");
    if (![stack isKindOfClass:UIStackView.class] || fms_person_box((id)self)) return;
    NSUInteger place = [stack.arrangedSubviews indexOfObject:notifications];
    [stack insertArrangedSubview:[FMSPersonBox new] atIndex:place == NSNotFound ? stack.arrangedSubviews.count : place];
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    fms_person_box((id)self).serverID = fms_card_person((id)self);
}

- (void)viewDidLayoutSubviews {
    %orig;
    fms_person_box((id)self).serverID = fms_card_person((id)self);
}

%end
%end

#pragma mark - The Me tab

%group Me
%hook FMMeViewController

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    UIStackView *stack = FMSObjectIn(self, "verticalStackView");
    if (![stack isKindOfClass:UIStackView.class]) return;
    for (UIView *view in stack.arrangedSubviews) if ([view isKindOfClass:FMSMeBox.class]) return;
    [stack insertArrangedSubview:[FMSMeBox new] atIndex:0];
}

%end

%hook UIStackView

- (void)insertArrangedSubview:(UIView *)view atIndex:(NSUInteger)index {
    if (!index && ![view isKindOfClass:FMSMeBox.class] && [self.arrangedSubviews.firstObject isKindOfClass:FMSMeBox.class]) index = 1;
    %orig(view, index);
}

%end
%end

#pragma mark - The map

static Class fms_person_pin; // devices and items have pins too
static NSHashTable<MKAnnotationView *> *fms_pins; // people that are on the map

static NSString *fms_pin_person(MKAnnotationView *pin) {
    NSObject *annotation = (id)pin.annotation;
    dispatch_queue_t queue = FMSObjectIn(annotation, "updateQueue"); // find my changes the person there
    if (![queue isKindOfClass:NSClassFromString(@"OS_dispatch_queue")]) return nil;
    __block NSString *serverID = nil;
    dispatch_sync(queue, ^{ serverID = FMSFriendIDIn(annotation, "person"); });
    return serverID;
}

static void fms_style(MKAnnotationView *pin) {
    FMSPerson *person = [FMSLooks.shared person:fms_pin_person(pin)];
    CGFloat size = person && FMSPreferences.current.bigHeads ? person.headSize : 1;
    FMSStylePin(pin, size, person.isLooking);
}

static void fms_style_at_once(MKAnnotationView *pin) {
    [CATransaction begin];
    CATransaction.disableActions = YES;
    fms_style(pin);
    [CATransaction commit];
}

%group Map
%hook FMMapAnnotationView

- (void)prepareForDisplay {
    %orig;
    if (![(id)self isKindOfClass:fms_person_pin]) return;
    [fms_pins addObject:(id)self];
    fms_style_at_once((id)self);
}

- (void)setSelected:(BOOL)selected animated:(BOOL)animated {
    %orig;
    if (![(id)self isKindOfClass:fms_person_pin]) return;
    if (animated) fms_style((id)self);
    else fms_style_at_once((id)self);
}

- (void)_updateFromMap {
    %orig;
    if (![(id)self isKindOfClass:fms_person_pin]) return;
    if (FMSPinWasReset((id)self)) fms_style_at_once((id)self);
    if (![(MKAnnotationView *)self isSelected]) return;
    __weak MKAnnotationView *pin = (id)self;
    dispatch_async(dispatch_get_main_queue(), ^{ if (pin && FMSPinWasReset(pin)) fms_style_at_once(pin); }); // the pulse comes right after this
}

- (void)traitCollectionDidChange:(UITraitCollection *)before {
    %orig;
    if ([(id)self isKindOfClass:fms_person_pin] && [[(UIView *)self traitCollection] hasDifferentColorAppearanceComparedToTraitCollection:before]) fms_style_at_once((id)self);
}

%end
%end

#pragma mark - Alerts and links

%group Links
%hook FMAppDelegate

- (void)userNotificationCenter:(id)center didReceiveNotificationResponse:(id)response withCompletionHandler:(id)handler {
    FMSClosePage([(id<UIApplicationDelegate>)self window]);
    %orig;
}

- (BOOL)application:(id)app openURL:(id)url options:(id)options {
    FMSClosePage([(id<UIApplicationDelegate>)self window]);
    return %orig;
}

%end
%end

#pragma mark - Loading

%ctor {
    @autoreleasepool {
        Class card = objc_getClass("_TtC6FindMy35FMPersonDetailContentViewController"), me = objc_getClass("_TtC6FindMy18FMMeViewController");
        Class pin = objc_getClass("_TtC6FindMy19FMMapAnnotationView");
        fms_person_pin = objc_getClass("_TtC6FindMy22FMPersonAnnotationView");
        if (card) %init(Card, FMPersonDetailContentViewController = card);
        if (me) %init(Me, FMMeViewController = me);
        Class delegate = objc_getClass("_TtC6FindMy13FMAppDelegate");
        if ([delegate instancesRespondToSelector:@selector(window)]) %init(Links, FMAppDelegate = delegate);
        if (!pin || !fms_person_pin) return;
        fms_pins = [NSHashTable weakObjectsHashTable];
        %init(Map, FMMapAnnotationView = pin);
        [NSNotificationCenter.defaultCenter addObserverForName:FMSLooksChanged object:nil queue:nil usingBlock:^(__unused NSNotification *note) {
            for (MKAnnotationView *view in fms_pins) if (view.window) fms_style(view);
        }];
    }
}
