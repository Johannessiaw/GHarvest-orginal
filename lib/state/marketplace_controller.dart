import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/marketplace_models.dart';
import '../services/backend_api_service.dart';

/// The main view state for the marketplace.
enum MarketStep {
  home,
  list,
  productDetail,
  cart,
  checkout,
  orders,
  buyCategories,
  sell,
}

/// Result of a successful purchase.
class PurchaseTxn {
  final double amountGhc;
  final String paymentMethod;
  final String orderId;

  PurchaseTxn({
    required this.amountGhc,
    required this.paymentMethod,
    required this.orderId,
  });
}

/// View model for the checkout summary.
class CheckoutSummary {
  final double subtotal;
  final double escrowFee;
  final double total;

  const CheckoutSummary({
    required this.subtotal,
    required this.escrowFee,
    required this.total,
  });
}

/// Central state controller for the marketplace module.
class MarketplaceController extends ChangeNotifier {
  MarketplaceController() {
    _restoreLocalData();
    refreshSharedListings();
  }

  static const _listingsKey = 'gharvest_marketplace_listings';
  static const _ordersKey = 'gharvest_marketplace_orders';
  static const _moderatedCategoriesKey = 'gharvest_moderated_categories';
  static const _hiddenListingsKey = 'gharvest_hidden_listings';

  MarketStep step = MarketStep.home;
  String searchQuery = '';
  String selectedCategory = 'all';
  MarketplaceItem? selectedItem;
  final List<CartItem> _cart = [];
  final List<Order> _orderHistory = [];
  final List<MarketplaceItem> _userListings = [];
  final List<MarketplaceItem> _sharedListings = [];
  final Map<String, String> _moderatedCategories = {};
  final Set<String> _hiddenListingIds = {};
  String? listingSyncError;
  final GHarvestBackendApi _marketplaceApi = GHarvestBackendApi();

  static const double escrowFeeRate = 0.045; // 4.5% GHarvest commission

  @override
  void dispose() {
    _marketplaceApi.dispose();
    super.dispose();
  }

  // ── Derived state ──────────────────────────────────────────────────

  bool get canGoBack => step != MarketStep.home;
  int get cartCount => _cart.fold(0, (sum, ci) => sum + ci.quantity);
  List<CartItem> get cart => List.unmodifiable(_cart);
  List<Order> get orderHistory => List.unmodifiable(_orderHistory);

  double get cartSubtotal =>
      _cart.fold(0.0, (sum, ci) => sum + ci.item.priceGhc * ci.quantity);
  double get cartEscrowFee => cartSubtotal * escrowFeeRate;
  double get cartTotal => cartSubtotal + cartEscrowFee;

  CheckoutSummary get checkoutSummary => CheckoutSummary(
    subtotal: cartSubtotal,
    escrowFee: cartEscrowFee,
    total: cartTotal,
  );

  // ── Filtered items ─────────────────────────────────────────────────

  List<MarketplaceItem> get filteredItems {
    final query = searchQuery.trim().toLowerCase();
    return allListings.where((item) {
      final categoryMatches =
          selectedCategory == 'all' || item.category == selectedCategory;
      final matchesSearch =
          query.isEmpty ||
          item.title.toLowerCase().contains(query) ||
          item.tags.any((tag) => tag.toLowerCase().contains(query)) ||
          item.sellerName.toLowerCase().contains(query) ||
          item.location.toLowerCase().contains(query);
      return categoryMatches && matchesSearch;
    }).toList();
  }

  List<MarketplaceItem> get featuredItems =>
      allListings.where((item) => item.isVerified).take(4).toList();

  List<MarketplaceItem> itemsForCategory(String category) {
    final query = searchQuery.trim().toLowerCase();
    return allListings.where((item) {
      final categoryMatches = item.category == category;
      final matchesSearch =
          query.isEmpty ||
          item.title.toLowerCase().contains(query) ||
          item.tags.any((tag) => tag.toLowerCase().contains(query));
      return categoryMatches && matchesSearch;
    }).toList();
  }

  // ── Navigation ─────────────────────────────────────────────────────

  void goHome() {
    step = MarketStep.home;
    selectedItem = null;
    searchQuery = '';
    selectedCategory = 'all';
    notifyListeners();
  }

  void openCategory(String categoryId) {
    selectedCategory = categoryId;
    step = MarketStep.list;
    notifyListeners();
  }

  void openProductDetail(MarketplaceItem item) {
    selectedItem = item;
    step = MarketStep.productDetail;
    notifyListeners();
  }

  void openCart() {
    step = MarketStep.cart;
    notifyListeners();
  }

  void openCheckout() {
    step = MarketStep.checkout;
    notifyListeners();
  }

  void openOrders() {
    step = MarketStep.orders;
    notifyListeners();
  }

  void openBuyCategories() {
    step = MarketStep.buyCategories;
    selectedCategory = 'all';
    searchQuery = '';
    notifyListeners();
  }

  void openSell() {
    step = MarketStep.sell;
    notifyListeners();
  }

  void addUserListing(MarketplaceItem item) {
    _userListings.insert(0, item);
    _persistLocalData();
    notifyListeners();
  }

  Future<String> publishUserListing(MarketplaceItem item) async {
    final response = await _marketplaceApi.publishListing(
      farmerName: item.sellerName,
      crop: item.title,
      category: item.category,
      description: item.description,
      quantity: item.stockAvailable.toDouble(),
      unit: item.unit,
      askingPrice: item.priceGhc,
      market: item.location,
      latitude: item.latitude,
      longitude: item.longitude,
    );
    final listingId = response['listing_id']?.toString();
    if (listingId == null || listingId.isEmpty) {
      throw const BackendApiException(
        'The server did not confirm the listing was published.',
      );
    }
    final published = MarketplaceItem(
      id: listingId,
      title: item.title,
      category: item.category,
      imageBytes: item.imageBytes,
      isVerified: false,
      priceGhc: item.priceGhc,
      unit: item.unit,
      location: item.location,
      latitude: item.latitude,
      longitude: item.longitude,
      sellerName: item.sellerName,
      farmerPhone: item.farmerPhone,
      distanceKm: item.distanceKm,
      stockAvailable: item.stockAvailable,
      deliveryEta: item.deliveryEta,
      description: item.description,
      rating: item.rating,
      tags: item.tags,
    );
    _userListings.insert(0, published);
    _persistLocalData();
    notifyListeners();
    return listingId;
  }

  Future<void> refreshSharedListings() async {
    try {
      final response = await _marketplaceApi.listListings();
      final rows = response['results'];
      if (rows is! List) {
        throw const BackendApiException(
          'The server returned an invalid marketplace response.',
        );
      }
      _sharedListings
        ..clear()
        ..addAll(
          rows
              .whereType<Map>()
              .map((row) {
                final map = Map<String, dynamic>.from(row);
                return MarketplaceItem(
                  id: map['id']?.toString() ?? '',
                  title: map['crop']?.toString() ?? '',
                  category: map['category']?.toString() ?? 'staples',
                  priceGhc: (map['asking_price'] as num?)?.toDouble() ?? 0,
                  unit: map['unit']?.toString() ?? 'unit',
                  location: map['market']?.toString() ?? '',
                  latitude: (map['latitude'] as num?)?.toDouble(),
                  longitude: (map['longitude'] as num?)?.toDouble(),
                  sellerName:
                      map['farmer_name']?.toString() ?? 'GHarvest farmer',
                  stockAvailable: (map['quantity'] as num?)?.toInt() ?? 0,
                  description: map['description']?.toString() ?? '',
                );
              })
              .where((item) => item.id.isNotEmpty),
        );
      listingSyncError = null;
    } on BackendApiException catch (error) {
      listingSyncError = error.message;
    } catch (error) {
      listingSyncError = 'Could not load shared listings: $error';
    }
    notifyListeners();
  }

  List<MarketplaceItem> get allListings =>
      [
            ..._userListings,
            ..._sharedListings.where(
              (remote) => !_userListings.any((local) => local.id == remote.id),
            ),
            ...marketplaceItems,
          ]
          .where((item) => !_hiddenListingIds.contains(item.id))
          .map(
            (item) => _moderatedCategories.containsKey(item.id)
                ? _withCategory(item, _moderatedCategories[item.id]!)
                : item,
          )
          .toList();

  Future<void> reclassifyListing(String listingId, String category) async {
    if (!marketCategories.any((item) => item.id == category) &&
        !marketServices.any((item) => item.id == category)) {
      throw ArgumentError.value(category, 'category', 'Unknown category.');
    }
    if (!allListings.any((item) => item.id == listingId)) return;
    final previous = _moderatedCategories[listingId];
    _moderatedCategories[listingId] = category;
    try {
      await _persistModerationData();
    } catch (_) {
      if (previous == null) {
        _moderatedCategories.remove(listingId);
      } else {
        _moderatedCategories[listingId] = previous;
      }
      rethrow;
    }
    notifyListeners();
  }

  Future<void> hideListing(String listingId) async {
    if (!allListings.any((item) => item.id == listingId)) return;
    _hiddenListingIds.add(listingId);
    try {
      await _persistModerationData();
    } catch (_) {
      _hiddenListingIds.remove(listingId);
      rethrow;
    }
    notifyListeners();
  }

  MarketplaceItem _withCategory(MarketplaceItem item, String category) =>
      MarketplaceItem(
        id: item.id,
        title: item.title,
        category: category,
        imageUrl: item.imageUrl,
        imageBytes: item.imageBytes,
        isVerified: item.isVerified,
        priceGhc: item.priceGhc,
        unit: item.unit,
        location: item.location,
        latitude: item.latitude,
        longitude: item.longitude,
        sellerName: item.sellerName,
        farmerPhone: item.farmerPhone,
        distanceKm: item.distanceKm,
        stockAvailable: item.stockAvailable,
        deliveryEta: item.deliveryEta,
        description: item.description,
        rating: item.rating,
        tags: item.tags,
        isAvailable: item.isAvailable,
      );

  void goBack() {
    switch (step) {
      case MarketStep.list:
        step = MarketStep.home;
        selectedCategory = 'all';
        break;
      case MarketStep.productDetail:
        step = MarketStep.list;
        selectedItem = null;
        break;
      case MarketStep.cart:
        step = MarketStep.home;
        break;
      case MarketStep.checkout:
        step = MarketStep.cart;
        break;
      case MarketStep.orders:
        step = MarketStep.home;
        break;
      case MarketStep.buyCategories:
        step = MarketStep.home;
        break;
      case MarketStep.sell:
        step = MarketStep.home;
        break;
      case MarketStep.home:
        break;
    }
    notifyListeners();
  }

  void navTo(MarketStep s) {
    step = s;
    if (s != MarketStep.productDetail) {
      selectedItem = null;
    }
    if (s == MarketStep.home) {
      searchQuery = '';
      selectedCategory = 'all';
    }
    notifyListeners();
  }

  // ── Search ─────────────────────────────────────────────────────────

  void updateSearchQuery(String query) {
    searchQuery = query;
    notifyListeners();
  }

  void updateCategory(String categoryId) {
    selectedCategory = categoryId;
    notifyListeners();
  }

  // ── Cart operations ────────────────────────────────────────────────

  void addToCart(MarketplaceItem item, int quantity) {
    if (!item.isAvailable || quantity <= 0 || item.stockAvailable <= 0) return;
    final index = _cart.indexWhere((ci) => ci.item.id == item.id);
    if (index >= 0) {
      final nextQuantity = (_cart[index].quantity + quantity).clamp(
        1,
        item.stockAvailable,
      );
      _cart[index] = CartItem(item: item, quantity: nextQuantity);
    } else {
      _cart.add(
        CartItem(item: item, quantity: quantity.clamp(1, item.stockAvailable)),
      );
    }
    notifyListeners();
  }

  void updateCartQuantity(String itemId, int newQty) {
    final index = _cart.indexWhere((ci) => ci.item.id == itemId);
    if (index < 0) return;
    final maxQty = _cart[index].item.stockAvailable;
    if (newQty <= 0) {
      _cart.removeAt(index);
    } else {
      _cart[index] = CartItem(
        item: _cart[index].item,
        quantity: newQty.clamp(1, maxQty),
      );
    }
    notifyListeners();
  }

  void removeFromCart(String itemId) {
    _cart.removeWhere((ci) => ci.item.id == itemId);
    notifyListeners();
  }

  void clearCart() {
    _cart.clear();
    notifyListeners();
  }

  // ── Checkout / Purchase ────────────────────────────────────────────

  Future<PurchaseTxn> executePurchase({
    required MarketplaceItem item,
    required int quantity,
    required String paymentMethod,
  }) async {
    if (quantity <= 0 || quantity > item.stockAvailable) {
      throw StateError('Requested quantity is not available.');
    }
    final subtotal = item.priceGhc * quantity;
    final escrowFee = subtotal * escrowFeeRate;
    final total = subtotal + escrowFee;
    final order = Order(
      id: 'GH${DateTime.now().millisecondsSinceEpoch}',
      items: [CartItem(item: item, quantity: quantity)],
      subtotal: subtotal,
      escrowFee: escrowFee,
      total: total,
      paymentMethod: paymentMethod,
      status: OrderStatus.awaitingPayment,
      createdAt: DateTime.now(),
    );
    _orderHistory.insert(0, order);
    _persistLocalData();
    notifyListeners();
    return PurchaseTxn(
      amountGhc: total,
      paymentMethod: paymentMethod,
      orderId: order.id,
    );
  }

  Future<PurchaseTxn> placeOrder(String paymentMethod) async {
    if (_cart.isEmpty) throw StateError('Your cart is empty.');
    for (final line in _cart) {
      if (line.quantity > line.item.stockAvailable || !line.item.isAvailable) {
        throw StateError(
          '${line.item.title} is no longer available in that quantity.',
        );
      }
    }
    final summary = checkoutSummary;
    final order = Order(
      id: 'GH${DateTime.now().millisecondsSinceEpoch}',
      items: List.from(_cart),
      subtotal: summary.subtotal,
      escrowFee: summary.escrowFee,
      total: summary.total,
      paymentMethod: paymentMethod,
      // Standalone mode cannot verify a payment. Keep the order explicitly pending.
      status: OrderStatus.awaitingPayment,
      createdAt: DateTime.now(),
    );
    _orderHistory.insert(0, order);
    _cart.clear();
    _persistLocalData();
    notifyListeners();
    return PurchaseTxn(
      amountGhc: summary.total,
      paymentMethod: paymentMethod,
      orderId: order.id,
    );
  }

  Future<void> checkoutCart(String method) async {
    await placeOrder(method);
    step = MarketStep.orders;
    notifyListeners();
  }

  Future<void> _restoreLocalData() async {
    final prefs = await SharedPreferences.getInstance();
    final categories = prefs.getString(_moderatedCategoriesKey);
    if (categories != null) {
      try {
        _moderatedCategories.addAll(
          Map<String, String>.from(jsonDecode(categories) as Map),
        );
      } on FormatException {
        await prefs.remove(_moderatedCategoriesKey);
      } on TypeError {
        await prefs.remove(_moderatedCategoriesKey);
      }
    }
    _hiddenListingIds.addAll(
      prefs.getStringList(_hiddenListingsKey) ?? const [],
    );
    final listingData = prefs.getStringList(_listingsKey) ?? const [];
    for (final encoded in listingData) {
      try {
        _userListings.add(_itemFromMap(jsonDecode(encoded)));
      } catch (_) {
        // Ignore a single corrupt local record and keep the marketplace usable.
      }
    }
    final orderData = prefs.getStringList(_ordersKey) ?? const [];
    for (final encoded in orderData) {
      try {
        _orderHistory.add(_orderFromMap(jsonDecode(encoded)));
      } catch (_) {
        // Ignore a single corrupt local record and keep order history usable.
      }
    }
    notifyListeners();
  }

  Future<void> _persistLocalData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _listingsKey,
      _userListings.map((item) => jsonEncode(_itemToMap(item))).toList(),
    );
    await prefs.setStringList(
      _ordersKey,
      _orderHistory.map((order) => jsonEncode(_orderToMap(order))).toList(),
    );
  }

  Future<void> _persistModerationData() async {
    final prefs = await SharedPreferences.getInstance();
    final categoriesSaved = await prefs.setString(
      _moderatedCategoriesKey,
      jsonEncode(_moderatedCategories),
    );
    final hiddenSaved = await prefs.setStringList(
      _hiddenListingsKey,
      _hiddenListingIds.toList(),
    );
    if (!categoriesSaved || !hiddenSaved) {
      throw StateError(
        'The device could not save the listing moderation change.',
      );
    }
  }

  Map<String, dynamic> _itemToMap(MarketplaceItem item) => {
    'id': item.id,
    'title': item.title,
    'category': item.category,
    'imageUrl': item.imageUrl,
    'imageBytes': item.imageBytes == null
        ? null
        : base64Encode(item.imageBytes!),
    'isVerified': item.isVerified,
    'priceGhc': item.priceGhc,
    'unit': item.unit,
    'location': item.location,
    'latitude': item.latitude,
    'longitude': item.longitude,
    'sellerName': item.sellerName,
    'farmerPhone': item.farmerPhone,
    'distanceKm': item.distanceKm,
    'stockAvailable': item.stockAvailable,
    'deliveryEta': item.deliveryEta,
    'description': item.description,
    'rating': item.rating,
    'tags': item.tags,
    'isAvailable': item.isAvailable,
  };

  MarketplaceItem _itemFromMap(dynamic value) {
    final map = Map<String, dynamic>.from(value as Map);
    final encodedBytes = map['imageBytes'] as String?;
    return MarketplaceItem(
      id: map['id'] as String,
      title: map['title'] as String,
      category: map['category'] as String,
      imageUrl: map['imageUrl'] as String?,
      imageBytes: encodedBytes == null ? null : base64Decode(encodedBytes),
      isVerified: map['isVerified'] as bool? ?? false,
      priceGhc: (map['priceGhc'] as num).toDouble(),
      unit: map['unit'] as String? ?? 'unit',
      location: map['location'] as String? ?? '',
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      sellerName: map['sellerName'] as String? ?? '',
      farmerPhone: map['farmerPhone'] as String? ?? '',
      distanceKm: (map['distanceKm'] as num?)?.toDouble() ?? 0,
      stockAvailable: (map['stockAvailable'] as num?)?.toInt() ?? 0,
      deliveryEta: map['deliveryEta'] as String? ?? '24h',
      description: map['description'] as String? ?? '',
      rating: (map['rating'] as num?)?.toDouble() ?? 0,
      tags: (map['tags'] as List<dynamic>? ?? []).cast<String>(),
      isAvailable: map['isAvailable'] as bool? ?? true,
    );
  }

  Map<String, dynamic> _orderToMap(Order order) => {
    'id': order.id,
    'items': order.items
        .map(
          (line) => {'item': _itemToMap(line.item), 'quantity': line.quantity},
        )
        .toList(),
    'subtotal': order.subtotal,
    'escrowFee': order.escrowFee,
    'total': order.total,
    'paymentMethod': order.paymentMethod,
    'status': order.status.name,
    'createdAt': order.createdAt.toIso8601String(),
  };

  Order _orderFromMap(dynamic value) {
    final map = Map<String, dynamic>.from(value as Map);
    final lines = (map['items'] as List<dynamic>).map((entry) {
      final line = Map<String, dynamic>.from(entry as Map);
      return CartItem(
        item: _itemFromMap(line['item']),
        quantity: (line['quantity'] as num).toInt(),
      );
    }).toList();
    return Order(
      id: map['id'] as String,
      items: lines,
      subtotal: (map['subtotal'] as num).toDouble(),
      escrowFee: (map['escrowFee'] as num).toDouble(),
      total: (map['total'] as num).toDouble(),
      paymentMethod: map['paymentMethod'] as String,
      status: OrderStatus.values.byName(map['status'] as String),
      createdAt: DateTime.parse(map['createdAt'] as String),
    );
  }
}
