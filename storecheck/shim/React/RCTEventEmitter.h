// See RCTBridgeModule.h.

#import "RCTBridgeModule.h"

@interface RCTEventEmitter : NSObject <RCTBridgeModule>

@property (nonatomic, weak) RCTBridge *bridge;
@property (nonatomic, strong) RCTCallableJSModules *callableJSModules;

- (NSArray<NSString *> *)supportedEvents;
- (void)sendEventWithName:(NSString *)name body:(id)body;
- (void)startObserving;
- (void)stopObserving;

@end
