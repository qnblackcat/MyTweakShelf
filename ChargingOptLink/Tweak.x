#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>

// BatteryHealthUIController gives both the "Charging Optimization" group header
// and the row that pushes BatteryHealthUIChargingController the identifier
// "CHARGING_TITLE". specifierForID: finds the header first, which has no detail
// controller, so the deep link
//   prefs:root=BATTERY_USAGE&path=BATTERY_HEALTH/CHARGING_TITLE
// stops at Battery Health & Charging. Return the row instead.

@interface BatteryHealthUIController : PSListController
- (PSSpecifier *)chargingOptionsSpecifier;
@end

%hook PSListController

- (PSSpecifier *)specifierForID:(NSString *)identifier {
    if ([identifier isEqualToString:@"CHARGING_TITLE"]
        && [self isKindOfClass:%c(BatteryHealthUIController)]) {
        PSSpecifier *row = [(BatteryHealthUIController *)self chargingOptionsSpecifier];
        if (row) return row;
    }
    return %orig;
}

%end
