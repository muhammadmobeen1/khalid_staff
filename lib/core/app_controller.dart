import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'api_client.dart';
import 'helpers.dart';
import 'offline_store.dart';
import 'session_store.dart';

class AppController extends ChangeNotifier {
  final ApiClient api;
  final SessionStore store;
  final OfflineStore offlineStore;
  final Connectivity _connectivity = Connectivity();

  AppController({
    ApiClient? apiClient,
    SessionStore? sessionStore,
    OfflineStore? localStore,
  })  : api = apiClient ?? ApiClient(),
        store = sessionStore ?? SessionStore(),
        offlineStore = localStore ?? OfflineStore();

  bool booting = true;
  bool biometricEnabled = false;

  Future<void> setBiometricEnabled(bool value) async {
    await store.setBiometricEnabled(value);
    biometricEnabled = value;
    notifyListeners();
  }
  bool busy = false;
  bool syncing = false;
  bool online = true;
  String? error;
  String? token;
  Map<String, dynamic>? payload;
  Timer? _gpsTimer;
  bool _maintaining = false;
  bool tracking = false;
  List<Map<String, dynamic>> _offlineQueue = <Map<String, dynamic>>[];
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  bool get signedIn => token != null && payload != null;
  bool get isOffline => !online;
  Map<String, dynamic> get work => Map<String, dynamic>.from(payload?['work'] ?? const {});
  Map<String, dynamic> get profile => Map<String, dynamic>.from(work['profile'] ?? const {});
  List<Map<String, dynamic>> get villages => mapList(work['villages']);
  List<Map<String, dynamic>> get packages => mapList(work['packages']);
  List<Map<String, dynamic>> get complaints => mapList(work['complaints']);
  List<Map<String, dynamic>> get requests => mapList(work['requests']);
  List<Map<String, dynamic>> get expenseRequests => mapList(work['expense_requests']);
  List<Map<String, dynamic>> get assignedAssets => mapList(work['assigned_assets']);
  Map<String, dynamic> get summary => Map<String, dynamic>.from(work['summary'] ?? const {});
  int get pendingApprovalCents => awaitingApprovalCents(
    work['requests'],
    fallback: summary['pending_amount'],
  );
  String get name => '${payload?['name'] ?? profile['name'] ?? 'Staff'}';
  String get photoUrl => '${payload?['photo_url'] ?? ''}';
  bool get sharing => (payload?['sharing'] ?? 0).toString() == '1';

  String get _ownerKey {
    final id = profile['id'] ?? payload?['staff_id'] ?? payload?['id'];
    if (id != null && '$id'.isNotEmpty) return 'id:$id';
    return 'name:${name.trim().toLowerCase()}';
  }

  List<Map<String, dynamic>> get pendingOfflineItems => _offlineQueue
      .where((q) => '${q['owner_key'] ?? ''}' == _ownerKey && '${q['status'] ?? 'pending'}' != 'synced')
      .map((q) => Map<String, dynamic>.from(q))
      .toList();

  int get pendingSyncCount => pendingOfflineItems.where((q) => '${q['status']}' == 'pending').length;
  int get needsReviewCount => pendingOfflineItems.where((q) => '${q['status']}' == 'needs_review').length;

  List<Map<String, dynamic>> get collectionHistory {
    final server = mapList(work['collection_history']);
    final local = pendingOfflineItems
        .map((q) => q['local_receipt'])
        .whereType<Map>()
        .map((r) => Map<String, dynamic>.from(r))
        .toList();
    return [...local, ...server];
  }

  List<Map<String, dynamic>> get bills {
    final source = mapList(work['bills']);
    final paymentCents = <String, int>{};
    for (final q in pendingOfflineItems) {
      if ('${q['status']}' == 'needs_review') continue;
      final data = q['data'];
      if (data is! Map || '${data['kind']}' != 'payment') continue;
      final billId = '${data['bill_id'] ?? ''}';
      if (billId.isEmpty) continue;
      paymentCents[billId] = (paymentCents[billId] ?? 0) + _rupeesToCents('${data['amount'] ?? '0'}');
    }
    return source.map((raw) {
      final b = Map<String, dynamic>.from(raw);
      final billId = '${b['id'] ?? ''}';
      final localPaid = paymentCents[billId] ?? 0;
      if (localPaid > 0) {
        final paid = int.tryParse('${b['paid'] ?? 0}') ?? 0;
        final totalDue = int.tryParse('${b['total_due'] ?? 0}') ?? 0;
        final amount = int.tryParse('${b['amount'] ?? 0}') ?? 0;
        b['paid'] = paid + localPaid;
        b['total_due'] = max(0, (totalDue > 0 ? totalDue : amount - paid) - localPaid);
        b['_offline_payment_pending'] = true;
      }
      b['_offline_request_pending'] = hasPendingOfflineForBill(b['id']);
      return b;
    }).where((b) {
      final totalDue = int.tryParse('${b['total_due'] ?? 0}') ?? 0;
      final amount = int.tryParse('${b['amount'] ?? 0}') ?? 0;
      final paid = int.tryParse('${b['paid'] ?? 0}') ?? 0;
      return totalDue > 0 || amount - paid > 0 || b['_offline_request_pending'] == true;
    }).toList();
  }

  bool hasPendingOfflineForBill(dynamic billId) {
    final id = '$billId';
    return pendingOfflineItems.any((q) {
      if ('${q['status']}' == 'needs_review') return false;
      final data = q['data'];
      return data is Map && '${data['bill_id'] ?? ''}' == id;
    });
  }

  Future<void> initialize() async {
    _offlineQueue = await offlineStore.readQueue();
    token = await store.read();
    if (token != null && token!.isNotEmpty) {
      try {
        biometricEnabled = await store.biometricEnabled();
      } catch (_) {
        biometricEnabled = true;
      }
    }
    final cached = await offlineStore.readSnapshot();
    if (token != null && token!.isNotEmpty && cached != null) payload = cached;

    try {
      final result = await _connectivity.checkConnectivity();
      online = !_isNoConnectivity(result);
      if (token != null && token!.isNotEmpty && online) {
        await _upgradeLegacySession();
        final fresh = await _authorizedPost({'action': 'snapshot'});
        payload = fresh;
        await offlineStore.saveSnapshot(fresh);
        error = null;
        await _syncPendingInternal(refreshAfter: true);
      } else if (token == null || token!.isEmpty) {
        token = null;
      }
    } on ApiException catch (e) {
      if (_isAuthError(e)) {
        token = null;
        payload = null;
        biometricEnabled = false;
        await store.clear();
        await offlineStore.clearSnapshot();
      } else {
        online = false;
        error = null;
      }
    } catch (_) {
      online = false;
      error = null;
    } finally {
      booting = false;
      _listenForConnectivity();
      notifyListeners();
    }
  }

  void _listenForConnectivity() {
    _connectivitySubscription?.cancel();
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((results) async {
      final nowOnline = !_isNoConnectivity(results);
      final changed = online != nowOnline;
      online = nowOnline;
      if (changed) notifyListeners();
      if (nowOnline && signedIn) {
        await maintainSession();
        if (signedIn && online) await syncPending();
      }
    });
  }

  bool _isNoConnectivity(List<ConnectivityResult> results) =>
      results.isEmpty || results.every((r) => r == ConnectivityResult.none);

  bool _isAuthError(ApiException e) =>
      e.status == 401 || ((e.status == 400 || e.status == 403) && e.message.toLowerCase().contains('sign in'));

  bool _isConnectivityError(ApiException e) =>
      e.status == null && e.message.toLowerCase().contains('unable to connect');

  // Auth failures are not connectivity failures: never convert a revoked
  // session into an offline collection or mark already queued items rejected.
  Future<Map<String, dynamic>> _authorizedPost(Map<String, dynamic> data) async {
    final used = token;
    if (used == null || used.isEmpty) throw ApiException('Please sign in again.', 401);
    try {
      final result = await api.post({...data, 'session_token': used});
      if (token != used) {
        throw ApiException('Session changed. Check your receipt history before retrying.', 409);
      }
      return result;
    } on ApiException catch (e) {
      if (_isAuthError(e) && token == used) {
        error = e.message;
        await logout(localOnly: true);
      }
      rethrow;
    }
  }

  // Only used during startup, before new work is submitted. The old token
  // is not discarded until its replacement has been saved securely.
  Future<void> _upgradeLegacySession() async {
    final old = token;
    if (old == null || old.startsWith('kns2_')) return;
    Map<String, dynamic> result;
    try {
      result = await _authorizedPost({'action': 'session_upgrade'});
    } on ApiException catch (e) {
      if (e.status == 400 && e.message.toLowerCase().contains('unknown mobile app action')) return;
      rethrow;
    }
    final replacement = '${result['session_token'] ?? ''}';
    if (!RegExp(r'^kns2_[a-f0-9]{64}$').hasMatch(replacement)) {
      throw ApiException('Server did not return an upgraded staff session.');
    }
    if (token != old) return;
    await store.write(replacement);
    token = replacement;
  }

  // A lightweight authenticated request renews the 90-day inactivity
  // window without reloading the whole billing snapshot every few minutes.
  Future<void> maintainSession() async {
    if (!signedIn || _maintaining || booting) return;
    final current = token;
    if (current == null || !current.startsWith('kns2_')) return;
    _maintaining = true;
    try {
      if (!online && _isNoConnectivity(await _connectivity.checkConnectivity())) return;
      if (token != current) return;
      await _authorizedPost({'action': 'session_ping'});
      if (!online && token == current) {
        online = true;
        notifyListeners();
        await syncPending();
      }
    } on ApiException catch (e) {
      if (_isConnectivityError(e) && token == current) {
        online = false;
        notifyListeners();
      }
    } catch (_) {
      // A transient connectivity plugin failure must not clear a valid session.
    } finally {
      _maintaining = false;
    }
  }

  Future<bool> login(String username, String password) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      final data = await api.post({
        'action': 'login',
        'username': username.trim(),
        'password': password,
      });
      final issued = '${data['session_token'] ?? ''}';
      if (issued.isEmpty) throw ApiException('Server did not issue an app session.');
      token = issued;
      payload = data;
      online = true;
      await store.write(issued);
      await offlineStore.saveSnapshot(Map<String, dynamic>.from(data)..remove('session_token'));
      await syncPending();
      return true;
    } on ApiException catch (e) {
      error = e.message;
      if (_isConnectivityError(e)) online = false;
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    if (token == null) return;
    if (!online) {
      error = null;
      notifyListeners();
      return;
    }
    try {
      await _syncPendingInternal(refreshAfter: false);
      if (token == null) return;
      final fresh = await _authorizedPost({'action': 'snapshot'});
      payload = fresh;
      await offlineStore.saveSnapshot(fresh);
      error = null;
      online = true;
    } on ApiException catch (e) {
      if (_isConnectivityError(e)) {
        online = false;
        error = null;
      } else {
        error = e.message;
        if (_isAuthError(e) && token != null) await logout(localOnly: true);
      }
    }
    notifyListeners();
  }

  Future<Map<String, dynamic>> action(String action, [Map<String, dynamic> extra = const {}]) async {
    if (token == null) throw ApiException('Please sign in again.');
    if (!online) throw ApiException('This action needs internet. Your downloaded bills and offline collections are still available.');
    final data = await _authorizedPost({'action': action, ...extra});
    if (data['work'] != null) {
      payload = data;
      await offlineStore.saveSnapshot(Map<String, dynamic>.from(data)..remove('session_token'));
    }
    notifyListeners();
    return data;
  }

  Future<Map<String, dynamic>> submitRequest(Map<String, dynamic> data) async {
    return action('submit_request', {'request_key': requestKey(), ...data});
  }

  Future<Map<String, dynamic>> submitOfflineCapableRequest(
    Map<String, dynamic> data, {
    Map<String, dynamic>? bill,
    String? packageName,
  }) async {
    if (token == null) throw ApiException('Please sign in again.');
    final stableKey = requestKey();
    final submittingToken = token;
    final submittingOwner = _ownerKey;

    if (online) {
      try {
        final result = await _authorizedPost({
          'action': 'submit_request',
          'request_key': stableKey,
          ...data,
        });
        if (result['work'] != null) {
          payload = result;
          await offlineStore.saveSnapshot(result);
        }
        notifyListeners();
        return result;
      } on ApiException catch (e) {
        if (!_isConnectivityError(e)) rethrow;
        online = false;
      }
    }

    if (token != submittingToken) {
      throw ApiException('Session changed. Check your receipt history before retrying.', 409);
    }
    final localReceipt = bill == null ? null : _buildLocalReceipt(data, bill, packageName: packageName);
    final item = <String, dynamic>{
      'local_id': 'OFF-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(999999)}',
      'owner_key': submittingOwner,
      'request_key': stableKey,
      'kind': '${data['kind'] ?? ''}',
      'data': Map<String, dynamic>.from(data),
      'created_at': DateTime.now().toIso8601String(),
      'status': 'pending',
      'last_error': '',
      if (localReceipt != null) 'local_receipt': localReceipt,
    };
    _offlineQueue.add(item);
    await offlineStore.saveQueue(_offlineQueue);
    error = null;
    notifyListeners();
    return {
      'ok': true,
      'offline_queued': true,
      'local_id': item['local_id'],
      if (localReceipt != null) 'local_receipt': localReceipt,
    };
  }

  Map<String, dynamic> _buildLocalReceipt(
    Map<String, dynamic> data,
    Map<String, dynamic> bill, {
    String? packageName,
  }) {
    final isPackage = '${data['kind']}' == 'package_upgrade';
    final amountCents = _rupeesToCents('${isPackage ? data['new_amount'] : data['amount'] ?? '0'}');
    final billAmount = int.tryParse('${bill['amount'] ?? 0}') ?? 0;
    final paid = int.tryParse('${bill['paid'] ?? 0}') ?? 0;
    final currentBill = max(0, billAmount - paid);
    final previousBalance = int.tryParse('${bill['previous_balance'] ?? 0}') ?? 0;
    final previousPending = int.tryParse('${bill['previous_pending'] ?? 0}') ?? 0;
    final totalDue = int.tryParse('${bill['total_due'] ?? 0}') ?? (currentBill + previousBalance + previousPending);
    final receiptStamp = DateTime.now().millisecondsSinceEpoch.toString();
    final receiptCustomerName = '${data['customer_name'] ?? bill['name'] ?? ''}'.trim();
    final payloadData = <String, dynamic>{
      ...data,
      'amount': amountCents,
      'month': bill['month'],
      'name': receiptCustomerName,
      if (isPackage) 'package_upgrade': true,
      if (isPackage) 'new_package': packageName ?? '',
      'previous_balance': previousBalance,
      'previous_balance_month': bill['previous_balance_month'] ?? '',
      'previous_pending': previousPending,
      'current_bill': currentBill,
      'total_due_before': totalDue,
    };
    return <String, dynamic>{
      'id': -DateTime.now().millisecondsSinceEpoch,
      'receipt_no': 'R${receiptStamp.substring(max(0, receiptStamp.length - 9))}',
      'status': 'Pending',
      'customer_name': receiptCustomerName,
      'collector_name': name,
      'village': bill['village'] ?? '',
      'created_at': DateTime.now().toIso8601String(),
      'previous_balance': previousBalance,
      'previous_balance_month': bill['previous_balance_month'] ?? '',
      'previous_pending': previousPending,
      'current_bill': currentBill,
      'total_due_before': totalDue,
      'provisional_balance': max(0, totalDue - amountCents),
      'payload': payloadData,
    };
  }

  int _rupeesToCents(String value) {
    final parsed = double.tryParse(value.trim()) ?? 0;
    return (parsed * 100).round();
  }

  Future<void> syncPending() async {
    if (!signedIn || syncing) return;
    final result = await _connectivity.checkConnectivity();
    online = !_isNoConnectivity(result);
    if (!online) {
      notifyListeners();
      return;
    }
    await _syncPendingInternal(refreshAfter: true);
  }

  Future<void> _syncPendingInternal({required bool refreshAfter}) async {
    if (token == null || syncing) return;
    final syncingToken = token;
    final mine = _offlineQueue.where((q) =>
        '${q['owner_key'] ?? ''}' == _ownerKey && '${q['status'] ?? 'pending'}' == 'pending').toList();
    if (mine.isEmpty) return;
    syncing = true;
    notifyListeners();
    var submittedAny = false;
    try {
      for (final item in mine) {
        if (token != syncingToken) break;
        final data = item['data'];
        if (data is! Map) continue;
        try {
          await _authorizedPost({
            'action': 'submit_request',
            'request_key': '${item['request_key']}',
            ...Map<String, dynamic>.from(data),
          });
          _offlineQueue.remove(item);
          submittedAny = true;
          await offlineStore.saveQueue(_offlineQueue);
        } on ApiException catch (e) {
          if (_isAuthError(e) || e.status == 409) {
            // Do not mark a financial request as rejected because its
            // authentication failed. Retain the same request key for retry.
            break;
          }
          if (_isConnectivityError(e)) {
            online = false;
            break;
          }
          item['status'] = 'needs_review';
          item['last_error'] = e.message;
          await offlineStore.saveQueue(_offlineQueue);
        } catch (_) {
          online = false;
          break;
        }
      }
      if (refreshAfter && online && submittedAny && token == syncingToken) {
        try {
          final fresh = await _authorizedPost({'action': 'snapshot'});
          payload = fresh;
          await offlineStore.saveSnapshot(fresh);
        } on ApiException catch (e) {
          if (_isConnectivityError(e)) online = false;
        }
      }
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  Future<Map<String, dynamic>> submitExpense(Map<String, dynamic> data) async {
    return action('expense_submit', data);
  }

  Future<void> logout({bool localOnly = false}) async {
    _gpsTimer?.cancel();
    _gpsTimer = null;
    tracking = false;
    if (!localOnly && token != null && online) {
      try {
        await api.post({'action': 'logout', 'session_token': token});
      } catch (_) {}
    }
    token = null;
    payload = null;
    biometricEnabled = false;
    await store.clear();
    await offlineStore.clearSnapshot();
    notifyListeners();
  }

  Future<void> startDuty() async {
    error = null;
    notifyListeners();
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw ApiException('Location permission is required to start duty.');
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw ApiException('Turn on phone location/GPS and retry.');
    }
    await action('start');
    tracking = true;
    await _sendLocation();
    _gpsTimer?.cancel();
    _gpsTimer = Timer.periodic(const Duration(seconds: 30), (_) => _sendLocation());
    notifyListeners();
  }

  Future<void> stopDuty() async {
    _gpsTimer?.cancel();
    _gpsTimer = null;
    tracking = false;
    await action('stop');
    notifyListeners();
  }

  Future<void> _sendLocation() async {
    if (!tracking || token == null || !online) return;
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      await action('location', {
        'latitude': pos.latitude,
        'longitude': pos.longitude,
        'accuracy': pos.accuracy,
      });
    } catch (e) {
      if (e is ApiException && _isConnectivityError(e)) {
        online = false;
        error = null;
      } else {
        error = e is ApiException ? e.message : 'Unable to update duty location.';
      }
      notifyListeners();
    }
  }

  Future<void> updateProfilePhoto(XFile file) async {
    final bytes = await file.readAsBytes();
    if (bytes.length > 8 * 1024 * 1024) throw ApiException('Choose an image smaller than 8 MB.');
    final decoded = img.decodeImage(bytes);
    if (decoded == null) throw ApiException('Unable to read this image.');
    final square = img.copyResizeCropSquare(decoded, size: 360);
    final jpg = Uint8List.fromList(img.encodeJpg(square, quality: 86));
    final dataUrl = 'data:image/jpeg;base64,${base64Encode(jpg)}';
    await action('profile_photo', {'image': dataUrl});
  }

  Future<void> removeProfilePhoto() => action('remove_photo');

  @override
  void dispose() {
    _gpsTimer?.cancel();
    _connectivitySubscription?.cancel();
    super.dispose();
  }
}
