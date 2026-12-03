import 'package:flutter_deer/util/toast_utils.dart';

/// 采购单据是否需要拦截该商品的录入（对齐 PC 端 specProduct.ts 的 isOptionalSpecProduct）
///
/// 仅「多规格（specflag == 1）且已指定具体规格行（sizeonlyid 有值）」才拦截；
/// sizeonlyid 空串 / "0" / null / undefined 视为未指定规格（主规格），放行。
bool isOptionalSpecProduct(Map<String, dynamic>? row) {
  if (row == null) {
    return false;
  }
  if (int.tryParse(row['specflag']?.toString() ?? '') != 1) {
    return false;
  }
  final sizeonlyid = (row['sizeonlyid'] ?? '').toString().trim();
  return sizeonlyid.isNotEmpty && sizeonlyid != '0';
}

/// 过滤选品页 / 语音识别带回的商品列表：剔除可选规格商品（主规格与普通商品放行）
///
/// 有剔除时提示数量，避免「选了商品却没进明细」的静默失败（对齐小程序 filterOptionalSpecProducts）。
List<Map<String, dynamic>> filterOptionalSpecProducts(List<Map<String, dynamic>> list) {
  final kept = list.where((item) => !isOptionalSpecProduct(item)).toList();
  if (kept.length != list.length) {
    Toast.show('已过滤 ${list.length - kept.length} 个规格商品');
  }
  return kept;
}
