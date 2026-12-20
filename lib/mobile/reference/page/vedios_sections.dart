part of 'vedios.dart';

extension _VideoDetailPageSections on _VideoDetailPageState {
  Widget _buildComments() {
    late final Widget list;

    if (_isLoadingComments) {
      list = Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(_primaryColor),
          ),
        ),
      );
    } else if (_commentErrorMessage != null) {
      list = Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(
            _commentErrorMessage!,
            style: TextStyle(color: Colors.red),
          ),
        ),
      );
    } else if (_commentList.isEmpty) {
      list = Center(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text('暂无评论', style: TextStyle(color: _secondaryTextColor)),
        ),
      );
    } else {
      list = ListView.builder(
        shrinkWrap: true,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _commentList.length + (_commentHasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _commentList.length) {
            if (!_loadingMoreComments) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _fetchComments(loadMore: true);
              });
            }
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          if (_commentHasMore &&
              !_loadingMoreComments &&
              index == _commentList.length - 1) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _fetchComments(loadMore: true);
            });
          }
          final comment = _commentList[index] is Map
              ? Map<String, dynamic>.from(_commentList[index] as Map)
              : <String, dynamic>{};
          final portraitUrl = MobileApi.instance.imageUrl(
            (comment['user_portrait'] ??
                    comment['user_avatar'] ??
                    comment['avatar'] ??
                    '')
                .toString(),
          );
          final name =
              (comment['comment_name'] ??
                      comment['user_name'] ??
                      comment['user_nick_name'] ??
                      comment['nickname'] ??
                      '匿名用户')
                  .toString()
                  .trim()
                  .isEmpty
              ? '匿名用户'
              : (comment['comment_name'] ??
                        comment['user_name'] ??
                        comment['user_nick_name'] ??
                        comment['nickname'] ??
                        '匿名用户')
                    .toString();
          final content = (comment['comment_content'] ?? '').toString();
          final time = _formatCommentTime(
            int.tryParse((comment['comment_time'] ?? 0).toString()) ?? 0,
          );
          final commentId =
              int.tryParse((comment['comment_id'] ?? 0).toString()) ?? 0;
          final repliesRaw = comment['replies'];
          final replies = repliesRaw is List ? repliesRaw : const [];

          Widget avatar() {
            final has = portraitUrl.isNotEmpty && portraitUrl != 'null';
            return CircleAvatar(
              radius: 18,
              backgroundColor: Colors.grey.withValues(alpha: 0.2),
              backgroundImage: has
                  ? CachedNetworkImageProvider(portraitUrl)
                  : null,
              onBackgroundImageError: has ? (_, __) {} : null,
              child: has
                  ? null
                  : const Icon(
                      Icons.person,
                      size: 18,
                      color: Color(0xFF9CA3AF),
                    ),
            );
          }

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                avatar(),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              style: TextStyle(
                                fontSize: 13,
                                color: _secondaryTextColor,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 12,
                              color: _secondaryTextColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          setState(() {
                            _replyToCommentId = commentId;
                            _replyToName = name;
                          });
                          FocusScope.of(context)
                              .requestFocus(_commentFocusNode);
                        },
                        child: SizedBox(
                          width: double.infinity,
                          child: Text(
                            content,
                            style: const TextStyle(fontSize: 14, height: 1.4),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _replyToCommentId = commentId;
                                _replyToName = name;
                              });
                              FocusScope.of(context)
                                  .requestFocus(_commentFocusNode);
                            },
                            child: Text(
                              '回复',
                              style: TextStyle(
                                fontSize: 12,
                                color: _secondaryTextColor,
                              ),
                            ),
                          ),
                          const Spacer(),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () async {
                              if (commentId <= 0) return;
                              final liked = comment['_liked_local'] == true;
                              if (liked) return;
                              final up =
                                  int.tryParse(
                                    (comment['comment_up'] ??
                                            comment['up'] ??
                                            0)
                                        .toString(),
                                  ) ??
                                  0;
                              setState(() {
                                comment['_liked_local'] = true;
                                comment['comment_up'] = up + 1;
                              });
                              try {
                                await MobileApi.instance.likeComment(commentId);
                              } catch (_) {
                                if (!mounted) return;
                                setState(() {
                                  comment['_liked_local'] = false;
                                  comment['comment_up'] = up;
                                });
                              }
                            },
                            child: Builder(
                              builder: (context) {
                                final liked = comment['_liked_local'] == true;
                                final up =
                                    int.tryParse(
                                      (comment['comment_up'] ??
                                              comment['up'] ??
                                              0)
                                          .toString(),
                                    ) ??
                                    0;
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      liked
                                          ? Icons.favorite_rounded
                                          : Icons.favorite_border_rounded,
                                      size: 16,
                                      color: liked
                                          ? const Color(0xFFFF4D6A)
                                          : _secondaryTextColor,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      up > 0 ? '$up' : '点赞',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: liked
                                            ? const Color(0xFFFF4D6A)
                                            : _secondaryTextColor,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                      if (replies.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(top: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.grey.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final r in replies.take(3))
                                Builder(
                                  builder: (context) {
                                    final rm = r is Map
                                        ? Map<String, dynamic>.from(r)
                                        : <String, dynamic>{};
                                    final rnameRaw =
                                        (rm['comment_name'] ??
                                                rm['user_name'] ??
                                                rm['user_nick_name'] ??
                                                rm['nickname'] ??
                                                '匿名用户')
                                            .toString()
                                            .trim();
                                    final rname = rnameRaw.isEmpty
                                        ? '匿名用户'
                                        : rnameRaw;
                                    final rcontent =
                                        (rm['comment_content'] ?? '')
                                            .toString();
                                    final rid =
                                        int.tryParse(
                                          (rm['comment_id'] ?? 0).toString(),
                                        ) ??
                                        0;
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: GestureDetector(
                                        onTap: () {
                                          setState(() {
                                            _replyToCommentId = rid > 0
                                                ? rid
                                                : commentId;
                                            _replyToName = rname;
                                          });
                                          FocusScope.of(context)
                                              .requestFocus(_commentFocusNode);
                                        },
                                        child: RichText(
                                          text: TextSpan(
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurface,
                                            ),
                                            children: [
                                              TextSpan(
                                                text: '$rname：',
                                                style: TextStyle(
                                                  color: _secondaryTextColor,
                                                ),
                                              ),
                                              TextSpan(text: rcontent),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              if (replies.length > 3)
                                GestureDetector(
                                  onTap: () => _showRepliesSheet(comment),
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      '共${replies.length}条回复 >',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.blueAccent,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    return Column(
      children: [
        Expanded(child: list),
        _buildDetailCommentInputBar(),
      ],
    );
  }

  void _showRepliesSheet(Map<String, dynamic> comment) {
    final repliesRaw = comment['replies'];
    final replies = repliesRaw is List ? repliesRaw : const [];
    final nameRaw =
        (comment['comment_name'] ??
                comment['user_name'] ??
                comment['user_nick_name'] ??
                comment['nickname'] ??
                '匿名用户')
            .toString()
            .trim();
    final name = nameRaw.isEmpty ? '匿名用户' : nameRaw;
    final content = (comment['comment_content'] ?? '').toString();
    final time = _formatCommentTime(
      int.tryParse((comment['comment_time'] ?? 0).toString()) ?? 0,
    );
    final portraitUrl = MobileApi.instance.imageUrl(
      (comment['user_portrait'] ??
              comment['user_avatar'] ??
              comment['avatar'] ??
              '')
          .toString(),
    );
    final commentId =
        int.tryParse((comment['comment_id'] ?? 0).toString()) ?? 0;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.75,
          decoration: BoxDecoration(
            color: Theme.of(ctx).brightness == Brightness.dark
                ? const Color(0xFF1E2230)
                : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[400],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '讨论详情',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: CircleAvatar(
                  backgroundImage:
                      (portraitUrl.startsWith('http://') ||
                          portraitUrl.startsWith('https://'))
                      ? CachedNetworkImageProvider(portraitUrl)
                      : null,
                  child:
                      (portraitUrl.startsWith('http://') ||
                          portraitUrl.startsWith('https://'))
                      ? null
                      : const Icon(Icons.person),
                ),
                title: Text(name),
                subtitle: Text(content),
                trailing: Text(
                  time,
                  style: TextStyle(fontSize: 12, color: _secondaryTextColor),
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  itemCount: replies.length,
                  itemBuilder: (context, i) {
                    final rm = replies[i] is Map
                        ? Map<String, dynamic>.from(replies[i] as Map)
                        : <String, dynamic>{};
                    final rnameRaw =
                        (rm['comment_name'] ??
                                rm['user_name'] ??
                                rm['user_nick_name'] ??
                                rm['nickname'] ??
                                '匿名用户')
                            .toString()
                            .trim();
                    final rname = rnameRaw.isEmpty ? '匿名用户' : rnameRaw;
                    final rcontent = (rm['comment_content'] ?? '').toString();
                    final rtime = _formatCommentTime(
                      int.tryParse((rm['comment_time'] ?? 0).toString()) ?? 0,
                    );
                    final rportrait = MobileApi.instance.imageUrl(
                      (rm['user_portrait'] ??
                              rm['user_avatar'] ??
                              rm['avatar'] ??
                              '')
                          .toString(),
                    );
                    final rid =
                        int.tryParse((rm['comment_id'] ?? 0).toString()) ?? 0;
                    return ListTile(
                      leading: CircleAvatar(
                        radius: 16,
                        backgroundImage:
                            (rportrait.startsWith('http://') ||
                                rportrait.startsWith('https://'))
                            ? CachedNetworkImageProvider(rportrait)
                            : null,
                        child:
                            (rportrait.startsWith('http://') ||
                                rportrait.startsWith('https://'))
                            ? null
                            : const Icon(Icons.person, size: 16),
                      ),
                      title: Text(rname),
                      subtitle: Text(rcontent),
                      trailing: Text(
                        rtime,
                        style: TextStyle(
                          fontSize: 12,
                          color: _secondaryTextColor,
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() {
                          _replyToCommentId = rid > 0 ? rid : commentId;
                          _replyToName = rname;
                        });
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) {
                            FocusScope.of(context)
                                .requestFocus(_commentFocusNode);
                          }
                        });
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 评论页底部输入框
  Widget _buildDetailCommentInputBar() {
    final hint = _replyToName != null && _replyToName!.isNotEmpty
        ? '回复 @$_replyToName'
        : '发表你的评论...';
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.transparent,
          border: Border(
            top: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_replyToName != null && _replyToName!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '回复 @$_replyToName',
                          style: TextStyle(
                            fontSize: 12,
                            color: _secondaryTextColor,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _replyToCommentId = null;
                            _replyToName = null;
                          });
                          _commentFocusNode.unfocus();
                        },
                        child: Icon(
                          Icons.close,
                          size: 16,
                          color: _secondaryTextColor,
                        ),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commentInputController,
                      focusNode: _commentFocusNode,
                      maxLines: 1,
                      textInputAction: TextInputAction.send,
                      decoration: glassInputDecoration(context, hint),
                      onSubmitted: (_) => _submitDetailComment(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _isSubmittingComment
                        ? null
                        : _submitDetailComment,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primaryColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    child: _isSubmittingComment
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('发送'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 提交当前详情页评论
  Future<void> _submitDetailComment() async {
    final content = _commentInputController.text.trim();
    if (content.isEmpty) return;
    if (UserStore().user == null) {
      Navigator.of(context).push(GlassPageRoute(page: const LoginPage()));
      return;
    }

    setState(() => _isSubmittingComment = true);
    try {
      await MobileApi.instance.addComment(
        widget.vodId,
        content,
        mid: widget.mid,
        pid: _replyToCommentId ?? 0,
      );
      if (!mounted) return;
      _commentInputController.clear();
      setState(() {
        _replyToCommentId = null;
        _replyToName = null;
      });
      _fetchComments();
      _reportTaskProgress('post_comment');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('评论发表失败: $e')));
    } finally {
      if (mounted) setState(() => _isSubmittingComment = false);
    }
  }

  // 构建相关推荐
  Widget _buildRelatedVideos() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1A1D2E) : Colors.white;
    final titleColor = isDark ? Colors.white : Colors.black;
    return Container(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              '相关推荐',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: titleColor,
              ),
            ),
          ),

          const SizedBox(height: 0),
          VideoStreaming(
            currentVideoId: _videoDetail?['vod_id'] != null
                ? int.tryParse(_videoDetail!['vod_id'].toString())
                : null,
            typeId: _videoDetail?['type_id'] != null
                ? int.tryParse(_videoDetail!['type_id'].toString())
                : null,
          ),
        ],
      ),
    );
  }

  Future<void> _fetchCommentAndReviewCounts() async {
    try {
      final c = await MobileApi.instance.fetchComments(
        widget.vodId,
        page: 1,
        limit: 1,
      );
      if (!mounted) return;
      setState(() => _commentTotal = c.total);
    } catch (_) {}
    try {
      final r = await MobileApi.instance.fetchReviews(
        widget.vodId,
        page: 1,
        limit: 1,
      );
      if (!mounted) return;
      setState(() => _reviewTotal = r.total);
    } catch (_) {}
  }

  // 格式化评论时间
  String _formatCommentTime(int timestamp) {
    final dateTime = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inDays > 0) {
      return '${difference.inDays}天前';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}小时前';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}分钟前';
    } else {
      return '刚刚';
    }
  }

  /// 上报任务进度；未登录或接口失败静默忽略。
  void _reportTaskProgress(String action) {
    if (UserStore().user == null && !Session.instance.isLoggedIn) {
      return;
    }
    _apiManager.reportTask(action).catchError((_) {});
  }

  // 添加必要的方法
  void _togglePlay() {
    if (_videoPlayerController != null &&
        _videoPlayerController!.value.isInitialized) {
      if (_isPlaying) {
        _videoPlayerController!.pause();
        if (!isDesktopPlatform) WakelockPlus.disable();
      } else {
        _videoPlayerController!.play();
        if (!isDesktopPlatform) WakelockPlus.enable();
      }
      setState(() {
        _isPlaying = !_isPlaying;
      });
      return;
    }
    // 未初始化时，触发首次播放
    _startPlayback();
  }

  void _toggleFullScreen() async {
    final next = !_isFullScreen;
    setState(() {
      _isFullScreen = next;
    });

    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      // Desktop: fullscreen is handled by the in-app layout state.
      return;
    }

    if (next) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  String _formatDurationHMS(int milliseconds) {
    final duration = Duration(milliseconds: milliseconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);

    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    } else {
      return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
  }

  // 新增：画面设置弹窗
  void _showLandscapeAspectRatioPopup() {
    showGeneralDialog(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: true,
      barrierLabel: '关闭',
      transitionDuration: const Duration(milliseconds: 250),
      transitionBuilder: (context, anim1, anim2, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: anim1, curve: Curves.easeOut)),
          child: child,
        );
      },
      pageBuilder: (context, anim1, anim2) {
        final popupWidth = MediaQuery.of(context).size.width * 0.42;
        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: Colors.transparent,
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(24),
                bottomLeft: Radius.circular(24),
              ),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  width: popupWidth.clamp(300.0, 420.0),
                  height: double.infinity,
                  color: Colors.black.withValues(alpha: 0.78),
                  child: StatefulBuilder(
                    builder: (ctx, setSheet) {
                      Widget section(String title, Widget child) => Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                            child,
                          ],
                        ),
                      );
                      Widget chip(
                        String label,
                        bool selected,
                        VoidCallback onTap,
                      ) => GestureDetector(
                        onTap: onTap,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? _primaryColor
                                : Colors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: selected
                                  ? _primaryColor
                                  : Colors.white.withValues(alpha: 0.18),
                            ),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              color: selected ? Colors.white : Colors.white70,
                              fontSize: 13,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      );
                      return SafeArea(
                        left: false,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    '播放设置',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => Navigator.pop(ctx),
                                  child: const Icon(
                                    Icons.close,
                                    color: Colors.white70,
                                    size: 22,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Divider(color: Colors.white24, height: 1),
                            const SizedBox(height: 14),
                            section(
                              '画面比例',
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final e in const [
                                    ('适应', AspectRatioMode.auto),
                                    ('铺满', AspectRatioMode.cover),
                                    ('拉伸', AspectRatioMode.stretch),
                                    ('16:9', AspectRatioMode.ratio16_9),
                                    ('9:16', AspectRatioMode.ratio9_16),
                                    ('4:3', AspectRatioMode.ratio4_3),
                                  ])
                                    chip(e.$1, _aspectRatioMode == e.$2, () {
                                      setState(() => _aspectRatioMode = e.$2);
                                      setSheet(() {});
                                      _updatePlayerAspectRatio();
                                    }),
                                ],
                              ),
                            ),
                            section(
                              '播放倍数',
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final speed in _speedOptions)
                                    chip(
                                      '${speed}x',
                                      _playbackSpeed == speed,
                                      () async {
                                        if (_videoPlayerController != null &&
                                            _videoPlayerController!
                                                .value
                                                .isInitialized) {
                                          await _videoPlayerController!
                                              .setPlaybackSpeed(speed);
                                          setState(() {
                                            _playbackSpeed = speed;
                                            _danmakuDuration =
                                                _danmakuDurationOrigin / speed;
                                            _updateDanmakuOption(
                                              duration: _danmakuDuration,
                                            );
                                          });
                                          setSheet(() {});
                                        }
                                      },
                                    ),
                                ],
                              ),
                            ),
                            section(
                              '长按倍速',
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final speed in _speedOptions)
                                    chip(
                                      '${speed}x',
                                      _longPressSpeed == speed,
                                      () {
                                        setState(() => _longPressSpeed = speed);
                                        setSheet(() {});
                                      },
                                    ),
                                ],
                              ),
                            ),
                            section(
                              '片头片尾',
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Expanded(
                                        child: Text(
                                          '跳过片头片尾',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                      Switch.adaptive(
                                        value: _skipIntroOutroEnabled,
                                        activeColor: _primaryColor,
                                        onChanged: (v) {
                                          setState(() {
                                            _skipIntroOutroEnabled = v;
                                            _skipAppliedForCurrentEpisode =
                                                false;
                                            _outroSkipTriggered = false;
                                          });
                                          _saveSkipSettings();
                                          setSheet(() {});
                                        },
                                      ),
                                    ],
                                  ),
                                  const Text(
                                    '开启后对本剧所有集数生效，其他剧不变',
                                    style: TextStyle(
                                      color: Colors.white54,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _skipNumberField(
                                          '片头(秒)',
                                          _introSeconds,
                                          (v) {
                                            _introSeconds = v;
                                            _skipAppliedForCurrentEpisode =
                                                false;
                                            _saveSkipSettings();
                                            setSheet(() {});
                                            setState(() {});
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: _skipNumberField(
                                          '片尾(秒)',
                                          _outroSeconds,
                                          (v) {
                                            _outroSeconds = v;
                                            _outroSkipTriggered = false;
                                            _saveSkipSettings();
                                            setSheet(() {});
                                            setState(() {});
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            section(
                              '定时关闭',
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  chip('关闭', _sleepTimerMode == 'off', () {
                                    setState(_cancelSleepTimer);
                                    setSheet(() {});
                                  }),
                                  chip('30分钟', _sleepTimerMode == '30', () {
                                    setState(() {
                                      _sleepTimerMode = '30';
                                      _startSleepTimer(
                                        duration: const Duration(minutes: 30),
                                      );
                                    });
                                    setSheet(() {});
                                  }),
                                  chip('60分钟', _sleepTimerMode == '60', () {
                                    setState(() {
                                      _sleepTimerMode = '60';
                                      _startSleepTimer(
                                        duration: const Duration(minutes: 60),
                                      );
                                    });
                                    setSheet(() {});
                                  }),
                                  chip('播完关闭', _sleepTimerMode == 'end', () {
                                    setState(() {
                                      _sleepTimerMode = 'end';
                                      _startSleepTimer(endOfVideo: true);
                                    });
                                    setSheet(() {});
                                  }),
                                  chip(
                                    '指定时间',
                                    _sleepTimerMode == 'custom',
                                    () async {
                                      final now = TimeOfDay.now();
                                      final picked = await showTimePicker(
                                        context: context,
                                        initialTime: now,
                                      );
                                      if (picked == null) return;
                                      final dt = DateTime(
                                        DateTime.now().year,
                                        DateTime.now().month,
                                        DateTime.now().day,
                                        picked.hour,
                                        picked.minute,
                                      );
                                      final target = dt.isBefore(DateTime.now())
                                          ? dt.add(const Duration(days: 1))
                                          : dt;
                                      setState(() {
                                        _startSleepTimer(at: target);
                                      });
                                      setSheet(() {});
                                    },
                                  ),
                                ],
                              ),
                            ),
                            if (_sleepTimerMode != 'off')
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '当前：${_sleepTimerLabel()}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _skipNumberField(
    String label,
    int value,
    ValueChanged<int> onChanged,
  ) {
    final ctrl = TextEditingController(text: value.toString());
    return TextField(
      controller: ctrl,
      keyboardType: TextInputType.number,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70),
        enabledBorder: const OutlineInputBorder(
          borderSide: BorderSide(color: Colors.white24),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: _primaryColor),
        ),
        isDense: true,
      ),
      onSubmitted: (v) => onChanged(int.tryParse(v) ?? 0),
      onChanged: (v) => onChanged(int.tryParse(v) ?? 0),
    );
  }

  String get _skipPrefKey => 'skip_intro_outro_${widget.vodId}';

  Future<void> _loadSkipSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool('${_skipPrefKey}_enabled') ?? false;
      final intro = prefs.getInt('${_skipPrefKey}_intro') ?? 0;
      final outro = prefs.getInt('${_skipPrefKey}_outro') ?? 0;
      if (!mounted) return;
      setState(() {
        _skipIntroOutroEnabled = enabled;
        _introSeconds = intro;
        _outroSeconds = outro;
      });
    } catch (_) {}
  }

  Future<void> _saveSkipSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('${_skipPrefKey}_enabled', _skipIntroOutroEnabled);
      await prefs.setInt('${_skipPrefKey}_intro', _introSeconds);
      await prefs.setInt('${_skipPrefKey}_outro', _outroSeconds);
    } catch (_) {}
  }

  void _applyIntroSkipIfNeeded() {
    if (!_skipIntroOutroEnabled || _skipAppliedForCurrentEpisode) return;
    final c = _videoPlayerController;
    if (c == null || !c.value.isInitialized) return;
    final pos = c.value.position.inSeconds;
    if (_introSeconds > 0 && pos < _introSeconds) {
      _skipAppliedForCurrentEpisode = true;
      c.seekTo(Duration(seconds: _introSeconds));
    } else if (pos >= _introSeconds) {
      _skipAppliedForCurrentEpisode = true;
    }
  }

  void _applyOutroSkipIfNeeded() {
    if (!_skipIntroOutroEnabled || _outroSeconds <= 0 || _outroSkipTriggered)
      return;
    final c = _videoPlayerController;
    if (c == null || !c.value.isInitialized) return;
    final dur = c.value.duration.inSeconds;
    final pos = c.value.position.inSeconds;
    if (dur <= 0) return;
    final remaining = dur - pos;
    if (remaining <= _outroSeconds && remaining > 2) {
      _outroSkipTriggered = true;
      if (_playUrlsList.isNotEmpty &&
          _currentPlayFromIndex < _playUrlsList.length) {
        final nextIndex = _currentEpisodeIndex + 1;
        if (nextIndex < _playUrlsList[_currentPlayFromIndex].length) {
          _switchEpisode(nextIndex);
        }
      }
    }
  }

  void _cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerAt = null;
    _sleepTimerMode = 'off';
  }

  void _startSleepTimer({
    Duration? duration,
    DateTime? at,
    bool endOfVideo = false,
  }) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerAt = null;
    if (endOfVideo) {
      _sleepTimerMode = 'end';
      return;
    }
    if (at != null) {
      _sleepTimerMode = 'custom';
      _sleepTimerAt = at;
      duration = at.difference(DateTime.now());
    }
    if (duration == null || duration.isNegative) return;
    _sleepTimer = Timer(duration, () {
      if (!mounted) return;
      _videoPlayerController?.pause();
      setState(() {
        _isPlaying = false;
        _cancelSleepTimer();
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('定时关闭：已暂停播放')));
      }
    });
  }

  String _sleepTimerLabel() {
    switch (_sleepTimerMode) {
      case '30':
        return '30分钟';
      case '60':
        return '60分钟';
      case 'end':
        return '播完关闭';
      case 'custom':
        if (_sleepTimerAt == null) return '指定时间';
        final t = _sleepTimerAt!;
        return '指定 ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      default:
        return '关闭';
    }
  }

  // 新增：根据_aspectRatioMode刷新播放器显示模式
  void _updatePlayerAspectRatio() {
    if (_videoPlayerController == null) return;
    double aspectRatio = 16 / 9;
    BoxFit fit = BoxFit.contain;
    switch (_aspectRatioMode) {
      case AspectRatioMode.auto:
        aspectRatio = _videoPlayerController!.value.aspectRatio;
        fit = BoxFit.contain;
        break;
      case AspectRatioMode.stretch:
        aspectRatio = _playerHeight > 0
            ? MediaQuery.of(context).size.width / _playerHeight
            : 16 / 9;
        fit = BoxFit.fill;
        break;
      case AspectRatioMode.cover:
        aspectRatio = _videoPlayerController!.value.aspectRatio;
        fit = BoxFit.cover;
        break;
      case AspectRatioMode.ratio16_9:
        aspectRatio = 16 / 9;
        fit = BoxFit.contain;
        break;
      case AspectRatioMode.ratio9_16:
        aspectRatio = 9 / 16;
        fit = BoxFit.contain;
        break;
      case AspectRatioMode.ratio4_3:
        aspectRatio = 4 / 3;
        fit = BoxFit.contain;
        break;
    }
    setState(() {
      _videoAspectRatio = aspectRatio;
      _videoFit = fit;
    });
  }

  Future<void> loadDanmakuFromJson(String path) async {
    String data = await rootBundle.loadString(path);
    var jsonMap = json.decode(data);
    if (jsonMap is Map && jsonMap['comments'] is List) {
      for (var item in jsonMap['comments']) {
        _danmakuController?.addDanmaku(
          DanmakuContentItem(item['m'] ?? '', color: Colors.white),
        );
      }
    }
  }

  // 横屏弹幕设置弹窗
  void _showLandscapeDanmakuSettingPopup() {
    showGeneralDialog(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: true,
      barrierLabel: "关闭",
      transitionDuration: Duration(milliseconds: 250),
      transitionBuilder: (context, anim1, anim2, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: Offset(1, 0),
            end: Offset(0, 0),
          ).animate(CurvedAnimation(parent: anim1, curve: Curves.easeOut)),
          child: child,
        );
      },
      pageBuilder: (context, anim1, anim2) {
        final double popupWidth = MediaQuery.of(context).size.width * 0.45;
        // 离散档位
        final areaValues = [0.0, 0.25, 0.5, 0.75, 1.0];
        final areaLabels = ['0%', '1/4', '1/2', '3/4', '全屏'];
        final sizeValues = [16.0, 17.0, 18.0, 19.0, 20.0, 21.0];
        final sizeLabels = ['16', '17', '18', '19', '20', '21'];
        final strokeValues = [0.8, 1.0, 1.5];
        final strokeLabels = ['纤细', '适中', '粗体'];
        final speedValues = [18.0, 14.0, 10.0, 7.0, 5.0];
        final speedLabels = ['缓慢', '较慢', '适中', '较快', '极快'];
        // 本地变量副本，声明在StatefulBuilder外部
        double areaValue = _danmakuLineHeight; // 用作显示区域，实际可映射到弹幕区域参数
        double sizeValue = _danmakuFontSize;
        double strokeValue = _danmakuStrokeWidth;
        double speedValue = _danmakuDuration;
        double opacity = _danmakuOpacity;
        bool massiveMode = _danmakuMassiveMode;
        // 取最近档位
        int nearestIndex(List<double> values, double v) {
          double minDiff = (values[0] - v).abs();
          int idx = 0;
          for (int i = 1; i < values.length; i++) {
            double diff = (values[i] - v).abs();
            if (diff < minDiff) {
              minDiff = diff;
              idx = i;
            }
          }
          return idx;
        }

        return Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: Colors.transparent,
            child: ClipRRect(
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(24),
                bottomLeft: Radius.circular(24),
              ),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: StatefulBuilder(
                  builder: (context, setState) {
                    return Container(
                      width: popupWidth,
                      height: double.infinity,
                      color: Colors.black.withValues(alpha: 0.7),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 顶部标题区
                          Padding(
                            padding: const EdgeInsets.only(
                              left: 20,
                              right: 8,
                              top: 18,
                              bottom: 8,
                            ),
                            child: Row(
                              children: [
                                Text(
                                  '弹幕模式',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                SizedBox(width: 4),
                                Text(
                                  '推荐在精简模式下观影',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.5),
                                    fontSize: 13,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // 模式切换区
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        massiveMode = false;
                                      });
                                      this.setState(() {
                                        _danmakuMassiveMode = false;
                                        _updateDanmakuOption(
                                          massiveMode: false,
                                        );
                                      });
                                    },
                                    child: Container(
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: !massiveMode
                                            ? _primaryColor
                                            : Colors.transparent,
                                        border: Border.all(
                                          color: !massiveMode
                                              ? _primaryColor
                                              : Colors.white.withValues(
                                                  alpha: 0.3,
                                                ),
                                          width: 2,
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        '精简模式',
                                        style: TextStyle(
                                          color: !massiveMode
                                              ? Colors.white
                                              : Colors.white70,
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(width: 12),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        massiveMode = true;
                                      });
                                      this.setState(() {
                                        _danmakuMassiveMode = true;
                                        _updateDanmakuOption(massiveMode: true);
                                      });
                                    },
                                    child: Container(
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: massiveMode
                                            ? _primaryColor
                                            : Colors.transparent,
                                        border: Border.all(
                                          color: massiveMode
                                              ? _primaryColor
                                              : Colors.white.withValues(
                                                  alpha: 0.3,
                                                ),
                                          width: 2,
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        '海量模式',
                                        style: TextStyle(
                                          color: massiveMode
                                              ? Colors.white
                                              : Colors.white70,
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // "弹幕设置"标题
                          Padding(
                            padding: const EdgeInsets.only(
                              left: 20,
                              top: 16,
                              bottom: 8,
                            ),
                            child: Text(
                              '弹幕设置',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          // 弹幕设置区
                          Expanded(
                            child: SingleChildScrollView(
                              padding: EdgeInsets.symmetric(horizontal: 20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // 显示区域
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8.0,
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 80,
                                          child: Text(
                                            '显示区域',
                                            style: TextStyle(
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Slider(
                                            value: nearestIndex(
                                              areaValues,
                                              areaValue,
                                            ).toDouble(),
                                            min: 0,
                                            max: (areaValues.length - 1)
                                                .toDouble(),
                                            divisions: areaValues.length - 1,
                                            onChanged: (v) {
                                              int idx = v.round();
                                              setState(() {
                                                areaValue = areaValues[idx];
                                              });
                                              this.setState(() {
                                                _danmakuLineHeight =
                                                    areaValues[idx];
                                                _updateDanmakuOption(
                                                  lineHeight: areaValues[idx],
                                                );
                                              });
                                            },
                                            activeColor: const Color(
                                              0xFFFF6B2C,
                                            ),
                                            inactiveColor: Colors.white24,
                                            thumbColor: const Color(0xFFFF6B2C),
                                          ),
                                        ),
                                        Text(
                                          areaLabels[nearestIndex(
                                            areaValues,
                                            areaValue,
                                          )],
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // 不透明度（连续）
                                  _buildSliderRowSB('不透明度', opacity, 0.2, 1.0, (
                                    v,
                                  ) {
                                    setState(() {
                                      opacity = v;
                                    });
                                    this.setState(() {
                                      _danmakuOpacity = v;
                                      _updateDanmakuOption(opacity: v);
                                    });
                                  }, suffix: '${(opacity * 100).toInt()}%'),
                                  // 弹幕大小
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8.0,
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 80,
                                          child: Text(
                                            '弹幕大小',
                                            style: TextStyle(
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Slider(
                                            value: nearestIndex(
                                              sizeValues,
                                              sizeValue,
                                            ).toDouble(),
                                            min: 0,
                                            max: (sizeValues.length - 1)
                                                .toDouble(),
                                            divisions: sizeValues.length - 1,
                                            onChanged: (v) {
                                              int idx = v.round();
                                              setState(() {
                                                sizeValue = sizeValues[idx];
                                              });
                                              this.setState(() {
                                                _danmakuFontSize =
                                                    sizeValues[idx];
                                                _updateDanmakuOption(
                                                  fontSize: sizeValues[idx],
                                                );
                                              });
                                            },
                                            activeColor: const Color(
                                              0xFFFF6B2C,
                                            ),
                                            inactiveColor: Colors.white24,
                                            thumbColor: const Color(0xFFFF6B2C),
                                          ),
                                        ),
                                        Text(
                                          sizeLabels[nearestIndex(
                                            sizeValues,
                                            sizeValue,
                                          )],
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // 弹幕粗细
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8.0,
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 80,
                                          child: Text(
                                            '弹幕粗细',
                                            style: TextStyle(
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Slider(
                                            value: nearestIndex(
                                              strokeValues,
                                              strokeValue,
                                            ).toDouble(),
                                            min: 0,
                                            max: (strokeValues.length - 1)
                                                .toDouble(),
                                            divisions: strokeValues.length - 1,
                                            onChanged: (v) {
                                              int idx = v.round();
                                              setState(() {
                                                strokeValue = strokeValues[idx];
                                              });
                                              this.setState(() {
                                                _danmakuStrokeWidth =
                                                    strokeValues[idx];
                                                _updateDanmakuOption(
                                                  strokeWidth:
                                                      strokeValues[idx],
                                                );
                                              });
                                            },
                                            activeColor: const Color(
                                              0xFFFF6B2C,
                                            ),
                                            inactiveColor: Colors.white24,
                                            thumbColor: const Color(0xFFFF6B2C),
                                          ),
                                        ),
                                        Text(
                                          strokeLabels[nearestIndex(
                                            strokeValues,
                                            strokeValue,
                                          )],
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // 弹幕速度
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8.0,
                                    ),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 80,
                                          child: Text(
                                            '弹幕速度',
                                            style: TextStyle(
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: Slider(
                                            value: nearestIndex(
                                              speedValues,
                                              speedValue,
                                            ).toDouble(),
                                            min: 0,
                                            max: (speedValues.length - 1)
                                                .toDouble(),
                                            divisions: speedValues.length - 1,
                                            onChanged: (v) {
                                              int idx = v.round();
                                              setState(() {
                                                speedValue = speedValues[idx];
                                              });
                                              this.setState(() {
                                                _danmakuDuration =
                                                    speedValues[idx];
                                                _updateDanmakuOption(
                                                  duration: speedValues[idx],
                                                );
                                              });
                                            },
                                            activeColor: const Color(
                                              0xFFFF6B2C,
                                            ),
                                            inactiveColor: Colors.white24,
                                            thumbColor: const Color(0xFFFF6B2C),
                                          ),
                                        ),
                                        Text(
                                          speedLabels[nearestIndex(
                                            speedValues,
                                            speedValue,
                                          )],
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSliderRowSB(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    String? suffix,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          SizedBox(
            width: 80,
            child: Text(label, style: TextStyle(color: Colors.white)),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: const Color(0xFFFF6B2C),
                inactiveTrackColor: Colors.white24,
                thumbColor: const Color(0xFFFF6B2C),
                overlayColor: const Color(0x33FF6B2C),
              ),
              child: Slider(
                value: value,
                min: min,
                max: max,
                onChanged: onChanged,
              ),
            ),
          ),
          if (suffix != null)
            Text(suffix, style: const TextStyle(color: Colors.white)),
        ],
      ),
    );
  }

  void _listenPipState() {
    _pipStateSubscription = MediaControlService.pipStateChanges.listen((
      inPip,
    ) async {
      if (!mounted || _isInPip == inPip) return;
      setState(() => _isInPip = inPip);

      // Android 的 PiP 仍复用 VLC 播放器，无需同步；iOS 使用独立 AVPlayer，
      // 进入时暂停主播放器，退出后把进度同步回来，避免双路声音。
      if (!MediaControlService.isIOS) return;
      final controller = _videoPlayerController;
      if (controller == null || !controller.value.isInitialized) return;
      if (inPip) {
        _resumeAfterIosPip = controller.value.isPlaying;
        await controller.pause();
        return;
      }
      final position =
          await MediaControlService.currentPictureInPicturePosition();
      if (!mounted) return;
      final active = _videoPlayerController;
      if (active == null || !active.value.isInitialized) return;
      if (position > Duration.zero) await active.seekTo(position);
      if (_resumeAfterIosPip) await active.play();
      _resumeAfterIosPip = false;
    });
  }

  List<num>? _pipSourceRect() {
    final box = _pipVideoKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final offset = box.localToGlobal(Offset.zero);
    final scale = MediaQuery.of(context).devicePixelRatio;
    return <num>[
      offset.dx * scale,
      offset.dy * scale,
      box.size.width * scale,
      box.size.height * scale,
    ];
  }

  Future<void> _enterPip() async {
    if (!isMobilePlatform) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('桌面端暂不支持画中画')));
      }
      return;
    }
    final controller = _videoPlayerController;
    if (controller == null || !controller.value.isInitialized) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('请先开始播放')));
      }
      return;
    }
    if (!await MediaControlService.supportsPictureInPicture()) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('设备或系统不支持画中画')));
      }
      return;
    }
    if (!controller.value.isPlaying) {
      await controller.play();
    }
    try {
      double ar = controller.value.aspectRatio;
      if (ar.isNaN || ar.isInfinite || ar <= 0) ar = 16 / 9;
      ar = ar.clamp(0.418410, 2.39);
      await MediaControlService.enterPictureInPicture(
        url: _currentPlayUrl,
        headers: _currentHeaders,
        position: controller.value.position,
        aspectRatio: ar,
        sourceRect: _pipSourceRect(),
        speed: controller.value.playbackSpeed,
      );
    } on PlatformException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('进入画中画失败: ${e.message ?? e.code}')),
        );
      }
    }
  }

  // 投屏弹窗
  void _showCastScreenPopup() {
    if (!isMobilePlatform || false) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('仅手机/平板支持投屏搜索')));
      return;
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return _buildCastScreenSheet();
      },
    );
  }

  Widget _buildCastScreenSheet() {
    return StatefulBuilder(
      builder: (context, setState) {
        Future<void> refreshDevices() async {
          if (!context.mounted) return;
          setState(() {
            _isLoadingDevices = true;
            _castError = null;
          });
          try {
            final devices = await CastScreen.discoverDevice(
              timeout: const Duration(seconds: 3),
              onError: (e) => appLog('error: $e'),
            );
            if (!context.mounted) return;
            setState(() {
              _castDevices = devices;
              _isLoadingDevices = false;
            });
          } catch (e) {
            if (!context.mounted) return;
            setState(() {
              _castError = '发现设备失败: $e';
              _isLoadingDevices = false;
            });
          }
        }

        // 首次进入自动刷新
        if (_castDevices.isEmpty && !_isLoadingDevices) {
          refreshDevices();
        }

        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF1E2238)
                : kGlassSurfaceLight,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 顶部栏
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Center(
                          child: Text(
                            '投屏',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          decoration: BoxDecoration(
                            color: _primaryColor,
                            shape: BoxShape.circle,
                          ),
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.close, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1),
                // 设备列表
                if (_isLoadingDevices)
                  Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(_primaryColor),
                    ),
                  )
                else if (_castError != null)
                  Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Text(
                      _castError!,
                      style: TextStyle(color: Colors.red),
                    ),
                  )
                else if (_castDevices.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Text(
                      '未发现可用设备',
                      style: TextStyle(color: Colors.black54),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    itemCount: _castDevices.length,
                    separatorBuilder: (_, _) => Divider(height: 1),
                    itemBuilder: (context, index) {
                      final device = _castDevices[index];
                      return ListTile(
                        leading: Icon(Icons.tv, color: _primaryColor),
                        title: Text(_castDeviceName(device)),
                        onTap: () async {
                          Navigator.pop(context);
                          await _castToDevice(device);
                        },
                      );
                    },
                  ),
                // 投屏控制
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primaryColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                          ),
                          icon: const Icon(Icons.refresh, color: Colors.white),
                          label: const Text(
                            '刷新设备',
                            style: TextStyle(color: Colors.white),
                          ),
                          onPressed: () => refreshDevices(),
                        ),
                      ),
                      if (_activeCastDevice != null) const SizedBox(width: 12),
                      if (_activeCastDevice != null)
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            icon: const Icon(Icons.stop_circle_outlined),
                            label: const Text('停止投屏'),
                            onPressed: () {
                              Navigator.pop(context);
                              _stopCasting();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _castDeviceName(Device device) {
    final name = device.spec.friendlyName;
    return name.trim().isEmpty ? device.toString() : name;
  }

  Future<void> _castToDevice(Device device, {bool showMessage = true}) async {
    if (!isMobilePlatform || false) return;
    final url = _currentPlayUrl;
    if (url.isEmpty) {
      if (showMessage && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('当前无可用视频地址')));
      }
      return;
    }
    try {
      await MediaControlService.castToDevice(device, url);
      _activeCastDevice = device;
      _lastCastUrl = url;
      if (showMessage && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已投屏到 ${_castDeviceName(device)}')),
        );
      }
    } catch (e) {
      if (showMessage && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('投屏失败: $e')));
      }
    }
  }

  Future<void> _stopCasting() async {
    final device = _activeCastDevice;
    if (device == null) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('当前没有投屏设备')));
      }
      return;
    }
    try {
      await MediaControlService.stopCasting(device);
      _activeCastDevice = null;
      _lastCastUrl = '';
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('已停止投屏')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('停止投屏失败: $e')));
      }
    }
  }

  // 弹幕输入框+开关+tab一行
  Widget _buildDanmakuTabBar() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 0),
      margin: EdgeInsets.only(top: 4),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Colors.grey.withValues(alpha: 0.18),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          _buildTabButton('简介', 0),
          SizedBox(width: 12),
          _buildTabButton('评论', 1, count: _commentTotal),
          SizedBox(width: 12),
          _buildTabButton('影评', 2, count: _reviewTotal),
          Spacer(),
          // 右侧弹幕输入框+开关始终显示
          Align(
            alignment: Alignment.centerRight,
            child: AnimatedContainer(
              duration: Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              height: 36,
              width: _danmakuEnabled
                  ? MediaQuery.of(context).size.width * 0.38
                  : 48,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisAlignment: _danmakuEnabled
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.end,
                children: [
                  // 发送弹幕和分割线只在开的时候显示
                  if (_danmakuEnabled) ...[
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _showDanmakuInputDialog,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12.0),
                          child: Text(
                            '发送弹幕',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey[800],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 20,
                      color: Colors.grey[300],
                      margin: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    ),
                  ],
                  // 弹幕开关按钮始终显示
                  Padding(
                    padding: const EdgeInsets.only(right: 8.0, left: 4.0),
                    child: GestureDetector(
                      onTap: _toggleDanmaku,
                      child: Icon(
                        _danmakuEnabled
                            ? AppIcons.danmakuOn
                            : AppIcons.danmakuOff,
                        size: 24,
                        color: Colors.grey[800],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _onTabTap(int target) {
    final tab = target == 0 ? '简介' : (target == 1 ? '评论' : '影评');
    setState(() {
      _currentTab = tab;
      _pageController.animateToPage(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.ease,
      );
    });
    if (tab == '评论') {
      if (_commentList.isEmpty && !_isLoadingComments) {
        _fetchComments();
      }
    }
    if (tab == '影评') {
      _fetchScoreDetails();
      if (_reviewList.isEmpty && !_isLoadingReviews) {
        _fetchScoreReviews();
      }
    }
  }

  Future<void> _fetchAverageScore() async {
    if (!mounted) return;
    setState(() {
      _isLoadingScore = true;
    });
    try {
      final result = await MobileApi.instance.fetchScoreAverage(widget.vodId);
      appLog('评分接口返回: $result');
      double? avg;
      // Go /v1/score/average 返回 `score`；保留 average_score 兼容旧端点。
      final rawScore = (result['score'] ?? result['average_score']);
      if (rawScore != null) {
        final raw = rawScore;
        appLog('raw score: $raw, type: ${raw.runtimeType}');
        if (raw is num) {
          avg = raw.toDouble();
        } else if (raw is String) {
          avg = double.tryParse(raw);
        } else {
          avg = 0.0;
        }
      }
      if (!mounted) return;
      setState(() {
        _averageScore = avg;
        _isLoadingScore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _averageScore = null;
        _isLoadingScore = false;
      });
    }
  }

  /// 拉取评分详情（评分人数、总分、星级分布），与平均分一起用于影评页。
  Future<void> _fetchScoreDetails() async {
    if (!mounted || _isFetchingScoreDetails) return;
    _isFetchingScoreDetails = true;
    try {
      final result = await MobileApi.instance.fetchScoreDetails(widget.vodId);
      if (!mounted) return;
      final distribution = <int, int>{5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
      final rawDistribution = result['distribution'];
      if (rawDistribution is List) {
        for (final item in rawDistribution) {
          if (item is! Map) continue;
          final star = int.tryParse(item['star']?.toString() ?? '') ?? 0;
          final count = int.tryParse(item['count']?.toString() ?? '') ?? 0;
          if (distribution.containsKey(star)) distribution[star] = count;
        }
      }
      setState(() {
        final rawScore = result['score'] ?? result['vod_score'];
        if (rawScore is num) {
          _averageScore = rawScore.toDouble();
        } else if (rawScore != null) {
          _averageScore = double.tryParse(rawScore.toString()) ?? _averageScore;
        }
        var scoreNum = int.tryParse(result['score_num']?.toString() ?? '') ?? 0;
        final distSum = distribution.values.fold<int>(0, (a, b) => a + b);
        // 防止后端历史脏数据：无真实分布记录时不显示虚假“xx人评分”
        if (distSum <= 0) {
          scoreNum = 0;
          _averageScore = 0.0;
        } else if (scoreNum <= 0) {
          scoreNum = distSum;
        }
        _scoreNum = scoreNum;
        _scoreDistribution = distribution;
      });
    } catch (e) {
      appLog('获取评分详情失败: $e');
    } finally {
      _isFetchingScoreDetails = false;
    }
  }

  /// 拉取影评列表（分页，进入影评tab时才加载）
  Future<void> _fetchScoreReviews({bool loadMore = false}) async {
    if (!mounted) return;
    if (loadMore) {
      if (_loadingMoreReviews || !_reviewHasMore) return;
      setState(() => _loadingMoreReviews = true);
    } else {
      if (_isLoadingReviews) return;
      setState(() {
        _isLoadingReviews = true;
        _reviewPage = 1;
        _reviewHasMore = false;
      });
    }
    try {
      final pageNum = loadMore ? _reviewPage + 1 : 1;
      final page = await MobileApi.instance.fetchReviews(
        widget.vodId,
        page: pageNum,
        limit: 20,
      );
      if (!mounted) return;
      setState(() {
        _reviewList = loadMore ? [..._reviewList, ...page.items] : page.items;
        _reviewTotal = page.total;
        _reviewPage = page.page;
        _reviewHasMore = page.hasMore;
      });
    } catch (e) {
      appLog('获取影评列表失败: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingReviews = false;
          _loadingMoreReviews = false;
        });
      }
    }
  }

  /// 影评点赞（不支持子回复）
  Future<void> _likeReview(int index) async {
    if (index < 0 || index >= _reviewList.length) return;
    final item = _reviewList[index];
    if (item is! Map) return;
    final reviewId = int.tryParse(item['review_id']?.toString() ?? '') ?? 0;
    if (reviewId <= 0 || _likedReviewIds.contains(reviewId)) return;
    if (UserStore().user == null) {
      Navigator.of(context).push(GlassPageRoute(page: const LoginPage()));
      return;
    }
    try {
      await MobileApi.instance.likeReview(reviewId: reviewId, like: true);
      if (!mounted) return;
      setState(() {
        _likedReviewIds.add(reviewId);
        final updated = Map<String, dynamic>.from(item);
        updated['liked'] = true;
        updated['up_count'] =
            (int.tryParse(updated['up_count']?.toString() ?? '') ?? 0) + 1;
        _reviewList[index] = updated;
      });
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message.contains('已点赞') ? '你已经点赞过了' : '点赞失败: $message'),
        ),
      );
    }
  }

  /// 影评举报
  Future<void> _reportReview(int index) async {
    if (index < 0 || index >= _reviewList.length) return;
    final item = _reviewList[index];
    if (item is! Map) return;
    final reviewId = int.tryParse(item['review_id']?.toString() ?? '') ?? 0;
    if (reviewId <= 0 || _reportedReviewIds.contains(reviewId)) return;
    if (UserStore().user == null) {
      Navigator.of(context).push(GlassPageRoute(page: const LoginPage()));
      return;
    }
    try {
      await _apiManager.reportScoreReview(reviewId);
      if (!mounted) return;
      setState(() {
        _reportedReviewIds.add(reviewId);
        final updated = Map<String, dynamic>.from(item);
        updated['reported'] = true;
        updated['report_count'] =
            (int.tryParse(updated['report_count']?.toString() ?? '') ?? 0) + 1;
        _reviewList[index] = updated;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('举报已提交')));
    } catch (e) {
      if (!mounted) return;
      final message = e.toString().replaceFirst('Exception: ', '');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message.contains('已举报') ? '你已经举报过了' : '举报失败: $message'),
        ),
      );
    }
  }

  /// 提交影评评分。后端 /v1/score/add 使用 1-10 分，前端按 5 星（半星）展示。
  Future<bool> _submitScore() async {
    if (_isSubmittingScore) return false;
    if (UserStore().user == null) {
      Navigator.of(context).push(GlassPageRoute(page: const LoginPage()));
      return false;
    }
    if (_myScore < 1) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请先选择评分（1-5星）')));
      return false;
    }
    setState(() => _isSubmittingScore = true);
    try {
      final review = _reviewController.text.trim();
      await MobileApi.instance.submitScoreResult(
        vodId: widget.vodId,
        score: _myScore,
        content: review.isEmpty ? null : review,
      );
      if (!mounted) return false;
      await _fetchScoreDetails();
      await _fetchScoreReviews();
      setState(() {
        _hasRated = true;
        _reviewController.clear();
      });
      _reviewFocusNode.unfocus();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('评分成功，感谢你的影评')));
      }
      return true;
    } catch (e) {
      if (!mounted) return false;
      final message = e.toString().replaceFirst('Exception: ', '');
      final already = message.contains('已评分');
      if (already) {
        setState(() => _hasRated = true);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(already ? '你已经评分过了' : '评分失败: $message')),
      );
      return already;
    } finally {
      if (mounted) setState(() => _isSubmittingScore = false);
    }
  }

  /// 静态星级展示。[score] 使用 5 分制。
  Widget _buildRatingStars(
    double score, {
    double size = 20,
    Color color = Colors.amber,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        final diff = score - index;
        final icon = diff >= 0.75
            ? Icons.star
            : (diff >= 0.25 ? Icons.star_half : Icons.star_border);
        return Padding(
          padding: EdgeInsets.only(right: index == 4 ? 0 : 1),
          child: Icon(icon, size: size, color: color),
        );
      }),
    );
  }

  /// 影评页：评分汇总 + 星级分布 + 影评列表 + 底部输入框。
  Widget _buildReviews() {
    return Column(
      children: [
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.pixels >= n.metrics.maxScrollExtent - 120 &&
                  _reviewHasMore &&
                  !_loadingMoreReviews &&
                  !_isLoadingReviews) {
                _fetchScoreReviews(loadMore: true);
              }
              return false;
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              children: [
                _buildReviewSummaryCard(),
                const SizedBox(height: 12),
                AdsManager.instance.bannerAdWidget(
                  enabled: AdsConfig.adDetailBannerEnabled,
                ),
                const SizedBox(height: 4),
                if (_isLoadingReviews && _reviewList.isEmpty)
                  Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(_primaryColor),
                    ),
                  )
                else if (_reviewList.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      '暂无影评，快来写下第一条吧',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: _secondaryTextColor,
                      ),
                    ),
                  )
                else ...[
                  ..._reviewList.asMap().entries.map(
                    (entry) => _buildReviewItem(entry.value, entry.key),
                  ),
                  if (_reviewHasMore || _loadingMoreReviews)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        _buildReviewInputBar(),
      ],
    );
  }

  /// 左上小分数 + 分数下星星 + 星星下人数；右侧五星到一星星级展示。
  Widget _buildReviewSummaryCard() {
    final double avg = _averageScore ?? 0.0;
    return GlassContainer(
      padding: const EdgeInsets.all(16),
      borderRadius: 14,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  avg > 0 ? avg.toStringAsFixed(1) : '0.0',
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    color: Colors.amber,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 8),
                _buildRatingStars(avg / 2.0, size: 14),
                const SizedBox(height: 6),
                Text(
                  _scoreNum > 0 ? '$_scoreNum 人评分' : '暂无评分',
                  style: TextStyle(fontSize: 12, color: _secondaryTextColor),
                ),
              ],
            ),
          ),
          Container(width: 1, height: 72, color: Colors.grey.shade300),
          const SizedBox(width: 14),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var star = 5; star >= 1; star--)
                  _buildReviewDistributionRow(star),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReviewDistributionRow(int star) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: List.generate(5, (index) {
          final filled = index < star;
          return Padding(
            padding: EdgeInsets.only(right: index == 4 ? 0 : 1),
            child: Icon(
              filled ? Icons.star_rounded : Icons.star_border_rounded,
              size: 14,
              color: filled ? Colors.amber : Colors.grey.shade400,
            ),
          );
        }),
      ),
    );
  }

  /// 单条影评：用户名、时间、分数、内容、点赞、举报；不提供子回复。
  Widget _buildReviewItem(dynamic review, int index) {
    final item = review is Map ? review : <String, dynamic>{};
    final reviewId = int.tryParse(item['review_id']?.toString() ?? '') ?? 0;
    final userNameRaw =
        (item['user_name'] ??
                item['comment_name'] ??
                item['user_nick_name'] ??
                item['nickname'] ??
                '匿名用户')
            .toString()
            .trim();
    final userName = userNameRaw.isEmpty ? '匿名用户' : userNameRaw;
    final score = int.tryParse(item['score']?.toString() ?? '') ?? 0;
    final content = (item['content'] ?? '').toString();
    final time = _formatCommentTime(item['create_time'] ?? 0);
    final liked =
        reviewId > 0 &&
        (_likedReviewIds.contains(reviewId) || item['liked'] == true);
    final reported =
        reviewId > 0 &&
        (_reportedReviewIds.contains(reviewId) || item['reported'] == true);
    final upCount = int.tryParse(item['up_count']?.toString() ?? '') ?? 0;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey.shade300)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Builder(
                builder: (context) {
                  final portrait = MobileApi.instance.imageUrl(
                    (item['user_portrait'] ??
                            item['avatar'] ??
                            item['user_avatar'] ??
                            '')
                        .toString(),
                  );
                  final has = portrait.isNotEmpty && portrait != 'null';
                  return CircleAvatar(
                    radius: 16,
                    backgroundColor: Colors.grey.withValues(alpha: 0.18),
                    backgroundImage: has
                        ? CachedNetworkImageProvider(portrait)
                        : null,
                    onBackgroundImageError: has ? (_, __) {} : null,
                    child: has ? null : const Icon(Icons.person, size: 16),
                  );
                },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      userName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    _buildRatingStars(score / 2.0, size: 12),
                  ],
                ),
              ),
              Text(
                time,
                style: TextStyle(fontSize: 11, color: _secondaryTextColor),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(content, style: const TextStyle(fontSize: 14, height: 1.4)),
          const SizedBox(height: 4),
          Row(
            children: [
              TextButton.icon(
                onPressed: () => _likeReview(index),
                icon: Icon(
                  liked ? Icons.thumb_up : Icons.thumb_up_alt_outlined,
                  size: 16,
                  color: liked ? _primaryColor : _secondaryTextColor,
                ),
                label: Text(
                  '$upCount',
                  style: TextStyle(
                    fontSize: 12,
                    color: liked ? _primaryColor : _secondaryTextColor,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openReviewSheet() async {
    if (_hasRated) return;
    _reviewFocusNode.unfocus();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        var submitting = false;
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final bottomInset = MediaQuery.of(context).viewInsets.bottom;
            final text = _reviewController.text;
            final canSend = !submitting && _myScore > 0;
            return Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF1E2230)
                      : Colors.white,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                '发表影评',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                        Center(
                          child: Text(
                            _myScore > 0
                                ? '${_myScore.toStringAsFixed(1)} 分'
                                : '轻触星星打分',
                            style: TextStyle(
                              fontSize: 13,
                              color: _secondaryTextColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(5, (index) {
                            final diff = _myScore / 2.0 - index;
                            final icon = diff >= 0.75
                                ? Icons.star
                                : (diff >= 0.25
                                      ? Icons.star_half
                                      : Icons.star_border);
                            return SizedBox(
                              width: 40,
                              height: 40,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Icon(icon, size: 34, color: Colors.amber),
                                  Positioned.fill(
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () {
                                              setState(
                                                () =>
                                                    _myScore = index * 2.0 + 1,
                                              );
                                              setSheetState(() {});
                                            },
                                          ),
                                        ),
                                        Expanded(
                                          child: GestureDetector(
                                            behavior: HitTestBehavior.opaque,
                                            onTap: () {
                                              setState(
                                                () =>
                                                    _myScore = index * 2.0 + 2,
                                              );
                                              setSheetState(() {});
                                            },
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _reviewController,
                          maxLines: 4,
                          minLines: 4,
                          maxLength: 200,
                          onChanged: (_) {
                            setState(() {});
                            setSheetState(() {});
                          },
                          decoration: InputDecoration(
                            hintText: '发表你的看法，给这部剧打个分吧～',
                            filled: true,
                            fillColor:
                                Theme.of(context).brightness == Brightness.dark
                                ? Colors.white.withValues(alpha: 0.06)
                                : const Color(0xFFF6F7FA),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.all(14),
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Spacer(),
                            Text(
                              '${text.characters.length}/200',
                              style: TextStyle(
                                fontSize: 12,
                                color: _secondaryTextColor,
                              ),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton(
                              onPressed: canSend
                                  ? () async {
                                      setSheetState(() => submitting = true);
                                      final ok = await _submitScore();
                                      if (!context.mounted) return;
                                      if (!ok) {
                                        setSheetState(() => submitting = false);
                                        return;
                                      }
                                      final navigator = Navigator.of(context);
                                      if (navigator.canPop()) {
                                        navigator.pop();
                                      }
                                    }
                                  : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _primaryColor,
                                disabledBackgroundColor: _primaryColor
                                    .withValues(alpha: 0.35),
                                foregroundColor: Colors.white,
                                disabledForegroundColor: Colors.white
                                    .withValues(alpha: 0.9),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 22,
                                  vertical: 10,
                                ),
                              ),
                              child: submitting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('发送'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    if (mounted) setState(() {});
  }

  /// 底部影评输入入口：点击后弹出半屏评价弹窗。
  Widget _buildReviewInputBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.transparent,
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: _hasRated ? null : _openReviewSheet,
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white.withValues(alpha: 0.06)
                        : const Color(0xFFF6F7FA),
                    borderRadius: BorderRadius.circular(21),
                  ),
                  child: Text(
                    _hasRated ? '你已评分' : '发表你的看法，给这部剧打个分吧～',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: _secondaryTextColor),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _hasRated ? null : _openReviewSheet,
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: Text(_hasRated ? '已评分' : '评分'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTabCount(int? count) {
    if (count == null || count <= 0) return '';
    if (count < 10000) return '$count';
    final w = count / 10000.0;
    final s = w.toStringAsFixed(1);
    return '${s.endsWith('.0') ? s.substring(0, s.length - 2) : s}万';
  }

  // 构建标签按钮（修复缺失）
  Widget _buildTabButton(String label, int tabIndex, {int count = 0}) {
    final isSelected = (_tabIndicatorPosition.round() == tabIndex);
    const double baseFontSize = 16;
    const double selectedFontSize = baseFontSize + 4;
    final countText = _formatTabCount(count);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _onTabTap(tabIndex),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        alignment: Alignment.center,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(
            begin: baseFontSize,
            end: isSelected ? selectedFontSize : baseFontSize,
          ),
          duration: const Duration(milliseconds: 180),
          curve: Curves.ease,
          builder: (context, value, child) {
            final labelWidget = Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.black87 : _secondaryTextColor,
                fontSize: value,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            );
            if (countText.isEmpty) return labelWidget;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 10, top: 2),
                  child: labelWidget,
                ),
                Positioned(
                  right: -2,
                  top: -6,
                  child: Text(
                    countText,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: isSelected
                          ? Colors.black87
                          : const Color(0xFF1677FF),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  IconData _getBatteryIcon() {
    if (_batteryState == BatteryState.charging) return AppIcons.batteryCharging;
    if (_batteryLevel < 10) return AppIcons.batteryEmpty;
    if (_batteryLevel < 40) return AppIcons.batteryLow;
    if (_batteryLevel < 70) return AppIcons.batteryMedium;
    if (_batteryLevel < 90) return AppIcons.batteryHigh;
    return AppIcons.batteryFull;
  }

  Future<void> _fetchWatchingCount() async {
    if (_watchingCountInFlight) return;
    _watchingCountInFlight = true;
    try {
      if (_videoDetail == null) return;
      final vodId = _videoDetail?['vod_id'];
      if (vodId == null) return;
      final count = await _apiManager.getWatchingCount(
        int.tryParse(vodId.toString()) ?? 0,
      );
      appLog('watching_count接口返回: $count');
      if (mounted) {
        setState(() {
          _watchingCount = count;
        });
      }
    } catch (e) {
      appLog('watching_count接口异常: $e');
    } finally {
      _watchingCountInFlight = false;
    }
  }

  // ========== 新增：下载弹窗 ========== //
  Future<void> _showDownloadSheet() async {
    final allow = await AdsManager.instance.maybeShowDownloadRewardAd();
    if (!allow) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('请先完成广告后再下载')));
      }
      return;
    }
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return _buildDownloadSheet();
      },
    );
  }

  Widget _buildDownloadSheet() {
    bool isReverse = false; // 方法内变量保证状态持久
    return StatefulBuilder(
      builder: (context, setState) {
        List<Map<String, String>> episodeList = [];
        if (_currentPlayFromIndex < _playUrlsList.length) {
          episodeList = List<Map<String, String>>.from(
            _playUrlsList[_currentPlayFromIndex],
          );
          if (isReverse) episodeList = episodeList.reversed.toList();
        }
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF1E2238)
                : kGlassSurfaceLight,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 顶部栏
                Padding(
                  padding: const EdgeInsets.only(
                    left: 20,
                    right: 8,
                    top: 16,
                    bottom: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '下载',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            isReverse = !isReverse;
                          });
                        },
                        child: Row(
                          children: [
                            Icon(
                              isReverse
                                  ? Icons.arrow_downward
                                  : Icons.arrow_upward,
                              color: Colors.black54,
                              size: 20,
                            ),
                            SizedBox(width: 2),
                            Text(
                              isReverse ? '倒序' : '正序',
                              style: TextStyle(
                                color: Colors.black54,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 8),
                      Container(
                        margin: EdgeInsets.only(right: 4),
                        child: GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: Colors.grey[200],
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.close,
                              color: Colors.black54,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // 集数网格
                Container(
                  constraints: BoxConstraints(
                    maxHeight:
                        MediaQuery.of(context).size.height -
                        _playerHeight -
                        180,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 0,
                  ),
                  child: Scrollbar(
                    child: GridView.builder(
                      shrinkWrap: true,
                      physics: ClampingScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: Responsive.gridCount(context),
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 2.6,
                      ),
                      itemCount: episodeList.length,
                      itemBuilder: (context, index) {
                        final episode = episodeList[index];
                        return GestureDetector(
                          onTap: () async {
                            if (UserStore().user == null &&
                                !Session.instance.isLoggedIn) {
                              if (!mounted) return;
                              LoginPage.open(context);
                              return;
                            }
                            final episodeName =
                                episode['name'] ?? '第${index + 1}集';
                            final rawUrl = episode['url'] ?? '';
                            final playFrom =
                                _playFromList[_currentPlayFromIndex];
                            final vodName =
                                _videoDetail?['vod_name']?.toString() ?? '';
                            final vodId =
                                _videoDetail?['vod_id']?.toString() ?? '';
                            final vodPic =
                                _videoDetail?['vod_pic']?.toString() ?? '';
                            String url = rawUrl;
                            Map<String, String> headers = <String, String>{};

                            _showDownloadOverlay('正在添加到下载中', loading: true);
                            try {
                              final allowDownload = await AdsManager.instance
                                  .maybeShowDownloadRewardAd();
                              if (!allowDownload) {
                                _hideDownloadOverlay(
                                  text: '请先观看激励视频后再下载',
                                  error: true,
                                );
                                return;
                              }
                              // 直连源不走解析，减少等待
                              if (_isDirectMediaUrl(rawUrl)) {
                                url = rawUrl;
                              } else {
                                final result = await _resolvePlayUrl(
                                  rawUrl,
                                  playFrom,
                                );
                                url = (result['url'] ?? rawUrl).toString();
                                headers = Map<String, String>.from(
                                  result['headers'] as Map? ??
                                      const <String, String>{},
                                );
                              }
                              final isM3u8 = url
                                  .toLowerCase()
                                  .split('?')
                                  .first
                                  .endsWith('.m3u8');
                              DownloadManager().addTask(
                                DownloadTask(
                                  vodId: vodId,
                                  vodName: vodName,
                                  vodPic: vodPic,
                                  url: url,
                                  referer: headers['Referer'] ?? '',
                                  episode: episodeName,
                                  forceFormat: _downloadFormatForUrl(url),
                                  isM3U8: isM3u8,
                                  headers: Map<String, String>.from(headers),
                                  mid: widget.mid,
                                  contentType: widget.mid == 13
                                      ? 'drama'
                                      : (widget.mid == 12
                                            ? 'comic'
                                            : (widget.mid == 2
                                                  ? 'novel'
                                                  : 'video')),
                                ),
                              );
                              _hideDownloadOverlay(text: '添加成功', success: true);
                            } catch (e) {
                              _hideDownloadOverlay(
                                text: '添加失败：$e',
                                error: true,
                              );
                            }
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.grey[100],
                              borderRadius: BorderRadius.circular(14),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              episode['name'] ?? '第${index + 1}集',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () async {
                            await _downloadAllEpisodes(episodeList);
                          },
                          child: Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.grey[100],
                              borderRadius: BorderRadius.circular(14),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '全部下载',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            final navigator = Navigator.of(context);
                            navigator.pop();
                            navigator.pushSafe(
                              GlassPageRoute(page: const DownloadPage()),
                            );
                          },
                          child: Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.grey[100],
                              borderRadius: BorderRadius.circular(14),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '查看下载页',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurface,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _downloadAllEpisodes(
    List<Map<String, String>> episodeList,
  ) async {
    if (episodeList.isEmpty) return;
    if (UserStore().user == null && !Session.instance.isLoggedIn) {
      if (!mounted) return;
      LoginPage.open(context);
      return;
    }
    final allowDownload = await AdsManager.instance.maybeShowDownloadRewardAd();
    if (!allowDownload) {
      _showDownloadOverlay('请先观看激励视频后再下载', error: true);
      return;
    }

    _showDownloadOverlay('正在添加全部下载...', loading: true);
    final vodName = _videoDetail?['vod_name']?.toString() ?? '';
    final vodId = _videoDetail?['vod_id']?.toString() ?? '';
    final vodPic = _videoDetail?['vod_pic']?.toString() ?? '';
    final playFrom =
        (_currentPlayFromIndex >= 0 &&
            _currentPlayFromIndex < _playFromList.length)
        ? _playFromList[_currentPlayFromIndex]
        : '';
    final contentType = widget.mid == 13
        ? 'drama'
        : (widget.mid == 12 ? 'comic' : (widget.mid == 2 ? 'novel' : 'video'));

    var added = 0;
    var failed = 0;
    for (var i = 0; i < episodeList.length; i++) {
      final episode = episodeList[i];
      final episodeName = episode['name'] ?? '第${i + 1}集';
      final rawUrl = (episode['url'] ?? '').toString();
      if (rawUrl.isEmpty) {
        failed++;
        continue;
      }
      try {
        String url = rawUrl;
        Map<String, String> headers = <String, String>{};
        if (!_isDirectMediaUrl(rawUrl)) {
          final result = await _resolvePlayUrl(rawUrl, playFrom);
          url = (result['url'] ?? rawUrl).toString();
          headers = Map<String, String>.from(
            result['headers'] as Map? ?? const <String, String>{},
          );
        }
        final isM3u8 = url.toLowerCase().split('?').first.endsWith('.m3u8');
        DownloadManager().addTask(
          DownloadTask(
            vodId: vodId,
            vodName: vodName,
            vodPic: vodPic,
            url: url,
            referer: headers['Referer'] ?? '',
            episode: episodeName,
            forceFormat: _downloadFormatForUrl(url),
            isM3U8: isM3u8,
            headers: Map<String, String>.from(headers),
            mid: widget.mid,
            contentType: contentType,
          ),
        );
        added++;
      } catch (_) {
        failed++;
      }
    }

    if (!mounted) return;
    if (failed == 0) {
      _hideDownloadOverlay(text: '已添加 $added 个下载任务', success: true);
    } else {
      _hideDownloadOverlay(
        text: '已添加 $added 个，失败 $failed 个',
        error: added == 0,
      );
    }
  }

  void _showDownloadOverlay(
    String text, {
    bool loading = false,
    bool success = false,
    bool error = false,
  }) {
    _downloadOverlayEntry?.remove();
    _downloadOverlayTimer?.cancel();
    _downloadOverlayEntry = OverlayEntry(
      builder: (context) {
        return Positioned(
          left: 0,
          bottom: 120, // 高度上移
          child: Material(
            color: Colors.transparent,
            child: AnimatedContainer(
              duration: Duration(milliseconds: 200),
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(8),
                  right: Radius.circular(22),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    text,
                    style: TextStyle(
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  SizedBox(width: 10),
                  if (loading)
                    SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation(_primaryColor),
                      ),
                    ),
                  if (success)
                    Icon(Icons.check_circle, color: _primaryColor, size: 22),
                  if (error)
                    const Icon(Icons.error, color: Colors.red, size: 22),
                ],
              ),
            ),
          ),
        );
      },
    );
    Overlay.of(context).insert(_downloadOverlayEntry!);
  }

  void _hideDownloadOverlay({
    String? text,
    bool success = false,
    bool error = false,
  }) {
    _downloadOverlayEntry?.remove();
    _downloadOverlayEntry = null;
    if (text != null) {
      _downloadOverlayEntry = OverlayEntry(
        builder: (context) {
          return Positioned(
            left: 0,
            bottom: 120, // 高度上移0
            child: Material(
              color: Colors.transparent,
              child: AnimatedContainer(
                duration: Duration(milliseconds: 200),
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.horizontal(
                    left: Radius.circular(8),
                    right: Radius.circular(22),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      text,
                      style: TextStyle(
                        fontSize: 15,
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    SizedBox(width: 10),
                    if (success)
                      Icon(Icons.check_circle, color: _primaryColor, size: 22),
                  ],
                ),
              ),
            ),
          );
        },
      );
      Overlay.of(context).insert(_downloadOverlayEntry!);
      _downloadOverlayTimer = Timer(Duration(seconds: 3), () {
        _downloadOverlayEntry?.remove();
        _downloadOverlayEntry = null;
      });
    }
  }
}
// 下载引导3次重试0

/// 从 URL 路径中取扩展名作为本地文件后缀，不改写原始下载地址。
String _downloadFormatForUrl(String url) {
  final path =
      Uri.tryParse(url)?.path.toLowerCase() ??
      url.split('?').first.toLowerCase();
  for (final ext in _mediaFileExtensions) {
    if (path.endsWith(ext)) return ext.substring(1);
  }
  return '';
}
