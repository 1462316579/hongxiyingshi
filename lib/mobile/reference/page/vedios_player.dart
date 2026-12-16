part of 'vedios.dart';

extension _VideoDetailPagePlayerUi on _VideoDetailPageState {
  Widget _buildStackedVideoPlayer() {
    final hasPlayer =
        _videoPlayerController != null &&
        _videoPlayerController!.value.isInitialized;
    return Stack(
      children: [
        // 黑色背景，始终在最底层
        Container(color: Colors.black),
        // 1. 视频画面（VLC 渲染，保持原有自定义控件样式）
        if (_videoPlayerController != null)
          RepaintBoundary(
            child: _videoPlayerController!.buildView(
              fit: _videoFit,
              aspectRatio: _videoAspectRatio,
            ),
          ),
        // 2. 弹幕控件（PiP 窗口内不渲染 Flutter 叠加层，避免黑边和闪烁）
        // 详情打开时先显示页面内容，播放器/弹幕等在点击播放后再加载，避免首屏被播放器初始化拖慢。
        if (hasPlayer && _danmakuEnabled && !_isInPip)
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: _danmakuOpacity,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return DanmakuScreen(
                      key: _danmuKey,
                      createdController: (DanmakuController e) {
                        _danmakuController = e;
                      },
                      option: DanmakuOption(
                        fontSize: _danmakuFontSize,
                        fontWeight: _danmakuFontWeight,
                        duration: _danmakuDuration,
                        staticDuration: _danmakuStaticDuration,
                        strokeWidth: _danmakuStrokeWidth,
                        massiveMode: _danmakuMassiveMode,
                        hideScroll: _danmakuHideScroll,
                        hideTop: _danmakuHideTop,
                        hideBottom: _danmakuHideBottom,
                        hideSpecial: _danmakuHideSpecial,
                        safeArea: _danmakuSafeArea,
                        lineHeight: _danmakuLineHeight,
                      ),
                      size: constraints.biggest,
                    );
                  },
                ),
              ),
            ),
          ),
        // 3. 加载指示器（使用项目统一 loading.gif）
        if ((_isPlayerInitializing || (_isLoading && (_currentPlayUrl.isNotEmpty || _videoDetail != null))) && !_isInPip)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0x1F000000),
              child: Center(
                child: AppLoadingGif(size: 56),
              ),
            ),
          ),
        // 4. 错误提示
        if (_errorMessage != null && !_isLoading)
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(AppIcons.error, color: Colors.white70, size: 40),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () {
                    if (_currentPlayUrl.isNotEmpty) {
                      _lastInitializedUrl = null;
                      _playerErrorRetryCount = 0;
                      _initializePlayer(
                        _currentPlayUrl,
                        rawUrl: _currentRawUrl,
                        headers: _currentHeaders,
                      );
                    } else {
                      _startPlayback();
                    }
                  },
                  icon: const Icon(AppIcons.refresh, size: 18),
                  label: const Text('重试'),
                ),
              ],
            ),
          ),
        // 手势区域
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            final hasPlayer =
                _videoPlayerController != null &&
                _videoPlayerController!.value.isInitialized;
            if (!hasPlayer) {
              _startPlayback();
              return;
            }
            setState(() {
              _showControls = !_showControls;
            });
            if (_showControls) _showControlsTemporarily();
          },
          onDoubleTap: () {
            _togglePlay();
          },
          onLongPressStart: (_) async {
            if (_videoPlayerController != null &&
                _videoPlayerController!.value.isInitialized) {
              _lastPlaybackSpeed = _videoPlayerController!.value.playbackSpeed;
              await _videoPlayerController!.setPlaybackSpeed(_longPressSpeed);
              // 弹幕速度同步加快
              _danmakuDurationOrigin = _danmakuDuration;
              setState(() {
                _danmakuDuration = _danmakuDurationOrigin / _longPressSpeed;
                _updateDanmakuOption(duration: _danmakuDuration);
                _showSpeedTip = true;
              });
              _speedTipAnimController?.forward(from: 0);
            }
          },
          onLongPressEnd: (_) async {
            if (_videoPlayerController != null &&
                _videoPlayerController!.value.isInitialized) {
              await _videoPlayerController!.setPlaybackSpeed(
                _lastPlaybackSpeed,
              );
              // 恢复弹幕速度
              setState(() {
                _danmakuDuration = _danmakuDurationOrigin;
                _updateDanmakuOption(duration: _danmakuDuration);
              });
              _speedTipAnimController?.reverse();
              Future.delayed(Duration(milliseconds: 200), () {
                if (mounted) {
                  setState(() {
                    _showSpeedTip = false;
                  });
                }
              });
            }
          },
          // 横向拖动快进/快退
          onHorizontalDragStart: (details) {
            if (_videoPlayerController != null &&
                _videoPlayerController!.value.isInitialized) {
              _horizontalDragStartDx = details.globalPosition.dx;
              _seekStartPosition =
                  _videoPlayerController!.value.position.inSeconds;
              _seekOffsetSeconds = 0;
              setState(() {
                _showSeekIndicator = true;
              });
            }
          },
          onHorizontalDragUpdate: (details) {
            if (_horizontalDragStartDx != null &&
                _videoPlayerController != null &&
                _videoPlayerController!.value.isInitialized) {
              final dx = details.globalPosition.dx - _horizontalDragStartDx!;
              // 每50像素快进/快退5秒
              _seekOffsetSeconds = (dx / 50 * 5).round();
              setState(() {});
            }
          },
          onHorizontalDragEnd: (details) {
            if (_horizontalDragStartDx != null &&
                _videoPlayerController != null &&
                _videoPlayerController!.value.isInitialized) {
              final int duration =
                  _videoPlayerController!.value.duration.inSeconds;
              int target = _seekStartPosition + _seekOffsetSeconds;
              if (target < 0) target = 0;
              if (target > duration) target = duration;
              _videoPlayerController!.seekTo(Duration(seconds: target));
              setState(() {
                _showSeekIndicator = false;
                _seekOffsetSeconds = 0;
              });
            }
            _horizontalDragStartDx = null;
          },

          child: Container(
            color: Colors.transparent,
            width: double.infinity,
            height: double.infinity,
          ),
        ),
        // 拖动快进/快退指示器
        if (_showSeekIndicator && _seekOffsetSeconds != 0)
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _seekOffsetSeconds > 0
                        ? AppIcons.fastForward
                        : AppIcons.fastRewind,
                    color: Colors.white,
                    size: 32,
                  ),
                  SizedBox(width: 8),
                  Text(
                    '${_seekOffsetSeconds > 0 ? '快进' : '快退'}${_seekOffsetSeconds.abs()}秒',
                    style: TextStyle(color: Colors.white, fontSize: 18),
                  ),
                ],
              ),
            ),
          ),
        // 亮度指示器
        if (_brightnessIndicator)
          Positioned(
            left: 20,
            top: MediaQuery.of(context).size.height / 2 - 50,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  const Icon(
                    AppIcons.brightness,
                    color: Colors.white,
                    size: 22,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${(_brightnessValue * 100).toInt()}%',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        // 音量指示器1
        if (_volumeIndicator)
          Positioned(
            right: 20,
            top: MediaQuery.of(context).size.height / 2 - 50,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  const Icon(AppIcons.volume, color: Colors.white, size: 22),
                  const SizedBox(height: 5),
                  Text(
                    '${(_volumeValue * 100).toInt()}%',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        // 亮度/音量手势层（放在上层，避免右侧按钮遮挡）
        if (!_isLocked && !_isInPip && _errorMessage == null)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragStart: (details) {
                final screenWidth = MediaQuery.of(context).size.width;
                final dx = details.globalPosition.dx;
                if (dx < screenWidth * 0.35) {
                  _gestureType = 'brightness';
                  _initialFocalPoint = details.globalPosition;
                } else if (dx > screenWidth * 0.65) {
                  _gestureType = 'volume';
                  _initialFocalPoint = details.globalPosition;
                } else {
                  _gestureType = null;
                }
              },
              onVerticalDragUpdate: (details) {
                if (_gestureType == null) return;
                final delta = _initialFocalPoint.dy - details.globalPosition.dy;
                final screenHeight = MediaQuery.of(context).size.height;
                final change = delta / (screenHeight / 2);
                if (_gestureType == 'brightness') {
                  _setBrightness(_brightnessValue + change);
                } else if (_gestureType == 'volume') {
                  _setVolume(_volumeValue + change);
                }
                _initialFocalPoint = details.globalPosition;
              },
              onVerticalDragEnd: (details) {
                _gestureType = null;
              },
              child: const SizedBox.expand(),
            ),
          ),
        // 锁头按钮（横屏时右侧中间，距离右边16px）
        if (MediaQuery.of(context).orientation == Orientation.landscape &&
            _showControls &&
            !_isInPip)
          Positioned(
            right: 16,
            top: MediaQuery.of(context).size.height / 2 - 28,
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _isLocked = !_isLocked;
                  if (_isLocked) {
                    _showControls = false;
                  }
                });
              },
              child: CircleAvatar(
                radius: 28,
                backgroundColor: Colors.black.withValues(alpha: 0.5),
                child: Icon(
                  _isLocked ? AppIcons.unlock : AppIcons.lock,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            ),
          ),
        // 顶部控制栏（只显示顶部一行）
        if (!_isLocked &&
            _showControls &&
            !_isLoading &&
            !_isInPip &&
            _errorMessage == null)
          Positioned(top: 0, left: 0, right: 0, child: _buildPlayerTopBar()),
        // 暂停广告（非侵入式，小窗）
        if (AdsConfig.adPlayerPauseAdEnabled &&
            !_isLocked &&
            _showControls &&
            !_isLoading &&
            !_isInPip &&
            _errorMessage == null &&
            hasPlayer &&
            !(_videoPlayerController?.value.isPlaying ?? true) &&
            !(_videoPlayerController?.value.isCompleted ?? false))
          Positioned(
            right: 12,
            bottom: 96,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                color: Colors.black26,
                width: 180,
                height: 120,
                child: AdsManager.instance.nativeAdWidget(viewWidth: 180, viewHeight: 120),
              ),
            ),
          ),
        // 底部控制栏（横屏两行/竖屏一行）
        if (!_isLocked &&
            _showControls &&
            !_isLoading &&
            !_isInPip &&
            _errorMessage == null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnimatedPadding(
              duration: Duration(milliseconds: 200),
              padding: EdgeInsets.only(bottom: 0),
              child: _buildPlayerBottomBar(),
            ),
          ),
        // 隐藏时底部进度条
        if (!_isLocked &&
            !_showControls &&
            !_isLoading &&
            !_isInPip &&
            _errorMessage == null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ClipRRect(
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(8)),
              child: LinearProgressIndicator(
                value: _videoProgress,
                backgroundColor: Colors.black.withValues(alpha: 0.15),
                valueColor: AlwaysStoppedAnimation<Color>(_primaryColor),
                minHeight: 3,
              ),
            ),
          ),
        // 长按2倍速提示
        if (_showSpeedTip && _speedTipAnim != null)
          Positioned(
            top: 16,
            left: 0,
            right: 0,
            child: Builder(
              builder: (context) {
                final isLandscape =
                    MediaQuery.of(context).orientation == Orientation.landscape;
                final double fontSize = isLandscape ? 18 : 15;
                final EdgeInsets padding = isLandscape
                    ? EdgeInsets.symmetric(horizontal: 16, vertical: 8)
                    : EdgeInsets.symmetric(horizontal: 8, vertical: 5);
                final double borderRadius = isLandscape ? 18 : 14;
                return FadeTransition(
                  opacity: _speedTipAnim!,
                  child: ScaleTransition(
                    scale: _speedTipAnim!,
                    child: Center(
                      child: Container(
                        padding: padding,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(borderRadius),
                        ),
                        child: Text(
                          '2倍加速中',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: fontSize,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  // 新增：顶部控制栏（原Column顶部一行）1
  Widget _buildPlayerTopBar() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent],
        ),
      ),
      child: Row(
        children: [
          if (!_isFullScreen)
            IconButton(
              icon: const Icon(AppIcons.back, color: Colors.white, size: 22),
              onPressed: () {
                Navigator.of(context).pop();
              },
              splashRadius: 22,
            ),
          Expanded(
            child: Text(
              _videoDetail?['vod_name'] ?? '',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
                shadows: [
                  Shadow(
                    color: Colors.black54,
                    blurRadius: 6,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // TV / PC 是接收端，不显示发送端入口；只有手机/平板可以搜索设备。
          if (isMobilePlatform && !false && !_isFirstPlay)
            IconButton(
              icon: Icon(AppIcons.cast, size: 24, color: Colors.white),
              tooltip: '投屏',
              onPressed: _showCastScreenPopup,
              splashRadius: 22,
            ),
          if (!_isFirstPlay)
            IconButton(
              icon: Icon(AppIcons.pip, size: 24, color: Colors.white),
              tooltip: '画中画',
              onPressed: _enterPip,
              splashRadius: 22,
            ),
          // 新增"更多"按钮，仅横屏显示
          if (MediaQuery.of(context).orientation == Orientation.landscape)
            IconButton(
              icon: Icon(AppIcons.more, size: 24, color: Colors.white),
              onPressed: _showLandscapeAspectRatioPopup,
              splashRadius: 22,
            ),
          if (MediaQuery.of(context).orientation == Orientation.landscape)
            Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center, // 关键：让内容紧凑居1
              children: [
                if (MediaQuery.of(context).orientation == Orientation.landscape)
                  SizedBox(
                    width: 36,
                    height: 40,
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: Icon(
                            _getBatteryIcon(),
                            size: 24,
                            color: Colors.white,
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          child: Text(
                            _currentTime,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              shadows: [
                                Shadow(
                                  color: Colors.black.withValues(alpha: 0.5),
                                  blurRadius: 2,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  // 新增：底部控制栏（横屏两行/竖屏一行）1
  Widget _buildPlayerBottomBar() {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    if (_videoPlayerController == null) {
      return SizedBox.shrink();
    }
    if (isLandscape) {
      return ValueListenableBuilder<PlayerValue>(
        valueListenable: _videoPlayerController!,
        builder: (context, value, child) {
          final position = value.position;
          final duration = value.duration;
          final isPlaying = value.isPlaying;
          final progress = duration.inMilliseconds > 0
              ? (position.inMilliseconds / duration.inMilliseconds).clamp(
                  0.0,
                  1.0,
                )
              : 0.0;
          final shownProgress = _isDraggingProgress ? _dragProgress : progress;
          final shownPositionMs = _isDraggingProgress
              ? (duration.inMilliseconds * _dragProgress).round()
              : position.inMilliseconds;
          return Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.7),
                  Colors.transparent,
                ],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 第一行：时间+进度条+总时长
                Row(
                  children: [
                    Text(
                      _formatDurationHMS(shownPositionMs),
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 2,
                          thumbShape: RoundSliderThumbShape(
                            enabledThumbRadius: 6,
                          ),
                          overlayShape: RoundSliderOverlayShape(
                            overlayRadius: 12,
                          ),
                        ),
                        child: Slider(
                          value: shownProgress.clamp(0.0, 1.0),
                          onChangeStart: duration.inMilliseconds > 0
                              ? (v) {
                                  setState(() {
                                    _isDraggingProgress = true;
                                    _dragProgress = v.clamp(0.0, 1.0);
                                  });
                                }
                              : null,
                          onChanged: duration.inMilliseconds > 0
                              ? (v) {
                                  setState(() {
                                    _dragProgress = v.clamp(0.0, 1.0);
                                  });
                                }
                              : null,
                          onChangeEnd: duration.inMilliseconds > 0
                              ? (v) {
                                  final seekTo =
                                      (duration.inMilliseconds *
                                              v.clamp(0.0, 1.0))
                                          .round();
                                  _videoPlayerController?.seekTo(
                                    Duration(milliseconds: seekTo),
                                  );
                                  setState(() {
                                    _isDraggingProgress = false;
                                    _dragProgress = v.clamp(0.0, 1.0);
                                  });
                                }
                              : null,
                          activeColor: _primaryColor,
                          inactiveColor: Colors.white24,
                        ),
                      ),
                    ),
                    Text(
                      _formatDurationHMS(duration.inMilliseconds),
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ],
                ),
                SizedBox(height: 0),
                // 第二行：功能按钮（复用原有Row）
                _buildPlayerControlsRow(
                  isPlaying,
                  position,
                  duration,
                  progress,
                ),
              ],
            ),
          );
        },
      );
    }
    // 竖屏也用ValueListenableBuilder
    return ValueListenableBuilder<PlayerValue>(
      valueListenable: _videoPlayerController!,
      builder: (context, value, child) {
        final position = value.position;
        final duration = value.duration;
        final isPlaying = value.isPlaying;
        final progress = duration.inMilliseconds > 0
            ? (position.inMilliseconds / duration.inMilliseconds).clamp(
                0.0,
                1.0,
              )
            : 0.0;
        final shownProgress = _isDraggingProgress ? _dragProgress : progress;
        final shownPositionMs = _isDraggingProgress
            ? (duration.inMilliseconds * _dragProgress).round()
            : position.inMilliseconds;
        return Container(
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent],
            ),
          ),
          child: Row(
            children: [
              // 上一集
              IconButton(
                icon: const Icon(
                  Icons.skip_previous_rounded,
                  size: 22,
                  color: Colors.white,
                ),
                onPressed:
                    (_currentPlayFromIndex < _playUrlsList.length &&
                        _currentEpisodeIndex > 0)
                    ? () => _switchEpisode(_currentEpisodeIndex - 1)
                    : null,
                splashRadius: 22,
                tooltip: '上一集',
              ),
              // 播放/暂停
              IconButton(
                icon: Icon(
                  isPlaying ? AppIcons.pause : AppIcons.play,
                  size: 24,
                  color: Colors.white,
                ),
                onPressed: () {
                  if (isPlaying) {
                    _videoPlayerController?.pause();
                  } else {
                    _videoPlayerController?.play();
                  }
                },
                splashRadius: 22,
                tooltip: isPlaying ? '暂停' : '播放',
              ),
              // 下一集
              IconButton(
                icon: const Icon(
                  Icons.skip_next_rounded,
                  size: 22,
                  color: Colors.white,
                ),
                onPressed:
                    (_currentPlayFromIndex < _playUrlsList.length &&
                        _currentEpisodeIndex + 1 <
                            _playUrlsList[_currentPlayFromIndex].length)
                    ? () => _switchEpisode(_currentEpisodeIndex + 1)
                    : null,
                splashRadius: 22,
                tooltip: '下一集',
              ),
              // 已播放时间
              Text(
                _formatDurationHMS(shownPositionMs),
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
              // 进度条
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 2,
                    thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape: RoundSliderOverlayShape(overlayRadius: 12),
                  ),
                  child: Slider(
                    value: shownProgress.clamp(0.0, 1.0),
                    onChangeStart: duration.inMilliseconds > 0
                        ? (v) {
                            setState(() {
                              _isDraggingProgress = true;
                              _dragProgress = v.clamp(0.0, 1.0);
                            });
                          }
                        : null,
                    onChanged: duration.inMilliseconds > 0
                        ? (v) {
                            setState(() {
                              _dragProgress = v.clamp(0.0, 1.0);
                            });
                          }
                        : null,
                    onChangeEnd: duration.inMilliseconds > 0
                        ? (v) {
                            final seekTo =
                                (duration.inMilliseconds * v.clamp(0.0, 1.0))
                                    .round();
                            _videoPlayerController?.seekTo(
                              Duration(milliseconds: seekTo),
                            );
                            setState(() {
                              _isDraggingProgress = false;
                              _dragProgress = v.clamp(0.0, 1.0);
                            });
                          }
                        : null,
                    activeColor: _primaryColor,
                    inactiveColor: Colors.white24,
                  ),
                ),
              ),
              // 总时长
              Text(
                _formatDurationHMS(duration.inMilliseconds),
                style: TextStyle(color: Colors.white, fontSize: 12),
              ),
              // 全屏
              IconButton(
                icon: Icon(
                  _isFullScreen ? AppIcons.fullscreenExit : AppIcons.fullscreen,
                  size: 24,
                  color: Colors.white,
                ),
                onPressed: _toggleFullScreen,
                splashRadius: 22,
              ),
            ],
          ),
        );
      },
    );
  }

  // 新增：横屏底部功能按钮行（原横屏第二行Row）
  Widget _buildPlayerControlsRow(
    bool isPlaying,
    Duration position,
    Duration duration,
    double progress,
  ) {
    return AnimatedPadding(
      duration: Duration(milliseconds: 200),
      padding: EdgeInsets.only(bottom: 0),
      child: Row(
        children: [
          // 上一集
          IconButton(
            icon: const Icon(AppIcons.skipPrev, size: 22, color: Colors.white),
            onPressed:
                (_currentPlayFromIndex < _playUrlsList.length &&
                    _currentEpisodeIndex > 0)
                ? () => _switchEpisode(_currentEpisodeIndex - 1)
                : null,
            splashRadius: 22,
            tooltip: '上一集',
          ),
          // 播放/暂停
          IconButton(
            icon: Icon(
              isPlaying ? AppIcons.pause : AppIcons.play,
              size: 24,
              color: Colors.white,
            ),
            onPressed: () {
              if (isPlaying) {
                _videoPlayerController?.pause();
              } else {
                _videoPlayerController?.play();
              }
            },
            splashRadius: 22,
            tooltip: isPlaying ? '暂停' : '播放',
          ),
          // 下一集
          IconButton(
            icon: const Icon(AppIcons.skipNext, size: 22, color: Colors.white),
            onPressed:
                (_currentPlayFromIndex < _playUrlsList.length &&
                    _currentEpisodeIndex + 1 <
                        _playUrlsList[_currentPlayFromIndex].length)
                ? () => _switchEpisode(_currentEpisodeIndex + 1)
                : null,
            splashRadius: 22,
            tooltip: '下一集',
          ),
          // 弹幕显示开关
          IconButton(
            icon: Icon(
              _danmakuEnabled ? AppIcons.danmakuOn : AppIcons.danmakuOff,
              size: 24,
              color: Colors.white,
            ),
            tooltip:
                _danmakuErrorMessage ?? (_isLoadingDanmaku ? '弹幕加载中' : '弹幕开关'),
            onPressed: _toggleDanmaku,
            splashRadius: 22,
          ),
          // 中间弹幕设置+输入框（用Expanded包裹）或Spacer
          if (_danmakuEnabled)
            Expanded(
              child: Row(
                children: [
                  // 弹幕设置
                  // 弹幕设置
                  IconButton(
                    icon: Icon(
                      AppIcons.danmakuSettings,
                      size: 24,
                      color: Colors.white,
                    ),
                    onPressed: _danmakuEnabled
                        ? _showLandscapeDanmakuSettingPopup
                        : null,
                    splashRadius: 22,
                  ),
                  // 输入框
                  Expanded(
                    child: Container(
                      height: 32,
                      margin: EdgeInsets.symmetric(horizontal: 4),
                      child: TextField(
                        controller: _danmakuInputController,
                        enabled: _danmakuEnabled,
                        style: TextStyle(color: Colors.white, fontSize: 13),
                        decoration: InputDecoration(
                          hintText: '发送弹幕',
                          hintStyle: TextStyle(
                            color: Colors.white54,
                            fontSize: 13,
                          ),
                          filled: true,
                          fillColor: Colors.black26,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 0,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              AppIcons.sendHorizontal,
                              color: Colors.white,
                              size: 18,
                            ),
                            onPressed: _danmakuEnabled
                                ? () =>
                                      _sendDanmaku(_danmakuInputController.text)
                                : null,
                          ),
                        ),
                        onTap: () {
                          setState(() {
                            _showControls = true;
                          });
                        },
                        onSubmitted: _danmakuEnabled
                            ? (text) => _sendDanmaku(text)
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            const Spacer(),
          // 右侧功能按钮组
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 倍速按钮（只显示"倍速"二字，点击弹出右侧倍速选择弹窗）0
              TextButton(
                onPressed: _showPlaybackSpeedPopup,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size(0, 40),
                ),
                child: Text(
                  '倍速',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              // 选集按钮
              TextButton(
                onPressed: _showPlaySourcePopup,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size(0, 40),
                ),
                child: Text(
                  '选集',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              // 全屏
              IconButton(
                icon: Icon(
                  _isFullScreen ? AppIcons.fullscreenExit : AppIcons.fullscreen,
                  size: 20,
                  color: Colors.white,
                ),
                onPressed: _toggleFullScreen,
                splashRadius: 22,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 构建内容区域
}
