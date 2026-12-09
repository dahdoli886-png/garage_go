import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

// Keep the existing Firestore category values stable across app languages.
const orderCategories = {
  'ميكانيك': 'ui_mechanical',
  'كهرباء': 'ui_electrical',
  'تكييف': 'ui_air_conditioning',
  'إطارات': 'ui_tires',
  'سمكرة': 'ui_bodywork',
  'أخرى': 'review_category_other',
};

String orderCategoryLabel(BuildContext context, String category) {
  final key = orderCategories[category];
  return key == null ? category : context.tr(key);
}
