//
//  MenuMeterMemStats.m
//
// 	Reader object for VM info
//
//	Copyright (c) 2002-2014 Alex Harper
//
//	Changed 2026-12-07 in the jmcurran/MenuMeters fork (MenuMeters 3);
//	see the repository's git history for the changes.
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

#import "MenuMeterMemStats.h"
#include <sys/sysctl.h>
#include <sys/syscall.h>

///////////////////////////////////////////////////////////////
//
//	Private methods and constants
//
///////////////////////////////////////////////////////////////

// Default strings for swap file login
#define kDefaultSwapPath		@"/private/var/vm/"
#define kDefaultSwapPrefix		@"swapfile"

@interface MenuMeterMemStats (PrivateMethods)
- (void)initializeSwapPath;
@end

@implementation MenuMeterMemStats

///////////////////////////////////////////////////////////////
//
//	init/dealloc
//
///////////////////////////////////////////////////////////////

- (id)init {
	self = [super init];
	if (!self) {
		return nil;
	}

	// Build the Mach host reference
	selfHost = mach_host_self();
	if (!selfHost) {
		return nil;
	}

	// Paging indicator patch contributed by Bernhard Baehr.
	// Initialize lastpageins and lastpageouts
	[self memStats];

	return self;

} // init

 // dealloc


///////////////////////////////////////////////////////////////
//
//	 Mem usage info
//
///////////////////////////////////////////////////////////////

- (NSDictionary *)memStats {
	// Get the data using the 64-bit API.
	vm_statistics64_data_t vmStats64;
	bzero(&vmStats64, sizeof(vm_statistics64_data_t));
	// HOST_VM_INFO64_COUNT
	mach_msg_type_number_t vmCount = (mach_msg_type_number_t)(sizeof(vm_statistics64_data_t)/sizeof(integer_t));
	if (host_statistics64(selfHost, HOST_VM_INFO64, (host_info64_t)&vmStats64, &vmCount) != KERN_SUCCESS) {
		return nil;
	}

	// Deltas, no concern about wraparound.
	uint64_t deltaPageIn = 0, deltaPageOut = 0;
	if (vmStats64.pageins >= lastPageIn) {
		deltaPageIn = vmStats64.pageins - lastPageIn;
	} else {
		deltaPageIn = vmStats64.pageins;
	}
	if (vmStats64.pageouts >= lastPageOut) {
		deltaPageOut = vmStats64.pageouts - lastPageOut;
	} else {
		deltaPageOut = vmStats64.pageouts;
	}
	// Update history
	lastPageIn = vmStats64.pageins;
	lastPageOut = vmStats64.pageouts;

	// Memory page statistics
	uint64_t active = vmStats64.active_count * vm_page_size;
	uint64_t inactive = vmStats64.inactive_count * vm_page_size;
	uint64_t wired = vmStats64.wire_count * vm_page_size;
	uint64_t free = vmStats64.free_count * vm_page_size;
	uint64_t compressed = vmStats64.compressor_page_count * vm_page_size;
	uint64_t uncompressed = vmStats64.total_uncompressed_pages_in_compressor * vm_page_size;

	// Update total
	totalRAM = active + inactive + wired + free + compressed;

  int memory_pressure_level = 0;
  size_t length = sizeof(int);
  
  sysctlbyname("kern.memorystatus_vm_pressure_level", &memory_pressure_level, &length, nil, 0);

    int memory_pressure=[self memPressure];
  
	return [NSDictionary dictionaryWithObjectsAndKeys:
				[NSNumber numberWithDouble:(double)totalRAM / 1048576], @"totalmb",
				// See discussion in 32 bit code for historical difference between free/used.
				// By that standard compressed pages are probably active (OS compressing
				// rather than purging).
				[NSNumber numberWithDouble:(double)(free + inactive) / 1048576], @"freemb",
				[NSNumber numberWithDouble:(double)(active + wired  + compressed) / 1048576], @"usedmb",
				[NSNumber numberWithDouble:(double)active / 1048576], @"activemb",
				[NSNumber numberWithDouble:(double)inactive / 1048576], @"inactivemb",
				[NSNumber numberWithDouble:(double)wired / 1048576], @"wiremb",
				[NSNumber numberWithDouble:(double)free / 1048576], @"freepagemb",
				[NSNumber numberWithDouble:(double)compressed / 1048576], @"compressedmb",
				[NSNumber numberWithDouble:(double)uncompressed / 1048576], @"uncompressedmb",
				[NSNumber numberWithUnsignedLongLong:vmStats64.hits], @"hits",
				[NSNumber numberWithUnsignedLongLong:vmStats64.lookups], @"lookups",
				[NSNumber numberWithUnsignedLongLong:vmStats64.pageins], @"pageins",
				[NSNumber numberWithUnsignedLongLong:vmStats64.pageouts], @"pageouts",
				[NSNumber numberWithUnsignedLongLong:vmStats64.faults], @"faults",
				[NSNumber numberWithUnsignedLongLong:vmStats64.cow_faults], @"cowfaults",
				[NSNumber numberWithUnsignedLongLong:vmStats64.purges], @"purges",
				[NSNumber numberWithUnsignedLongLong:vmStats64.purgeable_count], @"purgeable_count",
				[NSNumber numberWithUnsignedLongLong:vmStats64.speculative_count], @"speculative_count",
				[NSNumber numberWithUnsignedLongLong:vmStats64.decompressions], @"decompressions",
				[NSNumber numberWithUnsignedLongLong:vmStats64.compressions], @"compressions",
				[NSNumber numberWithUnsignedLongLong:deltaPageIn], @"deltapageins",
				[NSNumber numberWithUnsignedLongLong:deltaPageOut], @"deltapageouts",
        [NSNumber numberWithInt:memory_pressure], @"mempress",
                [NSNumber numberWithInt:memory_pressure_level], @"mempresslevel",
				nil];
} // memStats

- (NSDictionary *)swapStats {

	// Set up the swap path if its not already. We used to do this in the init,
	// but that occassionally crashed on load. So now we defer as much as possible
	if (!swapPath) {
		[self initializeSwapPath];
		if (!swapPath) return nil;
	}

	// Does the path exist? How many files?
	uint32_t swapCount = 0;
	uint64_t swapSize = 0;
	BOOL isDir = NO;
	NSFileManager *fm = [NSFileManager defaultManager];
	if ([fm fileExistsAtPath:swapPath isDirectory:&isDir] && isDir) {
		// Iterate the directory looking for swaps
		NSDirectoryEnumerator *dirEnum = [fm enumeratorAtPath:swapPath];
		NSString *currentFile = nil;
		while ((currentFile = [dirEnum nextObject])) {
			NSString *currentFileFullPath = [swapPath stringByAppendingPathComponent:currentFile];
			if ([currentFile hasPrefix:swapPrefix] &&
					[fm fileExistsAtPath:currentFileFullPath isDirectory:&isDir] &&
					!isDir) {
				swapCount++;
				swapSize += [[[fm attributesOfItemAtPath:currentFileFullPath
										  error:nil]
								objectForKey:NSFileSize] unsignedLongLongValue];
			}
		}
	}

	if (swapCount > peakSwapFiles) {
		peakSwapFiles = swapCount;
	}

	// Swap usage and encryption, based on patch from Michael Nordmeyer (http://goodyworks.com)
	BOOL encrypted = NO;
	uint64_t swapUsed = 0;
	int	swapMIB[] = { CTL_VM, VM_SWAPUSAGE };
	struct xsw_usage swapUsage;
	size_t swapUsageSize = sizeof(swapUsage);
	memset(&swapUsage, 0, sizeof(swapUsage));
	if (sysctl(swapMIB, 2, &swapUsage, &swapUsageSize, NULL, 0) == 0) {
		encrypted = swapUsage.xsu_encrypted ? YES : NO;
		swapUsed = swapUsage.xsu_used;
	}

	return [NSDictionary dictionaryWithObjectsAndKeys:
				swapPath, @"swappath",
				[NSNumber numberWithUnsignedInt:swapCount], @"swapcount",
				[NSNumber numberWithUnsignedInt:peakSwapFiles], @"swapcountpeak",
				[NSNumber numberWithUnsignedLongLong:swapSize / 1048576], @"swapsizemb",
				[NSNumber numberWithUnsignedLongLong:swapUsed / 1048576], @"swapusedmb",
				[NSNumber numberWithBool:encrypted], @"swapencrypted",
				nil];

} // swapStats

///////////////////////////////////////////////////////////////
//
//	Private methods
//
///////////////////////////////////////////////////////////////

- (void)initializeSwapPath {
    // and now we provide a modern code to get the info via sysctl.
    // Apparently there are still people who changes the swap file path... see
    // https://github.com/yujitach/MenuMeters/issues/164
    char swapfileprefix[1024];
    size_t size = sizeof(swapfileprefix);
    if (!sysctlbyname("vm.swapfileprefix", swapfileprefix, &size, NULL, 0)){
        NSString*x=[NSString stringWithUTF8String:swapfileprefix];
        swapPrefix=[x lastPathComponent];
        swapPath=[[x stringByDeletingLastPathComponent] stringByAppendingString:@"/"];
    }else{
		swapPath = kDefaultSwapPath;
		swapPrefix = kDefaultSwapPrefix;
    }

} // initializeSwapPath

- (int)memPressure
{
    // "System-wide memory free percentage", as reported by memory_pressure(1).
    // The same value memorystatus_get_level() returned, without the deprecated syscall().
    int level=0;
    size_t size=sizeof(level);
    if(sysctlbyname("kern.memorystatus_level", &level, &size, NULL, 0)!=0){
        NSLog(@"kern.memorystatus_level failed: %s",strerror(errno));
        return 0;
    }
    return level;
}
@end
