#import <Flutter/Flutter.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <AdAreaSDK/AdAreaSDK.h>
#import "AdareasdkIosPlugin.h"
#define kAdAreaSDK_BannerViewId @"AdArea-ads-banner"
#define kAdAreaSDK_FeedViewId @"AdArea-ads-feed"
typedef void(^CompletionBlock)(NSString *msg,NSString *error);
typedef void(^CompletionWithMsgDicBlock)(NSString *msg,NSDictionary*dic,NSString *error);
@interface AdareaTool : NSObject
// 广告管理
@property (nonatomic, strong) AdAreaAdOperations *adOperations;
// 信息回调
@property (nonatomic, copy) CompletionBlock msgCallBackBlock;
// 信息回调  附加额外信息
@property (nonatomic, copy) CompletionWithMsgDicBlock msgDicCallBackBlock;
// rootViewController
@property (nonatomic, strong)UIViewController *controller;
/// 
+ (instancetype)defaultInstance;
/// 开屏广告
/// - Parameter callBack: 消息回调
- (void)showSplashAd:(FlutterMethodCall *)call withCallBack:(CompletionWithMsgDicBlock)callBack;
/// 激励广告
/// - Parameter callBack: 消息回调
- (void)showRewardedAd:(FlutterMethodCall *)call withCallBack:(CompletionWithMsgDicBlock)callBack;
/// 插屏广告
/// - Parameter callBack: 消息回调
- (void)showInterstitialAd:(FlutterMethodCall *)call withCallBack:(CompletionWithMsgDicBlock)callBack;
/// 全屏广告
/// - Parameter callBack: 消息回调
- (void)showFullScreenAd:(FlutterMethodCall *)call withCallBack:(CompletionWithMsgDicBlock)callBack;
+ (UIViewController *)findCurrentShowingViewController;
@end

#pragma  mark -AdAreaNativeViewFactory
@interface AdAreaNativeViewFactory : NSObject <FlutterPlatformViewFactory>
@property (strong,nonatomic) NSObject<FlutterBinaryMessenger> *messenger;
@property (strong,nonatomic) AdareasdkIosPlugin *plugin;
@property (strong,nonatomic) NSString *viewName;
- (instancetype)initWithViewName:(NSString*)viewName
                   withMessenger:(NSObject<FlutterBinaryMessenger>*)messenger
                      withPlugin:(AdareasdkIosPlugin*) plugin;
@end
#pragma  mark -banner
@interface AdAreaBannerView : NSObject <FlutterPlatformView>

- (instancetype)initWithFrame:(CGRect)frame
               viewIdentifier:(int64_t)viewId
                    arguments:(id _Nullable)args
              binaryMessenger:(NSObject<FlutterBinaryMessenger>*)messenger
                       plugin:(AdareasdkIosPlugin*) plugin;

- (UIView*)view;
@end

#pragma  mark -信息流

@interface AdAreaFeedView : NSObject<FlutterPlatformView>
@property (strong,nonatomic,nullable) AdareasdkIosPlugin *plugin;
@property int64_t viewId;
- (nonnull instancetype) initWithFrame:(CGRect)frame
                        viewIdentifier:(int64_t)viewId
                             arguments:(id _Nullable)args
                       binaryMessenger:(NSObject<FlutterBinaryMessenger>* _Nullable)messenger
                                plugin:(AdareasdkIosPlugin* _Nullable) plugin;
- (nonnull UIView*) view;
@end

@interface AdAreaFeedViewLoad : NSObject
@property (strong,nonatomic,nonnull) FlutterResult result;
// 加载信息流广告列表
-(void) loadFeedAdList:(nonnull FlutterMethodCall *)call result:(nonnull FlutterResult) result eventSink:(nonnull FlutterEventSink )events;
@end


// 信息流广告管理
@interface AdAreaFeedAdManager : NSObject
// 单利类方法
+ (instancetype) share;
// 加入到缓存中
- (void) putAd:(NSNumber *) key value:(id) value;
// 从缓存中获取
- (id) getAd:(NSNumber *) key;
// 从缓存中删除
- (void) removeAd:(NSNumber *) key;
@end
