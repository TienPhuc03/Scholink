import 'dart:async';
import '../../core/errors/failures.dart';
import '../../core/errors/result.dart';
import '../../core/viewmodels/base_viewmodel.dart';
import 'wallet_model.dart';
import 'wallet_repository.dart';

class WalletViewModel extends BaseViewModel {
  final WalletRepository _repository;

  WalletModel? _wallet;
  EntitlementModel _entitlements = const EntitlementModel();
  TopupOrderModel? _activeOrder;
  bool _isPolling = false;
  bool _isActionLoading = false;
  bool _disposed = false;
  Timer? _pollingTimer;
  String? _actionMessage;
  String? _actionError;

  WalletModel? get wallet => _wallet;
  EntitlementModel get entitlements => _entitlements;
  bool get hasPlus => _entitlements.hasPlus;
  bool get hasVerificationBadge => _entitlements.hasVerificationBadge;
  bool get hasOpportunityBoost => _entitlements.hasOpportunityBoost;
  bool isSkuActive(String skuCode) => _entitlements.activeSkus.contains(skuCode);

  DateTime? getSkuExpiry(String skuCode) {
    if (skuCode == 'PLUS_1_MONTH' || skuCode == 'PLUS_1_YEAR') {
      return _entitlements.plusExpiresAt;
    }
    return null;
  }

  TopupOrderModel? get activeOrder => _activeOrder;
  bool get isPolling => _isPolling;
  bool get isActionLoading => _isActionLoading;
  bool get isBusy => isLoading || _isActionLoading;
  String? get actionMessage => _actionMessage;

  @override
  String? get errorMessage => _actionError ?? super.errorMessage;

  static const List<SkuItem> availableSkus = <SkuItem>[
    SkuItem(
      skuCode: 'PLUS_1_MONTH',
      name: 'Scholink Plus (1 Tháng)',
      priceVnd: 49000,
      description: 'Xuất Passport CV không watermark, mở khóa toàn bộ cơ hội học bổng.',
      badge: 'Phổ biến nhất',
    ),
    SkuItem(
      skuCode: 'PLUS_1_YEAR',
      name: 'Scholink Plus VIP (1 Năm)',
      priceVnd: 499000,
      description: 'Tiết kiệm 20%, ưu tiên nhắc hạn deadline độc quyền và hỗ trợ 1-1.',
      badge: 'Tiết kiệm 20%',
    ),
    SkuItem(
      skuCode: 'VERIFICATION_BADGE',
      name: 'Huy Hiệu Xác Minh Học Thuật',
      priceVnd: 29000,
      description: 'Tích xanh chứng nhận hồ sơ đạt chuẩn và đã xác thực học vấn.',
      badge: 'Tích Xanh',
    ),
  ];

  /// Student-facing SKUs; VERIFICATION_BADGE is hidden once already owned.
  List<SkuItem> get offeredSkus => availableSkus.where((SkuItem sku) {
        if (sku.skuCode == 'VERIFICATION_BADGE' &&
            (hasVerificationBadge || isSkuActive('VERIFICATION_BADGE'))) {
          return false;
        }
        return true;
      }).toList();

  WalletViewModel({required WalletRepository repository}) : _repository = repository;

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> loadWallet() async {
    if (_disposed) return;
    _actionError = null;
    if (_wallet == null) {
      setLoading();
    }

    final Result<WalletModel, Failure> result = await _repository.getMyWallet();
    if (_disposed) return;
    final Result<EntitlementModel, Failure> entResult = await _repository.getEntitlements();
    if (_disposed) return;

    entResult.fold(
      onSuccess: (EntitlementModel data) {
        _entitlements = data;
      },
      onFailure: (_) {},
    );

    result.fold(
      onSuccess: (WalletModel data) {
        _wallet = data;
        setSuccess();
      },
      onFailure: (Failure failure) {
        if (_wallet == null) {
          setError(failure.message);
        } else {
          // Keep the already loaded wallet visible on a failed refresh.
          _actionError = failure.message;
          _safeNotify();
        }
      },
    );
  }

  Future<TopupOrderModel?> createTopup(int amountVnd, {String provider = 'PAYOS'}) async {
    if (_disposed || _isActionLoading) return null;
    _isActionLoading = true;
    _actionMessage = null;
    _actionError = null;
    _safeNotify();

    final Result<TopupOrderModel, Failure> result = await _repository.createTopupOrder(
      amountVnd: amountVnd,
      provider: provider,
    );
    if (_disposed) return null;

    _isActionLoading = false;

    return result.fold(
      onSuccess: (TopupOrderModel order) {
        _activeOrder = order;
        _safeNotify();
        startPolling(order.orderId);
        return order;
      },
      onFailure: (Failure failure) {
        _actionError = failure.message;
        _safeNotify();
        return null;
      },
    );
  }

  void startPolling(String orderId) {
    if (_disposed) return;
    stopPolling();
    _isPolling = true;
    _safeNotify();

    int attempts = 0;
    const int maxAttempts = 60; // 60 * 3s = 3 phút

    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (Timer timer) async {
      if (_disposed) {
        timer.cancel();
        return;
      }
      attempts++;
      if (attempts >= maxAttempts) {
        stopPolling();
        return;
      }

      final Result<TopupOrderModel, Failure> result = await _repository.getOrderStatus(orderId);
      if (_disposed || !_isPolling) return;

      result.fold(
        onSuccess: (TopupOrderModel order) {
          _activeOrder = order;
          if (order.isSucceeded) {
            stopPolling();
            _actionError = null;
            _actionMessage = 'Nạp thành công ${order.amountVnd} VND vào ví!';
            unawaited(loadWallet());
          } else if (order.isFailed) {
            stopPolling();
            _actionError = 'Đơn thanh toán đã bị hủy hoặc hết hạn.';
          }
          _safeNotify();
        },
        onFailure: (_) {},
      );
    });
  }

  void stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    if (!_isPolling) return;
    _isPolling = false;
    _safeNotify();
  }

  Future<bool> reconcileActiveOrder(String orderId) async {
    if (_disposed || _isActionLoading) return false;
    _isActionLoading = true;
    _actionMessage = null;
    _actionError = null;
    _safeNotify();

    final Result<TopupOrderModel, Failure> result = await _repository.reconcileOrder(orderId);
    if (_disposed) return false;

    _isActionLoading = false;

    return result.fold(
      onSuccess: (TopupOrderModel order) {
        _activeOrder = order;
        if (order.isSucceeded) {
          stopPolling();
          _actionMessage = 'Nạp thành công ${order.amountVnd} VND vào ví!';
          _safeNotify();
          unawaited(loadWallet());
          return true;
        }
        if (order.isFailed) {
          stopPolling();
          _actionError = 'Đơn thanh toán đã bị hủy hoặc hết hạn.';
        } else {
          _actionMessage =
              'Hệ thống chưa nhận được thanh toán. Vui lòng thử lại sau ít phút.';
        }
        _safeNotify();
        return false;
      },
      onFailure: (Failure failure) {
        _actionError = failure.message;
        _safeNotify();
        return false;
      },
    );
  }

  Future<bool> purchaseSku(String skuCode) async {
    if (_disposed || _isActionLoading) return false;
    _isActionLoading = true;
    _actionMessage = null;
    _actionError = null;
    _safeNotify();

    final Result<Map<String, dynamic>, Failure> result = await _repository.purchaseSku(skuCode);
    if (_disposed) return false;

    _isActionLoading = false;

    return result.fold(
      onSuccess: (Map<String, dynamic> data) {
        _actionMessage = 'Kích hoạt gói dịch vụ thành công!';
        _safeNotify();
        unawaited(loadWallet());
        return true;
      },
      onFailure: (Failure failure) {
        _actionError = failure.message;
        _safeNotify();
        return false;
      },
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _isPolling = false;
    super.dispose();
  }
}
