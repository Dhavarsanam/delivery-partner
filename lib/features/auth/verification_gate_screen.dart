import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import '../home/home_screen.dart';
import 'login_screen.dart';
import '../../core/services/push_notification_service.dart';

// Sign out and return to the login screen (clearing the nav stack).
// Without the explicit navigation the gate's StreamBuilder just re-renders
// the document form with an empty uid — a dead end.
Future<void> _signOutToLogin(BuildContext context) async {
  await PushNotificationService.clearToken();
  await FirebaseAuth.instance.signOut();
  if (context.mounted) {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
          (_) => false,
    );
  }
}

const _kOrange      = Color(0xFFFF6B2C);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kGreen       = Color(0xFF27AE60);

// ─────────────────────────────────────────────
//  VerificationGateScreen (Delivery Partner)
//  Shown right after login. Blocks entry into HomeScreen until
//  an admin approves this partner's documents (license, bike
//  number etc. — like Swiggy/Zomato/Cookr rider onboarding).
//
//  Data contract — written here, read/updated by the Admin Food
//  web app (built separately):
//
//  delivery_users/{uid} {
//    verificationStatus: "pending" | "approved" | "rejected"   // absent = not submitted yet
//    rejectionReason: string                                    // set by admin if rejected
//    documents: {
//      licenseNumber: string
//      licenseUrl: string       // photo of driving license
//      vehicleNumber: string    // bike registration number
//      rcUrl: string            // photo of vehicle RC (registration certificate)
//      submittedAt: Timestamp
//    }
//  }
// ─────────────────────────────────────────────
class VerificationGateScreen extends StatelessWidget {
  const VerificationGateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      body: SafeArea(
        child: StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance.collection('delivery_users').doc(uid).snapshots(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator(color: _kOrange));
            }

            final data = snap.data?.data() as Map<String, dynamic>? ?? {};
            final status = data['verificationStatus'] as String?;
            // A separate web admin dashboard approves partners by setting
            // 'status' to 'active' (its own field, not 'verificationStatus').
            // Treat that as approved too so approvals from either admin
            // surface actually unlock the app.
            final legacyActive = data['status'] == 'active';

            if (status == 'approved' || legacyActive) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => const HomeScreen()));
              });
              return const Center(child: CircularProgressIndicator(color: _kOrange));
            }

            if (status == 'pending') return _PendingView(data: data);

            if (status == 'rejected') {
              return _DocumentForm(
                uid: uid,
                rejectionReason: data['rejectionReason'] as String?,
                existing: data['documents'] as Map<String, dynamic>?,
                existingBankHolder: data['bankAccountHolderName'] as String?,
                existingBankAccountNumber: data['bankAccountNumber'] as String?,
                existingBankIfsc: data['bankIfscCode'] as String?,
              );
            }

            return _DocumentForm(
              uid: uid,
              existing: data['documents'] as Map<String, dynamic>?,
              existingBankHolder: data['bankAccountHolderName'] as String?,
              existingBankAccountNumber: data['bankAccountNumber'] as String?,
              existingBankIfsc: data['bankIfscCode'] as String?,
            );
          },
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Pending — waiting for admin review
// ─────────────────────────────────────────────
class _PendingView extends StatelessWidget {
  final Map<String, dynamic> data;
  const _PendingView({required this.data});

  @override
  Widget build(BuildContext context) {
    final docs = data['documents'] as Map<String, dynamic>? ?? {};
    // Masked — never show the full account number here, just confirmation
    // that bank details were submitted.
    final acctNo = (data['bankAccountNumber'] ?? '').toString();
    final maskedAcct = acctNo.length >= 4 ? '••••••${acctNo.substring(acctNo.length - 4)}' : null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 88, height: 88,
            decoration: const BoxDecoration(color: _kOrangeLight, shape: BoxShape.circle),
            child: const Icon(Icons.hourglass_top_rounded, color: _kOrange, size: 40),
          ),
          const SizedBox(height: 20),
          const Text('Documents Under Review',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            'Your license and vehicle details have been submitted. Our team will verify them shortly — this usually takes 24–48 hours.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('License No.', style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                  Text(docs['licenseNumber'] ?? '-',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                ])),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Vehicle No.', style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                  Text(docs['vehicleNumber'] ?? '-',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                ])),
              ]),
              if (maskedAcct != null) ...[
                const SizedBox(height: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Bank Account', style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                  Text(maskedAcct, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                ]),
              ],
            ]),
          ),
          const SizedBox(height: 20),
          TextButton.icon(
            onPressed: () => _signOutToLogin(context),
            icon: const Icon(Icons.logout_rounded, size: 16, color: Colors.grey),
            label: const Text('Sign Out', style: TextStyle(color: Colors.grey)),
          ),
        ]),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  Document submission form
// ─────────────────────────────────────────────
class _DocumentForm extends StatefulWidget {
  final String uid;
  final String? rejectionReason;
  final Map<String, dynamic>? existing;
  final String? existingBankHolder;
  final String? existingBankAccountNumber;
  final String? existingBankIfsc;
  const _DocumentForm({
    required this.uid,
    this.rejectionReason,
    this.existing,
    this.existingBankHolder,
    this.existingBankAccountNumber,
    this.existingBankIfsc,
  });

  @override
  State<_DocumentForm> createState() => _DocumentFormState();
}

class _DocumentFormState extends State<_DocumentForm> {
  final _fullNameCtrl = TextEditingController();
  final _licenseNumberCtrl = TextEditingController();
  final _vehicleNumberCtrl = TextEditingController();
  final _bankAccountHolderCtrl = TextEditingController();
  final _bankAccountNumberCtrl = TextEditingController();
  final _bankIfscCtrl = TextEditingController();
  String _licenseUrl = '';
  String _rcUrl = '';
  bool _uploadingLicense = false, _uploadingRc = false, _submitting = false;

  @override
  void initState() {
    super.initState();
    _fullNameCtrl.text = widget.existing?['fullName'] ??
        FirebaseAuth.instance.currentUser?.displayName ?? '';
    _licenseNumberCtrl.text = widget.existing?['licenseNumber'] ?? '';
    _vehicleNumberCtrl.text = widget.existing?['vehicleNumber'] ?? '';
    _licenseUrl = widget.existing?['licenseUrl'] ?? '';
    _rcUrl = widget.existing?['rcUrl'] ?? '';
    // Same top-level bankAccountHolderName/bankAccountNumber/bankIfscCode
    // fields PartnerModel and Profile → Bank Details already read/write —
    // so a rejected-and-resubmitting partner sees exactly what they
    // previously entered here too, not just their license/vehicle info.
    _bankAccountHolderCtrl.text = widget.existingBankHolder ?? '';
    _bankAccountNumberCtrl.text = widget.existingBankAccountNumber ?? '';
    _bankIfscCtrl.text = widget.existingBankIfsc ?? '';
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _licenseNumberCtrl.dispose();
    _vehicleNumberCtrl.dispose();
    _bankAccountHolderCtrl.dispose();
    _bankAccountNumberCtrl.dispose();
    _bankIfscCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndUpload(String storagePath, void Function(String url) onDone,
      void Function(bool v) setUploading) async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return;
    setUploading(true);
    try {
      final bytes = await picked.readAsBytes();
      final ref = FirebaseStorage.instance.ref(storagePath);
      final task = await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      if (task.state != TaskState.success) {
        throw Exception('Upload did not complete (state: ${task.state})');
      }
      final url = await task.ref.getDownloadURL();
      onDone(url);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed: $e'), backgroundColor: Colors.red));
    } finally {
      setUploading(false);
    }
  }

  Future<void> _submit() async {
    if (_fullNameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter your full name')));
      return;
    }
    if (_licenseNumberCtrl.text.trim().isEmpty || _vehicleNumberCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter your license number and bike number')));
      return;
    }
    if (_licenseUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Upload a photo of your driving license')));
      return;
    }
    final bankHolder = _bankAccountHolderCtrl.text.trim();
    final bankAccountNumber = _bankAccountNumberCtrl.text.trim();
    final bankIfsc = _bankIfscCtrl.text.trim().toUpperCase();
    if (bankHolder.isEmpty || bankAccountNumber.isEmpty || bankIfsc.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter your bank details')));
      return;
    }
    // Indian bank account numbers vary roughly 9-18 digits depending on the
    // bank — accept any reasonable numeric length rather than one exact
    // figure that would reject legitimate accounts.
    if (!RegExp(r'^\d{6,20}$').hasMatch(bankAccountNumber)) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter a valid bank account number')));
      return;
    }
    // Standard IFSC shape: 4 letters, a literal 0, then 6 alphanumeric chars.
    if (!RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(bankIfsc)) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter a valid IFSC code')));
      return;
    }
    setState(() => _submitting = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      // Top-level fields — the separate web admin dashboard's "Partners
      // Directory" reads name/phone directly on the doc (not nested under
      // documents), so without these it shows "Unknown Partner"/"No phone".
      final displayName = _fullNameCtrl.text.trim();

      await FirebaseFirestore.instance.collection('delivery_users').doc(widget.uid).set({
        'name': displayName,
        'phone': user?.phoneNumber ?? '',
        'email': user?.email ?? '',
        'verificationStatus': 'pending',
        'rejectionReason': FieldValue.delete(),
        // Same top-level bank fields PartnerModel / DeliveryService.
        // updateBankDetails() / Profile → Bank Details already use — one
        // canonical bank-details schema, collected once here and editable
        // later from Profile without a second implementation.
        'bankAccountHolderName': bankHolder,
        'bankAccountNumber': bankAccountNumber,
        'bankIfscCode': bankIfsc,
        'documents': {
          'fullName': displayName,
          'licenseNumber': _licenseNumberCtrl.text.trim(),
          'licenseUrl': _licenseUrl,
          'vehicleNumber': _vehicleNumberCtrl.text.trim(),
          'rcUrl': _rcUrl,
          'submittedAt': FieldValue.serverTimestamp(),
        },
      }, SetOptions(merge: true));

      // Seed the public directory (name/area/isOnline only — never bank
      // details) so the transfer "pick a partner" screen has something to
      // show for this partner without ever reading delivery_users itself.
      try {
        await FirebaseFirestore.instance
            .collection('delivery_partners_directory')
            .doc(widget.uid)
            .set({'uid': widget.uid, 'name': displayName, 'isOnline': false},
                SetOptions(merge: true));
      } catch (_) {/* best-effort — the real submission above already succeeded */}
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Submit failed: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _uploadBox(String label, String url, bool uploading, VoidCallback onTap, {bool required = true}) {
    return GestureDetector(
      onTap: uploading ? null : onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: url.isNotEmpty ? _kGreen : Colors.grey.shade300),
        ),
        child: Row(children: [
          if (url.isNotEmpty)
            ClipRRect(borderRadius: BorderRadius.circular(8),
                child: Image.network(url, width: 44, height: 44, fit: BoxFit.cover,
                    // Preview may fail on web (CORS) even though the upload
                    // itself succeeded — show a checkmark instead of a
                    // broken-image error so the flow doesn't look stuck.
                    errorBuilder: (_, __, ___) => Container(
                        width: 44, height: 44, color: const Color(0xFFE8F5E9),
                        child: const Icon(Icons.check_rounded, color: Color(0xFF27AE60), size: 22))))
          else
            Container(width: 44, height: 44,
                decoration: BoxDecoration(color: _kOrangeLight, borderRadius: BorderRadius.circular(8)),
                child: uploading
                    ? const Center(child: CircularProgressIndicator(color: _kOrange, strokeWidth: 2))
                    : const Icon(Icons.upload_file_rounded, color: _kOrange, size: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              Text(url.isNotEmpty ? 'Uploaded — tap to change' : (required ? 'Required' : 'Optional'),
                  style: TextStyle(fontSize: 11,
                      color: url.isNotEmpty ? _kGreen : Colors.grey.shade500)),
            ]),
          ),
          if (url.isNotEmpty) const Icon(Icons.check_circle_rounded, color: _kGreen, size: 20),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 10),
        const Icon(Icons.verified_user_rounded, color: _kOrange, size: 36),
        const SizedBox(height: 12),
        const Text('Verify Your Documents',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('Submit your license & vehicle details to start delivering — same as Swiggy/Zomato rider onboarding.',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13, height: 1.4)),

        if (widget.rejectionReason != null) ...[
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFFCEBEB), borderRadius: BorderRadius.circular(10)),
            child: Row(children: [
              const Icon(Icons.error_outline_rounded, color: Colors.red, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text('Rejected: ${widget.rejectionReason}',
                  style: const TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.w600))),
            ]),
          ),
        ],

        const SizedBox(height: 24),
        const Text('Full Name', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 8),
        TextField(
          controller: _fullNameCtrl,
          decoration: InputDecoration(
            hintText: 'e.g. Vijay Kumar',
            filled: true, fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),

        const SizedBox(height: 20),
        const Text('Driving License Number', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 8),
        TextField(
          controller: _licenseNumberCtrl,
          decoration: InputDecoration(
            hintText: 'e.g. TN01 20230012345',
            filled: true, fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 16),
        _uploadBox('Driving License Photo', _licenseUrl, _uploadingLicense,
                () => _pickAndUpload('verification/${widget.uid}/license.jpg',
                    (url) => setState(() => _licenseUrl = url), (v) => setState(() => _uploadingLicense = v))),

        const SizedBox(height: 20),
        const Text('Bike / Vehicle Number', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 8),
        TextField(
          controller: _vehicleNumberCtrl,
          decoration: InputDecoration(
            hintText: 'e.g. TN 59 AB 1234',
            filled: true, fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 16),
        _uploadBox('Vehicle RC Photo', _rcUrl, _uploadingRc,
                () => _pickAndUpload('verification/${widget.uid}/rc.jpg',
                    (url) => setState(() => _rcUrl = url), (v) => setState(() => _uploadingRc = v)),
            required: false),

        const SizedBox(height: 28),
        const Text('Bank Details', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Your bank account will be used for weekly earnings payout.',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5, height: 1.4)),
        const SizedBox(height: 16),
        const Text('Account Holder Name', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 8),
        TextField(
          controller: _bankAccountHolderCtrl,
          decoration: InputDecoration(
            hintText: 'e.g. Vijay Kumar',
            filled: true, fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 16),
        const Text('Bank Account Number', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 8),
        TextField(
          controller: _bankAccountNumberCtrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: 'e.g. 123456789012',
            filled: true, fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 16),
        const Text('IFSC Code', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 8),
        TextField(
          controller: _bankIfscCtrl,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(
            hintText: 'e.g. SBIN0001234',
            filled: true, fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),

        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _submitting ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: _kOrange, foregroundColor: Colors.white, elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: _submitting
                ? const SizedBox(width: 20, height: 20,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('Submit for Verification', style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: TextButton.icon(
            onPressed: () => _signOutToLogin(context),
            icon: const Icon(Icons.logout_rounded, size: 16, color: Colors.grey),
            label: const Text('Sign Out', style: TextStyle(color: Colors.grey)),
          ),
        ),
      ]),
    );
  }
}