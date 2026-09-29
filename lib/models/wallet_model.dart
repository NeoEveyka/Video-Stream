class WalletModel {
  final String userId;
  final double balance;
  final double totalEarnings;
  final double totalWithdrawn;
  final DateTime updatedAt;

  WalletModel({
    required this.userId,
    this.balance = 0.0,
    this.totalEarnings = 0.0,
    this.totalWithdrawn = 0.0,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'balance': balance,
      'totalEarnings': totalEarnings,
      'totalWithdrawn': totalWithdrawn,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory WalletModel.fromMap(Map<String, dynamic>? map, String userId) {
    if (map == null) {
      return WalletModel(userId: userId, updatedAt: DateTime.now());
    }
    DateTime parsedDate;
    final rawDate = map['updated_at'] ?? map['updatedAt'];
    if (rawDate is String) {
      parsedDate = DateTime.tryParse(rawDate) ?? DateTime.now();
    } else {
      parsedDate = DateTime.now();
    }

    return WalletModel(
      userId: userId,
      balance: (map['balance'] as num?)?.toDouble() ?? 0.0,
      totalEarnings: ((map['total_earnings'] ?? map['totalEarnings']) as num?)?.toDouble() ?? 0.0,
      totalWithdrawn: ((map['total_withdrawn'] ?? map['totalWithdrawn']) as num?)?.toDouble() ?? 0.0,
      updatedAt: parsedDate,
    );
  }

  WalletModel copyWith({
    String? userId,
    double? balance,
    double? totalEarnings,
    double? totalWithdrawn,
    DateTime? updatedAt,
  }) {
    return WalletModel(
      userId: userId ?? this.userId,
      balance: balance ?? this.balance,
      totalEarnings: totalEarnings ?? this.totalEarnings,
      totalWithdrawn: totalWithdrawn ?? this.totalWithdrawn,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class WalletTransactionModel {
  final String id;
  final String userId;
  final double amount;
  final String type; // 'topup', 'purchase', 'sale_earning', 'withdrawal', 'admin_credit'
  final String title;
  final String description;
  final String status; // 'success', 'pending', 'rejected'
  final DateTime createdAt;

  WalletTransactionModel({
    required this.id,
    required this.userId,
    required this.amount,
    required this.type,
    required this.title,
    this.description = '',
    this.status = 'success',
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'amount': amount,
      'type': type,
      'title': title,
      'description': description,
      'status': status,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory WalletTransactionModel.fromMap(Map<String, dynamic> map, String docId) {
    DateTime parsedDate;
    final rawCreated = map['created_at'] ?? map['createdAt'];
    if (rawCreated is String) {
      parsedDate = DateTime.tryParse(rawCreated) ?? DateTime.now();
    } else {
      parsedDate = DateTime.now();
    }

    return WalletTransactionModel(
      id: docId,
      userId: (map['user_id'] ?? map['userId'] ?? '').toString(),
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      type: map['type']?.toString() ?? 'topup',
      title: map['title']?.toString() ?? 'Transaction',
      description: map['description']?.toString() ?? '',
      status: map['status']?.toString() ?? 'success',
      createdAt: parsedDate,
    );
  }

  String get formattedDate {
    return "${createdAt.day.toString().padLeft(2, '0')}/${createdAt.month.toString().padLeft(2, '0')}/${createdAt.year} ${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}";
  }
}

class WithdrawalRequestModel {
  final String id;
  final String userId;
  final String userName;
  final String userEmail;
  final double amount;
  final String upiId;
  final String bankDetails;
  final String accountHolderName;
  final String bankName;
  final String accountNumber;
  final String ifscCode;
  final String status; // 'pending', 'approved', 'rejected'
  final String rejectionReason;
  final String? transactionHash;
  final DateTime createdAt;
  final DateTime? processedAt;

  WithdrawalRequestModel({
    required this.id,
    required this.userId,
    required this.userName,
    required this.userEmail,
    required this.amount,
    required this.upiId,
    this.bankDetails = '',
    this.accountHolderName = '',
    this.bankName = '',
    this.accountNumber = '',
    this.ifscCode = '',
    this.status = 'pending',
    this.rejectionReason = '',
    this.transactionHash,
    required this.createdAt,
    this.processedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'userName': userName,
      'userEmail': userEmail,
      'amount': amount,
      'upiId': upiId,
      'bankDetails': bankDetails,
      'accountHolderName': accountHolderName,
      'bankName': bankName,
      'accountNumber': accountNumber,
      'ifscCode': ifscCode,
      'status': status,
      'rejectionReason': rejectionReason,
      'createdAt': createdAt.toIso8601String(),
      'processedAt': processedAt?.toIso8601String(),
    };
  }

  factory WithdrawalRequestModel.fromMap(Map<String, dynamic> map, String docId) {
    DateTime parsedCreatedAt;
    final rawCreated = map['created_at'] ?? map['createdAt'];
    if (rawCreated is String) {
      parsedCreatedAt = DateTime.tryParse(rawCreated) ?? DateTime.now();
    } else {
      parsedCreatedAt = DateTime.now();
    }

    DateTime? parsedProcessedAt;
    final rawProcessed = map['processed_at'] ?? map['processedAt'];
    if (rawProcessed is String) {
      parsedProcessedAt = DateTime.tryParse(rawProcessed);
    }

    return WithdrawalRequestModel(
      id: docId,
      userId: (map['user_id'] ?? map['userId'] ?? '').toString(),
      userName: (map['user_name'] ?? map['userName'] ?? 'User').toString(),
      userEmail: (map['user_email'] ?? map['userEmail'] ?? '').toString(),
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      upiId: (map['upi_id'] ?? map['upiId'] ?? '').toString(),
      bankDetails: (map['bank_details'] ?? map['bankDetails'] ?? '').toString(),
      accountHolderName: (map['account_holder_name'] ?? map['accountHolderName'] ?? '').toString(),
      bankName: (map['bank_name'] ?? map['bankName'] ?? '').toString(),
      accountNumber: (map['account_number'] ?? map['accountNumber'] ?? '').toString(),
      ifscCode: (map['ifsc_code'] ?? map['ifscCode'] ?? '').toString(),
      status: (map['status'] ?? 'pending').toString(),
      rejectionReason: (map['rejection_reason'] ?? map['rejectionReason'] ?? '').toString(),
      transactionHash: (map['transaction_hash'] ?? map['transactionHash'])?.toString(),
      createdAt: parsedCreatedAt,
      processedAt: parsedProcessedAt,
    );
  }

  double get platformFee => amount * 0.15;
  double get netReceived => amount * 0.85;

  String get formattedPayoutTarget {
    if (upiId.isNotEmpty) {
      return "UPI: $upiId";
    } else if (accountNumber.isNotEmpty) {
      return "$bankName ($accountNumber)";
    } else if (bankDetails.isNotEmpty) {
      return bankDetails;
    }
    return "N/A";
  }

  String get formattedDate {
    return "${createdAt.day.toString().padLeft(2, '0')}/${createdAt.month.toString().padLeft(2, '0')}/${createdAt.year} ${createdAt.hour.toString().padLeft(2, '0')}:${createdAt.minute.toString().padLeft(2, '0')}";
  }

  WithdrawalRequestModel copyWith({
    String? id,
    String? userId,
    String? userName,
    String? userEmail,
    double? amount,
    String? upiId,
    String? bankDetails,
    String? accountHolderName,
    String? bankName,
    String? accountNumber,
    String? ifscCode,
    String? status,
    String? rejectionReason,
    String? transactionHash,
    DateTime? createdAt,
    DateTime? processedAt,
  }) {
    return WithdrawalRequestModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      userEmail: userEmail ?? this.userEmail,
      amount: amount ?? this.amount,
      upiId: upiId ?? this.upiId,
      bankDetails: bankDetails ?? this.bankDetails,
      accountHolderName: accountHolderName ?? this.accountHolderName,
      bankName: bankName ?? this.bankName,
      accountNumber: accountNumber ?? this.accountNumber,
      ifscCode: ifscCode ?? this.ifscCode,
      status: status ?? this.status,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      transactionHash: transactionHash ?? this.transactionHash,
      createdAt: createdAt ?? this.createdAt,
      processedAt: processedAt ?? this.processedAt,
    );
  }
}
