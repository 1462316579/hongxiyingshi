import 'dart:async';

import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/api/mobile_api.dart';
import '../theme/glass_theme.dart';
import 'liquid_glass.dart';

/// 视频弹幕层 + 输入框。
///
/// - 内部维护 [DanmakuController] 与弹幕队列
/// - 每秒同步一次 [position],把已到达播放位置的弹幕推送到屏幕
/// - 切集时调用 [reset] 并重新拉取
class PlayerDanmaku extends StatefulWidget {
  const PlayerDanmaku({
    super.key,
    required this.vodId,
    required this.episodeIndex,
    required this.position,
    required this.isPlaying,
    this.enabled = true,
    this.opacity = 1.0,
    this.fontSize = 16,
  });

  final int vodId;
  final int episodeIndex;
  final Duration position;
  final bool isPlaying;
  final bool enabled;
  final double opacity;
  final double fontSize;

  @override
  State<PlayerDanmaku> createState() => PlayerDanmakuState();
}

class PlayerDanmakuState extends State<PlayerDanmaku> {
  DanmakuController? _controller;
  List<Map<String, dynamic>> _items = [];
  int _cursor = 0;
  bool _loading = false;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) => _push());
  }

  @override
  void didUpdateWidget(covariant PlayerDanmaku oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.episodeIndex != widget.episodeIndex ||
        oldWidget.vodId != widget.vodId) {
      _load();
    }
    if (oldWidget.isPlaying != widget.isPlaying) {
      if (widget.isPlaying) {
        _controller?.resume();
      } else {
        _controller?.pause();
      }
    }
    // 用户拖动进度:重置 cursor 到第一个 >= position 的弹幕
    if ((oldWidget.position - widget.position).inMilliseconds.abs() > 1500) {
      _recalculateCursor();
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _controller = null;
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final list = await MobileApi.instance.fetchDanmaku(
        widget.vodId,
        episodeIndex: widget.episodeIndex,
      );
      list.sort((a, b) {
        final ta = (a['time'] as num?)?.toInt() ?? 0;
        final tb = (b['time'] as num?)?.toInt() ?? 0;
        return ta.compareTo(tb);
      });
      _items = list;
      _cursor = 0;
      _controller?.clear();
      _recalculateCursor();
    } catch (_) {
      _items = [];
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _recalculateCursor() {
    final target = widget.position.inSeconds;
    _cursor = _items.indexWhere(
      (e) => ((e['time'] as num?)?.toInt() ?? 0) >= target,
    );
    if (_cursor < 0) _cursor = _items.length;
  }

  void _push() {
    if (!widget.enabled || !widget.isPlaying) return;
    if (_items.isEmpty || _cursor >= _items.length) return;
    final ctrl = _controller;
    if (ctrl == null) return;

    final posSec = widget.position.inSeconds;
    while (_cursor < _items.length) {
      final item = _items[_cursor];
      final t = (item['time'] as num?)?.toInt() ?? 0;
      if (t > posSec) break;
      _emit(item);
      _cursor++;
    }
  }

  void _emit(Map<String, dynamic> item) {
    final text = (item['text'] ?? item['content'] ?? '').toString().trim();
    if (text.isEmpty) return;
    final modeRaw = (item['mode'] as num?)?.toInt() ?? 0;
    final type = switch (modeRaw) {
      1 => DanmakuItemType.top,
      2 => DanmakuItemType.bottom,
      _ => DanmakuItemType.scroll,
    };
    Color color = Colors.white;
    final hex = (item['color'] ?? '').toString().replaceFirst('#', '');
    if (hex.length == 6) {
      final v = int.tryParse(hex, radix: 16);
      if (v != null) color = Color(0xFF000000 | v);
    }
    _controller?.addDanmaku(DanmakuContentItem(text, color: color, type: type));
  }

  /// 外部发送后立即上屏。
  Future<void> sendLocal(String text, {int mode = 0}) async {
    _emit({'time': widget.position.inSeconds, 'text': text, 'mode': mode});
    try {
      await MobileApi.instance.sendDanmaku(
        vodId: widget.vodId,
        episodeIndex: widget.episodeIndex,
        time: widget.position.inSeconds,
        text: text,
        mode: mode,
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException ? e.message : '发送失败';
      showGlassMessage(context, msg);
    }
  }

  void clear() {
    _controller?.clear();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return const SizedBox.shrink();
    return Positioned.fill(
      child: IgnorePointer(
        child: Opacity(
          opacity: widget.opacity,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              if (!w.isFinite || !h.isFinite || w <= 0 || h <= 0) {
                return const SizedBox.shrink();
              }
              return DanmakuScreen(
                createdController: (c) => _controller = c,
                option: DanmakuOption(
                  fontSize: widget.fontSize,
                  duration: 10,
                  massiveMode: false,
                  hideScroll: false,
                  hideTop: false,
                  hideBottom: false,
                  safeArea: false,
                ),
                size: Size(w, h),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 弹幕输入弹层。
Future<void> showDanmakuInputSheet(
  BuildContext context, {
  required Future<void> Function(String text) onSend,
}) async {
  final controller = TextEditingController();
  await showGlassSheet<void>(
    context,
    builder: (sheetContext) {
      bool sending = false;
      return StatefulBuilder(
        builder: (context, setState) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '发送弹幕',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: GlassPalette.ink,
                  ),
                ),
                const SizedBox(height: 14),
                GlassTextField(
                  controller: controller,
                  hintText: '说点什么吧…',
                  icon: Icons.chat_bubble_outline_rounded,
                  autofocus: true,
                  maxLines: 2,
                  textInputAction: TextInputAction.send,
                  onSubmitted: sending
                      ? null
                      : (_) async {
                          final text = controller.text.trim();
                          if (text.isEmpty) return;
                          setState(() => sending = true);
                          await onSend(text);
                          if (sheetContext.mounted) {
                            Navigator.of(sheetContext).pop();
                          }
                        },
                ),
                const SizedBox(height: 12),
                GradientButton(
                  label: '发送',
                  icon: Icons.send_rounded,
                  loading: sending,
                  onTap: sending
                      ? null
                      : () async {
                          final text = controller.text.trim();
                          if (text.isEmpty) return;
                          setState(() => sending = true);
                          await onSend(text);
                          if (sheetContext.mounted) {
                            Navigator.of(sheetContext).pop();
                          }
                        },
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
