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

  @override
  String get jumpSearchCommandsHint => '搜索命令…';

  @override
  String get jumpSearchHint => '跳转到终端…';

  @override
  String get jumpClearSearch => '清除搜索';

  @override
  String get jumpGroupCommands => '命令';

  @override
  String get jumpGroupMatches => '匹配结果';

  @override
  String get jumpLoading => '正在加载…';

  @override
  String get jumpMachineKind => '机器';

  @override
  String get jumpSpaceKind => '空间';

  @override
  String get jumpNoMatches => '没有匹配的终端、空间或子 Agent。';

  @override
  String get paletteZoomIn => '放大终端';

  @override
  String get paletteZoomOut => '缩小终端';

  @override
  String get paletteZoomReset => '重置终端缩放';

  @override
  String paletteZoomResetSubtitle(String size) {
    return '字号恢复为 $size sp';
  }

  @override
  String paletteSwitchTheme(String theme) {
    return '切换主题：$theme';
  }

  @override
  String get paletteAppearance => '外观';

  @override
  String get paletteNextAgent => '下一个待处理的 Agent';

  @override
  String get paletteNextAgentSubtitle => '按收件箱顺序跳到下一项';

  @override
  String get palettePrevAgent => '上一个待处理的 Agent';

  @override
  String get palettePrevAgentSubtitle => '按收件箱顺序跳到上一项';

  @override
  String get paletteDemoEnable => '开启演示模式';

  @override
  String get paletteDemoDisable => '关闭演示模式';

  @override
  String get paletteDemoSubtitle => '切换离线交互式演示空间';

  @override
  String get paletteOpenMachines => '打开机器';

  @override
  String get paletteOpenMachinesSubtitle => 'SSH 配置、跳板机、凭据与就绪检查';

  @override
  String get paletteOpenSettings => '打开设置';

  @override
  String get paletteOpenSettingsSubtitle => '外观、Ghostty 主题、字体、按键栏与听写';

  @override
  String get paletteNewTerminal => '新建终端 / Agent';

  @override
  String get paletteNewTerminalSubtitle => '启动已安装的 Agent、模板、命令或空间';

  @override
  String get paletteOpenFiles => '打开远程文件';

  @override
  String get paletteOpenFilesSubtitle => '浏览当前空间的目录';

  @override
  String get paletteOpenChanges => '查看远程改动并提交';

  @override
  String get paletteOpenChangesSubtitle => '查看 git 状态、diff 并提交';

  @override
  String get paletteWorktrees => '管理 Git 工作树';

  @override
  String get paletteWorktreesSubtitle => '新建、打开或删除关联的工作树';

  @override
  String get paletteReopenTab => '重新打开最近的标签页';

  @override
  String get paletteReopenTabSubtitle => '恢复最近关闭的标签页';

  @override
  String get paletteNoMatches => '没有匹配的命令。';

  @override
  String get paletteSwitchToJump => '切换到跳转';

  @override
  String get paletteSwitchToCommands => '切换到命令';

  @override
  String get newMenuConnectFirst => '请先连接一台机器，才能发现 Agent 与模板。';

  @override
  String get newMenuTitle => '新建终端 / Agent';

  @override
  String get newMenuNoMachine => '没有已连接的机器';

  @override
  String get newMenuStale => '已过期';

  @override
  String get newMenuCached => '已缓存';

  @override
  String get newMenuRefresh => '刷新已安装的 Agent 与模板';

  @override
  String get newMenuActionFailed => '操作失败';

  @override
  String get newMenuLoading => '正在加载缓存的 Agent 与模板…';

  @override
  String get newMenuDefaultShell => '默认 Shell（终端）';

  @override
  String newMenuDefaultShellSubtitle(String folder) {
    return '在 $folder 打开默认登录 shell';
  }

  @override
  String get newMenuInstalledAgents => '已安装的 Agent';

  @override
  String get newMenuNoInstalledAgents => '这台机器没有上报已安装的 Agent CLI。';

  @override
  String get newMenuNotDetected => '机器上未检测到';

  @override
  String get newMenuTemplates => '模板';

  @override
  String get newMenuNoTemplates => '这台机器上没有配置 Agent 模板。';

  @override
  String get newMenuCustomCommand => '自定义命令';

  @override
  String get newMenuCommand => '命令';

  @override
  String get newMenuCommandHint => '例如 zsh、claude 或 cargo test';

  @override
  String get newMenuCommandRequired => '请输入要启动的命令';

  @override
  String get newMenuWorkingDirectory => '工作目录（可选）';

  @override
  String get newMenuLaunch => '启动终端';

  @override
  String get newMenuSpaceActions => '空间与工作树操作';

  @override
  String get newMenuNewSpace => '新建空间';

  @override
  String get newMenuNewWorktree => '新建工作树';

  @override
  String get newMenuOpenWorktree => '打开工作树';

  @override
  String get newMenuInstalled => '已安装';

  @override
  String get newMenuNotInstalled => '未安装';

  @override
  String get newMenuSpaceName => '空间名称';

  @override
  String get newMenuSpaceNameHint => '例如 billing-api';

  @override
  String get newMenuRequired => '必填';

  @override
  String get newMenuRemoteFolder => '远程目录';

  @override
  String get newMenuEmoji => '前置表情（可选）';

  @override
  String get newMenuEmojiHelper => '可选，作为空间的头像标记';

  @override
  String get newMenuIdentityTone => '标识色';

  @override
  String newMenuSpaceColor(String color) {
    return '空间颜色 $color';
  }

  @override
  String get newMenuCreateSpace => '创建空间';

  @override
  String get worktreeAttached => '已将工作树挂载为嵌套空间。';

  @override
  String worktreeCreated(String name) {
    return '已创建工作树 $name 及其嵌套空间。';
  }

  @override
  String worktreeRemoved(String name) {
    return '已删除工作树 $name。';
  }

  @override
  String get worktreeTitle => 'Git 工作树';

  @override
  String get worktreeRefresh => '刷新工作树';

  @override
  String get worktreeNew => '新建工作树';

  @override
  String get worktreeOpenByPath => '按路径打开';

  @override
  String get worktreeOperationFailed => '工作树操作失败';

  @override
  String get worktreeSection => '工作树';

  @override
  String get worktreeLoading => '正在加载工作树…';

  @override
  String get worktreeEmpty => '这个目录下没有找到 Git 工作树。';

  @override
  String get worktreeMain => '主';

  @override
  String get worktreeLinked => '关联';

  @override
  String get worktreeLocked => '已锁定';

  @override
  String get worktreeLockedTitle => '工作树已锁定';

  @override
  String worktreeLockReason(String reason) {
    return '锁定原因：$reason';
  }

  @override
  String get worktreeOpenAsSpace => '作为空间打开';

  @override
  String get worktreeRemove => '删除';

  @override
  String get worktreeOpenExisting => '打开已有工作树';

  @override
  String get worktreePath => '工作树路径';

  @override
  String get worktreePathRequired => '请输入工作树路径';

  @override
  String get worktreeCreateFailed => '创建失败';

  @override
  String get worktreeBranchName => '分支名';

  @override
  String get worktreeBranchHint => '例如 feat/retry-jitter';

  @override
  String get worktreeBranchRequired => '请填写分支名';

  @override
  String get worktreeBaseRef => '基准 ref（可选）';

  @override
  String get worktreeBaseRefHint => '例如 main 或 origin/main';

  @override
  String get worktreeTargetDir => '目标目录路径';

  @override
  String get worktreeTargetDirHelper => '根据分支名自动生成';

  @override
  String get worktreeCreating => '正在创建…';

  @override
  String get worktreeCreate => '创建工作树';

  @override
  String get worktreeRemoveTitle => '删除工作树';

  @override
  String get worktreeRemoveFailed => '删除失败';

  @override
  String get worktreeMainCannotRemove => '主工作树不能删除';

  @override
  String get worktreeOnlyLinked => '只能删除关联的工作树。';

  @override
  String get worktreeDirty => '工作树有未提交改动';

  @override
  String get worktreeDirtyBody => '存在未提交的改动或未跟踪的文件，删除后将永久丢失。';

  @override
  String get worktreeUnpushed => '子模块有未推送提交';

  @override
  String worktreeUnpushedBody(String names) {
    return '这些子模块有未推送的提交：$names';
  }

  @override
  String get worktreeLockedFirst => '工作树已锁定，请先解锁';

  @override
  String worktreeLockedBody(String reason) {
    return '锁定原因：$reason。删除前请先运行 `git worktree unlock`；锁定期间无法强制删除。';
  }

  @override
  String get worktreeConfirmForce => '确认强制删除';

  @override
  String get worktreeConfirmForceBody => '跳过安全检查，永久丢弃本地工作树状态。';

  @override
  String get worktreeClean => '工作树是干净的';

  @override
  String get worktreeCleanBody => '没有未提交的文件、未推送的子模块或锁。';

  @override
  String get worktreeForceRemove => '强制删除';

  @override
  String get filesCopiedPath => '已复制路径';

  @override
  String get filesInsertedPath => '已将路径插入终端';

  @override
  String get filesSentPath => '已将路径发送到当前终端';

  @override
  String get filesPreviewTitle => '文件预览';

  @override
  String get filesTitle => '远程文件';

  @override
  String get filesBack => '返回文件树';

  @override
  String get filesError => '远程文件出错';

  @override
  String get filesListing => '正在列出远程目录…';

  @override
  String get filesTruncated => '目录列表已截断';

  @override
  String get filesTruncatedBody => '每个目录最多显示 500 项（总上限 5,000 项）。打开子目录可查看更深的路径。';

  @override
  String get filesEmpty => '目录为空。';

  @override
  String get filesLoadingPreview => '正在加载文件预览…';

  @override
  String filesLines(int count) {
    return '$count 行';
  }

  @override
  String get filesInsertPath => '插入路径到终端';

  @override
  String get filesCopyPath => '复制路径';

  @override
  String get filesPreviewTruncated => '预览已在 400 KiB 处截断';

  @override
  String get filesPreviewTruncatedBody => '只读预览仅显示文件的前 400 KiB。';

  @override
  String get filesBinary => '二进制文件无法预览';

  @override
  String get filesBinaryBody => '仍可复制它的远程路径，或插入到终端。';

  @override
  String get changesDiffTitle => '统一 diff';

  @override
  String get changesTitle => '远程改动';

  @override
  String get changesBack => '返回改动文件列表';

  @override
  String get changesRefresh => '刷新仓库状态';

  @override
  String get changesFailed => 'Git 操作失败';

  @override
  String changesCommitted(String hash) {
    return '已提交 $hash';
  }

  @override
  String get changesDetached => 'HEAD（游离）';

  @override
  String changesDirty(int count) {
    return '$count 处改动';
  }

  @override
  String changesSummary(int staged, int unstaged, int untracked) {
    return '已暂存 $staged · 未暂存 $unstaged · 未跟踪 $untracked';
  }

  @override
  String get changesLoading => '正在检查仓库改动…';

  @override
  String get changesClean => '工作树是干净的。';

  @override
  String get changesTruncated => '改动文件列表已截断';

  @override
  String get changesTruncatedBody => '仓库中改动的文件超过了显示上限。';

  @override
  String get changesStaged => '已暂存';

  @override
  String get changesUnstaged => '未暂存';

  @override
  String get changesUntracked => '未跟踪';

  @override
  String get changesBinaryTag => '二进制';

  @override
  String get changesLoadingDiff => '正在加载 diff…';

  @override
  String get changesDiffTruncated => 'diff 已在 1500 行处截断';

  @override
  String get changesDiffTruncatedBody => '为便于在手机上显示，大型 diff 最多显示 1500 行。';

  @override
  String get changesBinary => '二进制文件有改动';

  @override
  String get changesBinaryBody => '二进制文件无法显示文本 diff。';

  @override
  String get changesCommitHint => '提交说明…';

  @override
  String get changesCommitting => '正在提交…';

  @override
  String get changesCommit => '全部暂存并提交';

  @override
  String appUnlockKeyFor(String name) {
    return '解锁 $name 的密钥';
  }

  @override
  String get appStartFailed => '无法启动 anywhere 核心';
}
