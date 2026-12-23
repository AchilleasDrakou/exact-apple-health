// See RCTBridgeModule.h.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif

NSDictionary<NSString *, id> *RCTMakeError(NSString *message, id toStringify, NSDictionary<NSString *, id> *extraData);
NSDictionary<NSString *, id> *RCTJSErrorFromNSError(NSError *error);

#ifdef __cplusplus
}
#endif
