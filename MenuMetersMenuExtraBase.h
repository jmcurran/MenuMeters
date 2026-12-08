//
//  NSMenuExtraBase.h
//  MenuMeters
//
//  Created by Yuji on 2015/08/01.
//
//  Changed 2026-12-08 in the jmcurran/MenuMeters fork (MenuMeters 3);
//  see the repository's git history for the changes.
//
//

#import <Foundation/Foundation.h>
#import "LocalizedStrings.h"

@class MenuMeterDefaults;

@interface MenuMetersMenuExtraBase : NSObject <NSMenuDelegate>
{
    NSStatusItem* statusItem;
    NSTimer* updateTimer;
    CGFloat menuWidth;
}
-(NSColor*)colorByAdjustingForLightDark:(NSColor*)c;
// The status item's appearance; draw inside -performAsCurrentDrawingAppearance: with it.
-(NSAppearance*)drawingAppearance;
- (NSImage*)image;
- (NSMenu*)menu;
-(void)setupColor:(NSNotification*)notification;
- (void)configDisplay:(NSString*)bundleID fromPrefs:(MenuMeterDefaults*)ourPrefs withTimerInterval:(NSTimeInterval)interval;
- (void)configFromPrefs:(NSNotification*)notification;
- (void)timerFired:(id)timer;
- (void)openMenuMetersPref:(id)sender;
- (void)openApplicationWithBundleIdentifier:(NSString*)bundleIdentifier;
- (void)openActivityMonitor:(id)sender;
- (void)addStandardMenuEntriesTo:(NSMenu*)extraMenu;
- (BOOL)isDark;
- (CGFloat)height;
- (CGFloat)imageHeight;
- (BOOL)renderImage;
- (BOOL)drawsAsTemplate;
-(NSColor*)menuBarTextColor;
-(instancetype)initWithBundleID:(NSString*)bundleID;
@property(nonatomic, readonly) BOOL isMenuVisible;
@property(nonatomic, retain) NSString*bundleID;
@end

#define NSMenuExtra MenuMetersMenuExtraBase
#define kOpenMenuMetersPref                 @"Open MenuMeters preferences"
#define kOpenActivityMonitorTitle            @"Open Activity Monitor"
#define kQuitMenuMetersTitle                @"Quit MenuMeters"

