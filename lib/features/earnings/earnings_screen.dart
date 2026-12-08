import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/delivery_order_model.dart';
import '../../core/models/collection_model.dart';
import '../../core/services/delivery_service.dart';
import '../../core/services/collection_service.dart';
import '../../core/localization/app_strings.dart';

const _kOrange      = Color(0xFFFF6B2C);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kGreen       = Color(0xFF27AE60);
const _kGreenLight  = Color(0xFFE8F5E9);
const _kPurple      = Color(0xFF8E44AD);
const _kPurpleLight = Color(0xFFF5EEF8);
const _kBlue        = Color(0xFF2980B9);
const _kBlueLight   = Color(0xFFEBF5FB);

class EarningsScreen extends StatefulWidget {
  const EarningsScreen({super.key});
  @override
  State<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends State<EarningsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      // ── Tab Bar ──
      Container(
        color: _kOrange,
        child: TabBar(
          controller: _tabCtrl,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          tabs: [
            Tab(text: AppStrings.of(context, 'tab_deliveries')),
            Tab(text: AppStrings.of(context, 'tab_collections')),
          ],
        ),
      ),

      Expanded(
        child: TabBarView(
          controller: _tabCtrl,
          children: const [
            _DeliveriesTab(),
            _CollectionsTab(),
          ],
        ),
      ),
    ]);
  }
}

// ══════════════════════════════════════════════
//  Tab 1 — Regular Deliveries
// ══════════════════════════════════════════════
class _DeliveriesTab extends StatelessWidget {
  const _DeliveriesTab();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return StreamBuilder<List<DeliveryOrder>>(
      stream: DeliveryService.getCompletedOrders(),
      builder: (ctx, snap) {
        if (snap.hasError) {
          final isPermissionDenied = snap.error.toString().contains('permission-denied');
          return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                  isPermissionDenied
                      ? "You don't have permission to view earnings."
                      : 'Unable to load earnings. Please try again.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade500))));
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: _kOrange));
        }
        final orders = snap.data ?? [];
        final today  = DateTime.now();

        final todayOrders = orders.where((o) =>
        o.earningsDate.day   == today.day &&
            o.earningsDate.month == today.month &&
            o.earningsDate.year  == today.year).toList();

        final thisMonthOrders = orders.where((o) =>
        o.earningsDate.month == today.month &&
            o.earningsDate.year  == today.year).toList();

        final todayEarnings    = todayOrders.length * kPerDeliveryEarning;
        final monthEarnings    = thisMonthOrders.length * kPerDeliveryEarning;
        final totalEarnings    = orders.length * kPerDeliveryEarning;
        // ₹30 per subscription delivery tracked separately

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(children: [

            // ── 3 Summary cards ──
            Row(children: [
              Expanded(child: _statCard(AppStrings.of(context, 'today'), '₹${todayEarnings.toStringAsFixed(0)}',
                  '${todayOrders.length} ${AppStrings.of(context, 'trips')}', _kOrange, _kOrangeLight, Icons.today_rounded)),
              const SizedBox(width: 10),
              Expanded(child: _statCard(AppStrings.of(context, 'this_month'), '₹${monthEarnings.toStringAsFixed(0)}',
                  '${thisMonthOrders.length} ${AppStrings.of(context, 'trips')}', _kBlue, _kBlueLight, Icons.calendar_month_rounded)),
            ]),
            const SizedBox(height: 10),
            _statCardWide(AppStrings.of(context, 'total_earnings'), '₹${totalEarnings.toStringAsFixed(0)}',
                '${orders.length} ${AppStrings.of(context, 'total_deliveries')}', _kGreen, _kGreenLight,
                Icons.account_balance_wallet_rounded),
            const SizedBox(height: 14),

            // Per delivery info
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: _kOrangeLight, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                const Icon(Icons.info_outline_rounded, color: _kOrange, size: 16),
                const SizedBox(width: 8),
                Text(AppStrings.of(context, 'earned_per_delivery'),
                    style: const TextStyle(color: _kOrange, fontSize: 13, fontWeight: FontWeight.w600)),
              ]),
            ),
            const SizedBox(height: 20),

            // History
            if (orders.isEmpty)
              _emptyState('No deliveries yet', Icons.delivery_dining_rounded, isDark)
            else ...[
              _sectionHeader('Delivery History', '${orders.length} total', isDark),
              const SizedBox(height: 10),
              ...orders.map((o) => _deliveryCard(o, isDark)),
            ],
          ]),
        );
      },
    );
  }

  Widget _deliveryCard(DeliveryOrder o, bool isDark) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      borderRadius: BorderRadius.circular(12),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
          blurRadius: 8, offset: const Offset(0, 2))],
    ),
    child: Row(children: [
      Container(padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: _kGreenLight, borderRadius: BorderRadius.circular(8)),
          child: const Icon(Icons.check_circle_rounded, color: _kGreen, size: 20)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(o.id, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _kOrange)),
        const SizedBox(height: 2),
        Text(o.userName, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : const Color(0xFF1A1A1A))),
        Text(DateFormat('dd MMM • hh:mm a').format(o.placedAt),
            style: TextStyle(fontSize: 11, color: isDark ? const Color(0xFF999999) : Colors.grey)),
      ])),
      Text('₹${kPerDeliveryEarning.toStringAsFixed(0)}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _kGreen)),
    ]),
  );
}

// ══════════════════════════════════════════════
//  Tab 2 — Subscription Collections
// ══════════════════════════════════════════════
class _CollectionsTab extends StatelessWidget {
  const _CollectionsTab();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return StreamBuilder<List<SubscriptionCollection>>(
      stream: CollectionService.getMyCollections(),
      builder: (ctx, snap) {
        if (snap.hasError) {
          final isPermissionDenied = snap.error.toString().contains('permission-denied');
          return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                  isPermissionDenied
                      ? "You don't have permission to view collections."
                      : 'Unable to load collections. Please try again.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade500))));
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: _kOrange));
        }

        final collections = snap.data ?? [];
        final today = DateTime.now();

        final todayCollections = collections.where((c) =>
        c.collectedAt.day   == today.day &&
            c.collectedAt.month == today.month &&
            c.collectedAt.year  == today.year).toList();

        final monthCollections = collections.where((c) =>
        c.collectedAt.month == today.month &&
            c.collectedAt.year  == today.year).toList();

        final weeklyCollections  = collections.where((c) => c.planType == 'Weekly').toList();
        final monthlyCollections = collections.where((c) => c.planType == 'Monthly').toList();

        final todayTotal   = todayCollections.fold(0.0, (s, c) => s + c.amount);
        final monthTotal   = monthCollections.fold(0.0, (s, c) => s + c.amount);
        final totalAll     = collections.fold(0.0, (s, c) => s + c.amount);
        final weeklyTotal  = weeklyCollections.fold(0.0, (s, c) => s + c.amount);
        final monthlyTotal = monthlyCollections.fold(0.0, (s, c) => s + c.amount);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(children: [

            // ── Summary cards ──
            Row(children: [
              Expanded(child: _statCard(AppStrings.of(context, 'today'), '₹${todayTotal.toStringAsFixed(0)}',
                  '${todayCollections.length} collected', _kOrange, _kOrangeLight, Icons.today_rounded)),
              const SizedBox(width: 10),
              Expanded(child: _statCard(AppStrings.of(context, 'this_month'), '₹${monthTotal.toStringAsFixed(0)}',
                  '${monthCollections.length} collected', _kBlue, _kBlueLight, Icons.calendar_month_rounded)),
            ]),
            const SizedBox(height: 10),
            _statCardWide('Total Collections', '₹${totalAll.toStringAsFixed(0)}',
                '${collections.length} subscriptions', _kPurple, _kPurpleLight,
                Icons.payments_rounded),
            const SizedBox(height: 14),

            // ── Weekly vs Monthly breakdown ──
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                    blurRadius: 8, offset: const Offset(0, 2))],
              ),
              child: Column(children: [
                Align(alignment: Alignment.centerLeft,
                    child: Text('Breakdown', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF1A1A1A)))),
                const SizedBox(height: 12),
                _breakdownRow('📅 Weekly Plans', weeklyCollections.length, weeklyTotal, _kOrange, isDark),
                const SizedBox(height: 8),
                _breakdownRow('🗓️ Monthly Plans', monthlyCollections.length, monthlyTotal, _kPurple, isDark),
              ]),
            ),
            const SizedBox(height: 20),

            // ── Collection history ──
            if (collections.isEmpty)
              _emptyState('No collections yet', Icons.payments_rounded, isDark)
            else ...[
              _sectionHeader('Collection History', '${collections.length} total', isDark),
              const SizedBox(height: 10),
              ...collections.map((c) => _collectionCard(c, isDark)),
            ],
          ]),
        );
      },
    );
  }

  Widget _breakdownRow(String label, int count, double amount, Color color, [bool isDark = false]) => Row(children: [
    Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
        color: isDark ? Colors.white : const Color(0xFF1A1A1A))),
    const Spacer(),
    Text('$count times', style: TextStyle(fontSize: 12, color: isDark ? const Color(0xFF999999) : Colors.grey)),
    const SizedBox(width: 12),
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text('₹${amount.toStringAsFixed(0)}',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: color)),
    ),
  ]);

  Widget _collectionCard(SubscriptionCollection c, [bool isDark = false]) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      borderRadius: BorderRadius.circular(12),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
          blurRadius: 8, offset: const Offset(0, 2))],
    ),
    child: Row(children: [
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: _kPurpleLight, borderRadius: BorderRadius.circular(8)),
        child: const Icon(Icons.payments_rounded, color: _kPurple, size: 20),
      ),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(c.customerName, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
            color: isDark ? Colors.white : const Color(0xFF1A1A1A))),
        const SizedBox(height: 2),
        Text('${c.planTitle} • ${c.mealType}',
            style: TextStyle(fontSize: 12, color: isDark ? const Color(0xFF999999) : Colors.grey)),
        Text(DateFormat('dd MMM yyyy • hh:mm a').format(c.collectedAt),
            style: TextStyle(fontSize: 11, color: isDark ? const Color(0xFF999999) : Colors.grey)),
      ])),
      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text('₹${c.amount.toStringAsFixed(0)}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _kPurple)),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: c.planType == 'Weekly' ? _kOrangeLight : _kPurpleLight,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(c.planType,
              style: TextStyle(
                  fontSize: 10, fontWeight: FontWeight.w700,
                  color: c.planType == 'Weekly' ? _kOrange : _kPurple)),
        ),
      ]),
    ]),
  );
}

// ── Shared Widgets ──
Widget _statCard(String title, String amount, String sub,
    Color color, Color bgColor, IconData icon) =>
    Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 6),
          Text(title, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 6),
        Text(amount, style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.w900)),
        Text(sub, style: TextStyle(color: color.withValues(alpha: 0.7), fontSize: 11)),
      ]),
    );

Widget _statCardWide(String title, String amount, String sub,
    Color color, Color bgColor, IconData icon) =>
    Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Container(padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 24)),
        const SizedBox(width: 16),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w600)),
          Text(amount, style: TextStyle(color: color, fontSize: 28, fontWeight: FontWeight.w900)),
          Text(sub, style: TextStyle(color: color.withValues(alpha: 0.7), fontSize: 12)),
        ]),
      ]),
    );

Widget _sectionHeader(String title, String sub, [bool isDark = false]) => Row(children: [
  Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800,
      color: isDark ? Colors.white : const Color(0xFF1A1A1A))),
  const Spacer(),
  Text(sub, style: TextStyle(color: isDark ? const Color(0xFF999999) : Colors.grey, fontSize: 13)),
]);

Widget _emptyState(String text, IconData icon, [bool isDark = false]) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 60),
  child: Center(child: Column(children: [
    Icon(icon, size: 48, color: isDark ? Colors.white24 : Colors.grey.shade300),
    const SizedBox(height: 12),
    Text(text, style: TextStyle(color: isDark ? const Color(0xFF999999) : Colors.grey, fontSize: 14)),
  ])),
);