#import "Shim.h"

#import <React/RCTEventEmitter.h>
#import <React/RCTUtils.h>
#import <objc/message.h>

@implementation RCTBridge
@end

@implementation RCTCallableJSModules
- (void)setBridge:(RCTBridge *)bridge {
}
@end

@implementation RCTEventEmitter

+ (NSString *)moduleName {
  return @"";
}

- (NSArray<NSString *> *)supportedEvents {
  return @[];
}

- (void)sendEventWithName:(NSString *)name body:(id)body {
}

- (void)startObserving {
}

- (void)stopObserving {
}

@end

NSDictionary<NSString *, id> *RCTMakeError(NSString *message, id toStringify, NSDictionary<NSString *, id> *extraData) {
  NSString *text = toStringify ? [NSString stringWithFormat:@"%@%@", message, toStringify] : message;
  NSMutableDictionary<NSString *, id> *error = [@{@"message" : text ?: @""} mutableCopy];
  if (extraData) {
    [error addEntriesFromDictionary:extraData];
  }
  return error;
}

NSDictionary<NSString *, id> *RCTJSErrorFromNSError(NSError *error) {
  return @{
    @"message" : error.localizedDescription ?: @"Unknown error from a native module",
    @"domain" : error.domain ?: @"",
    @"code" : @(error.code),
  };
}

static NSString *Text(NSException *exception) {
  return [NSString stringWithFormat:@"%@: %@", exception.name, exception.reason ?: @""];
}

NSString *SCCall(id module, NSString *name, id argument, RCTResponseSenderBlock callback) {
  SEL selector = NSSelectorFromString([name stringByAppendingString:@":callback:"]);
  if (![module respondsToSelector:selector]) {
    return [@"no such method: " stringByAppendingString:name];
  }
  @try {
    ((void (*)(id, SEL, id, RCTResponseSenderBlock))objc_msgSend)(module, selector, argument, callback);
    return nil;
  } @catch (NSException *exception) {
    return Text(exception);
  }
}

NSString *SCAsk(HKHealthStore *store,
                NSSet<HKSampleType *> *share,
                NSSet<HKObjectType *> *read,
                void (^completion)(BOOL finished, NSError *error)) {
  @try {
    [store requestAuthorizationToShareTypes:share readTypes:read completion:completion];
    return nil;
  } @catch (NSException *exception) {
    return Text(exception);
  }
}
