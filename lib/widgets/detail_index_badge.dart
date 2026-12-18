import 'package:flutter/material.dart';

/// 商品明细序号徽章（蓝底白字圆形，对齐小程序 detail-index-badge / 采购模块明细序号样式）
/// 促销调价、门店调价、标签打印等业务单据明细列表统一使用
class DetailIndexBadge extends StatelessWidget {
  const DetailIndexBadge({
    super.key,
    required this.index,
    this.margin = const EdgeInsets.only(right: 6),
  });

  /// 序号（从 1 开始）
  final int index;

  /// 外边距（名称换行需首行对齐时可加 top）
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      height: 18,
      margin: margin,
      decoration: const BoxDecoration(
        color: Color(0xFF006EFF),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        '$index',
        style: const TextStyle(
          fontSize: 11,
          height: 1,
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
