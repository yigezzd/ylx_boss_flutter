import 'package:flutter/material.dart';

/// 单据列表卡片统一样式常量
///
/// 对齐 `D:\VUE\ylx-boss\docs\单据列表卡片统一规范.md`：
/// 设计稿宽度 750，`1rpx = 屏宽 / 750`。
class BillCardSpec {
  BillCardSpec._();

  static double rpx(BuildContext context) =>
      MediaQuery.of(context).size.width / 750;

  static const double cardMargin = 20;
  static const double cardPadding = 20;
  static const double cardRadius = 10;

  static const double rowMinHeight = 44;
  static const double rowPaddingV = 6;
  static const double rowGap = 12;

  static const double titleSize = 32;
  static const double subSize = 23;
  static const double tagSize = 22;
  static const double remindTagSize = 20;
  static const double tagPaddingH = 14;
  static const double tagPaddingV = 2;
  static const double tagRadius = 20;
  static const double dividerMarginV = 10;

  static const Color titleColor = Color(0xFF000000);
  static const Color subColor = Color(0xFF7A7A7A);
  static const Color okColor = Color(0xFF00A870);
  static const Color waitColor = Color(0xFFD54B5A);
  static const Color rejectColor = Color(0xFFFF9900);
  static const Color voidColor = Color(0xFFAAAAAA);
  static const Color doingColor = Color(0xFF09B8EE);
  static const Color dividerColor = Color(0xFFEBEBEB);
  static const Color cardBorderColor = Color(0xFFEEEEEE);

  static const Color tagBlue = Color(0xFF006EFF);
  static const Color tagGray = Color(0xFF4D4D4D);
  static const Color tagRed = Color(0xFFD9001B);
  static const Color tagGreen = Color(0xFF2D8B0D);
  static const Color remindRed = Color(0xFFFF0000);
}

/// 卡片外壳：白底圆角、统一内外边距，外层挂原有 onTap
class BillListCard extends StatelessWidget {
  const BillListCard({super.key, required this.onTap, required this.children});

  final VoidCallback onTap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final double s = BillCardSpec.rpx(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.only(bottom: BillCardSpec.cardMargin * s),
        padding: EdgeInsets.symmetric(
          horizontal: BillCardSpec.cardPadding * s,
          vertical: BillCardSpec.cardPadding * s,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(BillCardSpec.cardRadius * s),
          border: Border.all(color: BillCardSpec.cardBorderColor, width: 0.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }
}

/// 卡片行：左右两列分别贴边，左列省略、右列贴右
class BillListRow extends StatelessWidget {
  const BillListRow({super.key, required this.left, this.right});

  final Widget left;
  final Widget? right;

  @override
  Widget build(BuildContext context) {
    final double s = BillCardSpec.rpx(context);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: BillCardSpec.rowMinHeight * s),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: BillCardSpec.rowPaddingV * s),
        child: Row(
          children: <Widget>[
            Expanded(child: left),
            if (right != null) ...<Widget>[
              SizedBox(width: BillCardSpec.rowGap * s),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: right,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 分隔线（制单时间上方）
class BillListDivider extends StatelessWidget {
  const BillListDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final double s = BillCardSpec.rpx(context);
    return Container(
      height: 1,
      width: double.infinity,
      color: BillCardSpec.dividerColor,
      margin: EdgeInsets.symmetric(vertical: BillCardSpec.dividerMarginV * s),
    );
  }
}

/// 单号 / 主标题文本
class BillTitle extends StatelessWidget {
  const BillTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final double s = BillCardSpec.rpx(context);
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: BillCardSpec.titleSize * s,
        fontWeight: FontWeight.w500,
        color: BillCardSpec.titleColor,
        height: 1.25,
      ),
    );
  }
}

/// 正文 / 次要字段文本，[alignRight] 为 true 时右贴边
class BillSub extends StatelessWidget {
  const BillSub(this.text, {super.key, this.alignRight = false});

  final String text;
  final bool alignRight;

  @override
  Widget build(BuildContext context) {
    final double s = BillCardSpec.rpx(context);
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: alignRight ? TextAlign.right : null,
      style: TextStyle(
        fontSize: BillCardSpec.subSize * s,
        color: BillCardSpec.subColor,
        height: 1.25,
      ),
    );
  }
}

/// 审核状态文本（标题行右侧）
class BillStatusText extends StatelessWidget {
  const BillStatusText({super.key, required this.status});

  final BillStatus status;

  @override
  Widget build(BuildContext context) {
    final double s = BillCardSpec.rpx(context);
    return Text(
      status.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: BillCardSpec.titleSize * s,
        color: status.color,
        height: 1.25,
      ),
    );
  }
}

/// 业务状态胶囊标签（制单时间行右侧）
class BillTag extends StatelessWidget {
  const BillTag({super.key, required this.label, this.color = BillCardSpec.tagBlue});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final double s = BillCardSpec.rpx(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: BillCardSpec.tagPaddingH * s,
        vertical: BillCardSpec.tagPaddingV * s,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(BillCardSpec.tagRadius * s),
      ),
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontSize: BillCardSpec.tagSize * s,
          color: color,
          height: 1.4,
        ),
      ),
    );
  }
}

/// 提醒标签（要货单 已过期 / 加急），红框红字
class BillRemindTag extends StatelessWidget {
  const BillRemindTag(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final double s = BillCardSpec.rpx(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8 * s),
      decoration: BoxDecoration(
        border: Border.all(color: BillCardSpec.remindRed),
        borderRadius: BorderRadius.circular(4 * s),
      ),
      child: Text(
        label,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          fontSize: BillCardSpec.remindTagSize * s,
          color: BillCardSpec.remindRed,
          height: 1.6,
        ),
      ),
    );
  }
}

/// 审核状态文案与颜色
class BillStatus {
  const BillStatus(this.label, this.color);

  final String label;
  final Color color;

  /// 标准三态（采购 / 库存 / 批发）：1 已审核 / 2 已驳回 / 其他 待审核
  static BillStatus triple(dynamic signflag) {
    switch (signflag?.toString()) {
      case '1':
        return const BillStatus('已审核', BillCardSpec.okColor);
      case '2':
        return const BillStatus('已驳回', BillCardSpec.rejectColor);
      default:
        return const BillStatus('待审核', BillCardSpec.waitColor);
    }
  }

  /// 标准四态（连锁 / 财务）：1 / 2 / -1 / 其他
  static BillStatus quad(dynamic signflag) {
    switch (signflag?.toString()) {
      case '1':
        return const BillStatus('已审核', BillCardSpec.okColor);
      case '2':
        return const BillStatus('已驳回', BillCardSpec.rejectColor);
      case '-1':
        return const BillStatus('已作废', BillCardSpec.voidColor);
      default:
        return const BillStatus('待审核', BillCardSpec.waitColor);
    }
  }

  /// 基础模块口径：空 / 0 待审核，2 已驳回，其余 已审核
  static BillStatus defaultApproved(dynamic signflag) {
    final String v = signflag?.toString() ?? '';
    if (v.isEmpty || v == '0') {
      return const BillStatus('待审核', BillCardSpec.waitColor);
    }
    if (v == '2') {
      return const BillStatus('已驳回', BillCardSpec.rejectColor);
    }
    return const BillStatus('已审核', BillCardSpec.okColor);
  }

  /// 盘点计划：signflag 表示盘点进度，1 已盘点 / 2 盘点中 / 其他 待盘点
  static BillStatus inventoryPlan(dynamic signflag) {
    switch (signflag?.toString()) {
      case '1':
        return const BillStatus('已盘点', BillCardSpec.okColor);
      case '2':
        return const BillStatus('盘点中', BillCardSpec.doingColor);
      default:
        return const BillStatus('待盘点', BillCardSpec.waitColor);
    }
  }
}

/// 金额格式化，兼容 num / 字符串 / 空值
String billFormatAmount(dynamic value, {int digits = 3}) {
  final num v =
      value is num ? value : (num.tryParse(value?.toString() ?? '') ?? 0);
  return v.toStringAsFixed(digits);
}
