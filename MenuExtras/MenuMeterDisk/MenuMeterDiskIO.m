//
//  MenuMeterDiskIO.m
//
// 	Reader object for disk IO statistics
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

#import "MenuMeterDiskIO.h"
#import <mach/mach_port.h>


///////////////////////////////////////////////////////////////
//
//	Private methods and constants
//
///////////////////////////////////////////////////////////////

@interface MenuMeterDiskIO (PrivateMethods)
-(void)blockDeviceChanged:(io_iterator_t)iterator;
@end

///////////////////////////////////////////////////////////////
//
//	IOKit notification callbacks
//
///////////////////////////////////////////////////////////////

static void BlockDeviceChanged(void *ref, io_iterator_t iterator) {

	if (ref) [(__bridge MenuMeterDiskIO *)ref blockDeviceChanged:iterator];

} // BlockDeviceChanged


///////////////////////////////////////////////////////////////
//
//	init/dealloc
//
///////////////////////////////////////////////////////////////

@implementation MenuMeterDiskIO

- (id)init {

	self = [super init];
	if (!self) {
		return nil;
	}

	// Connect to IOKit and setup our notification source
	masterPort = kIOMainPortDefault;
	notifyPort = IONotificationPortCreate(masterPort);
	if (!notifyPort) {
		return nil;
	}
	notifyRunSource = IONotificationPortGetRunLoopSource(notifyPort);
	if (!notifyRunSource) {
		return nil;
	}
	CFRunLoopAddSource(CFRunLoopGetCurrent(), notifyRunSource, kCFRunLoopDefaultMode);

	// Install notifications for block storage devices
	kern_return_t err = IOServiceAddMatchingNotification(notifyPort,  kIOPublishNotification,
										   IOServiceMatching(kIOBlockStorageDriverClass),
										   BlockDeviceChanged, (__bridge void *)(self), &blockDevicePublishedIterator);
	if (err != KERN_SUCCESS) {
		return nil;
	}
	err = IOServiceAddMatchingNotification(notifyPort, kIOTerminatedNotification,
										   IOServiceMatching(kIOBlockStorageDriverClass),
										   BlockDeviceChanged, (__bridge void *)(self), &blockDeviceTerminatedIterator);
	if (err != KERN_SUCCESS) {
		return nil;
	}

	// Pump both iterators
	BlockDeviceChanged((__bridge void *)(self), blockDevicePublishedIterator);
	BlockDeviceChanged((__bridge void *)(self), blockDeviceTerminatedIterator);

	// Seed our data
	[self diskIOActivity];

	return self;

} // init

- (void)dealloc {

	if (blockDeviceIterator) IOObjectRelease(blockDeviceIterator);
	if (blockDevicePublishedIterator) IOObjectRelease(blockDevicePublishedIterator);
	if (blockDeviceTerminatedIterator) IOObjectRelease(blockDeviceTerminatedIterator);
	if (notifyRunSource) {
		CFRunLoopRemoveSource(CFRunLoopGetCurrent(), notifyRunSource, kCFRunLoopDefaultMode);
	}
	if (notifyPort) IONotificationPortDestroy(notifyPort);

} // dealloc

///////////////////////////////////////////////////////////////
//
//	Disk activity
//
///////////////////////////////////////////////////////////////

- (DiskIOActivityType)diskIOActivity {

	// Check that the iterator is still good, if not get a new one
	if (!blockDeviceIterator) {
		kern_return_t err = IOServiceGetMatchingServices(masterPort,
														 IOServiceMatching(kIOBlockStorageDriverClass),
														 &blockDeviceIterator);
		if (err != KERN_SUCCESS) {
			return kDiskActivityIdle;  // Best we can do
		}
	}

	// Iterate the device list from IOKit and figure out if we're reading
	// or writing
	io_registry_entry_t driveEntry = MACH_PORT_NULL;
	uint64_t totalRead = 0, totalWrite = 0;
	uint64_t deltaRead = 0, deltaWrite = 0;
	NSMutableDictionary<NSNumber *, NSArray<NSNumber *> *> *deviceBytes = [NSMutableDictionary dictionary];
	while ((driveEntry = IOIteratorNext(blockDeviceIterator))) {

 		// Get the statistics for this drive
		NSDictionary* statistics = CFBridgingRelease(IORegistryEntryCreateCFProperty(driveEntry,
																	 CFSTR(kIOBlockStorageDriverStatisticsKey),
																	 kCFAllocatorDefault,
																	 kNilOptions));
		// If we got the statistics block for this device then we can add it to our totals
		if (statistics) {
			// Get total bytes read
			NSNumber *statNumber = (NSNumber *)[statistics objectForKey:
													(NSString *)CFSTR(kIOBlockStorageDriverStatisticsBytesReadKey)];
			if (statNumber) {
				totalRead += [statNumber unsignedLongLongValue];
			}
			// Bytes written
			statNumber = (NSNumber *)[statistics objectForKey:
													(NSString *)CFSTR(kIOBlockStorageDriverStatisticsBytesWrittenKey)];
			if (statNumber) {
				totalWrite += [statNumber unsignedLongLongValue];
			}
			// Per-device counts for throughput
			uint64_t entryID = 0;
			if (IORegistryEntryGetRegistryEntryID(driveEntry, &entryID) == KERN_SUCCESS) {
				uint64_t deviceRead = [[statistics objectForKey:(NSString *)CFSTR(kIOBlockStorageDriverStatisticsBytesReadKey)] unsignedLongLongValue];
				uint64_t deviceWrite = [[statistics objectForKey:(NSString *)CFSTR(kIOBlockStorageDriverStatisticsBytesWrittenKey)] unsignedLongLongValue];
				NSNumber *key = @(entryID);
				deviceBytes[key] = @[@(deviceRead), @(deviceWrite)];
				NSArray<NSNumber *> *previous = previousDeviceBytes[key];
				if (previous) {
					uint64_t previousRead = previous[0].unsignedLongLongValue;
					uint64_t previousWrite = previous[1].unsignedLongLongValue;
					// Counters only go backwards if the driver reset them
					if (deviceRead >= previousRead) deltaRead += deviceRead - previousRead;
					if (deviceWrite >= previousWrite) deltaWrite += deviceWrite - previousWrite;
				}
			}
		} // end of statistics read

		// Release the drive
		if (driveEntry) {
			IOObjectRelease(driveEntry);
		}

	} // end of IOKit drive iteration

	// Reset our drive list
	IOIteratorReset(blockDeviceIterator);

	// Once we have totals all we care is if they changed. Calculating actualy
	// delta isn't important, since unmounts and overflows will change the
	// values. We're basically assuming that unmount == read/write, but
	// close enough.
	DiskIOActivityType activity = kDiskActivityIdle;
	if ((totalRead != previousTotalRead) && (totalWrite != previousTotalWrite)) {
		activity = kDiskActivityReadWrite;
	} else if (totalRead != previousTotalRead) {
		activity = kDiskActivityRead;
	} else if (totalWrite != previousTotalWrite) {
		activity = kDiskActivityWrite;
	}
	previousTotalRead = totalRead;
	previousTotalWrite = totalWrite;

	// Throughput, smoothed with a one-second time constant so the menu bar
	// text is readable at short update intervals
	NSTimeInterval now = [NSProcessInfo processInfo].systemUptime;
	NSTimeInterval elapsed = now - previousSampleTime;
	if (previousDeviceBytes && (elapsed > 0)) {
		double alpha = 1.0 - exp(-elapsed / 1.0);
		_readBytesPerSecond += alpha * (((double)deltaRead / elapsed) - _readBytesPerSecond);
		_writeBytesPerSecond += alpha * (((double)deltaWrite / elapsed) - _writeBytesPerSecond);
	}
	previousDeviceBytes = deviceBytes;
	previousSampleTime = now;

	return activity;

} // diskIOActivity

///////////////////////////////////////////////////////////////
//
//	Device state changes
//
///////////////////////////////////////////////////////////////

-(void)blockDeviceChanged:(io_iterator_t)iterator {

	// Remove the current drive iterator, forcing its recreation later
	if (blockDeviceIterator) IOObjectRelease(blockDeviceIterator);
	blockDeviceIterator = MACH_PORT_NULL;

	// Drain the iterator
	io_service_t someDevice = IOIteratorNext(iterator);
	while (someDevice) {
		IOObjectRelease(someDevice);
		someDevice = IOIteratorNext(iterator);
	}

} // _blockDeviceChanged:

@end
