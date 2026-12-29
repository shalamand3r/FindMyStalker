#import "FMSPin.h"
#import "FMSFriend.h"
#import <objc/runtime.h>

@interface FMSLayerSize : NSObject {
    @public
    CGRect bounds, shownBounds;
    CGPoint position, shownPosition;
    CGFloat radius, shownRadius;
    CGPathRef path, shownPath, shadow, shownShadow;
}
@end

@implementation FMSLayerSize
- (void)dealloc {
    CGPathRelease(path);
    CGPathRelease(shownPath);
    CGPathRelease(shadow);
    CGPathRelease(shownShadow);
}
@end

static CGPathRef FMSScaledPath(CGPathRef path, CGFloat size) {
    CGAffineTransform scale = CGAffineTransformMakeScale(size, size);
    return path ? CGPathCreateCopyByTransformingPath(path, &scale) : NULL;
}

static void FMSKeep(CGPathRef *kept, CGPathRef path) {
    CGPathRetain(path);
    CGPathRelease(*kept);
    *kept = path;
}

static char FMSSizeKey;

static FMSLayerSize *FMSSizeOf(CALayer *layer) {
    FMSLayerSize *size = objc_getAssociatedObject(layer, &FMSSizeKey);
    if (!size) {
        size = [FMSLayerSize new];
        size->shownBounds = CGRectNull;
        objc_setAssociatedObject(layer, &FMSSizeKey, size, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CAShapeLayer *shape = [layer isKindOfClass:CAShapeLayer.class] ? (id)layer : nil;
    BOOL isNew = CGRectIsNull(size->shownBounds);
    if (isNew || !CGRectEqualToRect(layer.bounds, size->shownBounds)) size->bounds = layer.bounds;
    if (isNew || !CGPointEqualToPoint(layer.position, size->shownPosition)) size->position = layer.position;
    if (isNew || layer.cornerRadius != size->shownRadius) size->radius = layer.cornerRadius;
    if (isNew || !CGPathEqualToPath(shape.path, size->shownPath)) FMSKeep(&size->path, shape.path);
    if (isNew || !CGPathEqualToPath(layer.shadowPath, size->shownShadow)) FMSKeep(&size->shadow, layer.shadowPath);
    return size;
}

static void FMSPlace(CALayer *layer, FMSLayerSize *size, CGPoint position) {
    layer.position = position;
    size->shownBounds = layer.bounds;
    size->shownPosition = layer.position;
    size->shownRadius = layer.cornerRadius;
    FMSKeep(&size->shownPath, [layer isKindOfClass:CAShapeLayer.class] ? ((CAShapeLayer *)layer).path : NULL);
    FMSKeep(&size->shownShadow, layer.shadowPath);
}

static void FMSResize(CALayer *layer, CGFloat scale, BOOL isInside) {
    FMSLayerSize *size = FMSSizeOf(layer);
    layer.bounds = CGRectApplyAffineTransform(size->bounds, CGAffineTransformMakeScale(scale, scale));
    layer.cornerRadius = size->radius * scale;
    if ([layer isKindOfClass:CAShapeLayer.class]) {
        CGPathRef path = FMSScaledPath(size->path, scale);
        ((CAShapeLayer *)layer).path = path;
        CGPathRelease(path);
    }
    CGPathRef shadow = FMSScaledPath(size->shadow, scale);
    layer.shadowPath = shadow;
    CGPathRelease(shadow);
    FMSPlace(layer, size, isInside ? CGPointMake(size->position.x * scale, size->position.y * scale) : size->position);
    for (CALayer *inside in layer.sublayers) FMSResize(inside, scale, YES);
}

static CALayer *FMSPulse(UIView *pin) {
    CALayer *pulse = FMSObjectIn(pin, "pulseLayer");
    return [pulse isKindOfClass:CALayer.class] ? pulse : nil;
}

static void FMSMoveBadge(CALayer *badge, CGPoint anchor, CGFloat scale) {
    FMSLayerSize *size = FMSSizeOf(badge);
    CGFloat x = badge.transform.m41, y = badge.transform.m42; // where find my moves it for the balloon
    FMSPlace(badge, size, CGPointMake(anchor.x + (size->position.x + x - anchor.x) * scale - x, anchor.y + (size->position.y + y - anchor.y) * scale - y));
}

static const CGFloat FMSEyesSide = 24;

static CALayer *FMSEyes(CALayer *pin, BOOL make) {
    static char key;
    CALayer *eyes = objc_getAssociatedObject(pin, &key);
    if (eyes || !make) return eyes;
    static UIImage *image;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CGFloat side = FMSEyesSide * 2; // sharp on a big head too
        image = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)] imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
            NSDictionary *font = @{NSFontAttributeName: [UIFont systemFontOfSize:side * .58]};
            CGSize size = [@"👀" sizeWithAttributes:font];
            [@"👀" drawAtPoint:CGPointMake((side - size.width) / 2, (side - size.height) / 2) withAttributes:font];
        }];
    });
    eyes = [CALayer layer];
    eyes.hidden = YES;
    eyes.zPosition = 10; // find my raises the head by 1 while a pin closes
    eyes.contents = (id)image.CGImage;
    eyes.shadowOpacity = .25;
    eyes.shadowRadius = 2;
    eyes.shadowOffset = CGSizeMake(0, 1);
    objc_setAssociatedObject(pin, &key, eyes, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [pin addSublayer:eyes];
    return eyes;
}

BOOL FMSPinWasReset(UIView *pin) {
    CALayer *pulse = FMSPulse(pin);
    if (pulse && !objc_getAssociatedObject(pulse, &FMSSizeKey)) return YES;
    CALayer *photo = FMSObjectIn(pin, "centerImage");
    if (![photo isKindOfClass:CALayer.class]) return NO;
    FMSLayerSize *size = objc_getAssociatedObject(photo, &FMSSizeKey);
    return size && !CGRectEqualToRect(photo.bounds, size->shownBounds);
}

void FMSStylePin(UIView *pin, CGFloat size, BOOL looking) {
    CALayer *circle = FMSObjectIn(pin, "centerCircle"), *balloon = FMSObjectIn(pin, "balloonLayer");
    if (![circle isKindOfClass:CALayer.class] || ![balloon isKindOfClass:CALayer.class]) return;
    BOOL isOpen = circle.transform.m11 < .5; // the head is a dot then and the balloon stands on it
    CGPoint anchor = isOpen ? balloon.position : circle.position;
    FMSResize(circle, size, NO);
    FMSResize(balloon, size, NO);
    CALayer *pulse = FMSPulse(pin);
    if (pulse) {
        FMSResize(pulse, size, NO);
        FMSLayerSize *own = FMSSizeOf(pulse);
        FMSPlace(pulse, own, CGPointMake(balloon.position.x + (own->position.x - balloon.position.x) * size, balloon.position.y + (own->position.y - balloon.position.y) * size));
    }
    for (const char *const *name = (const char *const[]){"badgeLayer", "stewieBadgeLayer", NULL}; *name; name++) {
        id badge = FMSObjectIn(pin, *name);
        if ([badge isKindOfClass:CALayer.class]) FMSMoveBadge(badge, anchor, size);
    }

    CALayer *eyes = FMSEyes(pin.layer, looking);
    BOOL appears = looking && eyes.hidden;
    [CATransaction begin];
    if (appears) CATransaction.disableActions = YES; // not from where they were last
    eyes.hidden = !looking;
    eyes.bounds = CGRectMake(0, 0, FMSEyesSide * size, FMSEyesSide * size);
    eyes.cornerRadius = FMSEyesSide * size / 2;
    eyes.backgroundColor = circle.backgroundColor ?: UIColor.whiteColor.CGColor; // the same as the ring around the head
    eyes.shadowPath = [UIBezierPath bezierPathWithOvalInRect:eyes.bounds].CGPath;
    CGPoint offset = isOpen ? CGPointMake(26, -17) : CGPointMake(17, 15);
    eyes.position = CGPointMake(anchor.x + offset.x * size, anchor.y + offset.y * size);
    [CATransaction commit];
}
