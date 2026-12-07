//
//  MenuMeterCPUStats.m
//
// 	Reader object for CPU information and load
//
//	Copyright (c) 2002-2014 Alex Harper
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
	// Go through an archive/unarchive cycle to work around a bug on pre-10.2.2 systems
	// see http://cocoa.mamasam.com/COCOADEV/2001/12/2/21029.php
	twoDigitFloatFormatter = [NSUnarchiver unarchiveObjectWithData:[NSArchiver archivedDataWithRootObject:tempFormatter]];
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

    // Sort the load if necessary
    if (sorted == YES) {
        NSMutableArray *sorted = [NSMutableArray array];
        processorCount=(natural_t)[loadInfo count];
        for (natural_t i = 0; i < processorCount; i++) {
            float maxSum = 0.0f;
            natural_t maxIndex = 0;
            for (natural_t j = 0; j < (processorCount - i); j++) {
                MenuMeterCPULoad *load = [loadInfo objectAtIndex: j];
                float sum = load.system + load.user;
                if (sum > maxSum) {
                    maxSum = sum;
                    maxIndex = j;
                }
            }
            [sorted addObject: [loadInfo objectAtIndex: maxIndex]];
            [loadInfo removeObjectAtIndex: maxIndex];
        }
        loadInfo = sorted;
    }

	// Dealloc
	vm_deallocate(mach_task_self(), (vm_address_t)processorTickInfo, (vm_size_t)(processorInfoCount * sizeof(natural_t)));

	// Send the gathered data back
	return loadInfo;

} // currentLoad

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
