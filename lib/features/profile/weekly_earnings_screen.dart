import 'package:flutter/material.dart';
import '../../core/models/delivery_order_model.dart';
import '../../core/services/delivery_service.dart';
import '../../core/localization/app_strings.dart';

const _kOrange = Color(0xFFFF6B2C);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kGreen = Color(0xFF27AE60);

// ══════════════════════════════════════════════
//  Weekly Earnings Screen
//  Groups delivered orders into Monday–Sunday weeks and shows a
//  per-week total — the same rhythm the app's own Terms & Conditions
//  already promise ("Earnings are ... paid weekly").
// ══════════════════════════════════════════════
class WeeklyEarningsScreen extends StatelessWidget {
  const WeeklyEarningsScreen({super.key});

  // Monday of the week containing [d].
  DateTime _weekStart(DateTime d) {
    final date = DateTime(d.year, d.month, d.day);
    return date.subtract(Duration(days: date.weekday - 1));
  }

  String _fmtRange(DateTime start) {
    final end = start.add(const Duration(days: 6));
    const months = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${start.day} ${months[start.month]} – ${end.day} ${months[end.month]} ${end.year}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF121212) : const Color(0xFFF8F9FA);
    final cardBg = isDark ? const Color(0xFF1E1E1E) : Colors.white;
    final textP = isDark ? Colors.white : const Color(0xFF1A1A1A);
    final textS = isDark ? Colors.white54 : Colors.grey;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: _kOrange,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(AppStrings.of(context, 'weekly_earnings'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
      ),
      body: StreamBuilder<List<DeliveryOrder>>(
        stream: DeliveryService.getDeliveredOrdersForEarnings(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: _kOrange));
          }
          final orders = snap.data ?? [];
          if (orders.isEmpty) {
            return Center(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: const BoxDecoration(color: _kOrangeLight, shape: BoxShape.circle),
                  child: const Icon(Icons.account_balance_wallet_rounded, size: 48, color: _kOrange),
                ),
                const SizedBox(height: 16),
                Text(AppStrings.of(context, 'no_earnings_yet'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: textS)),
                const SizedBox(height: 6),
                Text(AppStrings.of(context, 'complete_deliveries_msg'), textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: textS)),
              ]),
            );
          }

          // Group orders by the Monday of their delivery week.
          final Map<DateTime, List<DeliveryOrder>> byWeek = {};
          for (final o in orders) {
            final wk = _weekStart(o.earningsDate);
            byWeek.putIfAbsent(wk, () => []).add(o);
          }
          final weeks = byWeek.keys.toList()..sort((a, b) => b.compareTo(a)); // newest first

          final thisWeekStart = _weekStart(DateTime.now());

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            itemCount: weeks.length,
            itemBuilder: (context, i) {
              final weekStart = weeks[i];
              final weekOrders = byWeek[weekStart]!;
              // Partner earns a flat ₹40 per completed delivery (same rate
              // used on the Earnings screen and in DeliveryService.updateStatus).
              // This is NOT the customer's order value (o.totalAmount).
              const perDelivery = 40.0;
              final weekTotal = weekOrders.length * perDelivery;
              final isCurrentWeek = weekStart == thisWeekStart;

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: isCurrentWeek ? Border.all(color: _kOrange, width: 1.5) : null,
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05), blurRadius: 8, offset: const Offset(0, 2))],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Text(_fmtRange(weekStart), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: textP)),
                          if (isCurrentWeek) Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(color: _kOrangeLight, borderRadius: BorderRadius.circular(8)),
                              child: Text(AppStrings.of(context, 'this_week'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: _kOrange)),
                            ),
                          ),
                        ]),
                        const SizedBox(height: 2),
                        Text('${weekOrders.length} ${AppStrings.of(context, 'deliveries_count')}', style: TextStyle(fontSize: 12, color: textS)),
                      ]),
                    ),
                    Text('₹${weekTotal.toStringAsFixed(0)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: _kGreen)),
                  ]),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}