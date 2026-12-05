import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../callback/ad_callback.dart';

import '../ad_code.dart';
import '../ad_view_channel.dart';

class NativeUnifiedView extends StatefulWidget {
  final double viewWidth;
  final double viewHeight;
  final String adId;
  final YFExpressCallBack? callBack;

  const NativeUnifiedView(
      {Key? key,
        required this.viewWidth,
        required this.viewHeight,
        required this.adId,
        required this.callBack})
      : super(key: key);

  @override
  State<StatefulWidget> createState() {
    return _NativeUnifiedViewState();
  }
}

class _NativeUnifiedViewState extends State<NativeUnifiedView> {
  final String _viewType = "com.yufeng.flutter_plugin/NativeUnifiedAdView";
  late final AdViewChannel _channel;
  bool _isShown = true;
  double _width = 0;
  double _height = 0;

  @override
  void initState() {
    // TODO: implement initState
    super.initState();
    _width = widget.viewWidth.toDouble();
    _height = widget.viewHeight.toDouble();
    // 在创建原生视图之前注册：原生视图构造期间同步发的事件也收得到
    _channel = AdViewChannel(_viewType, _platformHandler);
    setState(() {});
  }

  @override
  void dispose() {
    _channel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isShown) return Container();

    if (defaultTargetPlatform == TargetPlatform.android) {
      return Container(
        width: _width,
        height: _height,
        child: AndroidView(
          viewType: _viewType,
          creationParams: _channel.params({
            "viewWidth": widget.viewWidth,
            "viewHeight": widget.viewHeight,
            "adId": widget.adId
          }),
          creationParamsCodec: const StandardMessageCodec(),
        ),
      );
    } else {
      return Container();
    }
  }

  Future<dynamic> _platformHandler(MethodCall call) async {
    switch (call.method) {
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

      case AdMethod.onLoaded:
        widget.callBack?.onLoad?.call();
        break;
    }
  }
}
