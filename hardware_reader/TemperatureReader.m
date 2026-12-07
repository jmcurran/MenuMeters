//
//  TemperatureReader.m
//  MenuMeters
//
//  Created by Yuji on 1/31/21.
//

#import "TemperatureReader.h"
#if TARGET_CPU_X86_64
#import "smc_reader.h"
#elif TARGET_CPU_ARM64
#import "applesilicon_hardware_reader.h"
#endif

#if TARGET_CPU_X86_64
// Keep one SMC connection open for the life of the app instead of opening and
// closing it on every reading. It is reset after a failed read and reopened on
// the next one.
static BOOL smcIsOpen = NO;
static BOOL EnsureSMCOpen(void)
{
    if (!smcIsOpen) {
        smcIsOpen = (SMCOpen() == kIOReturnSuccess);
    }
    return smcIsOpen;
}
static void ResetSMC(void)
{
    if (smcIsOpen) {
        SMCClose();
        smcIsOpen = NO;
    }
}
#endif

@implementation TemperatureReader
+(NSArray*)sensorNames
{
    static dispatch_once_t once;
    static NSArray*sensorNames;
    dispatch_once(&once, ^{
#if TARGET_CPU_X86_64
    if (EnsureSMCOpen()) {
        UInt32 count;
        NSMutableArray*a=[NSMutableArray array];
        SMCReadKeysCount(&count);
        for(int i=0;i<count;i++){
            SMCKeyValue val;
            SMCReadKeyAtIndex(i, &val);
            SMCCode key=val.key;
            char s[5]={key.code[3],key.code[2],key.code[1],key.code[0],0};
            NSString*name=[NSString stringWithUTF8String:s];
            if([name hasPrefix:@"T"]&&val.info.dataType.type ==SMC_DATATYPE_SP78.type){
                [a addObject:name];
            }
        }
        sensorNames=a;
    }else{
        sensorNames=nil;
    }
#elif TARGET_CPU_ARM64
    sensorNames=[AppleSiliconTemperatureSensorNames() sortedArrayUsingSelector:@selector(compare:)];
#endif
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
    NSString* candidate=
#if TARGET_CPU_X86_64
    @"TC0P";
#elif TARGET_CPU_ARM64
    @"SOC MTR Temp Sensor0";
#endif
    if([[self sensorNames] count]==0)
        return candidate;
    if([[self sensorNames] containsObject:candidate])
        return candidate;
#if TARGET_CPU_X86_64
    NSArray*preferredPrefixes=@[@"TC"];
#elif TARGET_CPU_ARM64
    // M1 has "SOC MTR Temp Sensor0" (the candidate above). Later chips, including
    // M1 Pro/Max, expose die temperatures as "PMU tdie<n>". Without this the
    // alphabetical fallback picked "NAND CH0 temp", the SSD.
    NSArray*preferredPrefixes=@[@"PMU tdie", @"PMU"];
#endif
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
#if TARGET_CPU_X86_64
    static NSMutableDictionary*dict=nil;
    if(!dict){
        dict=[NSMutableDictionary dictionary];
        NSDictionary*rawDict=SMCHumanReadableDescriptions();
        for(NSString*key in [self sensorNames]){
            NSString*s=rawDict[key];
            if(s){
                s=[s stringByReplacingOccurrencesOfString:@"(DegC)" withString:@""];
                s=[s stringByReplacingOccurrencesOfString:[NSString stringWithFormat:@"(%@)",key] withString:@""];
                dict[key]=[NSString stringWithFormat:@"%@: %@",key,s];
            }else{
                dict[key]=key;
            }
        }
    }
    return dict[name];
#elif TARGET_CPU_ARM64
    return name;
#endif
}
+(float)temperatureOfSensorWithName:(NSString*)name
{
#if TARGET_CPU_X86_64
    float_t celsius = -273.15F;
    if (EnsureSMCOpen()) {
        SMCKeyValue value;
        if (kIOReturnSuccess == SMCReadKey(toSMCCode([name UTF8String]), &value)) {
            celsius = SP78_TO_CELSIUS(value.bytes);
        } else {
            ResetSMC();
        }
    }
    return celsius;
#elif TARGET_CPU_ARM64
	return AppleSiliconTemperatureForName(name);
#endif
}
@end


