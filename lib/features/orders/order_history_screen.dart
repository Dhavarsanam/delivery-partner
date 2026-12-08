import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/delivery_order_model.dart';
import '../../core/services/delivery_service.dart';
import 'order_detail_screen.dart';

const _kOrange      = Color(0xFFFF6B2C);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kGreen       = Color(0xFF27AE60);
const _kGreenLight  = Color(0xFFE8F5E9);

// ══════════════════════════════════════════════
//  Order History Screen
//  Usage: Navigator.push → const OrderHistoryScreen()
//  Shows: All completed orders (status == 4)
// ══════════════════════════════════════════════
class OrderHistoryScreen extends StatelessWidget {
  const OrderHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: _kOrange,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Order History',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      ),
      body: StreamBuilder<List<DeliveryOrder>>(
        stream: DeliveryService.getCompletedOrders(),
        builder: (ctx, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator(color: _kOrange));
          }

          final orders = snap.data ?? [];

          if (orders.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                        color: _kOrangeLight, shape: BoxShape.circle),
                    child: const Icon(Icons.receipt_long_rounded,
                        size: 52, color: _kOrange),
                  ),
                  const SizedBox(height: 16),
                  Text('No order found',
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : const Color(0xFF1A1A1A))),
                  const SizedBox(height: 6),
                  const Text('Completed orders will appear here',
                      style: TextStyle(fontSize: 13, color: Colors.grey)),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            physics: const BouncingScrollPhysics(),
            itemCount: orders.length,
            itemBuilder: (_, i) => _HistoryCard(
              order: orders[i],
              onTap: () => Navigator.push(ctx,
                  MaterialPageRoute(
                      builder: (_) => OrderDetailScreen(order: orders[i]))),
            ),
          );
        },
      ),
    );
  }
}

// ── History Card ──
class _HistoryCard extends StatelessWidget {
  final DeliveryOrder order;
  final VoidCallback onTap;

  const _HistoryCard({required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1E1E1E) : Colors.white;
    final textP = isDark ? Colors.white : const Color(0xFF1A1A1A);
    final textS = isDark ? const Color(0xFF999999) : Colors.grey;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
              blurRadius: 8, offset: const Offset(0, 2))],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

            // Header
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: _kGreenLight, borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.check_circle_rounded,
                    color: _kGreen, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(order.id,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w800, color: _kOrange)),
                  Text(
                    DateFormat('dd MMM yyyy • hh:mm a').format(order.placedAt),
                    style: TextStyle(fontSize: 11, color: textS),
                  ),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('₹${order.totalAmount.toStringAsFixed(0)}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800, color: _kGreen)),
                Text('+₹${kPerDeliveryEarning.toStringAsFixed(0)} earned',
                    style: const TextStyle(fontSize: 11, color: _kGreen)),
              ]),
            ]),
            const SizedBox(height: 12),
            Divider(height: 1, color: isDark ? Colors.white12 : null),
            const SizedBox(height: 12),

            // Customer info
            Row(children: [
              Icon(Icons.person_outline_rounded, size: 14, color: textS),
              const SizedBox(width: 6),
              Text(order.userName,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textP)),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              Icon(Icons.location_on_outlined, size: 14, color: textS),
              const SizedBox(width: 6),
              Expanded(child: Text(order.address,
                  style: TextStyle(fontSize: 12, color: textS),
                  maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              Icon(Icons.access_time_rounded, size: 14, color: textS),
              const SizedBox(width: 6),
              Text(order.timeSlot,
                  style: TextStyle(fontSize: 12, color: textS)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: _kGreenLight, borderRadius: BorderRadius.circular(8)),
                child: const Text('Delivered',
                    style: TextStyle(
                        color: _kGreen, fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ]),

            // Items summary
            if (order.items.isNotEmpty) ...[
              const SizedBox(height: 10),
              Divider(height: 1, color: isDark ? Colors.white12 : null),
              const SizedBox(height: 10),
              Text(
                order.items.map((i) => '${i['name']} ×${i['quantity']}').join(', '),
                style: TextStyle(fontSize: 12, color: textS),
                maxLines: 1, overflow: TextOverflow.ellipsis,
              ),
            ],
          ]),
        ),
      ),
    );
  }
}