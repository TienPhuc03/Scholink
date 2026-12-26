import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pdfx/pdfx.dart';
import '../../core/constants/app_colors.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/skeleton_loader.dart';
import '../../core/widgets/user_avatar_view.dart';
import 'chat_model.dart';
import 'chat_viewmodel.dart';
import 'video_call_view.dart';
import '../../core/utils/text_search.dart';

class ChatView extends StatefulWidget {
  final ChatViewModel viewModel;

  /// Calls are simulated only; hidden outside debug builds by default.
  final bool showSimulatedCalls;

  const ChatView({
    super.key,
    required this.viewModel,
    this.showSimulatedCalls = kDebugMode,
  });

  @override
  State<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends State<ChatView> {
  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String _selectedFilter = 'ALL'; // 'ALL', 'MY_TEAMS', 'UNREAD'
  String? _lastSelectedRoomId;

  @override
  void initState() {
    super.initState();
    _messageController.addListener(_onComposerChanged);
    _scrollController.addListener(_onMessageScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(widget.viewModel.loadRooms());
      }
    });
  }

  void _onComposerChanged() {
    if (mounted) setState(() {});
  }

  void _maybeLoadOlder() {
    final ChatViewModel vm = widget.viewModel;
    if (vm.selectedRoom == null ||
        vm.isLoadingOlder ||
        !vm.hasMoreOlder ||
        vm.olderErrorMessage != null) {
      return;
    }
    unawaited(vm.loadOlderMessages());
  }

  void _onMessageScroll() {
    if (!_scrollController.hasClients) return;
    // With reverse: true, extentAfter is the distance remaining to the top (oldest messages).
    if (_scrollController.position.extentAfter <= 120) {
      _maybeLoadOlder();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        unawaited(_scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        ));
      }
    });
  }

  @override
  void dispose() {
    _messageController.removeListener(_onComposerChanged);
    _scrollController.removeListener(_onMessageScroll);
    _messageController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleSendMessage() {
    final String text = _messageController.text.trim();
    if (text.isEmpty) return;

    if (!widget.viewModel.hasPermission) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.viewModel.permissionErrorMessage ??
                'Bạn không có quyền gửi tin nhắn trong phòng này.',
          ),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    _messageController.clear();
    unawaited(widget.viewModel.sendMessage(text));
    _scrollToBottom();
  }

  Color _getAvatarColor(String id) {
    final List<Color> colors = <Color>[
      const Color(0xFFC2610A), // Orange-brown for BK AI (matching Image 0)
      const Color(0xFF4338CA),
      const Color(0xFF0D9488),
      const Color(0xFFE11D48),
      const Color(0xFF7C3AED),
      const Color(0xFF059669),
      const Color(0xFF2563EB),
    ];
    int hash = 0;
    for (int i = 0; i < id.length; i++) {
      hash = id.codeUnitAt(i) + ((hash << 5) - hash);
    }
    return colors[hash.abs() % colors.length];
  }

  String _getInitials(String name) {
    final String clean = name.trim();
    if (clean.isEmpty) return 'BT';
    final List<String> parts = clean.split(RegExp(r'\s+'));
    if (parts.length > 1) {
      return (parts.first[0] + parts.last[0]).toUpperCase();
    }
    return clean.substring(0, clean.length >= 2 ? 2 : 1).toUpperCase();
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    if (!widget.viewModel.isReady || !widget.viewModel.hasPermission) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Phòng chưa sẵn sàng hoặc bạn không có quyền gửi ảnh.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    try {
      final ImagePicker picker = ImagePicker();
      final XFile? file = await picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 50,
      );

      if (file == null) return;

      final Uint8List bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty) return;

      if (bytes.length > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Kích thước ảnh vượt quá 5MB. Vui lòng chọn ảnh nhỏ hơn.'),
            backgroundColor: AppColors.error,
          ),
        );
        return;
      }

      final String base64Image = base64Encode(bytes);
      await widget.viewModel.sendMessage('[image]$base64Image[/image]');
      if (!mounted) return;
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Không thể chọn ảnh: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  /// PDFs travel like images: `[file:<url-encoded name>]<base64>[/file]` in the message content.
  Future<void> _pickAndSendPdf() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final FilePickerResult? result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: <String>['pdf'],
        withData: true,
      );
      final PlatformFile? file = result?.files.firstOrNull;
      final Uint8List? bytes = file?.bytes;
      if (file == null || bytes == null || bytes.isEmpty) return;
      // Base64 grows the file by a third; the server takes at most 10MB of content.
      if (bytes.length > 5 * 1024 * 1024) {
        messenger.showSnackBar(const SnackBar(
          content: Text('Tệp PDF vượt quá 5MB. Vui lòng chọn tệp nhỏ hơn.'),
          backgroundColor: AppColors.error,
        ));
        return;
      }
      if (bytes.length < 4 || latin1.decode(bytes.sublist(0, 4)) != '%PDF') {
        messenger.showSnackBar(const SnackBar(
          content: Text('Tệp đã chọn không phải PDF hợp lệ.'),
          backgroundColor: AppColors.error,
        ));
        return;
      }
      await widget.viewModel.sendMessage(
          '[file:${Uri.encodeComponent(file.name)}]${base64Encode(bytes)}[/file]');
      if (!mounted) return;
      _scrollToBottom();
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text('Không thể gửi tệp PDF: $e'),
        backgroundColor: AppColors.error,
      ));
    }
  }

  bool _isFileMessage(String content) =>
      content.startsWith('[file:') && content.endsWith('[/file]');

  /// File name and bytes of a `[file:...]` message, or null when it is malformed.
  (String, Uint8List)? _parseFile(String content) {
    try {
      final int close = content.indexOf(']');
      final String name = Uri.decodeComponent(content.substring(6, close));
      return (name, base64Decode(content.substring(close + 1, content.length - 7)));
    } catch (_) {
      return null;
    }
  }

  Widget _buildFileWidget(String content, {required bool outgoing}) {
    final (String, Uint8List)? file = _parseFile(content);
    final Color fg = outgoing ? Colors.white : const Color(0xFF0F172A);
    if (file == null) {
      return Text('[Tệp đính kèm]', style: TextStyle(color: fg, fontStyle: FontStyle.italic));
    }
    final (String name, Uint8List bytes) = file;
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => _ChatPdfViewer(name: name, bytes: bytes))),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.picture_as_pdf_rounded, color: outgoing ? Colors.white : AppColors.error, size: 30),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 13.5)),
                Text('${(bytes.length / 1024).ceil()} KB · Nhấn để xem',
                    style: TextStyle(color: fg.withValues(alpha: 0.75), fontSize: 11.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  bool _isImageMessage(String content) {
    return content.startsWith('[image]') && content.endsWith('[/image]');
  }

  Uint8List? _parseImageBytes(String content) {
    try {
      final String raw = content.substring(7, content.length - 8).trim();
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  void _showFullScreenImage(Uint8List bytes) {
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(12),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              InteractiveViewer(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.memory(bytes),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  tooltip: 'Đóng',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black54,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showFileAttachmentPrompt() {
    if (!widget.viewModel.isReady || !widget.viewModel.hasPermission) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chưa đủ quyền hoặc phòng chưa READY để đính kèm tệp.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (BuildContext ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text(
                  'Đính Kèm & Phương Tiện',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF4338CA),
                    child: Icon(Icons.photo_library_rounded,
                        color: Colors.white, size: 20),
                  ),
                  title: const Text('Thư viện ảnh điện thoại'),
                  subtitle: const Text('Chọn ảnh từ bộ sưu tập của bạn'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickAndSendImage(ImageSource.gallery);
                  },
                ),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF10B981),
                    child: Icon(Icons.camera_alt_rounded,
                        color: Colors.white, size: 20),
                  ),
                  title: const Text('Chụp ảnh bằng Camera'),
                  subtitle: const Text('Mở máy ảnh và chụp gửi ngay'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickAndSendImage(ImageSource.camera);
                  },
                ),
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF6366F1),
                    child: Icon(Icons.picture_as_pdf,
                        color: Colors.white, size: 20),
                  ),
                  title: const Text('Tài liệu PDF / Báo cáo đề tài'),
                  subtitle: const Text('Dung lượng tối đa 5MB'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _pickAndSendPdf();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (BuildContext context, Widget? child) {
        final ChatRoomModel? selectedRoom = widget.viewModel.selectedRoom;
        final String? currentRoomId = selectedRoom?.id;
        if (currentRoomId != _lastSelectedRoomId) {
          _lastSelectedRoomId = currentRoomId;
          if (currentRoomId != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _scrollController.hasClients) {
                _scrollController.jumpTo(0);
              }
            });
          }
        }

        if (selectedRoom != null) {
          return _buildConversationScreen(selectedRoom);
        }

        return _buildRoomsListScreen();
      },
    );
  }

  // =========================================================================
  // 1. MÀN HÌNH DANH SÁCH PHÒNG CHAT (1:1 VỚI HÌNH 0: Tin Nhắn & Đội Thi)
  // =========================================================================
  Widget _buildRoomsListScreen() {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1.0,
        title: const Text(
          'Tin Nhắn & Đội Thi',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: Color(0xFF0F172A),
          ),
        ),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF0F172A), size: 24),
            tooltip: 'Làm mới',
            onPressed: () => widget.viewModel.loadRooms(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: <Widget>[
          // Search Bar: Pill shape matching Trang chủ
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(18),
              ),
              child: TextField(
                controller: _searchController,
                style: const TextStyle(fontSize: 12, color: Color(0xFF0F172A)),
                decoration: const InputDecoration(
                  hintText: 'Tìm theo tên đội hoặc tin nhắn...',
                  hintStyle: TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
                  prefixIcon: Icon(Icons.search_rounded, size: 16, color: Color(0xFF6B7280)),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 7),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ),

          // Filter Pills: "Tất cả", "Đội của tôi", "Chưa đọc"
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              children: <Widget>[
                _buildFilterChip('ALL', 'Tất cả'),
                const SizedBox(width: 8),
                _buildFilterChip('MY_TEAMS', 'Đội của tôi'),
                const SizedBox(width: 8),
                _buildFilterChip('UNREAD', 'Chưa đọc'),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Rooms List
          Expanded(
            child: Builder(
              builder: (BuildContext context) {
                if (widget.viewModel.isLoading) {
                  return const ChatListSkeleton(count: 5);
                }

                if (widget.viewModel.hasError && widget.viewModel.rooms.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            widget.viewModel.errorMessage ??
                                'Không tải được danh sách phòng chat.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFF64748B)),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: widget.viewModel.loadRooms,
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final String query = _searchController.text.trim();
                final List<ChatRoomModel> allRooms = widget.viewModel.rooms;

                final List<ChatRoomModel> rooms = allRooms.where((ChatRoomModel r) {
                  if (_selectedFilter == 'MY_TEAMS' && !r.isTeamRoom) return false;
                  if (_selectedFilter == 'UNREAD' && r.unreadCount == 0) return false;
                  if (query.isNotEmpty) {
                    final bool matchTitle = matchesSearch(r.title, query);
                    final bool matchSnippet =
                        matchesSearch(r.lastMessageSnippet ?? '', query);
                    if (!matchTitle && !matchSnippet) return false;
                  }
                  return true;
                }).toList();

                if (rooms.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(Icons.chat_bubble_outline_rounded,
                              size: 56, color: Color(0xFF94A3B8)),
                          const SizedBox(height: 16),
                          const Text(
                            'Chưa có cuộc trò chuyện nào.',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _selectedFilter == 'UNREAD'
                                ? 'Bạn đã đọc tất cả tin nhắn!'
                                : _selectedFilter == 'MY_TEAMS'
                                    ? 'Bạn chưa có phòng chat đội thi nào.'
                                    : 'Khi bạn tạo đội hoặc tham gia một đội thi, phòng chat nội bộ sẽ tự động xuất hiện tại đây!',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return RefreshIndicator(
                  color: const Color(0xFF4338CA),
                  onRefresh: () => widget.viewModel.loadRooms(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    itemCount: rooms.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (BuildContext context, int index) {
                      final ChatRoomModel room = rooms[index];
                      return _buildChatRoomCard(room, index: index);
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String key, String label) {
    final bool isSelected = _selectedFilter == key;
    return InkWell(
      onTap: () => setState(() => _selectedFilter = key),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF4F46E5) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? const Color(0xFF4F46E5) : const Color(0xFFE2E8F0),
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            color: isSelected ? Colors.white : const Color(0xFF1F2937),
            letterSpacing: -0.1,
          ),
        ),
      ),
    );
  }

  Widget _buildChatRoomCard(ChatRoomModel room, {int index = 0}) {
    final DateTime? localLastAt = room.lastMessageAt?.toLocal();
    final String? timeStr = localLastAt != null
        ? '${localLastAt.hour.toString().padLeft(2, '0')}:${localLastAt.minute.toString().padLeft(2, '0')}'
        : null;

    return FadeSlideTransition(
      delay: Duration(milliseconds: (index * 40).clamp(0, 240)),
      child: BouncingWidget(
        onTap: () => widget.viewModel.selectRoom(room),
        scaleDown: 0.98,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFF1F5F9), width: 1.5),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x06000000),
                blurRadius: 10,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(14.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
              // Sleek Avatar with Team/Online Status Badge
              Stack(
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: AppNetworkOrBase64Image(
                        src: room.avatarImageUrl,
                        fit: BoxFit.cover,
                        placeholder: CircleAvatar(
                          radius: 22,
                          backgroundColor: _getAvatarColor(room.title),
                          child: Text(
                            _getInitials(room.title),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (room.isTeamRoom)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: const BoxDecoration(
                            color: Color(0xFF4F46E5),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.groups_rounded,
                            size: 8,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    )
                  else
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: const Color(0xFF22C55E),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              // Room Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // Title and Time Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            room.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: Color(0xFF0F172A),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (timeStr != null) ...<Widget>[
                          const SizedBox(width: 8),
                          Text(
                            timeStr,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Snippet and Unread Indicator Dot
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Builder(
                            builder: (BuildContext _) {
                              final String? rawSnippet = room.lastMessageSnippet?.trim();
                              final String displaySnippet;
                              if (rawSnippet == null || rawSnippet.isEmpty) {
                                displaySnippet = 'Chưa có tin nhắn';
                              } else if (rawSnippet.startsWith('[image]') ||
                                  rawSnippet.startsWith('data:image')) {
                                displaySnippet = '📷 [Hình ảnh]';
                              } else if (rawSnippet.startsWith('[file:')) {
                                displaySnippet = '📎 [Tệp PDF]';
                              } else {
                                displaySnippet = rawSnippet;
                              }
                              return Text(
                                displaySnippet,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w400,
                                ),
                              );
                            },
                          ),
                        ),
                        if (room.unreadCount > 0) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFF4338CA),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (room.lastSeq > 0) ...<Widget>[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '#${room.lastSeq}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF4338CA),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  }

  // =========================================================================
  // 2. MÀN HÌNH CUỘC TRÒ CHUYỆN (1:1 VỚI HÌNH 1: BK AI Innovators Team)
  // =========================================================================
  Widget _buildConversationScreen(ChatRoomModel room) {
    final List<ChatMessageModel> messages = widget.viewModel.messages;
    final String? currentUserId = widget.viewModel.currentUserId;
    final bool hasPermission = widget.viewModel.hasPermission;
    final bool isReady = widget.viewModel.isReady;
    final bool isMqttConnected = widget.viewModel.isMqttConnected;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1.0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF0F172A)),
          tooltip: 'Quay lại',
          onPressed: () => widget.viewModel.clearSelectedRoom(),
        ),
        titleSpacing: 0,
        title: Row(
          children: <Widget>[
            // Sleek circle avatar with online green dot
            Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    width: 36,
                    height: 36,
                    child: AppNetworkOrBase64Image(
                      src: room.avatarImageUrl,
                      fit: BoxFit.cover,
                      placeholder: CircleAvatar(
                        radius: 18,
                        backgroundColor: const Color(0xFF6D28D9),
                        child: Text(
                          _getInitials(room.title),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -1,
                  right: -1,
                  child: PulsingWidget(
                    minScale: 0.85,
                    maxScale: 1.15,
                    duration: const Duration(milliseconds: 1400),
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: const Color(0xFF22C55E),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    room.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: <Widget>[
                      const Icon(Icons.groups_rounded, size: 14, color: Color(0xFF64748B)),
                      const SizedBox(width: 4),
                      Text(
                        '${room.participants.length} thành viên',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: <Widget>[
          if (widget.showSimulatedCalls) ...<Widget>[
            // Voice call icon (Direct Audio Call)
            IconButton(
              icon: const Icon(Icons.phone_outlined, color: Color(0xFF0F172A), size: 24),
              tooltip: 'Gọi thoại',
              onPressed: () => _startDirectCall(context, room, CallType.audio),
            ),
            // Video call icon (Direct Video Call)
            IconButton(
              icon: const Icon(Icons.videocam_outlined, color: Color(0xFF0F172A), size: 26),
              tooltip: 'Gọi Video',
              onPressed: () => _startDirectCall(context, room, CallType.video),
            ),
            // More icon
            IconButton(
              icon: const Icon(Icons.more_horiz_rounded, color: Color(0xFF0F172A), size: 24),
              tooltip: 'Tùy chọn',
              onPressed: () => _showCallOptionsSheet(context, room),
            ),
          ],
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: <Widget>[
          // Reconnecting Banner
          if (!isMqttConnected)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              padding: const EdgeInsets.fromLTRB(14, 2, 4, 2),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.wifi_rounded, color: AppColors.primary, size: 18),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Đang kết nối lại...',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Làm mới',
                    icon: const Icon(Icons.refresh_rounded,
                        color: AppColors.primary, size: 20),
                    onPressed: () =>
                        unawaited(widget.viewModel.catchUpMissingMessages()),
                  ),
                ],
              ),
            ),

          // 403 Forbidden Banner
          if (!hasPermission)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: AppColors.error.withValues(alpha: 0.12),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.lock_person_outlined,
                      color: AppColors.error, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.viewModel.permissionErrorMessage ??
                          'Bạn không có quyền gửi tin nhắn trong phòng này.',
                      style: const TextStyle(
                        color: AppColors.error,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Message List
          Expanded(
            child: Builder(
              builder: (BuildContext context) {
                if (widget.viewModel.isLoading && messages.isEmpty) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  );
                }

                if (messages.isEmpty && widget.viewModel.hasError) {
                  return Center(
                    child: SingleChildScrollView(
                      child: AppEmptyState(
                        icon: Icons.error_outline,
                        title: 'Không tải được tin nhắn',
                        message: widget.viewModel.errorMessage ??
                            'Vui lòng thử lại.',
                        action: hasPermission
                            ? ElevatedButton(
                                onPressed: () => unawaited(
                                    widget.viewModel.loadMessages(room.id)),
                                child: const Text('Thử lại'),
                              )
                            : null,
                      ),
                    ),
                  );
                }

                if (messages.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                      child: Text(
                        'Chưa có tin nhắn',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textMuted, fontSize: 13),
                      ),
                    ),
                  );
                }

                final List<Widget> timelineItems = _buildTimelineItems(
                  messages,
                  room,
                  currentUserId,
                  widget.viewModel,
                );

                return NotificationListener<ScrollNotification>(
                  onNotification: (ScrollNotification notification) {
                    if (notification is OverscrollNotification &&
                        notification.overscroll > 0 &&
                        notification.metrics.extentAfter <= 120) {
                      _maybeLoadOlder();
                    }
                    return false;
                  },
                  child: ListView.builder(
                    controller: _scrollController,
                    reverse: true,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    itemCount: timelineItems.length,
                    itemBuilder: (BuildContext context, int index) {
                      return timelineItems[timelineItems.length - 1 - index];
                    },
                  ),
                );
              },
            ),
          ),

          // Text Composer & Action Controls (Matching Image 1)
          _buildComposer(hasPermission, isReady),
        ],
      ),
    );
  }

  String _formatDateLabel(DateTime localDate) {
    final DateTime now = DateTime.now();
    final int diffDays = DateTime.utc(now.year, now.month, now.day)
        .difference(DateTime.utc(localDate.year, localDate.month, localDate.day))
        .inDays;
    if (diffDays == 0) return 'Hôm nay';
    if (diffDays == 1) return 'Hôm qua';
    final String dd = localDate.day.toString().padLeft(2, '0');
    final String mm = localDate.month.toString().padLeft(2, '0');
    return '$dd/$mm/${localDate.year}';
  }

  Widget _buildDateSeparator(String label) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.borderLight,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }

  List<Widget> _buildTimelineItems(
    List<ChatMessageModel> messages,
    ChatRoomModel room,
    String? currentUserId,
    ChatViewModel vm,
  ) {
    final List<Widget> items = <Widget>[];
    if (vm.isLoadingOlder) {
      items.add(
        const Padding(
          key: Key('chat_loading_older'),
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Center(
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
      );
    } else if (vm.olderErrorMessage != null && vm.hasMoreOlder) {
      items.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Center(
            child: TextButton.icon(
              onPressed: () => unawaited(vm.loadOlderMessages()),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Không tải được tin cũ. Thử lại'),
            ),
          ),
        ),
      );
    }

    DateTime? lastDay;
    for (final ChatMessageModel msg in messages) {
      final DateTime local = msg.createdAt.toLocal();
      final DateTime day = DateTime(local.year, local.month, local.day);
      if (lastDay == null || day != lastDay) {
        lastDay = day;
        items.add(_buildDateSeparator(_formatDateLabel(local)));
      }
      final Widget bubble = (currentUserId != null && msg.isMe(currentUserId))
          ? _buildDynamicOutgoingBubble(msg, room)
          : _buildDynamicIncomingBubble(msg, room);
      items.add(
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: bubble,
        ),
      );
    }
    return items;
  }

  // =========================================================================
  // 3. MESSAGE BUBBLE BUILDERS (1:1 VỚI HÌNH 1)
  // =========================================================================
  void _startDirectCall(
      BuildContext context, ChatRoomModel room, CallType type) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => DirectCallView(
          roomName: room.title,
          roomId: room.id,
          initialType: type,
          onCallEnded: (int duration, CallType callType) {
            final String durationStr =
                '${(duration ~/ 60).toString().padLeft(2, '0')}:${(duration % 60).toString().padLeft(2, '0')}';
            final String iconStr = callType == CallType.video ? '📹' : '📞';
            final String typeName = callType == CallType.video
                ? 'Cuộc gọi video'
                : 'Cuộc gọi thoại';
            final String text = '$iconStr $typeName ($durationStr)';
            widget.viewModel.sendMessage(text);
          },
        ),
      ),
    );
  }

  void _showCallOptionsSheet(BuildContext context, ChatRoomModel room) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext ctx) {
        return SafeArea(
          child: Padding(
            padding:
                const EdgeInsets.symmetric(vertical: 16.0, horizontal: 8.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                if (widget.showSimulatedCalls) ...<Widget>[
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Color(0xFFEFF6FF),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.phone_rounded,
                          color: Color(0xFF2563EB)),
                    ),
                    title: const Text('Gọi thoại trực tiếp',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text(
                        'Đàm thoại âm thanh chất lượng cao HD Voice'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _startDirectCall(context, room, CallType.audio);
                    },
                  ),
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Color(0xFFEEF2FF),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.videocam_rounded,
                          color: Color(0xFF4338CA)),
                    ),
                    title: const Text('Gọi video trực tiếp',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text(
                        'Cuộc gọi hình ảnh độ nét cao với camera'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _startDirectCall(context, room, CallType.video);
                    },
                  ),
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: Color(0xFFECFDF5),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.ring_volume_rounded,
                          color: Color(0xFF059669)),
                    ),
                    title: const Text('Mô phỏng cuộc gọi đến',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: const Text(
                        'Kiểm thử giao diện nhận cuộc gọi từ đồng đội'),
                    onTap: () {
                      Navigator.pop(ctx);
                      IncomingCallDialog.show(
                        context,
                        callerName: 'Nguyễn Văn A',
                        roomName: room.title,
                        roomId: room.id,
                        callType: CallType.audio,
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  bool _isCallMessage(String content) =>
      content.startsWith('📞') || content.startsWith('📹');

  Widget _buildCallCard(ChatMessageModel msg, bool isMe, ChatRoomModel room) {
    final bool isVideo = msg.content.startsWith('📹');
    final String cleanText = msg.content.length > 2
        ? msg.content.substring(2).trim()
        : msg.content;
    final String timeStr =
        '${msg.createdAt.hour.toString().padLeft(2, '0')}:${msg.createdAt.minute.toString().padLeft(2, '0')}';

    return Container(
      width: 230,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isMe ? const Color(0xFF4338CA) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isMe ? const Color(0xFF3730A3) : const Color(0xFFE2E8F0),
          width: 1,
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isMe
                      ? Colors.white.withValues(alpha: 0.2)
                      : const Color(0xFF4338CA).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isVideo ? Icons.videocam_rounded : Icons.phone_rounded,
                  color: isMe ? Colors.white : const Color(0xFF4338CA),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      isVideo ? 'Cuộc gọi video' : 'Cuộc gọi thoại',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                        color: isMe ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      cleanText,
                      style: TextStyle(
                        fontSize: 12,
                        color: isMe ? Colors.white70 : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            color: isMe ? Colors.white24 : const Color(0xFFF1F5F9),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                timeStr,
                style: TextStyle(
                  fontSize: 11,
                  color: isMe ? Colors.white60 : const Color(0xFF94A3B8),
                ),
              ),
              if (widget.showSimulatedCalls)
                InkWell(
                  onTap: () => _startDirectCall(
                    context,
                    room,
                    isVideo ? CallType.video : CallType.audio,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isMe
                          ? Colors.white.withValues(alpha: 0.25)
                          : const Color(0xFF4338CA),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          isVideo ? Icons.videocam_rounded : Icons.phone_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'Gọi lại',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Avatar of the sender: their photo, else the initials of their name (never of the id).
  Widget _senderAvatar(ChatMessageModel msg, ChatRoomModel room) {
    final String? url = room.members[msg.senderId]?.avatarUrl;
    return CircleAvatar(
      radius: 15,
      backgroundColor: const Color(0xFFF3E8FF),
      foregroundImage: url != null ? NetworkImage(url) : null,
      onForegroundImageError: url != null ? (Object _, StackTrace? __) {} : null,
      child: Text(
        _getInitials(room.nameOf(msg.senderId) ?? 'Thành viên'),
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: Color(0xFF6D28D9),
        ),
      ),
    );
  }

  Widget _buildDynamicIncomingBubble(
      ChatMessageModel msg, ChatRoomModel room) {
    if (_isCallMessage(msg.content)) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _senderAvatar(msg, room),
          const SizedBox(width: 10),
          _buildCallCard(msg, false, room),
        ],
      );
    }

    final DateTime localTime = msg.createdAt.toLocal();
    final String timeStr =
        '${localTime.hour.toString().padLeft(2, '0')}:${localTime.minute.toString().padLeft(2, '0')}';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _senderAvatar(msg, room),
        const SizedBox(width: 10),
        Flexible(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFF1F5F9)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // In a team room several people write: say who.
                if (room.isTeamRoom) ...<Widget>[
                  Text(
                    room.nameOf(msg.senderId) ?? 'Thành viên',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _getAvatarColor(msg.senderId),
                    ),
                  ),
                  const SizedBox(height: 3),
                ],
                if (_isImageMessage(msg.content))
                  _buildImageWidget(msg.content)
                else if (_isFileMessage(msg.content))
                  _buildFileWidget(msg.content, outgoing: false)
                else
                  Text(
                    msg.content,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF0F172A),
                      height: 1.4,
                    ),
                  ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.bottomRight,
                  child: Text(
                    timeStr,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 40),
      ],
    );
  }

  Widget _buildDynamicOutgoingBubble(
      ChatMessageModel msg, ChatRoomModel room) {
    if (_isCallMessage(msg.content)) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: <Widget>[
          _buildCallCard(msg, true, room),
        ],
      );
    }

    final DateTime localTime = msg.createdAt.toLocal();
    final String timeStr =
        '${localTime.hour.toString().padLeft(2, '0')}:${localTime.minute.toString().padLeft(2, '0')}';

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: <Widget>[
        if (msg.isFailed)
          IconButton(
            tooltip: 'Gửi lại',
            icon: const Icon(Icons.refresh_rounded, color: AppColors.error, size: 20),
            onPressed: () => unawaited(widget.viewModel.retryMessage(msg)),
          ),
        const SizedBox(width: 40),
        Flexible(
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 14, 10),
            decoration: BoxDecoration(
              color: msg.isFailed ? const Color(0xFFDC2626) : const Color(0xFF4338CA),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                if (_isImageMessage(msg.content))
                  _buildImageWidget(msg.content)
                else if (_isFileMessage(msg.content))
                  _buildFileWidget(msg.content, outgoing: true)
                else
                  Text(
                    msg.content,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.white,
                      height: 1.35,
                    ),
                  ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      timeStr,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.white.withValues(alpha: 0.75),
                      ),
                    ),
                    const SizedBox(width: 4),
                    if (msg.isPending)
                      const SizedBox(
                        width: 11,
                        height: 11,
                        child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white70),
                      )
                    else if (msg.isSent)
                      const Icon(Icons.done_all_rounded, size: 14, color: Colors.white70)
                    else if (msg.isFailed)
                      const Icon(Icons.error_outline_rounded, size: 14, color: Colors.amber),
                  ],
                ),
                // Without the reason a red bubble looks like a network problem.
                if (msg.isFailed && (msg.errorMessage ?? '').isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    msg.errorMessage!,
                    style: TextStyle(
                        fontSize: 11, color: Colors.white.withValues(alpha: 0.9)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildImageWidget(String content) {
    final Uint8List? bytes = _parseImageBytes(content);
    if (bytes == null) {
      return const Text('[Hình ảnh]', style: TextStyle(fontStyle: FontStyle.italic));
    }
    return GestureDetector(
      onTap: () => _showFullScreenImage(bytes),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.memory(
          bytes,
          width: 200,
          height: 160,
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  // =========================================================================
  // 4. COMPOSER BAR (1:1 VỚI HÌNH 1: +, ảnh, đính kèm, input, nút gửi tím)
  // =========================================================================
  Widget _buildComposer(bool hasPermission, bool isReady) {
    final bool canInteract = hasPermission && isReady;
    final bool hasText = _messageController.text.trim().isNotEmpty;
    final bool canSend = canInteract && hasText;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 6.0),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.borderLight)),
      ),
      child: SafeArea(
        child: Row(
          children: <Widget>[
            // Round "+" button
            IconButton(
              tooltip: 'Thêm tệp đính kèm',
              onPressed: canInteract ? _showFileAttachmentPrompt : null,
              style: IconButton.styleFrom(
                backgroundColor: AppColors.borderLight,
                foregroundColor: AppColors.textSecondary,
                minimumSize: const Size(48, 48),
              ),
              icon: const Icon(Icons.add_rounded, size: 22),
            ),

            // Image gallery quick button
            IconButton(
              tooltip: 'Chọn ảnh',
              onPressed:
                  canInteract ? () => _pickAndSendImage(ImageSource.gallery) : null,
              style: IconButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
                minimumSize: const Size(48, 48),
              ),
              icon: const Icon(Icons.image_outlined, size: 22),
            ),

            // Attachment paperclip quick button
            IconButton(
              tooltip: 'Đính kèm tệp',
              onPressed: canInteract ? _showFileAttachmentPrompt : null,
              style: IconButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
                minimumSize: const Size(48, 48),
              ),
              icon: const Icon(Icons.attach_file_rounded, size: 22),
            ),
            const SizedBox(width: 4),

            // Input TextField Pill
            Expanded(
              child: Container(
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.borderLight,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: TextField(
                  controller: _messageController,
                  enabled: canInteract,
                  style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) {
                    if (canSend) _handleSendMessage();
                  },
                  decoration: const InputDecoration(
                    hintText: 'Nhập tin nhắn...',
                    hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),

            // Round Send Button
            IconButton(
              tooltip: 'Gửi tin nhắn',
              onPressed: canSend ? _handleSendMessage : null,
              style: IconButton.styleFrom(
                backgroundColor: AppColors.primary,
                disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.4),
                foregroundColor: AppColors.textOnPrimary,
                disabledForegroundColor: AppColors.textOnPrimary,
                minimumSize: const Size(48, 48),
              ),
              icon: const Icon(Icons.send_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}


/// Full-screen PDF from a chat message, with a button to save a copy on the device.
class _ChatPdfViewer extends StatefulWidget {
  final String name;
  final Uint8List bytes;

  const _ChatPdfViewer({required this.name, required this.bytes});

  @override
  State<_ChatPdfViewer> createState() => _ChatPdfViewerState();
}

class _ChatPdfViewerState extends State<_ChatPdfViewer> {
  late final PdfControllerPinch _controller =
      PdfControllerPinch(document: PdfDocument.openData(widget.bytes));
  bool _failed = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      final String? path = await FilePicker.saveFile(
          fileName: widget.name, bytes: widget.bytes, type: FileType.custom, allowedExtensions: <String>['pdf']);
      if (path != null) {
        messenger.showSnackBar(const SnackBar(content: Text('Đã lưu tệp PDF.')));
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Không lưu được tệp: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          IconButton(
              tooltip: 'Tải về', icon: const Icon(Icons.download_rounded), onPressed: _save),
        ],
      ),
      body: _failed
          ? const Center(child: Text('Không mở được tệp PDF này.'))
          : PdfViewPinch(
              controller: _controller,
              onDocumentError: (Object _) => setState(() => _failed = true),
            ),
    );
  }
}
