//
//  NSMenuExtraBase.m
//  MenuMeters
//
//  Created by Yuji on 2015/08/01.
//
//  Changed 2026-12-08 in the jmcurran/MenuMeters fork (MenuMeters 3);
//  see the repository's git history for the changes.
//
//

#import "MenuMetersMenuExtraBase.h"
#import "MenuMeterWorkarounds.h"
#import "MenuMeters.h"
#import "MenuMeterDefaults.h"



@implementation MenuMetersMenuExtraBase
-(NSAppearance*)drawingAppearance
{
    return statusItem.button.effectiveAppearance ?: NSApp.effectiveAppearance;
}
-(NSColor*)colorByAdjustingForLightDark:(NSColor*)c
{
    // Resolve dynamic colours against the status item's appearance (light or
    // dark menu bar), not whatever appearance happens to be current.
    CGFloat fraction=[[NSUserDefaults standardUserDefaults] floatForKey:@"tintPercentage"]/100;
    NSColor*target=self.isDark?[NSColor whiteColor]:[NSColor blackColor];
    __block NSColor*result=c;
    [[self drawingAppearance] performAsCurrentDrawingAppearance:^{
        result=[c blendedColorWithFraction:fraction ofColor:[target colorWithAlphaComponent:[c alphaComponent]]];
    }];
    return result;
}
-(instancetype)initWithBundleID:(NSString*)bundleID
{
    self=[super init];
    self.bundleID=bundleID;
    // Register for pref changes
    [[NSNotificationCenter defaultCenter] addObserver:self
                                                        selector:@selector(configFromPrefs:)
                                                            name:self.bundleID
                                                          object:kPrefChangeNotification];
    [[NSUserDefaults standardUserDefaults] addObserver:self forKeyPath:@"tintPercentage" options:NSKeyValueObservingOptionNew context:nil];
    return self;
}
-(void)configFromPrefs:(NSNotification *)notification
{
    NSLog(@"shouldn't happen");
    abort();
}
-(NSMenu*)menu
{
    NSLog(@"shouldn't happen");
    abort();
}
-(void)setupColor:(NSNotification*)notification
{
    NSLog(@"shouldn't happen");
    abort();
}
-(CGFloat)imageHeight
{
    return self.height-1;
}
-(BOOL)drawsAsTemplate
{
    // With the colour slider at "pure black/white" every colour is already
    // black or white (only alpha differs), so nothing is lost by letting the
    // system tint the image like its own menu bar icons.
    return [[NSUserDefaults standardUserDefaults] floatForKey:@"tintPercentage"]>=99.5;
}
-(NSImage*)image
{
    NSSize imageSize=NSMakeSize(menuWidth,self.imageHeight);
    NSImage*image=[NSImage imageWithSize:imageSize
                                 flipped:NO
                          drawingHandler:^BOOL(NSRect dstRect) {
        __block BOOL drawn=NO;
        [[self drawingAppearance] performAsCurrentDrawingAppearance:^{
            drawn=[self renderImage];
        }];
        return drawn;
    }];
    image.template=[self drawsAsTemplate];
    return image;
}
-(BOOL)renderImage
{
    NSLog(@"shouldn't happen");
    abort();
}
-(void)timerFired:(id)notused
{
    statusItem.button.image=self.image;
}
- (void)configDisplay:(NSString*)bundleID fromPrefs:(MenuMeterDefaults*)ourPrefs withTimerInterval:(NSTimeInterval)interval
{
    if([ourPrefs loadBoolPref:bundleID defaultValue:YES]){
        if(!statusItem){
            statusItem=[[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
            // Without an explicit autosaveName the item's position isn't kept,
            // see https://github.com/feedback-assistant/reports/issues/151 .
            statusItem.autosaveName=self.bundleID;
            statusItem.behavior=NSStatusItemBehaviorRemovalAllowed;
            [statusItem addObserver:self forKeyPath:@"visible" options:NSKeyValueObservingOptionNew context:nil];
            statusItem.menu = self.menu;
            statusItem.menu.delegate = self;
            /*
             Observing effectiveAppearance has a serious drawback when the Mac has two moniters, one with a light menubar and another with a dard menubar, which can happen since Big Sur depending on the chosen desktop pictures.
             In such cases statusItem.button.effectiveAppearance changes each time the system redraws the statusItem.button on two menubars, making configFromPrefs: called every time.
             Honestly, the way a single NSStatusItem behaves differently on two menubars with different appearances is undocumented, especially with a dynamically-drawn block-based image attached on a button...
            */
            [statusItem.button addObserver:self forKeyPath:@"effectiveAppearance" options:NSKeyValueObservingOptionNew|NSKeyValueObservingOptionOld context:nil];
        }
        [updateTimer invalidate];
        updateTimer=[NSTimer timerWithTimeInterval:interval target:self selector:@selector(timerFired:) userInfo:nil repeats:YES];
        [updateTimer setTolerance:.2*interval];
        [[NSRunLoop currentRunLoop] addTimer:updateTimer forMode:NSRunLoopCommonModes];
    }else if(![ourPrefs loadBoolPref:bundleID defaultValue:YES] && statusItem){
        [self removeStatusItem];
    }
}
-(void)removeStatusItem
{
    [updateTimer invalidate];
    [statusItem removeObserver:self forKeyPath:@"visible"];
    [statusItem.button removeObserver:self forKeyPath:@"effectiveAppearance"];
    [[NSStatusBar systemStatusBar] removeStatusItem:statusItem];
    statusItem=nil;
    [[NSNotificationCenter defaultCenter] postNotification:[NSNotification notificationWithName:@"menuExtraUnloaded" object:self.bundleID]];
}
-(void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary<NSKeyValueChangeKey,id> *)change context:(void *)context
{
    if(object==statusItem.button && [keyPath isEqualToString:@"effectiveAppearance"]){
        NSAppearance*old=change[NSKeyValueChangeOldKey];
        NSAppearance*new=change[NSKeyValueChangeNewKey];
        if(![old.name isEqualToString:new.name]){
            [self setupColor:nil];
        }
    }

    if(object==statusItem && [keyPath isEqualToString:@"visible"]){
        if(!statusItem.visible){
            // Remove after this KVO callback returns, since removal unregisters
            // the observer that is being notified.
            dispatch_async(dispatch_get_main_queue(), ^{
                if(self->statusItem && !self->statusItem.visible){
                    [self removeStatusItem];
                }
            });
        }
    }
    if([keyPath isEqualToString:@"tintPercentage"]){
        [self setupColor:nil];
    }
}
- (void)openMenuMetersPref:(id)sender
{
    [[NSNotificationCenter defaultCenter] postNotification:[NSNotification notificationWithName:@"openPref" object:self]];
}
- (void)openApplicationWithBundleIdentifier:(NSString*)bundleIdentifier {
    NSURL*url=[[NSWorkspace sharedWorkspace] URLForApplicationWithBundleIdentifier:bundleIdentifier];
    if(!url){
        NSLog(@"MenuMeter unable to find %@.",bundleIdentifier);
        return;
    }
    [[NSWorkspace sharedWorkspace] openApplicationAtURL:url
                                          configuration:[NSWorkspaceOpenConfiguration configuration]
                                      completionHandler:^(NSRunningApplication*app, NSError*error){
        if(error){
            NSLog(@"MenuMeter unable to launch %@: %@",bundleIdentifier,error);
        }
    }];
} // openApplicationWithBundleIdentifier
- (void)openActivityMonitor:(id)sender {
    [self openApplicationWithBundleIdentifier:@"com.apple.ActivityMonitor"];
} // openActivityMonitor
- (void)addStandardMenuEntriesTo:(NSMenu*)extraMenu
{
    NSMenuItem* menuItem = (NSMenuItem *)[extraMenu addItemWithTitle:NSLocalizedString(kOpenActivityMonitorTitle, kOpenActivityMonitorTitle)
                                                              action:@selector(openActivityMonitor:)
                                                       keyEquivalent:@""];
    [menuItem setTarget:self];
    menuItem = (NSMenuItem *)[extraMenu addItemWithTitle:NSLocalizedString(kOpenMenuMetersPref, kOpenMenuMetersPref)
                                                  action:@selector(openMenuMetersPref:)
                                           keyEquivalent:@""];
    [menuItem setTarget:self];
    [extraMenu addItem:[NSMenuItem separatorItem]];
    menuItem = (NSMenuItem *)[extraMenu addItemWithTitle:NSLocalizedString(kQuitMenuMetersTitle, kQuitMenuMetersTitle)
                                                  action:@selector(terminate:)
                                           keyEquivalent:@"q"];
    [menuItem setTarget:NSApp];

}
-(BOOL)isDark
{
    NSAppearanceName match=[statusItem.button.effectiveAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    return [match isEqualToString:NSAppearanceNameDarkAqua];
}
-(NSColor*)menuBarTextColor
{
    return [NSColor labelColor];
}
-(CGFloat)height
{
    CGFloat height=statusItem.button.frame.size.height;
    // height is sometimes zero here, which causes a lot of headaches if untreated...
    if(height<10){
        height=22; // the value before Big Sur.
    }
    return height;
}
#pragma mark NSMenuDelegate
- (void)menuNeedsUpdate:(NSMenu*)menu {
    statusItem.menu = self.menu;
    statusItem.menu.delegate = self;
}
- (void)menuWillOpen:(NSMenu*)menu {
    _isMenuVisible = YES;
}
- (void)menuDidClose:(NSMenu*)menu {
    _isMenuVisible = NO;
}

@end
