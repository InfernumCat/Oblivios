#import "LauncherSettings.h"
#import <UIKit/UIKit.h>
#include <stdio.h>
#include <stdlib.h>
#include <limits.h>

static NSString *LBTrim(NSString *s) {
    return [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

static NSString *LBSettingID(NSString *section, NSString *key) {
    return [NSString stringWithFormat:@"%@\n%@", section, key];
}

/* Mirror the runtime's malformed-INI repair so a missing [Display] header
 * cannot reintroduce graphics keys under [Audio] through launcher overrides. */
static NSString *LBCanonicalSection(NSString *section, NSString *key) {
    if ([section caseInsensitiveCompare:@"Audio"] != NSOrderedSame) return section;
    static const char *const displayKeys[] = {
        "iSize W", "iSize H", "fSpecualrStartMax", "fSpecularStartMin",
        "iActorShadowIntMax", "iActorShadowIntMin", "iActorShadowExtMax", "iActorShadowExtMin",
        "fGammaMax", "fGammaMin", "iMaxDecalsPerFrame", "fDecalLifetime",
        "bLandscapeBlend", "bFullBrightLighting", "iMaxLandscapeTextures",
        "bDynamicWindowReflections", "fShadowFadeTime", "fGamma", "bDecalsOnSkinnedGeometry",
        "uVideoDeviceIdentifierPart4", "uVideoDeviceIdentifierPart3",
        "uVideoDeviceIdentifierPart2", "uVideoDeviceIdentifierPart1",
        "iShadowFilter", "bAllowPartialPrecision", "iActorShadowCountInt", "iActorShadowCountExt",
        "fEyeEnvMapLOD2", "fEyeEnvMapLOD1", "fEnvMapLOD2", "fEnvMapLOD1",
        "fSpecularLOD2", "fSpecularLOD1", "fShadowLOD2", "fShadowLOD1",
        "fLightLOD2", "fLightLOD1", "bEquippedTorchesCastShadows", "bReportBadTangentSpace",
        "bStaticMenuBackground", "bForcePow2Textures", "bForce1XShaders", "bAllow20HairShader",
        "iTexMipMapMinimum", "bLocalMapShader", "bAllowScreenShot", "bForceMultiPass",
        "bDoStaticAndArchShadows", "bDoActorShadows", "bDoTexturePass", "bDoSpecularPass",
        "bDoDiffusePass", "bDoAmbientPass", "bDoImageSpaceEffects", "bDrawShadows",
        "bUse Shaders", "iNPatchNOrder", "iNPatchPOrder", "iNPatches",
        "iLocation Y", "iLocation X", "bIgnoreResolutionCheck", "iAdapter",
        "iScreenShotIndex", "SScreenShotBaseName", "iAutoViewMinDistance",
        "iAutoViewHiFrameRate", "iAutoViewLowFrameRate", "bAutoViewDistance",
        "fDefaultFOV", "fNearDistance", "fNoLODFarDistancePct", "fNoLODFarDistanceMax",
        "fNoLODFarDistanceMin", "iDebugTextLeftRightOffset", "iDebugTextTopBottomOffset",
        "bShowMenuTextureUse", "iDebugText"
    };
    for (NSUInteger i = 0; i < sizeof(displayKeys) / sizeof(displayKeys[0]); i++) {
        if ([key caseInsensitiveCompare:[NSString stringWithUTF8String:displayKeys[i]]] == NSOrderedSame)
            return @"Display";
    }
    return section;
}

static volatile BOOL gLauncherSettingsDone = NO;

@interface LBLauncherSetting : NSObject
@property(nonatomic, copy) NSString *section;
@property(nonatomic, copy) NSString *key;
@property(nonatomic, copy) NSString *value;
@end
@implementation LBLauncherSetting
@end

@interface LBLauncherSettingsController : UIViewController <UIPickerViewDataSource, UIPickerViewDelegate, UITextFieldDelegate>
@property(nonatomic, copy) NSString *savePath;
@property(nonatomic, copy) NSString *gamePath;
@property(nonatomic, strong) NSMutableArray<LBLauncherSetting *> *settings;
@property(nonatomic, strong) NSMutableDictionary<NSString *, UIView *> *controls;
@property(nonatomic, strong) NSMutableArray<NSValue *> *modes;
@property(nonatomic, strong) UIPickerView *resolutionPicker;
@property(nonatomic, strong) UIButton *resolutionButton;
@property(nonatomic, strong) UISegmentedControl *profileControl;
@property(nonatomic, strong) UIStackView *settingsStack;
@property(nonatomic, strong) UIScrollView *scrollView;
@property(nonatomic, strong) NSMutableDictionary<NSString *, UIStackView *> *sectionBodies;
@property(nonatomic, assign) NSUInteger selectedModeIndex;
@end

@implementation LBLauncherSettingsController

- (NSString *)currentIniPath {
    return [[self.savePath stringByAppendingPathComponent:@"My Games/Oblivion"] stringByAppendingPathComponent:@"Oblivion.ini"];
}

- (NSString *)launcherIniPath {
    return [[self.savePath stringByAppendingPathComponent:@"My Games/Oblivion"] stringByAppendingPathComponent:@"LauncherSettings.ini"];
}

- (void)loadIniAtPath:(NSString *)path overlay:(BOOL)overlay {
    NSError *error = nil;
    NSString *contents = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:&error];
    if (!contents) {
        contents = [NSString stringWithContentsOfFile:path encoding:NSWindowsCP1252StringEncoding error:nil];
    }
    if (!contents) return;

    NSString *section = @"";
    for (NSString *raw in [contents componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *line = LBTrim(raw);
        if (!line.length || [line hasPrefix:@";"] || [line hasPrefix:@"#"]) continue;
        if ([line hasPrefix:@"["] && [line containsString:@"]"]) {
            NSRange end = [line rangeOfString:@"]"];
            section = LBTrim([line substringWithRange:NSMakeRange(1, end.location - 1)]);
            continue;
        }
        NSRange eq = [line rangeOfString:@"="];
        if (eq.location == NSNotFound || !section.length) continue;
        NSString *key = LBTrim([line substringToIndex:eq.location]);
        NSString *value = LBTrim([line substringFromIndex:eq.location + 1]);
        if (!key.length) continue;
        NSString *canonicalSection = LBCanonicalSection(section, key);
        NSString *sid = LBSettingID(canonicalSection, key);
        LBLauncherSetting *found = nil;
        for (LBLauncherSetting *item in self.settings) {
            if ([LBSettingID(item.section, item.key) caseInsensitiveCompare:sid] == NSOrderedSame) {
                found = item;
                break;
            }
        }
        if (found) {
            if (overlay) found.value = value;
        } else {
            LBLauncherSetting *item = [LBLauncherSetting new];
            item.section = canonicalSection;
            item.key = key;
            item.value = value;
            [self.settings addObject:item];
        }
    }
}

- (void)buildSupportedModes {
    self.modes = [NSMutableArray array];
    CGRect native = UIScreen.mainScreen.nativeBounds;
    uint32_t width = (uint32_t)MAX(native.size.width, native.size.height);
    uint32_t height = (uint32_t)MIN(native.size.width, native.size.height);
    if (!width || !height) { width = 2556; height = 1179; }

    static const uint32_t heights[] = {1080, 900, 720, 648, 576, 540, 480, 432, 360, 288, 270, 216, 180, 144, 108};
    uint32_t top = height;
    uint32_t w = (uint32_t)(((uint64_t)top * width / height) & ~1u);
    [self.modes addObject:[NSValue valueWithCGSize:CGSizeMake(w, top)]];
    for (NSUInteger i = 0; i < sizeof(heights) / sizeof(heights[0]); i++) {
        uint32_t h = heights[i];
        if (h >= top) continue;
        uint32_t mw = (uint32_t)(((uint64_t)h * width / height) & ~1u);
        [self.modes addObject:[NSValue valueWithCGSize:CGSizeMake(mw, h)]];
    }

    NSString *cfg = [self.savePath stringByAppendingPathComponent:@"resolution.cfg"];
    NSString *saved = [NSString stringWithContentsOfFile:cfg encoding:NSUTF8StringEncoding error:nil];
    int sw = 0, sh = 0;
    if (sscanf(saved.UTF8String ?: "", "%d %d", &sw, &sh) == 2) {
        for (NSUInteger i = 0; i < self.modes.count; i++) {
            CGSize mode = self.modes[i].CGSizeValue;
            if ((int)mode.width == sw && (int)mode.height == sh) {
                self.selectedModeIndex = i;
                break;
            }
        }
    } else {
        /* Migrate legacy percentage selection to the nearest real mode. */
        int scale = (int)strtol(saved.UTF8String ?: "", NULL, 10);
        if (scale >= 25 && scale <= 100) {
            CGSize maximum = self.modes.firstObject.CGSizeValue;
            int wanted = (int)(maximum.height * scale / 100.0 + 0.5);
            NSUInteger best = 0;
            int deltaBest = INT_MAX;
            for (NSUInteger i = 0; i < self.modes.count; i++) {
                int delta = abs((int)self.modes[i].CGSizeValue.height - wanted);
                if (delta < deltaBest) { deltaBest = delta; best = i; }
            }
            self.selectedModeIndex = best;
        }
    }
    if (self.selectedModeIndex >= self.modes.count) self.selectedModeIndex = 0;
    [self updateResolutionButtonTitle];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.035 green:0.045 blue:0.065 alpha:1.0];
    self.settings = [NSMutableArray array];
    self.controls = [NSMutableDictionary dictionary];

    UILabel *title = [UILabel new];
    title.text = @"Oblivios — настройки запуска";
    title.textColor = UIColor.whiteColor;
    title.font = [UIFont systemFontOfSize:27 weight:UIFontWeightBold];
    title.numberOfLines = 0;
    title.textAlignment = NSTextAlignmentCenter;

    UILabel *resolutionLabel = [self sectionLabel:@"Разрешение"];
    resolutionLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    self.resolutionButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.resolutionButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;
    self.resolutionButton.backgroundColor = [UIColor colorWithWhite:1 alpha:0.09];
    self.resolutionButton.layer.cornerRadius = 9;
    [self.resolutionButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.resolutionButton.titleLabel.font = [UIFont monospacedSystemFontOfSize:16 weight:UIFontWeightSemibold];
    [self.resolutionButton.heightAnchor constraintEqualToConstant:44].active = YES;
    [self.resolutionButton addTarget:self action:@selector(selectResolution:) forControlEvents:UIControlEventTouchUpInside];
    [self buildSupportedModes];

    self.profileControl = [[UISegmentedControl alloc] initWithItems:@[@"Производительность", @"Баланс", @"Качество"]];
    self.profileControl.selectedSegmentIndex = UISegmentedControlNoSegment;
    [self.profileControl addTarget:self action:@selector(profileChanged:) forControlEvents:UIControlEventValueChanged];

    UILabel *profileLabel = [self sectionLabel:@"Графический профиль"];
    profileLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];

    NSString *defaultIni = [self.gamePath stringByAppendingPathComponent:@"Oblivion_default.ini"];
    [self loadIniAtPath:defaultIni overlay:NO];
    [self loadIniAtPath:[self currentIniPath] overlay:YES];

    UILabel *sourceNote = [self sectionLabel:self.settings.count
        ? [NSString stringWithFormat:@"Загружено параметров: %lu · дополнительные настройки ниже.", (unsigned long)self.settings.count]
        : @"Oblivion_default.ini не найден · доступны параметры текущего INI."];
    sourceNote.font = [UIFont systemFontOfSize:12];
    sourceNote.textColor = UIColor.lightGrayColor;
    sourceNote.numberOfLines = 0;
    LBSetDebugStatusLabel(sourceNote);

    UIButton *start = [UIButton buttonWithType:UIButtonTypeSystem];
    [start setTitle:@"СОХРАНИТЬ И ЗАПУСТИТЬ" forState:UIControlStateNormal];
    [start setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    start.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    start.backgroundColor = [UIColor colorWithRed:0.16 green:0.43 blue:0.78 alpha:1];
    start.layer.cornerRadius = 13;
    [start.heightAnchor constraintGreaterThanOrEqualToConstant:52].active = YES;
    [start addTarget:self action:@selector(saveAndStart:) forControlEvents:UIControlEventTouchUpInside];

    UILabel *rendererLabel = [self sectionLabel:@"Рендерер: DXVK + MoltenVK · проверенный режим"];
    rendererLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    rendererLabel.textColor = [UIColor colorWithRed:0.55 green:0.82 blue:0.65 alpha:1.0];

    self.settingsStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        title, rendererLabel, resolutionLabel, self.resolutionButton, profileLabel, self.profileControl, sourceNote
    ]];
    self.settingsStack.axis = UILayoutConstraintAxisVertical;
    self.settingsStack.spacing = 7;
    self.settingsStack.alignment = UIStackViewAlignmentFill;

    [self buildSettingRows];

    self.scrollView = [UIScrollView new];
    self.scrollView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.scrollView];
    UIStackView *outer = [[UIStackView alloc] initWithArrangedSubviews:@[self.settingsStack, start]];
    outer.axis = UILayoutConstraintAxisVertical;
    outer.spacing = 18;
    outer.translatesAutoresizingMaskIntoConstraints = NO;
    [self.scrollView addSubview:outer];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.scrollView.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [self.scrollView.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8],
        [self.scrollView.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:18],
        [self.scrollView.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-18],
        [outer.topAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.topAnchor],
        [outer.bottomAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.bottomAnchor],
        [outer.leadingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.leadingAnchor],
        [outer.trailingAnchor constraintEqualToAnchor:self.scrollView.contentLayoutGuide.trailingAnchor],
        [outer.widthAnchor constraintEqualToAnchor:self.scrollView.frameLayoutGuide.widthAnchor]
    ]];
}

- (UILabel *)sectionLabel:(NSString *)text {
    UILabel *label = [UILabel new];
    label.text = text;
    label.textColor = UIColor.whiteColor;
    label.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    label.numberOfLines = 0;
    return label;
}

- (void)buildSettingRows {
    self.sectionBodies = [NSMutableDictionary dictionary];
    NSString *lastSection = nil;
    UIStackView *body = nil;
    NSUInteger sectionCount = 0;

    for (LBLauncherSetting *item in self.settings) {
        if (![lastSection isEqualToString:item.section]) {
            lastSection = item.section;
            sectionCount = 0;
            UIButton *heading = [UIButton buttonWithType:UIButtonTypeSystem];
            heading.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
            heading.contentEdgeInsets = UIEdgeInsetsMake(9, 11, 9, 11);
            heading.backgroundColor = [UIColor colorWithWhite:1 alpha:0.075];
            heading.layer.cornerRadius = 8;
            heading.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
            heading.accessibilityIdentifier = lastSection;
            [heading setTitle:[NSString stringWithFormat:@"›  %@", lastSection] forState:UIControlStateNormal];
            [heading setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
            [heading addTarget:self action:@selector(toggleSection:) forControlEvents:UIControlEventTouchUpInside];
            [self.settingsStack addArrangedSubview:heading];

            body = [UIStackView new];
            body.axis = UILayoutConstraintAxisVertical;
            body.alignment = UIStackViewAlignmentFill;
            body.spacing = 5;
            body.layoutMargins = UIEdgeInsetsMake(3, 5, 7, 5);
            body.layoutMarginsRelativeArrangement = YES;
            body.hidden = YES;
            self.sectionBodies[lastSection] = body;
            [self.settingsStack addArrangedSubview:body];
        }
        sectionCount++;

        UIStackView *row = [UIStackView new];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.alignment = UIStackViewAlignmentCenter;
        row.spacing = 8;

        UILabel *name = [UILabel new];
        name.text = item.key;
        name.textColor = [UIColor colorWithWhite:0.92 alpha:1];
        name.font = [UIFont systemFontOfSize:12];
        name.numberOfLines = 2;

        NSString *v = item.value ?: @"";
        BOOL booleanValue = [@[@"0", @"1", @"true", @"false", @"yes", @"no"] containsObject:v.lowercaseString];
        UIView *control = nil;
        if (booleanValue) {
            UISwitch *toggle = [UISwitch new];
            toggle.on = [@[@"1", @"true", @"yes"] containsObject:v.lowercaseString];
            [toggle setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
            control = toggle;
        } else {
            UITextField *field = [UITextField new];
            field.text = v;
            field.textColor = UIColor.whiteColor;
            field.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
            field.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
            field.layer.cornerRadius = 6;
            field.borderStyle = UITextBorderStyleNone;
            field.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 7, 1)];
            field.leftViewMode = UITextFieldViewModeAlways;
            field.autocorrectionType = UITextAutocorrectionTypeNo;
            field.autocapitalizationType = UITextAutocapitalizationTypeNone;
            field.delegate = self;
            field.returnKeyType = UIReturnKeyDone;
            field.keyboardType = [self isNumeric:v] ? UIKeyboardTypeNumbersAndPunctuation : UIKeyboardTypeDefault;
            [field.heightAnchor constraintEqualToConstant:32].active = YES;
            [field.widthAnchor constraintGreaterThanOrEqualToConstant:105].active = YES;
            control = field;
        }
        self.controls[LBSettingID(item.section, item.key)] = control;
        [name setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        [name setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
        [control setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [row addArrangedSubview:name];
        [row addArrangedSubview:control];
        [body addArrangedSubview:row];

        UIView *separator = [UIView new];
        separator.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
        [separator.heightAnchor constraintEqualToConstant:1].active = YES;
        [body addArrangedSubview:separator];
    }
}

- (void)toggleSection:(UIButton *)sender {
    NSString *section = sender.accessibilityIdentifier ?: @"";
    UIStackView *body = self.sectionBodies[section];
    if (!body) return;
    body.hidden = !body.hidden;
    NSString *prefix = body.hidden ? @"›" : @"⌄";
    [sender setTitle:[NSString stringWithFormat:@"%@  %@", prefix, section] forState:UIControlStateNormal];
}

- (void)updateResolutionButtonTitle {
    if (!self.resolutionButton || !self.modes.count) return;
    CGSize mode = self.modes[MIN(self.selectedModeIndex, self.modes.count - 1)].CGSizeValue;
    [self.resolutionButton setTitle:[NSString stringWithFormat:@"%d × %d px  ▾", (int)mode.width, (int)mode.height]
                           forState:UIControlStateNormal];
}

- (void)selectResolution:(id)sender {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Разрешение рендеринга"
        message:@"Выберите режим D3D9" preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSUInteger i = 0; i < self.modes.count; i++) {
        CGSize mode = self.modes[i].CGSizeValue;
        NSString *title = [NSString stringWithFormat:@"%d × %d px%@", (int)mode.width, (int)mode.height,
                           i == self.selectedModeIndex ? @"  ✓" : @""];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            self.selectedModeIndex = i;
            [self updateResolutionButtonTitle];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    UIPopoverPresentationController *popover = sheet.popoverPresentationController;
    if (popover) {
        popover.sourceView = self.resolutionButton;
        popover.sourceRect = self.resolutionButton.bounds;
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (BOOL)isNumeric:(NSString *)value {
    if (!value.length) return NO;
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"0123456789+-.eE"];
    return [value rangeOfCharacterFromSet:allowed.invertedSet].location == NSNotFound;
}

- (NSInteger)numberOfComponentsInPickerView:(UIPickerView *)pickerView { return 1; }
- (NSInteger)pickerView:(UIPickerView *)pickerView numberOfRowsInComponent:(NSInteger)component { return self.modes.count; }
- (NSString *)pickerView:(UIPickerView *)pickerView titleForRow:(NSInteger)row forComponent:(NSInteger)component {
    CGSize size = self.modes[(NSUInteger)row].CGSizeValue;
    return [NSString stringWithFormat:@"%d × %d px", (int)size.width, (int)size.height];
}
- (CGFloat)pickerView:(UIPickerView *)pickerView rowHeightForComponent:(NSInteger)component { return 30; }

- (void)profileChanged:(UISegmentedControl *)sender {
    NSInteger profile = sender.selectedSegmentIndex;
    NSDictionary *values = nil;
    if (profile == 0) {
        values = @{@"Display|iTexMipMapSkip":@"2", @"Display|iShadowMapResolution":@"256",
                   @"Display|bDoCanopyShadowPass":@"0", @"Display|bShadowsOnGrass":@"0",
                   @"Display|bActorSelfShadowing":@"0", @"Display|bDoTallGrassEffect":@"0",
                   @"Display|bUseRefractionShader":@"0", @"Water|bUseWaterReflections":@"0",
                   @"Water|bUseWaterHiRes":@"0", @"Water|bUseWaterDisplacements":@"0",
                   @"Water|bUseWaterDepth":@"0", @"BlurShaderHDR|bDoHighDynamicRange":@"0",
                   @"BlurShader|bUseBlurShader":@"0", @"Grass|bDrawShaderGrass":@"0"};
    } else if (profile == 2) {
        values = @{@"Display|iTexMipMapSkip":@"0", @"Display|iShadowMapResolution":@"1024",
                   @"Display|bDoCanopyShadowPass":@"1", @"Display|bShadowsOnGrass":@"1",
                   @"Display|bActorSelfShadowing":@"1", @"Display|bDoTallGrassEffect":@"1",
                   @"Display|bUseRefractionShader":@"1", @"Water|bUseWaterReflections":@"1",
                   @"Water|bUseWaterHiRes":@"1", @"Water|bUseWaterDisplacements":@"1",
                   @"Water|bUseWaterDepth":@"1", @"BlurShaderHDR|bDoHighDynamicRange":@"1",
                   @"BlurShader|bUseBlurShader":@"1", @"Grass|bDrawShaderGrass":@"1"};
    } else {
        values = @{@"Display|iTexMipMapSkip":@"1", @"Display|iShadowMapResolution":@"512",
                   @"Display|bDoCanopyShadowPass":@"0", @"Display|bShadowsOnGrass":@"0",
                   @"Display|bActorSelfShadowing":@"0", @"Display|bDoTallGrassEffect":@"0",
                   @"Display|bUseRefractionShader":@"0", @"Water|bUseWaterReflections":@"0",
                   @"Water|bUseWaterHiRes":@"0", @"Water|bUseWaterDisplacements":@"0",
                   @"Water|bUseWaterDepth":@"0", @"BlurShaderHDR|bDoHighDynamicRange":@"0",
                   @"BlurShader|bUseBlurShader":@"0", @"Grass|bDrawShaderGrass":@"0"};
    }
    for (NSString *compound in values) {
        NSArray *parts = [compound componentsSeparatedByString:@"|"];
        NSString *sid = LBSettingID(parts[0], parts[1]);
        UIView *control = self.controls[sid];
        NSString *value = values[compound];
        if ([control isKindOfClass:UISwitch.class]) ((UISwitch *)control).on = [value isEqualToString:@"1"];
        else if ([control isKindOfClass:UITextField.class]) ((UITextField *)control).text = value;
        for (LBLauncherSetting *item in self.settings) {
            if ([LBSettingID(item.section, item.key) caseInsensitiveCompare:sid] == NSOrderedSame) item.value = value;
        }
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)saveAndStart:(id)sender {
    [self.view endEditing:YES];

    NSMutableString *ini = [NSMutableString string];
    NSString *lastSection = nil;
    for (LBLauncherSetting *item in self.settings) {
        if (![lastSection isEqualToString:item.section]) {
            lastSection = item.section;
            if (ini.length) [ini appendString:@"\r\n"];
            [ini appendFormat:@"[%@]\r\n", item.section];
        }
        UIView *control = self.controls[LBSettingID(item.section, item.key)];
        NSString *value = item.value ?: @"";
        if ([control isKindOfClass:UISwitch.class]) value = ((UISwitch *)control).isOn ? @"1" : @"0";
        else if ([control isKindOfClass:UITextField.class]) value = LBTrim(((UITextField *)control).text ?: @"");
        [ini appendFormat:@"%@=%@\r\n", item.key, value];
    }

    NSError *error = nil;
    NSString *directory = [self.launcherIniPath stringByDeletingLastPathComponent];
    [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:&error];
    if (error || ![ini writeToFile:self.launcherIniPath atomically:YES encoding:NSUTF8StringEncoding error:&error]) {
        [self showError:error.localizedDescription ?: @"Не удалось сохранить параметры."];
        return;
    }

    NSUInteger index = self.selectedModeIndex;
    if (index >= self.modes.count) index = 0;
    CGSize mode = self.modes[index].CGSizeValue;
    NSString *resolution = [NSString stringWithFormat:@"%d %d\n", (int)mode.width, (int)mode.height];
    NSString *resolutionPath = [self.savePath stringByAppendingPathComponent:@"resolution.cfg"];
    if (![resolution writeToFile:resolutionPath atomically:YES encoding:NSUTF8StringEncoding error:&error]) {
        [self showError:error.localizedDescription ?: @"Не удалось сохранить разрешение."];
        return;
    }

    NSLog(@"[ObliviosSettings] saved %lu settings; selected D3D9 mode %dx%d",
          (unsigned long)self.settings.count, (int)mode.width, (int)mode.height);
    gLauncherSettingsDone = YES;
}

- (void)showError:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Ошибка сохранения"
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end

void LBShowLauncherSettings(NSString *savePath, NSString *gamePath) {
    gLauncherSettingsDone = NO;
    LBLauncherSettingsController *controller = [LBLauncherSettingsController new];
    controller.savePath = savePath;
    controller.gamePath = gamePath;

    UIWindow *window = nil;
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) continue;
            for (UIWindow *candidate in ((UIWindowScene *)scene).windows) {
                if (candidate.isKeyWindow) { window = candidate; break; }
                if (!window && !candidate.hidden) window = candidate;
            }
            if (window) break;
        }
    }
    if (!window) window = UIApplication.sharedApplication.keyWindow;
    if (!window) {
        NSLog(@"[ObliviosSettings] no foreground window; skip settings UI");
        return;
    }

    window.rootViewController = controller;
    window.hidden = NO;
    [window makeKeyAndVisible];
    while (!gLauncherSettingsDone) {
        @autoreleasepool {
            [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode
                                 beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
        }
    }
}
