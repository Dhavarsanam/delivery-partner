import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/localization/app_strings.dart';

const _kOrange      = Color(0xFFFF6B2C);
const _kOrangeLight = Color(0xFFFFF0EB);

// ══════════════════════════════════════════════
//  Chat Screen
//  Usage: Navigator.push → ChatScreen(orderId, customerName, customerPhone)
//  Firestore: chats/{chatId}/messages/{msgId}
//  chatId = orderId
// ══════════════════════════════════════════════
class ChatScreen extends StatefulWidget {
  final String orderId;
  final String customerName;
  final String customerPhone;

  const ChatScreen({
    super.key,
    required this.orderId,
    required this.customerName,
    required this.customerPhone,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _db         = FirebaseFirestore.instance;
  final _auth       = FirebaseAuth.instance;
  final _msgCtrl    = TextEditingController();
  final _scrollCtrl = ScrollController();
  bool _sending     = false;
  bool _uploadingImage = false;

  String get _uid => _auth.currentUser?.uid ?? '';
  String get _chatId => widget.orderId.replaceAll('#', '');

  // ── Send text message ──
  Future<void> _sendMessage({String? text, String? imageUrl}) async {
    final content = text?.trim() ?? '';
    if (content.isEmpty && imageUrl == null) return;

    setState(() => _sending = true);
    try {
      await _db
          .collection('chats')
          .doc(_chatId)
          .collection('messages')
          .add({
        'senderId':   _uid,
        'senderType': 'partner',
        'text':       content,
        'imageUrl':   imageUrl ?? '',
        'sentAt':     FieldValue.serverTimestamp(),
        'read':       false,
      });

      // Update chat metadata
      await _db.collection('chats').doc(_chatId).set({
        'orderId':      widget.orderId,
        'partnerId':    _uid,
        'lastMessage':  imageUrl != null ? '📷 Photo' : content,
        'lastMessageAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _msgCtrl.clear();
      _scrollToBottom();
    } catch (e) {
      _showSnack('Failed to send: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // ── Pick, upload and send an image ──
  Future<void> _pickImage() async {
    if (_uploadingImage || _sending) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_library_rounded, color: _kOrange),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_rounded, color: _kOrange),
            title: const Text('Take a photo'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
        ]),
      ),
    );
    if (source == null) return;

    XFile? picked;
    try {
      picked = await ImagePicker().pickImage(source: source, imageQuality: 70);
    } catch (e) {
      _showSnack('Could not open ${source == ImageSource.camera ? 'camera' : 'gallery'}: $e');
      return;
    }
    if (picked == null) return;

    setState(() => _uploadingImage = true);
    try {
      final bytes = await picked.readAsBytes();
      final ref = FirebaseStorage.instance.ref(
          'chat_images/$_chatId/${DateTime.now().millisecondsSinceEpoch}.jpg');
      final task = await ref.putData(
          bytes, SettableMetadata(contentType: 'image/jpeg'));
      if (task.state != TaskState.success) {
        throw Exception('upload state: ${task.state}');
      }
      final url = await task.ref.getDownloadURL();
      await _sendMessage(imageUrl: url);
    } catch (e) {
      _showSnack('Image upload failed: $e');
    } finally {
      if (mounted) setState(() => _uploadingImage = false);
    }
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: _kOrange,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: _kOrange,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Row(children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person_rounded, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.customerName,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            const Text('Customer', style: TextStyle(fontSize: 11, color: Colors.white70)),
          ]),
        ]),
        actions: [
          IconButton(
            icon: const Icon(Icons.call_rounded),
            onPressed: () async {
              final phone = widget.customerPhone.trim();
              if (phone.isEmpty) { _showSnack('Phone number not available'); return; }
              final uri = Uri.parse('tel:$phone');
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri);
              } else if (mounted) {
                _showSnack('Could not open the dialer');
              }
            },
          ),
        ],
      ),
      body: Column(children: [

        // ── Messages list ──
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: _db
                .collection('chats')
                .doc(_chatId)
                .collection('messages')
                .orderBy('sentAt', descending: false)
                .snapshots(),
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(
                    child: CircularProgressIndicator(color: _kOrange));
              }

              final docs = snap.data?.docs ?? [];

              if (docs.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: _kOrangeLight, shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.chat_bubble_outline_rounded,
                            size: 48, color: _kOrange),
                      ),
                      const SizedBox(height: 16),
                      Text(AppStrings.of(context, 'no_message_found'),
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white70 : Colors.grey)),
                      const SizedBox(height: 6),
                      Text(AppStrings.of(context, 'start_conversation'),
                          style: const TextStyle(fontSize: 13, color: Colors.grey)),
                    ],
                  ),
                );
              }

              // Auto scroll on new message
              WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());

              return ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.all(16),
                physics: const BouncingScrollPhysics(),
                itemCount: docs.length,
                itemBuilder: (_, i) {
                  final data = docs[i].data() as Map<String, dynamic>;
                  final isMe = data['senderId'] == _uid;
                  return _MessageBubble(data: data, isMe: isMe, isDark: isDark);
                },
              );
            },
          ),
        ),

        // ── Input bar ──
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
            border: Border(top: BorderSide(color: isDark ? Colors.white12 : Colors.grey.shade200)),
            boxShadow: [BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                blurRadius: 8, offset: const Offset(0, -2))],
          ),
          child: Row(children: [
            // Attachment
            GestureDetector(
              onTap: _uploadingImage ? null : _pickImage,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _kOrangeLight, borderRadius: BorderRadius.circular(12),
                ),
                child: _uploadingImage
                    ? const SizedBox(
                        width: 20, height: 20,
                        child: CircularProgressIndicator(
                            color: _kOrange, strokeWidth: 2))
                    : const Icon(Icons.photo_rounded, color: _kOrange, size: 20),
              ),
            ),
            const SizedBox(width: 10),

            // Text field
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFF5F5F5),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: TextField(
                  controller: _msgCtrl,
                  maxLines: 4,
                  minLines: 1,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: AppStrings.of(context, 'type_a_message'),
                    hintStyle: TextStyle(color: isDark ? Colors.white54 : Colors.grey, fontSize: 14),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                  ),
                  style: TextStyle(fontSize: 14, color: isDark ? Colors.white : Colors.black),
                  onSubmitted: (_) => _sendMessage(text: _msgCtrl.text),
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Send button
            GestureDetector(
              onTap: _sending ? null : () => _sendMessage(text: _msgCtrl.text),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _kOrange, shape: BoxShape.circle,
                ),
                child: _sending
                    ? const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2))
                    : const Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ── Message Bubble ──
class _MessageBubble extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool isMe;
  final bool isDark;

  const _MessageBubble({required this.data, required this.isMe, this.isDark = false});

  @override
  Widget build(BuildContext context) {
    final text     = data['text'] ?? '';
    final imageUrl = data['imageUrl'] ?? '';
    final sentAt   = data['sentAt'] as Timestamp?;
    final timeStr  = sentAt != null
        ? _formatTime(sentAt.toDate())
        : '';

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.72,
        ),
        child: Column(
          crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Container(
              padding: imageUrl.isNotEmpty
                  ? EdgeInsets.zero
                  : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isMe ? _kOrange : (isDark ? const Color(0xFF2A2A2A) : Colors.white),
                borderRadius: BorderRadius.only(
                  topLeft:     const Radius.circular(18),
                  topRight:    const Radius.circular(18),
                  bottomLeft:  Radius.circular(isMe ? 18 : 4),
                  bottomRight: Radius.circular(isMe ? 4 : 18),
                ),
                boxShadow: [BoxShadow(
                    color: Colors.black.withValues(alpha: 0.07),
                    blurRadius: 6, offset: const Offset(0, 2))],
              ),
              child: imageUrl.isNotEmpty
                  ? GestureDetector(
                onTap: () => _openImageViewer(context, imageUrl),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.network(imageUrl,
                      width: 200, height: 160, fit: BoxFit.cover,
                      loadingBuilder: (_, child, progress) => progress == null
                          ? child
                          : Container(
                              width: 200, height: 160,
                              color: Colors.grey.shade200,
                              child: const Center(
                                  child: CircularProgressIndicator(
                                      color: _kOrange, strokeWidth: 2))),
                      errorBuilder: (_, __, ___) => Container(
                        width: 200, height: 80, color: Colors.grey.shade200,
                        child: const Icon(Icons.broken_image_rounded,
                            color: Colors.grey, size: 32),
                      )),
                ),
              )
                  : Text(text,
                  style: TextStyle(
                      color: isMe ? Colors.white : (isDark ? Colors.white : const Color(0xFF1A1A1A)),
                      fontSize: 14, height: 1.4)),
            ),
            const SizedBox(height: 4),
            Text(timeStr,
                style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : Colors.grey)),
          ],
        ),
      ),
    );
  }

  void _openImageViewer(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(children: [
          InteractiveViewer(
            child: Center(
              child: Image.network(url,
                  errorBuilder: (_, __, ___) => const Padding(
                    padding: EdgeInsets.all(40),
                    child: Icon(Icons.broken_image_rounded,
                        color: Colors.white54, size: 48),
                  )),
            ),
          ),
          Positioned(
            top: 4, right: 4,
            child: IconButton(
              icon: const Icon(Icons.close_rounded, color: Colors.white),
              onPressed: () => Navigator.pop(ctx),
            ),
          ),
        ]),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    var h = dt.hour % 12;
    if (h == 0) h = 12; // midnight / noon show as 12, not 0
    final m = dt.minute.toString().padLeft(2, '0');
    final am = dt.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $am';
  }
}