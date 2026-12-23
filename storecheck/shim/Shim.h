#import <Foundation/Foundation.h>
#import <HealthKit/HealthKit.h>
#import <React/RCTBridgeModule.h>

NS_ASSUME_NONNULL_BEGIN

// HealthKit and react-native-health raise Objective-C exceptions, which Swift cannot catch. Both calls
// answer with the exception's text, or nil when nothing was raised. An exception raised later, on one of
// HealthKit's own queues, cannot be caught by anybody and ends the app.

/// Calls the exported method `name:callback:`, as React Native would.
NSString *_Nullable SCCall(id module, NSString *name, id argument, RCTResponseSenderBlock callback);

/// Asks for permission. HealthKit raises when a type in `share` may not be written by an app.
NSString *_Nullable SCAsk(HKHealthStore *store,
                          NSSet<HKSampleType *> *share,
                          NSSet<HKObjectType *> *read,
                          void (^completion)(BOOL finished, NSError *_Nullable error));

NS_ASSUME_NONNULL_END
