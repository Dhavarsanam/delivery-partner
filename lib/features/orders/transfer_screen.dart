import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/transfer_request_model.dart';
import '../../core/models/partner_model.dart';
import '../../core/services/transfer_service.dart';
import '../../core/localization/app_strings.dart';

const _kOrange      = Color(0xFFFF6B2C);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kGreen       = Color(0xFF27AE60);
const _kGreenLight  = Color(0xFFE8F5E9);
const _kRed         = Color(0xFFE74C3C);
const _kRedLight    = Color(0xFFFCEBEB);
const _kBlue        = Color(0xFF1565C0);
const _kBlueLight   = Color(0xFFE8F0FE);

class TransferScreen extends StatefulWidget {
  const TransferScreen({super.key});
  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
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
        title: Text(AppStrings.of(context, 'transfers'),
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          tabs: [
            Tab(text: AppStrings.of(context, 'tab_incoming')),
            Tab(text: AppStrings.of(context, 'tab_sent')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          _IncomingTab(),
          _SentTab(),
        ],
      ),
    );
  }
}

// ── Incoming Requests Tab ──
class _IncomingTab extends StatelessWidget {
  const _IncomingTab();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return StreamBuilder<List<TransferRequest>>(
      stream: TransferService.getIncomingRequests(),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: _kOrange));
        }
        final requests = snap.data ?? [];
        if (requests.isEmpty) {
          return _emptyState(
            'No Incoming Requests',
            'Transfer requests from other partners will appear here',
            Icons.inbox_rounded,
            isDark,
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: requests.length,
          itemBuilder: (_, i) => _IncomingCard(request: requests[i]),
        );
      },
    );
  }
}

// ── Sent Requests Tab ──
class _SentTab extends StatelessWidget {
  const _SentTab();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return StreamBuilder<List<TransferRequest>>(
      stream: TransferService.getSentRequests(),
      builder: (ctx, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: _kOrange));
        }
        final requests = snap.data ?? [];
        if (requests.isEmpty) {
          return _emptyState(
            'No Sent Requests',
            'Requests you send to other partners appear here',
            Icons.send_rounded,
            isDark,
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: requests.length,
          itemBuilder: (_, i) => _SentCard(request: requests[i]),
        );
      },
    );
  }
}

// ── Incoming Request Card ──
class _IncomingCard extends StatefulWidget {
  final TransferRequest request;
  const _IncomingCard({required this.request});
  @override
  State<_IncomingCard> createState() => _IncomingCardState();
}

class _IncomingCardState extends State<_IncomingCard> {
  bool _loading = false;

  Future<void> _accept() async {
    if (_loading) return;
    final r = widget.request;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(r.type == 'order' ? 'Accept this order?' : 'Accept this week?',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        content: Text(
          r.type == 'order'
              ? '${r.customerName} • ${r.timeSlot}\nRs.${r.amount.toStringAsFixed(0)} — this order moves to you now.'
              : '${r.customerName} • ${r.mealType}\n${r.weekStart} → ${r.weekEnd} — this week moves to you now.',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: _kGreen, foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Accept'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _loading = true);
    try {
      await TransferService.acceptTransfer(widget.request);
      if (mounted) {
        _showSnack(
            widget.request.type == 'order'
                ? 'Order transferred to you'
                : 'Week transferred to you',
            color: _kGreen);
      }
    } catch (e) {
      if (mounted) {
        _showSnack(e is TransferException ? e.message : 'Could not accept: $e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showRejectDialog() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(AppStrings.of(context, 'reject_transfer'),
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            hintText: AppStrings.of(context, 'reason_for_rejection'),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _kOrange, width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          maxLines: 2,
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _kRed, foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              Navigator.pop(context);
              setState(() => _loading = true);
              try {
                await TransferService.rejectTransfer(
                    widget.request, ctrl.text.trim().isEmpty ? 'No reason given' : ctrl.text.trim());
                if (mounted) _showSnack('Transfer rejected');
              } catch (e) {
                if (mounted) _showSnack('Error: $e');
              } finally {
                if (mounted) setState(() => _loading = false);
              }
            },
            child: Text(AppStrings.of(context, 'reject')),
          ),
        ],
      ),
    );
  }

  void _showSnack(String msg, {Color color = _kOrange}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg), backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final isOrder = r.type == 'order';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kOrange.withValues(alpha: 0.3), width: 1),
        boxShadow: [BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
            blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Column(children: [
        // Header
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _kOrangeLight,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: _kOrange, borderRadius: BorderRadius.circular(10)),
              child: Icon(
                isOrder ? Icons.receipt_long_rounded : Icons.calendar_month_rounded,
                color: Colors.white, size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  isOrder ? 'Order Transfer Request' : 'Weekly Transfer Request',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : const Color(0xFF1A1A1A)),
                ),
                Text('${AppStrings.of(context, 'from_label')}: ${r.fromPartnerName}',
                    style: const TextStyle(fontSize: 12, color: _kOrange)),
              ]),
            ),
            Text(
              DateFormat('dd MMM, hh:mm a').format(r.createdAt),
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ]),
        ),

        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

            // Details
            _infoRow(Icons.person_outline_rounded, 'Customer', r.customerName, isDark),
            _infoRow(Icons.location_on_outlined, 'Address', r.customerAddress, isDark),
            _infoRow(Icons.access_time_rounded, 'Time', r.timeSlot, isDark),

            if (isOrder)
              _infoRow(Icons.currency_rupee_rounded, 'Amount', 'Rs.${r.amount.toStringAsFixed(0)}', isDark),

            if (!isOrder) ...[
              _infoRow(Icons.restaurant_menu_rounded, 'Meal', r.mealType, isDark),
              _infoRow(Icons.date_range_rounded, 'Week', '${r.weekStart} → ${r.weekEnd}', isDark),
            ],

            const SizedBox(height: 8),

            // Reason
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _kBlueLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.info_outline_rounded, color: _kBlue, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('${AppStrings.of(context, 'reason_label')}: ${r.reason}',
                      style: const TextStyle(fontSize: 12, color: _kBlue, height: 1.4)),
                ),
              ]),
            ),
            const SizedBox(height: 12),

            // Buttons
            if (_loading)
              const Center(child: CircularProgressIndicator(color: _kOrange))
            else
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _showRejectDialog,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: const BorderSide(color: _kRed, width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(AppStrings.of(context, 'reject'),
                        style: TextStyle(color: _kRed, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _accept,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kGreen, foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 0,
                    ),
                    child: Text(AppStrings.of(context, 'accept'),
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ]),
          ]),
        ),
      ]),
    );
  }

  Widget _infoRow(IconData icon, String label, String value, [bool isDark = false]) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Icon(icon, size: 14, color: isDark ? Colors.white54 : Colors.grey),
      const SizedBox(width: 6),
      Text('$label: ', style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.grey)),
      Expanded(child: Text(value,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black87),
          overflow: TextOverflow.ellipsis)),
    ]),
  );
}

// ── Sent Request Card ──
class _SentCard extends StatefulWidget {
  final TransferRequest request;
  const _SentCard({required this.request});
  @override
  State<_SentCard> createState() => _SentCardState();
}

class _SentCardState extends State<_SentCard> {
  bool _cancelling = false;

  Future<void> _cancel() async {
    setState(() => _cancelling = true);
    try {
      await TransferService.cancelRequest(widget.request);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Request cancelled'),
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Could not cancel: $e'),
          behavior: SnackBarBehavior.floating,
        ));
      }
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color statusColor;
    Color statusBg;
    String statusLabel;
    IconData statusIcon;

    switch (r.status) {
      case 'accepted':
        statusColor = _kGreen; statusBg = _kGreenLight;
        statusLabel = AppStrings.of(context, 'status_accepted'); statusIcon = Icons.check_circle_rounded;
        break;
      case 'rejected':
        statusColor = _kRed; statusBg = _kRedLight;
        statusLabel = AppStrings.of(context, 'status_rejected'); statusIcon = Icons.cancel_rounded;
        break;
      default:
        statusColor = _kOrange; statusBg = _kOrangeLight;
        statusLabel = AppStrings.of(context, 'status_pending'); statusIcon = Icons.access_time_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
            blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(r.type == 'order'
              ? Icons.receipt_long_rounded
              : Icons.calendar_month_rounded,
              color: _kOrange, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              r.type == 'order' ? 'Order Transfer' : 'Weekly Transfer',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF1A1A1A)),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
                color: statusBg, borderRadius: BorderRadius.circular(8)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(statusIcon, size: 12, color: statusColor),
              const SizedBox(width: 4),
              Text(statusLabel,
                  style: TextStyle(fontSize: 11, color: statusColor,
                      fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
        const SizedBox(height: 8),
        Text('${AppStrings.of(context, 'to_label')}: ${r.toPartnerName}',
            style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.grey)),
        Text('${AppStrings.of(context, 'customer_label')}: ${r.customerName}',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.black87)),
        const SizedBox(height: 4),
        Text(DateFormat('dd MMM yyyy, hh:mm a').format(r.createdAt),
            style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.grey)),
        if (r.status == 'pending') ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: _cancelling
                ? const SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(color: _kRed, strokeWidth: 2))
                : OutlinedButton.icon(
                    onPressed: _cancel,
                    icon: const Icon(Icons.close_rounded, size: 15, color: _kRed),
                    label: const Text('Cancel request',
                        style: TextStyle(color: _kRed, fontSize: 12, fontWeight: FontWeight.w700)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: _kRed),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
          ),
        ],
      ]),
    );
  }
}

// ══════════════════════════════════════════════
//  Transfer Request Dialog (reusable)
// ══════════════════════════════════════════════
class TransferRequestDialog {
  static const _transferReasons = [
    'Personal emergency',
    'Vehicle breakdown',
    'Area not serviceable',
    'Too many orders',
    'Health issue',
    'Other',
  ];

  static Future<void> show({
    required BuildContext context,
    required String type, // 'order' | 'weekly'
    required String fromPartnerName,
    required Function(PartnerModel partner, String reason) onSend,
  }) async {
    // Load online partners
    List<PartnerModel> partners = [];
    try {
      partners = await TransferService.getOnlinePartners();
    } catch (_) {}

    if (!context.mounted) return;

    if (partners.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(AppStrings.of(context, 'no_partners_online')),
        backgroundColor: _kOrange, behavior: SnackBarBehavior.floating,
      ));
      return;
    }

    PartnerModel? selectedPartner;
    String? selectedReason;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(children: [
            const Icon(Icons.swap_horiz_rounded, color: _kOrange, size: 22),
            const SizedBox(width: 8),
            Text(AppStrings.of(context, 'request_transfer'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ]),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Partner select
                Text(AppStrings.of(context, 'select_partner'),
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                ...partners.map((p) => RadioListTile<PartnerModel>(
                  value: p, groupValue: selectedPartner,
                  onChanged: (v) => set(() => selectedPartner = v),
                  title: Text(p.name,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: Row(children: [
                    Text(p.area, style: const TextStyle(fontSize: 11)),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                          color: _kGreenLight, borderRadius: BorderRadius.circular(4)),
                      child: Text(AppStrings.of(context, 'online'),
                          style: TextStyle(color: _kGreen, fontSize: 10, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                  activeColor: _kOrange,
                  contentPadding: EdgeInsets.zero, dense: true,
                )),
                const Divider(height: 20),
                // Reason select
                Text(AppStrings.of(context, 'reason_colon'),
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                ..._transferReasons.map((r) => RadioListTile<String>(
                  value: r, groupValue: selectedReason,
                  onChanged: (v) => set(() => selectedReason = v),
                  title: Text(r, style: const TextStyle(fontSize: 13)),
                  activeColor: _kOrange,
                  contentPadding: EdgeInsets.zero, dense: true,
                )),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _kOrange, foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: (selectedPartner == null || selectedReason == null)
                  ? null
                  : () {
                Navigator.pop(ctx);
                onSend(selectedPartner!, selectedReason!);
              },
              child: Text(AppStrings.of(context, 'send_request')),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _emptyState(String title, String sub, IconData icon, [bool isDark = false]) => Center(
  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
    Container(padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: _kOrangeLight, shape: BoxShape.circle),
        child: Icon(icon, size: 48, color: _kOrange)),
    const SizedBox(height: 16),
    Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700,
        color: isDark ? Colors.white : const Color(0xFF1A1A1A))),
    const SizedBox(height: 6),
    Text(sub, style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.grey), textAlign: TextAlign.center),
  ]),
);