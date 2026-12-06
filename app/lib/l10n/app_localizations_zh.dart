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
  String get navMachines => '机器';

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
  String get keybarLeft => '左方向键';

  @override
  String get keybarDown => '下方向键';

  @override
  String get keybarUp => '上方向键';

  @override
  String get keybarRight => '右方向键';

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
  String get terminalResetLayout => '重置布局';

  @override
  String terminalResetLayoutWithZoom(int percent) {
    return '$percent% · 重置';
  }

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

  @override
  String get settingsError => '设置出错';

  @override
  String get settingsSectionMachines => '机器';

  @override
  String get settingsAddMachine => '添加机器';

  @override
  String get settingsSectionLook => '显示';

  @override
  String get settingsAppearance => '外观';

  @override
  String get settingsTerminalTheme => '终端配色';

  @override
  String get settingsFont => '字体';

  @override
  String get settingsSectionInput => '输入';

  @override
  String get settingsDictation => '语音输入';

  @override
  String get settingsSectionMore => '更多';

  @override
  String get settingsDemoMode => '演示模式';

  @override
  String get settingsAlertsBackup => '提醒与备份';

  @override
  String get settingsAbout => '关于与许可';

  @override
  String get settingsMachineJump => '跳板';

  @override
  String get settingsMachineDirect => '直连';

  @override
  String get settingsMachineConnecting => '连接中';

  @override
  String get settingsMachineDegraded => '不稳定';

  @override
  String get settingsMachineAuth => '待认证';

  @override
  String get settingsMachineVerify => '待验证';

  @override
  String get settingsMachineOffline => '离线';

  @override
  String get dictationOnDevice => '本机';

  @override
  String get dictationSystem => '系统';

  @override
  String get dictationOff => '关闭';

  @override
  String get appearanceGhosttyApplied => '已应用自定义 Ghostty 终端配色。';

  @override
  String get appearancePasteGhosttyButton => '粘贴 / 导入 Ghostty 配色配置';

  @override
  String get appearanceFontFamily => '终端字体';

  @override
  String get appearanceFontSize => '字号';

  @override
  String get appearanceLigatures => '编程连字';

  @override
  String get appearanceContrastBoost => '增强对比度';

  @override
  String get appearanceContrastBoostHint => '提高终端文字的最低对比度';

  @override
  String get appearanceScrollSpeed => '滚动速度';

  @override
  String get appearanceGhosttyDialogTitle => '粘贴 Ghostty 配色配置';

  @override
  String get appearanceGhosttyPreview => '预览 · 前景/背景/光标';

  @override
  String get appearanceImportThemeFile => '导入配色文件';

  @override
  String get appearanceGhosttyLines => 'Ghostty 配色行';

  @override
  String get appearanceApplyTheme => '应用配色';

  @override
  String get appearanceZoomOut => '缩小';

  @override
  String get appearanceZoomReset => '重置';

  @override
  String get appearanceZoomIn => '放大';

  @override
  String get dictationSystemHint => '使用系统语音识别';

  @override
  String get dictationOnDeviceHint => '本机离线语音模型';

  @override
  String get dictationOffHint => '停用语音输入';

  @override
  String get dictationWifiOnly => '仅在 Wi-Fi 下下载模型';

  @override
  String get dictationPrepareModel => '准备离线模型';

  @override
  String get dictationWifiRequired => '下载离线语音模型需要 Wi-Fi';

  @override
  String get dictationWifiRequiredBody =>
      '请连接 Wi-Fi，或关闭“仅在 Wi-Fi 下下载”，以下载本机语音包。';

  @override
  String get dictationStatusReady => '就绪';

  @override
  String get dictationStatusDownloading => '下载中';

  @override
  String get dictationStatusNeedsWifi => '需要 Wi-Fi';

  @override
  String get dictationStatusNotInstalled => '未安装';

  @override
  String get backupExportTitle => '导出配置 JSON';

  @override
  String get backupNonSecretTitle => '仅备份非机密内容';

  @override
  String get backupNonSecretBody => 'JSON 导出不包含私钥、密码短语和 CA 证书。';

  @override
  String get backupCopyJson => '复制 JSON';

  @override
  String get backupImported => '已导入配置 JSON。';

  @override
  String get alertsSection => '提醒';

  @override
  String get alertsSounds => '提醒音效';

  @override
  String get alertsMuteAll => '全部静音';

  @override
  String get alertsPreviewBlocked => '试听“需要处理”';

  @override
  String get alertsPreviewDone => '试听“已完成”';

  @override
  String get backupSection => '工作树与配置备份';

  @override
  String get backupWorktreeDir => '默认工作树目录';

  @override
  String get backupWorktreeSaved => '已保存默认工作树目录。';

  @override
  String get backupImportTitle => '导入配置 JSON';

  @override
  String get backupInvalidJson => 'JSON 无效';

  @override
  String get backupPickFile => '选择 JSON 文件';

  @override
  String get backupPasteJson => '粘贴配置 JSON';

  @override
  String get backupExpectedObject => '需要一个 JSON 对象';

  @override
  String get backupImport => '导入';

  @override
  String get settingsAboutTagline => 'herdr-core 的移动终端与编程智能体客户端。';

  @override
  String settingsAboutVersion(String version) {
    return '版本 $version';
  }

  @override
  String settingsAboutEngine(String engine) {
    return '终端引擎：$engine';
  }

  @override
  String get settingsAboutLicenses => '许可';

  @override
  String get machinesProfileSaved => '已保存 SSH 配置。';

  @override
  String get machinesJumpHostSaved => '已保存跳板机。';

  @override
  String get machinesTitle => '机器与 SSH';

  @override
  String get machinesRefresh => '刷新机器与就绪状态';

  @override
  String get machinesTabMachines => '机器';

  @override
  String get machinesTabJumpHosts => '跳板机';

  @override
  String get machinesTabJumpHostsSemantics => '跳板机';

  @override
  String get machinesTabCredentials => '凭据';

  @override
  String get machinesTabImport => '导入';

  @override
  String get machinesTabImportSemantics => '导入与发现';

  @override
  String get machinesAddProfile => '添加 SSH 配置';

  @override
  String get machinesEmpty => '还没有机器。添加 SSH 配置，或导入 ~/.ssh/config。';

  @override
  String get machinesError => '机器出错';

  @override
  String machinesVia(String name) {
    return '经由 $name';
  }

  @override
  String get machinesRebuiltHint => '已重建 · 需重新连接';

  @override
  String machinesSameCoreAs(String name) {
    return '与 $name 是同一个 Core，内容已在那边显示。要两个都用，请在其中一份的「高级」里填不同的 HC_SESSION。';
  }

  @override
  String get machinesDeleteProfile => '删除 SSH 配置';

  @override
  String get machinesFdaTitle => '需要 macOS 完全磁盘访问权限';

  @override
  String get machinesLingerTitle => 'Linux loginctl Linger 未启用';

  @override
  String machinesFdaBody(String binary) {
    return '请为 $binary 授予完全磁盘访问权限，以便智能体访问受保护的文件夹。';
  }

  @override
  String machinesLingerBody(String user) {
    return '请为 $user 启用 linger，以便 SSH 断开后 Core 仍保持运行。';
  }

  @override
  String get machinesThisUser => '当前用户';

  @override
  String get machinesCopyFix => '复制修复命令';

  @override
  String get machinesFixCopied => '已将修复命令复制到剪贴板。';

  @override
  String get machinesAddJumpHost => '添加跳板机';

  @override
  String get machinesJumpHostsHeader => '跳板机 · 最多 1 跳';

  @override
  String get machinesJumpHostsEmpty => '还没有跳板机。添加一个即可访问堡垒机后面的机器。';

  @override
  String get machinesEditJumpHost => '编辑跳板机';

  @override
  String get machinesDeleteJumpHost => '删除跳板机';

  @override
  String get machinesAddEasyTier => '添加 EasyTier 网络';

  @override
  String get machinesEasyTierHeader => 'EasyTier · 仅应用内生效';

  @override
  String get machinesEasyTierEmpty => '还没有 EasyTier 网络。流量仅在应用内生效，无需系统 VPN 权限。';

  @override
  String get machinesEasyTierSaved => 'EasyTier 网络已保存。';

  @override
  String get machinesEditEasyTier => '编辑 EasyTier 网络';

  @override
  String get machinesDeleteEasyTier => '删除 EasyTier 网络';

  @override
  String machinesViaEasyTier(String name) {
    return '经 EasyTier $name';
  }

  @override
  String machinesEasyTierPeersCount(int count) {
    return '$count 个节点';
  }

  @override
  String get machinesStateConnected => '已连接';

  @override
  String get machinesStateDegraded => '不稳定';

  @override
  String get machinesStateAuthPaused => '认证已暂停';

  @override
  String get machinesStateSuspended => '已挂起';

  @override
  String get machinesStateConnectingJump => '正在连接跳板机';

  @override
  String get machinesStateConnecting => '连接中';

  @override
  String get machinesStateVerifyingHostKey => '正在验证主机密钥';

  @override
  String get machinesStateAuthenticating => '认证中';

  @override
  String get machinesStateHandshaking => '握手中';

  @override
  String get machinesStateOffline => '离线';

  @override
  String get profileAdvanced => '高级';

  @override
  String get profileHost => '主机';

  @override
  String get profileHostHint => 'IP 或主机名';

  @override
  String get profileRequired => '必填';

  @override
  String get profilePort => '端口';

  @override
  String get signInMethod => '认证方式';

  @override
  String get signInPassword => '密码';

  @override
  String get signInKey => '密钥';

  @override
  String get signInAsk => '每次询问';

  @override
  String get signInPasswordRequired => '请输入密码';

  @override
  String get signInPasswordSaved => '已保存，留空保持不变';

  @override
  String get signInShowPassword => '显示密码';

  @override
  String get signInHidePassword => '隐藏密码';

  @override
  String get signInPasswordHelper => '保存在本机的安全存储中，不以明文存放。';

  @override
  String get signInAskHelper => '每次连接时临时输入密码或验证码，不会保存。';

  @override
  String get signInKeyRequired => '请选择密钥';

  @override
  String get signInNoKeys => '还没有密钥，请先在「凭据」中添加。';

  @override
  String get profileNewTitle => '新建 SSH 配置';

  @override
  String get profileEditTitle => '编辑 SSH 配置';

  @override
  String get profileSectionMachine => '机器';

  @override
  String get profileName => '名称';

  @override
  String get profileNameHint => '例如 gpu-box';

  @override
  String get profileNameRequired => '请填写名称';

  @override
  String get profileUsername => '用户名';

  @override
  String get profileUsernameHint => '例如 ubuntu';

  @override
  String get profileUsernameRequired => '请填写用户名';

  @override
  String get profileSectionRoute => '路由';

  @override
  String get profileJumpHost => '跳板机';

  @override
  String get profileJumpHostHelper => '直连，或经由一台跳板机。';

  @override
  String get profileDirect => '直连（0 跳）';

  @override
  String get profileSectionAuth => '认证';

  @override
  String get profileHcSession => '覆盖 HC_SESSION';

  @override
  String get profileOptional => '可选';

  @override
  String get profileHerdrBin => 'herdr-core 可执行文件';

  @override
  String get profileHerdrBinHint => '可选，覆盖路径';

  @override
  String get profileEnabled => '启用';

  @override
  String get jumpHostNewTitle => '新建跳板机';

  @override
  String get jumpHostEditTitle => '编辑跳板机';

  @override
  String get jumpHostSection => '跳板机';

  @override
  String get jumpHostNameHint => '例如 corp-jump';

  @override
  String get profileEasyTierNetwork => 'EasyTier 网络';

  @override
  String get profileEasyTierHelper => '可选应用内加密组网，不影响系统和其他应用。';

  @override
  String get profileEasyTierNone => '无（直接网络）';

  @override
  String get easyTierNewTitle => '新建 EasyTier 网络';

  @override
  String get easyTierEditTitle => '编辑 EasyTier 网络';

  @override
  String get easyTierSectionNetwork => '网络';

  @override
  String get easyTierNameHint => '例如 home-mesh';

  @override
  String get easyTierNetworkName => '网络名称';

  @override
  String get easyTierNetworkNameHint => '例如 my-lab-mesh';

  @override
  String get easyTierNetworkNameRequired => '请填写网络名称';

  @override
  String get easyTierNetworkSecret => '网络密钥';

  @override
  String get easyTierNetworkSecretSaved => '已存入安全库，留空保持不变';

  @override
  String get easyTierNetworkSecretHelper => '保存在设备安全存储中，请使用高强度密钥。';

  @override
  String get easyTierPeers => '节点地址（Peer URLs）';

  @override
  String get easyTierPeersHint => 'tcp://peer.example.com:11010';

  @override
  String get easyTierPeersHelper => '每行一个地址，仅允许 tcp://、udp://、ws://、wss://';

  @override
  String get easyTierPeersRequired => '请至少填写一个有效节点地址（tcp/udp/ws/wss）';

  @override
  String get easyTierSectionSecurity => '安全与路由';

  @override
  String get easyTierEncryption => '加密算法';

  @override
  String get easyTierIpv4 => '静态 IPv4（CIDR）';

  @override
  String get easyTierIpv4Hint => '留空自动 DHCP（例如 10.144.144.2/24）';

  @override
  String get easyTierIpv4Invalid => '请使用 CIDR 格式，例如 10.144.144.2/24';

  @override
  String get easyTierDisableP2p => '仅中继（禁用 P2P）';

  @override
  String get easyTierStunServers => '自定义 STUN 服务器（可选）';

  @override
  String get easyTierStunServersHint => '留空禁用 STUN（例如 stun.example.com:3478）';

  @override
  String get easyTierStunServersHelper =>
      '留空即彻底关闭 STUN（不触达 easytier.cn 或第三方 STUN）。每行一个 host 或 host:port。';

  @override
  String get easyTierStunServersInvalid =>
      '请使用 host 或 host:port 格式（禁用 txt: 与协议前缀）';

  @override
  String get easyTierInAppNotice =>
      '仅在 Anywhere 应用进程内运行（无 TUN、无系统 VPN、无本地监听端口）。';

  @override
  String get authFieldPassphrase => '密钥密码短语';

  @override
  String get authFieldPassword => 'SSH 密码';

  @override
  String get authFieldCode => '验证码';

  @override
  String get authHopJumpHost => '跳板机';

  @override
  String get authHopTarget => '目标';

  @override
  String get authKindPassphrase => '密码短语';

  @override
  String get authKindPassword => '密码';

  @override
  String get authKindInteractive => 'MFA / 交互式';

  @override
  String get authTitle => 'SSH 认证';

  @override
  String get authShowValue => '显示内容';

  @override
  String get authHideValue => '隐藏内容';

  @override
  String get authMemoryOnly => '输入的密钥信息仅保存在内存中，不会写入 SQLite。';

  @override
  String get authSubmit => '认证';

  @override
  String get hostKeyTitle => '验证主机密钥';

  @override
  String get hostKeyHost => '主机';

  @override
  String get hostKeyAlgorithm => '算法';

  @override
  String get hostKeyFingerprint => 'SHA-256 指纹';

  @override
  String get hostKeyPreviousFingerprint => '之前信任的指纹';

  @override
  String get hostKeyCertificate => 'OpenSSH 主机证书';

  @override
  String get hostKeyAnyPrincipal => '（任意）';

  @override
  String get hostKeyReject => '拒绝';

  @override
  String get hostKeyAcceptOnce => '仅接受本次';

  @override
  String get hostKeyReplaceTrust => '替换并信任密钥';

  @override
  String get hostKeyAcceptTrust => '接受并信任';

  @override
  String get hostKeyUnknownTitle => '未知的主机密钥';

  @override
  String get hostKeyUnknownBody => '信任这台远程机器前，请通过其他渠道核对此指纹。';

  @override
  String get hostKeyChangedTitle => '主机密钥已变更 — 可能存在中间人攻击';

  @override
  String get hostKeyChangedBody =>
      '当前密钥与 known_hosts 中保存的记录不一致。仅当你确实重建过这台主机时才继续。';

  @override
  String get hostKeyRevokedTitle => '主机密钥已被吊销';

  @override
  String get hostKeyRevokedBody => '此密钥已在 known_hosts 中被明确吊销。为保护你的安全，已禁止接受。';

  @override
  String get hostKeyCertInvalidTitle => '主机证书验证失败';

  @override
  String get hostKeyCertInvalidBody => '当前 OpenSSH 主机证书已过期、不受信任，或与主机名不匹配。';

  @override
  String get importerNeedConfig => '请先粘贴或选择 ~/.ssh/config 文件。';

  @override
  String importerImported(int jumpHosts, int profiles) {
    return '已导入 $jumpHosts 台跳板机和 $profiles 个 SSH 配置。';
  }

  @override
  String get importerNeedMachine => '请至少连接一台机器，再运行三源发现。';

  @override
  String importerAdded(String name) {
    return '已将“$name”添加为 SSH 配置。';
  }

  @override
  String get importerFailed => '操作失败';

  @override
  String get importerSection => '~/.ssh/config 单跳导入';

  @override
  String get importerDescription =>
      '导入直连（0 跳）和经单台跳板机（1 跳）的条目。多跳链路（超过 1 跳）会列为已跳过。';

  @override
  String get importerPasteConfig => '粘贴 ~/.ssh/config';

  @override
  String get importerPickFile => '选择文件';

  @override
  String get importerParsing => '解析中…';

  @override
  String get importerParse => '解析配置';

  @override
  String importerImportable(int profiles, int jumpHosts) {
    return '可导入：$profiles 个配置 · $jumpHosts 台跳板机';
  }

  @override
  String get importerJumpHostBadge => '跳板机';

  @override
  String get importerOneHop => '1 跳';

  @override
  String get importerDirect => '直连';

  @override
  String importerSkipped(int count) {
    return '已跳过的条目（$count）';
  }

  @override
  String get importerImporting => '导入中…';

  @override
  String importerImportAll(int profiles, int jumpHosts) {
    return '导入 $profiles 个配置和 $jumpHosts 台跳板机';
  }

  @override
  String get importerDiscoverySection => '三源级联发现';

  @override
  String get importerDiscoveryDescription =>
      '从已连接的机器合并 hc machine、远端 ~/.ssh/config 和 tailscale status --json 的结果。';

  @override
  String get importerSeedMachine => '发现起点机器';

  @override
  String get importerDiscovering => '发现中…';

  @override
  String get importerDiscover => '发现机器';

  @override
  String get importerAddAsProfile => '添加为 SSH 配置';

  @override
  String get credentialsKeyGenerated => '密钥已生成';

  @override
  String get credentialsStoredInVault => '私钥只保存在系统 CredentialVault 中。';

  @override
  String get credentialsFingerprint => 'SHA-256 指纹';

  @override
  String get credentialsPublicKey => '公钥（OpenSSH）';

  @override
  String get credentialsDone => '完成';

  @override
  String get credentialsCopyPublicKey => '复制公钥';

  @override
  String get credentialsImported => '已将 SSH 凭据导入 CredentialVault。';

  @override
  String credentialsCertReplacedReconnecting(int count) {
    return '已原地替换 OpenSSH CA 证书，正在重新连接 $count 台已暂停的机器。';
  }

  @override
  String get credentialsCertReplaced => '已原地替换 OpenSSH CA 证书（私钥未改动）。';

  @override
  String get credentialsInspectPrompt => '查看证书';

  @override
  String credentialsNoCert(String label) {
    return '$label 未附加 OpenSSH CA 证书。';
  }

  @override
  String get credentialsCertTitle => 'OpenSSH CA 证书';

  @override
  String credentialsDeleted(String label) {
    return '已删除凭据 $label。';
  }

  @override
  String get credentialsGenerateKey => '生成密钥';

  @override
  String get credentialsImportKey => '导入密钥';

  @override
  String get credentialsError => '凭据出错';

  @override
  String get credentialsHeader => '凭据与 CA 证书';

  @override
  String get credentialsEmpty =>
      '还没有 SSH 凭据。可以生成 Ed25519 密钥对，或导入已有密钥和 OpenSSH CA 证书。';

  @override
  String credentialsPublicKeyCopied(String label) {
    return '已复制 $label 的公钥。';
  }

  @override
  String credentialsCopyIdCopied(String label) {
    return '已复制 $label 的 ssh-copy-id / authorized_keys 命令。';
  }

  @override
  String get credentialsCopySshCopyId => '复制 ssh-copy-id';

  @override
  String get credentialsReplaceCert => '替换 CA 证书';

  @override
  String get credentialsAttachCert => '附加 CA 证书';

  @override
  String get credentialsInspectCert => '查看证书';

  @override
  String get credentialsDelete => '删除凭据';

  @override
  String get credentialsNotYetValid => '尚未生效';

  @override
  String get credentialsExpired => '已过期';

  @override
  String credentialsExpiring(String duration) {
    return '$duration 后过期';
  }

  @override
  String get credentialsValid => '有效';

  @override
  String get credentialsKeygenTitle => '生成 SSH 密钥对';

  @override
  String get credentialsKeygenFailed => '生成密钥失败';

  @override
  String get credentialsLabel => '凭据名称';

  @override
  String get credentialsLabelRequired => '请填写名称';

  @override
  String get credentialsKeyComment => '密钥注释';

  @override
  String get credentialsPassphraseOptional => '密码短语（可选）';

  @override
  String get credentialsRequireBiometric => '需要生物识别解锁';

  @override
  String get credentialsGenerating => '生成中…';

  @override
  String get credentialsGenerate => '生成';

  @override
  String get credentialsImportTitle => '导入 SSH 密钥 / CA 证书';

  @override
  String get credentialsImportFailed => '导入失败';

  @override
  String get credentialsPickKeyFile => '选择密钥文件';

  @override
  String get credentialsPasteClipboard => '粘贴剪贴板';

  @override
  String get credentialsPrivateKey => '私钥 PEM / 二维码内容';

  @override
  String get credentialsPrivateKeyRequired => '请填写私钥';

  @override
  String get credentialsCertOptional => 'OpenSSH CA 证书（可选）';

  @override
  String get credentialsPickCert => '选择证书';

  @override
  String get credentialsImporting => '导入中…';

  @override
  String get credentialsSaveToVault => '保存到 Vault';

  @override
  String get credentialsReplaceTitle => '替换 OpenSSH CA 证书';

  @override
  String credentialsReplaceDescription(String label) {
    return '只更新“$label”的短期 CA 证书，现有私钥保持不变。';
  }

  @override
  String get credentialsCertRejected => '证书被拒绝';

  @override
  String get credentialsPickCertFile => '选择证书文件';

  @override
  String get credentialsPaste => '粘贴';

  @override
  String get credentialsNewCert => '新的 OpenSSH CA 证书';

  @override
  String get credentialsNeedCert => '请先粘贴或选择证书。';

  @override
  String get credentialsVerifyPrompt => '验证密钥以更新证书';

  @override
  String credentialsKeyMissing(String label) {
    return '在 CredentialVault 中找不到 $label 的私钥。';
  }

  @override
  String get credentialsUpdating => '更新中…';

  @override
  String get credentialsReplaceCertificate => '替换证书';

  @override
  String get credentialsKeygenLabelHint => '例如 phone-ed25519';

  @override
  String get credentialsImportLabelHint => '例如 corp-id-ed25519';

  @override
  String get newMenuLaunchDirectory => '启动目录';

  @override
  String get newMenuBrowseDirectory => '浏览';

  @override
  String get newMenuChooseDirectoryTitle => '选择目录';

  @override
  String get newMenuParentDirectory => '上级目录';

  @override
  String get newMenuUseDirectory => '使用此目录';

  @override
  String get newMenuNoSubfolders => '这里没有子文件夹。';

  @override
  String get newMenuShowHiddenFolders => '显示隐藏文件夹';

  @override
  String get newMenuHideHiddenFolders => '隐藏点文件夹';

  @override
  String get newMenuRefreshFolder => '刷新目录';

  @override
  String get composeCommandsTitle => '命令';

  @override
  String get composeSkillsTitle => '技能';

  @override
  String get composeSyncingCommands => '同步中…';

  @override
  String get composeRefreshCommands => '同步命令';

  @override
  String get composeCommandSourceBuiltin => '内置';

  @override
  String get composeCommandSourceProject => '项目';

  @override
  String get composeCommandSourceCustom => '自定义';

  @override
  String get composeCommandSourceSkill => '技能';

  @override
  String get keybarArrows => '方向键';

  @override
  String get settingsAgentLaunchArgs => 'Agent 启动参数';

  @override
  String settingsAgentLaunchArgsCount(int count) {
    return '$count 个 Agent';
  }

  @override
  String get agentLaunchArgsTitle => 'Agent 启动参数';

  @override
  String get agentLaunchArgsSubtitle => '启动时追加在命令之后的参数';

  @override
  String get agentLaunchArgsEmpty => '还没有配置任何 Agent。';

  @override
  String get agentLaunchArgsNoExtra => '不追加参数';

  @override
  String get agentLaunchArgsRemove => '移除该 Agent';

  @override
  String get agentLaunchArgsAdd => '添加 Agent';

  @override
  String get agentLaunchArgsKeyLabel => 'Agent 标识（程序名）';

  @override
  String get agentLaunchArgsArgsLabel => '附加参数';

  @override
  String agentLaunchArgsEditTitle(String key) {
    return '编辑 $key 的启动参数';
  }

  @override
  String get newMenuChooseWhatToStart => '选择要启动的内容';

  @override
  String get newMenuStartTitle => '启动哪一个';

  @override
  String get newMenuBack => '返回';

  @override
  String get terminalCopied => '已复制到剪贴板';

  @override
  String get overviewPaneActions => '窗格操作';

  @override
  String get keybarSwitchPage => '切换按键页';

  @override
  String get inboxEmptyAction => '查看空间';

  @override
  String get inboxSortByPriorityTooltip => '当前按优先级 · 点击按空间分组';

  @override
  String get inboxSortBySpaceTooltip => '当前按空间分组 · 点击按优先级';

  @override
  String machinesConnectedSummary(int connected, int total) {
    return '$connected / $total 已连接';
  }

  @override
  String get machinesDeleteProfileBody => '将从此设备移除该 SSH 配置，不会影响远程机器。';

  @override
  String get machinesDeleteJumpHostBody => '将移除该跳板机，引用它的配置将回退为直连 SSH。';

  @override
  String get machinesDeleteEasyTierBody => '将移除该 EasyTier 网络及本地保险库中的密钥。';
}
