//
//  MMUpdateChecker.m
//  MenuMeters
//

#import "MMUpdateChecker.h"

// Info.plist key naming the GitHub repository ("owner/name") whose releases are checked.
#define kUpdateRepositoryInfoKey        @"MMUpdateRepository"

#define kAutomaticallyChecksKey         @"MMUpdateAutomaticallyChecks"
#define kCheckIntervalKey               @"MMUpdateCheckInterval"
#define kLastCheckDateKey               @"MMUpdateLastCheckDate"
#define kSkippedVersionKey              @"MMUpdateSkippedVersion"

// The Sparkle 1 keys these settings replace, so an existing choice carries over.
#define kSparkleAutomaticChecksKey      @"SUEnableAutomaticChecks"
#define kSparkleCheckIntervalKey        @"SUScheduledCheckInterval"

#define kDefaultCheckInterval           (24 * 60 * 60)
#define kSchedulerTick                  (60 * 60)

@implementation MMUpdateChecker
{
    NSTimer *scheduler;
    BOOL checkInProgress;
}

+ (void)initialize
{
    if (self != [MMUpdateChecker class]) {
        return;
    }
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    id sparkleAuto = [defaults objectForKey:kSparkleAutomaticChecksKey];
    id sparkleInterval = [defaults objectForKey:kSparkleCheckIntervalKey];
    [defaults registerDefaults:@{
        kAutomaticallyChecksKey: sparkleAuto ?: @YES,
        kCheckIntervalKey: sparkleInterval ?: @(kDefaultCheckInterval),
    }];
}

#pragma mark Settings

- (BOOL)automaticallyChecksForUpdates
{
    return [[NSUserDefaults standardUserDefaults] boolForKey:kAutomaticallyChecksKey];
}

- (void)setAutomaticallyChecksForUpdates:(BOOL)automaticallyChecksForUpdates
{
    [[NSUserDefaults standardUserDefaults] setBool:automaticallyChecksForUpdates forKey:kAutomaticallyChecksKey];
}

- (NSTimeInterval)updateCheckInterval
{
    NSTimeInterval interval = [[NSUserDefaults standardUserDefaults] doubleForKey:kCheckIntervalKey];
    return interval > 0 ? interval : kDefaultCheckInterval;
}

- (void)setUpdateCheckInterval:(NSTimeInterval)updateCheckInterval
{
    [[NSUserDefaults standardUserDefaults] setDouble:updateCheckInterval forKey:kCheckIntervalKey];
}

#pragma mark Scheduling

- (void)start
{
    [scheduler invalidate];
    scheduler = [NSTimer scheduledTimerWithTimeInterval:kSchedulerTick
                                                 target:self
                                               selector:@selector(checkIfDue:)
                                               userInfo:nil
                                                repeats:YES];
    scheduler.tolerance = kSchedulerTick / 10;
    [self checkIfDue:nil];
}

- (void)checkIfDue:(nullable NSTimer *)timer
{
    if (!self.automaticallyChecksForUpdates) {
        return;
    }
    NSDate *last = [[NSUserDefaults standardUserDefaults] objectForKey:kLastCheckDateKey];
    if (last && -[last timeIntervalSinceNow] < self.updateCheckInterval) {
        return;
    }
    [self checkUserInitiated:NO];
}

#pragma mark Checking

- (IBAction)checkForUpdates:(nullable id)sender
{
    [self checkUserInitiated:YES];
}

- (nullable NSURL *)latestReleaseURL
{
    NSString *repository = [NSBundle mainBundle].infoDictionary[kUpdateRepositoryInfoKey];
    if (repository.length == 0) {
        return nil;
    }
    return [NSURL URLWithString:[NSString stringWithFormat:@"https://api.github.com/repos/%@/releases/latest", repository]];
}

- (void)checkUserInitiated:(BOOL)userInitiated
{
    if (checkInProgress) {
        return;
    }
    NSURL *url = [self latestReleaseURL];
    if (!url) {
        if (userInitiated) {
            [self showMessage:NSLocalizedString(@"Update checking is not configured", nil)
                  informative:NSLocalizedString(@"This build does not name a GitHub repository to check.", nil)];
        }
        return;
    }
    checkInProgress = YES;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url];
    [request setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    [request setValue:@"MenuMeters" forHTTPHeaderField:@"User-Agent"];
    request.timeoutInterval = 30;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:request
                                                                 completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self->checkInProgress = NO;
            [self handleData:data response:(NSHTTPURLResponse *)response error:error userInitiated:userInitiated];
        });
    }];
    [task resume];
}

- (void)handleData:(nullable NSData *)data
          response:(nullable NSHTTPURLResponse *)response
             error:(nullable NSError *)error
     userInitiated:(BOOL)userInitiated
{
    if (error || !data) {
        NSLog(@"Update check failed: %@", error);
        if (userInitiated) {
            [self showMessage:NSLocalizedString(@"Couldn't check for updates", nil)
                  informative:error.localizedDescription ?: @""];
        }
        return;
    }
    if (response.statusCode == 404) {
        // The repository exists but has no published (non-draft, non-prerelease) release yet.
        [self recordCheck];
        if (userInitiated) {
            [self showUpToDate];
        }
        return;
    }
    NSDictionary *release = nil;
    if (response.statusCode == 200) {
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if ([json isKindOfClass:[NSDictionary class]]) {
            release = json;
        }
    }
    NSString *tag = [release[@"tag_name"] isKindOfClass:[NSString class]] ? release[@"tag_name"] : nil;
    NSString *page = [release[@"html_url"] isKindOfClass:[NSString class]] ? release[@"html_url"] : nil;
    if (!tag || !page) {
        NSLog(@"Update check: unexpected response %ld", (long)response.statusCode);
        if (userInitiated) {
            [self showMessage:NSLocalizedString(@"Couldn't check for updates", nil)
                  informative:[NSString stringWithFormat:NSLocalizedString(@"GitHub returned an unexpected response (HTTP %ld).", nil), (long)response.statusCode]];
        }
        return;
    }
    [self recordCheck];

    NSString *latest = [MMUpdateChecker normalizedVersion:tag];
    NSString *current = [NSBundle mainBundle].infoDictionary[@"CFBundleShortVersionString"];
    if (![MMUpdateChecker isVersion:latest newerThan:current]) {
        if (userInitiated) {
            [self showUpToDate];
        }
        return;
    }
    NSString *skipped = [[NSUserDefaults standardUserDefaults] stringForKey:kSkippedVersionKey];
    if (!userInitiated && [skipped isEqualToString:latest]) {
        return;
    }
    [self offerUpdateTo:latest currentVersion:current releasePage:[NSURL URLWithString:page]];
}

- (void)recordCheck
{
    [[NSUserDefaults standardUserDefaults] setObject:[NSDate date] forKey:kLastCheckDateKey];
}

#pragma mark Versions

+ (NSString *)normalizedVersion:(NSString *)tag
{
    NSString *version = [tag stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if ([version hasPrefix:@"v"] || [version hasPrefix:@"V"]) {
        version = [version substringFromIndex:1];
    }
    return version;
}

+ (NSArray<NSNumber *> *)componentsOfVersion:(NSString *)version
{
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *piece in [[self normalizedVersion:version] componentsSeparatedByString:@"."]) {
        // "3-beta" counts as 3; releases/latest never returns prereleases anyway.
        [parts addObject:@([piece integerValue])];
    }
    return parts;
}

+ (BOOL)isVersion:(NSString *)candidate newerThan:(NSString *)current
{
    NSArray<NSNumber *> *a = [self componentsOfVersion:candidate];
    NSArray<NSNumber *> *b = [self componentsOfVersion:current];
    NSUInteger count = MAX(a.count, b.count);
    for (NSUInteger i = 0; i < count; i++) {
        NSInteger x = i < a.count ? a[i].integerValue : 0;
        NSInteger y = i < b.count ? b[i].integerValue : 0;
        if (x != y) {
            return x > y;
        }
    }
    return NO;
}

#pragma mark UI

- (void)showUpToDate
{
    NSString *current = [NSBundle mainBundle].infoDictionary[@"CFBundleShortVersionString"];
    [self showMessage:NSLocalizedString(@"MenuMeters is up to date", nil)
          informative:[NSString stringWithFormat:NSLocalizedString(@"Version %@ is the newest release.", nil), current]];
}

- (void)showMessage:(NSString *)message informative:(NSString *)informative
{
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = message;
    alert.informativeText = informative;
    [NSApp activate];
    [alert runModal];
}

- (void)offerUpdateTo:(NSString *)latest currentVersion:(NSString *)current releasePage:(NSURL *)page
{
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = [NSString stringWithFormat:NSLocalizedString(@"MenuMeters %@ is available", nil), latest];
    alert.informativeText = [NSString stringWithFormat:NSLocalizedString(@"You have version %@. Open the release page to download the new version, then replace the copy in your Applications folder.", nil), current];
    [alert addButtonWithTitle:NSLocalizedString(@"Open Release Page", nil)];
    [alert addButtonWithTitle:NSLocalizedString(@"Later", nil)];
    [alert addButtonWithTitle:NSLocalizedString(@"Skip This Version", nil)];
    [NSApp activate];
    NSModalResponse response = [alert runModal];
    if (response == NSAlertFirstButtonReturn) {
        [[NSWorkspace sharedWorkspace] openURL:page];
    } else if (response == NSAlertThirdButtonReturn) {
        [[NSUserDefaults standardUserDefaults] setObject:latest forKey:kSkippedVersionKey];
    }
}

@end
