// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get commonCancel => '取消';

  @override
  String get commonSave => '保存';

  @override
  String get commonClose => '关闭';

  @override
  String get commonBack => '返回';

  @override
  String get commonDelete => '删除';

  @override
  String get commonRename => '重命名';

  @override
  String get commonRetry => '重试';

  @override
  String get commonConnect => '连接';

  @override
  String get commonDisconnect => '断开';

  @override
  String get commonEdit => '编辑';

  @override
  String get commonAdd => '添加';

  @override
  String get commonOpen => '打开';

  @override
  String get commonCopy => '复制';

  @override
  String get commonApply => '应用';

  @override
  String get commonSettings => '设置';

  @override
  String get commonNew => '新建';

  @override
  String get navInbox => '收件箱';

  @override
  String get navSpaces => '空间';

  @override
  String navInboxUnread(int count) {
    return '收件箱，$count 条未读';
  }

  @override
  String get settingsLanguage => '语言';

  @override
  String get languageSystem => '跟随系统';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageChinese => '简体中文';

  @override
  String get themeSystem => '跟随系统';

  @override
  String get themeDark => '深色';

  @override
  String get themeLight => '浅色';

  @override
  String get statusNeedsYou => '待你处理';

  @override
  String get statusDone => '已完成';

  @override
  String get statusWorking => '进行中';

  @override
  String get statusIdle => '空闲';

  @override
  String get statusPinned => '已置顶';

  @override
  String get ageNow => '刚刚';

  @override
  String ageSeconds(int n) {
    return '$n秒';
  }

  @override
  String ageMinutes(int n) {
    return '$n分钟';
  }

  @override
  String ageHours(int n) {
    return '$n小时';
  }

  @override
  String ageDays(int n) {
    return '$n天';
  }

  @override
  String ageMonths(int n) {
    return '$n个月';
  }
}
