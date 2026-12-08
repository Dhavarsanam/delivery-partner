import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../core/models/partner_model.dart';
import '../../core/services/delivery_service.dart';
import '../../core/services/preferences_service.dart';
import '../../core/services/push_notification_service.dart';
import '../../core/services/transfer_service.dart';
import '../auth/login_screen.dart';
import '../orders/order_history_screen.dart';
import '../orders/transfer_screen.dart';
import 'weekly_earnings_screen.dart';
import '../../core/localization/app_strings.dart';
import '../../main.dart' show themeNotifier;

const _kOrange      = Color(0xFFFF6B2C);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kGreen       = Color(0xFF27AE60);

class ProfileScreen extends StatefulWidget {
  final PartnerModel? partner;
  const ProfileScreen({super.key, required this.partner});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _darkMode = themeNotifier.value == ThemeMode.dark;
  bool _notification = PreferencesService.notificationsEnabled.value;

  // Local copy so an in-screen edit (name / phone / area) reflects
  // immediately without waiting for the parent to reload.
  late PartnerModel? _partner = widget.partner;

  Future<void> _reloadPartner() async {
    final fresh = await DeliveryService.getPartner();
    if (fresh != null && mounted) setState(() => _partner = fresh);
  }

  @override
  void didUpdateWidget(covariant ProfileScreen old) {
    super.didUpdateWidget(old);
    // Adopt the parent's partner once it finishes its own async load,
    // unless the user has already edited fields on this screen.
    if (_partner == null && widget.partner != null) {
      _partner = widget.partner;
    }
  }

  int get _daysSinceJoining {
    final p = _partner;
    if (p == null || p.createdAt == null) return 0;
    return DateTime.now().difference(p.createdAt!).inDays;
  }

  // ── Edit basic profile fields ──
  void _showEditProfileDialog() {
    final p = _partner;
    final nameCtrl = TextEditingController(text: p?.name ?? '');
    final phoneCtrl = TextEditingController(text: p?.phone ?? '');
    final areaCtrl = TextEditingController(text: p?.area ?? '');
    bool saving = false;
    String? error;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Edit Profile',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          content: SizedBox(
            width: 360,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Full Name')),
              const SizedBox(height: 12),
              TextField(controller: phoneCtrl, keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone')),
              const SizedBox(height: 12),
              TextField(controller: areaCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Area / Zone')),
              if (error != null)
                Padding(padding: const EdgeInsets.only(top: 10),
                    child: Text(error!, style: const TextStyle(color: Colors.red, fontSize: 12))),
            ]),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _kOrange,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              onPressed: saving ? null : () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) { setD(() => error = 'Name cannot be empty'); return; }
                setD(() { saving = true; error = null; });
                try {
                  await DeliveryService.updateProfile(
                    name: name,
                    phone: phoneCtrl.text.trim(),
                    area: areaCtrl.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _reloadPartner();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Profile updated'),
                      backgroundColor: _kGreen, behavior: SnackBarBehavior.floating,
                    ));
                  }
                } catch (e) {
                  setD(() { saving = false; error = 'Failed to save: $e'; });
                }
              },
              child: saving
                  ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  // ✅ NEW — collects/edits bank account details for weekly manual payout.
  void _showBankDetailsDialog() {
    final p = _partner;
    final accountCtrl = TextEditingController(text: p?.bankAccountNumber ?? '');
    final ifscCtrl = TextEditingController(text: p?.bankIfscCode ?? '');
    final nameCtrl = TextEditingController(text: p?.bankAccountHolderName ?? '');
    bool saving = false;
    String? error;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Bank Details', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          content: SizedBox(
            width: 360,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text(
                'Used for your weekly earnings payout. Double-check before saving.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Account Holder Name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: accountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Bank Account Number'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ifscCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'IFSC Code'),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
            ElevatedButton(
              onPressed: saving ? null : () async {
                final accNo = accountCtrl.text.trim();
                final ifsc = ifscCtrl.text.trim();
                final holder = nameCtrl.text.trim();
                if (accNo.isEmpty || ifsc.isEmpty || holder.isEmpty) {
                  setDialogState(() => error = 'Please fill all fields');
                  return;
                }
                setDialogState(() { saving = true; error = null; });
                try {
                  await DeliveryService.updateBankDetails(
                    accountNumber: accNo,
                    ifscCode: ifsc,
                    accountHolderName: holder,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Bank details saved!'),
                      backgroundColor: _kGreen,
                      behavior: SnackBarBehavior.floating,
                    ));
                  }
                } catch (e) {
                  setDialogState(() { saving = false; error = 'Failed to save: $e'; });
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: _kOrange, foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              child: saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  // ✅ NEW — opens a bottom sheet to pick the app language
  void _showLanguagePicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 12),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Align(alignment: Alignment.centerLeft, child: Text(AppStrings.of(context, 'language'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
          ),
          const SizedBox(height: 8),
          ...AppStrings.supportedLanguages.map((lang) => ValueListenableBuilder<String>(
            valueListenable: languageNotifier,
            builder: (context, current, _) => ListTile(
              title: Text(lang),
              trailing: current == lang ? const Icon(Icons.check_circle_rounded, color: _kOrange) : null,
              onTap: () {
                languageNotifier.value = lang;
                PreferencesService.setLanguage(lang);
                Navigator.pop(ctx);
              },
            ),
          )),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  void _showChangePasswordDialog() {
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool obscureOld = true, obscureNew = true, obscureConfirm = true;
    bool saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(children: [
            Icon(Icons.lock_outline_rounded, color: _kOrange, size: 22),
            SizedBox(width: 8),
            Text('Change Password',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ]),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            _pwField('Current Password', oldCtrl, obscureOld,
                    () => set(() => obscureOld = !obscureOld)),
            const SizedBox(height: 12),
            _pwField('New Password', newCtrl, obscureNew,
                    () => set(() => obscureNew = !obscureNew)),
            const SizedBox(height: 12),
            _pwField('Confirm Password', confirmCtrl, obscureConfirm,
                    () => set(() => obscureConfirm = !obscureConfirm)),
          ]),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _kOrange, foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: saving ? null : () async {
                void err(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(m),
                      backgroundColor: Colors.red, behavior: SnackBarBehavior.floating,
                    ));
                if (oldCtrl.text.isEmpty || newCtrl.text.isEmpty) {
                  err('Enter your current and new password'); return;
                }
                if (newCtrl.text.length < 6) {
                  err('New password must be at least 6 characters'); return;
                }
                if (newCtrl.text != confirmCtrl.text) {
                  err('Passwords do not match!'); return;
                }
                final user = FirebaseAuth.instance.currentUser;
                if (user == null || user.email == null) {
                  err('Password change is only available for email accounts'); return;
                }
                set(() => saving = true);
                try {
                  final cred = EmailAuthProvider.credential(
                      email: user.email!, password: oldCtrl.text);
                  await user.reauthenticateWithCredential(cred);
                  await user.updatePassword(newCtrl.text);
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Password changed successfully!'),
                    backgroundColor: _kGreen, behavior: SnackBarBehavior.floating,
                  ));
                } catch (e) {
                  if (ctx.mounted) set(() => saving = false);
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('Error: ${e.toString().replaceAll('Exception: ', '')}'),
                    backgroundColor: Colors.red, behavior: SnackBarBehavior.floating,
                  ));
                }
              },
              child: saving
                  ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pwField(String hint, TextEditingController ctrl, bool obscure, VoidCallback toggle) =>
      TextField(
        controller: ctrl, obscureText: obscure,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: Colors.grey[400], fontSize: 13),
          prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18, color: Colors.grey),
          suffixIcon: IconButton(
            icon: Icon(obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                size: 18, color: Colors.grey),
            onPressed: toggle,
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: _kOrange, width: 1.5),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        ),
        style: const TextStyle(fontSize: 13),
      );

  void _showInfoDialog(String title, String content) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: SingleChildScrollView(
          child: Text(content, style: const TextStyle(fontSize: 13, height: 1.6, color: Colors.grey)),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _kOrange, foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = DeliveryService.uid;
    // Live partner doc so the header stats (deliveries, earnings, rating,
    // area) refresh after a delivery / edit without reopening the screen.
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: uid.isEmpty
          ? null
          : FirebaseFirestore.instance.collection('delivery_users').doc(uid).snapshots(),
      builder: (context, snap) {
        final data = snap.data?.data();
        final p = data != null ? PartnerModel.fromFirestore(data, uid) : _partner;
        if (p != null) _partner = p; // keep dialogs in sync
        return _buildBody(context, p);
      },
    );
  }

  Widget _buildBody(BuildContext context, PartnerModel? p) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1A1A1A);

    return RefreshIndicator(
      color: _kOrange,
      onRefresh: _reloadPartner,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(children: [

        // ── Header ──
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [_kOrange, Color(0xFFFF8C42)],
              begin: Alignment.topLeft, end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
              child: Column(children: [
                // Avatar
                Container(
                  width: 90, height: 90,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.3),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                  child: const Icon(Icons.person_rounded, color: Colors.white, size: 50),
                ),
                const SizedBox(height: 12),
                Text(p?.name ?? 'Delivery User',
                    style: const TextStyle(
                        color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(p?.email ?? (p?.phone ?? ''),
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 13)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.verified_rounded,
                        size: 13, color: Colors.white.withValues(alpha: 0.9)),
                    const SizedBox(width: 5),
                    Text(
                      'Verified Partner',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ),

        // ── Stats ──
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
          child: Row(children: [
            Expanded(child: _statCard(
              '${_daysSinceJoining}',
              'Days Since\nJoining',
              Icons.calendar_today_rounded,
              _kOrange, _kOrangeLight,
            )),
            const SizedBox(width: 12),
            Expanded(child: _statCard(
              '${p?.totalDeliveries ?? 0}',
              'Total\nOrders',
              Icons.receipt_long_rounded,
              _kGreen, const Color(0xFFE8F5E9),
            )),
            const SizedBox(width: 12),
            Expanded(child: _statCard(
              '₹${p?.totalEarnings.toStringAsFixed(0) ?? "0"}',
              'Total\nEarnings',
              Icons.account_balance_wallet_rounded,
              const Color(0xFF7B1FA2), const Color(0xFFF3E5F5),
            )),
          ]),
        ),
        const SizedBox(height: 20),

        // ── Rating ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                  blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50, borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.star_rounded, color: Colors.amber, size: 28),
              ),
              const SizedBox(width: 14),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  (p?.rating ?? 5.0).toStringAsFixed(1),
                  style: TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800, color: textPrimary),
                ),
                const Text('Your Rating', style: TextStyle(fontSize: 12, color: Colors.grey)),
              ]),
              const Spacer(),
              Row(children: List.generate(5, (i) =>
                  Icon(Icons.star_rounded,
                      color: i < (p?.rating ?? 5).floor()
                          ? Colors.amber : Colors.grey.shade200,
                      size: 20))),
            ]),
          ),
        ),
        const SizedBox(height: 16),

        // ── Settings ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white, borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                  blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Column(children: [
              // Dark Mode
              _toggleTile(
                icon: Icons.dark_mode_rounded,
                label: AppStrings.of(context, 'dark_mode'),
                value: _darkMode,
                onChanged: (v) {
                  setState(() => _darkMode = v);
                  themeNotifier.value = v ? ThemeMode.dark : ThemeMode.light;
                  PreferencesService.setDarkMode(v);
                },
              ),
              _divider(),
              // Notification — persisted and honoured by NotificationService
              // and the FCM foreground handler.
              _toggleTile(
                icon: Icons.notifications_rounded,
                label: AppStrings.of(context, 'notification'),
                value: _notification,
                onChanged: (v) async {
                  setState(() => _notification = v);
                  await PreferencesService.setNotificationsEnabled(v);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(v
                          ? 'New-order alerts turned on'
                          : 'New-order alerts turned off'),
                      behavior: SnackBarBehavior.floating,
                    ));
                  }
                },
              ),
              _divider(),
              // ✅ NEW — Language
              _menuTile(
                icon: Icons.language_rounded,
                label: AppStrings.of(context, 'language'),
                trailing: ValueListenableBuilder<String>(
                  valueListenable: languageNotifier,
                  builder: (context, lang, _) => Text(lang, style: const TextStyle(color: Colors.grey, fontSize: 13)),
                ),
                onTap: _showLanguagePicker,
              ),
              _divider(),
              // Order History
              _menuTile(
                icon: Icons.history_rounded,
                label: AppStrings.of(context, 'order_history'),
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const OrderHistoryScreen())),
              ),
              _divider(),
              // ✅ NEW — Weekly Earnings
              _menuTile(
                icon: Icons.account_balance_wallet_rounded,
                label: AppStrings.of(context, 'weekly_earnings'),
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const WeeklyEarningsScreen())),
              ),
              _divider(),
              // ✅ NEW — Bank Details (for weekly manual payout)
              _menuTile(
                icon: Icons.account_balance_rounded,
                label: AppStrings.of(context, 'bank_details'),
                onTap: _showBankDetailsDialog,
              ),
              _divider(),
              // Change Password
              _menuTile(
                icon: Icons.lock_outline_rounded,
                label: AppStrings.of(context, 'change_password'),
                onTap: _showChangePasswordDialog,
              ),
              _divider(),
              // Transfers — incoming / sent order & week transfer requests
              _menuTile(
                icon: Icons.swap_horiz_rounded,
                label: AppStrings.of(context, 'transfers'),
                trailing: StreamBuilder<int>(
                  stream: TransferService.incomingCount(),
                  builder: (_, snap) {
                    final n = snap.data ?? 0;
                    if (n == 0) return const SizedBox.shrink();
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: const BoxDecoration(
                          color: _kOrange, shape: BoxShape.circle),
                      child: Text('$n',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 11,
                              fontWeight: FontWeight.w800)),
                    );
                  },
                ),
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const TransferScreen())),
              ),
              _divider(),
              // Edit Profile
              _menuTile(
                icon: Icons.edit_rounded,
                label: AppStrings.of(context, 'edit_profile'),
                onTap: _showEditProfileDialog,
              ),
              _divider(),
              // Terms
              _menuTile(
                icon: Icons.description_rounded,
                label: AppStrings.of(context, 'terms_condition'),
                onTap: () => _showInfoDialog('Terms & Condition',
                    'By using the Bachelor Foods Delivery Users app, you agree to deliver orders promptly and professionally. You must maintain a minimum rating of 3.5. Earnings are calculated per delivery and paid weekly. Violations may result in account suspension.'),
              ),
              _divider(),
              // Privacy
              _menuTile(
                icon: Icons.privacy_tip_rounded,
                label: AppStrings.of(context, 'privacy_policy'),
                onTap: () => _showInfoDialog('Privacy Policy',
                    'We collect your location data only during active deliveries. Personal information is stored securely and never shared with third parties. You can request data deletion by contacting support. Your earnings history is retained for 12 months.'),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 16),

        // ── Partner Info ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white, borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
                  blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Column(children: [
              _infoTile(Icons.phone_outlined, 'Phone', p?.phone ?? 'N/A'),
              _divider(),
              _infoTile(Icons.location_on_outlined, 'Area', p?.area ?? 'N/A'),
              _divider(),
              _infoTile(Icons.badge_outlined, 'User ID', p?.uid.substring(0, 8) ?? 'N/A'),
              _divider(),
              const _AppVersionTile(),
            ]),
          ),
        ),
        const SizedBox(height: 16),

        // ── Logout ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () async {
                await PushNotificationService.clearToken();
                await DeliveryService.logout();
                if (context.mounted) {
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                        (_) => false,
                  );
                }
              },
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Log Out', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFCEBEB),
                foregroundColor: Colors.red,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                elevation: 0,
              ),
            ),
          ),
        ),
        const SizedBox(height: 30),
        ]),
      ),
    );
  }

  Widget _statCard(String val, String label, IconData icon, Color color, Color bg) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: bg, borderRadius: BorderRadius.circular(14),
        ),
        child: Column(children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 8),
          Text(val, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey),
              textAlign: TextAlign.center),
        ]),
      );

  Widget _toggleTile({required IconData icon, required String label,
    required bool value, required ValueChanged<bool> onChanged}) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: _kOrangeLight, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: _kOrange, size: 20),
          ),
          const SizedBox(width: 14),
          Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const Spacer(),
          Switch(value: value, onChanged: onChanged, activeTrackColor: _kOrange, activeThumbColor: Colors.white),
        ]),
      );

  Widget _menuTile({required IconData icon, required String label, required VoidCallback onTap, Widget? trailing}) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: _kOrangeLight, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: _kOrange, size: 20),
            ),
            const SizedBox(width: 14),
            Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const Spacer(),
            if (trailing != null) Padding(padding: const EdgeInsets.only(right: 8), child: trailing),
            const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.grey),
          ]),
        ),
      );

  Widget _infoTile(IconData icon, String label, String value) =>
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: _kOrangeLight, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: _kOrange, size: 20),
          ),
          const SizedBox(width: 14),
          Text(label, style: const TextStyle(fontSize: 13, color: Colors.grey)),
          const Spacer(),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        ]),
      );

  Widget _divider() => Divider(
    height: 1,
    color: Theme.of(context).brightness == Brightness.dark
        ? Colors.white12
        : Colors.grey.shade100,
    indent: 16,
    endIndent: 16,
  );
}

// ✅ NEW — tap the App Version row 7 times to reveal the developer credit
// (same pattern as Android's hidden "Developer options" unlock).
class _AppVersionTile extends StatefulWidget {
  const _AppVersionTile();
  @override
  State<_AppVersionTile> createState() => _AppVersionTileState();
}

class _AppVersionTileState extends State<_AppVersionTile> {
  int _taps = 0;
  DateTime? _lastTap;

  void _onTap() {
    final now = DateTime.now();
    if (_lastTap != null && now.difference(_lastTap!) > const Duration(seconds: 2)) {
      _taps = 0;
    }
    _lastTap = now;
    _taps++;

    if (_taps >= 7) {
      _taps = 0;
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('👨‍💻', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 16),
            const Text('Developed by', style: TextStyle(fontSize: 13, color: Colors.grey)),
            const SizedBox(height: 4),
            const Text('Dhavarsanam Murugesh', textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _kOrange)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK')),
          ],
        ),
      );
    } else if (_taps >= 4) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${7 - _taps} more taps...'),
        duration: const Duration(milliseconds: 600),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: _onTap,
    behavior: HitTestBehavior.opaque,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: _kOrangeLight, borderRadius: BorderRadius.circular(10)),
          child: const Icon(Icons.info_outline_rounded, color: _kOrange, size: 20),
        ),
        const SizedBox(width: 14),
        const Text('App Version', style: TextStyle(fontSize: 13, color: Colors.grey)),
        const Spacer(),
        const Text('1.1.0', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      ]),
    ),
  );
}