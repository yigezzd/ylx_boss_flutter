import 'package:flutter/material.dart';

/// 单据明细序号徽标：蓝色圆形数字（样式对齐小程序端全局 .row-index）
///
/// 序号由调用方按行索引传入（从 1 开始），删除/新增行后随索引自动重排。
/// 常用于商品明细列表的商品名称左侧，用小圆标标识当前行序号。
class RowIndexBadge extends StatelessWidget {
  const RowIndexBadge({super.key, required this.index, this.diameter = 16});

  /// 序号（从 1 开始）
  final int index;

  /// 圆形直径，默认 16（对齐小程序端 32rpx）
  final double diameter;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: diameter,
      height: diameter,
      // 顶部留 2：与名称首行文字基线视觉居中
      margin: const EdgeInsets.only(top: 2, right: 4),
      decoration: const BoxDecoration(color: Color(0xFF006EFF), shape: BoxShape.circle),
      alignment: Alignment.center,
      // 三位数序号时等比缩小，避免圆形内溢出
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$index',
            maxLines: 1,
            style: TextStyle(
              fontSize: diameter * 0.68,
              height: 1,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
