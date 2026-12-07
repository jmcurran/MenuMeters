//
//  TemperatureReader.m
//  MenuMeters
//
//  Created by Yuji on 1/31/21.
//
//  Changed 2026-12-07 in the jmcurran/MenuMeters fork (MenuMeters 3);
//  see the repository's git history for the changes.
//

#import "TemperatureReader.h"
#import "applesilicon_hardware_reader.h"


@implementation TemperatureReader
+(NSArray*)sensorNames
{
    static dispatch_once_t once;
    static NSArray*sensorNames;
    dispatch_once(&once, ^{
        sensorNames=[AppleSiliconTemperatureSensorNames() sortedArrayUsingSelector:@selector(compare:)];
    });
    return sensorNames;
}
+(NSString*)defaultSensor
{
    static NSString*foo=nil;
    if(!foo){
        foo=[self defaultSensorRealWork];
    }
    return foo;
}
+(NSString*)defaultSensorRealWork
{
    NSString* candidate=@"SOC MTR Temp Sensor0";
    if([[self sensorNames] count]==0)
        return candidate;
    if([[self sensorNames] containsObject:candidate])
        return candidate;
    // M1 has "SOC MTR Temp Sensor0" (the candidate above). Later chips, including
    // M1 Pro/Max, expose die temperatures as "PMU tdie<n>". Without this the
    // alphabetical fallback picked "NAND CH0 temp", the SSD.
    NSArray*preferredPrefixes=@[@"PMU tdie", @"PMU"];
    for(NSString*prefix in preferredPrefixes){
        for(NSString*sensor in [self sensorNames]){
            if([sensor hasPrefix:prefix])
                return sensor;
        }
    }
    return [self sensorNames][0];
}
+(NSString*)displayNameForSensor:(NSString*)name
{
    return name;
}
+(float)temperatureOfSensorWithName:(NSString*)name
{
	return AppleSiliconTemperatureForName(name);
}
@end


