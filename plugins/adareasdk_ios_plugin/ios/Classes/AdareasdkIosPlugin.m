#import "AdareasdkIosPlugin.h"
#import <AppTrackingTransparency/AppTrackingTransparency.h>
#import <AdSupport/AdSupport.h>
#import "AdareaTool.h"
@interface AdareasdkIosPlugin()<FlutterStreamHandler>
@property(nonatomic, retain) FlutterMethodChannel *channel;
@property (nonatomic, weak) NSObject<FlutterPluginRegistrar> *registrar;
@property (nonatomic, strong) AdAreaFeedViewLoad *feedLoad;
@end
@implementation AdareasdkIosPlugin
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
    //建立通讯频道  频道名必须与flutter保持一致
    FlutterMethodChannel* channel = [FlutterMethodChannel
                                     methodChannelWithName:@"com.adareasdk.channel"
                                     binaryMessenger:[registrar messenger]];
    //建立事件通讯频道   频道名必须与flutter保持一致
    FlutterEventChannel *eventChannel = [FlutterEventChannel eventChannelWithName:@"com.adareasdk/event" binaryMessenger:[registrar messenger]];
    
    AdareasdkIosPlugin* instance = [[AdareasdkIosPlugin alloc] init];
    instance.registrar = registrar;
    [registrar addMethodCallDelegate:instance channel:channel];
    [eventChannel setStreamHandler:instance];
    
    //bannerview注册
    AdAreaNativeViewFactory* factory =
    [[AdAreaNativeViewFactory alloc] initWithViewName:kAdAreaSDK_BannerViewId withMessenger:registrar.messenger withPlugin:instance];
    [registrar registerViewFactory:factory withId:kAdAreaSDK_BannerViewId];
    //信息流view注册
    AdAreaNativeViewFactory*feedFactory = [[AdAreaNativeViewFactory alloc] initWithViewName:kAdAreaSDK_FeedViewId withMessenger:registrar.messenger withPlugin:instance];
    [registrar registerViewFactory:feedFactory withId:kAdAreaSDK_FeedViewId];
    
}

//建立方法通讯
- (void)handleMethodCall:(FlutterMethodCall*)call result:(FlutterResult)result {
    [AdareaTool defaultInstance].controller = [AdareaTool findCurrentShowingViewController];//传入广告显示根控制器
  if ([@"adInit" isEqualToString:call.method]) {
      // 初始化
      // 在主线程中发送事件
          dispatch_async(dispatch_get_main_queue(), ^{
              [self adInit:call result:result];
          });
      
  } else if (([call.method isEqualToString:@"showSplashAd"])) {
      //开屏广告
      [self showSplashAd:call result:result];
  } else if (([call.method isEqualToString:@"showRewardVideoAd"])) {
      // 激励广告
      [self showRewardVideoAd:call result:result];
  } else if (([call.method isEqualToString:@"showInterstitialAd"])) {
      //插屏广告
      [self showInterstitialAd:call result:result];
  } else if ([call.method isEqualToString:@"showFullScreenAd"]) {
      // 全屏广告
      [self showFullScreenAd:call result:result];
  } else if ([call.method isEqualToString:@"loadFeedAd"]) {
      // 加载信息流广告
      [self loadFeedAd:call result:result];
  }else if ([call.method isEqualToString:@"clearFeedAd"]) {
      // 清理信息流广告
      [self clearFeedAd:call result:result];
  } else {
    result(FlutterMethodNotImplemented);
  }
}
#pragma mark - 初始化
- (void)adInit:(FlutterMethodCall *)call result:(FlutterResult)result {
    NSString *appId = [call.arguments valueForKey:@"appId"];//获取appid
    __weak typeof(self) weakSelf = self;
    [[AdAreaSDKConfig defaultInstance] startSDKWithAppid:appId startWithCompletionHandler:^(BOOL isSuccessful) {
        NSMutableDictionary *dic = [[NSMutableDictionary alloc] init];
        if (isSuccessful) {
            if (@available(iOS 14, *)) {//  iOS14开始必须进行授权
                [ATTrackingManager requestTrackingAuthorizationWithCompletionHandler:^(ATTrackingManagerAuthorizationStatus status) {
                    // status 是否授权
                    if(status == ATTrackingManagerAuthorizationStatusAuthorized){

                    }
                    //具体授权判断请自行操作
                    [dic setObject:@"授权成功" forKey:@"authorization"];
                    [weakSelf callbackWithEvent:@"adInit" otherDic:dic error:nil];
                }];
            }
            else {
                [dic setObject:@"授权成功" forKey:@"authorization"];
                [weakSelf callbackWithEvent:@"adInit" otherDic:dic error:nil];
            }
        }
        else {
            [dic setObject:@"授权失败" forKey:@"authorization"];
            [weakSelf callbackWithEvent:@"adInit" otherDic:dic error:nil];
        }
    }];
}
#pragma mark - 开屏
- (void)showSplashAd:(FlutterMethodCall *)call result:(FlutterResult)result {
    dispatch_async(dispatch_get_main_queue(), ^{
        __weak typeof(self) weakSelf = self;
        [[AdareaTool defaultInstance] showSplashAd:call withCallBack:^(NSString *msg,NSDictionary *dic, NSString *error) {
            [weakSelf callbackWithEvent:msg otherDic:dic error:error];
        }];
    });
}

#pragma mark - 激励
- (void)showRewardVideoAd:(FlutterMethodCall *)call result:(FlutterResult)result {
    dispatch_async(dispatch_get_main_queue(), ^{
        __weak typeof(self) weakSelf = self;
        [[AdareaTool defaultInstance] showRewardedAd:call withCallBack:^(NSString *msg,NSDictionary *dic, NSString *error) {
            [weakSelf callbackWithEvent:msg otherDic:dic error:error];
        }];
    });
}

#pragma mark - 插屏
- (void)showInterstitialAd:(FlutterMethodCall *)call result:(FlutterResult)result {
    dispatch_async(dispatch_get_main_queue(), ^{
        __weak typeof(self) weakSelf = self;
        [[AdareaTool defaultInstance] showInterstitialAd:call withCallBack:^(NSString *msg,NSDictionary *dic, NSString *error) {
            [weakSelf callbackWithEvent:msg otherDic:dic error:error];
        }];
    });
}

#pragma mark - 全屏
- (void)showFullScreenAd:(FlutterMethodCall *)call result:(FlutterResult)result {
    dispatch_async(dispatch_get_main_queue(), ^{
        __weak typeof(self) weakSelf = self;
        [[AdareaTool defaultInstance] showFullScreenAd:call withCallBack:^(NSString *msg,NSDictionary *dic, NSString *error) {
            [weakSelf callbackWithEvent:msg otherDic:dic error:error];
        }];
    });
}


#pragma mark - 加载信息流
- (void)loadFeedAd:(FlutterMethodCall *)call result:(FlutterResult)result {
    //    dispatch_async(dispatch_get_main_queue(), ^{
    //        __weak typeof(self) weakSelf = self;
    //        self.feedLoad = [[JLCLFeedViewLoad alloc] init];
    //        [self.feedLoad loadFeedAdList:call result:result eventSink:self.eventSink];
    //    });
    self.feedLoad = [[AdAreaFeedViewLoad alloc] init];
    [self.feedLoad loadFeedAdList:call result:result eventSink:self.eventSink];
    
}

#pragma mark - 清除信息流
- (void)clearFeedAd:(FlutterMethodCall *)call result:(FlutterResult)result {
    NSArray *list= call.arguments[@"list"];
    for (NSNumber *ad in list) {
        [AdAreaFeedAdManager.share removeAd:ad];
    }
}

//iOS向flutter发送消息
#pragma mark - FlutterStreamHandler
- (FlutterError* _Nullable)onListenWithArguments:(id _Nullable)arguments
                                       eventSink:(FlutterEventSink)eventSink{
    self.eventSink = eventSink;
    return nil;
}

- (FlutterError* _Nullable)onCancelWithArguments:(id _Nullable)arguments {
    return nil;
}


/**向flutter发送消息*/
-(void)callbackWithEvent:(NSString *)event otherDic:(NSDictionary *)otherDic error:(NSString *)error{
    if (self.eventSink) {
        NSMutableDictionary *result = [NSMutableDictionary dictionary];
        
        [result setObject:event.length > 0 ?event :@"unknown" forKey:@"event"];
        if (otherDic) {
            [result addEntriesFromDictionary:otherDic];
        }
        if (error) {
            [result setObject:error forKey:@"error"];
        }
        // 确保在主线程调用 eventSink
                dispatch_async(dispatch_get_main_queue(), ^{
                    self.eventSink(result);
                });
    }
}

@end
