import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_deer/net/http_api.dart';
import 'package:flutter_deer/net/http_helper.dart';
import 'package:flutter_deer/pages/business/finance/customer_pay/edit.dart';
import 'package:flutter_deer/res/constant.dart';
import 'package:flutter_deer/util/permission_utils.dart';
import 'package:flutter_deer/util/toast_utils.dart';
import 'package:sp_util/sp_util.dart';

/// 未结客户单据提醒页（对齐 Vue /subs/comPages/custUnsettledWarn）
class CustUnsettledWarnPage extends StatefulWidget {
  const CustUnsettledWarnPage({super.key});

  @override
  State<CustUnsettledWarnPage> createState() => _CustUnsettledWarnPageState();
}

class _CustUnsettledWarnPageState extends State<CustUnsettledWarnPage> {
  List<Map<String, dynamic>> _list = [];
  int _totalCount = 0;
  String _day = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      // 数量 / 列表来自首页同一接口；超过天数取系统设置 custUnsettledBillRemindDay（对齐 Vue custUnsettledWarn）
      final res = await request(HttpApi.getIndexTipTotal, <String, dynamic>{});
      final data = res['data'];
      if (data is Map<String, dynamic>) {
        final raw = data['custunsettledlist'];
        if (raw is List) {
          _list = _castList(raw);
        }
        _totalCount = int.tryParse(data['custunsettledcount']?.toString() ?? '0') ?? 0;
        // 超过天数以系统设置 custUnsettledBillRemindDay 为准
        _day = _loginParamValue('custUnsettledBillRemindDay');
      }
    } catch (_) {}
    if (mounted) {
      setState(() => _loading = false);
    }
  }

  /// 读取登录参数缓存 loginParamResp 中指定 key 的字符串值（缺失或异常时返回空串）
  static String _loginParamValue(String key) {
    try {
      final str = SpUtil.getString(Constant.loginParamResp) ?? '';
      if (str.isEmpty) {
        return '';
      }
      final cfg = jsonDecode(str);
      if (cfg is Map) {
        return cfg[key]?.toString() ?? '';
      }
    } catch (_) {}
    return '';
  }

  static List<Map<String, dynamic>> _castList(List<dynamic> raw) {
    final result = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is Map<String, dynamic>) {
        result.add(item);
      }
    }
    return result;
  }

  /// 当前门店信息（行内未带机构时兜底）
  static Map<String, dynamic> _currentStore() {
    final storeStr = SpUtil.getString('store');
    if (storeStr == null || storeStr.isEmpty) {
      return <String, dynamic>{};
    }
    try {
      final store = jsonDecode(storeStr);
      return store is Map<String, dynamic> ? store : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  /// 立即结算：跳转新增客户结算，带出客户与未结单据（对齐 Vue openCustPlierpayEdit）
  void _goSettle(Map<String, dynamic> item) {
    final custid = item['custid']?.toString() ?? '';
    if (custid.isEmpty) {
      Toast.show('客户不存在');
      return;
    }
    // 014502 新增客户结算（对齐客户结算列表右上角新增按钮）
    if (!PermissionUtils.checkPermission('014502', showTip: false)) {
      Toast.show('你无权新增客户结算，请在后台修改权限');
      return;
    }
    final store = _currentStore();
    final storeId = store['id']?.toString() ?? '';
    final storeName = store['name']?.toString() ?? '';
    var bsid = item['bsid']?.toString() ?? '';
    var bstorename = item['bstorename']?.toString() ?? '';
    // 行内无机构时取当前门店（全部机构 id=0 不传，进入页面后由用户选择机构）
    if (bsid.isEmpty) {
      if (storeId.isNotEmpty && storeId != '0') {
        bsid = storeId;
        bstorename = storeName;
      }
    } else if (bstorename.isEmpty && bsid == storeId) {
      bstorename = storeName;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CustomerPayEditPage(
          custid: custid,
          custname: item['custname']?.toString() ?? '',
          bsid: bsid,
          bstorename: bstorename,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('未结客户单据提醒'),
        backgroundColor: const Color(0xFF006EFF),
        foregroundColor: Colors.white,
      ),
      body: _loading ? const Center(child: CircularProgressIndicator()) : _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_list.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_outlined, size: 56, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text('暂无数据', style: TextStyle(fontSize: 14, color: Colors.grey.shade400)),
          ],
        ),
      );
    }
    return ListView.builder(
      cacheExtent: 800,
      padding: const EdgeInsets.all(12),
      itemCount: _list.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return _buildSummary();
        }
        final item = _list[index - 1];
        return RepaintBoundary(
          child: _UnsettledCard(
            item: item,
            onTap: () => _goSettle(item),
          ),
        );
      },
    );
  }

  /// 未结单据摘要卡（对齐 Vue 顶部摘要）
  Widget _buildSummary() {
    // 超过天数取系统设置 custUnsettledBillRemindDay，未配置或为 0 时不展示
    final days = int.tryParse(_day) ?? 0;
    final suffix = days > 0 ? '超过$days天' : '';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text.rich(
        TextSpan(
          text: '共 ',
          style: const TextStyle(fontSize: 14, color: Color(0xFF333333)),
          children: [
            TextSpan(
              text: '$_totalCount',
              style: const TextStyle(
                fontSize: 15,
                color: Color(0xFFFF4400),
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(text: ' 条未结客户单据$suffix，请及时处理'),
          ],
        ),
      ),
    );
  }
}

class _UnsettledCard extends StatelessWidget {
  const _UnsettledCard({required this.item, this.onTap});

  final Map<String, dynamic> item;
  final VoidCallback? onTap;

  /// 客户显示：[编号]名称（编号缺失或名称已带编号时只显示名称）
  static String _custLabel(Map<String, dynamic> item) {
    var code = '';
    for (final key in const ['custcode', 'code', 'custno']) {
      final value = item[key]?.toString().trim() ?? '';
      if (value.isNotEmpty) {
        code = value;
        break;
      }
    }
    final name = item['custname']?.toString() ?? '--';
    if (code.isEmpty || name.startsWith('[')) {
      return name;
    }
    return '[$code]$name';
  }

  /// 单据名称只显示一个：接口 billtypes 可能返回多个单据类型（逗号分隔），取第一个
  static String _firstBillType(String billtypes) {
    final first = billtypes
        .split(RegExp('[,，、;；]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return first.isEmpty ? '--' : first.first;
  }

  @override
  Widget build(BuildContext context) {
    final lastbilldate = item['lastbilldate']?.toString() ?? '--';
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xFFEEEEEE)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _custLabel(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      color: Color(0xFF333333),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '单据名称：${_firstBillType(item['billtypes']?.toString() ?? '')}',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF7A7A7A)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '最后单据时间：$lastbilldate',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF7A7A7A)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFF006EFF)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Text(
                '立即结算',
                style: TextStyle(fontSize: 12, color: Color(0xFF006EFF)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
