//
//  MenuMeterCPUExtra.h
//
//	Menu Extra implementation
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
#import "MenuMeters.h"
#import "MenuMeterDefaults.h"
#import "MenuMeterCPU.h"
#import "MenuMeterCPUStats.h"
#import "MenuMeterCPUTopProcesses.h"
#import "MenuMeterUptime.h"
#import "MenuMeterWorkarounds.h"


@interface MenuMeterCPUExtra : NSMenuExtra {

	// Menu Extra necessities
	NSMenu 							*extraMenu;
	// Prefs object
	MenuMeterDefaults				*ourPrefs;
	// Info gatherers
	MenuMeterCPUStats				*cpuInfo;
    MenuMeterCPUTopProcesses        *cpuTopProcesses;
	MenuMeterUptime					*uptimeInfo;
	// Prerendered percentage text displays and their calculated width
	float							percentWidth;
	// Historical data samples
	NSMutableArray					*loadHistory;
	// Cached colors and theme support
	NSColor							*userColor,
									*systemColor,
									*fgMenuThemeColor,
                                    *temperatureColor;
	// Latest temperature reading, taken once per timer tick (not while drawing)
	float_t							currentTemperature;
	// Latest average load of the performance and efficiency cores (nil if unknown)
	NSArray							*coreTypeLoad;
	// Whether loadHistory holds per-type averages rather than per-CPU loads
	BOOL							historyIsByCoreType;
	NSNumberFormatter				*percentFormatter;

} // MenuMeterCPUExtra

@end
