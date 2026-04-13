import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class PlayerScreen extends StatefulWidget {
  final String serverUrl; // ws://ip:port
  final VoidCallback onOpenSettings;

  const PlayerScreen({
    super.key,
    required this.serverUrl,
    required this.onOpenSettings,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Uint8List? _frame;
  bool _connected = false;
  bool _showControls = true;
  Timer? _controlsTimer;
  Timer? _reconnectTimer;
  String _statusText = '连接中...';

  @override
  void initState() {
    super.initState();
    _connect();
    _scheduleHideControls();
  }

  @override
  void dispose() {
    _controlsTimer?.cancel();
    _reconnectTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    super.dispose();
  }

  void _connect() {
    _reconnectTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();

    if (mounted) setState(() { _statusText = '连接中...'; _connected = false; });

    try {
      final channel = WebSocketChannel.connect(Uri.parse(widget.serverUrl));

      // 注册为接收方
      channel.sink.add('{"type":"register","role":"receiver"}');

      _sub = channel.stream.listen(
        (data) {
          if (!mounted) return;
          // 二进制帧（JPEG 字节）
          if (data is Uint8List) {
            setState(() { _frame = data; _connected = true; _statusText = ''; });
          } else if (data is List<int>) {
            setState(() { _frame = Uint8List.fromList(data); _connected = true; _statusText = ''; });
          } else if (data is String) {
            // 服务器 JSON 消息（如 receiver_ready），暂不需要处理
          }
        },
        onError: (e) {
          debugPrint('[CamView] WS 错误: $e');
          if (mounted) {
            setState(() { _connected = false; _statusText = '连接错误，3 秒后重试...'; });
            _scheduleReconnect();
          }
        },
        onDone: () {
          debugPrint('[CamView] WS 断开');
          if (mounted) {
            setState(() { _connected = false; _statusText = '连接断开，3 秒后重试...'; });
            _scheduleReconnect();
          }
        },
      );

      _channel = channel;
      if (mounted) setState(() { _statusText = '等待推流...'; });
    } catch (e) {
      debugPrint('[CamView] 连接失败: $e');
      if (mounted) {
        setState(() { _statusText = '连接失败，3 秒后重试...'; });
        _scheduleReconnect();
      }
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) _connect();
    });
  }

  void _scheduleHideControls() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _showControls = false);
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleHideControls();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: _toggleControls,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── 视频帧 ──
            if (_frame != null)
              Center(
                child: Image.memory(
                  _frame!,
                  gaplessPlayback: true, // 防止帧切换时闪烁
                  fit: BoxFit.contain,
                ),
              )
            else
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: Color(0xFF00D4FF)),
                    const SizedBox(height: 16),
                    Text(
                      _statusText,
                      style: const TextStyle(color: Colors.white54, fontSize: 14),
                    ),
                  ],
                ),
              ),

            // ── 控制按钮覆盖层 ──
            AnimatedOpacity(
              opacity: _showControls ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 300),
              child: IgnorePointer(
                ignoring: !_showControls,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.0, 0.3],
                      colors: [Colors.black54, Colors.transparent],
                    ),
                  ),
                  child: SafeArea(
                    child: Align(
                      alignment: Alignment.topRight,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ControlButton(
                              icon: Icons.refresh_rounded,
                              tooltip: '重新连接',
                              onTap: _connect,
                            ),
                            const SizedBox(width: 8),
                            _ControlButton(
                              icon: Icons.settings_rounded,
                              tooltip: '服务器设置',
                              onTap: widget.onOpenSettings,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _ControlButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.black.withAlpha(140),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}
