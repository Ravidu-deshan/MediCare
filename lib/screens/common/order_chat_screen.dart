import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/constants/app_colors.dart';

class OrderChatScreen extends StatefulWidget {
  final String orderId;
  final String otherPartyName;
  final Color themeColor;
  const OrderChatScreen({
    super.key,
    required this.orderId,
    required this.otherPartyName,
    required this.themeColor,
  });
  @override
  State<OrderChatScreen> createState() => _OrderChatScreenState();
}

class _OrderChatScreenState extends State<OrderChatScreen> {
  final _ctrl   = TextEditingController();
  final _scroll = ScrollController();
  final _uid    = FirebaseAuth.instance.currentUser?.uid ?? '';
  bool  _sending = false;

  CollectionReference get _messages => FirebaseFirestore.instance
      .collection('orders')
      .doc(widget.orderId)
      .collection('messages');

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    _ctrl.clear();
    try {
      await _messages.add({
        'text':      text,
        'senderId':  _uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      // Scroll to bottom after send
      Future.delayed(const Duration(milliseconds: 200), () {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        }
      });
    } catch (_) {} finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Order Notes', style: TextStyle(fontSize: 15)),
          Text(widget.otherPartyName,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal)),
        ]),
        backgroundColor: widget.themeColor,
        foregroundColor: Colors.white,
      ),
      body: Column(children: [
        // Messages list
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: _messages
                .orderBy('createdAt', descending: false)
                .snapshots(),
            builder: (ctx, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final docs = snap.data?.docs ?? [];
              if (docs.isEmpty) {
                return Center(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.chat_bubble_outline, size: 56, color: Colors.grey.shade300),
                    const SizedBox(height: 12),
                    const Text('No messages yet',
                        style: TextStyle(color: AppColors.textSecondary)),
                    const SizedBox(height: 4),
                    const Text('Send a note to the other party',
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  ]),
                );
              }
              return ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(16),
                itemCount: docs.length,
                itemBuilder: (ctx, i) {
                  final data     = docs[i].data() as Map<String, dynamic>;
                  final text     = data['text'] as String? ?? '';
                  final senderId = data['senderId'] as String? ?? '';
                  final isMine   = senderId == _uid;
                  final ts       = (data['createdAt'] as Timestamp?)?.toDate();

                  return Align(
                    alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.72),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isMine ? widget.themeColor : Colors.grey.shade200,
                        borderRadius: BorderRadius.only(
                          topLeft:     const Radius.circular(16),
                          topRight:    const Radius.circular(16),
                          bottomLeft:  Radius.circular(isMine ? 16 : 4),
                          bottomRight: Radius.circular(isMine ? 4 : 16),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment:
                            isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                        children: [
                          Text(text,
                              style: TextStyle(
                                  color: isMine ? Colors.white : AppColors.textPrimary,
                                  fontSize: 14)),
                          if (ts != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${ts.hour.toString().padLeft(2, '0')}:'
                              '${ts.minute.toString().padLeft(2, '0')}',
                              style: TextStyle(
                                  fontSize: 10,
                                  color: isMine ? Colors.white70 : Colors.grey.shade500),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),

        // Input bar
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06),
                blurRadius: 8, offset: const Offset(0, -2))],
          ),
          child: SafeArea(
            top: false,
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  maxLines: null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Type a note...',
                    filled: true,
                    fillColor: Colors.grey.shade100,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _sending ? null : _send,
                child: Container(
                  width: 44, height: 44,
                  decoration: BoxDecoration(
                    color: widget.themeColor,
                    shape: BoxShape.circle,
                  ),
                  child: _sending
                      ? const Center(child: SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)))
                      : const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
