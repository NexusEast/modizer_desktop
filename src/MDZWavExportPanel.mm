//
//  MDZWavExportPanel.mm
//  modizer
//

#import "MDZWavExportPanel.h"

#import <TargetConditionals.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <pwd.h>
#import <unistd.h>

static NSString *MDZCanonicalLanguageCode(NSString *raw) {
    if (raw.length < 1) {
        return nil;
    }
    NSString *normalized = [[raw stringByReplacingOccurrencesOfString:@"_" withString:@"-"] lowercaseString];
    if ([normalized hasPrefix:@"zh-hans"] || [normalized isEqualToString:@"zh"] ||
        [normalized hasPrefix:@"zh-cn"] || [normalized isEqualToString:@"zh-chs"]) {
        return @"zh-Hans";
    }
    if ([normalized hasPrefix:@"zh-hant"] || [normalized hasPrefix:@"zh-tw"] ||
        [normalized hasPrefix:@"zh-hk"] || [normalized isEqualToString:@"zh-cht"]) {
        return @"zh-Hant";
    }
    if ([normalized hasPrefix:@"en"] || [normalized isEqualToString:@"english"]) {
        return @"en";
    }
    if ([normalized hasPrefix:@"fr"] || [normalized isEqualToString:@"french"]) {
        return @"fr";
    }
    NSString *shortLang = [[raw componentsSeparatedByString:@"-"] firstObject];
    shortLang = [[shortLang componentsSeparatedByString:@"_"] firstObject];
    return shortLang.length ? shortLang : raw;
}

static BOOL MDZLanguageListContains(NSArray *list, NSString *code) {
    if (![list isKindOfClass:[NSArray class]] || code.length < 1) {
        return NO;
    }
    for (id item in list) {
        NSString *entry = MDZCanonicalLanguageCode([item description]);
        if (entry.length && [entry caseInsensitiveCompare:code] == NSOrderedSame) {
            return YES;
        }
        if ([[item description] caseInsensitiveCompare:code] == NSOrderedSame) {
            return YES;
        }
    }
    return NO;
}

static NSArray<NSString *> *MDZDeclaredAppLanguages(NSBundle *main) {
    id declared = [main objectForInfoDictionaryKey:@"CFBundleLocalizations"];
    NSMutableArray<NSString *> *result = [NSMutableArray array];
    if ([declared isKindOfClass:[NSArray class]]) {
        for (id item in declared) {
            NSString *code = MDZCanonicalLanguageCode([item description]);
            if (code.length && !MDZLanguageListContains(result, code)) {
                [result addObject:code];
            }
        }
    }
    return result;
}

NSString *MDZAppLocalizationCode(void) {
    NSBundle *main = [NSBundle mainBundle];
    NSString *bundleID = main.bundleIdentifier;

    if (bundleID.length) {
        NSDictionary *domain = [[NSUserDefaults standardUserDefaults] persistentDomainForName:bundleID];
        id apple = domain[@"AppleLanguages"];
        NSString *override = nil;
        if ([apple isKindOfClass:[NSArray class]] && [apple count]) {
            override = [[apple firstObject] description];
        } else if ([apple isKindOfClass:[NSString class]]) {
            override = apple;
        }
        NSString *canonical = MDZCanonicalLanguageCode(override);
        if (canonical.length) {
            return canonical;
        }
    }

    NSArray<NSString *> *declared = MDZDeclaredAppLanguages(main);
    if (declared.count) {
        for (NSString *pref in [NSLocale preferredLanguages]) {
            NSString *canonical = MDZCanonicalLanguageCode(pref);
            if (canonical.length && MDZLanguageListContains(declared, canonical)) {
                return canonical;
            }
        }
        NSString *dev = MDZCanonicalLanguageCode(main.developmentLocalization);
        if (dev.length && MDZLanguageListContains(declared, dev)) {
            return dev;
        }
        return declared.firstObject;
    }

    NSString *dev = MDZCanonicalLanguageCode(main.developmentLocalization);
    if (dev.length) {
        return dev;
    }
    NSString *plistDev = MDZCanonicalLanguageCode([[main objectForInfoDictionaryKey:@"CFBundleDevelopmentRegion"] description]);
    if (plistDev.length) {
        return plistDev;
    }
    return @"en";
}

NSBundle *MDZAppStringsBundle(void) {
    static NSBundle *bundle = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSBundle *main = [NSBundle mainBundle];
        NSString *lang = MDZAppLocalizationCode();
        NSString *path = [main pathForResource:lang ofType:@"lproj"];
        if (!path.length && [lang hasPrefix:@"zh"]) {
            path = [main pathForResource:@"zh-Hans" ofType:@"lproj"];
        }
        if (!path.length) {
            NSString *shortLang = [[lang componentsSeparatedByString:@"-"] firstObject];
            path = [main pathForResource:shortLang ofType:@"lproj"];
        }
        if (!path.length) {
            NSString *dev = MDZCanonicalLanguageCode(main.developmentLocalization);
            if (dev.length) {
                path = [main pathForResource:dev ofType:@"lproj"];
            }
        }
        if (!path.length) {
            path = [main pathForResource:@"en" ofType:@"lproj"];
        }
        if (path.length) {
            bundle = [NSBundle bundleWithPath:path];
        }
        if (!bundle) {
            bundle = [NSBundle bundleWithPath:[main pathForResource:@"en" ofType:@"lproj"]];
        }
        if (!bundle) {
            bundle = main;
        }
    });
    return bundle;
}

static NSString * const kMDZExportMonoKey = @"MDZWavExportMono";
static NSString * const kMDZExportTrimKey = @"MDZWavExportTrim";
static NSString * const kMDZExportUseLengthKey = @"MDZWavExportUseSongLength";
static NSString * const kMDZExportFolderKey = @"MDZWavExportFolder";
static NSString * const kMDZExportFolderBookmarkKey = @"MDZWavExportFolderBookmark";
static NSString * const kMDZExportDurationKey = @"MDZWavExportDurationSec";

static BOOL MDZIsHiddenContainerPath(NSString *path) {
    return [path containsString:@"/Library/Containers/"];
}

static NSString *MDZRealHomeDirectory(void) {
    struct passwd *pw = getpwuid(getuid());
    if (pw && pw->pw_dir && pw->pw_dir[0]) {
        NSString *home = [NSString stringWithUTF8String:pw->pw_dir];
        if ([home hasPrefix:@"/Users/"] && !MDZIsHiddenContainerPath(home)) {
            return home;
        }
    }
    return NSHomeDirectory();
}

@implementation MDZWavExportPanelController {
    UILabel *_titleLabel;
    UILabel *_sourceTitleLabel;
    UILabel *_sourceDetailLabel;
    UITextField *_durationField;
    UISwitch *_useLengthSwitch;
    UILabel *_useLengthLabel;
    UISegmentedControl *_channelControl;
    UISwitch *_trimSwitch;
    UITextField *_fileNameField;
    UILabel *_locationLabel;
    UIButton *_chooseButton;
    UIProgressView *_progressView;
    UILabel *_statusLabel;
    UIButton *_cancelButton;
    UIButton *_exportButton;
    NSURL *_folderURL;
    NSURL *_lastExportURL;
    BOOL _busy;
    BOOL _folderScoped;
    BOOL _showingResult;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        self.modalPresentationStyle = UIModalPresentationFormSheet;
        self.modalInPresentation = YES;
        self.preferredContentSize = CGSizeMake(540, 620);
        _songLengthSec = 180;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.11 alpha:1.0];

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    BOOL useLength = [defaults objectForKey:kMDZExportUseLengthKey] ? [defaults boolForKey:kMDZExportUseLengthKey] : YES;
    BOOL mono = [defaults boolForKey:kMDZExportMonoKey];
    BOOL trim = [defaults objectForKey:kMDZExportTrimKey] ? [defaults boolForKey:kMDZExportTrimKey] : YES;
    int customSec = (int)[defaults integerForKey:kMDZExportDurationKey];
    if (customSec < 1) customSec = _songLengthSec;

    _folderURL = [self mdzRestoreFolder];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.alwaysBounceVertical = YES;
    scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    UIView *content = [[UIView alloc] init];
    UIView *footer = [[UIView alloc] init];
    footer.backgroundColor = [UIColor colorWithWhite:0.11 alpha:1.0];

    _titleLabel = [self mdzHeaderLabel:MDZLocalizedString(@"Export WAV", @"") size:22 weight:UIFontWeightSemibold];
    _sourceTitleLabel = [self mdzBodyLabel:_sourceTitle.length ? _sourceTitle : @"" size:15 weight:UIFontWeightMedium];
    _sourceTitleLabel.numberOfLines = 2;
    _sourceDetailLabel = [self mdzBodyLabel:_sourceDetail.length ? _sourceDetail : @"" size:13 weight:UIFontWeightRegular];
    _sourceDetailLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.55];

    UILabel *durationCap = [self mdzCaption:MDZLocalizedString(@"Duration", @"")];
    _durationField = [self mdzField];
    _durationField.keyboardType = UIKeyboardTypeNumberPad;
    _durationField.text = [NSString stringWithFormat:@"%d", useLength ? _songLengthSec : customSec];
    UILabel *secLabel = [self mdzBodyLabel:MDZLocalizedString(@"seconds", @"") size:14 weight:UIFontWeightRegular];
    _useLengthSwitch = [[UISwitch alloc] init];
    _useLengthSwitch.on = useLength;
    [_useLengthSwitch addTarget:self action:@selector(mdzUseLengthChanged) forControlEvents:UIControlEventValueChanged];
    [_useLengthSwitch addTarget:self action:@selector(mdzOptionsChanged) forControlEvents:UIControlEventValueChanged];
    _useLengthLabel = [self mdzBodyLabel:MDZLocalizedString(@"Use song length", @"") size:14 weight:UIFontWeightRegular];

    UILabel *channelCap = [self mdzCaption:MDZLocalizedString(@"Channels", @"")];
    _channelControl = [[UISegmentedControl alloc] initWithItems:@[
        MDZLocalizedString(@"Original", @""),
        MDZLocalizedString(@"Mono", @"")
    ]];
    _channelControl.selectedSegmentIndex = mono ? 1 : 0;
    [_channelControl addTarget:self action:@selector(mdzOptionsChanged) forControlEvents:UIControlEventValueChanged];
    if (@available(iOS 13.0, *)) {
        _channelControl.selectedSegmentTintColor = [UIColor colorWithRed:0.23 green:0.48 blue:0.96 alpha:1.0];
        [_channelControl setTitleTextAttributes:@{NSForegroundColorAttributeName: [UIColor whiteColor]} forState:UIControlStateSelected];
        [_channelControl setTitleTextAttributes:@{NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.75]} forState:UIControlStateNormal];
    }

    UILabel *optionsCap = [self mdzCaption:MDZLocalizedString(@"Options", @"")];
    _trimSwitch = [[UISwitch alloc] init];
    _trimSwitch.on = trim;
    [_trimSwitch addTarget:self action:@selector(mdzOptionsChanged) forControlEvents:UIControlEventValueChanged];
    UILabel *trimLabel = [self mdzBodyLabel:MDZLocalizedString(@"Trim silence", @"") size:14 weight:UIFontWeightRegular];

    UILabel *nameCap = [self mdzCaption:MDZLocalizedString(@"File name", @"")];
    _fileNameField = [self mdzField];
    _fileNameField.text = [self mdzNormalizedFileName:_defaultFileName];
    _fileNameField.autocorrectionType = UITextAutocorrectionTypeNo;
    _fileNameField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    [_fileNameField addTarget:self action:@selector(mdzOptionsChanged) forControlEvents:UIControlEventEditingChanged];
    [_durationField addTarget:self action:@selector(mdzOptionsChanged) forControlEvents:UIControlEventEditingChanged];

    UILabel *locCap = [self mdzCaption:MDZLocalizedString(@"Location", @"")];
    _locationLabel = [self mdzBodyLabel:@"" size:13 weight:UIFontWeightRegular];
    _locationLabel.numberOfLines = 2;
    _locationLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    _chooseButton = [self mdzSecondaryButton:MDZLocalizedString(@"Choose...", @"")];
    [_chooseButton addTarget:self action:@selector(mdzChooseLocation) forControlEvents:UIControlEventTouchUpInside];

    _progressView = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    _progressView.progress = 0;
    _progressView.trackTintColor = [UIColor colorWithWhite:1.0 alpha:0.12];
    _progressView.progressTintColor = [UIColor colorWithRed:0.35 green:0.72 blue:1.0 alpha:1.0];
    _statusLabel = [self mdzBodyLabel:@"" size:13 weight:UIFontWeightRegular];
    _statusLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.7];
    _statusLabel.numberOfLines = 3;
    _statusLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;

    _cancelButton = [self mdzSecondaryButton:MDZLocalizedString(@"Cancel", @"")];
    [_cancelButton addTarget:self action:@selector(mdzCancel) forControlEvents:UIControlEventTouchUpInside];
    _exportButton = [self mdzPrimaryButton:MDZLocalizedString(@"Export", @"")];
    [_exportButton addTarget:self action:@selector(mdzExport) forControlEvents:UIControlEventTouchUpInside];

    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    footer.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll];
    [self.view addSubview:footer];
    [scroll addSubview:content];

    NSArray *formViews = @[
        _titleLabel, _sourceTitleLabel, _sourceDetailLabel,
        durationCap, _durationField, secLabel, _useLengthSwitch, _useLengthLabel,
        channelCap, _channelControl,
        optionsCap, _trimSwitch, trimLabel,
        nameCap, _fileNameField,
        locCap, _locationLabel, _chooseButton
    ];
    for (UIView *v in formViews) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [content addSubview:v];
    }
    NSArray *footerViews = @[_progressView, _statusLabel, _cancelButton, _exportButton];
    for (UIView *v in footerViews) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [footer addSubview:v];
    }

    UILayoutGuide *g = content.layoutMarginsGuide;
    UILayoutGuide *fg = footer.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [footer.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [footer.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [footer.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:footer.topAnchor],

        [content.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [content.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
        [content.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
        [content.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],
        [content.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],

        [_titleLabel.topAnchor constraintEqualToAnchor:g.topAnchor constant:18],
        [_titleLabel.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [_titleLabel.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],

        [_sourceTitleLabel.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:8],
        [_sourceTitleLabel.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [_sourceTitleLabel.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],

        [_sourceDetailLabel.topAnchor constraintEqualToAnchor:_sourceTitleLabel.bottomAnchor constant:2],
        [_sourceDetailLabel.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [_sourceDetailLabel.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],

        [durationCap.topAnchor constraintEqualToAnchor:_sourceDetailLabel.bottomAnchor constant:18],
        [durationCap.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],

        [_durationField.topAnchor constraintEqualToAnchor:durationCap.bottomAnchor constant:6],
        [_durationField.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [_durationField.widthAnchor constraintEqualToConstant:88],
        [_durationField.heightAnchor constraintEqualToConstant:34],

        [secLabel.centerYAnchor constraintEqualToAnchor:_durationField.centerYAnchor],
        [secLabel.leadingAnchor constraintEqualToAnchor:_durationField.trailingAnchor constant:8],

        [_useLengthSwitch.centerYAnchor constraintEqualToAnchor:_durationField.centerYAnchor],
        [_useLengthSwitch.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
        [_useLengthLabel.centerYAnchor constraintEqualToAnchor:_durationField.centerYAnchor],
        [_useLengthLabel.trailingAnchor constraintEqualToAnchor:_useLengthSwitch.leadingAnchor constant:-8],

        [channelCap.topAnchor constraintEqualToAnchor:_durationField.bottomAnchor constant:16],
        [channelCap.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],

        [_channelControl.topAnchor constraintEqualToAnchor:channelCap.bottomAnchor constant:6],
        [_channelControl.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [_channelControl.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
        [_channelControl.heightAnchor constraintEqualToConstant:32],

        [optionsCap.topAnchor constraintEqualToAnchor:_channelControl.bottomAnchor constant:16],
        [optionsCap.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],

        [_trimSwitch.topAnchor constraintEqualToAnchor:optionsCap.bottomAnchor constant:6],
        [_trimSwitch.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
        [trimLabel.centerYAnchor constraintEqualToAnchor:_trimSwitch.centerYAnchor],
        [trimLabel.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],

        [nameCap.topAnchor constraintEqualToAnchor:_trimSwitch.bottomAnchor constant:16],
        [nameCap.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],

        [_fileNameField.topAnchor constraintEqualToAnchor:nameCap.bottomAnchor constant:6],
        [_fileNameField.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [_fileNameField.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
        [_fileNameField.heightAnchor constraintEqualToConstant:34],

        [locCap.topAnchor constraintEqualToAnchor:_fileNameField.bottomAnchor constant:16],
        [locCap.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],

        [_chooseButton.topAnchor constraintEqualToAnchor:locCap.bottomAnchor constant:6],
        [_chooseButton.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
        [_chooseButton.widthAnchor constraintEqualToConstant:110],
        [_chooseButton.heightAnchor constraintEqualToConstant:32],

        [_locationLabel.centerYAnchor constraintEqualToAnchor:_chooseButton.centerYAnchor],
        [_locationLabel.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
        [_locationLabel.trailingAnchor constraintEqualToAnchor:_chooseButton.leadingAnchor constant:-10],
        [_chooseButton.bottomAnchor constraintEqualToAnchor:content.layoutMarginsGuide.bottomAnchor constant:-16],

        [_progressView.topAnchor constraintEqualToAnchor:fg.topAnchor constant:10],
        [_progressView.leadingAnchor constraintEqualToAnchor:fg.leadingAnchor],
        [_progressView.trailingAnchor constraintEqualToAnchor:fg.trailingAnchor],
        [_progressView.heightAnchor constraintEqualToConstant:8],

        [_statusLabel.topAnchor constraintEqualToAnchor:_progressView.bottomAnchor constant:8],
        [_statusLabel.leadingAnchor constraintEqualToAnchor:fg.leadingAnchor],
        [_statusLabel.trailingAnchor constraintEqualToAnchor:fg.trailingAnchor],
        [_statusLabel.heightAnchor constraintGreaterThanOrEqualToConstant:36],

        [_exportButton.topAnchor constraintEqualToAnchor:_statusLabel.bottomAnchor constant:12],
        [_exportButton.trailingAnchor constraintEqualToAnchor:fg.trailingAnchor],
        [_exportButton.widthAnchor constraintEqualToConstant:150],
        [_exportButton.heightAnchor constraintEqualToConstant:36],
        [_exportButton.bottomAnchor constraintEqualToAnchor:fg.bottomAnchor constant:-14],

        [_cancelButton.centerYAnchor constraintEqualToAnchor:_exportButton.centerYAnchor],
        [_cancelButton.trailingAnchor constraintEqualToAnchor:_exportButton.leadingAnchor constant:-10],
        [_cancelButton.widthAnchor constraintEqualToConstant:150],
        [_cancelButton.heightAnchor constraintEqualToConstant:36],
    ]];

    [self mdzUseLengthChanged];
    [self mdzRefreshLocation];
    [self mdzSetIdleStatus];
}

- (UILabel *)mdzHeaderLabel:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = [UIColor whiteColor];
    return label;
}

- (UILabel *)mdzBodyLabel:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight {
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = [UIColor colorWithWhite:1.0 alpha:0.92];
    return label;
}

- (UILabel *)mdzCaption:(NSString *)text {
    UILabel *label = [[UILabel alloc] init];
    label.text = [text uppercaseString];
    label.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
    label.textColor = [UIColor colorWithWhite:1.0 alpha:0.42];
    return label;
}

- (UITextField *)mdzField {
    UITextField *field = [[UITextField alloc] init];
    field.borderStyle = UITextBorderStyleNone;
    field.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
    field.textColor = [UIColor whiteColor];
    field.font = [UIFont systemFontOfSize:15];
    field.layer.cornerRadius = 8;
    field.clipsToBounds = YES;
    field.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 8)];
    field.leftViewMode = UITextFieldViewModeAlways;
    field.rightView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 8)];
    field.rightViewMode = UITextFieldViewModeAlways;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    return field;
}

- (UIButton *)mdzSecondaryButton:(NSString *)title {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setTitle:title forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    btn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
    btn.layer.cornerRadius = 8;
    return btn;
}

- (UIButton *)mdzPrimaryButton:(NSString *)title {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setTitle:title forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    btn.backgroundColor = [UIColor colorWithRed:0.23 green:0.48 blue:0.96 alpha:1.0];
    btn.layer.cornerRadius = 8;
    return btn;
}

- (NSString *)mdzDisplayPath:(NSString *)path {
    if (path.length < 1) {
        return @"";
    }
    NSString *home = MDZRealHomeDirectory();
    if (home.length && [path hasPrefix:home]) {
        return [@"~" stringByAppendingString:[path substringFromIndex:home.length]];
    }
    return [path stringByAbbreviatingWithTildeInPath];
}

- (NSURL *)mdzDefaultMusicFolder {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *music = [MDZRealHomeDirectory() stringByAppendingPathComponent:@"Music"];
    BOOL isDir = NO;
    if ([fm fileExistsAtPath:music isDirectory:&isDir] && isDir) {
        return [NSURL fileURLWithPath:music isDirectory:YES];
    }
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [NSURL fileURLWithPath:docs.length ? docs : MDZRealHomeDirectory() isDirectory:YES];
}

- (NSURL *)mdzValidFolder:(NSString *)path {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (path.length && !MDZIsHiddenContainerPath(path) && [fm fileExistsAtPath:path]) {
        return [NSURL fileURLWithPath:path isDirectory:YES];
    }
    return [self mdzDefaultMusicFolder];
}

- (void)mdzStopFolderAccess {
    if (_folderScoped && _folderURL) {
        [_folderURL stopAccessingSecurityScopedResource];
        _folderScoped = NO;
    }
}

- (void)mdzBeginFolderAccess:(NSURL *)url {
    if (!url) {
        return;
    }
    [self mdzStopFolderAccess];
    _folderURL = url;
    _folderScoped = [url startAccessingSecurityScopedResource];
}

- (void)mdzSaveFolder:(NSURL *)url {
    if (!url.path.length || MDZIsHiddenContainerPath(url.path)) {
        return;
    }
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:url.path forKey:kMDZExportFolderKey];
    NSError *err = nil;
    NSURLBookmarkCreationOptions createOpts = 0;
#if TARGET_OS_MACCATALYST
    createOpts = NSURLBookmarkCreationWithSecurityScope;
#endif
    NSData *data = [url bookmarkDataWithOptions:createOpts
                 includingResourceValuesForKeys:nil
                                  relativeToURL:nil
                                          error:&err];
    if (!data && createOpts != 0) {
        data = [url bookmarkDataWithOptions:0
             includingResourceValuesForKeys:nil
                              relativeToURL:nil
                                      error:&err];
    }
    if (data) {
        [defaults setObject:data forKey:kMDZExportFolderBookmarkKey];
    }
}

- (NSURL *)mdzRestoreFolder {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSData *bookmark = [defaults dataForKey:kMDZExportFolderBookmarkKey];
    if (bookmark.length) {
        BOOL stale = NO;
        NSError *err = nil;
        NSURLBookmarkResolutionOptions resolveOpts = 0;
#if TARGET_OS_MACCATALYST
        resolveOpts = NSURLBookmarkResolutionWithSecurityScope;
#endif
        NSURL *url = [NSURL URLByResolvingBookmarkData:bookmark
                                               options:resolveOpts
                                         relativeToURL:nil
                                   bookmarkDataIsStale:&stale
                                                 error:&err];
        if (!url && resolveOpts != 0) {
            url = [NSURL URLByResolvingBookmarkData:bookmark
                                            options:0
                                      relativeToURL:nil
                                bookmarkDataIsStale:&stale
                                              error:&err];
        }
        if (url && !MDZIsHiddenContainerPath(url.path)) {
            [self mdzBeginFolderAccess:url];
            if (stale) {
                [self mdzSaveFolder:_folderURL];
            }
            return _folderURL;
        }
    }
    NSURL *fallback = [self mdzValidFolder:[defaults stringForKey:kMDZExportFolderKey]];
    [self mdzBeginFolderAccess:fallback];
    return _folderURL;
}

- (void)dealloc {
    [self mdzStopFolderAccess];
}

- (NSString *)mdzNormalizedFileName:(NSString *)name {
    NSString *base = name.length ? name : @"modizer";
    if (![[base.pathExtension lowercaseString] isEqualToString:@"wav"]) {
        base = [base stringByAppendingPathExtension:@"wav"];
    }
    return base;
}

- (void)mdzRefreshLocation {
    _locationLabel.text = [self mdzDisplayPath:_folderURL.path];
}

- (void)mdzSetIdleStatus {
    _statusLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.55];
    _statusLabel.text = MDZLocalizedString(@"Ready to export.", @"");
    _progressView.progress = 0;
}

- (void)mdzOptionsChanged {
    if (!_showingResult || _busy) {
        return;
    }
    _showingResult = NO;
    _lastExportURL = nil;
    [_exportButton setTitle:MDZLocalizedString(@"Export", @"") forState:UIControlStateNormal];
    [_cancelButton setTitle:MDZLocalizedString(@"Cancel", @"") forState:UIControlStateNormal];
    [self mdzSetIdleStatus];
}

- (void)mdzUseLengthChanged {
    BOOL on = _useLengthSwitch.on;
    _durationField.enabled = !on && !_busy;
    _durationField.alpha = on ? 0.45 : 1.0;
    if (on) {
        _durationField.text = [NSString stringWithFormat:@"%d", MAX(1, _songLengthSec)];
    }
}

- (NSURL *)mdzChooseDirectory:(NSURL *)startDir {
#if TARGET_OS_MACCATALYST
    Class cls = NSClassFromString(@"NSOpenPanel");
    if (!cls) {
        return nil;
    }
    id panel = ((id (*)(Class, SEL))objc_msgSend)(cls, NSSelectorFromString(@"openPanel"));
    ((void (*)(id, SEL, BOOL))objc_msgSend)(panel, NSSelectorFromString(@"setCanChooseFiles:"), NO);
    ((void (*)(id, SEL, BOOL))objc_msgSend)(panel, NSSelectorFromString(@"setCanChooseDirectories:"), YES);
    ((void (*)(id, SEL, BOOL))objc_msgSend)(panel, NSSelectorFromString(@"setAllowsMultipleSelection:"), NO);
    ((void (*)(id, SEL, BOOL))objc_msgSend)(panel, NSSelectorFromString(@"setCanCreateDirectories:"), YES);
    if (startDir) {
        ((void (*)(id, SEL, id))objc_msgSend)(panel, NSSelectorFromString(@"setDirectoryURL:"), startDir);
    }
    NSString *title = MDZLocalizedString(@"Choose Folder", @"");
    ((void (*)(id, SEL, id))objc_msgSend)(panel, NSSelectorFromString(@"setTitle:"), title);
    NSInteger result = ((NSInteger (*)(id, SEL))objc_msgSend)(panel, NSSelectorFromString(@"runModal"));
    if (result != 1) {
        return nil;
    }
    NSArray *urls = ((id (*)(id, SEL))objc_msgSend)(panel, NSSelectorFromString(@"URLs"));
    return urls.firstObject;
#else
    (void)startDir;
    return nil;
#endif
}

- (void)mdzChooseLocation {
    NSURL *picked = [self mdzChooseDirectory:_folderURL];
    if (picked) {
        [self mdzBeginFolderAccess:picked];
        [self mdzSaveFolder:_folderURL];
        [self mdzRefreshLocation];
        _showingResult = NO;
        [_exportButton setTitle:MDZLocalizedString(@"Export", @"") forState:UIControlStateNormal];
        [self mdzSetIdleStatus];
    }
}

- (int)mdzDurationSec {
    if (_useLengthSwitch.on) {
        return MAX(1, _songLengthSec);
    }
    int sec = [_durationField.text intValue];
    if (sec < 1) sec = MAX(1, _songLengthSec);
    if (sec > 3600) sec = 3600;
    return sec;
}

- (void)mdzPersistOptions {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setBool:_channelControl.selectedSegmentIndex == 1 forKey:kMDZExportMonoKey];
    [defaults setBool:_trimSwitch.on forKey:kMDZExportTrimKey];
    [defaults setBool:_useLengthSwitch.on forKey:kMDZExportUseLengthKey];
    [defaults setInteger:[self mdzDurationSec] forKey:kMDZExportDurationKey];
    [self mdzSaveFolder:_folderURL];
}

- (void)revealURLInFinder:(NSURL *)url {
#if TARGET_OS_MACCATALYST
    if (!url) {
        return;
    }
    Class wsCls = NSClassFromString(@"NSWorkspace");
    if (!wsCls) {
        return;
    }
    id ws = ((id (*)(Class, SEL))objc_msgSend)(wsCls, NSSelectorFromString(@"sharedWorkspace"));
    SEL sel = NSSelectorFromString(@"activateFileViewerSelectingURLs:");
    if (ws && [ws respondsToSelector:sel]) {
        ((void (*)(id, SEL, id))objc_msgSend)(ws, sel, @[url]);
    }
#else
    (void)url;
#endif
}

- (void)mdzSetFormEnabled:(BOOL)enabled {
    _durationField.enabled = enabled && !_useLengthSwitch.on;
    _useLengthSwitch.enabled = enabled;
    _channelControl.enabled = enabled;
    _trimSwitch.enabled = enabled;
    _fileNameField.enabled = enabled;
    _chooseButton.enabled = enabled;
}

- (void)mdzExport {
    if (_busy) {
        return;
    }
    if (_showingResult) {
        if (self.cancelHandler) {
            self.cancelHandler();
        } else {
            [self dismissViewControllerAnimated:YES completion:nil];
        }
        return;
    }
    [self.view endEditing:YES];
    NSString *name = [self mdzNormalizedFileName:_fileNameField.text];
    _fileNameField.text = name;
    if (!_folderURL) {
        [self showExportFailure:MDZLocalizedString(@"Choose a folder first.", @"")];
        return;
    }
    NSURL *dest = [_folderURL URLByAppendingPathComponent:name];
    [self mdzPersistOptions];
    if (self.exportHandler) {
        self.exportHandler(dest, [self mdzDurationSec], _channelControl.selectedSegmentIndex == 1, _trimSwitch.on);
    }
}

- (void)mdzCancel {
    if (_showingResult) {
        [self revealURLInFinder:_lastExportURL];
        return;
    }
    if (self.cancelHandler) {
        self.cancelHandler();
    } else {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

- (void)setBusy:(BOOL)busy {
    _busy = busy;
    if (busy) {
        _showingResult = NO;
        _lastExportURL = nil;
        _titleLabel.text = MDZLocalizedString(@"Export WAV", @"");
        [_exportButton setTitle:MDZLocalizedString(@"Export", @"") forState:UIControlStateNormal];
        [_cancelButton setTitle:MDZLocalizedString(@"Cancel", @"") forState:UIControlStateNormal];
        _statusLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.8];
        _statusLabel.text = MDZLocalizedString(@"Exporting WAV", @"");
        _progressView.progress = 0.02f;
        [self mdzSetFormEnabled:NO];
        _exportButton.enabled = NO;
        _cancelButton.enabled = YES;
        return;
    }
    if (!_showingResult) {
        [self mdzSetFormEnabled:YES];
        _exportButton.enabled = YES;
        _cancelButton.enabled = YES;
    }
}

- (void)updateExportProgress:(float)progress {
    if (progress < 0) progress = 0;
    if (progress > 1) progress = 1;
    if (progress < 0.02f && _busy) progress = 0.02f;
    _progressView.progress = progress;
    int pct = (int)roundf(progress * 100.0f);
    if (pct < 0) pct = 0;
    if (pct > 100) pct = 100;
    _statusLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.8];
    _statusLabel.text = [NSString stringWithFormat:@"%@  %d%%", MDZLocalizedString(@"Exporting WAV", @""), pct];
}

- (void)showExportSuccessAtURL:(NSURL *)url {
    _busy = NO;
    _showingResult = YES;
    _lastExportURL = url;
    _progressView.progress = 1.0f;
    [self mdzSetFormEnabled:NO];
    _exportButton.enabled = YES;
    _cancelButton.enabled = YES;
    _titleLabel.text = MDZLocalizedString(@"Completed", @"");
    _statusLabel.textColor = [UIColor colorWithRed:0.55 green:0.92 blue:0.62 alpha:1.0];
    NSString *shown = [self mdzDisplayPath:url.path];
    _statusLabel.text = [NSString stringWithFormat:@"%@\n%@", MDZLocalizedString(@"WAV exported", @""), shown];
    [_exportButton setTitle:MDZLocalizedString(@"OK", @"") forState:UIControlStateNormal];
    [_cancelButton setTitle:MDZLocalizedString(@"Show in Finder", @"") forState:UIControlStateNormal];
}

- (void)showExportFailure:(NSString *)message {
    _busy = NO;
    _showingResult = NO;
    _lastExportURL = nil;
    _titleLabel.text = MDZLocalizedString(@"Export WAV", @"");
    [self mdzSetFormEnabled:YES];
    _exportButton.enabled = YES;
    _cancelButton.enabled = YES;
    [_exportButton setTitle:MDZLocalizedString(@"Export", @"") forState:UIControlStateNormal];
    [_cancelButton setTitle:MDZLocalizedString(@"Cancel", @"") forState:UIControlStateNormal];
    _statusLabel.textColor = [UIColor colorWithRed:1.0 green:0.55 blue:0.5 alpha:1.0];
    _statusLabel.text = message.length ? message : MDZLocalizedString(@"Could not export WAV", @"");
}

@end
