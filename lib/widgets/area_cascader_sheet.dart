import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 省/市/区数据节点（对应 Web 端 src/assets/area-data.json 的 label/children 层级）
class AreaNode {
  const AreaNode({required this.label, this.value = '', this.children = const <AreaNode>[]});

  /// 地区中文名称
  final String label;

  /// 地区编码
  final String value;

  /// 下级地区（省→市→区）
  final List<AreaNode> children;

  static AreaNode fromJson(Map<String, dynamic> json) {
    final rawChildren = json['children'];
    final children = <AreaNode>[];
    if (rawChildren is List) {
      for (final item in rawChildren) {
        if (item is Map) {
          children.add(AreaNode.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return AreaNode(
      label: json['label']?.toString() ?? '',
      value: json['value']?.toString() ?? '',
      children: List<AreaNode>.unmodifiable(children),
    );
  }
}

/// 省市区数据源：懒加载 assets/data/area_data.json 并全局缓存。
///
/// 数据由 ylx-boss（小程序端）tmui 静态数据导出，
/// 直辖市二级为“市辖区”，与 Web 端 area-data.json 命名保持一致。
class AreaData {
  AreaData._(this.provinces);

  /// 省级列表
  final List<AreaNode> provinces;

  static AreaData? _instance;
  static Future<AreaData>? _loading;

  /// 兼容 “/”“空格”“,，、|” 等分隔写法
  static final RegExp _separatorReg = RegExp(r'[\s/,，、|]+');

  /// 获取单例（首次触发资源加载，失败后可重试）
  static Future<AreaData> load() {
    final cached = _instance;
    if (cached != null) {
      return Future<AreaData>.value(cached);
    }
    return _loading ??= _loadFromAssets();
  }

  static Future<AreaData> _loadFromAssets() async {
    try {
      final raw = await rootBundle.loadString('assets/data/area_data.json');
      final decoded = json.decode(raw);
      final nodes = <AreaNode>[];
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) {
            nodes.add(AreaNode.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      }
      final data = AreaData._(List<AreaNode>.unmodifiable(nodes));
      _instance = data;
      return data;
    } finally {
      _loading = null;
    }
  }

  /// 指定省份下的城市列表
  List<AreaNode> citiesOf(int provinceIndex) {
    if (provinceIndex < 0 || provinceIndex >= provinces.length) {
      return const <AreaNode>[];
    }
    return provinces[provinceIndex].children;
  }

  /// 指定省份/城市下的区县列表
  List<AreaNode> districtsOf(int provinceIndex, int cityIndex) {
    final cityNodes = citiesOf(provinceIndex);
    if (cityIndex < 0 || cityIndex >= cityNodes.length) {
      return const <AreaNode>[];
    }
    return cityNodes[cityIndex].children;
  }

  /// 已匹配层级对应的下级节点
  List<AreaNode> _childNodes(List<int> indexes) {
    if (indexes.isEmpty) {
      return provinces;
    }
    if (indexes.length == 1) {
      return citiesOf(indexes[0]);
    }
    if (indexes.length == 2) {
      return districtsOf(indexes[0], indexes[1]);
    }
    return const <AreaNode>[];
  }

  /// 有分隔符时按层级逐段匹配
  List<int> _matchSegments(List<String> segments) {
    final matched = <int>[];
    var levelNodes = provinces;
    for (final segment in segments.take(3)) {
      if (levelNodes.isEmpty) {
        break;
      }
      var index = levelNodes.indexWhere((item) => item.label == segment);
      // 该级只有一个节点（如直辖市的“市辖区”）时直接选中，兼容历史重复写法
      if (index < 0 && levelNodes.length == 1) {
        index = 0;
      }
      if (index < 0) {
        break;
      }
      matched.add(index);
      levelNodes = _childNodes(matched);
    }
    return matched;
  }

  /// 无分隔符时按地区名称逐级前缀匹配（如“北京市市辖区西城区”“广东省深圳市南山区”）
  List<int> _matchByPrefix(String value) {
    final matched = <int>[];
    final matchedLabels = <String>[];
    var levelNodes = provinces;
    var rest = value;
    while (rest.isNotEmpty && levelNodes.isNotEmpty) {
      var index = levelNodes.indexWhere((item) => rest.startsWith(item.label));
      if (index < 0 && levelNodes.length == 1) {
        index = 0;
        // 兼容历史数据中直辖市重复省份的写法（如“北京市北京市西城区”）
        String? duplicate;
        for (final label in matchedLabels) {
          if (rest.startsWith(label)) {
            duplicate = label;
            break;
          }
        }
        if (duplicate != null) {
          rest = rest.substring(duplicate.length);
        }
      }
      if (index < 0) {
        break;
      }
      final label = levelNodes[index].label;
      matched.add(index);
      matchedLabels.add(label);
      if (rest.startsWith(label)) {
        rest = rest.substring(label.length);
      }
      levelNodes = _childNodes(matched);
    }
    return matched;
  }

  /// 已保存值 → 级联索引；同时兼容带分隔符与无分隔符两种存储格式
  List<int> matchPath(String value) {
    final text = value.trim();
    if (text.isEmpty) {
      return const <int>[];
    }
    if (_separatorReg.hasMatch(text)) {
      return _matchSegments(text.split(_separatorReg).where((s) => s.isNotEmpty).toList());
    }
    return _matchByPrefix(text);
  }

  /// 索引钳制到有效范围，避免数据变更后越界
  List<int> clampIndex(List<int> indexes) {
    final provinceIndex = _clamp(_at(indexes, 0), provinces.length);
    final cityIndex = _clamp(_at(indexes, 1), citiesOf(provinceIndex).length);
    final districtIndex = _clamp(_at(indexes, 2), districtsOf(provinceIndex, cityIndex).length);
    return <int>[provinceIndex, cityIndex, districtIndex];
  }

  /// 三级中文名称
  List<String> labelsOf(List<int> indexes) {
    final result = <String>[];
    if (indexes.isEmpty) {
      return result;
    }
    final provinceIndex = indexes[0];
    if (provinceIndex < 0 || provinceIndex >= provinces.length) {
      return result;
    }
    final province = provinces[provinceIndex];
    result.add(province.label);

    if (indexes.length < 2) {
      return result;
    }
    final cityIndex = indexes[1];
    if (cityIndex < 0 || cityIndex >= province.children.length) {
      return result;
    }
    final city = province.children[cityIndex];
    result.add(city.label);

    if (indexes.length < 3) {
      return result;
    }
    final districtIndex = indexes[2];
    if (districtIndex < 0 || districtIndex >= city.children.length) {
      return result;
    }
    result.add(city.children[districtIndex].label);
    return result;
  }

  /// 三级中文名称以 / 拼接（与 Web 端存储格式一致）
  String joinedLabel(List<int> indexes) => labelsOf(indexes).join('/');

  int _at(List<int> indexes, int position) => position < indexes.length ? indexes[position] : 0;

  int _clamp(int index, int length) {
    if (length <= 0 || index < 0) {
      return 0;
    }
    return index >= length ? length - 1 : index;
  }
}

/// 弹出省/市/区三级联动选择器（样式对齐全应用统一底部弹层）。
///
/// [initial] 支持“广东省/深圳市/南山区”与“广东省深圳市南山区”两种已保存格式，
/// 返回以 / 拼接的中文路径，取消返回 null。
Future<String?> showAreaCascader(
  BuildContext context, {
  String initial = '',
  String title = '选择会员地区',
}) async {
  AreaData data;
  try {
    data = await AreaData.load();
  } catch (_) {
    return null;
  }
  if (!context.mounted) {
    return null;
  }
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (c) => _AreaCascaderSheet(data: data, initial: initial, title: title),
  );
}

class _AreaCascaderSheet extends StatefulWidget {
  const _AreaCascaderSheet({required this.data, required this.initial, required this.title});

  final AreaData data;
  final String initial;
  final String title;

  @override
  State<_AreaCascaderSheet> createState() => _AreaCascaderSheetState();
}

class _AreaCascaderSheetState extends State<_AreaCascaderSheet> {
  late List<int> _indexes;
  late FixedExtentScrollController _provinceController;
  late FixedExtentScrollController _cityController;
  late FixedExtentScrollController _districtController;

  @override
  void initState() {
    super.initState();
    final matched = widget.data.matchPath(widget.initial);
    _indexes = widget.data.clampIndex(matched.isEmpty ? const <int>[0, 0, 0] : matched);
    _provinceController = FixedExtentScrollController(initialItem: _indexes[0]);
    _cityController = FixedExtentScrollController(initialItem: _indexes[1]);
    _districtController = FixedExtentScrollController(initialItem: _indexes[2]);
  }

  @override
  void dispose() {
    _provinceController.dispose();
    _cityController.dispose();
    _districtController.dispose();
    super.dispose();
  }

  /// 旧控制器仍挂在即将重建的 picker 上，延迟一帧再释放
  void _releaseLater(ScrollController controller) {
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
  }

  /// 省变化：重置市/区索引并重建对应滚轮
  void _onProvinceChanged(int index) {
    final oldCity = _cityController;
    final oldDistrict = _districtController;
    setState(() {
      _indexes = widget.data.clampIndex(<int>[index, 0, 0]);
      _cityController = FixedExtentScrollController(initialItem: _indexes[1]);
      _districtController = FixedExtentScrollController(initialItem: _indexes[2]);
    });
    _releaseLater(oldCity);
    _releaseLater(oldDistrict);
  }

  /// 市变化：重置区索引并重建区滚轮
  void _onCityChanged(int index) {
    final oldDistrict = _districtController;
    setState(() {
      _indexes = widget.data.clampIndex(<int>[_indexes[0], index, 0]);
      _districtController = FixedExtentScrollController(initialItem: _indexes[2]);
    });
    _releaseLater(oldDistrict);
  }

  /// 区变化：仅记录索引，无需重建
  void _onDistrictChanged(int index) {
    _indexes = widget.data.clampIndex(<int>[_indexes[0], _indexes[1], index]);
  }

  Widget _buildPicker({
    required FixedExtentScrollController controller,
    required List<String> items,
    required ValueChanged<int> onChanged,
    required Color textColor,
  }) {
    return CupertinoPicker(
      scrollController: controller,
      itemExtent: 36,
      onSelectedItemChanged: onChanged,
      children: items
          .map((label) => Center(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, color: textColor))))
          .toList(growable: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textColor = theme.colorScheme.onSurface;
    final cityNodes = widget.data.citiesOf(_indexes[0]);
    final districtNodes = widget.data.districtsOf(_indexes[0], _indexes[1]);
    return SizedBox(
      height: 300,
      child: Column(
        children: [
          SizedBox(
            height: 50,
            child: Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('取消', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                ),
                Expanded(
                  child: Center(
                    child: Text(widget.title,
                        style:
                            TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: textColor)),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, widget.data.joinedLabel(_indexes)),
                  child: Text('确定', style: TextStyle(color: theme.colorScheme.primary)),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.dividerColor),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: _buildPicker(
                    controller: _provinceController,
                    items: widget.data.provinces.map((e) => e.label).toList(growable: false),
                    onChanged: _onProvinceChanged,
                    textColor: textColor,
                  ),
                ),
                Expanded(
                  child: _buildPicker(
                    controller: _cityController,
                    items: cityNodes.map((e) => e.label).toList(growable: false),
                    onChanged: _onCityChanged,
                    textColor: textColor,
                  ),
                ),
                Expanded(
                  child: _buildPicker(
                    controller: _districtController,
                    items: districtNodes.map((e) => e.label).toList(growable: false),
                    onChanged: _onDistrictChanged,
                    textColor: textColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
