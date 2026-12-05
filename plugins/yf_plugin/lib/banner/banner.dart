import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../callback/ad_callback.dart';

import '../ad_code.dart';
import '../ad_view_channel.dart';

class BannerView extends StatefulWidget{
  final double viewWidth;
  final double viewHeight;
  final String adId;
  final YFBannerCallBack? callBack;
  const BannerView(
      {Key? key,
        required this.viewHeight,
        required this.viewWidth,
        required this.adId,
        required this.callBack,
        })
      : super(key: key);

  @override
  State<StatefulWidget> createState() {
    return _BannerAdViewState();
  }
}

class _BannerAdViewState extends State<BannerView> {
  final String _viewType = "com.yufeng.flutter_plugin/BannerAdView";

  late final AdViewChannel _channel;

  bool _isShown = true;

  @override
  void initState() {
    super.initState();
    _isShown = true;
    // 在创建原生视图之前注册：原生视图构造期间同步发的事件也收得到
    _channel = AdViewChannel(_viewType, _platformCallHandler);
  }

  @override
  void dispose() {
    _channel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isShown) {
      return Container();
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      return SizedBox(
        width: widget.viewWidth,
        height: widget.viewHeight,
        child: AndroidView(
          viewType: _viewType,
          creationParams: _channel.params({
            "viewWidth": widget.viewWidth,
            "viewHeight": widget.viewHeight,
            "adId": widget.adId,
          }),
          creationParamsCodec: const StandardMessageCodec(),
        ),
      );
    } else {
      return Container();
    }
  }

  Future<dynamic> _platformCallHandler(MethodCall call) async {
    switch (call.method) {
    //加载（原来横幅漏了这一支，onLoad 从不回调）
      case AdMethod.onLoaded:
        widget.callBack?.onLoad?.call();
        break;
    //显示广告
      case AdMethod.onExposure:
        widget.callBack?.onExposure?.call();
        break;
    //广告加载失败
      case AdMethod.onError:
        if (mounted) {
          setState(() {
            _isShown = false;
          });
        }
        Map map = call.arguments;
        widget.callBack?.onError?.call(map["code"], map["message"]);
        break;
    //点击
      case AdMethod.onClick:
        widget.callBack?.onClick?.call();
        break;

    //关闭
      case AdMethod.onClose:
        if (mounted) {
          setState(() {
            _isShown = false;
          });
        }
        widget.callBack?.onClose?.call();
        break;
    }
  }

}