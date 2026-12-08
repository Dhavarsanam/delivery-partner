import 'package:cloud_firestore/cloud_firestore.dart';

class PartnerModel {
  final String uid;
  final String name;
  final String email;
  final String phone;
  final String area;
  final double rating;
  final bool isOnline;
  final int totalDeliveries;
  final double totalEarnings;
  final double totalCollections;
  final int collectionCount;
  final DateTime? createdAt;
  // ✅ NEW — bank details for weekly manual salary payout
  final String bankAccountNumber;
  final String bankIfscCode;
  final String bankAccountHolderName;

  PartnerModel({
    required this.uid,
    required this.name,
    required this.email,
    required this.phone,
    required this.area,
    this.rating = 5.0,
    this.isOnline = false,
    this.totalDeliveries = 0,
    this.totalEarnings = 0.0,
    this.totalCollections = 0.0,
    this.collectionCount = 0,
    this.createdAt,
    this.bankAccountNumber = '',
    this.bankIfscCode = '',
    this.bankAccountHolderName = '',
  });

  factory PartnerModel.fromFirestore(Map<String, dynamic> d, String uid) =>
      PartnerModel(
        uid:              uid,
        name:             d['name'] ?? '',
        email:            d['email'] ?? '',
        phone:            d['phone'] ?? '',
        area:             d['area'] ?? '',
        rating:           (d['rating'] ?? 5.0).toDouble(),
        isOnline:         d['isOnline'] ?? false,
        totalDeliveries:  d['totalDeliveries'] ?? 0,
        totalEarnings:    (d['totalEarnings'] ?? 0.0).toDouble(),
        totalCollections: (d['totalCollections'] ?? 0.0).toDouble(),
        collectionCount:  d['collectionCount'] ?? 0,
        createdAt:        (d['createdAt'] as Timestamp?)?.toDate(),
        bankAccountNumber:      d['bankAccountNumber'] ?? '',
        bankIfscCode:           d['bankIfscCode'] ?? '',
        bankAccountHolderName:  d['bankAccountHolderName'] ?? '',
      );

  Map<String, dynamic> toJson() => {
    'uid':              uid,
    'name':             name,
    'email':            email,
    'phone':            phone,
    'area':             area,
    'rating':           rating,
    'isOnline':         isOnline,
    'totalDeliveries':  totalDeliveries,
    'totalEarnings':    totalEarnings,
    'totalCollections': totalCollections,
    'collectionCount':  collectionCount,
    'bankAccountNumber':     bankAccountNumber,
    'bankIfscCode':          bankIfscCode,
    'bankAccountHolderName': bankAccountHolderName,
  };
}