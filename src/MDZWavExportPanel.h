//
//  MDZWavExportPanel.h
//  modizer
//

#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif
NSString *MDZAppLocalizationCode(void);
NSBundle *MDZAppStringsBundle(void);
#ifdef __cplusplus
}
#endif

#define MDZLocalizedString(key, comment) \
    [MDZAppStringsBundle() localizedStringForKey:(key) value:(key) table:@"Localizable"]

@interface MDZWavExportPanelController : UIViewController

@property (nonatomic, copy) NSString *sourceTitle;
@property (nonatomic, copy) NSString *sourceDetail;
@property (nonatomic, assign) int songLengthSec;
@property (nonatomic, copy) NSString *defaultFileName;

@property (nonatomic, copy) void (^exportHandler)(NSURL *destURL, int durationSec, BOOL mono, BOOL trim);
@property (nonatomic, copy) void (^cancelHandler)(void);

- (void)setBusy:(BOOL)busy;
- (void)updateExportProgress:(float)progress;
- (void)showExportSuccessAtURL:(NSURL *)url;
- (void)showExportFailure:(NSString *)message;
- (void)revealURLInFinder:(NSURL *)url;

@end
