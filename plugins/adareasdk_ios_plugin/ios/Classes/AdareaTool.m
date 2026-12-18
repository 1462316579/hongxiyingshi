#import "AdareaTool.h"
#import <AVFoundation/AVFoundation.h>
#import <BUAdSDK/BUAdSDK.h>
#import <GDTMobSDK/GDTSDKConfig.h>
#import <GDTMobSDK/GDTUnifiedBannerView.h>
#import <GDTMobSDK/GDTNativeExpressAd.h>
#import <GDTMobSDK/GDTNativeExpressAdView.h>
@interface AdareaTool()<AdAreaSplashAdDelegate,AdAreaRewardVideoAdDelegate,AdAreaInterActionAdDelegate>
@property (nonatomic, strong) FlutterEngine *flutterEngine;
@end
@implementation AdareaTool
+(instancetype)defaultInstance{
    static AdareaTool *sharedHelper = nil;
    static dispatch_once_t predicate;
    dispatch_once(&predicate, ^{
        sharedHelper = [[AdareaTool alloc] init];
    });
    return sharedHelper;
}

#pragma  mark - 开屏
- (void)showSplashAd:(FlutterMethodCall *)call withCallBack:(CompletionWithMsgDicBlock)callBack {
//    NSLog(@"原生开屏 call.arguments = %@",call.arguments);
    NSString *adId = [call.arguments valueForKey:@"adId"];//获取广告位id
    int fetchDelay = [[call.arguments valueForKey:@"fetchDelay"] intValue];//开屏显示时间
    self.msgDicCallBackBlock = callBack;//设置全局消息回调
    self.adOperations = [[AdAreaAdOperations alloc] init];
    AdAreaSplashConfigParams *params = [[AdAreaSplashConfigParams alloc] init];
    params.pid = adId;//设置广告id
    params.timeoutInterval = fetchDelay;//开屏广告超时时间，默认为3s，当设置时间小于3秒时，使用默认值3秒
    params.delegate = self;
    params.rootViewController = self.controller;//设置根控制器
    [self.adOperations adAreaShowSplashAd:params];
}

- (void)adAreaSplashAdDidLoad {
//    NSLog(@"开屏广告加载完成");
    self.msgDicCallBackBlock(@"splashAdDidLoad",@{}, @"");
}

- (void)adAreaSplashAdDidClick {
//    NSLog(@"开屏广告被点击");
    self.msgDicCallBackBlock(@"splashAdDidClick",@{}, @"");
}

- (void)adAreaSplashAdDidClickSkipOrClose {
//    NSLog(@"开屏广告已关闭");
    [self.adOperations adAreaCloseSplashAd];
    [self removeWithMsg:@"" withError:@"splashAdClosed"];
}

- (void)adAreaSplashAdDidLoadFailWithError:(NSString *)error {
//    NSLog(@"开屏广告加载失败 = %@",error);
    self.msgDicCallBackBlock(@"splashAdError",@{}, error);
}

- (void)adAreaSplashAdGetECPM:(NSInteger)eCPM {
    //获取当前广告eCPM,返回一个大于或等于0的值
    //开通请联系客服
    self.msgDicCallBackBlock(@"splashGetECPM",@{@"eCPM":[NSString stringWithFormat:@"%ld",eCPM]},@"");
}
#pragma  mark - 激励
- (void)showRewardedAd:(FlutterMethodCall *)call withCallBack:(CompletionWithMsgDicBlock)callBack {
//    NSLog(@"原生激励");
    NSString *adId = [call.arguments valueForKey:@"adId"];//获取广告位id
    NSMutableDictionary *extra = [[NSMutableDictionary alloc] init];
    [extra setDictionary:[call.arguments valueForKey:@"extra"]];
    NSString *userId = [call.arguments valueForKey:@"userId"];
    self.msgDicCallBackBlock = callBack;
    if(adId.length == 0) {
        self.msgDicCallBackBlock(@"adrewardFailWithError",@{}, @"ad_id is null");
        return;
    }
    
    AdAreaRewardVideoConfigParams *params = [[AdAreaRewardVideoConfigParams alloc] init];
    params.pid = adId;//设置广告id
    params.userId = userId.length != 0?userId:@"0";
    params.extra = extra;
    params.delegate = self;
    params.rootViewController = self.controller;//设置根控制器
    self.adOperations = [[AdAreaAdOperations alloc] init];
    [self.adOperations adAreaShowRewardVideoAd:params];
}

- (void)adAreaRewardVerify {
    self.msgDicCallBackBlock(@"adVideoVerify",@{}, @"");
//    NSLog(@"触发奖励");
}

- (void)adAreaRewardAdClose {
    [self removeWithMsg:@"" withError:@"adDidClose"];
//    NSLog(@"广告关闭");
}

- (void)adAreaRewardAdClicked {
    self.msgDicCallBackBlock(@"adDidClick",@{}, @"");
//    NSLog(@"广告被点击");
}

- (void)adAreaRewardAdExposure {
    self.msgDicCallBackBlock(@"adVideoExposure",@{}, @"");
//    NSLog(@"广告曝光");
}

- (void)adAreaRewardVideoCached {
//    NSLog(@"广告加载完成此时不卡");
    self.msgDicCallBackBlock(@"adVideoCached",@{}, @"");
    [self.adOperations adAreaShowRewardVideoAd];
}

- (void)adAreaRewardAdFail:(NSString *)error {
    [self removeWithMsg:error withError:@"adrewardFailWithError"];
//    NSLog(@"广告报错了 = %@",error);
}

- (void)adAreaRewardAdGetECPM:(NSInteger)eCPM {
    //获取当前广告eCPM,返回一个大于或等于0的值
    //开通请联系客服
    self.msgDicCallBackBlock(@"adrewardGetECPM",@{@"eCPM":[NSString stringWithFormat:@"%ld",eCPM]},@"");
}
#pragma  mark - 插屏
- (void)showInterstitialAd:(FlutterMethodCall *)call withCallBack:(CompletionWithMsgDicBlock)callBack {
//    NSLog(@"原生插屏");
    NSString *adId = [call.arguments valueForKey:@"adId"];//获取广告位id
    self.msgDicCallBackBlock = callBack;
    AdAreaInterstitialConfigParams *params = [[AdAreaInterstitialConfigParams alloc] init];
    params.pid = adId;//设置广告id
    params.delegate = self;
    params.rootViewController = self.controller;//设置根控制器
    self.adOperations = [[AdAreaAdOperations alloc] init];
    [self.adOperations adAreaShowInterActionAd:params];
}
#pragma  mark - 全屏
- (void)showFullScreenAd:(FlutterMethodCall *)call withCallBack:(CompletionWithMsgDicBlock)callBack {
//    NSLog(@"原生全屏");
    NSString *adId = [call.arguments valueForKey:@"adId"];//获取广告位id
    self.msgDicCallBackBlock = callBack;
    AdAreaInterstitialConfigParams *params = [[AdAreaInterstitialConfigParams alloc] init];
    params.pid = adId;//设置广告id
    params.delegate = self;
    params.rootViewController = self.controller;//设置根控制器
    self.adOperations = [[AdAreaAdOperations alloc] init];
    [self.adOperations adAreaShowInterFullActionAd:params];
}

- (void)adAreaInterActionVideoReady {
//    NSLog(@"视频准备就绪");
    self.msgDicCallBackBlock(@"adVideoReady",@{}, @"");
}

- (void)adAreaInterstitialAdDidClick {
//    NSLog(@"广告被点击");
    self.msgDicCallBackBlock(@"adDidClick",@{}, @"");
}

- (void)adAreaInterstitialAdDidClose {
    [self removeWithMsg:@"" withError:@"adDidClose"];
//    NSLog(@"广告已关闭");
}

- (void)adAreaInterActionVideoComplete {
//    NSLog(@"视频播放完成");
    self.msgDicCallBackBlock(@"adVideoComplete",@{}, @"");
}

- (void)adAreaInterActionAdGetECPM:(NSInteger)eCPM {
    //获取当前广告eCPM,返回一个大于或等于0的值
    //开通请联系客服
    self.msgDicCallBackBlock(@"adGetECPM",@{@"eCPM":[NSString stringWithFormat:@"%ld",eCPM]},@"");
}

- (void)adAreaInterstitialAdRenderSuccess {
    self.msgDicCallBackBlock(@"adRenderSuccess",@{}, @"");
//    NSLog(@"广告渲染完成");
}

- (void)adAreaInterstitialAdRenderFailWithError:(NSString *)error {
    self.msgDicCallBackBlock(@"adRenderFailWithError",@{}, error);
//    NSLog(@"广告加载失败");
}

#pragma  mark - 移除并销毁
- (void)removeWithMsg:(NSString *)msg withError:(NSString *)error{
    self.msgDicCallBackBlock(error,@{},msg);
    
    if (self.adOperations) {
        self.adOperations = nil;
    }
    //    [self.controller dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - 获取当前显示的 UIViewController
+ (UIViewController *)findCurrentShowingViewController {
    //获得当前活动窗口的根视图
    UIViewController *vc = [UIApplication sharedApplication].keyWindow.rootViewController;
    UIViewController *currentShowingVC = [self findCurrentShowingViewControllerFrom:vc];
    return currentShowingVC;
}

+ (UIViewController *)findCurrentShowingViewControllerFrom:(UIViewController *)vc
{
    // 递归方法 Recursive method
    UIViewController *currentShowingVC;
    if ([vc presentedViewController]) {
        // 当前视图是被presented出来的
        UIViewController *nextRootVC = [vc presentedViewController];
        currentShowingVC = [self findCurrentShowingViewControllerFrom:nextRootVC];
        
    } else if ([vc isKindOfClass:[UITabBarController class]]) {
        // 根视图为UITabBarController
        UIViewController *nextRootVC = [(UITabBarController *)vc selectedViewController];
        currentShowingVC = [self findCurrentShowingViewControllerFrom:nextRootVC];
        
    } else if ([vc isKindOfClass:[UINavigationController class]]){
        // 根视图为UINavigationController
        UIViewController *nextRootVC = [(UINavigationController *)vc visibleViewController];
        currentShowingVC = [self findCurrentShowingViewControllerFrom:nextRootVC];
        
    } else {
        // 根视图为非导航类
        currentShowingVC = vc;
    }
    
    return currentShowingVC;
}
@end


#pragma  mark -AdAreaNativeViewFactory

@implementation AdAreaNativeViewFactory {
    NSObject<FlutterBinaryMessenger>* _messenger;
}

- (instancetype)initWithViewName:(NSString *)viewName withMessenger:(NSObject<FlutterBinaryMessenger> *)messenger withPlugin:(AdareasdkIosPlugin *)plugin{
    self = [super init];
    if (self) {
        self.viewName = viewName;
        self.messenger = messenger;
        self.plugin = plugin;
    }
    return self;
}

- (NSObject<FlutterPlatformView>*)createWithFrame:(CGRect)frame
                                   viewIdentifier:(int64_t)viewId
                                        arguments:(id _Nullable)args {
    
    if([self.viewName isEqualToString:kAdAreaSDK_BannerViewId]){
//        NSLog(@"kAdAreaAdViewId 1= %@",self.viewName);
        return [[AdAreaBannerView alloc] initWithFrame:frame
                                      viewIdentifier:viewId
                                           arguments:args
                                     binaryMessenger:_messenger
                                              plugin:self.plugin];
    }else {
//        NSLog(@"kAdAreaAdViewId 2= %@",self.viewName);
        return [[AdAreaFeedView alloc] initWithFrame:frame
                                      viewIdentifier:viewId
                                           arguments:args
                                     binaryMessenger:_messenger
                                              plugin:self.plugin];
    }
    
    
    return [[AdAreaBannerView alloc] initWithFrame:frame
                                  viewIdentifier:viewId
                                       arguments:args
                                 binaryMessenger:_messenger
                                          plugin:self.plugin];
}

- (NSObject<FlutterMessageCodec>*)createArgsCodec {
    return [FlutterStandardMessageCodec sharedInstance];
}
@end

#pragma  mark -banner

@interface AdAreaBannerView()<FlutterPlatformView,AdAreaBannerAdDelegate,GDTUnifiedBannerViewDelegate,BUNativeExpressBannerViewDelegate>
@property (nonatomic, strong) GDTUnifiedBannerView *gdt_bannerView;
@property (strong,nonatomic) BUNativeExpressBannerView *bannerView;
@property (nonatomic, assign) int interval;
@property (nonatomic, strong) AdAreaBannerConfigParams *adData;
// 事件消息
@property (strong,nonatomic,nullable) FlutterEventSink eventSink;
@property (strong,nonatomic) FlutterMethodChannel *methodChannel;
@end

@implementation AdAreaBannerView {
    UIView *_view;
}

- (instancetype)initWithFrame:(CGRect)frame
               viewIdentifier:(int64_t)viewId
                    arguments:(id _Nullable)args
              binaryMessenger:(NSObject<FlutterBinaryMessenger>*)messenger
                       plugin:(AdareasdkIosPlugin*) plugin{
    if (self = [super init]) {
        self.methodChannel = [FlutterMethodChannel methodChannelWithName:[NSString stringWithFormat:@"AdArea_ad_bannerView"] binaryMessenger:messenger];
        FlutterMethodCall *call=[FlutterMethodCall methodCallWithMethodName:@"AdArea_ad_bannerView" arguments:args];
        self.eventSink = plugin.eventSink;
        NSString *adID = [NSString stringWithFormat:@"%@",call.arguments[@"posId"]];
//        adID = [[AdAreaSDKConfig defaultInstance] getBannerAdId:adID];
        int originX = [[args objectForKey:@"originX"] intValue];
        int originY = [[args objectForKey:@"originY"] intValue];
        int width = [call.arguments[@"width"] intValue];
        int height = [call.arguments[@"height"] intValue];
        // 刷新间隔
        self.interval = [call.arguments[@"interval"] intValue];
        
        width = width == 0?[UIScreen mainScreen].bounds.size.width:width;
        height = height == 0?[UIScreen mainScreen].bounds.size.height:height;
        self.adData = [[AdAreaBannerConfigParams alloc] init];
        self.adData.bannerFrame = CGRectMake(originX, originY, width, height);
        self.adData.pid = adID;
        self.adData.rootViewController = [[UIApplication sharedApplication] keyWindow].rootViewController;
        _view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, height)];
//        NSLog(@"adID = %@",adID);
        [[AdAreaSDKConfig defaultInstance] getBannerAdWithId:adID completion:^(BOOL success, NSString * _Nonnull message) {
//            NSLog(@"message  =  %@",message);
            if (success) {
                self.adData.pid = message;
                [self gdt_show];
            }else {
                [self sendMsg:[NSString stringWithFormat:@"RenderFail ErrorCode:%@ error:%@",@"100001",message]];
                [self sendMsg:@"Close"];
            }
        }];
//        [self gdt_show];
        
        // 大于 0 说明需要设置刷新间隔
//        if(self.interval > 0){
//            self.bannerView=[[BUNativeExpressBannerView alloc] initWithSlotID:[NSString stringWithFormat:@"%@",adID] rootViewController:[[UIApplication sharedApplication] keyWindow].rootViewController adSize:CGSizeMake(width, height) interval:self.interval];
//        }else{
//            self.bannerView=[[BUNativeExpressBannerView alloc] initWithSlotID:[NSString stringWithFormat:@"%@",adID] rootViewController:[[UIApplication sharedApplication] keyWindow].rootViewController adSize:CGSizeMake(width, height)];
//        }
//        self.bannerView.frame=CGRectMake(originX, originY, width, height);
//        self.bannerView.delegate = self;
//        [self.bannerView loadAdData];
        
    }
    return self;
}

#pragma  mark - CSJ banner  BUNativeExpressBannerViewDelegate
- (void)nativeExpressBannerAdViewDidLoad:(BUNativeExpressBannerView *)bannerAdView {
    [self sendMsg:@"BannerAdViewDidLoad"];
}

- (void)nativeExpressBannerAdView:(BUNativeExpressBannerView *)bannerAdView didLoadFailWithError:(NSError *)error {
    [self sendMsg:[NSString stringWithFormat:@"LoadFail ErrorCode:%ld error:%@",error.code,error.localizedDescription]];
    // 发送广告错误事件
    [self sendMsg:@"Close"];
    self.bannerView=nil;
}

- (void)nativeExpressBannerAdViewRenderSuccess:(BUNativeExpressBannerView *)bannerAdView {
    [self sendMsg:@"BannerAdViewRenderSuccess"];
}

- (void)nativeExpressBannerAdViewRenderFail:(BUNativeExpressBannerView *)bannerAdView error:(NSError *)error {
    // 发送广告错误事件
    [self sendMsg:[NSString stringWithFormat:@"RenderFail ErrorCode:%ld error:%@",error.code,error.localizedDescription]];
    [self sendMsg:@"Close"];
}

- (void)nativeExpressBannerAdViewWillBecomVisible:(BUNativeExpressBannerView *)bannerAdView {
    [self sendMsg:@"BannerAdViewWillBecomVisible"];
}

- (void)nativeExpressBannerAdViewDidClick:(BUNativeExpressBannerView *)bannerAdView {
    [self sendMsg:@"BannerAdViewDidClick"];
}

- (void)nativeExpressBannerAdView:(BUNativeExpressBannerView *)bannerAdView dislikeWithReason:(NSArray<BUDislikeWords *> *)filterwords {
    [self sendMsg:@"BannerAdViewDislike"];
}

- (void)nativeExpressBannerAdViewDidRemoved:(BUNativeExpressBannerView *)bannerAdView {
    [self.bannerView removeFromSuperview];
    // 发送广告事件
    [self sendMsg:@"BannerAdViewDidRemoved"];
    [self sendMsg:@"Close"];
}


- (void)sendMsg:(NSString *)actionName {
    [self.methodChannel invokeMethod:@"BannerAdMsg" arguments:[NSString stringWithFormat:@"%@",actionName]];
}


#pragma  mark - GDT banner
- (void)gdt_show {
    
    // 创建 Banner
    self.gdt_bannerView=[[GDTUnifiedBannerView alloc]
                         initWithFrame:self.adData.bannerFrame
                         placementId:[NSString stringWithFormat:@"%@",self.adData.pid]
                         viewController:self.adData.rootViewController];
    // 设置 Delegate
    self.gdt_bannerView.delegate = self;
    // 这里处理如果刷新间隔不为 0，则展示动画
    self.gdt_bannerView.animated = self.interval!=0;
    // 设置刷新间隔
    self.gdt_bannerView.autoSwitchInterval = self.interval;
    [_view addSubview:self.gdt_bannerView];
    // 加载动画
    [self.gdt_bannerView loadAdAndShow];
}

#pragma mark - GDTUnifiedBannerViewDelegate
/**
 *  请求广告条数据成功后调用
 *  当接收服务器返回的广告数据成功后调用该函数
 */
- (void)unifiedBannerViewDidLoad:(GDTUnifiedBannerView *)unifiedBannerView
{
//    NSLog(@"%s",__FUNCTION__);
    [self reportBiddingResult:unifiedBannerView];
//    [self sendMsg:[NSString stringWithFormat:@"getECPM:%ld",unifiedBannerView.eCPM]];
    [self sendMsg:@"BannerAdViewDidLoad"];
}


- (void)reportBiddingResult:(GDTUnifiedBannerView *)ad {
    NSInteger fakeWinPrice = ad.eCPM;
//    NSLog(@"fakeWinPrice = %ld",ad.eCPM);
    NSInteger fakeHighestPrice = ad.eCPM - arc4random()%10;
    GDTAdBiddingLossReason fakeLossReason = GDTAdBiddingLossReasonLowPrice;
    NSString *fakeAdnId = @"WinAdnId";
    NSNumber *flag = [[NSUserDefaults standardUserDefaults] objectForKey:@"debug_setting_bidding_report"];
    NSInteger reportFlag = flag ? [flag integerValue] : 1;
    if (reportFlag == 1) {//竞价成功
        [ad sendWinNotificationWithInfo:@{GDT_M_W_E_COST_PRICE: @(fakeWinPrice), GDT_M_W_H_LOSS_PRICE: @(fakeHighestPrice)}];
    } else if (reportFlag == 2) {//竞价失败
        [ad sendLossNotificationWithInfo:@{GDT_M_L_WIN_PRICE: @(fakeWinPrice + arc4random()%10), GDT_M_L_LOSS_REASON:@(fakeLossReason), GDT_M_ADNID: fakeAdnId}];
        
    }else {//竞价未成功
        
    }
}

/**
 *  请求广告条数据失败后调用
 *  当接收服务器返回的广告数据失败后调用该函数
 */

- (void)unifiedBannerViewFailedToLoad:(GDTUnifiedBannerView *)unifiedBannerView error:(NSError *)error
{
//    NSLog(@"%s",__FUNCTION__);
    [self sendMsg:[NSString stringWithFormat:@"LoadFail ErrorCode:%ld error:%@",error.code,error.localizedDescription]];
    // 发送广告错误事件
    [self sendMsg:@"Close"];
    self.gdt_bannerView = nil;
}

/**
 *  banner2.0曝光回调
 */
- (void)unifiedBannerViewWillExpose:(nonnull GDTUnifiedBannerView *)unifiedBannerView {
//    NSLog(@"%s",__FUNCTION__);
    [self sendMsg:@"BannerAdViewWillExpose"];
}

/**
 *  banner2.0点击回调
 */
- (void)unifiedBannerViewClicked:(GDTUnifiedBannerView *)unifiedBannerView
{
    [self sendMsg:@"BannerAdViewDidClick"];
//    NSLog(@"%s",__FUNCTION__);
}

/**
 *  应用进入后台时调用
 *  当点击应用下载或者广告调用系统程序打开，应用将被自动切换到后台
 */
- (void)unifiedBannerViewWillLeaveApplication:(GDTUnifiedBannerView *)unifiedBannerView
{
//    NSLog(@"%s",__FUNCTION__);
}

/**
 *  全屏广告页已经被关闭
 */
- (void)unifiedBannerViewDidDismissFullScreenModal:(GDTUnifiedBannerView *)unifiedBannerView
{
//    NSLog(@"%s",__FUNCTION__);
}

/**
 *  全屏广告页即将被关闭
 */
- (void)unifiedBannerViewWillDismissFullScreenModal:(GDTUnifiedBannerView *)unifiedBannerView
{
//    NSLog(@"%s",__FUNCTION__);
}

/**
 *  banner2.0广告点击以后即将弹出全屏广告页
 */
- (void)unifiedBannerViewWillPresentFullScreenModal:(GDTUnifiedBannerView *)unifiedBannerView
{
//    NSLog(@"%s",__FUNCTION__);
}

/**
 *  banner2.0广告点击以后弹出全屏广告页完毕
 */
- (void)unifiedBannerViewDidPresentFullScreenModal:(GDTUnifiedBannerView *)unifiedBannerView
{
//    NSLog(@"%s",__FUNCTION__);
}

/**
 *  banner2.0被用户关闭时调用
 */
- (void)unifiedBannerViewWillClose:(nonnull GDTUnifiedBannerView *)unifiedBannerView {
    // 真正关闭
    [self.gdt_bannerView removeFromSuperview];
    self.gdt_bannerView = nil;
    [self sendMsg:@"BannerAdViewDidRemoved"];
    [self sendMsg:@"Close"];
//    NSLog(@"%s",__FUNCTION__);
}

/**
 *   投诉成功回调
 */
- (void)gdtAdComplainSuccess:(id)ad {
//    NSLog(@"%s", __FUNCTION__);
//    NSLog(@"广告投诉成功");
    [self sendMsg:@"BannerAdViewDislike"];
}


- (UIView*)view {
    return _view;//self.bannerView;
}
@end


#pragma  mark -信息流
@interface AdAreaFeedView ()<FlutterPlatformView,GDTNativeExpressAdDelegete>
@property (strong,nonatomic) UIView *feedView;
@property (strong,nonatomic) GDTNativeExpressAdView *adView;
@property (strong,nonatomic) FlutterMethodChannel *methodChannel;
@end

@implementation AdAreaFeedView
- ( instancetype)initWithFrame:(CGRect)frame viewIdentifier:(int64_t)viewId arguments:(id _Nullable)args binaryMessenger:(NSObject<FlutterBinaryMessenger> * _Nullable)messenger plugin:(AdareasdkIosPlugin * _Nullable)plugin {
    self = [self init];
    if(self){
        self.viewId = viewId;
        self.feedView = [[UIView alloc] init];
        self.methodChannel = [FlutterMethodChannel methodChannelWithName:[NSString stringWithFormat:@"%@/%lli",kAdAreaSDK_FeedViewId,viewId] binaryMessenger:messenger];
        FlutterMethodCall *call= [FlutterMethodCall methodCallWithMethodName:@"AdAreaFeedView" arguments:args];
        [self loadAdViewRender:call];
        }
    return self;
}

- (UIView *)view {
    return self.feedView;
}


// 处理消息
- (void) postMsghandler:(NSNotification*) notification{
//    NSString *name=notification.name;
    GDTNativeExpressAdView *loadAdView=notification.object;
    NSDictionary *userInfo=notification.userInfo;
    NSString *event=[userInfo objectForKey:@"event"];
//    NSLog(@"%s postMsghandler name:%@ userInfo:%@",__FUNCTION__,name,userInfo);
    if([event isEqualToString:@"present"]){
        // 设置 Feed View 的大小与广告View 的实际大小一致
        self.feedView.frame=self.adView.frame;
        // 渲染成功，设置高度
        CGSize size= loadAdView.bounds.size;
        [self setFlutterViewSize:size];
    }else if([event isEqualToString:@"close"]||[event isEqualToString:@"error"]){
        // 关闭移除广告或出错，则设置大小为 0，隐藏广告
        [self.adView removeFromSuperview];
        [self setFlutterViewSize:CGSizeZero];
    }
}
// 设置 FlutterAds 视图宽高
- (void) setFlutterViewSize:(CGSize) size{
    NSNumber *width=[NSNumber numberWithFloat:size.width];
    NSNumber *height=[NSNumber numberWithFloat:size.height];
    NSDictionary *dicSize=[NSDictionary dictionaryWithObjects:[NSArray arrayWithObjects:width,height, nil] forKeys:[NSArray arrayWithObjects:@"width",@"height", nil]];
    // 通知 Flutter View 设置大小
    [self.methodChannel invokeMethod:@"setSize" arguments:dicSize];
}


- (void)loadAdViewRender:(FlutterMethodCall *)call {
    NSString *kPosId = call.arguments[@"posId"];
    NSNumber *key=[NSNumber numberWithInteger:[kPosId integerValue]];
    NSString *name=[NSString stringWithFormat:@"%@/%@", kAdAreaSDK_FeedViewId, key.stringValue];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(postMsghandler:) name:name object:nil];
    self.adView=[AdAreaFeedAdManager.share getAd:key];
    if(self.adView){
        self.adView.controller = [AdareaTool defaultInstance].controller;
        [self.feedView addSubview:self.adView];
        [self.adView render];
    }
}

@end

@interface AdAreaFeedViewLoad ()<GDTNativeExpressAdDelegete>
@property (nonatomic, strong) NSMutableArray *gdt_expressAdViews;
@property (strong,nonatomic) GDTNativeExpressAd *ad;
// 事件消息
@property (strong, nonatomic,nonnull) FlutterEventSink eventSink;
@end

@implementation AdAreaFeedViewLoad

- (void)loadFeedAdList:(FlutterMethodCall *)call result:(FlutterResult)result eventSink:(FlutterEventSink)events{
    self.result=result;
    NSString *adID = [NSString stringWithFormat:@"%@",call.arguments[@"posId"]];
    [[AdAreaSDKConfig defaultInstance] getFeedAdWithId:adID completion:^(BOOL success, NSString * _Nonnull message) {
//        NSLog(@"message = %@",message);
        if (success) {
            
            int width = [call.arguments[@"width"] intValue];
            int height = [call.arguments[@"height"] intValue];
            NSNumber * count = call.arguments[@"count"];
            CGSize size= CGSizeMake(width, height);
            self.gdt_expressAdViews = [[NSMutableArray alloc] init];
            self.ad=[[GDTNativeExpressAd alloc] initWithPlacementId:[NSString stringWithFormat:@"%@",message] adSize:size];
            self.ad.delegate=self;
            [self.ad loadAd:[count integerValue]];
            
            
        }else {
            
        }
    }];
    
    
}

#pragma mark - GDTNativeExpressAdDelegete
- (void)nativeExpressAdSuccessToLoad:(GDTNativeExpressAd *)nativeExpressAd views:(NSArray<__kindof GDTNativeExpressAdView *> *)views{
//    NSLog(@"%s",__FUNCTION__);
    if (views.count) {
        [self.gdt_expressAdViews setArray:views];
        // 广告列表，用于返回 Flutter 层
        NSMutableArray *adList= [[NSMutableArray alloc] init];
        [views enumerateObjectsUsingBlock:^(id _Nonnull obj, NSUInteger idx, BOOL * _Nonnull stop) {
            // 通过hash 来标识不同的原生广告 View
            NSNumber *key=[NSNumber numberWithInteger:[obj hash]];
//            NSLog(@"FeedAdLoad idx:%lu obj:%p hash:%@",(unsigned long)[obj hash],obj,key);
            // 添加到返回列表中
            [adList addObject:key];
            // 添加到缓存广告列表中
            [AdAreaFeedAdManager.share putAd:key value:obj];
        }];
//        NSLog(@"%@",adList);
        // 返回广告列表
        self.result(adList);
    }
    // 发送广告事件
//    [self sendEventAction:onAdLoaded];
    [self reportBiddingResult];
}


- (void)reportBiddingResult {
    NSInteger fakeWinPrice = 0;
    NSInteger fakeHighestPrice = 0;
    GDTAdBiddingLossReason fakeLossReason = GDTAdBiddingLossReasonLowPrice;
    NSString *fakeAdnId = @"WinAdnId";
    NSNumber *flag = [[NSUserDefaults standardUserDefaults] objectForKey:@"debug_setting_bidding_report"];
    NSInteger reportFlag = flag ? [flag integerValue] : 1;
    if (reportFlag == 1) {
        for (GDTNativeExpressAdView *iter in self.gdt_expressAdViews) {
            fakeWinPrice = iter.eCPM;
//            NSLog(@"eCPM = %ld",fakeWinPrice);
            fakeHighestPrice = iter.eCPM - arc4random()%10;
            [iter sendWinNotificationWithInfo:@{GDT_M_W_E_COST_PRICE: @(fakeWinPrice), GDT_M_W_H_LOSS_PRICE: @(fakeHighestPrice)}];
        }
//        NSLog(@"竞价成功");
    } else if (reportFlag == 2) {
        for (GDTNativeExpressAdView *iter in self.gdt_expressAdViews) {
            fakeWinPrice = iter.eCPM;
            [iter sendLossNotificationWithInfo:@{GDT_M_L_WIN_PRICE: @(fakeWinPrice + arc4random()%10), GDT_M_L_LOSS_REASON:@(fakeLossReason), GDT_M_ADNID: fakeAdnId}];
        }
//        NSLog(@"竞价失败");
        
    }else {
//        NSLog(@"竞价未成功");
        
    }
}

- (void)nativeExpressAdFailToLoad:(GDTNativeExpressAd *)nativeExpressAd error:(NSError *)error{
    NSLog(@"报错信息：%s error:%@",__FUNCTION__,error);
    self.result(@[]);
}

- (void)nativeExpressAdViewRenderSuccess:(GDTNativeExpressAdView *)nativeExpressAdView{
//    NSLog(@"%s",__FUNCTION__);
    // 发送广告事件
//    [self sendEventAction:onAdPresent];
    // 渲染成功，发送更新展示通知，来更新尺寸
    [self postNotificationMsg:nativeExpressAdView userInfo:[NSDictionary dictionaryWithObject:@"present" forKey:@"event"]];
}

- (void)nativeExpressAdViewRenderFail:(GDTNativeExpressAdView *)nativeExpressAdView{
//    NSLog(@"%s",__FUNCTION__);
    // 渲染成功，发送更新展示通知，来更新尺寸
    [self postNotificationMsg:nativeExpressAdView userInfo:[NSDictionary dictionaryWithObject:@"error" forKey:@"event"]];
    // 发送广告错误事件
//    [self sendErrorEvent:-100 withErrMsg:@"ExpressAdViewRenderFail"];
}


- (void)nativeExpressAdViewExposure:(GDTNativeExpressAdView *)nativeExpressAdView{
//    NSLog(@"%s",__FUNCTION__);
    // 发送广告事件
//    [self sendEventAction:onAdExposure];
}

- (void)nativeExpressAdViewClicked:(GDTNativeExpressAdView *)nativeExpressAdView{
//    NSLog(@"%s",__FUNCTION__);
    // 发送广告事件
//    [self sendEventAction:onAdClicked];
}

- (void)nativeExpressAdViewClosed:(GDTNativeExpressAdView *)nativeExpressAdView{
//    NSLog(@"%s",__FUNCTION__);
    NSNumber *key=[NSNumber numberWithInteger:[nativeExpressAdView hash]];
    // 删除广告缓存
    [AdAreaFeedAdManager.share removeAd:key];
    // 发送关闭消息
    [self postNotificationMsg:nativeExpressAdView userInfo:[NSDictionary dictionaryWithObject:@"close" forKey:@"event"]];
    // 发送广告事件
//    [self sendEventAction:onAdClosed];
}


// 发送消息
// 这里发送消息到信息流View，主要是适配信息流 View 的尺寸
- (void) postNotificationMsg:(GDTNativeExpressAdView *) adView userInfo:(NSDictionary *) userInfo{
//    NSLog(@"%s",__FUNCTION__);
    NSNumber *key=[NSNumber numberWithInteger:[adView hash]];
    NSString *name=[NSString stringWithFormat:@"%@/%@", kAdAreaSDK_FeedViewId, key.stringValue];
    [[NSNotificationCenter defaultCenter] postNotificationName:name object:adView userInfo:userInfo];
}
@end



@implementation AdAreaFeedAdManager

static AdAreaFeedAdManager *adManager;// 广告管理实例
NSMutableDictionary *faqAdList;// 已加载信息流广告列表

+ (instancetype)share{
    static dispatch_once_t once_token;
    dispatch_once(&once_token, ^{
        faqAdList = [[NSMutableDictionary alloc] init];
        adManager=[[AdAreaFeedAdManager alloc] init];
    });
    return adManager;
}

- (void)putAd:(NSNumber *)key value:(id)value{
    [faqAdList setObject:value forKey:key];
}

- (id)getAd:(NSNumber *)key{
    return [faqAdList objectForKey:key];
}

- (void)removeAd:(NSNumber *)key{
    [faqAdList removeObjectForKey:key];
}

@end
