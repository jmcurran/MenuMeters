//
//  MenuMeterCPUTopProcesses.mm
//
// 	Reader object for top CPU hogging process list
//
//  Copyright (c) 2018 Hofi
//
//  Changed 2026-12-07 in the jmcurran/MenuMeters fork (MenuMeters 3);
//  see the repository's git history for the changes.
//
// 	This file is part of MenuMeters.
//
// 	MenuMeters is free software; you can redistribute it and/or modify
// 	it under the terms of the GNU General Public License version 2 as
//  published by the Free Software Foundation.
//
// 	MenuMeters is distributed in the hope that it will be useful,
// 	but WITHOUT ANY WARRANTY; without even the implied warranty of
// 	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// 	GNU General Public License for more details.
//
// 	You should have received a copy of the GNU General Public License
// 	along with MenuMeters; if not, write to the Free Software
// 	Foundation, Inc., 59 Temple Place, Suite 330, Boston, MA  02111-1307  USA
//

#import "MenuMeterCPUTopProcesses.h"
#import "MenuMeterCPU.h"


///////////////////////////////////////////////////////////////
//
//    Process info item key strings
//
///////////////////////////////////////////////////////////////

NSString* const kProcessListItemPIDKey           = @"processID";
NSString* const kProcessListItemProcessNameKey   = @"processName";
NSString* const kProcessListItemProcessPathKey   = @"processPath";
NSString* const kProcessListItemUserIDKey        = @"userID";
NSString* const kProcessListItemUserNameKey      = @"userName";
NSString* const kProcessListItemCPUKey           = @"cpuPercent";

///////////////////////////////////////////////////////////////
//
//    Private categories
//
///////////////////////////////////////////////////////////////


///////////////////////////////////////////////////////////////
//
//	init/dealloc
//
///////////////////////////////////////////////////////////////

@implementation MenuMeterCPUTopProcesses
{
    NSArray*processes;
    NSTask*task;
    NSPipe*pipe;
    NSMutableData*buffer;
    int parseState; //0 is before the first PID, COMMAND ... ; 1 is just after it saw PID, ...
    NSMutableArray*tempArray;
}
    
-(instancetype)init
{
    self=[super init];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(taskOutput:)
                                                 name:NSFileHandleReadCompletionNotification
                                               object:nil];
    return self;
}
-(void)taskOutput:(NSNotification*)n
{
    NSFileHandle*fh=[n object];
    if(![[pipe fileHandleForReading] isEqualTo: fh]){
        return;
    }
    NSData*d=[n userInfo][@"NSFileHandleNotificationDataItem"];
    if([d length]){
        // Accumulate raw bytes and decode only whole lines: a read can end in the
        // middle of a multi-byte UTF-8 character, which would not decode.
        [buffer appendData:d];
        NSData*newline=[NSData dataWithBytes:"\n" length:1];
        NSRange r;
        while((r=[buffer rangeOfData:newline options:0 range:NSMakeRange(0, buffer.length)]).location!=NSNotFound){
            NSData*lineData=[buffer subdataWithRange:NSMakeRange(0, r.location)];
            [buffer replaceBytesInRange:NSMakeRange(0, r.location+1) withBytes:NULL length:0];
            NSString*x=[[NSString alloc] initWithData:lineData encoding:NSUTF8StringEncoding];
            if(!x){
                // Not valid UTF-8 even as a whole line; Latin-1 always decodes.
                x=[[NSString alloc] initWithData:lineData encoding:NSISOLatin1StringEncoding];
            }
            [self dealWithLine:x];
        }
        [fh readInBackgroundAndNotifyForModes:@[NSRunLoopCommonModes]];
    }
}
    
- (void)startUpdateProcessList {
    parseState=0;
    buffer=[NSMutableData data];
    task = [NSTask new];
    task.launchPath = @"/usr/bin/top";
    task.arguments =[[NSString stringWithFormat:@"-s 1 -l 0 -stats pid,cpu,uid,user,command -o cpu -n %@",  @(kCPUrocessCountMax)] componentsSeparatedByString:@" "];
    
    pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    [[pipe fileHandleForReading] readInBackgroundAndNotifyForModes:@[NSRunLoopCommonModes]];
    [task launch];
} // startUpdateProcessList
    
- (void)stopUpdateProcessList {
    [task terminate];
    task=nil;
    buffer=nil;
} // stopUpdateProcessList
    
- (NSArray *)runningProcessesByCPUUsage:(NSUInteger)maxItem
{
    return [processes subarrayWithRange:NSMakeRange(0,MIN(maxItem,processes.count))];
}
-(void)dealWithLine:(NSString*)s
{
    if(parseState==0){
        if([s hasPrefix:@"PID"]){
            parseState=1;
            tempArray=[NSMutableArray array];
        }
        return;
    }
    if([s hasPrefix:@"Processes:"]){
        parseState=0;
        // one sample completed
        processes=tempArray;
        return;
    }
    
    NSArray*a=[s componentsSeparatedByString:@" "];
    NSMutableArray*x=[NSMutableArray array];
    for(NSString*i in a){
        if(![i isEqualToString:@""]){
            [x addObject:i];
        }
    }
    // Expect pid, cpu, uid, user and at least one word of command.
    if(x.count<5){
        return;
    }
    NSArray*commandName=[x subarrayWithRange:NSMakeRange(4,x.count-4)];
    NSDictionary* entry = @{ kProcessListItemPIDKey:x[0],
                             kProcessListItemCPUKey:x[1],
                             kProcessListItemUserIDKey:x[2],
                             kProcessListItemUserNameKey:x[3],
                             kProcessListItemProcessNameKey:[self normalizedCommand:[commandName componentsJoinedByString:@" "]]
                             };
    [tempArray addObject:entry];
}




- (NSString *)normalizedCommand:(NSString *)name
{
    NSString* result = name;
    
    // remove leading/trailing whitespaces
    result = [result stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    
    // remove login shell prefixes
    for (int i = 0; i < 2; ++i) {
        if (name.length > 0) {
            result = [result stringByReplacingOccurrencesOfString:@"-" withString:@"" options:0 range:NSMakeRange(0, 1)];
        }
    }
    
    // continue other clean up here
    
    return result;
    
} // normalizedCommand:

    
@end
