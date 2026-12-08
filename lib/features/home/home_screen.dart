import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/models/partner_model.dart';
import '../../core/models/delivery_order_model.dart';
import '../../core/services/delivery_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/utils/map_utils.dart';
import '../orders/order_detail_screen.dart';
import '../orders/weekly_assignments_screen.dart';
import '../../core/services/location_tracking_service.dart';
import '../earnings/earnings_screen.dart';
import '../profile/profile_screen.dart';
import '../../core/localization/app_strings.dart';

const _kOrange      = Color(0xFFFF6B2C);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kGreen       = Color(0xFF27AE60);
const _kGreenLight  = Color(0xFFE8F5E9);
const _kRed         = Color(0xFFE74C3C);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  PartnerModel? _partner;
  bool _isOnline = false;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _orderSub;
  StreamSubscription<List<DeliveryOrder>>? _activeOrderSub;
  bool _firstSnapshot = true;

  @override
  void initState() {
    super.initState();
    _loadPartner();
    NotificationService.init();
    _listenForNewOrders();
    _watchActiveOrderForLocationTracking();
  }

  @override
  void dispose() {
    _orderSub?.cancel();
    _activeOrderSub?.cancel();
    LocationTrackingService.stopTracking();
    super.dispose();
  }

  // While this partner has an order that's "Out for Delivery" (status 3),
  // stream this device's GPS location onto that order doc so the customer
  // app can show a live moving marker. Stops automatically once the order
  // moves past that status (delivered/cancelled) or there's none active.
  void _watchActiveOrderForLocationTracking() {
    _activeOrderSub = DeliveryService.getMyOrders().listen((orders) {
      final outForDelivery = orders.where((o) => o.status == 3).toList();
      if (outForDelivery.isNotEmpty) {
        LocationTrackingService.startTracking(outForDelivery.first.id);
      } else {
        LocationTrackingService.stopTracking();
      }
    });
  }

  // Listen for newly added pending orders and fire a local alert.
  // On the first snapshot we register the already-existing orders as
  // "seen" (rather than just skipping the snapshot) so that later
  // Firestore replays of those docs never re-alert, but a genuinely new
  // order still does — NotificationService dedupes by order id and also
  // honours the partner's notification preference.
  void _listenForNewOrders() {
    _orderSub = DeliveryService.getPendingOrdersSnapshots().listen((snap) {
      if (_firstSnapshot) {
        _firstSnapshot = false;
        NotificationService.markSeen(
          snap.docs.map((d) => (d.data()['id'] ?? d.id).toString()),
        );
        return;
      }
      if (!_isOnline) return;

      for (final change in snap.docChanges) {
        if (change.type == DocumentChangeType.added) {
          final data = change.doc.data();
          if (data == null) continue;
          final assignedPartnerId = data['assignedPartnerId'] ?? '';
          if (assignedPartnerId.toString().isNotEmpty) continue;

          NotificationService.showNewOrderAlert(
            orderId: (data['id'] ?? change.doc.id).toString(),
            amount: (data['totalAmount'] ?? 0).toDouble(),
          );
        }
      }
    });
  }

  Future<void> _loadPartner() async {
    final p = await DeliveryService.getPartner();
    if (mounted) setState(() {
      _partner  = p;
      _isOnline = p?.isOnline ?? false;
    });
  }

  Future<void> _toggleOnline(bool val) async {
    setState(() => _isOnline = val);
    try {
      await DeliveryService.setOnlineStatus(val);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isOnline = !val); // revert — the write didn't land
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not update your status. Check your connection.'),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tabLabels = [AppStrings.of(context, 'tab_home'), AppStrings.of(context, 'tab_orders'), AppStrings.of(context, 'tab_weekly'), AppStrings.of(context, 'tab_earnings'), AppStrings.of(context, 'tab_profile')];
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: _kOrange,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.delivery_dining_rounded, size: 22),
          const SizedBox(width: 8),
          Text(tabLabels[_tab],
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
        ]),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Row(children: [
              Text(_isOnline ? AppStrings.of(context, 'online') : AppStrings.of(context, 'offline'),
                  style: TextStyle(
                      fontSize: 12,
                      color: _isOnline ? Colors.greenAccent : Colors.white60,
                      fontWeight: FontWeight.w600)),
              const SizedBox(width: 6),
              Transform.scale(
                scale: 0.8,
                child: Switch(
                  value: _isOnline,
                  onChanged: _toggleOnline,
                  activeColor: Colors.greenAccent,
                  inactiveThumbColor: Colors.white54,
                  inactiveTrackColor: Colors.white24,
                ),
              ),
            ]),
          ),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          _HomeTab(partner: _partner, isOnline: _isOnline),
          _AvailableOrdersTab(isOnline: _isOnline),
          const WeeklyAssignmentsScreen(),
          const EarningsScreen(),
          ProfileScreen(partner: _partner),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tab,
        onTap: (i) => setState(() => _tab = i),
        selectedItemColor: _kOrange,
        unselectedItemColor: Colors.grey,
        type: BottomNavigationBarType.fixed,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 10),
        unselectedLabelStyle: const TextStyle(fontSize: 10),
        items: [
          BottomNavigationBarItem(icon: const Icon(Icons.home_rounded), label: AppStrings.of(context, 'tab_home')),
          BottomNavigationBarItem(icon: const Icon(Icons.receipt_long_rounded), label: AppStrings.of(context, 'tab_orders')),
          BottomNavigationBarItem(icon: const Icon(Icons.calendar_month_rounded), label: AppStrings.of(context, 'tab_weekly')),
          BottomNavigationBarItem(icon: const Icon(Icons.account_balance_wallet_rounded), label: AppStrings.of(context, 'tab_earnings')),
          BottomNavigationBarItem(icon: const Icon(Icons.person_rounded), label: AppStrings.of(context, 'tab_profile')),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════
//  HOME TAB — Stats + Active Order
// ══════════════════════════════════════════════
class _HomeTab extends StatelessWidget {
  final PartnerModel? partner;
  final bool isOnline;
  const _HomeTab({required this.partner, required this.isOnline});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return StreamBuilder<List<DeliveryOrder>>(
      stream: DeliveryService.getAllMyOrders(),
      builder: (ctx, snap) {
        final allOrders   = snap.data ?? [];
        final today       = DateTime.now();
        // Cancelled orders were never actually handled/delivered — excluded
        // from every dashboard count for a consistent "orders I've actually
        // worked on" definition (matches Order History / Earnings, which
        // already only ever count non-cancelled orders).
        final countedOrders = allOrders.where((o) => o.status != 5).toList();
        final todayOrders = countedOrders.where((o) {
          // ✅ FIX — was comparing against `o.placedAt` (when the CUSTOMER
          // placed the order), so an order placed days ago but delivered
          // just now never showed up as "today". `earningsDate` (added for
          // Earnings) already resolves to the real delivery-completion time
          // when known, falling back to placedAt only for orders that
          // haven't been delivered yet — same source of truth used there.
          return o.earningsDate.day   == today.day &&
              o.earningsDate.month == today.month &&
              o.earningsDate.year  == today.year;
        }).toList();
        final weekStart = DateTime(today.year, today.month, today.day)
            .subtract(Duration(days: today.weekday - 1)); // Monday 00:00
        final weekEnd = weekStart.add(const Duration(days: 7)); // next Monday 00:00
        final weekOrders = countedOrders.where((o) =>
        !o.earningsDate.isBefore(weekStart) && o.earningsDate.isBefore(weekEnd)).toList();

        // Active order (out for delivery)
        final activeOrders = allOrders.where((o) => o.status == 3).toList();

        return SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(children: [

            // ── Partner greeting ──
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              decoration: const BoxDecoration(
                color: _kOrange,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  'Good ${_greeting()}, 👋',
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
                const SizedBox(height: 4),
                Text(
                  partner?.name ?? 'Delivery User',
                  style: const TextStyle(
                      color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Row(children: [
                  const Icon(Icons.location_on_rounded, color: Colors.white70, size: 14),
                  const SizedBox(width: 4),
                  Text(
                    partner?.area ?? 'Area not set',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isOnline
                          ? Colors.green.withValues(alpha: 0.3)
                          : Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                        width: 6, height: 6,
                        decoration: BoxDecoration(
                          color: isOnline ? Colors.greenAccent : Colors.white54,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isOnline ? 'Online' : 'Offline',
                        style: TextStyle(
                            color: isOnline ? Colors.greenAccent : Colors.white54,
                            fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ]),
                  ),
                ]),
              ]),
            ),

            // ── Stats Cards ──
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: Column(children: [

                // Row 1 — Today + This Week
                Row(children: [
                  Expanded(child: _StatCard(
                    title: AppStrings.of(context, 'todays_orders'),
                    value: '${todayOrders.length}',
                    icon: Icons.today_rounded,
                    color: _kGreen,
                    bg: _kGreenLight,
                  )),
                  const SizedBox(width: 12),
                  Expanded(child: _StatCard(
                    title: AppStrings.of(context, 'this_week'),
                    value: '${weekOrders.length}',
                    icon: Icons.date_range_rounded,
                    color: _kRed,
                    bg: const Color(0xFFFCEBEB),
                  )),
                ]),
                const SizedBox(height: 12),

                // Row 2 — Total Orders (full width, since Cash in Hand is removed)
                SizedBox(
                  width: double.infinity,
                  child: _StatCard(
                    title: AppStrings.of(context, 'stat_total_orders'),
                    value: '${countedOrders.length}',
                    icon: Icons.receipt_long_rounded,
                    color: _kOrange,
                    bg: _kOrangeLight,
                  ),
                ),
                const SizedBox(height: 20),

                // ── Active Order ──
                if (activeOrders.isNotEmpty) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(AppStrings.of(context, 'active_order'),
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: isDark ? Colors.white : const Color(0xFF1A1A1A))),
                  ),
                  const SizedBox(height: 10),
                  ...activeOrders.map((order) => _ActiveOrderCard(
                    order: order,
                    onTap: () => Navigator.push(ctx,
                        MaterialPageRoute(builder: (_) =>
                            OrderDetailScreen(order: order))),
                  )),
                ] else ...[
                  // ── No active order ──
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                          blurRadius: 8, offset: const Offset(0, 2))],
                    ),
                    child: Column(children: [
                      Icon(Icons.delivery_dining_rounded,
                          size: 48, color: isDark ? Colors.white24 : Colors.grey.shade300),
                      const SizedBox(height: 12),
                      Text(
                        isOnline
                            ? 'No active deliveries\nWaiting for new orders...'
                            : 'You are offline\nGo online to receive orders',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: isDark ? Colors.white54 : Colors.grey.shade500,
                            fontSize: 14, height: 1.5),
                      ),
                    ]),
                  ),
                ],
                const SizedBox(height: 24),
              ]),
            ),
          ]),
        );
      },
    );
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Morning';
    if (h < 17) return 'Afternoon';
    return 'Evening';
  }
}

// ── Stat Card ──
class _StatCard extends StatelessWidget {
  final String title, value;
  final IconData icon;
  final Color color, bg;

  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    required this.bg,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: isDark ? [] : [BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(height: 12),
        Text(value,
            style: TextStyle(
                fontSize: 24, fontWeight: FontWeight.w800, color: color)),
        const SizedBox(height: 2),
        Text(title,
            style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ]),
    );
  }
}

// ── Active Order Card ──
class _ActiveOrderCard extends StatelessWidget {
  final DeliveryOrder order;
  final VoidCallback onTap;

  const _ActiveOrderCard({required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _kOrange.withValues(alpha: 0.3), width: 1.5),
          boxShadow: [BoxShadow(
              color: _kOrange.withValues(alpha: 0.1),
              blurRadius: 12, offset: const Offset(0, 4))],
        ),
        child: Column(children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _kOrangeLight,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Row(children: [
              const Icon(Icons.local_shipping_rounded, color: _kOrange, size: 18),
              const SizedBox(width: 8),
              Text(order.id,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800, color: _kOrange)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: _kOrange, borderRadius: BorderRadius.circular(20)),
                child: Text(AppStrings.of(context, 'out_for_delivery'),
                    style: TextStyle(color: Colors.white, fontSize: 10,
                        fontWeight: FontWeight.w700)),
              ),
            ]),
          ),

          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              // Customer
              Row(children: [
                const Icon(Icons.person_outline_rounded, size: 16, color: Colors.grey),
                const SizedBox(width: 8),
                Text(order.userName,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const Spacer(),
                Text('₹${order.totalAmount.toStringAsFixed(0)}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800, color: _kOrange)),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.location_on_outlined, size: 16, color: Colors.grey),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(order.address,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.access_time_rounded, size: 16, color: Colors.grey),
                const SizedBox(width: 8),
                Text(order.timeSlot,
                    style: const TextStyle(fontSize: 12, color: Colors.grey)),
                const Spacer(),
                // Payment badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(order.paymentMethod == 'Cash on Delivery' ? 'COD' : 'Online',
                      style: const TextStyle(
                          color: _kGreen, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              ]),
              const SizedBox(height: 12),
              // Action buttons
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) =>
                            OrderDetailScreen(order: order))),
                    icon: const Icon(Icons.info_outline_rounded, size: 16),
                    label: Text(AppStrings.of(context, 'details')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _kOrange,
                      side: const BorderSide(color: _kOrange),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final phone = order.userPhone.trim();
                      if (phone.isEmpty) {
                        messenger.showSnackBar(const SnackBar(
                            content: Text('Customer phone not available'),
                            behavior: SnackBarBehavior.floating));
                        return;
                      }
                      final uri = Uri.parse('tel:$phone');
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri);
                      } else {
                        messenger.showSnackBar(const SnackBar(
                            content: Text('No dialer app available'),
                            behavior: SnackBarBehavior.floating));
                      }
                    },
                    icon: const Icon(Icons.call_rounded, size: 16),
                    label: Text(AppStrings.of(context, 'call')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kGreen,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      elevation: 0,
                    ),
                  ),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ══════════════════════════════════════════════
//  AVAILABLE ORDERS TAB
// ══════════════════════════════════════════════
class _AvailableOrdersTab extends StatelessWidget {
  final bool isOnline;
  const _AvailableOrdersTab({required this.isOnline});

  @override
  Widget build(BuildContext context) {
    if (!isOnline) return _offlineState(context);
    return StreamBuilder<List<DeliveryOrder>>(
      stream: DeliveryService.getPendingOrders(),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: _kOrange));
        }
        if (snap.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Error loading orders: ${snap.error}',
                  style: const TextStyle(color: Colors.red, fontSize: 12)),
            ),
          );
        }
        final orders = snap.data ?? [];
        if (orders.isEmpty) {
          return _emptyState('No available orders',
              'New orders will appear here',
              Icons.notifications_none_rounded);
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: orders.length,
          itemBuilder: (_, i) => _AvailableOrderCard(
            // Keyed by order id so per-card local state ("_ignored",
            // "_accepting") stays attached to the right order when the
            // stream re-emits a reordered list.
            key: ValueKey(orders[i].id),
            order: orders[i],
            onTap: () => Navigator.push(ctx,
                MaterialPageRoute(builder: (_) =>
                    OrderDetailScreen(order: orders[i]))),
          ),
        );
      },
    );
  }
}

// ── Available Order Card with Ignore + Accept Confirm ──
class _AvailableOrderCard extends StatefulWidget {
  final DeliveryOrder order;
  final VoidCallback onTap;

  const _AvailableOrderCard({super.key, required this.order, required this.onTap});

  @override
  State<_AvailableOrderCard> createState() => _AvailableOrderCardState();
}

class _AvailableOrderCardState extends State<_AvailableOrderCard> {
  bool _ignored = false;
  bool _accepting = false;

  Future<void> _accept(BuildContext context) async {
    setState(() => _accepting = true);
    try {
      await DeliveryService.acceptOrder(widget.order.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(AppStrings.of(context, 'order_accepted')),
        backgroundColor: _kGreen,
        behavior: SnackBarBehavior.floating,
      ));
    } on OrderAlreadyTakenException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('😕 ${e.message}'),
        backgroundColor: _kRed, behavior: SnackBarBehavior.floating,
      ));
    } on MaxActiveOrdersException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.message),
        backgroundColor: _kRed, behavior: SnackBarBehavior.floating,
      ));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Something went wrong. Try again.'),
        backgroundColor: _kRed, behavior: SnackBarBehavior.floating,
      ));
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  void _showAcceptConfirm(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: _kOrangeLight, shape: BoxShape.circle),
            child: const Icon(Icons.warning_rounded, color: _kOrange, size: 36),
          ),
          const SizedBox(height: 16),
          Text(AppStrings.of(context, 'are_you_sure_accept'),
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(AppStrings.of(context, 'want_to_accept'),
              style: TextStyle(fontSize: 13, color: Colors.grey),
              textAlign: TextAlign.center),
        ]),
        actions: [
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  side: BorderSide(color: Colors.grey.shade300),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: Text(AppStrings.of(context, 'no'),
                    style: TextStyle(color: Colors.grey, fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  _accept(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kOrange, foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
                child: Text(AppStrings.of(context, 'yes'),
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    if (_ignored) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06),
              blurRadius: 10, offset: const Offset(0, 3))],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Header
            Row(children: [
              Expanded(child: Text(order.id,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800, color: _kOrange))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: _kGreenLight, borderRadius: BorderRadius.circular(20)),
                child: Text(
                    order.paymentMethod == 'Cash on Delivery' ? 'COD' : 'Online',
                    style: const TextStyle(color: _kGreen, fontSize: 11,
                        fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 10),

            // Restaurant row — always shows something, never blank
            Row(children: [
              const Icon(Icons.store_rounded, size: 14, color: _kOrange),
              const SizedBox(width: 6),
              Expanded(child: Text(
                  order.hotelName.trim().isNotEmpty ? order.hotelName : 'Restaurant (name unavailable)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                      color: order.hotelName.trim().isNotEmpty ? Colors.black87 : Colors.grey),
                  maxLines: 1, overflow: TextOverflow.ellipsis)),
            ]),
            Padding(
              padding: const EdgeInsets.only(left: 7),
              child: Column(children: [
                const SizedBox(height: 4),
                ...List.generate(3, (_) => Container(
                  width: 2, height: 4,
                  margin: const EdgeInsets.symmetric(vertical: 1),
                  color: _kOrange.withValues(alpha: 0.4),
                )),
                const SizedBox(height: 4),
              ]),
            ),
            // Customer row — name and address are independent; address alone
            // is never hidden just because the name happens to be missing.
            Row(children: [
              const Icon(Icons.person_pin_circle_rounded, size: 14, color: _kGreen),
              const SizedBox(width: 6),
              Expanded(child: Builder(builder: (_) {
                final parts = [
                  if (order.userName.trim().isNotEmpty) order.userName,
                  if (order.address.trim().isNotEmpty) order.address,
                ];
                return Text(
                  parts.isEmpty ? 'Address unavailable' : parts.join(' · '),
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                );
              })),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: () => MapUtils.openNavigation(
                  ScaffoldMessenger.of(context),
                  lat: order.deliveryLat,
                  lng: order.deliveryLng,
                  query: (order.deliveryLat == null || order.deliveryLng == null)
                      ? order.address
                      : null,
                  label: order.userName.isNotEmpty ? order.userName : 'Customer',
                ),
                icon: const Icon(Icons.map_rounded, size: 14),
                label: const Text('Map', style: TextStyle(fontSize: 11)),
                style: TextButton.styleFrom(
                  foregroundColor: _kOrange,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                ),
              ),
            ]),
            if (order.userPhone.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(children: [
                const SizedBox(width: 20),
                const Icon(Icons.call_rounded, size: 13, color: Colors.grey),
                const SizedBox(width: 6),
                Text(order.userPhone, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ]),
            ],

            // Item summary — "2 items · dosa, idly" so the partner knows
            // what they're picking up without opening the order.
            if (order.items.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8F8F8),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(children: [
                  const Icon(Icons.shopping_bag_rounded, size: 14, color: Colors.grey),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${order.items.length} item${order.items.length > 1 ? 's' : ''} · '
                          '${order.items.map((i) => '${i['name'] ?? ''}${(i['quantity'] ?? 1) > 1 ? ' x${i['quantity']}' : ''}').join(', ')}',
                      style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white70 : Colors.grey.shade700),
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ]),
              ),
            ],

            const SizedBox(height: 10),

            // Amount + Time
            Row(children: [
              const Icon(Icons.access_time_rounded, size: 14, color: Colors.grey),
              const SizedBox(width: 6),
              Text(order.timeSlot,
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const Spacer(),
              Text('₹${order.totalAmount.toStringAsFixed(0)}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1A1A1A))),
            ]),
            const SizedBox(height: 12),

            // Ignore + Accept buttons
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _accepting ? null : () => setState(() => _ignored = true),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  child: Text(AppStrings.of(context, 'ignore'),
                      style: TextStyle(
                          color: Colors.grey, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _accepting ? null : () => _showAcceptConfirm(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kOrange, foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                  ),
                  child: _accepting
                      ? const SizedBox(
                      width: 18, height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                      : Text(AppStrings.of(context, 'accept'),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

Widget _offlineState(BuildContext context) => Center(
  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
    Container(padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.grey.shade100, shape: BoxShape.circle),
        child: Icon(Icons.wifi_off_rounded, size: 48, color: Colors.grey.shade400)),
    const SizedBox(height: 16),
    Text(AppStrings.of(context, 'youre_offline'),
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
    const SizedBox(height: 8),
    Text(AppStrings.of(context, 'toggle_online_to_receive'),
        style: const TextStyle(fontSize: 13, color: Colors.grey)),
  ]),
);

Widget _emptyState(String title, String sub, IconData icon) => Center(
  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
    Container(padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: _kOrangeLight, shape: BoxShape.circle),
        child: Icon(icon, size: 48, color: _kOrange)),
    const SizedBox(height: 16),
    Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
    const SizedBox(height: 6),
    Text(sub, style: const TextStyle(fontSize: 13, color: Colors.grey)),
  ]),
);