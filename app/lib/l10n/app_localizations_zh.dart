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
  String get settingsKeyBar => '按键栏';

  @override
  String settingsKeyBarCount(int count) {
    return '$count 个按键';
  }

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
  String keybarSettingsConfigured(int count) {
    return '已配置 $count 个按键';
  }

  @override
  String get keybarSettingsMoveUp => '上移按键';

  @override
  String get keybarSettingsMoveDown => '下移按键';

  @override
  String get keybarSettingsEdit => '编辑按键';

  @override
  String get keybarSettingsDelete => '删除按键';

  @override
  String get keybarSettingsAdd => '添加按键';

  @override
  String get keybarSettingsReset => '恢复默认';

  @override
  String get keybarSettingsAddTitle => '添加按键栏按键';

  @override
  String get keybarSettingsEditTitle => '编辑按键栏按键';

  @override
  String get keybarSettingsLabel => '键帽标签';

  @override
  String get keybarSettingsLabelHint => '例如 yes、^C、/new';

  @override
  String get keybarSettingsLabelRequired => '请填写标签';

  @override
  String get keybarSettingsSendText => '发送文本（可选）';

  @override
  String get keybarSettingsSendTextHint => '例如 yes';

  @override
  String get keybarSettingsKeyTokens => '按键序列（以逗号分隔）';

  @override
  String get keybarSettingsKeyTokensHint => '例如 ctrl+c 或 enter';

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
  String get profileCredential => 'SSH 凭据';

  @override
  String get profileAskEachTime => '每次询问（密码 / MFA）';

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
}
