import 'dart:convert';

import 'package:flutter_deer/net/http_api.dart';
import 'package:flutter_deer/net/http_helper.dart';
import 'package:flutter_deer/res/constant.dart';
import 'package:sp_util/sp_util.dart';

/// Wholesale bill detail warehouse switcher (system parameter pfDetailCounterFlag).
///
/// Aligned with zmProMax r143771 (bill edit pages) + r143784 (usePfDetailCounter.ts)
/// and lxAss src/hooks/usePfDetailCounter.ts.
///
/// When the parameter is off (default 0) the whole bill uses the header warehouse
/// stored in the page state; when it is on (1) the header warehouse field is hidden,
/// every detail row keeps its own warehouse, the detail sheet queries stock/batch by
/// that row warehouse, and saving validates each row then syncs the header warehouse
/// from the first row (so backend logic based on the header keeps working).
class PfDetailCounterController {
  PfDetailCounterController({
    required this.baseFlag,
    required this.getBsid,
    required this.getHeaderCounter,
    required this.setHeaderCounter,
    required this.getRows,
  });

  /// Default warehouse marker: 'stockoutflag' for sale/order, 'inflag' for return.
  final String baseFlag;

  /// Current store id (bsid) of the bill.
  final int? Function() getBsid;

  /// Header warehouse holder: counterid / countername / countertype.
  final Map<String, dynamic> Function() getHeaderCounter;

  /// Writes the header warehouse back to the page state.
  final void Function(Map<String, dynamic> counter) setHeaderCounter;

  /// Detail rows (rawData maps) of the bill.
  final List<Map<String, dynamic>?> Function() getRows;

  /// Whether pfDetailCounterFlag is enabled for current login user.
  final bool enabled = PfDetailCounterController.paramEnabled;

  /// Warehouses of the current store (bi/counter/getList).
  final List<Map<String, dynamic>> warehouseList = [];

  /// True once warehouseList has been loaded; rows are not cleaned before that.
  bool warehouseLoaded = false;

  /// Reads an integer value from loginParamResp.
  static int loginParamInt(String key, {int def = 0}) {
    try {
      final String cfgStr = SpUtil.getString(Constant.loginParamResp) ?? '';
      if (cfgStr.isEmpty) return def;
      final Map<String, dynamic> cfg = jsonDecode(cfgStr) as Map<String, dynamic>;
      final dynamic value = cfg[key];
      if (value == null) return def;
      return int.tryParse(value.toString()) ?? def;
    } catch (_) {
      return def;
    }
  }

  /// System parameter "wholesale bill detail supports switching warehouse".
  static bool get paramEnabled => loginParamInt('pfDetailCounterFlag') == 1;

  /// Whether data code should be hidden (default 1 means hidden, aligned with PC).
  static bool get hideDataCode => loginParamInt('hidedatacodeFlag', def: 1) == 1;

  /// Storage type (memorytype) and warehouse type (countertype) compatibility.
  ///
  /// Aligned with zmProMax utils/common.isCounterMatched: when either side has no
  /// temperature type (not 1/2/3) nothing is restricted; a normal warehouse only
  /// accepts normal goods, a cold warehouse accepts normal/cold, frozen only frozen.
  static bool isCounterMatched(dynamic memorytype, dynamic countertype) {
    final String m = memorytype?.toString() ?? '';
    final String t = countertype?.toString() ?? '';
    const List<String> types = ['1', '2', '3'];
    if (!types.contains(m) || !types.contains(t)) return true;
    if (t == '1') return m == '1';
    if (t == '2') return m != '3';
    return m == '3';
  }

  /// Distinct warehouse types supported by the store.
  int get warehouseTypeCount =>
      warehouseList.map((w) => w['countertype']?.toString() ?? '').toSet().length;

  /// Warehouse display label: [code]name or name.
  String formatWarehouse(Map<String, dynamic>? w) {
    final String name = w?['countername']?.toString() ?? '';
    final String code = w?['countercode']?.toString() ?? '';
    return !hideDataCode && code.isNotEmpty ? '[$code]$name' : name;
  }

  /// Detail row warehouse label (history rows may only carry countername).
  String formatRowCounter(Map<String, dynamic>? row) {
    if (row == null) return '';
    final String name = row['countername']?.toString() ?? '';
    final String code = row['countercode']?.toString() ?? '';
    return !hideDataCode && code.isNotEmpty ? '[$code]$name' : name;
  }

  /// Warehouse used by the detail sheet for a row: row warehouse first, header otherwise.
  String? detailCounterIdFor(Map<String, dynamic>? row) {
    final String rowId = row?['counterid']?.toString() ?? '';
    if (enabled && rowId.isNotEmpty) return rowId;
    final String headerId = getHeaderCounter()['counterid']?.toString() ?? '';
    return headerId.isNotEmpty ? headerId : null;
  }

  /// Selectable warehouses of a row, filtered by the product storage type when the
  /// store owns more than one warehouse type (same as the PC dropdown options).
  List<Map<String, dynamic>> rowOptions(Map<String, dynamic>? row) {
    if (!enabled) return const [];
    if (warehouseTypeCount <= 1) return warehouseList;
    return warehouseList
        .where((w) => isCounterMatched(row?['memorytype'], w['countertype']))
        .toList();
  }

  /// Default base warehouse: type ascending, default out/in warehouse first.
  Map<String, dynamic>? pickBaseWarehouse() {
    final List<Map<String, dynamic>> list = warehouseList
        .where((w) => (w['counterid']?.toString() ?? '').isNotEmpty)
        .toList();
    if (list.isEmpty) return null;
    list.sort((a, b) => (int.tryParse(a['countertype']?.toString() ?? '0') ?? 0)
        .compareTo(int.tryParse(b['countertype']?.toString() ?? '0') ?? 0));
    for (final w in list) {
      if (int.tryParse(w[baseFlag]?.toString() ?? '0') == 1) return w;
    }
    return list.first;
  }

  /// Fills the header warehouse when it is empty (the header is hidden from users
  /// but still used by backend price/reference logic).
  void ensureBaseWarehouse({bool force = false}) {
    if (!enabled || !warehouseLoaded) return;
    final String headerId = getHeaderCounter()['counterid']?.toString() ?? '';
    if (headerId.isNotEmpty && !force) return;
    final Map<String, dynamic>? base = pickBaseWarehouse();
    if (base == null) return;
    _writeHeader(base);
  }

  void _writeHeader(Map<String, dynamic> w) {
    setHeaderCounter({
      'counterid': w['counterid']?.toString() ?? '',
      'countername': w['countername']?.toString() ?? '',
      'countertype': w['countertype']?.toString() ?? '',
    });
  }

  /// Loads the store warehouses, fills the base warehouse and re-checks every row.
  /// Called on page init, on store change and after a bill detail is loaded.
  Future<void> loadWarehouses(int? bsid) async {
    final int? sid = bsid ?? getBsid();
    if (!enabled || sid == null) {
      warehouseList.clear();
      warehouseLoaded = false;
      return;
    }
    try {
      final result = await request(HttpApi.counterGetList, {
        'is_page': 0,
        'sids': [sid],
        'stopflag': 0,
      });
      final dynamic data = result['data'];
      final List<dynamic> rawList = data is List
          ? data
          : (data is Map ? (data['list'] as List? ?? <dynamic>[]) : <dynamic>[]);
      warehouseList
        ..clear()
        ..addAll(rawList.whereType<Map<dynamic, dynamic>>().map((e) => Map<String, dynamic>.from(e)));
      warehouseLoaded = true;
      // The previous header warehouse may not belong to the new store.
      final String headerId = getHeaderCounter()['counterid']?.toString() ?? '';
      if (headerId.isNotEmpty &&
          !warehouseList.any((w) => w['counterid']?.toString() == headerId)) {
        setHeaderCounter({'counterid': '', 'countername': '', 'countertype': ''});
      }
      ensureBaseWarehouse();
      for (final row in getRows()) {
        applyRowDefaultCounter(row);
      }
    } catch (_) {}
  }

  /// Keeps a legal row warehouse, otherwise falls back to the header base warehouse
  /// (only when the warehouse type matches the product storage type).
  void applyRowDefaultCounter(Map<String, dynamic>? row) {
    if (!enabled || row == null) return;
    final String productid = row['productid']?.toString() ?? row['prodid']?.toString() ?? '';
    if (productid.isEmpty) return;
    final Map<String, dynamic> header = getHeaderCounter();
    final String headerId = header['counterid']?.toString() ?? '';
    // Before the warehouse list is ready only fill empty rows, never clean them,
    // otherwise a saved row warehouse of a history bill would be lost.
    if (!warehouseLoaded) {
      if ((row['counterid']?.toString() ?? '').isEmpty && headerId.isNotEmpty) {
        row['counterid'] = headerId;
        row['countername'] = header['countername']?.toString() ?? '';
        row['countertype'] = header['countertype']?.toString() ?? '';
      }
      return;
    }
    final List<Map<String, dynamic>> opts = rowOptions(row);
    final String rowId = row['counterid']?.toString() ?? '';
    if (rowId.isNotEmpty) {
      final Map<String, dynamic>? matched = _findById(opts, rowId);
      if (matched != null) {
        row['countername'] = matched['countername']?.toString() ?? '';
        row['countertype'] = matched['countertype']?.toString() ?? '';
        if ((matched['countercode']?.toString() ?? '').isNotEmpty) {
          row['countercode'] = matched['countercode']?.toString();
        }
        return;
      }
      // Warehouse not in current store or storage type mismatched: clear it.
      row['counterid'] = '';
      row['countername'] = '';
      row['countertype'] = '';
      row['countercode'] = '';
      row['stockqty'] = 0;
    }
    if (headerId.isEmpty) return;
    final Map<String, dynamic>? base = _findById(opts, headerId);
    if (base == null) return;
    row['counterid'] = base['counterid']?.toString() ?? '';
    row['countername'] = base['countername']?.toString() ?? '';
    row['countertype'] = base['countertype']?.toString() ?? '';
    row['countercode'] = base['countercode']?.toString() ?? '';
  }

  static Map<String, dynamic>? _findById(List<Map<String, dynamic>> list, String id) {
    for (final w in list) {
      if (w['counterid']?.toString() == id) return w;
    }
    return null;
  }

  /// Save validation: every product row must own a warehouse.
  /// Returns the 1-based row number of the first missing row, 0 when all are set.
  int validateRows() {
    if (!enabled) return 0;
    final List<Map<String, dynamic>?> rows = getRows();
    for (int i = 0; i < rows.length; i++) {
      final Map<String, dynamic>? row = rows[i];
      final String productid = row?['productid']?.toString() ?? row?['prodid']?.toString() ?? '';
      if (productid.isEmpty) continue;
      if ((row?['counterid']?.toString() ?? '').isEmpty) return i + 1;
    }
    return 0;
  }

  /// Header warehouse is no longer maintained by users: sync it from the first row.
  void syncHeaderCounter() {
    if (!enabled) return;
    for (final row in getRows()) {
      final String productid = row?['productid']?.toString() ?? row?['prodid']?.toString() ?? '';
      if (productid.isEmpty) continue;
      final String id = row?['counterid']?.toString() ?? '';
      if (id.isEmpty) continue;
      setHeaderCounter({
        'counterid': id,
        'countername': row?['countername']?.toString() ?? '',
        'countertype': row?['countertype']?.toString() ?? '',
      });
      return;
    }
  }
}
