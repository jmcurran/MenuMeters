//
//  applesilicon_hardware_reader.m
//  MenuMeters
//
//  Created by Yuji on 1/25/21.
//
//  Changed 2026-12-07 in the jmcurran/MenuMeters fork (MenuMeters 3);
//  see the repository's git history for the changes.
//
//  Changed 2026-10-27 by Joe Moreno: initEventSystem declared with (void),
//  so the project builds with Xcode 27, and freedomtan's notice restored
//  below.
//

#import <Foundation/Foundation.h>
#import "applesilicon_hardware_reader.h"

// This code is based on https://github.com/fermion-star/apple_sensors/blob/master/temp_sensor.m
// which was in turn based on https://github.com/freedomtan/sensors/blob/master/sensors/sensors.m
// whose detail can be found in https://www2.slideshare.net/kstan2/exploring-thermal-related-stuff-in-idevices-using-opensource-tool
// freedomtan's code is under the BSD 3-Clause License, which temp_sensor.m
// carried as "the original code's license":
//
// BSD 3-Clause License
//
// Copyright (c) 2016-2018, "freedom" Koan-Sin Tan
// All rights reserved.
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are met:
//
// * Redistributions of source code must retain the above copyright notice, this
//   list of conditions and the following disclaimer.
//
// * Redistributions in binary form must reproduce the above copyright notice,
//   this list of conditions and the following disclaimer in the documentation
//   and/or other materials provided with the distribution.
//
// * Neither the name of the copyright holder nor the names of its
//   contributors may be used to endorse or promote products derived from
//   this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
// AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
// IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
// DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE
// FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
// DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR
// SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER
// CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY,
// OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.


#include <IOKit/hidsystem/IOHIDEventSystemClient.h>

// Declarations from other IOKit source code

typedef struct __IOHIDEvent *IOHIDEventRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
#ifdef __LP64__
typedef double IOHIDFloat;
#else
typedef float IOHIDFloat;
#endif

IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef allocator);
int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef client, CFDictionaryRef match);
int IOHIDEventSystemClientSetMatchingMultiple(IOHIDEventSystemClientRef client, CFArrayRef match);
IOHIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef, int64_t , int32_t, int64_t);
CFTypeRef _Nullable IOHIDServiceClientCopyProperty(IOHIDServiceClientRef service, CFStringRef key);
IOHIDFloat IOHIDEventGetFloatValue(IOHIDEventRef event, int32_t field);

//extern uint64_t my_mhz(void);
//extern void mybat(void);
    //  Primary Usage Page:
    //    kHIDPage_AppleVendor                        = 0xff00,
    //    kHIDPage_AppleVendorTemperatureSensor       = 0xff05,
    //    kHIDPage_AppleVendorPowerSensor             = 0xff08,
    //
    //  Primary Usage:
    //    kHIDUsage_AppleVendor_TemperatureSensor     = 0x0005,
    //    kHIDUsage_AppleVendorPowerSensor_Current    = 0x0002,
    //    kHIDUsage_AppleVendorPowerSensor_Voltage    = 0x0003,
    // See IOHIDFamily/AppleHIDUsageTables.h for more information
    // https://opensource.apple.com/source/IOHIDFamily/IOHIDFamily-701.60.2/IOHIDFamily/AppleHIDUsageTables.h.auto.html


#define IOHIDEventFieldBase(type)   (type << 16)
#define kIOHIDEventTypeTemperature  15
#define kIOHIDEventTypePower        25

static dispatch_once_t once=0;
static IOHIDEventSystemClientRef eventSystem;

static void initEventSystem(void){
    dispatch_once(&once,^{
        eventSystem = IOHIDEventSystemClientCreate(kCFAllocatorDefault); // in CFBase.h = NULL
    });
}

// Sensor name -> IOHIDServiceClientRef. Looking the services up means changing
// the client's matching and copying every service, so do it once and reuse the
// result. It is rebuilt if a cached service stops returning readings.
static NSDictionary<NSString*,id>*sensorServices=nil;

static NSDictionary<NSString*,id>*LoadSensorServices(void)
{
    initEventSystem();
    NSDictionary*thermalSensors=@{@"PrimaryUsagePage":@(0xff00),@"PrimaryUsage":@(5)};
    IOHIDEventSystemClientSetMatching(eventSystem, (__bridge CFDictionaryRef)thermalSensors);
    NSArray*services=CFBridgingRelease(IOHIDEventSystemClientCopyServices(eventSystem));
    NSMutableDictionary*result=[NSMutableDictionary dictionary];
    for (id scx in services) {
        IOHIDServiceClientRef sc = (__bridge IOHIDServiceClientRef)scx;
        NSString*name=CFBridgingRelease(IOHIDServiceClientCopyProperty(sc, CFSTR("Product")));
        // Several services can share a name; keep the first, as the old
        // per-reading lookup did.
        if (name && !result[name]) {
            result[name]=scx;
        }
    }
    return result;
}

NSArray*AppleSiliconTemperatureSensorNames(void)
{
    sensorServices=LoadSensorServices();
    return [sensorServices allKeys];
}

static BOOL ReadTemperature(id service, float*temp)
{
    if (!service) {
        return NO;
    }
    IOHIDEventRef event = IOHIDServiceClientCopyEvent((__bridge IOHIDServiceClientRef)service, kIOHIDEventTypeTemperature, 0, 0);
    if (!event) {
        return NO;
    }
    *temp = IOHIDEventGetFloatValue(event, IOHIDEventFieldBase(kIOHIDEventTypeTemperature));
    CFRelease(event);
    return YES;
}

float AppleSiliconTemperatureForName(NSString *productName) {
    float temp=-273.15F;
    if (!sensorServices) {
        sensorServices=LoadSensorServices();
    }
    if (!ReadTemperature(sensorServices[productName], &temp)) {
        // The service may have gone away (sleep/wake, sensor reset): rebuild once.
        sensorServices=LoadSensorServices();
        ReadTemperature(sensorServices[productName], &temp);
    }
    return temp;
}
