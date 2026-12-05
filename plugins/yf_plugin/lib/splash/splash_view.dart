import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../ad_code.dart';
import '../ad_view_channel.dart';
import '../callback/ad_callback.dart';

class SplashAdView extends StatefulWidget {
  final YFSplashCallBack? callBack;
  final String adId;

  const SplashAdView({
    Key? key,
    required this.adId,
    required this.callBack,
  }) : super(key: key);

  @override
  State<StatefulWidget> createState() {
    return _SplashAdViewState();
  }
}

class _SplashAdViewState extends State<SplashAdView> {
  final String _viewType = "com.yufeng.flutter_plugin/SplashAdView";

  late final AdViewChannel _channel;

  bool _isShown = true;

  @override
  void initState() {
    // TODO: implement initState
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
      return const SizedBox.shrink();
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return SizedBox.expand(
        child: AndroidView(
          viewType: _viewType,
          creationParams: _channel.params({"adId": widget.adId}),
          creationParamsCodec: const StandardMessageCodec(),
        ),
      );
    } else {
      return const SizedBox.shrink();
    }
  }

  Future<dynamic> _platformCallHandler(MethodCall call) async {
    switch (call.method) {
      case AdMethod.onLoaded:
        widget.callBack?.onLoad?.call();
        break;
      case AdMethod.onClick:
        widget.callBack?.onClick?.call();
        break;
      case AdMethod.onClose:
        if (mounted) {
          setState(() {
            _isShown = false;
          });
        }
        widget.callBack?.onClose?.call();
        break;
      case AdMethod.onExposure:
        widget.callBack?.onExposure?.call();
        break;
      case AdMethod.onError:
        if (mounted) {
          setState(() {
            _isShown = false;
          });
        }
        Map map = call.arguments;
        widget.callBack?.onError?.call(map["code"], map["message"]);
        break;
    }
  }
}
