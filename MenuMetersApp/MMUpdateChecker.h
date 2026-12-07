//
//  MMUpdateChecker.h
//  MenuMeters
//
//  Checks the fork's GitHub releases for a newer version and offers to open the
//  download page. It does not download or install anything.
//
//  Everything update-related goes through this class, so it can be replaced by
//  Sparkle 2 later (that needs Developer ID-signed, notarized releases and an
//  EdDSA-signed appcast) without touching the rest of the app.
//

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

@interface MMUpdateChecker : NSObject

// Whether background checks run at all. Stored in user defaults.
@property (nonatomic) BOOL automaticallyChecksForUpdates;
// Seconds between background checks. Stored in user defaults.
@property (nonatomic) NSTimeInterval updateCheckInterval;

// Starts background checking: checks now if a check is due, then re-evaluates hourly.
- (void)start;

// User-initiated check: always reports the result, including "up to date" and errors.
- (IBAction)checkForUpdates:(nullable id)sender;

// Exposed for testing: whether `candidate` is a newer version than `current`.
+ (BOOL)isVersion:(NSString *)candidate newerThan:(NSString *)current;

@end

NS_ASSUME_NONNULL_END
