import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_deer/res/constant.dart';
import 'package:sp_util/sp_util.dart';

/// 定制参数「按商品控制批发退货」(pfreturnbyproductflag) 是否开启
/// （对齐 zmProMax pfreturn/edit.vue isLimitPfReturnEnabled）
bool isLimitPfReturnEnabled() {
  final cfgStr = SpUtil.getString(Constant.loginParamResp) ?? '';
  if (cfgStr.isEmpty) return false;
  try {
    final cfg = jsonDecode(cfgStr) as Map<String, dynamic>;
    return int.tryParse(cfg['pfreturnbyproductflag']?.toString() ?? '0') == 1;
  } catch (_) {
    return false;
  }
}

/// 商品档案是否勾选「限制批发退货」(checkpfreturnflag=1)
/// （对齐 zmProMax/lxAss isLimitPfReturnProduct）
bool isLimitPfReturnProduct(Map<String, dynamic>? item) {
  if (item == null) return false;
  final productid = item['productid']?.toString() ?? item['prodid']?.toString() ?? '';
  if (productid.isEmpty) return false;
  return item['checkpfreturnflag']?.toString() == '1';
}

/// 「限制批发退货」商品过滤结果
class LimitPfReturnFilterResult {
  const LimitPfReturnFilterResult({required this.kept, required this.limited});

  /// 可写入明细的商品
  final List<Map<String, dynamic>> kept;

  /// 命中的「限制批发退货」商品（仅用于弹窗提示，不写入明细）
  final List<Map<String, dynamic>> limited;
}

/// 过滤「限制批发退货」商品：命中的商品不写入明细，交由调用方弹窗提示
/// （对齐 zmProMax productConfirm / lxAss filterLimitPfReturn）
LimitPfReturnFilterResult filterLimitPfReturnProducts(List<Map<String, dynamic>> items) {
  if (!isLimitPfReturnEnabled() || items.isEmpty) {
    return LimitPfReturnFilterResult(kept: items, limited: const []);
  }
  final limited = items.where(isLimitPfReturnProduct).toList();
  if (limited.isEmpty) {
    return LimitPfReturnFilterResult(kept: items, limited: const []);
  }
  return LimitPfReturnFilterResult(
    kept: items.where((item) => !isLimitPfReturnProduct(item)).toList(),
    limited: limited,
  );
}

/// 「限制批发退货」商品提示弹窗（交互对齐 lxAss showLimitPfReturnTip）
Future<void> showLimitPfReturnTip(BuildContext context, List<Map<String, dynamic>> rows) {
  final names = rows
      .map((item) => (item['productname'] ?? item['name'] ?? item['barcode'] ?? '').toString())
      .where((name) => name.isNotEmpty)
      .toList();
  final nameStr =
      names.length > 3 ? '${names.sublist(0, 3).join('、')}...' : names.join('、');
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('无法录入限制批发退货的商品'),
      content: Text('以下商品限制批发退货，不允许录入：\n$nameStr'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('知道了')),
      ],
    ),
  );
}
