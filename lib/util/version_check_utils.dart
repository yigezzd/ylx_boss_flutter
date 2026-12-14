import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_deer/net/http_api.dart';
import 'package:flutter_deer/net/http_helper.dart';
import 'package:flutter_deer/pages/home/widgets/app_update_dialog.dart';
import 'package:flutter_deer/res/constant.dart';
import 'package:flutter_deer/util/device_utils.dart';
import 'package:flutter_deer/util/toast_utils.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sp_util/sp_util.dart';

/// 版本检查更新工具类
///
/// 支持两个调用场景：
/// 1. 应用启动时（用户未登录，operid/opername/account 为空）
/// 2. 个人中心"检查更新"（用户已登录，可获取完整信息）
///
/// 平台差异（iOS 对齐 docs/iOS版本更新接入指南.md）：
/// 1. Android / Web：走业务服务端接口 version/getversion（APK 下载地址 + 强制更新）；
/// 2. iOS：走苹果 iTunes Lookup 公开接口，只比较商店营销版本号（X.Y.Z），
///    点击更新仅跳转 App Store（iOS 无法应用内下载安装），不支持强制更新。
class VersionCheckUtils {
  VersionCheckUtils._();

  /// 构建时通过 --dart-define=FULL_VERSION 注入的完整版本号（保留前导零）
  static const _kFullVersion = String.fromEnvironment('FULL_VERSION');

  /// iOS 上架国家/地区代码：必须覆盖 App 的实际销售区域，否则查不到结果
  static const String _storeCountry = 'cn';

  /// 本地验证开关：`flutter run --dart-define=IOS_UPDATE_MOCK=9.9.9`
  ///
  /// 传值后跳过 iTunes Lookup，直接用该假商店版本走完整弹窗链路；
  /// 不传（默认空）则完全走真实接口，release 包行为不受影响。
  static const String _kMockStoreVersion = String.fromEnvironment('IOS_UPDATE_MOCK');

  /// mock 时「立即更新」的跳转地址，可用 --dart-define=IOS_UPDATE_MOCK_URL 覆盖
  /// 默认指向本项目真实 App Store 应用页（灵犀管店 trackId=6811752828）
  static const String _kMockStoreUrl = String.fromEnvironment(
    'IOS_UPDATE_MOCK_URL',
    defaultValue: 'https://apps.apple.com/cn/app/id6811752828',
  );

  /// 用户点击"稍后提醒"跳过的商店版本号
  /// （iOS 每次冷启动都会检查，记录后同一版本不再打扰；手动检查仍然提示）
  static const String _skippedVersionKey = 'app_update_skipped_version';

  /// 苹果公开接口专用 Dio：不走业务 baseUrl、HMAC 签名与统一错误 Toast
  static final Dio _itunesLookupDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      validateStatus: (_) => true, // 4xx/5xx 也拿响应体，自行判断
    ),
  );

  /// 获取当前应用版本号（四段，如 1.0.2.100）
  ///
  /// Android 的 versionName 在 build.gradle 里已拼成四段；且 versionCode 现在是由版本名
  /// 编码后的整数（如 1.0.3.100 → 10030100），不能再按「version 是否以 versionCode 结尾」
  /// 判断，否则会拼出五段（1.0.3.100.10030100）导致更新比较失效。
  static Future<String> _getAppVersion() async {
    if (_kFullVersion.isNotEmpty) {
      return _kFullVersion;
    }
    final info = await PackageInfo.fromPlatform();
    final build = info.buildNumber;
    if (build.isEmpty || info.version.split('.').length >= 4) {
      return info.version;
    }
    return '${info.version}.$build';
  }

  /// 从本地缓存中读取用户/商户信息
  static Map<String, String> _getUserInfo() {
    String operid = '';
    String opername = '';
    String account = '';

    try {
      final userStr = SpUtil.getString(Constant.user) ?? '';
      if (userStr.isNotEmpty) {
        final userMap = jsonDecode(userStr) as Map<String, dynamic>;
        operid = userMap['userid']?.toString() ?? userMap['operid']?.toString() ?? '';
        opername = userMap['name']?.toString() ?? userMap['opername']?.toString() ?? '';
      }
    } catch (_) {}

    try {
      final storeStr = SpUtil.getString(Constant.store) ?? '';
      if (storeStr.isNotEmpty) {
        final storeMap = jsonDecode(storeStr) as Map<String, dynamic>;
        account = storeMap['account']?.toString() ?? '';
      }
    } catch (_) {}

    return {
      'operid': operid,
      'opername': opername,
      'account': account,
    };
  }

  /// 执行版本检查
  ///
  /// [context] 用于显示更新弹窗的 BuildContext，若为 null 则使用全局 navigatorKey
  /// [silent] 静默模式（启动时使用），接口异常时不弹错误提示
  static Future<void> checkUpdate({
    BuildContext? context,
    bool silent = false,
  }) async {
    // iOS：App Store 版本与业务服务端版本口径不同，单独走苹果公开接口
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return _checkIosUpdate(context: context, silent: silent);
    }

    final ctx = context ?? _getNavigatorContext();
    if (ctx == null) {
      debugPrint('⚠️ VersionCheckUtils: 无法获取 BuildContext，跳过版本检查');
      return;
    }

    try {
      // 1. 获取应用版本号
      final String vcode = await _getAppVersion();

      // 2. 获取设备信息（需确保 Device.initDeviceInfo() 已调用）
      final String machserial = Device.getDeviceSerial();
      final String clientName = Device.getDeviceName();

      // 3. 获取用户/商户信息（未登录时为空）
      final userInfo = _getUserInfo();

      // 4. 构建请求参数
      final params = <String, dynamic>{
        'appid': '10000',
        'clienttype': '9',
        'platform': kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase(),
        'vcode': vcode.replaceAll('.', ''),
        'machserial': machserial,
        'machserialnew': machserial,
        'clientName': clientName,
        'operid': userInfo['operid'] ?? '',
        'opername': userInfo['opername'] ?? '',
        'account': userInfo['account'] ?? '',
        'oemid': '',
      };

      // 5. 调用接口
      final result = await request(
        HttpApi.appCheckVersion,
        params,
        false, // showLoading
        !silent, // showError（静默模式不弹错误）
      );

      // 6. 解析响应 —— data 可能是数组 [{...}] 或 Map {...}
      final rawData = result['data'];
      if (rawData == null || (rawData is List && rawData.isEmpty)) {
        if (!silent) Toast.show('当前已是最新版本');
        return;
      }

      final Map<String, dynamic> versionInfo = rawData is List
          ? (rawData.first as Map<String, dynamic>)
          : (rawData is Map<String, dynamic> ? rawData : {});

      // 兼容多种字段名（优先匹配服务端实际字段 appver / allupdateinfo / updateaddress）
      final String newVersion = versionInfo['appver']?.toString() ??
          versionInfo['version']?.toString() ??
          versionInfo['newVersion']?.toString() ??
          versionInfo['vcode']?.toString() ??
          '';

      // 后端 appver 为去点后的纯数字（如 101105），按当前版本段位还原为点分格式显示（如 1.0.1.105）
      final String displayVersion = _formatVersionDisplay(newVersion, vcode);

      // allupdateinfo 格式示例："v1.0.1.101 20260630 # #1、首次发包"
      // 提取 "#" 分隔后的描述部分，若无法解析则回退到原始值
      String updateDesc = '';
      final String rawUpdateInfo = versionInfo['allupdateinfo']?.toString() ??
          versionInfo['updateinfo']?.toString() ??
          versionInfo['updateDesc']?.toString() ??
          versionInfo['description']?.toString() ??
          versionInfo['memo']?.toString() ??
          versionInfo['remark']?.toString() ??
          '';
      if (rawUpdateInfo.contains('#')) {
        final parts = rawUpdateInfo.split('#');
        // 取 "#" 后面的部分作为更新描述
        final descParts = parts.skip(1).where((s) => s.trim().isNotEmpty);
        updateDesc = descParts.join('\n').trim();
      }
      if (updateDesc.isEmpty) {
        updateDesc = rawUpdateInfo.isNotEmpty ? rawUpdateInfo : '修复了若干问题，优化了使用体验。';
      }

      final String downloadUrl = versionInfo['updateaddress']?.toString() ??
          versionInfo['downloadUrl']?.toString() ??
          versionInfo['url']?.toString() ??
          versionInfo['apkUrl']?.toString() ??
          versionInfo['updateUrl']?.toString() ??
          '';

      final String updateTime = versionInfo['updatetime']?.toString() ?? '';

      final String cname = versionInfo['cname']?.toString() ?? '';

      final bool forceUpdate = versionInfo['forceupdate'] == true ||
          versionInfo['forceupdate'] == 1 ||
          versionInfo['forceUpdate'] == true ||
          versionInfo['forceUpdate'] == 1 ||
          versionInfo['isForce'] == true ||
          versionInfo['isForce'] == 1;

      if (newVersion.isEmpty || downloadUrl.isEmpty) {
        if (!silent) Toast.show('当前已是最新版本');
        return;
      }

      // 7. 版本号比较
      if (_isNewerVersion(vcode, newVersion)) {
        if (!ctx.mounted) return;
        showDialog<void>(
          context: ctx,
          barrierDismissible: !forceUpdate,
          builder: (_) => AppUpdateDialog(
            newVersion: displayVersion,
            // 当前版本（vcode）用于展示「旧版本 → 新版本」
            currentVersion: vcode,
            updateDesc: updateDesc,
            downloadUrl: downloadUrl,
            forceUpdate: forceUpdate,
            updateTime: updateTime,
            cname: cname,
          ),
        );
      } else {
        if (!silent) Toast.show('当前已是最新版本');
      }
    } catch (_) {
      // 静默模式下忽略异常；非静默模式由 http_helper 已 Toast 提示
    }
  }

  // ──────────── iOS：苹果 iTunes Lookup ──────────────────────────────

  /// iOS 版本检查（对齐 docs/iOS版本更新接入指南.md）
  ///
  /// GET https://itunes.apple.com/lookup?bundleId=xxx&country=cn&t=时间戳
  /// 返回 results[0] 的 version / trackViewUrl / releaseNotes。
  /// 本机版本必须用 `PackageInfo.version`（= CFBundleShortVersionString，
  /// 即 pubspec version 的 `X.Y.Z` 部分），不能带 buildNumber、不能用 FULL_VERSION，
  /// 否则会得出"永远有新版本"或"永远已是最新"的错结论。
  static Future<void> _checkIosUpdate({
    BuildContext? context,
    bool silent = false,
  }) async {
    PackageInfo info;
    try {
      info = await PackageInfo.fromPlatform();
    } catch (e) {
      // 插件未注册 / 原生读取失败，不能冒泡到启动流程
      debugPrint('[Update] 读取本机版本失败: $e');
      return;
    }

    final String bundleId = info.packageName; // iOS 上即 CFBundleIdentifier
    if (bundleId.isEmpty) {
      return;
    }

    // 本地验证：App 未上架 / 商店版本不比本机新时，真实接口永远查不到新版本，
    // 用 mock 假版本号把弹窗链路跑通（仅调试用，release 包不传该参数即不生效）
    if (_kMockStoreVersion.isNotEmpty) {
      // 已过 await，使用调用方 context 前确认仍挂载
      if (context != null && !context.mounted) {
        return;
      }
      // mock 仅用于人工验证：启动时的静默检查不弹（首页不打扰），
      // 只有个人中心「检查更新」这类手动调用才弹
      if (silent) {
        debugPrint('[Update] mock 商店版本=$_kMockStoreVersion，静默检查不弹窗');
        return;
      }
      debugPrint('[Update] mock 商店版本=$_kMockStoreVersion（跳过 iTunes Lookup）');
      await _showIosUpdateDialog(
        context: context,
        silent: silent,
        localVersion: info.version,
        storeVersion: _kMockStoreVersion,
        trackViewUrl: _kMockStoreUrl,
        releaseNotes: 'mock 数据：验证 iOS 更新弹窗的展示与「立即更新」跳转',
      );
      return;
    }

    Response<dynamic> response;
    try {
      response = await _itunesLookupDio.get<dynamic>(
        'https://itunes.apple.com/lookup',
        queryParameters: <String, dynamic>{
          'bundleId': bundleId,
          'country': _storeCountry,
          // 时间戳绕过 iTunes 查询缓存，新版本刚上架时能尽快感知
          't': DateTime.now().millisecondsSinceEpoch,
        },
      );
    } catch (e) {
      debugPrint('[Update] iTunes Lookup 异常: $e');
      if (!silent) Toast.show('检查更新失败，请稍后重试');
      return;
    }

    final dynamic data = response.data;
    final dynamic results = data is Map ? data['results'] : null;
    final dynamic first = results is List && results.isNotEmpty ? results.first : null;
    if (first is! Map) {
      // resultCount == 0：未上架 / 审核中 / 地区不可见，一律视为已是最新
      debugPrint(
        '[Update] 商店无匹配 App: bundleId=$bundleId status=${response.statusCode}',
      );
      if (!silent) Toast.show('当前已是最新版本');
      return;
    }

    final String storeVersion = first['version']?.toString() ?? '';
    final String trackViewUrl = first['trackViewUrl']?.toString() ?? '';
    final String releaseNotes = first['releaseNotes']?.toString() ?? '';
    if (storeVersion.isEmpty || trackViewUrl.isEmpty) {
      if (!silent) Toast.show('当前已是最新版本');
      return;
    }

    if (context != null && !context.mounted) {
      return;
    }

    await _showIosUpdateDialog(
      context: context,
      silent: silent,
      localVersion: info.version,
      storeVersion: storeVersion,
      trackViewUrl: trackViewUrl,
      releaseNotes: releaseNotes,
    );
  }

  /// 比对商店版本并按需弹出更新弹窗（真实链路与 IOS_UPDATE_MOCK mock 共用）
  static Future<void> _showIosUpdateDialog({
    required BuildContext? context,
    required bool silent,
    required String localVersion,
    required String storeVersion,
    required String trackViewUrl,
    required String releaseNotes,
  }) async {
    final int compare = compareVersion(storeVersion, localVersion);
    debugPrint(
      '[Update] 商店=$storeVersion 本机=$localVersion '
      '${compare > 0 ? '有新版本' : '已是最新'}',
    );
    if (compare <= 0) {
      if (!silent) Toast.show('当前已是最新版本');
      return;
    }

    // 静默检查（启动时）已跳过该版本则不再打扰；手动检查仍然提示
    if (silent && (SpUtil.getString(_skippedVersionKey) ?? '') == storeVersion) {
      return;
    }

    final ctx = context ?? _getNavigatorContext();
    if (ctx == null || !ctx.mounted) {
      return;
    }

    // iOS 不支持强制更新：统一可跳过（遮罩可关 + 稍后提醒）
    final bool? skipped = await showDialog<bool>(
      context: ctx,
      builder: (_) => AppUpdateDialog(
        newVersion: storeVersion,
        // iOS 用商店营销版本号（X.Y.Z），与本机 CFBundleShortVersionString 同口径
        currentVersion: localVersion,
        updateDesc: releaseNotes.trim().isNotEmpty ? releaseNotes.trim() : '发现新版本，建议立即更新',
        // iOS 点击"立即更新"仅跳 App Store（AppUpdateDialog 内已按平台分叉）
        downloadUrl: trackViewUrl,
      ),
    );
    if (skipped ?? false) {
      SpUtil.putString(_skippedVersionKey, storeVersion);
    }
  }

  /// 获取全局 navigator 的 context
  static BuildContext? _getNavigatorContext() {
    // 延迟导入避免循环依赖
    try {
      // ignore: depend_on_referenced_packages
      final navigatorState = _navigatorKey?.currentState;
      if (navigatorState != null && navigatorState.mounted) {
        return navigatorState.context;
      }
    } catch (_) {}
    return null;
  }

  /// 全局 navigator key 引用（通过 setNavigatorKey 注入）
  static GlobalKey<NavigatorState>? _navigatorKey;

  /// 注入全局 navigatorKey（在 main.dart 中调用）
  static void setNavigatorKey(GlobalKey<NavigatorState> key) {
    _navigatorKey = key;
  }

  /// 将后端返回的纯数字版本号还原为点分格式（如 101105 -> 1.0.1.105）
  ///
  /// 后端 appver 是 vcode 去掉 "." 后的值，按当前版本各段的位数切分还原；
  /// 若已包含 "." 或长度不匹配，则直接返回原值。
  static String _formatVersionDisplay(String newVersion, String currentVersion) {
    if (newVersion.contains('.')) return newVersion;
    final segLens = currentVersion.split('.').map((s) => s.length).toList();
    if (segLens.isEmpty) return newVersion;
    final totalLen = segLens.fold<int>(0, (sum, len) => sum + len);
    if (totalLen != newVersion.length) return newVersion;
    final sb = StringBuffer();
    var pos = 0;
    for (var i = 0; i < segLens.length; i++) {
      if (i > 0) sb.write('.');
      sb.write(newVersion.substring(pos, pos + segLens[i]));
      pos += segLens[i];
    }
    return sb.toString();
  }

  /// 语义化版本比较：a > b 返回 1，相等 0，小于 -1
  ///
  /// 按段比较且缺段补 0（1.0 与 1.0.0 相等），禁止直接字符串比较。
  static int compareVersion(String a, String b) {
    final List<int> pa = a.split('.').map((String e) => int.tryParse(e.trim()) ?? 0).toList();
    final List<int> pb = b.split('.').map((String e) => int.tryParse(e.trim()) ?? 0).toList();
    final int length = pa.length > pb.length ? pa.length : pb.length;
    for (int i = 0; i < length; i++) {
      final int va = i < pa.length ? pa[i] : 0;
      final int vb = i < pb.length ? pb[i] : 0;
      if (va != vb) {
        return va > vb ? 1 : -1;
      }
    }
    return 0;
  }

  /// 比较版本号：target > current 返回 true
  static bool _isNewerVersion(String current, String target) => compareVersion(target, current) > 0;
}
