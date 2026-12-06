//
//  VoicesViewController.mm
//  modizer
//
//  Created by Yohann Magnien on 02/04/2021.
//


#import "VoicesViewController.h"
#include "ModizerVoicesData.h"
#import "SettingsGenViewController.h"
extern volatile t_settings settings[MAX_SETTINGS];

@interface VoicesViewController ()
@property (nonatomic, strong) NSTimer *mdzPBRatioCommitTimer;
@end

@interface MDZMacTempoSlider : UISlider
@end

@implementation MDZMacTempoSlider
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(CGRectInset(self.bounds, -10.0, -16.0), point);
}
@end

@implementation VoicesViewController

@synthesize detailViewController;
@synthesize scrollView;

#include "AlertsCommonFunctions.h"

-(IBAction) closeView {
    if (self.mdzPBRatioCommitTimer) {
        [self.mdzPBRatioCommitTimer invalidate];
        self.mdzPBRatioCommitTimer = nil;
        [self mdzCommitPBRatioSlider];
    }
    [self viewWillDisappear:NO];
    [self.view removeFromSuperview];
    [self removeFromParentViewController];
}

- (id)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil
{
    self = [super initWithNibName:nibNameOrNil bundle:nibBundleOrNil];
    if (self) {
        // Custom initialization
    }
    return self;
}


- (void)viewDidLoad {
    START_PROFILE
    currentPlayingFile=NULL;
    
    if ([NSProcessInfo processInfo].isiOSAppOnMac) {
        self.hidesBottomBarWhenPushed = YES;
    } else if (@available(iOS 18.0, *)) {
        if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
            self.hidesBottomBarWhenPushed = YES;
        }
    }
    
    for (int i=0;i<SOUND_MAXMOD_CHANNELS;i++) {
        voices[i]=NULL;
        voicesSolo[i]=NULL;
    }
    voicesAllOn=NULL;
    voicesAllOff=NULL;
    pbRatioSwitch=NULL;
    pbRatioValue=NULL;
    pbRatioLblValue=NULL;
    dutySwapSwitch=NULL;
    
    self.view.backgroundColor=[UIColor colorWithWhite:0 alpha:0.2];
    self.scrollView.backgroundColor=[UIColor colorWithWhite:0 alpha:0];
    if (MDZIsMacDesktop()) {
        self.view.backgroundColor = [UIColor clearColor];
        self.scrollView.backgroundColor = [UIColor clearColor];
        self.scrollView.showsHorizontalScrollIndicator = NO;
        self.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        self.scrollView.delaysContentTouches = NO;
        self.scrollView.canCancelContentTouches = NO;
    }
    
    [super viewDidLoad];
    // Do any additional setup after loading the view from its nib.
    END_PROFILE
}

- (void) viewWillDisappear:(BOOL)animated {
    detailViewController.bShowVC=false;
    if (!MDZIsMacDesktop()) {
        [self removeVoicesButtons];
    }
    [super viewWillDisappear:animated];
}

-(void) viewDidAppear:(BOOL)animated {
    detailViewController.bShowVC=true;
    
    [super viewDidAppear:animated];
}

/*- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleDefault;
}*/

- (void) viewWillAppear:(BOOL)animated {
    //[self.navigationController.navigationBar setBarStyle:UIBarStyleDefault];
    //[[UIApplication sharedApplication] setStatusBarStyle:UIStatusBarStyleLightContent animated:YES];
    //[[UIApplication sharedApplication] setStatusBarStyle:UIStatusBarStyleDefault animated:YES];
    
    [self resetVoicesButtons];
    [self recomputeFrames];
    
    
    
    [super viewWillAppear:animated];
}

/*- (NSUInteger)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskAll;
}*/

- (void)viewDidLayoutSubviews {
    [self recomputeFrames];    
}


/*- (BOOL)shouldAutorotate {
    [self shouldAutorotateToInterfaceOrientation:self.interfaceOrientation];
    return TRUE;
}*/

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)interfaceOrientation {
    [self recomputeFrames];
    [self.view setNeedsDisplay];
    return YES;
}


/*
#pragma mark - Navigation

// In a storyboard-based application, you will often want to do a little preparation before navigation
- (void)prepareForSegue:(UIStoryboardSegue *)segue sender:(id)sender {
    // Get the new view controller using [segue destinationViewController].
    // Pass the selected object to the new view controller.
}
*/

-(void)updateSystemVoicesBtn {
    for (int i=0;i<systemsNb;i++) {
        [voicesChip[i] setTitle:[detailViewController.mplayer getSystemsName:i] forState:UIControlStateNormal];
        switch ([detailViewController.mplayer getSystemm_voicesStatus:i]) {
            case 2: //all active
                //[voicesChip[i] setType:BButtonTypePrimary];
                [voicesChip[i] setColor:voicesChipCol[i]];
                [voicesChip[i] addAwesomeIcon:FAIconVolumeUp beforeTitle:true];
                break;
            case 1: //partially active
                //[voicesChip[i] setType:BButtonTypeGray];
                [voicesChip[i] setColor:voicesChipColHalf[i]];
                [voicesChip[i] addAwesomeIcon:FAIconVolumeDown beforeTitle:true];
                break;
            case 0:
                [voicesChip[i] setType:BButtonTypeInverse];
                [voicesChip[i] addAwesomeIcon:FAIconVolumeOff beforeTitle:true];
                break;
        }
    }
}

-(void)updateVoicesBtn {
    for (int i=0;i<detailViewController.mplayer.numChannels;i++) {
        if ([detailViewController.mplayer getm_voicesStatus:i]) {
            //[voices[i] setType:BButtonTypePrimary];
            [voices[i] setColor:voicesChipCol[[detailViewController.mplayer getSystemForVoice:i]]];
            [voices[i] setTitle:[NSString stringWithFormat:@"%C %@",FAIconVolumeUp,[detailViewController.mplayer getVoicesName:i onlyMidi:false]] forState:UIControlStateNormal];
        } else {
            [voices[i] setType:BButtonTypeInverse];
            [voices[i] setTitle:[NSString stringWithFormat:@"%C %@",FAIconVolumeOff,[detailViewController.mplayer getVoicesName:i onlyMidi:false]] forState:UIControlStateNormal];
            
        }
    }
}

-(void)pushedSystemVoicesChanged:(id)sender {
    for (int i=0;i<systemsNb;i++) {
        if (sender==voicesChip[i]) {
            if ([detailViewController.mplayer getSystemm_voicesStatus:i]==2) [detailViewController.mplayer setSystemm_voicesStatus:i active:false];
            else [detailViewController.mplayer setSystemm_voicesStatus:i active:true];
            break;
        }
    }
    [self updateSystemVoicesBtn];
    [self updateVoicesBtn];
}

-(void)pushedVoicesChanged:(id)sender {
    if ([detailViewController.mplayer isPlaying]&&([currentPlayingFile compare:[detailViewController.mplayer mod_currentfile]]==NSOrderedSame)) {
        for (int i=0;i<SOUND_MAXMOD_CHANNELS;i++) {
            if (voices[i]==sender) {
                if ([detailViewController.mplayer getm_voicesStatus:i]) {
                    [voices[i] setType:BButtonTypeInverse];
                    [voices[i] setTitle:[NSString stringWithFormat:@"%C %@",FAIconVolumeOff,[detailViewController.mplayer getVoicesName:i onlyMidi:false]] forState:UIControlStateNormal];
                    [detailViewController.mplayer setm_voicesStatus:0 index:i];
                } else {
                    //[voices[i] setType:BButtonTypePrimary];
                    [voices[i] setColor:voicesChipCol[[detailViewController.mplayer getSystemForVoice:i]]];
                    [voices[i] setTitle:[NSString stringWithFormat:@"%C %@",FAIconVolumeUp,[detailViewController.mplayer getVoicesName:i onlyMidi:false]] forState:UIControlStateNormal];
                    [detailViewController.mplayer setm_voicesStatus:1 index:i];
                }
            }
        }
        [self updateSystemVoicesBtn];
        [self updateVoicesBtn];
    } else {
        [self resetVoicesButtons];
        [self recomputeFrames];
    }
}

-(void)pushedSoloVoice:(id)sender {
    if ([detailViewController.mplayer isPlaying]&&([currentPlayingFile compare:[detailViewController.mplayer mod_currentfile]]==NSOrderedSame)) {
        for (int i=0;i<detailViewController.mplayer.numChannels;i++) {
            if (voicesSolo[i]==sender) {
                //[voices[i] setType:BButtonTypePrimary];
                [voices[i] setColor:voicesChipCol[[detailViewController.mplayer getSystemForVoice:i]]];
                [voices[i] setTitle:[NSString stringWithFormat:@"%C %@",FAIconVolumeUp,[detailViewController.mplayer getVoicesName:i onlyMidi:false]] forState:UIControlStateNormal];
                [detailViewController.mplayer setm_voicesStatus:1 index:i];
                
            } else {
                [voices[i] setType:BButtonTypeInverse];
                [voices[i] setTitle:[NSString stringWithFormat:@"%C %@",FAIconVolumeOff,[detailViewController.mplayer getVoicesName:i onlyMidi:false]] forState:UIControlStateNormal];
                [detailViewController.mplayer setm_voicesStatus:0 index:i];
            }
        }
        [self updateSystemVoicesBtn];
        [self updateVoicesBtn];
    } else {
        [self resetVoicesButtons];
        [self recomputeFrames];
    }
}

-(void)pushedAllVoicesOn:(id)sender {
    if ([detailViewController.mplayer isPlaying]&&([currentPlayingFile compare:[detailViewController.mplayer mod_currentfile]]==NSOrderedSame)) {
        for (int i=0;i<detailViewController.mplayer.numChannels;i++) {
            //[voices[i] setType:BButtonTypePrimary];
            [voices[i] setColor:voicesChipCol[[detailViewController.mplayer getSystemForVoice:i]]];
            [voices[i] setTitle:[NSString stringWithFormat:@"%C %@",FAIconVolumeUp,[detailViewController.mplayer getVoicesName:i onlyMidi:false]] forState:UIControlStateNormal];
            [detailViewController.mplayer setm_voicesStatus:1 index:i];
        }
        [self updateSystemVoicesBtn];
    } else {
        [self resetVoicesButtons];
        [self recomputeFrames];
    }
}

-(void)pushedAllVoicesOff:(id)sender {
    if ([detailViewController.mplayer isPlaying]&&([currentPlayingFile compare:[detailViewController.mplayer mod_currentfile]]==NSOrderedSame)) {
        for (int i=0;i<detailViewController.mplayer.numChannels;i++) {
            [voices[i] setType:BButtonTypeInverse];
            [voices[i] setTitle:[NSString stringWithFormat:@"%C %@",FAIconVolumeOff,[detailViewController.mplayer getVoicesName:i onlyMidi:false]] forState:UIControlStateNormal];
            [detailViewController.mplayer setm_voicesStatus:0 index:i];
        }
        [self updateSystemVoicesBtn];
    } else {
        [self resetVoicesButtons];
        [self recomputeFrames];
    }
}

-(void)pushedDutySwapSwitch:(id)sender {
    BOOL enabled=[detailViewController.mplayer getNesDutySwap];
    [detailViewController.mplayer setNesDutySwap:!enabled];
    BOOL on=[detailViewController.mplayer getNesDutySwap];
    [dutySwapSwitch setType:(on?BButtonTypePrimary:BButtonTypeInverse)];
    [dutySwapSwitch setTitle:NSLocalizedString(@"Duty swap",@"") forState:UIControlStateNormal];
    [dutySwapSwitch addAwesomeIcon:FAIconExchange beforeTitle:true];
    [SettingsGenViewController backupSettings];
}

-(void)pushedPBRatioSwitch:(id)sender {
    if (settings[GLOB_PBRATIO_ONOFF].detail.mdz_boolswitch.switch_value) {
        settings[GLOB_PBRATIO_ONOFF].detail.mdz_boolswitch.switch_value=0;
        [pbRatioSwitch setType:BButtonTypeInverse];
        [pbRatioSwitch setTitle:[NSString stringWithFormat:@"%C %@",FAIconHourglass,NSLocalizedString(@"Tempo",@"")] forState:UIControlStateNormal];
        
    } else {
        settings[GLOB_PBRATIO_ONOFF].detail.mdz_boolswitch.switch_value=1;
        [pbRatioSwitch setType:BButtonTypePrimary];
        [pbRatioSwitch setTitle:[NSString stringWithFormat:@"%C %@",FAIconHourglass,NSLocalizedString(@"Tempo",@"")] forState:UIControlStateNormal];
    }
    [detailViewController settingsChanged:SETTINGS_ALL];
    [SettingsGenViewController backupSettings];
}

- (BOOL)isAdjustingPBRatio {
    return pbRatioValue && pbRatioValue.tracking;
}

- (void)mdzCommitPBRatioSlider {
    self.mdzPBRatioCommitTimer = nil;
    if (pbRatioValue) {
        pbRatioValue.value = round(pbRatioValue.value * 20.0) / 20.0;
        settings[GLOB_PBRATIO].detail.mdz_slider.slider_value = pbRatioValue.value;
        pbRatioLblValue.text = [NSString stringWithFormat:@"%.2f", settings[GLOB_PBRATIO].detail.mdz_slider.slider_value];
    }
    [detailViewController.mplayer optGENPBRatio];
    [SettingsGenViewController backupSettings];
}

- (void)sliderPBRatioChanged:(UISlider*)sender {
    settings[GLOB_PBRATIO].detail.mdz_slider.slider_value = sender.value;
    pbRatioLblValue.text = [NSString stringWithFormat:@"%.2f", sender.value];
    [detailViewController.mplayer optGENPBRatio];
}

- (void)sliderPBRatioEndChange:(UISlider*)sender {
    [self.mdzPBRatioCommitTimer invalidate];
    self.mdzPBRatioCommitTimer = nil;
    [self mdzCommitPBRatioSlider];
}

- (void) recomputeFrames {
    static bool no_reentrant=false;
    if (no_reentrant) return;
    no_reentrant=true;
    if ([detailViewController.mplayer isVoicesMutingSupported]&&detailViewController.mplayer.numChannels) {
        CGFloat fullW = CGRectGetWidth(self.scrollView.bounds);
        if (fullW < 8.0) {
            fullW = CGRectGetWidth(self.view.bounds);
        }
        CGFloat inset = MDZIsMacDesktop() ? 10.0 : 0.0;
        CGFloat innerW = MAX(8.0, fullW - inset * 2.0);
        int cols_nb = (int)(innerW / 115.0);
        if (cols_nb < 1) {
            cols_nb = 1;
        }
        int cols_width=(int)(innerW/cols_nb);
        int ypos = (int)inset;
        int xpos=(int)(inset + (innerW - cols_nb * cols_width) / 2.0);
        UIColor *sepColor = MDZIsMacDesktop()
            ? [UIColor colorWithWhite:1.0 alpha:0.10]
            : [UIColor colorWithWhite:0.5 alpha:1];
                
        voicesAllOn.frame=CGRectMake(xpos,ypos,100,32);
        voicesAllOff.frame=CGRectMake(xpos+100+8,ypos,100,32);
        
        ypos+=32+8;
        
        sep1.frame=CGRectMake(inset, ypos, innerW, 1);
        sep1.backgroundColor = sepColor;
        
        if (pbRatioSwitch) {
            ypos+=8;
            pbRatioSwitch.frame=CGRectMake(xpos,ypos,100,32);
            pbRatioLblValue.frame=CGRectMake(xpos+100+8,ypos,36,32);
            CGFloat sliderX = xpos+100+8+36;
            CGFloat sliderH = MDZIsMacDesktop() ? 36.0 : 32.0;
            pbRatioValue.frame=CGRectMake(sliderX,ypos + (32.0 - sliderH) / 2.0,MAX(40.0, inset + innerW - sliderX),sliderH);
            ypos+=32+8;
        }
        
        if (dutySwapSwitch) {
            ypos+=8;
            dutySwapSwitch.frame=CGRectMake(xpos,ypos,130,32);
            ypos+=32+8;
        }
        
        sep2.frame=CGRectMake(inset, ypos, innerW, 1);
        sep2.backgroundColor = sepColor;
        
        ypos+=8;
        
        for (int i=0;i<systemsNb;i++) {
            voicesChip[i].frame=CGRectMake(xpos,ypos,115,32);
                                                
            if ((i+1)%cols_nb) {
                xpos+=cols_width;
            } else {
                xpos=(int)(inset + (innerW - cols_nb * cols_width) / 2.0);
                ypos+=32+8;
            }
        }
        
        if (xpos!=(int)(inset + (innerW - cols_nb * cols_width) / 2.0)) ypos+=32;
        ypos+=8;
        
        sep3.frame=CGRectMake(inset, ypos, innerW, 1);
        sep3.backgroundColor = sepColor;
        
        ypos+=8;
        
        cols_nb=(int)(innerW / 180.0);
        if (cols_nb < 1) {
            cols_nb = 1;
        }
        cols_width=(int)(innerW/cols_nb);
        xpos=(int)(inset + (innerW - cols_nb * cols_width) / 2.0);
        int rows_nb=(detailViewController.mplayer.numChannels-1)/cols_nb+1;
        int ystart=ypos;
        for (int i=0;i<detailViewController.mplayer.numChannels;i++) {
            if (voicesSolo[i]) voicesSolo[i].frame=CGRectMake(xpos,ypos,32,32);
            if (voices[i]) voices[i].frame=CGRectMake(xpos+32+4,ypos,140,32);
            
            if ((i+1)%rows_nb) {                
                ypos+=32+8;
            } else {
                xpos+=cols_width;
                ypos=ystart;
            }
        }
        self.scrollView.contentSize = CGSizeMake(fullW, ystart+40*rows_nb+inset+8);
    }
    no_reentrant=false;
}

- (void) removeVoicesButtons {
    if (self.mdzPBRatioCommitTimer) {
        [self.mdzPBRatioCommitTimer invalidate];
        self.mdzPBRatioCommitTimer = nil;
        [self mdzCommitPBRatioSlider];
    }
    for (int i=0;i<SOUND_MAXMOD_CHANNELS;i++) {
        if (voices[i]) [voices[i] removeFromSuperview];
        if (voicesSolo[i]) [voicesSolo[i] removeFromSuperview];
        voicesSolo[i]=NULL;
        voices[i]=NULL;
    }
    for (int i=0;i<systemsNb;i++) {
        if (voicesChip[i]) [voicesChip[i] removeFromSuperview];
        voicesChip[i]=NULL;
    }
    if (voicesAllOn) [voicesAllOn removeFromSuperview];
    if (voicesAllOff) [voicesAllOff removeFromSuperview];
    
    if (pbRatioSwitch) [pbRatioSwitch removeFromSuperview];
    if (pbRatioValue) [pbRatioValue removeFromSuperview];
    if (pbRatioLblValue) [pbRatioLblValue removeFromSuperview];
    if (dutySwapSwitch) [dutySwapSwitch removeFromSuperview];
    
    if (sep1) [sep1 removeFromSuperview];
    if (sep2) [sep2 removeFromSuperview];
    if (sep3) [sep3 removeFromSuperview];
    sep1=NULL;
    sep2=NULL;
    sep3=NULL;
    
    voicesAllOn=NULL;
    voicesAllOff=NULL;
    
    pbRatioSwitch=NULL;
    pbRatioValue=NULL;
    pbRatioLblValue=NULL;
    dutySwapSwitch=NULL;
}

- (void) resetVoicesButtons {
    if ([self isAdjustingPBRatio]) {
        return;
    }
    [self removeVoicesButtons];
    if (!detailViewController.mplayer || detailViewController.loadRequestInProgress) {
        return;
    }
    currentPlayingFile=[detailViewController.mplayer mod_currentfile];
    if ([detailViewController.mplayer isVoicesMutingSupported]&&detailViewController.mplayer.numChannels) {
            voicesAllOn=[[BButton alloc] initWithFrame:CGRectMake(0,0,32,32) type:BButtonTypePrimary style:BButtonStyleBootstrapV2 icon:FAIconVolumeDown fontSize:12];
            [voicesAllOn addTarget:self action:@selector(pushedAllVoicesOn:) forControlEvents:UIControlEventTouchUpInside];
            [voicesAllOn setTitle:NSLocalizedString(@"All",@"") forState:UIControlStateNormal];
            [voicesAllOn addAwesomeIcon:FAIconVolumeUp beforeTitle:true];
            [self.scrollView addSubview:voicesAllOn];
            
            voicesAllOff=[[BButton alloc] initWithFrame:CGRectMake(0,0,32,32) type:BButtonTypeInverse style:BButtonStyleBootstrapV2 icon:FAIconVolumeDown fontSize:12];
            [voicesAllOff addTarget:self action:@selector(pushedAllVoicesOff:) forControlEvents:UIControlEventTouchUpInside];
            [voicesAllOff setTitle:NSLocalizedString(@"All",@"") forState:UIControlStateNormal];
            [voicesAllOff addAwesomeIcon:FAIconVolumeOff beforeTitle:true];
            [self.scrollView addSubview:voicesAllOff];
            
            sep1 = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.frame.size.width, 1)];
            sep1.backgroundColor = [UIColor colorWithWhite:0.5 alpha:1];
            [self.scrollView addSubview:sep1];
            
            if ([detailViewController.mplayer isPBRatioSupported]) {
                pbRatioSwitch=[[BButton alloc] initWithFrame:CGRectMake(0,0,32,32) type:(settings[GLOB_PBRATIO_ONOFF].detail.mdz_boolswitch.switch_value?BButtonTypePrimary:BButtonTypeInverse) style:BButtonStyleBootstrapV2 icon:FAIconVolumeDown fontSize:12];
                [pbRatioSwitch addTarget:self action:@selector(pushedPBRatioSwitch:) forControlEvents:UIControlEventTouchUpInside];
                [pbRatioSwitch setTitle:NSLocalizedString(@"Tempo",@"") forState:UIControlStateNormal];
                [pbRatioSwitch addAwesomeIcon:FAIconHourglass beforeTitle:true];
                [self.scrollView addSubview:pbRatioSwitch];
                
                pbRatioLblValue=[[UILabel alloc] initWithFrame:CGRectMake(0,0,32,12)];
                pbRatioLblValue.font=[[pbRatioLblValue font] fontWithSize:12];
                pbRatioLblValue.textColor=[UIColor whiteColor];
                pbRatioLblValue.text=[NSString stringWithFormat:@"%.2f",settings[GLOB_PBRATIO].detail.mdz_slider.slider_value];
                [self.scrollView addSubview:pbRatioLblValue];
                
                pbRatioValue = MDZIsMacDesktop()
                    ? [[MDZMacTempoSlider alloc] initWithFrame:CGRectMake(0,0,self.view.frame.size.width-32-8,36)]
                    : [[OBSlider alloc] initWithFrame:CGRectMake(0,0,self.view.frame.size.width-32-8,30)];
                pbRatioValue.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleLeftMargin;
                [pbRatioValue setMaximumValue:settings[GLOB_PBRATIO].detail.mdz_slider.slider_max_value];
                [pbRatioValue setMinimumValue:settings[GLOB_PBRATIO].detail.mdz_slider.slider_min_value];
                [pbRatioValue setContinuous:YES];
                pbRatioValue.exclusiveTouch = YES;
                pbRatioValue.value=settings[GLOB_PBRATIO].detail.mdz_slider.slider_value;
                [pbRatioValue addTarget:self action:@selector(sliderPBRatioChanged:) forControlEvents:UIControlEventValueChanged];
                [pbRatioValue addTarget:self action:@selector(sliderPBRatioEndChange:) forControlEvents:UIControlEventTouchUpOutside];
                [pbRatioValue addTarget:self action:@selector(sliderPBRatioEndChange:) forControlEvents:UIControlEventTouchUpInside];
                [pbRatioValue addTarget:self action:@selector(sliderPBRatioEndChange:) forControlEvents:UIControlEventTouchCancel];
                [pbRatioValue addTarget:self action:@selector(sliderPBRatioEndChange:) forControlEvents:UIControlEventPrimaryActionTriggered];
                if (MDZIsMacDesktop()) {
                    MDZMacStyleSlider(pbRatioValue, 4.0, 16.0);
                }
                [self.scrollView addSubview:pbRatioValue];
                
                
            }
            
            if ([detailViewController.mplayer isNesDutySwapSupported]) {
                BOOL dutyOn=[detailViewController.mplayer getNesDutySwap];
                dutySwapSwitch=[[BButton alloc] initWithFrame:CGRectMake(0,0,32,32) type:(dutyOn?BButtonTypePrimary:BButtonTypeInverse) style:BButtonStyleBootstrapV2 icon:FAIconExchange fontSize:12];
                [dutySwapSwitch addTarget:self action:@selector(pushedDutySwapSwitch:) forControlEvents:UIControlEventTouchUpInside];
                [dutySwapSwitch setTitle:NSLocalizedString(@"Duty swap",@"") forState:UIControlStateNormal];
                [dutySwapSwitch addAwesomeIcon:FAIconExchange beforeTitle:true];
                [self.scrollView addSubview:dutySwapSwitch];
            }
            
            sep2 = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.frame.size.width, 1)];
            sep2.backgroundColor = [UIColor colorWithWhite:0.5 alpha:1];
            [self.scrollView addSubview:sep2];
            
            sep3 = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.frame.size.width, 1)];
            sep3.backgroundColor = [UIColor colorWithWhite:0.5 alpha:1];
            [self.scrollView addSubview:sep3];
            
            
            systemsNb=[detailViewController.mplayer getSystemsNb];
            for (int i=0;i<systemsNb;i++) {
                voicesChip[i]=[[BButton alloc] initWithFrame:CGRectMake(0,0,32,32) type:BButtonTypePrimary style:BButtonStyleBootstrapV2 icon:FAIconVolumeDown fontSize:12];
                [voicesChip[i] setTitle:[detailViewController.mplayer getSystemsName:i] forState:UIControlStateNormal];
                                
                CGFloat red,green,blue;
                red=(float)((m_voice_systemColor[i]>>16)&255)/255.0f;
                green=(float)((m_voice_systemColor[i]>>8)&255)/255.0f;
                blue=(float)((m_voice_systemColor[i]>>0)&255)/255.0f;
                voicesChipCol[i]=[UIColor colorWithRed:red*3/4
                                                 green:green*3/4
                                                  blue:blue*3/4
                                                 alpha:1];  //[UIColor colorWithHue:0.8f-i*0.4f/(float)SOUND_VOICES_MAX_ACTIVE_CHIPS saturation:0.9f brightness:0.8f alpha:1.0f];
                voicesChipColHalf[i]=[UIColor colorWithRed:red/3
                                                     green:green/3
                                                      blue:blue/3
                                                     alpha:1];  //[UIColor colorWithHue:0.8f-i*0.4f/(float)SOUND_VOICES_MAX_ACTIVE_CHIPS saturation:0.7f brightness:0.4f alpha:1.0f];
                switch ([detailViewController.mplayer getSystemm_voicesStatus:i]) {
                    case 2: //all active
                        //[voicesChip[i] setType:BButtonTypePrimary];
                        [voicesChip[i] setColor:voicesChipCol[i]];
                        [voicesChip[i] addAwesomeIcon:FAIconVolumeUp beforeTitle:true];
                        break;
                    case 1: //partially active
                        //[voicesChip[i] setType:BButtonTypeGray];
                        [voicesChip[i] setColor:voicesChipColHalf[i]];
                        [voicesChip[i] addAwesomeIcon:FAIconVolumeDown beforeTitle:true];
                        break;
                    case 0:
                        [voicesChip[i] setType:BButtonTypeInverse];
                        [voicesChip[i] addAwesomeIcon:FAIconVolumeOff beforeTitle:true];
                        break;
                }
                [voicesChip[i] addTarget:self action:@selector(pushedSystemVoicesChanged:) forControlEvents:UIControlEventTouchUpInside];
                [self.scrollView addSubview:voicesChip[i]];
            }
                        
            for (int i=0;i<detailViewController.mplayer.numChannels;i++) {
                voices[i]=[[BButton alloc] initWithFrame:CGRectMake(0,0,32,32) type:([detailViewController.mplayer getm_voicesStatus:i]?BButtonTypePrimary:BButtonTypeInverse) style:BButtonStyleBootstrapV2 icon:FAIconVolumeDown fontSize:12];
                [voices[i] setTitle:[detailViewController.mplayer getVoicesName:i onlyMidi:false] forState:UIControlStateNormal];
                [voices[i] addAwesomeIcon:([detailViewController.mplayer getm_voicesStatus:i]?FAIconVolumeUp:FAIconVolumeOff) beforeTitle:true];
                [voices[i] addTarget:self action:@selector(pushedVoicesChanged:) forControlEvents:UIControlEventTouchUpInside];
                
                if ([detailViewController.mplayer getm_voicesStatus:i]) {
                    [voices[i] setColor:voicesChipCol[[detailViewController.mplayer getSystemForVoice:i]]];
                }
                
                voicesSolo[i]=[[BButton alloc] initWithFrame:CGRectMake(0,0,32,32) type:BButtonTypePrimary style:BButtonStyleBootstrapV2 icon:FAIconVolumeDown fontSize:12];
                [voicesSolo[i] addTarget:self action:@selector(pushedSoloVoice:) forControlEvents:UIControlEventTouchUpInside];
                [voicesSolo[i] setTitle:@"S" forState:UIControlStateNormal];
                [voicesSolo[i] setColor:voicesChipCol[[detailViewController.mplayer getSystemForVoice:i]]];
                
                [self.scrollView addSubview:voicesSolo[i]];
                
                [self.scrollView addSubview:voices[i]];
            }
        }
}


- (BOOL)hasVoiceButtons {
    return (voicesAllOn != nil);
}

@end
