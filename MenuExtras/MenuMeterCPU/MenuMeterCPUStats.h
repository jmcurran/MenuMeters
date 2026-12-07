//
//  MenuMeterCPUStats.h
//
// 	Reader object for CPU information and load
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

#import <Cocoa/Cocoa.h>
#import <sys/types.h>
#import <sys/sysctl.h>
#import <mach-o/arch.h>
#import <mach/mach.h>
#import <mach/mach_error.h>
#import <IOKit/IOKitLib.h>
#import "MenuMeterCPU.h"
#import "LocalizedStrings.h"

@interface MenuMeterCPULoad : NSObject
@property(nonatomic) double system;
@property(nonatomic) double user;
@end

@interface MenuMeterCPUStats : NSObject {

	// CPU name
	NSString							*cpuName;
	// Mach host
	host_name_port_t 					machHost;
	// Default processor set
	processor_set_name_port_t			processorSet;
	// Previous processor tick data
	processor_cpu_load_info_t 			priorCPUTicks;
	// Localized float display
	NSNumberFormatter					*twoDigitFloatFormatter;
	// Per logical CPU: YES for an efficiency core. Empty if the core types are unknown.
	NSArray<NSNumber *>					*efficiencyCoreFlags;
	uint32_t							performanceCoreCount, efficiencyCoreCount;

} // MenuMeterCPUStats

// CPU info
- (NSString *)cpuName;
- (uint32_t)numberOfCPUs;
- (uint32_t)numberOfCores;
- (NSString *)processorDescription;
- (NSString *)coreDescription;
// Whether the CPU has both performance and efficiency cores, and which is which
- (BOOL)hasCoreTypes;
- (uint32_t)performanceCoreCount;
- (uint32_t)efficiencyCoreCount;

// Load info
- (NSString *)currentProcessorTasks;
- (NSString *)loadAverage;
- (NSArray *)currentLoadBySorting:(BOOL)sorted;
// The same per-CPU load, highest first
- (NSArray *)loadSortedByUsage:(NSArray *)load;
// Average load of the performance cores and of the efficiency cores, in that
// order, from an unsorted per-CPU load array. nil without core types.
- (NSArray<MenuMeterCPULoad *> *)loadByCoreType:(NSArray *)load;
- (float_t)cpuProximityTemperature;

@end
