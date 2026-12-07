//
//  MenuMeterCPUStats.m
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

#import "MenuMeterCPUStats.h"
#import <IOKit/pwr_mgt/IOPM.h>
#import "TemperatureReader.h"
#import "MenuMeterDefaults.h"
#include <TargetConditionals.h>

@implementation MenuMeterCPULoad
@end

///////////////////////////////////////////////////////////////
//
//	Private methods
//
///////////////////////////////////////////////////////////////

@interface MenuMeterCPUStats (PrivateMethods)
- (NSString *)cpuPrettyName;
@end


///////////////////////////////////////////////////////////////
//
//	Localized strings
//
///////////////////////////////////////////////////////////////

#define kProcessorNameFormat				@"%u %@ @ %@"
#define kTaskThreadFormat					@"%d tasks, %d threads"
#define kLoadAverageFormat					@"%@, %@, %@"
#define kNoInfoErrorMessage					@"No info available"
#define kHyperThreadsPerCoreFormat			@" (%@ hyperthreads per core)"
#define kPhysicalCoresFormat				@"%@%@ physical cores"
#define kCoreTypesFormat					@"%@ performance and %@ efficiency cores"

///////////////////////////////////////////////////////////////
//
//	init/dealloc
//
///////////////////////////////////////////////////////////////

@implementation MenuMeterCPUStats
uint32_t cpuCount;
uint32_t coreCount;
uint32_t packageCount;

- (id)init {

	// Allow super to init
	self = [super init];
	if (!self) {
		return nil;
	}

	// Gather the pretty name
	cpuName = [self cpuPrettyName];
	if (!cpuName) {
		return nil;
	}

	// Set up a NumberFormatter for localization. This is based on code contributed by Mike Fischer
	// (mike.fischer at fi-works.de) for use in MenuMeters.
	// We have to do this early so we can use the resulting format on the GHz processor string
	NSNumberFormatter *tempFormatter = [[NSNumberFormatter alloc] init];
	[tempFormatter setLocalizesFormat:YES];
	[tempFormatter setFormat:@"0.00"];
	twoDigitFloatFormatter = [tempFormatter copy];
	if (!twoDigitFloatFormatter) {
		return nil;
	}

	// Gather the cpu count

    size_t sysctlLength = sizeof(cpuCount);
    int mib[2] = { CTL_HW, HW_NCPU };
	if (sysctl(mib, 2, &cpuCount, &sysctlLength, NULL, 0)) {
		return nil;
	}

    size_t size=sizeof(coreCount);
    if(sysctlbyname("hw.physicalcpu", &coreCount, &size, NULL, 0)){
        coreCount=cpuCount;
    }

    size=sizeof(packageCount);
    if(sysctlbyname("hw.packages", &packageCount, &size, NULL, 0)){
        packageCount=1;
    }

    [self detectCoreTypes];

    
	// Set up our mach host and default processor set for later calls
	machHost = mach_host_self();
	processor_set_default(machHost, &processorSet);

	// Build the storage for the prior ticks and store the first block of data
	natural_t processorCount;
	processor_cpu_load_info_t processorTickInfo;
	mach_msg_type_number_t processorInfoCount;
	kern_return_t err = host_processor_info(machHost, PROCESSOR_CPU_LOAD_INFO, &processorCount,
											(processor_info_array_t *)&processorTickInfo, &processorInfoCount);
	if (err != KERN_SUCCESS) {
		return nil;
	}
	priorCPUTicks = (processor_cpu_load_info_t) malloc(processorCount * sizeof(struct processor_cpu_load_info));
	for (natural_t i = 0; i < processorCount; i++) {
		for (natural_t j = 0; j < CPU_STATE_MAX; j++) {
			priorCPUTicks[i].cpu_ticks[j] = processorTickInfo[i].cpu_ticks[j];
		}
	}
	vm_deallocate(mach_task_self(), (vm_address_t)processorTickInfo, (vm_size_t)(processorInfoCount * sizeof(natural_t)));

	// Send on back
	return self;

} // init

- (void)dealloc {

	if (priorCPUTicks) free(priorCPUTicks);

} // dealloc

///////////////////////////////////////////////////////////////
//
//	CPU info
//
///////////////////////////////////////////////////////////////

- (NSString *)cpuName {

	return cpuName;

} // cpuName

- (uint32_t)numberOfCPUs {
	return cpuCount;
} // numberOfCPUs

- (uint32_t)numberOfCores {
    return coreCount;
} 

// Which logical CPUs are efficiency cores. The device tree's cpu nodes say so
// directly ("cluster-type" E or P, keyed by "logical-cpu-id"). If that isn't
// readable, fall back to the hw.perflevel counts, with the efficiency cores
// numbered first as on every Apple Silicon chip so far.
- (void)detectCoreTypes {

	efficiencyCoreFlags = @[];
	performanceCoreCount = 0;
	efficiencyCoreCount = 0;

	NSMutableArray<NSNumber *> *flags = [NSMutableArray array];
	for (uint32_t i = 0; i < cpuCount; i++) [flags addObject:@NO];
	BOOL foundAll = NO;
	io_registry_entry_t cpus = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/cpus");
	if (cpus) {
		io_iterator_t children = 0;
		if (IORegistryEntryGetChildIterator(cpus, kIODeviceTreePlane, &children) == KERN_SUCCESS) {
			uint32_t seen = 0;
			io_registry_entry_t cpu;
			while ((cpu = IOIteratorNext(children))) {
				id cpuID = CFBridgingRelease(IORegistryEntryCreateCFProperty(cpu, CFSTR("logical-cpu-id"), kCFAllocatorDefault, 0));
				id type = CFBridgingRelease(IORegistryEntryCreateCFProperty(cpu, CFSTR("cluster-type"), kCFAllocatorDefault, 0));
				if ([cpuID isKindOfClass:[NSNumber class]] && [type isKindOfClass:[NSData class]] && [(NSData *)type length] > 0) {
					uint32_t index = [cpuID unsignedIntValue];
					if (index < cpuCount) {
						flags[index] = @(((const char *)[(NSData *)type bytes])[0] == 'E');
						seen++;
					}
				}
				IOObjectRelease(cpu);
			}
			IOObjectRelease(children);
			foundAll = (seen == cpuCount);
		}
		IOObjectRelease(cpus);
	}
	if (!foundAll) {
		int levels = 0, efficiency = 0;
		size_t size = sizeof(levels);
		if (sysctlbyname("hw.nperflevels", &levels, &size, NULL, 0) || (levels != 2)) return;
		size = sizeof(efficiency);
		if (sysctlbyname("hw.perflevel1.logicalcpu", &efficiency, &size, NULL, 0)) return;
		if ((efficiency <= 0) || ((uint32_t)efficiency >= cpuCount)) return;
		for (uint32_t i = 0; i < cpuCount; i++) flags[i] = @(i < (uint32_t)efficiency);
	}
	for (NSNumber *isEfficiency in flags) {
		if (isEfficiency.boolValue) efficiencyCoreCount++; else performanceCoreCount++;
	}
	if (performanceCoreCount && efficiencyCoreCount) {
		efficiencyCoreFlags = flags;
	} else {
		performanceCoreCount = efficiencyCoreCount = 0;
	}

} // detectCoreTypes

- (BOOL)hasCoreTypes {
	return [efficiencyCoreFlags count] > 0;
} // hasCoreTypes

- (uint32_t)performanceCoreCount {
	return performanceCoreCount;
} // performanceCoreCount

- (uint32_t)efficiencyCoreCount {
	return efficiencyCoreCount;
} // efficiencyCoreCount

-(NSString*)packages{
    if(packageCount==1){
        return @"";
    }else{
        return [NSString stringWithFormat:@"%@x ",@(packageCount)];
    }
}
- (NSString *)processorDescription {
	return [NSString stringWithFormat:@"%@%@", [self packages], [self cpuName]];
} // processorDescription
- (NSString *)coreDescription {
    if ([self hasCoreTypes]) {
        return [NSString stringWithFormat:[localizedStrings objectForKey:kCoreTypesFormat],
                @(performanceCoreCount), @(efficiencyCoreCount)];
    }
    NSString*hyperinfo=@"";
    if(cpuCount!=coreCount){
        hyperinfo=[NSString stringWithFormat:[localizedStrings objectForKey:kHyperThreadsPerCoreFormat],@(cpuCount/coreCount)];
    }
    return [NSString stringWithFormat:@"%@%@", [NSString stringWithFormat:[localizedStrings objectForKey:kPhysicalCoresFormat],[self packages],@(coreCount/packageCount)],hyperinfo];
} // coreDescription

///////////////////////////////////////////////////////////////
//
//	Load info
//
///////////////////////////////////////////////////////////////

- (NSString *)currentProcessorTasks {

	struct processor_set_load_info loadInfo;
	mach_msg_type_number_t count = PROCESSOR_SET_LOAD_INFO_COUNT;
	kern_return_t err = processor_set_statistics(processorSet, PROCESSOR_SET_LOAD_INFO,
												 (processor_set_info_t)&loadInfo, &count);
    
	if (err != KERN_SUCCESS) {
		return [localizedStrings objectForKey:kNoInfoErrorMessage];
	} else {
		return [NSString stringWithFormat:[localizedStrings objectForKey:kTaskThreadFormat],
					loadInfo.task_count, loadInfo.thread_count];
	}

} // currentProcessorTasks

- (NSString *)loadAverage {

	// Fetch using getloadavg() to better match top, from Michael Nordmeyer (http://goodyworks.com)
	double loads[3] = { 0, 0, 0 };
	if (getloadavg(loads, 3) != 3) {
		return [localizedStrings objectForKey:kNoInfoErrorMessage];
	} else {
		return [NSString stringWithFormat:[localizedStrings objectForKey:kLoadAverageFormat],
					[twoDigitFloatFormatter stringForObjectValue:[NSNumber numberWithFloat:(float)loads[0]]],
					[twoDigitFloatFormatter stringForObjectValue:[NSNumber numberWithFloat:(float)loads[1]]],
					[twoDigitFloatFormatter stringForObjectValue:[NSNumber numberWithFloat:(float)loads[2]]]];
	}

} // loadAverage

- (NSArray *)currentLoadBySorting: (BOOL)sorted {

	// Read the current ticks
	natural_t processorCount;
	processor_cpu_load_info_t processorTickInfo;
	mach_msg_type_number_t processorInfoCount;
	kern_return_t err = host_processor_info(machHost, PROCESSOR_CPU_LOAD_INFO, &processorCount,
											(processor_info_array_t *)&processorTickInfo, &processorInfoCount);
	if (err != KERN_SUCCESS) return nil;

	// We have valid info so build return array
	NSMutableArray *loadInfo = [NSMutableArray array];
	for (natural_t i = 0; i < processorCount; i++) {

		// Calc load types and totals, with guards against 32-bit overflow
		// (values are natural_t)
		uint64_t system = 0, user = 0, idle = 0, total = 0;

		// cpu_ticks are 32-bit natural_t counters. Subtracting in that width gives the
		// right delta even when a counter has wrapped since the last sample.
		// Nice is counted as user (Radar 5644966: Apple says this is intentional).
		system = (natural_t)(processorTickInfo[i].cpu_ticks[CPU_STATE_SYSTEM] - priorCPUTicks[i].cpu_ticks[CPU_STATE_SYSTEM]);
		user = (natural_t)(processorTickInfo[i].cpu_ticks[CPU_STATE_USER] - priorCPUTicks[i].cpu_ticks[CPU_STATE_USER]);
		user += (natural_t)(processorTickInfo[i].cpu_ticks[CPU_STATE_NICE] - priorCPUTicks[i].cpu_ticks[CPU_STATE_NICE]);
		idle = (natural_t)(processorTickInfo[i].cpu_ticks[CPU_STATE_IDLE] - priorCPUTicks[i].cpu_ticks[CPU_STATE_IDLE]);
		total = system + user + idle;

		float normalize = (total < 1) ? 1 : (1.0 / total);
		
		MenuMeterCPULoad *load = [[MenuMeterCPULoad alloc] init];
		load.system = system * normalize;
		load.user = user * normalize;
		[loadInfo addObject:load];
	}

	// Copy the new data into previous
	for (natural_t i = 0; i < processorCount; i++) {
		for (natural_t j = 0; j < CPU_STATE_MAX; j++) {
			priorCPUTicks[i].cpu_ticks[j] = processorTickInfo[i].cpu_ticks[j];
		}
	}

	// Dealloc
	vm_deallocate(mach_task_self(), (vm_address_t)processorTickInfo, (vm_size_t)(processorInfoCount * sizeof(natural_t)));

	// Send the gathered data back, sorted if asked
	return sorted ? [self loadSortedByUsage:loadInfo] : loadInfo;

} // currentLoad

- (NSArray *)loadSortedByUsage:(NSArray *)load {

	// Stable sort, highest total load first
	return [load sortedArrayWithOptions:NSSortStable
						usingComparator:^NSComparisonResult(MenuMeterCPULoad *a, MenuMeterCPULoad *b) {
		double sumA = a.system + a.user, sumB = b.system + b.user;
		if (sumA > sumB) return NSOrderedAscending;
		if (sumA < sumB) return NSOrderedDescending;
		return NSOrderedSame;
	}];

} // loadSortedByUsage

- (NSArray<MenuMeterCPULoad *> *)loadByCoreType:(NSArray *)load {

	if (![self hasCoreTypes] || ([load count] != [efficiencyCoreFlags count])) return nil;
	MenuMeterCPULoad *performance = [[MenuMeterCPULoad alloc] init];
	MenuMeterCPULoad *efficiency = [[MenuMeterCPULoad alloc] init];
	for (NSUInteger i = 0; i < [load count]; i++) {
		MenuMeterCPULoad *cpuLoad = load[i];
		MenuMeterCPULoad *group = efficiencyCoreFlags[i].boolValue ? efficiency : performance;
		group.system += cpuLoad.system;
		group.user += cpuLoad.user;
	}
	performance.system /= performanceCoreCount;
	performance.user /= performanceCoreCount;
	efficiency.system /= efficiencyCoreCount;
	efficiency.user /= efficiencyCoreCount;
	return @[performance, efficiency];

} // loadByCoreType

- (float_t)cpuProximityTemperature {
    NSString*sensor=[[MenuMeterDefaults sharedMenuMeterDefaults] cpuTemperatureSensor];
    if([sensor isEqualToString:kCPUTemperatureSensorDefault]){
        sensor=[TemperatureReader defaultSensor];
    }
    return [TemperatureReader temperatureOfSensorWithName:sensor];
} // cpuProximityTemperature

///////////////////////////////////////////////////////////////
//
//	Utility
//
///////////////////////////////////////////////////////////////

- (NSString *)cpuPrettyName {
    // "Apple M1 Max", etc.
    char cpumodel[128];
    size_t size = sizeof(cpumodel);
    if (!sysctlbyname("machdep.cpu.brand_string", cpumodel, &size, NULL, 0)) {
        NSString*s=[NSString stringWithUTF8String:cpumodel];
        if (s.length) {
            return s;
        }
    }
    return @"Apple Silicon";
} // cpuPrettyName

@end
