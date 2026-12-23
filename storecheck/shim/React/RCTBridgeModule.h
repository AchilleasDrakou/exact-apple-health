// The parts of React Native's header that react-native-health uses. Written for this check; the real
// one is not copied. The macros declare the same Objective-C methods and leave out the registration
// with JavaScript.

#import <Foundation/Foundation.h>

@class RCTBridge;

/// The arguments are one array: the error or NSNull first, then the answer.
typedef void (^RCTResponseSenderBlock)(NSArray *response);

@interface RCTBridge : NSObject
@end

@interface RCTCallableJSModules : NSObject
- (void)setBridge:(RCTBridge *)bridge;
@end

@protocol RCTBridgeModule <NSObject>
+ (NSString *)moduleName;
@optional
+ (BOOL)requiresMainQueueSetup;
@end

#define RCT_EXPORT_MODULE(js_name) \
  +(NSString *)moduleName          \
  {                                \
    return @ #js_name;             \
  }

#define RCT_EXPORT_METHOD(method) -(void)method
