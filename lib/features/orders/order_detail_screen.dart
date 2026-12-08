import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import '../../core/models/delivery_order_model.dart';
import '../../core/services/delivery_service.dart';
import '../../core/services/transfer_service.dart';
import '../../core/utils/map_utils.dart';
import 'chat_screen.dart';
import 'transfer_screen.dart' show TransferRequestDialog;
import '../../core/localization/app_strings.dart';

const _kOrange      = Color(0xFFFF6B2C);
const _kOrangeLight = Color(0xFFFFF0EB);
const _kGreen       = Color(0xFF27AE60);
const _kGreenLight  = Color(0xFFE8F5E9);
const _kRed         = Color(0xFFE74C3C);
const _kBlue        = Color(0xFF1565C0);
const _kBlueLight   = Color(0xFFE8F0FE);

class OrderDetailScreen extends StatefulWidget {
  final DeliveryOrder order;
  const OrderDetailScreen({super.key, required this.order});
  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  bool _updating = false;
  final MapController _trackingMapController = MapController();

  @override
  void dispose() {
    _trackingMapController.dispose();
    super.dispose();
  }

  static const _rejectReasons = [
    'Too far from my location',
    'Vehicle issue / breakdown',
    'Already have too many orders',
    'Area not serviceable',
    'Personal emergency',
    'Other',
  ];

  // ── Open chat — only for an order this partner is actually handling.
  // The chat doc id is the order id (guessable), so opening it for an
  // order that isn't yours would be an authorization hole; the Firestore
  // rules must enforce the same server-side.
  void _openChat(DeliveryOrder o) {
    if (o.assignedPartnerId != DeliveryService.uid) {
      _showSnack('Accept this order first to message the customer.');
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          orderId: o.id,
          customerName: o.userName,
          customerPhone: o.userPhone,
        ),
      ),
    );
  }

  // ── Call ──
  Future<void> _call(String phone) async {
    if (phone.isEmpty) { _showSnack('Phone number not available'); return; }
    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  // ── Open external directions (OpenStreetMap / user's own maps app —
  //    no Google Maps SDK or key). Precise pin beats a text-address search.
  Future<void> _openMap(String address, {double? lat, double? lng, String? label}) async {
    await MapUtils.openNavigation(
      ScaffoldMessenger.of(context),
      lat: lat, lng: lng,
      query: (lat == null || lng == null) ? address : null,
      label: label,
    );
  }

  // ── Mark Delivered — customer's OTP must be entered first ──
  Future<void> _markDelivered() async {
    final otp = await _askForOtp();
    if (otp == null) return; // cancelled

    if (widget.order.deliveryOtp.isNotEmpty && otp != widget.order.deliveryOtp) {
      _showSnack('Wrong OTP. Ask the customer for the correct code.', color: _kRed);
      return;
    }

    setState(() => _updating = true);
    try {
      await DeliveryService.updateStatus(widget.order.id, 4);
      if (mounted) {
        _showSnack('Delivered! ₹40 earned 🎉', color: _kGreen);
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) _showSnack('Error: $e');
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<String?> _askForOtp() {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(AppStrings.of(context, 'enter_delivery_otp'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(AppStrings.of(context, 'ask_customer_otp'),
              style: TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 14),
          TextField(
            controller: ctrl,
            keyboardType: TextInputType.number,
            maxLength: 4,
            autofocus: true,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 8),
            decoration: InputDecoration(
              counterText: '',
              hintText: '••••',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _kOrange, width: 1.5)),
            ),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: _kOrange, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(AppStrings.of(context, 'confirm')),
          ),
        ],
      ),
    );
  }

  // ── Reject ──
  void _showRejectDialog() {
    String? selectedReason;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(children: [
            const Icon(Icons.cancel_rounded, color: _kRed, size: 22),
            const SizedBox(width: 8),
            Text(AppStrings.of(context, 'reject_order'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ]),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppStrings.of(context, 'select_a_reason'),
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.grey)),
                const SizedBox(height: 8),
                ..._rejectReasons.map((r) => RadioListTile<String>(
                  value: r, groupValue: selectedReason,
                  onChanged: (v) => set(() => selectedReason = v),
                  title: Text(r, style: const TextStyle(fontSize: 13)),
                  activeColor: _kOrange, contentPadding: EdgeInsets.zero, dense: true,
                )),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel', style: TextStyle(color: Colors.grey))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _kRed,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
              onPressed: selectedReason == null ? null : () async {
                Navigator.pop(ctx);
                setState(() => _updating = true);
                try {
                  await DeliveryService.rejectOrder(widget.order.id, selectedReason!);
                  if (mounted) { _showSnack('Order rejected', color: Colors.orange); Navigator.pop(context); }
                } catch (e) { if (mounted) _showSnack('Error: $e'); }
                finally { if (mounted) setState(() => _updating = false); }
              },
              child: Text(AppStrings.of(context, 'reject_order')),
            ),
          ],
        ),
      ),
    );
  }

  // ── Transfer — sends a request the other partner must accept ──
  Future<void> _requestTransfer() async {
    setState(() => _updating = true);
    final me = await DeliveryService.getPartner();
    if (!mounted) return;
    setState(() => _updating = false);

    await TransferRequestDialog.show(
      context: context,
      type: 'order',
      fromPartnerName: me?.name ?? 'A partner',
      onSend: (partner, reason) async {
        setState(() => _updating = true);
        try {
          await TransferService.requestOrderTransfer(
            order: widget.order,
            toPartner: partner,
            reason: reason,
            fromPartnerName: me?.name ?? '',
          );
          if (mounted) {
            _showSnack('Transfer request sent to ${partner.name}. '
                'It moves to them only when they accept.', color: _kGreen);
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
      content: Text(msg), backgroundColor: color, behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  // Bill math lives on DeliveryOrder (itemsSubtotal / includedTaxesAndFees
  // / amountToCollect) — `order.totalAmount` is authoritative and nothing
  // is ever re-added on top of it.

  @override
  Widget build(BuildContext context) {
    // Live order doc — so the Reached Restaurant → Picked Up → Reached
    // Customer → Mark Delivered checkpoint buttons advance in place instead
    // of needing the screen to be closed and reopened after every tap.
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.order.id)
          .snapshots(),
      builder: (context, orderSnap) {
        final data = orderSnap.data?.data();
        final o = data != null
            ? DeliveryOrder.fromFirestore(data, widget.order.id)
            : widget.order;
        final isMyOrder = o.assignedPartnerId == DeliveryService.uid;
        final isDark = Theme.of(context).brightness == Brightness.dark;

        return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121212) : const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: _kOrange, foregroundColor: Colors.white, elevation: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(o.id, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          Text(o.statusLabel, style: const TextStyle(fontSize: 11, color: Colors.white70)),
        ]),
        actions: [
          if (isMyOrder && o.status == 3)
            TextButton.icon(
              onPressed: _requestTransfer,
              icon: const Icon(Icons.swap_horiz_rounded, color: Colors.white, size: 18),
              label: Text(AppStrings.of(context, 'transfer'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(children: [

          // ── Status Banner ──
          Container(
            width: double.infinity, padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_kOrange, const Color(0xFFFF8C42)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(children: [
              const Icon(Icons.local_shipping_rounded, color: Colors.white, size: 32),
              const SizedBox(width: 14),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(AppStrings.of(context, 'current_status'),
                    style: TextStyle(color: Colors.white70, fontSize: 12)),
                Text(o.statusLabel,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                Text('Time Slot: ${o.timeSlot}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(o.paymentMethod == 'Cash on Delivery' ? 'COD' : 'Online',
                    style: const TextStyle(
                        color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
          const SizedBox(height: 14),

          // ── Restaurant Details ──
          _sectionCard(AppStrings.of(context, 'restaurant_details'), Icons.store_rounded, [
            Row(children: [
              Container(
                width: 50, height: 50,
                decoration: BoxDecoration(
                  color: _kOrangeLight, borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.restaurant_rounded, color: _kOrange, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(o.hotelName.isNotEmpty ? o.hotelName : 'Restaurant',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  const Text('Bachelor Foods Partner',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _actionBtn(
                Icons.call_rounded, 'Call', _kGreen, _kGreenLight,
                    () => _call(o.hotelPhone.isNotEmpty ? o.hotelPhone : ''),
              )),
              const SizedBox(width: 8),
              Expanded(child: _actionBtn(
                Icons.message_rounded, 'Message', _kBlue, _kBlueLight,
                    () => _openChat(o),
              )),
              const SizedBox(width: 8),
              Expanded(child: _actionBtn(
                // ✅ FIX — this used to call _openMap with the CUSTOMER's
                // (o.address / o.deliveryLat / o.deliveryLng) location —
                // meaning the restaurant card's "Direction" button took you
                // to the drop-off, not the pickup. It now uses the
                // restaurant's own address (no precise lat/lng is stored
                // for the restaurant, so this falls back to a text search).
                Icons.directions_rounded, 'Direction', _kOrange, _kOrangeLight,
                    () => _openMap(o.hotelAddress.isNotEmpty ? o.hotelAddress : o.hotelName,
                        label: o.hotelName.isNotEmpty ? o.hotelName : 'Restaurant'),
              )),
            ]),
          ]),
          const SizedBox(height: 12),

          // ── Customer Details ──
          _sectionCard(AppStrings.of(context, 'customer_details'), Icons.person_rounded, [
            Row(children: [
              Container(
                width: 50, height: 50,
                decoration: BoxDecoration(
                  color: _kBlueLight, borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.person_rounded, color: _kBlue, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(o.userName,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  Text(o.userPhone.isNotEmpty ? o.userPhone : 'Phone not available',
                      style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ]),
              ),
            ]),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.location_on_rounded, color: _kOrange, size: 16),
              const SizedBox(width: 6),
              Expanded(child: Text(
                  o.address.isNotEmpty
                      ? o.address
                      : 'Delivery address not provided — call the customer to confirm',
                  style: const TextStyle(fontSize: 12, color: Colors.grey, height: 1.4))),
            ]),
            if (o.deliveryLat != null && o.deliveryLng != null) ...[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(left: 22),
                child: Text(
                    'Pinned location: ${o.deliveryLat!.toStringAsFixed(5)}, ${o.deliveryLng!.toStringAsFixed(5)}',
                    style: const TextStyle(fontSize: 10, color: Colors.grey)),
              ),
            ],
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _actionBtn(
                Icons.call_rounded, 'Call', _kGreen, _kGreenLight,
                    () => _call(o.userPhone),
              )),
              const SizedBox(width: 8),
              Expanded(child: _actionBtn(
                Icons.message_rounded, 'Message', _kBlue, _kBlueLight,
                    () => _openChat(o),
              )),
              const SizedBox(width: 8),
              Expanded(child: _actionBtn(
                Icons.directions_rounded, 'Direction', _kOrange, _kOrangeLight,
                    () => _openMap(o.address,
                        lat: o.deliveryLat, lng: o.deliveryLng,
                        label: o.userName.isNotEmpty ? o.userName : 'Customer'),
              )),
            ]),
          ]),
          const SizedBox(height: 12),

          // ── Live Map: customer pin + my own live location ──
          // Only meaningful once I've accepted the order (status 3) and the
          // customer's precise pin is known. My own position is read back
          // from orders/{id}.partnerLat/Lng — the same field
          // location_tracking_service.dart writes every ~12s while I'm
          // out for delivery, so this needs no extra location plumbing.
          if (o.status == 3 && o.deliveryLat != null && o.deliveryLng != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance.collection('orders').doc(o.id).snapshots(),
                builder: (context, snap) {
                  final data = snap.data?.data() as Map<String, dynamic>?;
                  final myLat = (data?['partnerLat'] as num?)?.toDouble();
                  final myLng = (data?['partnerLng'] as num?)?.toDouble();
                  final showMe = myLat != null && myLng != null;

                  final markers = <Marker>[
                    Marker(
                      point: LatLng(o.deliveryLat!, o.deliveryLng!),
                      width: 36, height: 36,
                      child: const Icon(Icons.location_on_rounded, color: _kOrange, size: 36),
                    ),
                    if (showMe)
                      Marker(
                        point: LatLng(myLat, myLng),
                        width: 32, height: 32,
                        child: const Icon(Icons.two_wheeler_rounded, color: _kBlue, size: 28),
                      ),
                  ];

                  return Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: SizedBox(
                      height: 180,
                      child: Stack(children: [
                        FlutterMap(
                          mapController: _trackingMapController,
                          options: MapOptions(
                            initialCenter: LatLng(o.deliveryLat!, o.deliveryLng!),
                            initialZoom: 15,
                            initialCameraFit: showMe
                                ? CameraFit.bounds(
                              bounds: LatLngBounds.fromPoints([
                                LatLng(o.deliveryLat!, o.deliveryLng!),
                                LatLng(myLat, myLng),
                              ]),
                              padding: const EdgeInsets.all(48),
                            )
                                : null,
                            interactionOptions: InteractionOptions(
                              flags: showMe ? InteractiveFlag.all : InteractiveFlag.none,
                            ),
                          ),
                          children: [
                            // OpenStreetMap raster tiles — see MapUtils
                            // (free, no API key; failed tiles are dropped
                            // gracefully so markers stay visible).
                            MapUtils.tileLayer(),
                            MarkerLayer(markers: markers),
                            MapUtils.attributionWidget(),
                          ],
                        ),
                        Positioned(
                          left: 10, bottom: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                            child: const Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.location_on_rounded, color: _kOrange, size: 14),
                              SizedBox(width: 4),
                              Text('Customer', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            ]),
                          ),
                        ),
                        // Live-location off (permission denied / GPS off) —
                        // the map still works, it just can't plot "Me".
                        if (!showMe)
                          Positioned(
                            top: 8, left: 8, right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(8)),
                              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(Icons.location_disabled_rounded, color: Colors.white, size: 13),
                                SizedBox(width: 5),
                                Flexible(child: Text('Your live location isn\'t showing — enable location to share it',
                                    style: TextStyle(fontSize: 10, color: Colors.white))),
                              ]),
                            ),
                          ),
                        if (showMe)
                          Positioned(
                            right: 10, bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(color: _kBlueLight, borderRadius: BorderRadius.circular(8)),
                              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(Icons.two_wheeler_rounded, color: _kBlue, size: 14),
                                SizedBox(width: 4),
                                Text('Me', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _kBlue)),
                              ]),
                            ),
                          ),
                      ]),
                    ),
                  );
                },
              ),
            ),

          // ── Order Items ──
          _sectionCard(AppStrings.of(context, 'order_items'), Icons.receipt_long_rounded, [
            ...o.items.asMap().entries.map((entry) {
              final item = entry.value;
              final isUrl = (item['emoji'] ?? '').toString().startsWith('http');
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  // Image
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 54, height: 54,
                      child: isUrl
                          ? Image.network(item['emoji'] ?? '', fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                              color: _kOrangeLight,
                              child: const Icon(Icons.fastfood_rounded, color: _kOrange, size: 26)))
                          : Container(color: _kOrangeLight,
                          child: Center(child: Text(item['emoji'] ?? '🍽️',
                              style: const TextStyle(fontSize: 26)))),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Details
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(item['name'] ?? '',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text('${AppStrings.of(context, 'quantity')}: ${item['quantity']}',
                          style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    ]),
                  ),
                  // Price
                  Text('₹${item['price']}',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w800, color: _kOrange)),
                ]),
              );
            }),

            const Divider(height: 20),

            // Bill breakdown — figures are backed out of the customer's
            // total, never added on top of it.
            Builder(builder: (_) {
              final items = o.itemsSubtotal;
              final total = o.totalAmount;
              final taxesFees = o.includedTaxesAndFees;
              return Column(children: [
                if (items > 0)
                  _billRow('Items subtotal', '₹${items.toStringAsFixed(2)}'),
                if (items > 0 && taxesFees.abs() >= 0.01)
                  _billRow(
                    taxesFees >= 0 ? 'Taxes & fees (incl.)' : 'Discount (incl.)',
                    '₹${taxesFees.abs().toStringAsFixed(2)}',
                    color: taxesFees >= 0 ? null : _kGreen,
                  ),
                const Divider(height: 16),
                _billRow(
                  o.paymentMethod == 'Cash on Delivery'
                      ? 'Collect from customer'
                      : 'Order total (prepaid)',
                  '₹${total.toStringAsFixed(2)}',
                  bold: true, color: _kOrange, large: true,
                ),
                if (o.paymentMethod != 'Cash on Delivery')
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(children: const [
                      Icon(Icons.check_circle_rounded, size: 14, color: _kGreen),
                      SizedBox(width: 6),
                      Text('Already paid online — collect nothing',
                          style: TextStyle(fontSize: 11, color: _kGreen)),
                    ]),
                  ),
              ]);
            }),
          ]),
          const SizedBox(height: 24),
        ]),
      ),

      // ── Bottom Actions ──
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          border: Border(top: BorderSide(color: isDark ? Colors.white12 : Colors.grey.shade200)),
        ),
        child: _updating
            ? const Center(child: CircularProgressIndicator(color: _kOrange))
            : Column(mainAxisSize: MainAxisSize.min, children: [

          // Cancelled — nothing to do; the customer or restaurant cancelled.
          if (o.status == 5)
            Container(
              width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(color: const Color(0xFFFCEBEB), borderRadius: BorderRadius.circular(12)),
              child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.cancel_rounded, color: _kRed, size: 20),
                SizedBox(width: 8),
                Text('This order was cancelled',
                    style: TextStyle(color: _kRed, fontWeight: FontWeight.w700, fontSize: 14)),
              ]),
            ),

          // Status label
          if (o.status == 2 || o.status == 3)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: _kOrangeLight, borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                o.status == 2
                    ? '🍳 Food is waiting for cook'
                    : !o.reachedRestaurant
                    ? '🏪 Heading to restaurant'
                    : !o.pickedUp
                    ? '⏳ At restaurant — picking up'
                    : !o.reachedCustomer
                    ? '🚴 Heading to customer'
                    : '📍 Arrived — delivering now',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: _kOrange, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),

          // Available order — Reject + Accept
          if (!isMyOrder && o.status == 2)
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: _showRejectDialog,
                icon: const Icon(Icons.cancel_rounded, color: _kRed, size: 18),
                label: const Text('Reject', style: TextStyle(color: _kRed, fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: _kRed, width: 1.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              )),
              const SizedBox(width: 12),
              Expanded(child: ElevatedButton.icon(
                onPressed: () async {
                  setState(() => _updating = true);
                  try {
                    await DeliveryService.acceptOrder(o.id);
                    if (mounted) { _showSnack('Order accepted!', color: _kGreen); Navigator.pop(context); }
                  } catch (e) { if (mounted) _showSnack('Error: $e'); }
                  finally { if (mounted) setState(() => _updating = false); }
                },
                icon: const Icon(Icons.check_circle_rounded, size: 18),
                label: const Text('Accept', style: TextStyle(fontWeight: FontWeight.w700)),
                style: ElevatedButton.styleFrom(backgroundColor: _kGreen,
                    foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), elevation: 0),
              )),
            ]),

          // ✅ NEW — after Accept, the partner must confirm they've reached
          // the restaurant before Mark Delivered becomes available. This
          // is what notifies the customer "delivery partner reached the
          // restaurant" (via Cloud Functions watching reachedRestaurant).
          if (isMyOrder && o.status == 3 && !o.reachedRestaurant)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _updating ? null : () async {
                  setState(() => _updating = true);
                  try {
                    await DeliveryService.markReachedRestaurant(o.id);
                    if (mounted) _showSnack('Marked as reached — customer notified!', color: _kGreen);
                  } catch (e) {
                    if (mounted) _showSnack('Error: $e');
                  } finally {
                    if (mounted) setState(() => _updating = false);
                  }
                },
                icon: const Icon(Icons.storefront_rounded, size: 18),
                label: Text(AppStrings.of(context, 'reached_restaurant_btn'), style: const TextStyle(fontWeight: FontWeight.w700)),
                style: ElevatedButton.styleFrom(backgroundColor: _kOrange,
                    foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), elevation: 0),
              ),
            ),

          // ✅ NEW — once at the restaurant, confirm food picked up before
          // heading to the customer. Notifies "Order Picked Up!" and
          // stamps pickedUpAt (used by the 5-minute reminder function).
          if (isMyOrder && o.status == 3 && o.reachedRestaurant && !o.pickedUp)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _updating ? null : () async {
                  setState(() => _updating = true);
                  try {
                    await DeliveryService.markPickedUp(o.id);
                    if (mounted) _showSnack('Marked as picked up — customer notified!', color: _kGreen);
                  } catch (e) {
                    if (mounted) _showSnack('Error: $e');
                  } finally {
                    if (mounted) setState(() => _updating = false);
                  }
                },
                icon: const Icon(Icons.shopping_bag_rounded, size: 18),
                label: Text(AppStrings.of(context, 'picked_up_btn'), style: const TextStyle(fontWeight: FontWeight.w700)),
                style: ElevatedButton.styleFrom(backgroundColor: _kOrange,
                    foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), elevation: 0),
              ),
            ),

          // ✅ NEW — once at the customer's location, confirm arrival
          // before Mark Delivered appears. Notifies "Delivery Partner
          // Has Arrived!".
          if (isMyOrder && o.status == 3 && o.pickedUp && !o.reachedCustomer)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _updating ? null : () async {
                  setState(() => _updating = true);
                  try {
                    await DeliveryService.markReachedCustomer(o.id);
                    if (mounted) _showSnack('Marked as arrived — customer notified!', color: _kGreen);
                  } catch (e) {
                    if (mounted) _showSnack('Error: $e');
                  } finally {
                    if (mounted) setState(() => _updating = false);
                  }
                },
                icon: const Icon(Icons.location_on_rounded, size: 18),
                label: Text(AppStrings.of(context, 'reached_location_btn'), style: const TextStyle(fontWeight: FontWeight.w700)),
                style: ElevatedButton.styleFrom(backgroundColor: _kOrange,
                    foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), elevation: 0),
              ),
            ),

          // My order — Call + Mark Delivered (only after reaching the customer)
          if (isMyOrder && o.status == 3 && o.reachedCustomer)
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: () => _call(o.userPhone),
                icon: const Icon(Icons.call_rounded, color: _kGreen, size: 18),
                label: const Text('Call Customer', style: TextStyle(color: _kGreen, fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: _kGreen, width: 1.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              )),
              const SizedBox(width: 12),
              Expanded(child: ElevatedButton.icon(
                onPressed: o.status == 4 ? null : _markDelivered,
                icon: const Icon(Icons.check_circle_rounded, size: 18),
                label: Text(AppStrings.of(context, 'mark_delivered_btn'), style: const TextStyle(fontWeight: FontWeight.w700)),
                style: ElevatedButton.styleFrom(backgroundColor: _kOrange,
                    foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), elevation: 0),
              )),
            ]),

          // Delivered
          if (o.status == 4)
            Container(
              width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(color: _kGreenLight, borderRadius: BorderRadius.circular(12)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.check_circle_rounded, color: _kGreen, size: 20),
                const SizedBox(width: 8),
                Text(AppStrings.of(context, 'order_delivered_success'),
                    style: const TextStyle(color: _kGreen, fontWeight: FontWeight.w700, fontSize: 14)),
              ]),
            ),
        ]),
      ),
    );
      },
    );
  }

  Widget _sectionCard(String title, IconData icon, List<Widget> children) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity, padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: isDark ? const Color(0xFF1E1E1E) : Colors.white, borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05), blurRadius: 8, offset: const Offset(0, 2))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: _kOrange, size: 18),
          const SizedBox(width: 8),
          Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF1A1A1A))),
        ]),
        const SizedBox(height: 14),
        ...children,
      ]),
    );
  }

  Widget _actionBtn(IconData icon, String label, Color color, Color bg, VoidCallback onTap) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
          child: Column(children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
          ]),
        ),
      );

  Widget _billRow(String label, String value, {bool bold = false, Color? color, bool large = false}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultColor = isDark ? Colors.white : const Color(0xFF1A1A1A);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Text(label, style: TextStyle(
            fontSize: large ? 14 : 13,
            fontWeight: bold ? FontWeight.w700 : FontWeight.normal,
            color: color ?? defaultColor)),
        const Spacer(),
        Text(value, style: TextStyle(
            fontSize: large ? 15 : 13,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            color: color ?? defaultColor)),
      ]),
    );
  }
}