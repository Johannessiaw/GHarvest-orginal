import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/models/marketplace_models.dart';

class MarketplaceImage extends StatelessWidget {
  const MarketplaceImage({
    super.key,
    required this.item,
    this.fit = BoxFit.cover,
    this.height,
    this.width,
  });

  final MarketplaceItem item;
  final BoxFit fit;
  final double? height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    if (item.imageBytes != null) {
      return Image.memory(item.imageBytes!, fit: fit, height: height, width: width);
    }

    final asset = _assetFor(item);
    if (asset != null) {
      return Image.asset(
        asset,
        fit: fit,
        height: height,
        width: width,
        errorBuilder: (_, _, _) => _networkFallback(),
      );
    }
    return _networkFallback();
  }

  Widget _networkFallback() {
    if (item.imageUrl == null || item.imageUrl!.isEmpty) {
      return Container(color: AppColors.border);
    }
    return Image.network(
      item.imageUrl!,
      fit: fit,
      height: height,
      width: width,
      errorBuilder: (_, _, _) => Container(color: AppColors.border),
    );
  }

  String? _assetFor(MarketplaceItem item) {
    const byId = <String, String>{
      'crop-1': 'assets/images/marketplace/maize.jpg',
      'crop-2': 'assets/images/marketplace/agronomy.jpg',
      'crop-4': 'assets/images/marketplace/tomato.jpg',
      'cereal-2': 'assets/images/marketplace/rice.jpg',
      'legume-1': 'assets/images/marketplace/cowpea.jpg',
      'tuber-2': 'assets/images/marketplace/farmland.jpg',
      'veg-2': 'assets/images/marketplace/tomato.jpg',
    };
    return byId[item.id.toLowerCase()];
  }
}
