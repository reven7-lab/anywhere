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

  @override
  String get keybarDirectKeyboard => '系统键盘';

  @override
  String get composeClose => '关闭撰写';

  @override
  String get composeOpen => '撰写回复';

  @override
  String get keybarEscape => 'Esc 键';

  @override
  String get keybarControl => 'Ctrl 修饰键';

  @override
  String get keybarAlt => 'Alt 修饰键';

  @override
  String get keybarTab => 'Tab 键';

  @override
  String get keybarShiftTab => 'Shift+Tab';

  @override
  String get keybarArrowsAndMacros => '方向键与快捷回复';

  @override
  String get keybarLeft => '左方向键';

  @override
  String get keybarDown => '下方向键';

  @override
  String get keybarUp => '上方向键';

  @override
  String get keybarRight => '右方向键';

  @override
  String keybarRunMacro(String name) {
    return '发送快捷回复 $name';
  }

  @override
  String get keybarReturn => '回车';

  @override
  String keybarAnswer(int n) {
    return '回答 $n';
  }

  @override
  String get keybarDeclineEscape => '按 Esc 拒绝';

  @override
  String get composeReply => '回复';

  @override
  String get composeVoiceDisabled => '语音输入已在设置中关闭。';

  @override
  String get composeMicPermission => '语音输入需要麦克风权限。';

  @override
  String composeRemoveAttachment(String name) {
    return '移除 $name';
  }

  @override
  String get composeHint => '输入消息…';

  @override
  String get composePaste => '粘贴剪贴板';

  @override
  String get composeAttachImage => '添加图片';

  @override
  String get composeVoice => '语音输入';

  @override
  String get composeSend => '发送';

  @override
  String get composeListening => '正在聆听…';

  @override
  String get composeDraftSaved => '草稿已保存';

  @override
  String get terminalLinkDetected => '检测到链接';

  @override
  String get terminalCopyUrl => '复制链接';

  @override
  String get terminalToggleSidebar => '显示/隐藏侧栏';

  @override
  String get terminalPaneOverview => '分屏总览';

  @override
  String get terminalActions => '终端操作';

  @override
  String get terminalSwitchObserve => '切换到观察模式';

  @override
  String get terminalSwitchFitPhone => '切换到适配手机';

  @override
  String get terminalSearch => '搜索';

  @override
  String get terminalCopyMode => '复制模式';

  @override
  String get terminalFiles => '文件';

  @override
  String get terminalChanges => '改动';

  @override
  String get terminalWorktrees => '工作树';

  @override
  String get terminalCommandPalette => '命令面板';

  @override
  String get terminalPasteImage => '粘贴图片';

  @override
  String get terminalReconnect => '重新连接';

  @override
  String get terminalScrollToBottom => '滚动到底部';

  @override
  String get terminalSearchHint => '搜索终端…';

  @override
  String get terminalPreviousMatch => '上一个匹配';

  @override
  String get terminalNextMatch => '下一个匹配';

  @override
  String get terminalCloseSearch => '关闭搜索';

  @override
  String get terminalSelectionStart => '拖动选区起点';

  @override
  String get terminalSelectionEnd => '拖动选区终点';

  @override
  String get terminalSelectLine => '选择整行';

  @override
  String get terminalSelectAll => '全选';

  @override
  String get terminalExpandSelection => '扩展选区';

  @override
  String get terminalClearSelection => '清除选区';

  @override
  String get overviewRenamePane => '重命名窗格';

  @override
  String get overviewPaneName => '窗格名称';

  @override
  String get overviewRenameTab => '重命名标签页';

  @override
  String get overviewTabName => '标签页名称';

  @override
  String get overviewRenameSpace => '重命名空间';

  @override
  String get overviewSpaceName => '空间名称';

  @override
  String get overviewSwap => '交换位置';

  @override
  String get overviewSplitHorizontal => '水平分屏';

  @override
  String get overviewSplitVertical => '垂直分屏';

  @override
  String get overviewClosePane => '关闭窗格';

  @override
  String get overviewNoPanes => '这个标签页里没有窗格。';

  @override
  String get overviewSpaceFallback => '空间';

  @override
  String get overviewNewTerminal => '新建终端';

  @override
  String get overviewSpaceActions => '空间操作';

  @override
  String get overviewNewTab => '新建标签页';

  @override
  String get overviewLongPressRename => '长按重命名';

  @override
  String get spacesRecentClosedTabsTitle => '最近关闭的标签页';

  @override
  String get spacesCloseRecentTabs => '关闭最近标签页列表';

  @override
  String get spacesNoRecentTabs => '最近没有关闭的标签页。';

  @override
  String get spacesReopen => '重新打开';

  @override
  String get spacesColorEmoji => '颜色与表情';

  @override
  String get spacesMoveUp => '上移';

  @override
  String get spacesMoveDown => '下移';

  @override
  String get spacesDeleteSpace => '删除空间';

  @override
  String spacesDeleteTitle(String name) {
    return '删除 $name？';
  }

  @override
  String get spacesDeleteBody => '这会删除该空间，并关闭它在远端 Core 上的所有标签页。';

  @override
  String get spacesRecentClosedTabs => '最近关闭的标签页';

  @override
  String get spacesRebuiltConnect => '已重建 · 连接';

  @override
  String get spacesLingerDisabled => '未开启 Linger';

  @override
  String get spacesFullDiskAccess => '需要“完全磁盘访问”权限';

  @override
  String get spacesWorktree => '工作树';

  @override
  String spacesTabCount(int count) {
    return '$count 个标签页';
  }

  @override
  String spacesPaneCount(int count) {
    return '$count 个窗格';
  }

  @override
  String get spacesColorEmojiTitle => '空间颜色与表情';

  @override
  String get spacesEmojiLabel => '表情（可选）';

  @override
  String get spacesEmojiHint => '留空则显示色块';

  @override
  String get shellWelcomeHeadline => '你的 Agent，\n随身可达。';

  @override
  String get shellWelcomeBody => '看到哪些 Agent 在等你、读懂它们做了什么、直接回复，全程走直连 SSH。';

  @override
  String get shellConnectMachine => '连接机器';

  @override
  String get shellTryDemo => '试用演示';

  @override
  String get shellSortInbox => '收件箱排序';

  @override
  String get shellSelectToInspect => '选择一个空间或 Agent 查看';

  @override
  String shellUnread(String label, int count) {
    return '$label，$count 条未读';
  }

  @override
  String get shellJumpAndSearch => '跳转与搜索';

  @override
  String get shellJumpHint => '跳转到终端…';

  @override
  String get sidebarAddMachine => '添加机器';

  @override
  String get sidebarBackToSpaces => '返回空间';

  @override
  String get sidebarBackToTabs => '返回标签页';

  @override
  String get inboxPin => '置顶';

  @override
  String get inboxUnpin => '取消置顶';

  @override
  String get inboxMarkRead => '标为已读';

  @override
  String get inboxMarkUnread => '标为未读';

  @override
  String get inboxWakeTab => '唤醒标签页';

  @override
  String get inboxSettleTab => '归档标签页';

  @override
  String get inboxInterruptEsc => '中断 (Esc)';

  @override
  String get inboxInterrupt => '中断';

  @override
  String inboxPeekSubAgents(int count) {
    return '查看子 Agent（$count）';
  }

  @override
  String get inboxEmptyTitle => '所有 Agent 都很安静';

  @override
  String get inboxEmptyBody => '已连接机器上活跃的编程 Agent 会出现在这里。';

  @override
  String subAgentCount(int count) {
    return '$count 个子 Agent';
  }

  @override
  String inboxSubAgentsNeedYou(int count) {
    return '$count 个待你处理';
  }

  @override
  String inboxSubAgentsWorking(int count) {
    return '$count 个进行中';
  }

  @override
  String get subAgentClose => '关闭子 Agent 列表';

  @override
  String get subAgentKept => '已保留';

  @override
  String get subAgentParked => '已搁置';

  @override
  String get subAgentPeek => '预览';

  @override
  String get subAgentKeep => '保留';

  @override
  String get subAgentPark => '搁置';

  @override
  String get uiNeedsAttention => '需要处理';

  @override
  String uiAttentionCount(int count) {
    return '$count 个需要处理';
  }

  @override
  String get uiExitDemo => '退出演示';

  @override
  String get uiDemo => '演示';

  @override
  String get alertDismiss => '关闭提醒';
}
