import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:url_launcher/url_launcher.dart';
import '../../core/models/weekly_assignment_model.dart' show WeeklyAssignment, DailyDelivery;
import '../../core/services/weekly_assignment_service.dart' show WeeklyAssignmentService;
import '../../core/services/collection_service.dart';
import '../../core/services/transfer_service.dart';
import '../../core/utils/map_utils.dart';
import 'transfer_screen.dart' show TransferRequestDialog;
import '../../core/localization/app_strings.dart';

const _kOrange      = Color(0xFFFF6B2C);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kGreen       = Color(0xFF27AE60);
const _kGreenLight  = Color(0xFFE8F5E9);
const _kRed         = Color(0xFFE74C3C);
const _kRedLight    = Color(0xFFFCEBEB);
const _kGrey        = Color(0xFF9E9E9E);
const _kPurple      = Color(0xFF8E44AD);
const _kPurpleLight = Color(0xFFF5EEF8);

class WeeklyAssignmentsScreen extends StatelessWidget {
  const WeeklyAssignmentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(children: [
        Container(
          color: _kOrange,
          child: TabBar(
            indicatorColor: Colors.white,
            indicatorWeight: 3,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white60,
            labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            tabs: [
              Tab(icon: const Icon(Icons.calendar_view_week_rounded, size: 16), text: AppStrings.of(context, 'weekly')),
              Tab(icon: const Icon(Icons.calendar_month_rounded, size: 16), text: AppStrings.of(context, 'monthly')),
            ],
          ),
        ),
        const Expanded(
          child: TabBarView(children: [
            _AssignmentsList(planType: 'Weekly'),
            _AssignmentsList(planType: 'Monthly'),
          ]),
        ),
      ]),
    );
  }
}

// ── Assignments List by planType ──
class _AssignmentsList extends StatelessWidget {
  final String planType;
  const _AssignmentsList({required this.planType});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return StreamBuilder<List<WeeklyAssignment>>(
      stream: WeeklyAssignmentService.getMyAssignments(),
      builder: (ctx, snap) {
        if (snap.hasError) {
          final isPermissionDenied = snap.error.toString().contains('permission-denied');
          return Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                  isPermissionDenied
                      ? "You don't have permission to view assignments."
                      : 'Unable to load assignments. Please try again.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade500))));
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: _kOrange));
        }
        final all = snap.data ?? [];
        final assignments = all.where((a) => a.planType == planType).toList();
        if (assignments.isEmpty) {
          return Center(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: _kOrangeLight, shape: BoxShape.circle),
                child: Icon(
                  planType == 'Weekly' ? Icons.calendar_view_week_rounded : Icons.calendar_month_rounded,
                  size: 48, color: _kOrange,
                ),
              ),
              const SizedBox(height: 16),
              Text(AppStrings.of(context, 'no_assignments').replaceAll('{type}', AppStrings.of(context, planType.toLowerCase())),
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF1A1A1A))),
              const SizedBox(height: 6),
              Text(AppStrings.of(context, 'admin_will_assign').replaceAll('{type}', AppStrings.of(context, planType.toLowerCase())),
                  style: TextStyle(fontSize: 13, color: isDark ? Colors.white70 : Colors.grey)),
            ]),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          physics: const BouncingScrollPhysics(),
          itemCount: assignments.length,
          itemBuilder: (_, i) {
            final a = assignments[i];
            // An assignment nobody has claimed yet — tapping it offers to
            // accept rather than opening the day-by-day screen.
            final isPending = a.isUnclaimed;
            return _AssignmentCard(
              assignment: a,
              isPending: isPending,
              onTap: () {
                if (isPending) {
                  _confirmAccept(ctx, a);
                } else {
                  Navigator.push(ctx, MaterialPageRoute(
                    builder: (_) => WeeklyDetailScreen(assignment: a),
                  ));
                }
              },
            );
          },
        );
      },
    );
  }
}

// ✅ NEW — confirms and claims an unassigned subscription assignment.
void _confirmAccept(BuildContext context, WeeklyAssignment a) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Accept Assignment?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      content: Text(
          'Accept ${[a.planTitle, if (a.mealType.isNotEmpty) '(${a.mealType})'].join(' ')}'
              '${a.customerName.isNotEmpty ? ' for ${a.customerName}' : ''}?',
          style: const TextStyle(fontSize: 13)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: _kOrange, foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
          onPressed: () async {
            Navigator.pop(ctx);
            try {
              await WeeklyAssignmentService.acceptAssignment(a.id);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Assignment accepted!'),
                  backgroundColor: _kGreen,
                  behavior: SnackBarBehavior.floating,
                ));
              }
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('Error: $e'),
                  backgroundColor: Colors.red,
                  behavior: SnackBarBehavior.floating,
                ));
              }
            }
          },
          child: const Text('Accept'),
        ),
      ],
    ),
  );
}

// ── Assignment Card ──
class _AssignmentCard extends StatelessWidget {
  final WeeklyAssignment assignment;
  final VoidCallback onTap;
  final bool isPending; // ✅ NEW
  const _AssignmentCard({required this.assignment, required this.onTap, this.isPending = false});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final a = assignment;

    // ✅ NEW — a simplified "new assignment available" card for anything
    // still unclaimed. The full progress/today-status UI below assumes a
    // partner is actively working the assignment, which isn't true yet.
    if (isPending) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _kOrange, width: 1.5),
            boxShadow: [BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
                blurRadius: 10, offset: const Offset(0, 3))],
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: _kOrange, borderRadius: BorderRadius.circular(10)),
                child: Text(_mealEmoji(a.mealType), style: const TextStyle(fontSize: 20)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.planTitle,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : const Color(0xFF1A1A1A))),
                  Text('${a.mealType} • ${a.customerName}',
                      style: const TextStyle(fontSize: 12, color: _kOrange)),
                  const SizedBox(height: 4),
                  const Text('New assignment — tap to accept',
                      style: TextStyle(fontSize: 11, color: _kOrange, fontWeight: FontWeight.w700)),
                ]),
              ),
              const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: _kOrange),
            ]),
          ),
        ),
      );
    }
    final today = a.todayDelivery;
    final todayDone   = today?.status == 'delivered';
    final todayMissed = today?.status == 'missed';
    final allDone = a.deliveredCount == a.totalDays && a.totalDays > 0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
              blurRadius: 10, offset: const Offset(0, 3))],
        ),
        child: Column(children: [
          // Header
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: allDone ? _kGreenLight : _kOrangeLight,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: allDone ? _kGreen : _kOrange,
                    borderRadius: BorderRadius.circular(10)),
                child: Text(_mealEmoji(a.mealType), style: const TextStyle(fontSize: 20)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.planTitle,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : const Color(0xFF1A1A1A))),
                  Text('${a.mealType} • ${a.timeSlot}',
                      style: TextStyle(fontSize: 12, color: allDone ? _kGreen : _kOrange)),
                ]),
              ),
              // Progress
              Column(children: [
                Text('${a.deliveredCount}/${a.totalDays}',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800,
                        color: allDone ? _kGreen : _kOrange)),
                Text('done', style: TextStyle(fontSize: 11, color: allDone ? _kGreen : _kOrange)),
              ]),
            ]),
          ),

          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              Row(children: [
                const Icon(Icons.person_outline_rounded, size: 14, color: Colors.grey),
                const SizedBox(width: 6),
                Text(a.customerName,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const Spacer(),
                Text('${a.weekStart} → ${a.weekEnd}',
                    style: const TextStyle(fontSize: 11, color: Colors.grey)),
              ]),
              const SizedBox(height: 8),

              // Progress bar
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: a.totalDays > 0 ? a.deliveredCount / a.totalDays : 0,
                  backgroundColor: _kOrange.withValues(alpha: 0.15),
                  valueColor: AlwaysStoppedAnimation(allDone ? _kGreen : _kOrange),
                  minHeight: 6,
                ),
              ),
              const SizedBox(height: 10),

              // All done — show collection badge or today status
              if (allDone)
                FutureBuilder<bool>(
                  future: CollectionService.isAlreadyCollected(a.id),
                  builder: (ctx, snap) {
                    final collected = snap.data ?? false;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: collected ? _kGreenLight : _kPurpleLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(children: [
                        Icon(
                          collected ? Icons.check_circle_rounded : Icons.payments_rounded,
                          size: 16,
                          color: collected ? _kGreen : _kPurple,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          collected ? 'Payment Collected ✓' : 'All deliveries done! Tap to collect payment',
                          style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600,
                            color: collected ? _kGreen : _kPurple,
                          ),
                        ),
                        const Spacer(),
                        const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: Colors.grey),
                      ]),
                    );
                  },
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: todayDone ? _kGreenLight
                        : todayMissed ? _kRedLight
                        : today != null ? _kOrangeLight
                        : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(children: [
                    Icon(
                      todayDone ? Icons.check_circle_rounded
                          : todayMissed ? Icons.cancel_rounded
                          : today != null ? Icons.delivery_dining_rounded
                          : Icons.event_busy_rounded,
                      size: 16,
                      color: todayDone ? _kGreen
                          : todayMissed ? _kRed
                          : today != null ? _kOrange
                          : _kGrey,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      todayDone ? "Today's delivery done!"
                          : todayMissed ? "Today marked as missed"
                          : today != null ? "Today's delivery pending"
                          : "No delivery today (Sunday)",
                      style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600,
                        color: todayDone ? _kGreen
                            : todayMissed ? _kRed
                            : today != null ? _kOrange
                            : _kGrey,
                      ),
                    ),
                    const Spacer(),
                    const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: Colors.grey),
                  ]),
                ),
            ]),
          ),
        ]),
      ),
    );
  }

  String _mealEmoji(String meal) {
    switch (meal.toLowerCase()) {
      case 'breakfast': return '🌅';
      case 'lunch':     return '☀️';
      case 'dinner':    return '🌙';
      default:          return '🍽️';
    }
  }
}

// ══════════════════════════════════════════════
//  Weekly Detail Screen
// ══════════════════════════════════════════════
class WeeklyDetailScreen extends StatefulWidget {
  final WeeklyAssignment assignment;
  const WeeklyDetailScreen({super.key, required this.assignment});
  @override
  State<WeeklyDetailScreen> createState() => _WeeklyDetailScreenState();
}

class _WeeklyDetailScreenState extends State<WeeklyDetailScreen> {
  bool _updating = false;
  bool _paymentCollected = false;
  // Live copy — refreshed from Firestore after each delivered/missed action
  // so the day-by-day list and progress bar update without leaving the screen.
  late WeeklyAssignment _a = widget.assignment;

  Future<void> _refresh() async {
    final fresh = await WeeklyAssignmentService.getAssignmentById(_a.id);
    if (fresh != null && mounted) setState(() => _a = fresh);
  }

  // ✅ NEW — launches the phone dialer for the customer's number.
  Future<void> _call(String phone) async {
    if (phone.trim().isEmpty) {
      _showSnack('Customer phone number not available for this subscription');
      return;
    }
    final uri = Uri.parse('tel:${phone.trim()}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      _showSnack('No dialer app available');
    }
  }

  Future<void> _directions() async {
    await MapUtils.openNavigation(
      ScaffoldMessenger.of(context),
      lat: _a.customerLat, lng: _a.customerLng,
      query: _a.hasLocation ? null : _a.customerAddress,
      label: _a.customerName.isNotEmpty ? _a.customerName : 'Customer',
    );
  }

  static const _missedReasons = [
    'Customer not available',
    'Wrong address',
    'Vehicle breakdown',
    'Area flooded / inaccessible',
    'Other',
  ];

  String get _todayStr {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    _checkPayment();
  }

  Future<void> _checkPayment() async {
    final collected = await CollectionService.isAlreadyCollected(_a.id);
    if (mounted) setState(() => _paymentCollected = collected);
  }

  Future<void> _markDelivered(DailyDelivery delivery) async {
    setState(() => _updating = true);
    try {
      await WeeklyAssignmentService.markDelivered(_a, delivery.date);
      await _refresh();
      if (mounted) _showSnack('Delivered! ₹30 earned', color: _kGreen);
    } catch (e) {
      if (mounted) _showSnack('Error: $e');
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  void _showMissedDialog(DailyDelivery delivery) {
    String? reason;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(children: [
            const Icon(Icons.warning_rounded, color: _kRed, size: 22),
            const SizedBox(width: 8),
            Text(AppStrings.of(context, 'mark_as_missed'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ]),
          content: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Reason:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.grey)),
              const SizedBox(height: 8),
              ..._missedReasons.map((r) => RadioListTile<String>(
                value: r, groupValue: reason,
                onChanged: (v) => set(() => reason = v),
                title: Text(r, style: const TextStyle(fontSize: 13)),
                activeColor: _kOrange,
                contentPadding: EdgeInsets.zero, dense: true,
              )),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _kRed, foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
              onPressed: reason == null ? null : () async {
                Navigator.pop(ctx);
                setState(() => _updating = true);
                try {
                  await WeeklyAssignmentService.markMissed(_a, delivery.date, reason!);
                  await _refresh();
                  if (mounted) _showSnack('Marked as missed');
                } catch (e) {
                  if (mounted) _showSnack('Error: $e');
                } finally {
                  if (mounted) setState(() => _updating = false);
                }
              },
              child: Text(AppStrings.of(context, 'confirm')),
            ),
          ],
        ),
      ),
    );
  }

  // ── COLLECT PAYMENT DIALOG ──
  void _showCollectPaymentDialog() {
    final a = _a;

    // Determine plan type and amount from planTitle
    // Weekly: 6 days, Monthly: ~26 days
    // Amount stored in assignment — use weeklyPrice if available
    // Default: Weekly=400, Monthly=1600 (can be customized)
    String selectedPlanType = 'Weekly';
    double selectedAmount   = 400;

    // Common weekly amounts based on plan
    final weeklyAmounts = {
      'Basic Breakfast': 400.0,
      'Healthy Start': 650.0,
      'Basic Meals': 700.0,
      'Royal Thali': 900.0,
      'Light Dinner': 800.0,
      'Premium Dinner': 1000.0,
    };
    final monthlyAmounts = {
      'Basic Breakfast': 1400.0,
      'Healthy Start': 2300.0,
      'Basic Meals': 2500.0,
      'Royal Thali': 3200.0,
      'Light Dinner': 2800.0,
      'Premium Dinner': 3600.0,
    };

    selectedAmount = weeklyAmounts[a.planTitle] ?? 400;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          contentPadding: EdgeInsets.zero,
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            // Header
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: _kPurpleLight,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: _kPurple, shape: BoxShape.circle),
                  child: const Icon(Icons.payments_rounded, color: Colors.white, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Collect Payment', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    Text(a.customerName, style: const TextStyle(fontSize: 13, color: Colors.grey)),
                  ]),
                ),
              ]),
            ),

            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Plan info
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(children: [
                    _infoRow('Plan', a.planTitle),
                    const SizedBox(height: 6),
                    _infoRow('Meal', a.mealType),
                    const SizedBox(height: 6),
                    _infoRow('Week', '${a.weekStart} → ${a.weekEnd}'),
                    const SizedBox(height: 6),
                    _infoRow('Delivered', '${a.deliveredCount}/${a.totalDays} days'),
                  ]),
                ),

                const SizedBox(height: 16),

                // Plan type selector
                const Text('Plan Type:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.grey)),
                const SizedBox(height: 8),
                Row(children: [
                  _planTypeChip('Weekly', selectedPlanType, weeklyAmounts[a.planTitle] ?? 400, (t, amt) {
                    set(() { selectedPlanType = t; selectedAmount = amt; });
                  }),
                  const SizedBox(width: 10),
                  _planTypeChip('Monthly', selectedPlanType, monthlyAmounts[a.planTitle] ?? 1400, (t, amt) {
                    set(() { selectedPlanType = t; selectedAmount = amt; });
                  }),
                ]),

                const SizedBox(height: 16),

                // Amount display
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _kPurpleLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _kPurple.withValues(alpha: 0.3)),
                  ),
                  child: Column(children: [
                    const Text('Amount to Collect', style: TextStyle(color: Colors.grey, fontSize: 12)),
                    const SizedBox(height: 4),
                    Text('₹${selectedAmount.toStringAsFixed(0)}',
                        style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: _kPurple)),
                    Text('$selectedPlanType • ${a.planTitle}',
                        style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  ]),
                ),

                const SizedBox(height: 10),

                // Cash collection note
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(children: [
                    Icon(Icons.info_outline_rounded, size: 14, color: Color(0xFFE65100)),
                    SizedBox(width: 8),
                    Expanded(child: Text(
                      'Collect cash from customer and mark as collected.',
                      style: TextStyle(fontSize: 11, color: Color(0xFFE65100)),
                    )),
                  ]),
                ),
              ]),
            ),
          ]),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                setState(() => _updating = true);
                try {
                  await CollectionService.recordCollection(
                    assignment: _a,
                    planType: selectedPlanType,
                    amount: selectedAmount,
                  );
                  if (mounted) {
                    setState(() { _paymentCollected = true; _updating = false; });
                    _showSnack('₹${selectedAmount.toStringAsFixed(0)} collected successfully!', color: _kGreen);
                  }
                } catch (e) {
                  if (mounted) {
                    setState(() => _updating = false);
                    // If it was already collected, reflect that in the UI.
                    if (e is CollectionException &&
                        e.message.contains('already collected')) {
                      setState(() => _paymentCollected = true);
                    }
                    _showSnack(e is CollectionException ? e.message : 'Error: $e');
                  }
                }
              },
              icon: const Icon(Icons.check_rounded, color: Colors.white, size: 18),
              label: const Text('Mark as Collected', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              style: ElevatedButton.styleFrom(
                backgroundColor: _kPurple,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _planTypeChip(String type, String selected, double amount, Function(String, double) onTap) {
    final isSelected = type == selected;
    return Expanded(
      child: GestureDetector(
        onTap: () => onTap(type, amount),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? _kPurple : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: isSelected ? _kPurple : Colors.grey.shade300),
          ),
          child: Column(children: [
            Text(type, style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : Colors.grey.shade700)),
            Text('₹${amount.toStringAsFixed(0)}', style: TextStyle(
                fontSize: 12, color: isSelected ? Colors.white70 : Colors.grey)),
          ]),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) => Row(children: [
    Text('$label:', style: const TextStyle(fontSize: 12, color: Colors.grey)),
    const SizedBox(width: 8),
    Expanded(child: Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        textAlign: TextAlign.end)),
  ]);

  // Sends a transfer request the other partner must accept (the week
  // only moves once they do).
  Future<void> _showTransferDialog() async {
    final myName = _a.partnerName.isEmpty ? 'A partner' : _a.partnerName;
    await TransferRequestDialog.show(
      context: context,
      type: 'weekly',
      fromPartnerName: myName,
      onSend: (partner, reason) async {
        setState(() => _updating = true);
        try {
          await TransferService.requestWeeklyTransfer(
            assignment: _a,
            toPartner: partner,
            reason: reason,
            fromPartnerName: myName,
          );
          if (mounted) {
            _showSnack('Transfer request sent to ${partner.name}. '
                'The week moves to them only when they accept.', color: _kGreen);
          }
        } catch (e) {
          if (mounted) {
            _showSnack(e is TransferException
                ? e.message
                : 'Could not send request: $e');
          }
        } finally {
          if (mounted) setState(() => _updating = false);
        }
      },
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
    final a = _a;
    final allDone = a.deliveredCount == a.totalDays && a.totalDays > 0;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: _kOrange,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text('${a.mealType} Week',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        actions: [
          TextButton.icon(
            onPressed: _showTransferDialog,
            icon: const Icon(Icons.swap_horiz_rounded, color: Colors.white, size: 18),
            label: const Text('Transfer', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      // ── COLLECT PAYMENT FAB ── (hidden while a write is in flight so it
      // can't be tapped again to record a second collection)
      floatingActionButton: allDone && !_paymentCollected && !_updating
          ? FloatingActionButton.extended(
        onPressed: _showCollectPaymentDialog,
        backgroundColor: _kPurple,
        icon: const Icon(Icons.payments_rounded, color: Colors.white),
        label: Text(AppStrings.of(context, 'collect_payment'),
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      )
          : null,
      body: _updating
          ? const Center(child: CircularProgressIndicator(color: _kOrange))
          : SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(children: [

          // ── Summary card ──
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                  blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Column(children: [
              Row(children: [
                const Icon(Icons.person_rounded, color: _kOrange, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(
                    a.customerName.isNotEmpty ? a.customerName : 'Customer',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF1A1A1A)))),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.call_rounded, size: 14, color: _kGreen),
                const SizedBox(width: 6),
                Expanded(child: Text(
                    a.customerPhone.isNotEmpty
                        ? a.customerPhone
                        : 'Phone not provided',
                    style: TextStyle(
                        fontSize: 12,
                        color: a.customerPhone.isNotEmpty
                            ? (isDark ? Colors.white70 : Colors.black87)
                            : Colors.grey))),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.location_on_outlined, size: 14, color: Colors.grey),
                const SizedBox(width: 6),
                Expanded(child: Text(
                    a.customerAddress.isNotEmpty
                        ? a.customerAddress
                        : 'Address not provided — call the customer to confirm',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                    maxLines: 3, overflow: TextOverflow.ellipsis)),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: OutlinedButton.icon(
                  onPressed: () => _call(a.customerPhone),
                  icon: const Icon(Icons.call_rounded, size: 16, color: _kGreen),
                  label: const Text('Call', style: TextStyle(color: _kGreen, fontWeight: FontWeight.w700)),
                  style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: _kGreen),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                )),
                const SizedBox(width: 10),
                Expanded(child: OutlinedButton.icon(
                  onPressed: (a.hasLocation || a.customerAddress.isNotEmpty)
                      ? _directions : null,
                  icon: const Icon(Icons.directions_rounded, size: 16, color: _kOrange),
                  label: const Text('Directions', style: TextStyle(color: _kOrange, fontWeight: FontWeight.w700)),
                  style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: _kOrange),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                )),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                const Icon(Icons.access_time_rounded, size: 14, color: Colors.grey),
                const SizedBox(width: 6),
                Text(a.timeSlot, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: allDone ? _kGreenLight : _kOrangeLight,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('${a.deliveredCount}/${a.totalDays} ${AppStrings.of(context, 'delivered_label')}',
                      style: TextStyle(
                          color: allDone ? _kGreen : _kOrange,
                          fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              ]),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: a.totalDays > 0 ? a.deliveredCount / a.totalDays : 0,
                  backgroundColor: _kOrange.withValues(alpha: 0.15),
                  valueColor: AlwaysStoppedAnimation(allDone ? _kGreen : _kOrange),
                  minHeight: 8,
                ),
              ),

              // Payment collected badge
              if (_paymentCollected) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _kGreenLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(children: [
                    const Icon(Icons.check_circle_rounded, size: 16, color: _kGreen),
                    const SizedBox(width: 8),
                    Text(AppStrings.of(context, 'payment_collected'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _kGreen)),
                  ]),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 16),

          // ── Assigned Food & Order Details ──
          _AssignmentDetailsCard(a: a, isDark: isDark),
          const SizedBox(height: 16),

          // ── Daily list ──
          Align(
            alignment: Alignment.centerLeft,
            child: Text(AppStrings.of(context, 'daily_deliveries'),
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : const Color(0xFF1A1A1A))),
          ),
          const SizedBox(height: 10),

          ...a.dailyDeliveries.map((d) {
            final isToday  = d.date == _todayStr;
            final isDone   = d.status == 'delivered';
            final isMissed = d.status == 'missed';

            Color statusColor = _kGrey;
            Color statusBg   = Colors.grey.shade100;
            IconData statusIcon = Icons.radio_button_unchecked;
            String statusText = 'Pending';

            if (isDone) {
              statusColor = _kGreen; statusBg = _kGreenLight;
              statusIcon = Icons.check_circle_rounded; statusText = 'Delivered';
            } else if (isMissed) {
              statusColor = _kRed; statusBg = _kRedLight;
              statusIcon = Icons.cancel_rounded; statusText = 'Missed';
            } else if (isToday) {
              statusColor = _kOrange; statusBg = _kOrangeLight;
              statusIcon = Icons.delivery_dining_rounded; statusText = 'Today';
            }

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: isToday ? Border.all(color: _kOrange, width: 1.5) : null,
                boxShadow: [BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                    blurRadius: 6, offset: const Offset(0, 2))],
              ),
              child: Row(children: [
                SizedBox(
                  width: 50,
                  child: Column(children: [
                    Text(d.day, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800,
                        color: isToday ? _kOrange : (isDark ? Colors.white : const Color(0xFF1A1A1A)))),
                    Text(d.date.substring(8), style: TextStyle(fontSize: 11,
                        color: isToday ? _kOrange : (isDark ? Colors.white54 : Colors.grey))),
                  ]),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(8)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(statusIcon, size: 14, color: statusColor),
                    const SizedBox(width: 4),
                    Text(statusText, style: TextStyle(fontSize: 12, color: statusColor,
                        fontWeight: FontWeight.w700)),
                  ]),
                ),
                if (isMissed && d.note != null) ...[
                  const SizedBox(width: 8),
                  Expanded(child: Text(d.note!, style: const TextStyle(fontSize: 11, color: Colors.grey),
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
                ] else
                  const Spacer(),

                // Action buttons — only for today
                if (isToday && !isDone && !isMissed) ...[
                  const SizedBox(width: 8),
                  Row(children: [
                    GestureDetector(
                      onTap: () => _showMissedDialog(d),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(color: _kRedLight, borderRadius: BorderRadius.circular(8)),
                        child: const Text('Missed', style: TextStyle(color: _kRed, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => _markDelivered(d),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(color: _kGreenLight, borderRadius: BorderRadius.circular(8)),
                        child: const Text('Delivered', style: TextStyle(color: _kGreen, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ]),
                ],
              ]),
            );
          }),

          const SizedBox(height: 80), // FAB spacing
        ]),
      ),
    );
  }
}
// ══════════════════════════════════════════════════════════════════════════
//  Assigned Food & Order Details — the complete picture of a subscription
//  assignment: what to deliver, to whom, when, and the reference IDs. All
//  values come straight from the assignment document (no dummy data); a
//  field simply isn't shown when the backend didn't provide it.
// ══════════════════════════════════════════════════════════════════════════
class _AssignmentDetailsCard extends StatelessWidget {
  final WeeklyAssignment a;
  final bool isDark;
  const _AssignmentDetailsCard({required this.a, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? const Color(0xFF1E1E1E) : Colors.white;
    final primary = isDark ? Colors.white : const Color(0xFF1A1A1A);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
            blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(a.planEmoji.isNotEmpty ? a.planEmoji : '🍽️',
              style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 8),
          Text('Assigned Food & Order Details',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: primary)),
        ]),
        const SizedBox(height: 12),

        // Today's delivery — resolved from dailyDeliveries by date.
        Builder(builder: (_) {
          final t = a.todayDelivery;
          if (t == null) {
            return _row('Today', 'No delivery scheduled for today', primary);
          }
          final label = t.status == 'delivered'
              ? 'Delivered ✓'
              : t.status == 'missed'
              ? 'Missed${t.note != null ? ' — ${t.note}' : ''}'
              : 'Pending';
          return Column(children: [
            _row('Today', '${t.day} ${t.date} · $label', primary),
            _row('Deliver today',
                a.menuSummary.isNotEmpty ? a.menuSummary : '${a.planTitle} · ${a.mealType}',
                primary),
            const Divider(height: 18),
          ]);
        }),

        _row('Plan', [a.planTitle, a.planType].where((s) => s.trim().isNotEmpty).join(' · '), primary),
        _row('Meal', a.mealType, primary),
        if (a.amount > 0) _row('Plan amount', '₹${a.amount.toStringAsFixed(0)}', primary),
        _row('Period', [a.weekStart, a.weekEnd].where((s) => s.trim().isNotEmpty).join('  →  '), primary),
        _row('Time slot', a.timeSlot, primary),
        _row('Progress', a.totalDays > 0 ? '${a.deliveredCount} of ${a.totalDays} days delivered' : '', primary),

        const Divider(height: 22),

        // Food items
        Text('Food items', style: TextStyle(
            fontSize: 12, fontWeight: FontWeight.w700,
            color: isDark ? Colors.white70 : Colors.grey.shade700)),
        const SizedBox(height: 6),
        if (a.items.isNotEmpty)
          ...a.items.map((it) {
            final name = (it['name'] ?? '').toString();
            final qty = it['quantity'];
            final qtyStr = (qty is num && qty > 1) ? '  ×${qty.toString()}' : '';
            if (name.trim().isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                const Icon(Icons.circle, size: 6, color: _kOrange),
                const SizedBox(width: 8),
                Expanded(child: Text('$name$qtyStr',
                    style: TextStyle(fontSize: 13, color: primary))),
                if (it['price'] != null)
                  Text('₹${it['price']}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ]),
            );
          })
        else
          Text(
            a.menuSummary.isNotEmpty
                ? a.menuSummary
                : 'Item list not provided with this assignment',
            style: TextStyle(
                fontSize: 12.5,
                fontStyle: a.menuSummary.isEmpty ? FontStyle.italic : FontStyle.normal,
                color: Colors.grey),
          ),

        const Divider(height: 22),

        // Reference IDs (copyable)
        _idRow(context, 'Assignment ID', a.id),
        if (a.subscriptionId.isNotEmpty)
          _idRow(context, 'Subscription ID', a.subscriptionId),
      ]),
    );
  }

  Widget _row(String label, String value, Color primary) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 96, child: Text(label,
            style: const TextStyle(fontSize: 12, color: Colors.grey))),
        Expanded(child: Text(value,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: primary))),
      ]),
    );
  }

  Widget _idRow(BuildContext context, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      SizedBox(width: 96, child: Text(label,
          style: const TextStyle(fontSize: 12, color: Colors.grey))),
      Expanded(child: Text(value,
          style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
          overflow: TextOverflow.ellipsis)),
      GestureDetector(
        onTap: () {
          Clipboard.setData(ClipboardData(text: value));
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('$label copied'),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 1),
          ));
        },
        child: const Padding(
          padding: EdgeInsets.only(left: 6),
          child: Icon(Icons.copy_rounded, size: 14, color: Colors.grey),
        ),
      ),
    ]),
  );
}