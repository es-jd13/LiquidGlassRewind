// LiquidGlassRewind for iOS 12.x
// Gives the Dock, Control Center, folders and Today widgets an iOS 26/27 "Liquid Glass"
// look: real blur + saturation, gray veil, sharp lens-like edge band, hairline rim.
// Also restyles the status bar battery / Wi-Fi / signal and the CC slider glyphs.
//
// v2.1: dark appearance for the home screen and an iOS 26-style AirPods popup, on top of
// v2.0: system-wide restyle. Besides SpringBoard (dock, folders, widgets, Control Center,
// notification banners) it now restyles every app: switches, search fields, nav/tool/tab
// bars (soft edge, glass bar buttons), alerts and grouped lists (inset rounded cards).
// Performance mode (automatic on 1 GB devices) drops the costly layers.
// App and Settings icons are never touched.
//
// Hooks in SpringBoard:
//   SBFloatingDockPlatterView  - iPad dock platters (main + recents)
//   SBDockView                 - iPhone dock (and classic iPad dock)
//   MTMaterialView             - CC tiles and Today-widget platter backgrounds
//   SBFolderIconBackgroundView / SBFolderBackgroundView - folders
//   CCUIContinuousSliderView / CCUIModuleSliderView     - brightness / volume glyphs
// Hooks in every UIKit app (status bar is drawn per app):
//   UIStatusBarBatteryItemView / DataNetworkItemView / SignalStrengthItemView

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <dlfcn.h>

#define LG_PREFS_ID @"com.es.jd.liquidglassrewind"
#define LG_NOTIFY   CFSTR("com.es.jd.liquidglassrewind/prefsChanged")

@protocol LGFilterFactory
+ (id)filterWithType:(NSString *)type;
@end

@interface SBDockView : UIView
@end
@interface SBFloatingDockPlatterView : UIView
@end
@interface MTMaterialView : UIView
@end
@interface _UIBackdropView : UIView
@end
@interface SBFolderIconBackgroundView : UIView
@end
@interface SBFolderBackgroundView : UIView
@end
@interface WGWidgetPlatterView : UIView
@end
@interface CCUIContinuousSliderView : UIView
@end
@interface CCUIModuleSliderView : UIView
@end
@interface UINavigationButton : UIButton
@end
@interface UIToolbarButton : UIButton
@end
@interface _UIInterfaceActionGroupView : UIView
@end

#pragma mark - Preferences

typedef struct {
    BOOL dock;        // glass dock
    BOOL cc;          // glass Control Center
    BOOL ccBackdrop;  // real blur behind every CC tile (heavier)
    BOOL compat;      // use UIVisualEffectView instead of CABackdropLayer
    CGFloat blur;
    CGFloat saturation;
    CGFloat tint;
    CGFloat rim;
    CGFloat shadow;
    CGFloat ccDim;     // darkness of the full-screen Control Center background
    BOOL sliders;      // colored sun / speaker glyphs on the CC sliders
    BOOL folders;      // glass folders
    BOOL widgets;      // glass Today-view widgets
    BOOL statusBar;    // iOS 26 style battery / Wi-Fi / signal icons
    BOOL lite;         // performance mode: no edge backdrop, no glow layers, lighter blur
    BOOL uiSwitch;     // iOS 26 switches
    BOOL uiSearch;     // capsule search fields
    BOOL uiBars;       // soft-edged navigation / tool / tab bars
    BOOL uiButtons;    // glass capsule bar buttons
    BOOL uiAlerts;     // big rounded alerts and action sheets
    BOOL uiLists;      // inset rounded grouped lists
    BOOL banners;      // glass notification banners
    BOOL dark;         // dark appearance for dock, folders, widgets, banners, Control Center
    BOOL airpods;      // AirPods connection popup
} LGPrefs;

static LGPrefs LG = { YES, YES, NO, NO, 6.6, 1.5, 0.22, 0.96, 0.11, 0.45, YES, YES, YES, YES,
                      NO, YES, YES, YES, YES, YES, YES, YES, NO, YES };

static id LGCopyPref(NSString *key) {
    CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)key,
                                                    (__bridge CFStringRef)LG_PREFS_ID);
    return v ? CFBridgingRelease(v) : nil;
}

static BOOL LGBoolPref(NSString *key, BOOL def) {
    id v = LGCopyPref(key);
    return [v respondsToSelector:@selector(boolValue)] ? [v boolValue] : def;
}

static CGFloat LGFloatPref(NSString *key, CGFloat def, CGFloat lo, CGFloat hi) {
    id v = LGCopyPref(key);
    CGFloat f = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : def;
    return MIN(MAX(f, lo), hi);
}

static void LGLoadPrefs(void) {
    CFPreferencesAppSynchronize((__bridge CFStringRef)LG_PREFS_ID);
    LG.dock       = LGBoolPref(@"dockEnabled", YES);
    LG.cc         = LGBoolPref(@"ccEnabled", YES);
    LG.ccBackdrop = LGBoolPref(@"ccBackdrop", NO);
    LG.compat     = LGBoolPref(@"compatBlur", NO);
    LG.ccDim      = LGFloatPref(@"ccDim", 0.45, 0.0, 0.85);
    LG.sliders    = LGBoolPref(@"sliderGlyphs", YES);
    LG.folders    = LGBoolPref(@"folderEnabled", YES);
    LG.widgets    = LGBoolPref(@"widgetEnabled", YES);
    LG.statusBar  = LGBoolPref(@"statusBarEnabled", YES);
    LG.lite       = LGBoolPref(@"liteMode", [NSProcessInfo processInfo].physicalMemory <= 1200000000ULL);
    LG.uiSwitch   = LGBoolPref(@"uiSwitch", YES);
    LG.uiSearch   = LGBoolPref(@"uiSearch", YES);
    LG.uiBars     = LGBoolPref(@"uiBars", YES);
    LG.uiButtons  = LGBoolPref(@"uiButtons", YES);
    LG.uiAlerts   = LGBoolPref(@"uiAlerts", YES);
    LG.uiLists    = LGBoolPref(@"uiLists", YES);
    LG.banners    = LGBoolPref(@"bannerEnabled", YES);
    LG.dark       = LGBoolPref(@"darkMode", NO);
    LG.airpods    = LGBoolPref(@"airpodsPopup", YES);

    // One slider drives the whole look: 0 = Clear (see-through, light blur)
    // ... 1 = Tinted (more blur, more opaque, adds contrast).
    // Tuned against photos of the real iOS 26 dock and Control Center: the real
    // material is subtle, nearly clear, with a hairline edge, not a thick bright rim.
    CGFloat t = LGFloatPref(@"clearness", 0.4, 0.0, 1.0);
    LG.blur       = 3.0 + 9.0 * t;
    LG.saturation = 1.4 + 0.3 * t;
    LG.tint       = 0.10 + 0.30 * t;   // alpha of a mid-gray veil (low contrast, like the real glass)
    LG.rim        = 1.0 - 0.1 * t;
    LG.shadow     = 0.08 + 0.08 * t;
    if (LG.lite) LG.blur *= 0.75;
}

#pragma mark - Helpers

static void LGSet(id obj, NSString *key, id val) {
    @try { [obj setValue:val forKey:key]; } @catch (__unused NSException *e) {}
}

static UIView *LGViewForKey(UIView *v, NSString *key) {
    @try {
        id o = [v valueForKey:key];
        return [o isKindOfClass:[UIView class]] ? o : nil;
    } @catch (__unused NSException *e) {
        return nil;
    }
}

static BOOL LGBackdropSupported(void) {
    return NSClassFromString(@"CABackdropLayer") != nil && NSClassFromString(@"CAFilter") != nil;
}

// Conic edge light: a faint, even rim all the way around plus two soft specular
// peaks at the top-left and bottom-right (light from the upper left), like the
// real material. Stops are fractions of a clockwise turn starting at 12 o'clock;
// in unit space the peaks land on the corners for any aspect ratio.
static void LGSetConic(CAGradientLayer *g, CGFloat base, CGFloat peak, CGFloat width) {
    const int n = 32;
    NSMutableArray *colors = [NSMutableArray arrayWithCapacity:n + 1];
    NSMutableArray *locs = [NSMutableArray arrayWithCapacity:n + 1];
    for (int i = 0; i <= n; i++) {
        CGFloat loc = (CGFloat)i / n;
        CGFloat d1 = fabs(loc - 0.875); d1 = MIN(d1, 1.0 - d1);
        CGFloat d2 = fabs(loc - 0.375); d2 = MIN(d2, 1.0 - d2);
        CGFloat k = MAX(exp(-pow(d1 / width, 2.0)), 0.8 * exp(-pow(d2 / width, 2.0)));
        CGFloat a = base + (peak - base) * MIN(1.0, k);
        [colors addObject:(__bridge id)[UIColor colorWithWhite:1.0 alpha:a].CGColor];
        [locs addObject:@(loc)];
    }
    g.colors = colors;
    g.locations = locs;
}

// Soft light that fades inward from the glass edge (gives the "thick glass" look).
static CAShapeLayer *LGMakeGlow(void) {
    CAShapeLayer *g = [CAShapeLayer layer];
    g.fillRule = kCAFillRuleEvenOdd;
    g.fillColor = [UIColor blackColor].CGColor;
    g.shadowColor = [UIColor whiteColor].CGColor;
    g.shadowRadius = 4.0;
    CAShapeLayer *m = [CAShapeLayer layer];
    m.fillColor = [UIColor blackColor].CGColor;
    g.mask = m;
    return g;
}

static void LGLayoutGlow(CAShapeLayer *g, CGRect b, CGFloat r) {
    g.frame = b;
    UIBezierPath *p = [UIBezierPath bezierPathWithRect:CGRectInset(b, -60.0, -60.0)];
    [p appendPath:[UIBezierPath bezierPathWithRoundedRect:b cornerRadius:r]];
    g.path = p.CGPath;
    g.shadowPath = p.CGPath;
    CAShapeLayer *m = (CAShapeLayer *)g.mask;
    m.frame = g.bounds;
    m.path = [UIBezierPath bezierPathWithRoundedRect:g.bounds cornerRadius:r].CGPath;
}

#pragma mark - Backdrop view (real blur, private CABackdropLayer)

@interface LGBackdropView : UIView
@end

@implementation LGBackdropView
+ (Class)layerClass {
    Class c = NSClassFromString(@"CABackdropLayer");
    return c ?: [CALayer class];
}
@end

#pragma mark - Glass view

typedef NS_ENUM(NSInteger, LGKind) { LGKindDock = 0, LGKindCC = 1, LGKindFolder = 2, LGKindWidget = 3, LGKindButton = 4 };

static NSHashTable *LGRegistry;

@interface LGGlassView : UIView
@property (nonatomic, weak) UIView *host;
@property (nonatomic, assign) CGFloat radius;
@property (nonatomic, assign) LGKind kind;
- (instancetype)initWithKind:(LGKind)kind;
- (void)refresh;
@end

@implementation LGGlassView {
    UIView *_backdrop;
    UIView *_edgeBackdrop; // sharp, un-blurred band along the edge (lens-like edge)
    int _backdropMode; // -1 unset, 0 none, 1 CABackdropLayer, 2 UIVisualEffectView
    BOOL _builtLite;
    BOOL _builtDark;
    CALayer *_shadowLayer;
    CALayer *_tintLayer;
    CAShapeLayer *_glowTL;
    CAShapeLayer *_glowBR;
    CAGradientLayer *_rimLayer;
    CAShapeLayer *_rimMask;
    CAGradientLayer *_innerRimLayer;
    CAShapeLayer *_innerRimMask;
}

- (instancetype)initWithKind:(LGKind)kind {
    if ((self = [super initWithFrame:CGRectZero])) {
        _kind = kind;
        _backdropMode = -1;
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];

        _shadowLayer = [CALayer layer];
        _shadowLayer.zPosition = -2;
        CAShapeLayer *shadowMask = [CAShapeLayer layer];
        shadowMask.fillRule = kCAFillRuleEvenOdd;
        shadowMask.fillColor = [UIColor blackColor].CGColor;
        _shadowLayer.mask = shadowMask;
        [self.layer addSublayer:_shadowLayer];

        _tintLayer = [CALayer layer];
        _tintLayer.masksToBounds = YES;

        _glowTL = LGMakeGlow();
        _glowTL.shadowOffset = CGSizeMake(1.5, 3.0);
        _glowBR = LGMakeGlow();
        _glowBR.shadowOffset = CGSizeMake(-1.0, -2.0);

        _rimLayer = [CAGradientLayer layer];
        _rimLayer.type = kCAGradientLayerConic;
        _rimLayer.startPoint = CGPointMake(0.5, 0.5);
        _rimLayer.endPoint = CGPointMake(0.5, 0.0);
        _rimMask = [CAShapeLayer layer];
        _rimMask.fillColor = nil;
        _rimMask.strokeColor = [UIColor blackColor].CGColor;
        _rimLayer.mask = _rimMask;

        _innerRimLayer = [CAGradientLayer layer];
        _innerRimLayer.type = kCAGradientLayerConic;
        _innerRimLayer.startPoint = CGPointMake(0.5, 0.5);
        _innerRimLayer.endPoint = CGPointMake(0.5, 0.0);
        _innerRimMask = [CAShapeLayer layer];
        _innerRimMask.fillColor = nil;
        _innerRimMask.strokeColor = [UIColor blackColor].CGColor;
        _innerRimLayer.mask = _innerRimMask;

        for (CALayer *l in @[_tintLayer, _glowBR, _glowTL, _innerRimLayer, _rimLayer]) {
            l.zPosition = 0;
            [self.layer addSublayer:l];
        }

        if (!LGRegistry) LGRegistry = [NSHashTable weakObjectsHashTable];
        [LGRegistry addObject:self];
    }
    return self;
}

- (void)setRadius:(CGFloat)radius {
    if (fabs(radius - _radius) > 0.01) {
        _radius = radius;
        [self setNeedsLayout];
    }
}

- (void)lg_setMode:(int)mode {
    [_backdrop removeFromSuperview];
    [_edgeBackdrop removeFromSuperview];
    _backdrop = nil;
    _edgeBackdrop = nil;
    _backdropMode = mode;
    if (mode == 1) {
        _backdrop = [[LGBackdropView alloc] initWithFrame:self.bounds];
        if (!LG.lite) {
            // Full quality only: a second, un-blurred backdrop for the lens-like edge band.
            _edgeBackdrop = [[LGBackdropView alloc] initWithFrame:self.bounds];
            CAShapeLayer *mainMask = [CAShapeLayer layer];
            mainMask.fillColor = [UIColor blackColor].CGColor;
            _backdrop.layer.mask = mainMask;
            CAShapeLayer *edgeMask = [CAShapeLayer layer];
            edgeMask.fillColor = nil;
            edgeMask.strokeColor = [UIColor blackColor].CGColor;
            _edgeBackdrop.layer.mask = edgeMask;
        }
    } else if (mode == 2) {
        _backdrop = [[UIVisualEffectView alloc]
                     initWithEffect:[UIBlurEffect effectWithStyle:(LG.dark && _kind != LGKindButton) ? UIBlurEffectStyleDark : UIBlurEffectStyleLight]];
    }
    if (_backdrop) {
        _backdrop.userInteractionEnabled = NO;
        _backdrop.layer.zPosition = -1;
        [self insertSubview:_backdrop atIndex:0];
    }
    if (_edgeBackdrop) {
        _edgeBackdrop.userInteractionEnabled = NO;
        _edgeBackdrop.layer.zPosition = -0.5;
        [self insertSubview:_edgeBackdrop aboveSubview:_backdrop];
    }
}

- (void)refresh {
    // Dock and folders have no system blur of their own once we hide it, so they get a
    // real backdrop. CC tiles and widgets keep the system material underneath.
    BOOL wantsBackdrop = (_kind == LGKindDock || _kind == LGKindFolder) ? YES
                       : (_kind == LGKindCC ? LG.ccBackdrop : NO);
    int mode = !wantsBackdrop ? 0 : ((LG.compat || !LGBackdropSupported()) ? 2 : 1);
    if (mode != _backdropMode || LG.lite != _builtLite || LG.dark != _builtDark) {
        [self lg_setMode:mode];
        _builtLite = LG.lite;
        _builtDark = LG.dark;
    }

    if (mode == 1) {
        Class<LGFilterFactory> factory = (Class<LGFilterFactory>)NSClassFromString(@"CAFilter");
        NSMutableArray *filters = [NSMutableArray array];

        id sat = [factory filterWithType:@"colorSaturate"];
        if (sat) {
            LGSet(sat, @"inputAmount", @(LG.saturation));
            [filters addObject:sat];
        }
        id blur = [factory filterWithType:@"gaussianBlur"];
        if (blur) {
            LGSet(blur, @"inputRadius", @(LG.blur));
            LGSet(blur, @"inputNormalizeEdges", @YES);
            [filters addObject:blur];
        }
        CALayer *l = _backdrop.layer;
        l.filters = filters;
        LGSet(l, @"windowServerAware", @YES);
        LGSet(l, @"enabled", @YES);

        // Edge band: no blur, a bit more color, so the rim reads like a thick lens edge.
        NSMutableArray *edgeFilters = [NSMutableArray array];
        id edgeSat = [factory filterWithType:@"colorSaturate"];
        if (edgeSat) {
            LGSet(edgeSat, @"inputAmount", @(LG.saturation + 0.25));
            [edgeFilters addObject:edgeSat];
        }
        CALayer *el = _edgeBackdrop.layer;
        el.filters = edgeFilters;
        LGSet(el, @"windowServerAware", @YES);
        LGSet(el, @"enabled", @YES);
    }

    CGFloat veil = LG.tint, veilWhite = 0.47;
    switch (_kind) {
        case LGKindDock:   break;
        case LGKindCC:     veil = LG.tint * 0.5; break;                          // CC already sits on a system blur
        case LGKindFolder: veil = LG.tint * 0.9; veilWhite = 0.78; break;         // light frosted glass
        case LGKindWidget: veil = LG.tint * 0.3; veilWhite = 0.92; break;         // thin sheen over the system material
        case LGKindButton: veil = 0.14; veilWhite = 0.5; break;                  // small capsule on a bar
    }
    if (LG.dark && _kind != LGKindButton) {       // dark appearance: a deep, smoky veil
        veilWhite = 0.10;
        veil = MIN(0.70, 0.28 + LG.tint * 0.9);
    }
    _tintLayer.backgroundColor = [UIColor colorWithWhite:veilWhite alpha:veil].CGColor;
    BOOL cheap = LG.lite || _kind == LGKindButton;   // glows are shadow-based offscreen passes
    _glowTL.hidden = cheap;
    _glowBR.hidden = cheap;
    _glowTL.shadowOpacity = 0.12 * LG.rim;
    _glowBR.shadowOpacity = 0.06 * LG.rim;
    LGSetConic(_rimLayer, 0.16 * LG.rim, 0.80 * LG.rim, 0.09);
    LGSetConic(_innerRimLayer, 0.03 * LG.rim, 0.20 * LG.rim, 0.09);

    _shadowLayer.hidden = (_kind != LGKindDock) || LG.shadow <= 0.01;
    _shadowLayer.shadowColor = [UIColor blackColor].CGColor;
    _shadowLayer.shadowOpacity = LG.shadow;
    _shadowLayer.shadowRadius = 14.0;
    _shadowLayer.shadowOffset = CGSizeMake(0.0, 5.0);

    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.bounds;
    if (CGRectIsEmpty(b)) return;
    CGFloat r = MIN(_radius, MIN(b.size.width, b.size.height) / 2.0);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    if (_backdrop) {
        _backdrop.frame = b;
        CALayer *bl = _backdrop.layer;
        if (_edgeBackdrop) {
            const CGFloat e = 4.0; // width of the sharp edge band
            CAShapeLayer *mm = (CAShapeLayer *)bl.mask;
            mm.frame = bl.bounds;
            mm.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, e - 0.5, e - 0.5)
                                                 cornerRadius:MAX(r - (e - 0.5), 0)].CGPath;
            _edgeBackdrop.frame = b;
            CAShapeLayer *em = (CAShapeLayer *)_edgeBackdrop.layer.mask;
            em.frame = _edgeBackdrop.layer.bounds;
            em.lineWidth = e;
            em.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, e / 2.0, e / 2.0)
                                                 cornerRadius:MAX(r - e / 2.0, 0)].CGPath;
        } else {
            bl.cornerRadius = r;
            bl.masksToBounds = YES;
            LGSet(bl, @"continuousCorners", @YES);
        }
    }

    _tintLayer.frame = b;
    _tintLayer.cornerRadius = r;

    LGLayoutGlow(_glowTL, b, r);
    LGLayoutGlow(_glowBR, b, r);

    CGFloat w = 0.7;
    _rimLayer.frame = b;
    _rimMask.frame = _rimLayer.bounds;
    _rimMask.lineWidth = w;
    _rimMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, w / 2.0, w / 2.0)
                                               cornerRadius:MAX(r - w / 2.0, 0)].CGPath;

    CGFloat iw = 0.6, inset = w + iw / 2.0;
    _innerRimLayer.frame = b;
    _innerRimMask.frame = _innerRimLayer.bounds;
    _innerRimMask.lineWidth = iw;
    _innerRimMask.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(b, inset, inset)
                                                    cornerRadius:MAX(r - inset, 0)].CGPath;

    // Drop shadow that only shows outside the glass (not through it).
    _shadowLayer.frame = b;
    _shadowLayer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:_shadowLayer.bounds
                                                         cornerRadius:r].CGPath;
    CGFloat pad = 80.0;
    CAShapeLayer *sm = (CAShapeLayer *)_shadowLayer.mask;
    sm.frame = CGRectInset(b, -pad, -pad);
    UIBezierPath *maskPath = [UIBezierPath bezierPathWithRect:sm.bounds];
    [maskPath appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(pad, pad, b.size.width, b.size.height)
                                                    cornerRadius:r]];
    sm.path = maskPath.CGPath;

    [CATransaction commit];
}

@end

#pragma mark - Attach / layout

static char kLGGlassKey;
static char kLGScopeKey;

static LGGlassView *LGExistingGlass(UIView *host) {
    return objc_getAssociatedObject(host, &kLGGlassKey);
}

static char kLGOrigRadiusKey;
static char kLGHiddenKey;

// Remember a view's own corner settings the first time we touch them, so turning a
// feature off in Settings puts them back.
static void LGStashRadius(UIView *p) {
    if (objc_getAssociatedObject(p, &kLGOrigRadiusKey)) return;
    objc_setAssociatedObject(p, &kLGOrigRadiusKey,
                             @[@(p.layer.cornerRadius), @(p.layer.masksToBounds)],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void LGRestoreRadius(UIView *v, int maxDepth) {
    int depth = 0;
    for (UIView *p = v; p && depth < maxDepth; p = p.superview, depth++) {
        NSArray *o = objc_getAssociatedObject(p, &kLGOrigRadiusKey);
        if (!o) continue;
        p.layer.cornerRadius = [o[0] doubleValue];
        p.layer.masksToBounds = [o[1] boolValue];
        objc_setAssociatedObject(p, &kLGOrigRadiusKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

// Hide / unhide a system view, remembering that we were the ones who hid it.
static void LGSetHidden(UIView *v, BOOL hide) {
    NSNumber *mine = objc_getAssociatedObject(v, &kLGHiddenKey);
    if (hide) {
        if (!v.hidden) {
            v.hidden = YES;
            objc_setAssociatedObject(v, &kLGHiddenKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    } else if (mine) {
        v.hidden = NO;
        objc_setAssociatedObject(v, &kLGHiddenKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void LGLayoutDock(UIView *host, UIView *bg, CGRect rect, CGFloat radius, BOOL forceHostRadius) {
    LGGlassView *g = LGExistingGlass(host);
    if (!g) {
        if (!LG.dock) return;
        g = [[LGGlassView alloc] initWithKind:LGKindDock];
        g.host = host;
        objc_setAssociatedObject(host, &kLGGlassKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [host insertSubview:g atIndex:0];
        [g refresh];
    }
    if (!LG.dock) {
        g.hidden = YES;
        bg.hidden = NO;
        if (forceHostRadius) LGRestoreRadius(host, 1);
        return;
    }
    g.hidden = NO;
    bg.hidden = YES;
    g.frame = rect;
    g.radius = radius;
    if (forceHostRadius) {
        // The system rounds the platter itself (a full capsule in portrait). Use our
        // radius in every orientation so the dock matches the landscape look.
        LGStashRadius(host);
        host.layer.cornerRadius = radius;
        LGSet(host.layer, @"continuousCorners", @YES);
    }
    if (g.superview != host || host.subviews.firstObject != g) {
        [host insertSubview:g atIndex:0];
    }
}

typedef NS_ENUM(NSInteger, LGScope) { LGScopeNone = 0, LGScopeCC = 1, LGScopeWidget = 2, LGScopeBanner = 3 };

static BOOL LGInControlCenter(UIView *v) {
    for (UIView *p = v; p; p = p.superview) {
        if (strncmp(class_getName([p class]), "CCUI", 4) == 0) return YES;
    }
    return NO;
}

static BOOL LGIsFullScreen(CGSize s) {
    CGRect sc = [UIScreen mainScreen].bounds;
    CGFloat m = MIN(sc.size.width, sc.size.height) * 0.9;
    return s.width >= m && s.height >= m;
}

// Which glass surface (if any) a material view belongs to.
//   Control Center : any MTMaterialView inside a CCUI* view
//   Today widgets  : the background material of a WGWidgetPlatterView (not its header strip)
static LGScope LGScopeForMaterial(UIView *v) {
    int depth = 0;
    for (UIView *p = v; p; p = p.superview, depth++) {
        const char *n = class_getName([p class]);
        if (strncmp(n, "CCUI", 4) == 0) return LGScopeCC;
        if (strncmp(n, "WGWidgetPlatterView", 19) == 0) return LGScopeNone; // see LGLayoutWidgetPlatter
        if (strncmp(n, "NCNotification", 14) == 0 || strncmp(n, "PLPlatterView", 13) == 0) return LGScopeBanner;
    }
    return LGScopeNone;
}

static BOOL LGScopeEnabled(LGScope s) {
    switch (s) {
        case LGScopeCC:     return LG.cc;
        case LGScopeWidget: return LG.widgets;
        case LGScopeBanner: return LG.banners;
        default:            return NO;
    }
}

// iOS 26 shapes: circles for small buttons, capsules for sliders and wide pills,
// big soft-cornered squares for the modules.
static CGFloat LGCCShapeRadius(CGSize s) {
    CGFloat mn = MIN(s.width, s.height), mx = MAX(s.width, s.height);
    if (fabs(s.width - s.height) < 4.0 && mx <= 120.0) return mn / 2.0;   // round buttons
    if (mn <= 120.0 && mx >= 1.6 * mn) return mn / 2.0;                    // sliders, pills
    return MIN(30.0, mn / 2.0);                                            // modules
}

static CGFloat LGShapeRadius(LGScope scope, CGSize s) {
    if (scope == LGScopeWidget) return MIN(24.0, MIN(s.width, s.height) / 2.0);
    if (scope == LGScopeBanner) return MIN(28.0, MIN(s.width, s.height) / 2.0);
    return LGCCShapeRadius(s);
}

// Push the radius onto the view and the same-sized views above it, so the system's
// own clipping does not keep the old square-ish corners.
static void LGApplyRadius(UIView *v, CGFloat r, int maxDepth, BOOL forceClip) {
    CGSize s = v.bounds.size;
    BOOL clip = forceClip || MIN(s.width, s.height) <= 120.0;
    int depth = 0;
    for (UIView *p = v; p && depth < maxDepth; p = p.superview, depth++) {
        if (fabs(p.bounds.size.width - s.width) > 2.0 || fabs(p.bounds.size.height - s.height) > 2.0) break;
        LGStashRadius(p);
        p.layer.cornerRadius = r;
        LGSet(p.layer, @"continuousCorners", @YES);
        if (clip || p == v) p.layer.masksToBounds = YES;
    }
}

static char kLGDimKey;
static char kLGDimCheckedKey;
static NSHashTable *LGDimRegistry;

static UIView *LGDimContentHost(UIView *v) {
    if ([v isKindOfClass:[UIVisualEffectView class]]) return ((UIVisualEffectView *)v).contentView;
    return v;
}

static void LGUpdateDim(UIView *dim) {
    dim.backgroundColor = [UIColor colorWithWhite:0.0 alpha:LG.ccDim];
    dim.hidden = !(LG.cc && LG.ccDim > 0.01);
}

// Darken the full-screen (white-ish) blur behind Control Center, like iOS 26.
static void LGInstallDimIfNeeded(UIView *v) {
    UIView *dim = objc_getAssociatedObject(v, &kLGDimKey);
    if (!dim) {
        if (!LG.cc || LG.ccDim <= 0.01 || !v.window) return;
        if (objc_getAssociatedObject(v, &kLGDimCheckedKey)) return;
        CGSize s = v.bounds.size;
        if (s.width < 10.0 || s.height < 10.0) return;
        if (!LGInControlCenter(v)) {
            objc_setAssociatedObject(v, &kLGDimCheckedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return;
        }
        // In Control Center but not full-screen (yet): look again on the next layout,
        // the backdrop is often resized after it is created.
        if (!LGIsFullScreen(s)) return;
        dim = [[UIView alloc] initWithFrame:CGRectZero];
        dim.userInteractionEnabled = NO;
        dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(v, &kLGDimKey, dim, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!LGDimRegistry) LGDimRegistry = [NSHashTable weakObjectsHashTable];
        [LGDimRegistry addObject:dim];
        [LGDimContentHost(v) addSubview:dim];
    }
    LGUpdateDim(dim);
    UIView *host = LGDimContentHost(v);
    dim.frame = host.bounds;
    if (host.subviews.lastObject != dim) [host bringSubviewToFront:dim];
}

#pragma mark - Folders and Today widgets

static BOOL LGInsideGlass(UIView *v) {
    int d = 0;
    for (UIView *p = v.superview; p && d < 3; p = p.superview, d++) {
        if ([p isKindOfClass:[LGGlassView class]]) return YES;
    }
    return NO;
}

static BOOL LGIsBlurView(UIView *v) {
    if ([v isKindOfClass:[UIVisualEffectView class]]) return YES;
    NSString *n = NSStringFromClass([v class]);
    return [n containsString:@"Material"] || [n containsString:@"Backdrop"] ||
           [n containsString:@"Blur"] || [n containsString:@"EffectView"];
}

// Hide (or restore) the system's own blur views inside a host, a couple of levels deep.
static void LGSetStockHidden(UIView *host, UIView *keep, BOOL hide, int depth) {
    for (UIView *s in host.subviews) {
        if (s == keep || [s isKindOfClass:[LGGlassView class]]) continue;
        if (LGIsBlurView(s)) LGSetHidden(s, hide);
        else if (depth > 0) LGSetStockHidden(s, keep, hide, depth - 1);
    }
}

static CGFloat LGFolderRadius(CGSize s, BOOL isIcon) {
    CGFloat mn = MIN(s.width, s.height);
    return isIcon ? mn * 0.2237 : MIN(38.0, mn / 2.0);
}

// Home-screen folders: the small folder icon and the opened folder box.
// The system folder material is opaque white-ish, so it is hidden and replaced by a
// real backdrop blur with a light veil and the glass rim.
static void LGLayoutFolder(UIView *v, BOOL isIcon) {
    CGSize s = v.bounds.size;
    if (s.width < 10.0 || s.height < 10.0) return;
    LGGlassView *g = LGExistingGlass(v);
    if (!g) {
        if (!LG.folders || !v.window || LGIsFullScreen(s)) return;
        g = [[LGGlassView alloc] initWithKind:LGKindFolder];
        g.host = v;
        objc_setAssociatedObject(v, &kLGGlassKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [v addSubview:g];
        [g refresh];
    }
    BOOL on = LG.folders;
    g.hidden = !on;
    LGSetStockHidden(v, g, on, 2);
    if (!on) {
        LGRestoreRadius(v, 1);
        return;
    }
    CGFloat r = LGFolderRadius(s, isIcon);
    LGApplyRadius(v, r, 1, YES);
    g.frame = v.bounds;
    g.radius = r;
    if (v.subviews.lastObject != g) [v bringSubviewToFront:g];
}

// Fallback for iOS builds where the folder box is a plain blur view inside an SBFolder*
// container rather than SBFolderBackgroundView itself: hide that blur view and put the
// glass next to it.
static char kLGFolderFBKey;

static UIView *LGFolderHostAncestor(UIView *v) {
    int d = 0;
    for (UIView *p = v.superview; p && d < 5; p = p.superview, d++) {
        const char *n = class_getName([p class]);
        if (strcmp(n, "SBFolderBackgroundView") == 0 || strcmp(n, "SBFolderIconBackgroundView") == 0) return p;
    }
    return nil;
}

static BOOL LGInFolder(UIView *v) {
    int d = 0;
    for (UIView *p = v.superview; p && d < 6; p = p.superview, d++) {
        if (strncmp(class_getName([p class]), "SBFolder", 8) == 0) return YES;
    }
    return NO;
}

static void LGLayoutFolderBlurFallback(UIView *v) {
    UIView *sup = v.superview;
    if (!sup || LGInsideGlass(v)) return;
    LGGlassView *g = objc_getAssociatedObject(v, &kLGFolderFBKey);
    CGSize s = v.bounds.size;
    if (!g) {
        if (!LG.folders || !v.window || s.width < 50.0 || s.height < 50.0 || LGIsFullScreen(s)) return;
        if (!LGInFolder(v)) return;
        UIView *h = LGFolderHostAncestor(v);
        if (h && !LGIsFullScreen(h.bounds.size)) return; // the main folder hooks own this one
        g = [[LGGlassView alloc] initWithKind:LGKindFolder];
        g.host = v;
        objc_setAssociatedObject(v, &kLGFolderFBKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [sup insertSubview:g aboveSubview:v];
        [g refresh];
    }
    BOOL on = LG.folders;
    g.hidden = !on;
    LGSetHidden(v, on);
    if (!on) return;
    g.frame = v.frame;
    g.radius = LGFolderRadius(s, MIN(s.width, s.height) <= 110.0);
    NSUInteger vi = [sup.subviews indexOfObject:v], gi = [sup.subviews indexOfObject:g];
    if (gi != vi + 1) [sup insertSubview:g aboveSubview:v];
}

// Today widgets (side panel / Today view). Each widget is ONE card: the system draws a
// lighter header strip and a darker body with different corners, which looks like two
// stacked shapes. We stretch the body material over the whole platter, hide the header
// strip, round the platter once, and lay one glass layer over everything.
// Dark appearance: system text on widgets and banners is dark, so lighten dark labels.
static void LGWhitenLabels(UIView *root, int depth) {
    for (UIView *s in root.subviews) {
        if ([s isKindOfClass:[LGGlassView class]]) continue;
        if ([s isKindOfClass:[UILabel class]]) {
            UILabel *l = (UILabel *)s;
            UIColor *c = l.textColor;
            CGFloat r = 0, g = 0, b = 0, a = 0, w = 0;
            if (c && [c getRed:&r green:&g blue:&b alpha:&a]) {
                if (0.299 * r + 0.587 * g + 0.114 * b < 0.55 && a > 0.05) l.textColor = [UIColor colorWithWhite:0.96 alpha:a];
            } else if (c && [c getWhite:&w alpha:&a] && w < 0.55 && a > 0.05) {
                l.textColor = [UIColor colorWithWhite:0.96 alpha:a];
            }
        }
        if (depth > 0) LGWhitenLabels(s, depth - 1);
    }
}

static void LGDarkenBannerText(UIView *v) {
    UIView *top = nil;
    int d = 0;
    for (UIView *p = v.superview; p && d < 6; p = p.superview, d++) {
        const char *n = class_getName([p class]);
        if (strncmp(n, "NCNotification", 14) == 0 || strncmp(n, "PLPlatterView", 13) == 0) top = p;
    }
    if (top) LGWhitenLabels(top, 6);
}

static UIView *LGWidgetPlatterAncestor(UIView *v) {
    int d = 0;
    for (UIView *p = v.superview; p && d < 4; p = p.superview, d++) {
        if (strncmp(class_getName([p class]), "WGWidgetPlatterView", 19) == 0) return p;
    }
    return nil;
}

static void LGCollectMaterials(UIView *host, UIView *skip, NSMutableArray *out, int depth) {
    Class mat = NSClassFromString(@"MTMaterialView");
    for (UIView *s in host.subviews) {
        if (s == skip || [s isKindOfClass:[LGGlassView class]]) continue;
        if (mat && [s isKindOfClass:mat]) [out addObject:s];
        else if (depth > 0) LGCollectMaterials(s, skip, out, depth - 1);
    }
}

static void LGLayoutWidgetPlatter(UIView *p) {
    CGSize s = p.bounds.size;
    if (s.width < 40.0 || s.height < 20.0) return;
    LGGlassView *g = LGExistingGlass(p);
    if (!g) {
        if (!LG.widgets || !p.window) return;
        g = [[LGGlassView alloc] initWithKind:LGKindWidget];
        g.host = p;
        objc_setAssociatedObject(p, &kLGGlassKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [p addSubview:g];
        [g refresh];
    }
    BOOL on = LG.widgets;
    g.hidden = !on;

    NSMutableArray *mats = [NSMutableArray array];
    LGCollectMaterials(p, g, mats, 1);
    UIView *body = nil;
    for (UIView *m in mats) {
        if (!body || m.bounds.size.width * m.bounds.size.height > body.bounds.size.width * body.bounds.size.height) body = m;
    }
    BOOL unified = (body != nil && body.superview == p);
    for (UIView *m in mats) {
        if (m != body) LGSetHidden(m, on && unified);
    }
    if (!on) {
        LGRestoreRadius(p, 1);
        return;
    }
    if (unified && !CGRectEqualToRect(body.frame, p.bounds)) body.frame = p.bounds;

    CGFloat r = MIN(26.0, MIN(s.width, s.height) / 2.0);
    LGStashRadius(p);
    p.layer.cornerRadius = r;
    LGSet(p.layer, @"continuousCorners", @YES);
    p.layer.masksToBounds = YES;

    g.frame = p.bounds;
    g.radius = r;

    // Keep the glass just above the material(s) and below the widget's own content.
    NSMutableArray *others = [p.subviews mutableCopy];
    [others removeObject:g];
    NSInteger top = -1;
    for (UIView *m in mats) {
        UIView *a = m;
        while (a && a.superview != p) a = a.superview;
        NSUInteger i = a ? [others indexOfObject:a] : NSNotFound;
        if (i != NSNotFound) top = MAX(top, (NSInteger)i);
    }
    NSInteger target = top + 1;
    if ((NSInteger)[p.subviews indexOfObject:g] != target) {
        [g removeFromSuperview];
        [p insertSubview:g atIndex:target];
    }
    if (LG.dark) LGWhitenLabels(p, 5);
}

// Glass for Control Center tiles (MTMaterialViews inside CCUI views).
static void LGLayoutSurface(UIView *v) {
    UIView *plat = LGWidgetPlatterAncestor(v);
    if (plat) {
        LGLayoutWidgetPlatter(plat);
        return;
    }
    LGLayoutFolderBlurFallback(v);
    LGInstallDimIfNeeded(v);

    LGGlassView *g = LGExistingGlass(v);
    LGScope scope = LGScopeNone;
    NSNumber *cached = objc_getAssociatedObject(v, &kLGScopeKey);
    if (cached) {
        scope = (LGScope)[cached integerValue];
    } else {
        if (!v.window) return;
        CGSize s = v.bounds.size;
        if (s.width < 10.0 || s.height < 10.0) return; // wait for a real size
        scope = LGScopeForMaterial(v);
        if (scope != LGScopeNone && LGIsFullScreen(s)) scope = LGScopeNone; // full-screen backdrop
        objc_setAssociatedObject(v, &kLGScopeKey, @(scope), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (scope == LGScopeNone) return;

    if (!g) {
        if (!LGScopeEnabled(scope)) return;
        g = [[LGGlassView alloc] initWithKind:LGKindCC];
        g.host = v;
        objc_setAssociatedObject(v, &kLGGlassKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [v addSubview:g];
        [g refresh];
    }
    g.hidden = !LGScopeEnabled(scope);
    if (g.hidden) {
        LGRestoreRadius(v, 4);
        return;
    }
    CGFloat r = LGShapeRadius(scope, v.bounds.size);
    LGApplyRadius(v, r, scope == LGScopeWidget ? 2 : (scope == LGScopeBanner ? 3 : 4),
                  scope == LGScopeWidget || scope == LGScopeBanner);
    if (LG.dark && scope == LGScopeBanner) LGDarkenBannerText(v);
    g.frame = v.bounds;
    g.radius = r;
    if (v.subviews.lastObject != g) [v bringSubviewToFront:g];
}

#pragma mark - Control Center sliders (iOS 26 style glyphs)

static char kLGGlyphKey;

static UIImage *LGDrawGlyph(CGSize size, void (^draw)(CGContextRef c)) {
    UIGraphicsBeginImageContextWithOptions(size, NO, 0.0);
    CGContextRef c = UIGraphicsGetCurrentContext();
    CGContextSetLineCap(c, kCGLineCapRound);
    CGContextSetLineJoin(c, kCGLineJoinRound);
    draw(c);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

static UIImage *LGSunImage(void) {
    static UIImage *img;
    if (img) return img;
    img = LGDrawGlyph(CGSizeMake(26.0, 26.0), ^(CGContextRef c) {
        UIColor *yellow = [UIColor colorWithRed:1.0 green:0.80 blue:0.04 alpha:1.0];
        CGContextSetFillColorWithColor(c, yellow.CGColor);
        CGContextSetStrokeColorWithColor(c, yellow.CGColor);
        CGContextFillEllipseInRect(c, CGRectMake(13.0 - 4.8, 13.0 - 4.8, 9.6, 9.6));
        CGContextSetLineWidth(c, 2.0);
        for (int i = 0; i < 8; i++) {
            CGFloat a = i * M_PI / 4.0;
            CGContextMoveToPoint(c, 13.0 + cos(a) * 7.6, 13.0 + sin(a) * 7.6);
            CGContextAddLineToPoint(c, 13.0 + cos(a) * 10.4, 13.0 + sin(a) * 10.4);
            CGContextStrokePath(c);
        }
    });
    return img;
}

static UIImage *LGSpeakerImage(int waves) {
    static UIImage *cache[4];
    waves = MAX(0, MIN(3, waves));
    if (cache[waves]) return cache[waves];
    cache[waves] = LGDrawGlyph(CGSizeMake(28.0, 24.0), ^(CGContextRef c) {
        UIColor *blue = [UIColor colorWithRed:0.04 green:0.52 blue:1.0 alpha:1.0];
        CGContextSetFillColorWithColor(c, blue.CGColor);
        CGContextSetStrokeColorWithColor(c, blue.CGColor);
        CGContextSetLineWidth(c, 1.4);
        CGContextMoveToPoint(c, 3.0, 9.5);
        CGContextAddLineToPoint(c, 7.2, 9.5);
        CGContextAddLineToPoint(c, 12.5, 5.0);
        CGContextAddLineToPoint(c, 12.5, 19.0);
        CGContextAddLineToPoint(c, 7.2, 14.5);
        CGContextAddLineToPoint(c, 3.0, 14.5);
        CGContextClosePath(c);
        CGContextDrawPath(c, kCGPathFillStroke);
        CGContextSetLineWidth(c, 2.0);
        for (int i = 0; i < waves; i++) {
            CGFloat radius = 5.2 + 3.3 * i;
            CGContextAddArc(c, 12.0, 12.0, radius, -M_PI * 0.24, M_PI * 0.24, 0);
            CGContextStrokePath(c);
        }
    });
    return cache[waves];
}

// 1 = brightness, 2 = volume. Uses the owning view controllers' names, then position.
static int LGSliderKind(UIView *v) {
    for (UIResponder *r = v; r; r = r.nextResponder) {
        NSString *n = [NSStringFromClass([r class]) lowercaseString];
        if ([n containsString:@"volume"] || [n containsString:@"audio"] || [n containsString:@"sound"]) return 2;
        if ([n containsString:@"bright"] || [n containsString:@"display"]) return 1;
    }
    CGRect f = [v convertRect:v.bounds toView:nil];
    return CGRectGetMidX(f) < [UIScreen mainScreen].bounds.size.width / 2.0 ? 1 : 2;
}

static UIImageView *LGFindGlyphView(UIView *v, UIView *skip, int depth) {
    for (UIView *s in v.subviews) {
        if (s == skip) continue;
        if ([s isKindOfClass:[UIImageView class]]) {
            UIImageView *iv = (UIImageView *)s;
            if (iv.image && iv.bounds.size.width <= 44.0 && iv.bounds.size.height <= 44.0) return iv;
        }
        if (depth > 0) {
            UIImageView *f = LGFindGlyphView(s, skip, depth - 1);
            if (f) return f;
        }
    }
    return nil;
}

static char kLGSysGlyphKey;
static NSHashTable *LGSliderRegistry;

static void LGLayoutSlider(UIView *v) {
    if (!LGSliderRegistry) LGSliderRegistry = [NSHashTable weakObjectsHashTable];
    [LGSliderRegistry addObject:v];

    UIImageView *overlay = objc_getAssociatedObject(v, &kLGGlyphKey);
    UIImageView *stored = objc_getAssociatedObject(v, &kLGSysGlyphKey);
    BOOL on = LG.sliders && LG.cc;
    if (!on) {
        overlay.hidden = YES;
        if (stored) {
            stored.hidden = NO;
            stored.alpha = 1.0;
        }
        return;
    }
    CGSize s = v.bounds.size;
    if (s.width < 10.0 || s.height < 10.0) return;
    if (!overlay) {
        overlay = [[UIImageView alloc] initWithFrame:CGRectZero];
        overlay.userInteractionEnabled = NO;
        overlay.contentMode = UIViewContentModeCenter;
        // Always above the white fill, whatever order the system keeps its subviews in.
        overlay.layer.zPosition = 1000.0;
        objc_setAssociatedObject(v, &kLGGlyphKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [v addSubview:overlay];
    }
    UIImageView *sys = nil;
    UIView *k = LGViewForKey(v, @"_glyphImageView");
    if ([k isKindOfClass:[UIImageView class]]) sys = (UIImageView *)k;
    if (!sys) sys = LGFindGlyphView(v, overlay, 2);

    int kind = LGSliderKind(v);
    double value = 0.5;
    if ([v respondsToSelector:@selector(value)]) {
        @try { value = [[v valueForKey:@"value"] doubleValue]; } @catch (__unused NSException *e) {}
    }
    int waves = value <= 0.001 ? 0 : (value < 0.34 ? 1 : (value < 0.67 ? 2 : 3));
    overlay.image = (kind == 1) ? LGSunImage() : LGSpeakerImage(waves);

    CGSize gs = overlay.image.size;
    CGPoint c = CGPointMake(s.width / 2.0, s.height - 34.0);
    if (sys && !CGRectIsEmpty(sys.bounds) && sys.window) {
        c = [v convertPoint:CGPointMake(CGRectGetMidX(sys.bounds), CGRectGetMidY(sys.bounds)) fromView:sys];
    }
    overlay.frame = CGRectMake(c.x - gs.width / 2.0, c.y - gs.height / 2.0, gs.width, gs.height);
    overlay.hidden = NO;
    if (sys) {
        // Our colored glyph replaces the system's gray one. Hidden as well as transparent:
        // the system re-fades its glyph while the slider is dragged.
        sys.alpha = 0.0;
        sys.hidden = YES;
        objc_setAssociatedObject(v, &kLGSysGlyphKey, sys, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (v.subviews.lastObject != overlay) [v bringSubviewToFront:overlay];
}

#pragma mark - Status bar (iOS 26 battery / Wi-Fi / signal)

@protocol LGLegibilityFactory
+ (id)imageFromImage:(UIImage *)image withShadowImage:(UIImage *)shadow;
@end

static BOOL LGIvarInt(id obj, const char *name, int *out) {
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    if (!iv) return NO;
    const char *t = ivar_getTypeEncoding(iv);
    if (!t) return NO;
    char *base = (char *)(__bridge void *)obj + ivar_getOffset(iv);
    switch (t[0]) {
        case 'i': *out = *(int *)base; return YES;
        case 'I': *out = (int)*(unsigned int *)base; return YES;
        case 's': *out = *(short *)base; return YES;
        case 'S': *out = *(unsigned short *)base; return YES;
        case 'q': *out = (int)*(long long *)base; return YES;
        case 'Q': *out = (int)*(unsigned long long *)base; return YES;
        case 'c': *out = *(signed char *)base; return YES;
        case 'C': *out = *(unsigned char *)base; return YES;
        default:  return NO;
    }
}

// Is the original status bar glyph light (white style) or dark (black style)?
static BOOL LGImageIsLight(UIImage *img) {
    if (!img.CGImage) return YES;
    uint8_t px[4] = {0, 0, 0, 0};
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef c = CGBitmapContextCreate(px, 1, 1, 8, 4, cs,
                                           kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!c) return YES;
    CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
    CGContextDrawImage(c, CGRectMake(0, 0, 1, 1), img.CGImage);
    CGContextRelease(c);
    if (px[3] == 0) return YES;
    CGFloat lum = (0.299 * px[0] + 0.587 * px[1] + 0.114 * px[2]) / (CGFloat)px[3];
    return lum > 0.5;
}

static UIImage *LGBatteryImage(CGFloat level, BOOL charging, BOOL lowPower, BOOL light) {
    const CGFloat W = 27.0, H = 12.5;
    UIColor *fg = light ? [UIColor whiteColor] : [UIColor blackColor];
    UIColor *fill = fg;
    if (charging) fill = [UIColor colorWithRed:0.20 green:0.82 blue:0.35 alpha:1.0];
    else if (lowPower) fill = [UIColor colorWithRed:1.0 green:0.80 blue:0.0 alpha:1.0];
    else if (level <= 0.20) fill = [UIColor colorWithRed:1.0 green:0.27 blue:0.23 alpha:1.0];
    return LGDrawGlyph(CGSizeMake(W, H), ^(CGContextRef c) {
        UIBezierPath *pill = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, W, H) cornerRadius:H / 2.0];
        CGContextSetFillColorWithColor(c, [fg colorWithAlphaComponent:0.32].CGColor);
        CGContextAddPath(c, pill.CGPath);
        CGContextFillPath(c);
        CGContextSaveGState(c);
        CGContextAddPath(c, pill.CGPath);
        CGContextClip(c);
        CGContextSetFillColorWithColor(c, fill.CGColor);
        CGContextFillRect(c, CGRectMake(0, 0, MAX(level, 0.06) * W, H));
        CGContextRestoreGState(c);
    });
}

static UIImage *LGWifiImage(int bars, BOOL light) {
    const CGFloat W = 19.0, H = 14.0;
    UIColor *fg = light ? [UIColor whiteColor] : [UIColor blackColor];
    return LGDrawGlyph(CGSizeMake(W, H), ^(CGContextRef c) {
        CGPoint o = CGPointMake(W / 2.0, H - 2.0);
        for (int i = 0; i < 3; i++) {
            CGContextSetStrokeColorWithColor(c, [fg colorWithAlphaComponent:(i < bars ? 1.0 : 0.32)].CGColor);
            CGContextSetLineWidth(c, 2.5);
            CGFloat r = 4.1 + 3.3 * i;
            CGContextAddArc(c, o.x, o.y, r, -M_PI * 0.75, -M_PI * 0.25, 0);
            CGContextStrokePath(c);
        }
        CGContextSetFillColorWithColor(c, [fg colorWithAlphaComponent:(bars > 0 ? 1.0 : 0.32)].CGColor);
        CGContextFillEllipseInRect(c, CGRectMake(o.x - 1.9, o.y - 1.9, 3.8, 3.8));
    });
}

static UIImage *LGSignalImage(int bars, BOOL light) {
    const CGFloat bw = 3.3, gap = 1.6, H = 13.5;
    UIColor *fg = light ? [UIColor whiteColor] : [UIColor blackColor];
    return LGDrawGlyph(CGSizeMake(4 * bw + 3 * gap, H), ^(CGContextRef c) {
        const CGFloat heights[4] = {4.6, 7.6, 10.6, 13.5};
        for (int i = 0; i < 4; i++) {
            CGRect r = CGRectMake(i * (bw + gap), H - heights[i], bw, heights[i]);
            CGContextSetFillColorWithColor(c, [fg colorWithAlphaComponent:(i < bars ? 1.0 : 0.32)].CGColor);
            CGContextAddPath(c, [UIBezierPath bezierPathWithRoundedRect:r cornerRadius:1.2].CGPath);
            CGContextFillPath(c);
        }
    });
}

// Wrap a replacement image the way the original was returned (plain image or legibility set).
static id LGWrapLike(id orig, UIImage *img) {
    if (!img) return orig;
    if ([orig isKindOfClass:[UIImage class]]) return img;
    Class<LGLegibilityFactory> f = (Class<LGLegibilityFactory>)[orig class];
    if (![(Class)f respondsToSelector:@selector(imageFromImage:withShadowImage:)]) return orig;
    UIImage *shadow = LGDrawGlyph(img.size, ^(CGContextRef c) {});
    id set = nil;
    @try { set = [f imageFromImage:img withShadowImage:shadow]; } @catch (__unused NSException *e) {}
    return set ?: orig;
}

static UIImage *LGOrigImage(id orig) {
    if ([orig isKindOfClass:[UIImage class]]) return orig;
    if ([orig respondsToSelector:@selector(image)]) {
        id i = [orig performSelector:@selector(image)];
        if ([i isKindOfClass:[UIImage class]]) return i;
    }
    return nil;
}

#pragma mark - Hooks (SpringBoard)

%group SB

%hook SBFloatingDockPlatterView

- (void)layoutSubviews {
    %orig;
    UIView *bg = LGViewForKey(self, @"_backgroundView") ?: LGViewForKey(self, @"backgroundView");
    CGRect b = self.bounds;
    LGLayoutDock(self, bg, b, MIN(b.size.height * 0.31, 36.0), YES);
}

%end

%hook SBDockView

- (void)layoutSubviews {
    %orig;
    UIView *bg = LGViewForKey(self, @"_backgroundView");
    if (!bg || CGRectIsEmpty(bg.frame)) return;
    CGRect r = CGRectInset(bg.frame, 10.0, 8.0);
    if (r.size.height <= 0 || r.size.width <= 0) return;
    LGLayoutDock(self, bg, r, MIN(r.size.height / 2.0, 34.0), NO);
}

- (void)setBackgroundAlpha:(double)alpha {
    %orig;
    LGGlassView *g = LGExistingGlass(self);
    if (g) g.alpha = alpha;
}

%end

%hook MTMaterialView

- (void)didMoveToWindow {
    %orig;
    LGLayoutSurface(self);
}

- (void)layoutSubviews {
    %orig;
    LGLayoutSurface(self);
}

%end

%hook WGWidgetPlatterView

- (void)layoutSubviews {
    %orig;
    LGLayoutWidgetPlatter(self);
}

%end

%hook UIVisualEffectView

- (void)layoutSubviews {
    %orig;
    LGInstallDimIfNeeded(self);
    LGLayoutFolderBlurFallback(self);
}

%end

%hook _UIBackdropView

- (void)layoutSubviews {
    %orig;
    LGInstallDimIfNeeded(self);
    LGLayoutFolderBlurFallback(self);
}

%end

%hook SBFolderIconBackgroundView

- (void)layoutSubviews {
    %orig;
    LGLayoutFolder(self, YES);
}

%end

%hook SBFolderBackgroundView

- (void)layoutSubviews {
    %orig;
    LGLayoutFolder(self, NO);
}

%end

%hook CCUIContinuousSliderView

- (void)layoutSubviews {
    %orig;
    LGLayoutSlider(self);
}

%end

%hook CCUIModuleSliderView

- (void)layoutSubviews {
    %orig;
    LGLayoutSlider(self);
}

%end

%end // group SB

#pragma mark - Hooks (status bar, runs in every UIKit app)

static NSCache *LGImageCache;

static UIImage *LGCachedImage(NSString *key, UIImage *(^make)(void)) {
    if (!LGImageCache) LGImageCache = [[NSCache alloc] init];
    UIImage *i = [LGImageCache objectForKey:key];
    if (!i) {
        i = make();
        if (i) [LGImageCache setObject:i forKey:key];
    }
    return i;
}

// Level from the status bar item itself (what the system is showing), charging from UIDevice.
static BOOL LGBatteryInfo(id view, CGFloat *level, BOOL *charging) {
    BOOL have = NO;
    int cap = -1;
    if (LGIvarInt(view, "_capacity", &cap) && cap >= 0 && cap <= 100) {
        *level = cap / 100.0;
        have = YES;
    }
    UIDevice *d = [UIDevice currentDevice];
    if (!d.batteryMonitoringEnabled) d.batteryMonitoringEnabled = YES;
    if (!have && d.batteryLevel >= 0.0f) {
        *level = d.batteryLevel;
        have = YES;
    }
    *charging = (d.batteryState == UIDeviceBatteryStateCharging || d.batteryState == UIDeviceBatteryStateFull);
    return have;
}

%group StatusBarBattery

%hook UIStatusBarBatteryItemView

- (id)contentsImage {
    id orig = %orig;
    UIImage *oi = LGOrigImage(orig);
    if (!LG.statusBar || !oi) return orig;
    CGFloat level = 0.0;
    BOOL charging = NO;
    if (!LGBatteryInfo(self, &level, &charging)) return orig;
    int pct = (int)lround(MAX(0.0, MIN(1.0, level)) * 100.0);
    BOOL low = [NSProcessInfo processInfo].isLowPowerModeEnabled;
    BOOL light = LGImageIsLight(oi);
    NSString *key = [NSString stringWithFormat:@"b%d.%d.%d.%d", pct, charging, low, light];
    UIImage *img = LGCachedImage(key, ^UIImage *{ return LGBatteryImage(pct / 100.0, charging, low, light); });
    return LGWrapLike(orig, img);
}

%end

%end // group StatusBarBattery

%group StatusBarWifi

%hook UIStatusBarDataNetworkItemView

- (id)contentsImage {
    id orig = %orig;
    UIImage *oi = LGOrigImage(orig);
    if (!LG.statusBar || !oi) return orig;
    int type = -1;
    if (!LGIvarInt(self, "_dataNetworkType", &type) || type != 5) return orig; // 5 = Wi-Fi
    int bars = 3;
    LGIvarInt(self, "_wifiStrengthBars", &bars);
    bars = MAX(0, MIN(3, bars));
    BOOL light = LGImageIsLight(oi);
    NSString *key = [NSString stringWithFormat:@"w%d.%d", bars, light];
    UIImage *img = LGCachedImage(key, ^UIImage *{ return LGWifiImage(bars, light); });
    return LGWrapLike(orig, img);
}

%end

%end // group StatusBarWifi

%group StatusBarSignal

%hook UIStatusBarSignalStrengthItemView

- (id)contentsImage {
    id orig = %orig;
    UIImage *oi = LGOrigImage(orig);
    if (!LG.statusBar || !oi) return orig;
    int n = -1;
    if (!LGIvarInt(self, "_signalStrengthBars", &n)) return orig;
    n = MAX(0, MIN(5, n));
    int bars = (int)lround(n * 4.0 / 5.0);
    BOOL light = LGImageIsLight(oi);
    NSString *key = [NSString stringWithFormat:@"s%d.%d", bars, light];
    UIImage *img = LGCachedImage(key, ^UIImage *{ return LGSignalImage(bars, light); });
    return LGWrapLike(orig, img);
}

%end

%end // group StatusBarSignal

#pragma mark - AirPods connection popup (SpringBoard)

// Battery ring: gray track, green arc, a bolt while charging.
@interface LGBatteryRing : UIView
@property (nonatomic) CGFloat level;     // 0...1, negative = unknown
@property (nonatomic) BOOL charging;
@end

@implementation LGBatteryRing
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
    }
    return self;
}
- (void)drawRect:(CGRect)rect {
    CGFloat lw = 3.5, w = self.bounds.size.width;
    CGRect r = CGRectInset(self.bounds, lw / 2.0, lw / 2.0);
    UIColor *green = [UIColor colorWithRed:52.0/255.0 green:199.0/255.0 blue:89.0/255.0 alpha:1.0];
    UIBezierPath *track = [UIBezierPath bezierPathWithOvalInRect:r];
    track.lineWidth = lw;
    BOOL full = _level >= 0.995;
    [(full && _charging ? green : [UIColor colorWithWhite:1.0 alpha:0.14]) setStroke];
    [track stroke];
    if (_level > 0.0 && !(full && _charging)) {
        CGPoint c = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
        UIBezierPath *arc = [UIBezierPath bezierPathWithArcCenter:c radius:r.size.width / 2.0
                                                       startAngle:-M_PI_2
                                                         endAngle:-M_PI_2 + 2.0 * M_PI * MIN(1.0, _level)
                                                        clockwise:YES];
        arc.lineWidth = lw;
        arc.lineCapStyle = kCGLineCapRound;
        [green setStroke];
        [arc stroke];
    }
    if (_charging) {
        CGPoint pts[6] = { {0.02,-0.30}, {-0.15,0.04}, {-0.01,0.04}, {-0.05,0.30}, {0.15,-0.06}, {0.01,-0.06} };
        UIBezierPath *b = [UIBezierPath bezierPath];
        for (int i = 0; i < 6; i++) {
            CGPoint p = CGPointMake(CGRectGetMidX(self.bounds) + pts[i].x * w, CGRectGetMidY(self.bounds) + pts[i].y * w);
            if (i == 0) [b moveToPoint:p]; else [b addLineToPoint:p];
        }
        [b closePath];
        [green setFill];
        [b fill];
    }
}
@end

// Original vector artwork (no Apple assets): two earbuds and a case.
static void LGGradientFill(CGContextRef c, UIBezierPath *path, UIColor *top, UIColor *bottom) {
    CGContextSaveGState(c);
    [path addClip];
    CGRect b = path.bounds;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *cols = @[(__bridge id)top.CGColor, (__bridge id)bottom.CGColor];
    CGGradientRef gr = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)cols, NULL);
    CGContextDrawLinearGradient(c, gr, CGPointMake(b.origin.x, b.origin.y), CGPointMake(b.origin.x + b.size.width * 0.35, CGRectGetMaxY(b)), 0);
    CGGradientRelease(gr);
    CGColorSpaceRelease(cs);
    CGContextRestoreGState(c);
}

static UIImage *LGBudsImage(void) {
    return LGDrawGlyph(CGSizeMake(170, 140), ^(CGContextRef c) {
        UIColor *hi = [UIColor colorWithWhite:0.98 alpha:1.0], *lo = [UIColor colorWithWhite:0.78 alpha:1.0];
        for (int side = 0; side < 2; side++) {
            CGFloat ox = side == 0 ? 4.0 : 96.0;
            UIBezierPath *stem = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(ox + 12, 54, 20, 78) cornerRadius:10.0];
            LGGradientFill(c, stem, hi, lo);
            UIBezierPath *head = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(ox, 6, 70, 62)];
            LGGradientFill(c, head, hi, [UIColor colorWithWhite:0.80 alpha:1.0]);
            [[UIColor colorWithWhite:0.18 alpha:0.85] setFill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(ox + (side == 0 ? 20 : 34), 28, 16, 12)] fill];
        }
    });
}

static UIImage *LGCaseImage(BOOL charging) {
    return LGDrawGlyph(CGSizeMake(150, 130), ^(CGContextRef c) {
        UIBezierPath *body = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(2, 8, 146, 116) cornerRadius:40.0];
        LGGradientFill(c, body, [UIColor colorWithWhite:0.97 alpha:1.0], [UIColor colorWithWhite:0.76 alpha:1.0]);
        [[UIColor colorWithWhite:0.55 alpha:0.35] setStroke];
        UIBezierPath *seam = [UIBezierPath bezierPath];
        seam.lineWidth = 1.0;
        [seam moveToPoint:CGPointMake(4, 50)];
        [seam addLineToPoint:CGPointMake(146, 50)];
        [seam stroke];
        [[UIColor colorWithWhite:0.62 alpha:0.5] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(48, 30, 54, 9) cornerRadius:4.5] fill];
        [(charging ? [UIColor colorWithRed:52/255.0 green:199/255.0 blue:89/255.0 alpha:1.0] : [UIColor colorWithWhite:0.5 alpha:0.6]) setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(72.5, 78, 5, 5)] fill];
    });
}

@interface LGAirPodsController : UIViewController
@property (nonatomic, strong) NSDictionary *info;
@property (nonatomic, copy) void (^onDismiss)(void);
- (void)animateIn;
- (void)dismissAnimated;
@end

@implementation LGAirPodsController {
    UIView *_dim, *_card, *_closeBtn;
    UILabel *_title, *_budLabel, *_caseLabel;
    UIImageView *_buds, *_case;
    LGBatteryRing *_budRing, *_caseRing;
    BOOL _closing;
}
- (BOOL)shouldAutorotate { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
- (BOOL)prefersStatusBarHidden { return NO; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    _dim = [[UIView alloc] initWithFrame:self.view.bounds];
    _dim.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.45];
    _dim.alpha = 0.0;
    _dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissAnimated)]];
    [self.view addSubview:_dim];

    _card = [[UIView alloc] initWithFrame:CGRectZero];
    _card.backgroundColor = [UIColor colorWithWhite:0.11 alpha:0.98];
    _card.layer.cornerRadius = 44.0;
    LGSet(_card.layer, @"continuousCorners", @YES);
    _card.layer.borderWidth = 0.5;
    _card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
    _card.layer.shadowColor = [UIColor blackColor].CGColor;
    _card.layer.shadowOpacity = 0.35;
    _card.layer.shadowRadius = 30.0;
    _card.layer.shadowOffset = CGSizeMake(0, 12);
    [self.view addSubview:_card];

    NSString *name = [self.info[@"name"] length] ? self.info[@"name"] : @"AirPods";
    _title = [[UILabel alloc] init];
    _title.text = name;
    _title.textColor = [UIColor whiteColor];
    _title.font = [UIFont systemFontOfSize:30.0 weight:UIFontWeightBold];
    _title.textAlignment = NSTextAlignmentCenter;
    _title.adjustsFontSizeToFitWidth = YES;
    _title.minimumScaleFactor = 0.6;
    [_card addSubview:_title];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeCustom];
    close.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.14];
    [close addTarget:self action:@selector(dismissAnimated) forControlEvents:UIControlEventTouchUpInside];
    UIImage *x = LGDrawGlyph(CGSizeMake(16, 16), ^(CGContextRef c) {
        UIBezierPath *p = [UIBezierPath bezierPath];
        p.lineWidth = 2.2;
        p.lineCapStyle = kCGLineCapRound;
        [p moveToPoint:CGPointMake(2, 2)]; [p addLineToPoint:CGPointMake(14, 14)];
        [p moveToPoint:CGPointMake(14, 2)]; [p addLineToPoint:CGPointMake(2, 14)];
        [[UIColor whiteColor] setStroke];
        [p stroke];
    });
    [close setImage:x forState:UIControlStateNormal];
    _closeBtn = close;
    [_card addSubview:close];

    _buds = [[UIImageView alloc] initWithImage:LGBudsImage()];
    _buds.contentMode = UIViewContentModeScaleAspectFit;
    _case = [[UIImageView alloc] initWithImage:LGCaseImage([self.info[@"caseCharging"] boolValue])];
    _case.contentMode = UIViewContentModeScaleAspectFit;
    [_card addSubview:_buds];
    [_card addSubview:_case];
    for (UIView *v in @[_buds, _case]) {
        CATransform3D t = CATransform3DIdentity;
        t.m34 = -1.0 / 600.0;
        v.layer.transform = t;
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.rotation.y"];
        a.fromValue = @(-0.32);
        a.toValue = @(0.32);
        a.duration = 2.6;
        a.autoreverses = YES;
        a.repeatCount = HUGE_VALF;
        a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [v.layer addAnimation:a forKey:@"lg.spin"];
    }

    CGFloat left = [self.info[@"left"] doubleValue], right = [self.info[@"right"] doubleValue];
    CGFloat budLevel = (left >= 0 && right >= 0) ? MIN(left, right) : MAX(left, right);
    CGFloat caseLevel = self.info[@"case"] ? [self.info[@"case"] doubleValue] : -1.0;
    _budRing = [[LGBatteryRing alloc] initWithFrame:CGRectMake(0, 0, 50, 50)];
    _budRing.level = budLevel < 0 ? -1.0 : budLevel / 100.0;
    _budRing.charging = [self.info[@"leftCharging"] boolValue] || [self.info[@"rightCharging"] boolValue];
    _caseRing = [[LGBatteryRing alloc] initWithFrame:CGRectMake(0, 0, 50, 50)];
    _caseRing.level = caseLevel < 0 ? -1.0 : caseLevel / 100.0;
    _caseRing.charging = [self.info[@"caseCharging"] boolValue];
    [_card addSubview:_budRing];
    [_card addSubview:_caseRing];

    _budLabel = [[UILabel alloc] init];
    _caseLabel = [[UILabel alloc] init];
    for (UILabel *l in @[_budLabel, _caseLabel]) {
        l.textColor = [UIColor whiteColor];
        l.font = [UIFont systemFontOfSize:22.0 weight:UIFontWeightRegular];
        l.textAlignment = NSTextAlignmentCenter;
        [_card addSubview:l];
    }
    _budLabel.text = budLevel < 0 ? @"—" : [NSString stringWithFormat:@"%d%%", (int)lround(budLevel)];
    _caseLabel.text = caseLevel < 0 ? @"—" : [NSString stringWithFormat:@"%d%%", (int)lround(caseLevel)];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize b = self.view.bounds.size;
    BOOL sheet = b.width < 500.0;
    CGFloat cw = sheet ? b.width - 16.0 : MIN(380.0, b.width - 40.0), ch = 380.0;
    CGRect f = sheet ? CGRectMake(8, b.height - ch - 8, cw, ch)
                     : CGRectMake(floor((b.width - cw) / 2.0), floor((b.height - ch) / 2.0), cw, ch);
    if (!CGAffineTransformIsIdentity(_card.transform)) return;     // mid-animation
    _card.frame = f;
    _title.frame = CGRectMake(56, 30, cw - 112, 40);
    _closeBtn.frame = CGRectMake(cw - 66, 28, 40, 40);
    _closeBtn.layer.cornerRadius = 20.0;
    CGFloat lx = cw * 0.30, rx = cw * 0.72;
    _buds.frame = CGRectMake(lx - 80, 100, 160, 132);
    _case.frame = CGRectMake(rx - 68, 104, 136, 118);
    _budRing.center = CGPointMake(lx, 270);
    _caseRing.center = CGPointMake(rx, 270);
    _budLabel.frame = CGRectMake(lx - 60, 306, 120, 30);
    _caseLabel.frame = CGRectMake(rx - 60, 306, 120, 30);
}

- (void)animateIn {
    [self.view layoutIfNeeded];
    _card.alpha = 0.0;
    _card.transform = CGAffineTransformMakeScale(0.88, 0.88);
    [UIView animateWithDuration:0.55 delay:0.0 usingSpringWithDamping:0.78 initialSpringVelocity:0.6
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self->_card.alpha = 1.0;
        self->_card.transform = CGAffineTransformIdentity;
        self->_dim.alpha = 1.0;
    } completion:nil];
}

- (void)dismissAnimated {
    if (_closing) return;
    _closing = YES;
    [UIView animateWithDuration:0.22 animations:^{
        self->_card.alpha = 0.0;
        self->_card.transform = CGAffineTransformMakeScale(0.94, 0.94);
        self->_dim.alpha = 0.0;
    } completion:^(BOOL done) {
        if (self.onDismiss) self.onDismiss();
    }];
}
@end

static UIWindow *LGAirPodsWindow;
static CFAbsoluteTime LGAirPodsLastShown;

static void LGShowAirPodsPopup(NSDictionary *info) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (LGAirPodsWindow) return;
        LGAirPodsLastShown = CFAbsoluteTimeGetCurrent();
        UIWindow *w = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        w.windowLevel = UIWindowLevelAlert + 100.0;
        w.backgroundColor = [UIColor clearColor];
        LGAirPodsController *vc = [[LGAirPodsController alloc] init];
        vc.info = info;
        __weak UIWindow *weakW = w;
        vc.onDismiss = ^{
            weakW.hidden = YES;
            LGAirPodsWindow = nil;
        };
        w.rootViewController = vc;
        w.hidden = NO;
        LGAirPodsWindow = w;
        [vc animateIn];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (LGAirPodsWindow == w) [vc dismissAnimated];
        });
    });
}

static NSNumber *LGKVCNumber(id obj, NSArray<NSString *> *keys) {
    for (NSString *k in keys) {
        @try {
            id v = [obj valueForKey:k];
            if ([v isKindOfClass:[NSNumber class]]) return v;
        } @catch (__unused NSException *e) {}
    }
    return nil;
}

static NSString *LGKVCString(id obj, NSArray<NSString *> *keys) {
    for (NSString *k in keys) {
        @try {
            id v = [obj valueForKey:k];
            if ([v isKindOfClass:[NSString class]] && [v length]) return v;
        } @catch (__unused NSException *e) {}
    }
    return nil;
}

static CGFloat LGPercent(NSNumber *n) {
    if (!n) return -1.0;
    double v = n.doubleValue;
    if (v < 0.0) return -1.0;
    return (v <= 1.0 && v > 0.0) ? v * 100.0 : v;    // some APIs report 0...1, others 0...100
}

// Collect AirPods battery data from BluetoothManager and BatteryCenter (private, probed at runtime).
static NSDictionary *LGAirPodsInfo(void) {
    NSString *name = nil;
    CGFloat left = -1, right = -1, cs = -1;
    BOOL lc = NO, rc = NO, cc = NO, found = NO;

    dlopen("/System/Library/PrivateFrameworks/BluetoothManager.framework/BluetoothManager", RTLD_LAZY);
    Class bm = NSClassFromString(@"BluetoothManager");
    if ([bm respondsToSelector:@selector(sharedInstance)]) {
        id mgr = [bm performSelector:@selector(sharedInstance)];
        NSArray *devs = [mgr respondsToSelector:@selector(connectedDevices)] ? [mgr performSelector:@selector(connectedDevices)] : nil;
        for (id d in devs) {
            NSString *n = LGKVCString(d, @[@"name"]);
            if (![n localizedCaseInsensitiveContainsString:@"airpods"]) continue;
            found = YES;
            name = n;
            CGFloat l = LGPercent(LGKVCNumber(d, @[@"batteryLevelLeft"]));
            CGFloat r = LGPercent(LGKVCNumber(d, @[@"batteryLevelRight"]));
            CGFloat c = LGPercent(LGKVCNumber(d, @[@"batteryLevelCase"]));
            CGFloat single = LGPercent(LGKVCNumber(d, @[@"batteryLevel", @"batteryLevelSingle", @"batteryPercentSingle"]));
            if (l >= 0) left = l;
            if (r >= 0) right = r;
            if (c >= 0) cs = c;
            if (left < 0 && right < 0 && single >= 0) { left = single; right = single; }
        }
    }

    dlopen("/System/Library/PrivateFrameworks/BatteryCenter.framework/BatteryCenter", RTLD_LAZY);
    Class bc = NSClassFromString(@"BCBatteryDeviceController");
    if ([bc respondsToSelector:@selector(sharedInstance)]) {
        id ctrl = [bc performSelector:@selector(sharedInstance)];
        NSArray *devs = [ctrl respondsToSelector:@selector(connectedDevices)] ? [ctrl performSelector:@selector(connectedDevices)] : nil;
        for (id d in devs) {
            NSString *n = LGKVCString(d, @[@"name"]);
            if (!n) continue;
            NSString *low = n.lowercaseString;
            if (![low containsString:@"airpods"] && ![low containsString:@"case"]) continue;
            found = YES;
            if (!name && [low containsString:@"airpods"]) name = n;
            CGFloat p = LGPercent(LGKVCNumber(d, @[@"percentCharge"]));
            BOOL ch = [LGKVCNumber(d, @[@"charging", @"isCharging"]) boolValue];
            if ([low containsString:@"case"]) { if (p >= 0) cs = p; cc = ch; }
            else if ([low containsString:@"left"]) { if (p >= 0) left = p; lc = ch; }
            else if ([low containsString:@"right"]) { if (p >= 0) right = p; rc = ch; }
            else { if (p >= 0 && left < 0) left = p; if (p >= 0 && right < 0) right = p; lc = lc || ch; rc = rc || ch; }
        }
    }
    if (!found) return nil;
    return @{ @"name": name ?: @"AirPods", @"left": @(left), @"right": @(right), @"case": @(cs),
              @"leftCharging": @(lc), @"rightCharging": @(rc), @"caseCharging": @(cc) };
}

static void LGAirPodsDidConnect(NSString *nameHint) {
    if (!LG.airpods) return;
    if (nameHint.length && ![nameHint localizedCaseInsensitiveContainsString:@"airpods"]) return;
    if (CFAbsoluteTimeGetCurrent() - LGAirPodsLastShown < 30.0) return;
    // Battery values arrive a moment after the connection.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSDictionary *info = LGAirPodsInfo();
        if (!info && nameHint.length) info = @{ @"name": nameHint, @"left": @-1, @"right": @-1, @"case": @-1 };
        if (info) LGShowAirPodsPopup(info);
    });
}

static void LGShowAirPodsPreview(void) {
    LGShowAirPodsPopup(@{ @"name": [UIDevice currentDevice].name.length ? [NSString stringWithFormat:@"%@’s AirPods", [UIDevice currentDevice].name] : @"AirPods",
                          @"left": @100, @"right": @100, @"case": @28,
                          @"leftCharging": @YES, @"rightCharging": @YES, @"caseCharging": @NO });
}

static void LGInstallAirPodsObservers(void) {
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserverForName:@"BluetoothDeviceConnectSuccessNotification" object:nil
                     queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) {
        NSString *nm = nil;
        @try { nm = [n.object valueForKey:@"name"]; } @catch (__unused NSException *e) {}
        LGAirPodsDidConnect([nm isKindOfClass:[NSString class]] ? nm : nil);
    }];
    // Public fallback: a new Bluetooth output route that looks like AirPods.
    [nc addObserverForName:@"AVAudioSessionRouteChangeNotification" object:nil
                     queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) {
        if ([n.userInfo[@"AVAudioSessionRouteChangeReasonKey"] integerValue] != 1) return;   // new device available
        id route = n.userInfo[@"AVAudioSessionRouteChangePreviousRouteKey"];
        (void)route;
        LGAirPodsDidConnect(nil);
    }];
}

#pragma mark - UIKit-wide restyle (runs inside every app, never in SpringBoard)

static char kLGBtnGlassKey;

static BOOL LGAppAllowed(void) {
    NSBundle *mb = [NSBundle mainBundle];
    if (![mb.bundlePath hasSuffix:@".app"]) return NO;          // daemons, extensions, helpers
    NSString *bid = mb.bundleIdentifier ?: @"";
    if ([bid isEqualToString:@"com.apple.springboard"]) return NO;
    id ex = LGCopyPref(@"excludedApps");                         // optional array of bundle ids
    if ([ex isKindOfClass:[NSArray class]] && [ex containsObject:bid]) return NO;
    return YES;
}

// --- switches: wide gray track, green when on
static void LGStyleSwitch(UISwitch *sw) {
    if (!LG.uiSwitch) return;
    CGFloat h = sw.bounds.size.height;
    if (h < 10.0) return;
    UIColor *off = [UIColor colorWithWhite:0.90 alpha:1.0];
    sw.onTintColor = [UIColor colorWithRed:52.0/255.0 green:199.0/255.0 blue:89.0/255.0 alpha:1.0];
    sw.tintColor = off;
    sw.backgroundColor = off;
    sw.layer.cornerRadius = h / 2.0;
    sw.layer.masksToBounds = YES;
}

// --- search fields: full capsule
static void LGStyleSearchBar(UISearchBar *bar) {
    if (!LG.uiSearch) return;
    UIView *field = LGViewForKey(bar, @"_searchField");
    if (!field) field = LGViewForKey(bar, @"searchField");
    if (!field) return;
    CGFloat h = field.bounds.size.height;
    if (h < 10.0) return;
    field.layer.cornerRadius = h / 2.0;
    field.layer.masksToBounds = YES;
    for (UIView *s in field.subviews) {
        if (fabs(s.bounds.size.height - h) < 1.0) {
            s.layer.cornerRadius = h / 2.0;
            s.layer.masksToBounds = YES;
        }
    }
}

// --- bars: no hairline, the bar material fades out softly at its content edge
static void LGRestyleBar(UIView *bar, BOOL top) {
    if (!LG.uiBars) return;
    for (UIView *s in bar.subviews) {
        if (strcmp(class_getName([s class]), "_UIBarBackground") != 0) continue;
        CGSize sz = s.bounds.size;
        if (sz.height < 10.0) continue;
        UIView *hair = LGViewForKey(s, @"_shadowView");
        hair.hidden = YES;
        CAGradientLayer *m = [s.layer.mask isKindOfClass:[CAGradientLayer class]] ? (CAGradientLayer *)s.layer.mask : nil;
        if (!m) {
            m = [CAGradientLayer layer];
            m.startPoint = CGPointMake(0.5, 0.0);
            m.endPoint = CGPointMake(0.5, 1.0);
            s.layer.mask = m;
        }
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        m.frame = s.bounds;
        CGFloat f = MIN(14.0, sz.height * 0.4) / sz.height;
        CGColorRef on = [UIColor blackColor].CGColor, off = [UIColor clearColor].CGColor;
        if (top) {
            m.colors = @[(__bridge id)on, (__bridge id)on, (__bridge id)off];
            m.locations = @[@0.0, @(1.0 - f), @1.0];
        } else {
            m.colors = @[(__bridge id)off, (__bridge id)on, (__bridge id)on];
            m.locations = @[@0.0, @(f), @1.0];
        }
        [CATransaction commit];
    }
}

// --- bar buttons: small glass capsule behind the title / icon
static void LGLayoutBarButton(UIView *b) {
    LGGlassView *g = objc_getAssociatedObject(b, &kLGBtnGlassKey);
    CGSize s = b.bounds.size;
    if (!g) {
        if (!LG.uiButtons || !b.window || s.width < 18.0 || s.height < 18.0) return;
        g = [[LGGlassView alloc] initWithKind:LGKindButton];
        g.host = b;
        objc_setAssociatedObject(b, &kLGBtnGlassKey, g, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [b insertSubview:g atIndex:0];
        [g refresh];
    }
    g.hidden = !LG.uiButtons;
    if (g.hidden) return;
    CGRect r = CGRectInset(b.bounds, -6.0, -1.0);
    g.frame = r;
    g.radius = r.size.height / 2.0;
    if (b.subviews.firstObject != g) [b insertSubview:g atIndex:0];
}

// --- alerts and action sheets
static void LGStyleActionGroup(UIView *v) {
    if (!LG.uiAlerts) return;
    CGSize s = v.bounds.size;
    if (s.height < 20.0) return;
    v.layer.cornerRadius = MIN(30.0, MIN(s.width, s.height) / 2.0);
    LGSet(v.layer, @"continuousCorners", @YES);
    v.layer.masksToBounds = YES;
}

// --- grouped lists (Settings and friends): inset, rounded cards like iOS 26
static UITableView *LGTableViewFor(UIView *cell) {
    UIView *p = cell.superview;
    for (int i = 0; p && i < 3; i++, p = p.superview) {
        if ([p isKindOfClass:[UITableView class]]) return (UITableView *)p;
    }
    return nil;
}

static void LGInsetCellFrame(UITableViewCell *c, CGRect *f) {
    if (!LG.uiLists) return;
    UITableView *tv = LGTableViewFor(c);
    if (!tv || tv.style != UITableViewStyleGrouped) return;
    CGFloat tw = tv.bounds.size.width;
    if (tw < 200.0 || tw > 700.0) return;              // iPad-sized tables are already inset by the system
    if (fabs(f->size.width - tw) > 1.0) return;        // not full width: already inset
    f->origin.x += 16.0;
    f->size.width -= 32.0;
}

static void LGStyleCell(UITableViewCell *c) {
    if (!LG.uiLists) return;
    UITableView *tv = LGTableViewFor(c);
    if (!tv || tv.style != UITableViewStyleGrouped) return;
    NSIndexPath *ip = [tv indexPathForCell:c];
    if (!ip) return;
    NSInteger n = [tv numberOfRowsInSection:ip.section];
    CACornerMask m = 0;
    if (ip.row == 0) m |= kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    if (ip.row == n - 1) m |= kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    if (!m) {
        c.layer.cornerRadius = 0.0;
        return;
    }
    c.layer.maskedCorners = m;
    c.layer.cornerRadius = MIN(26.0, c.bounds.size.height / 2.0);
    LGSet(c.layer, @"continuousCorners", @YES);
    c.layer.masksToBounds = YES;
}

%group UIKitSwitch
%hook UISwitch
- (void)didMoveToWindow {
    %orig;
    LGStyleSwitch(self);
}
%end
%end

%group UIKitSearch
%hook UISearchBar
- (void)layoutSubviews {
    %orig;
    LGStyleSearchBar(self);
}
%end
%end

%group UIKitBars
%hook UINavigationBar
- (void)layoutSubviews {
    %orig;
    LGRestyleBar(self, YES);
}
%end
%hook UIToolbar
- (void)layoutSubviews {
    %orig;
    LGRestyleBar(self, NO);
}
%end
%hook UITabBar
- (void)layoutSubviews {
    %orig;
    LGRestyleBar(self, NO);
}
%end
%end

%group UIKitButtons
%hook UINavigationButton
- (void)layoutSubviews {
    %orig;
    LGLayoutBarButton(self);
}
%end
%hook UIToolbarButton
- (void)layoutSubviews {
    %orig;
    LGLayoutBarButton(self);
}
%end
%end

%group UIKitAlerts
%hook _UIInterfaceActionGroupView
- (void)layoutSubviews {
    %orig;
    LGStyleActionGroup(self);
}
%end
%end

%group UIKitLists
%hook UITableViewCell
- (void)setFrame:(CGRect)frame {
    LGInsetCellFrame(self, &frame);
    %orig(frame);
}
- (void)layoutSubviews {
    %orig;
    LGStyleCell(self);
}
%end
%end

#pragma mark - Live preference updates

static void LGPrefsChanged(CFNotificationCenterRef center, void *observer,
                           CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        LGLoadPrefs();
        if (LGBoolPref(@"airpodsPreview", NO)) {
            CFPreferencesSetAppValue(CFSTR("airpodsPreview"), kCFBooleanFalse, (__bridge CFStringRef)LG_PREFS_ID);
            CFPreferencesAppSynchronize((__bridge CFStringRef)LG_PREFS_ID);
            LGShowAirPodsPreview();
        }
        for (LGGlassView *g in [LGRegistry allObjects]) {
            [g refresh];
            [g.host setNeedsLayout];
        }
        for (UIView *sl in [LGSliderRegistry allObjects]) [sl setNeedsLayout];
        for (UIView *dim in [LGDimRegistry allObjects]) {
            LGUpdateDim(dim);
            [dim.superview setNeedsLayout];
        }
    });
}

static BOOL LGClassResponds(const char *cls, SEL sel) {
    Class c = objc_getClass(cls);
    return c && class_getInstanceMethod(c, sel) != NULL;
}

%ctor {
    @autoreleasepool {
        LGLoadPrefs();
        BOOL isSB = [[[NSBundle mainBundle] bundleIdentifier] isEqualToString:@"com.apple.springboard"];

        if (isSB) {
            // First run: make the Performance Mode switch show the real (automatic) state.
            if (!LGCopyPref(@"liteMode")) {
                CFPreferencesSetAppValue(CFSTR("liteMode"),
                    LG.lite ? kCFBooleanTrue : kCFBooleanFalse, (__bridge CFStringRef)LG_PREFS_ID);
                CFPreferencesAppSynchronize((__bridge CFStringRef)LG_PREFS_ID);
            }
            %init(SB);
            if (LG.airpods) LGInstallAirPodsObservers();
            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                            LGPrefsChanged, LG_NOTIFY, NULL,
                                            CFNotificationSuspensionBehaviorCoalesce);
        }

        // Status bar glyphs are drawn inside each app, so these hooks load everywhere.
        // Each class is hooked on its own: one missing class no longer disables the rest.
        if (LG.statusBar) {
            SEL cs = @selector(contentsImage);
            if (LGClassResponds("UIStatusBarBatteryItemView", cs)) {
                %init(StatusBarBattery);
            } else NSLog(@"[LiquidGlassRewind] UIStatusBarBatteryItemView has no contentsImage");
            if (LGClassResponds("UIStatusBarDataNetworkItemView", cs)) {
                %init(StatusBarWifi);
            } else NSLog(@"[LiquidGlassRewind] UIStatusBarDataNetworkItemView has no contentsImage");
            if (LGClassResponds("UIStatusBarSignalStrengthItemView", cs)) {
                %init(StatusBarSignal);
            } else NSLog(@"[LiquidGlassRewind] UIStatusBarSignalStrengthItemView has no contentsImage");
        }

        // System-wide restyle inside apps. Each module only loads if its classes exist, and
        // changes take effect the next time an app is opened.
        if (!isSB && LGAppAllowed()) {
            if (LG.uiSwitch && NSClassFromString(@"UISwitch")) { %init(UIKitSwitch); }
            if (LG.uiSearch && NSClassFromString(@"UISearchBar")) { %init(UIKitSearch); }
            if (LG.uiBars && NSClassFromString(@"_UIBarBackground")) { %init(UIKitBars); }
            if (LG.uiButtons && NSClassFromString(@"UINavigationButton") && NSClassFromString(@"UIToolbarButton")) { %init(UIKitButtons); }
            if (LG.uiAlerts && NSClassFromString(@"_UIInterfaceActionGroupView")) { %init(UIKitAlerts); }
            if (LG.uiLists && NSClassFromString(@"UITableViewCell")) { %init(UIKitLists); }
        }
    }
}
