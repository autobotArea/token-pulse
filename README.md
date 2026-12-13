# Token Pulse 2.0.6 · 双挂件本机版

Token Pulse 是一款 macOS 本地用量监视器，分别跟随 Antigravity 和 Codex 窗口。支持会话、项目、模型、额度和时段分析，按设备统计。

## 构建和运行

需要 macOS 13 或更新版本、Xcode Command Line Tools、可用的 `/usr/bin/python3`（Python 3.9+）。在仓库根目录运行以下命令。

```sh
bash build.sh
codesign --verify --strict "build/Token Pulse.app"
open "build/Token Pulse.app"
```

打开 Token Pulse.app 后在 AGY 和 Codex 各自的窗口内显示挂件，两个客户端都不可见时只保留菜单栏的脉搏图标。无需手动切换数据源。点击挂件「详情」或菜单栏中的本端用量详情即可查看。打开偏好设置可隐藏单端挂件，菜单栏的恢复操作只重置对应客户端的位置、大小和可见性。

## AGY 侧栏避让

在 AGY 打开右侧监控或文件面板时，挂件收成顶部的 148 × 26 pt 用量条，点击可进入详情。宽度不足 1050 pt 时暂时隐藏，仍可从系统菜单栏进入详情。关闭侧栏后恢复右下停靠，不覆盖个人位置或折叠设置。Codex 保持独立的右下停靠。

侧栏检测在本机从 Antigravity 的 app_storage.json 解码 aux-pane-session 中的 isPaneOpen 布尔值及其会话索引，不上传或复制文件。启动时以最后序列化的会话为提示，之后根据标记变化更新。该设置不提供可靠的当前会话标识。如果切换会话后标记未更新，或客户端更改了本地文件格式，可点击系统菜单栏脉搏图标，选择「AGY · 收到工具栏」或「AGY · 恢复完整挂件」。手动覆盖持续到下一次标记变化或应用重启。

## 跟随方式
- 每个客户端跟随当前桌面最靠前的合格窗口。在标准宽屏布局下，AGY 为 220 × 380 pt，右距 18、底距 16，给右上角的 Overview 菜单留出空间。Codex 容器为 302 × 440 pt，右距 7、底距 16，Retina 屏幕卡片可见宽度 301 pt。旧布局顶距自动忽略。右下停靠按输入框底边对齐，不读取上方卡片内容或动态高度。若上方内容特别长，仍可能与挂件相交，可点减号收起。
- 两端独立保存相对位置和展开尺寸，拖动挂件标题或边缘可调整。两端在挂件上方不足 360 pt 时自动收起，默认窗口高度阈值分别为 AGY 756 pt、Codex 816 pt。窄窗口自动折叠，小于 940 pt 的分屏窗口使用 154 × 34 pt 小条。点击加号可展开。点击减号手动折叠后将保持折叠。
- 使用 macOS 普通层级的独立 NSPanel 和窗口几何信息。不注入客户端，不读取屏幕像素和窗口标题。较高的普通窗口与挂件相交时整块隐藏，遮挡消失后随系统窗口列表更新恢复。桌面切换动画中可能有短暂延迟。

## 统计与隐私
统计范围是本机各客户端现有的可读取日志，跨账号合计，不按账号重置。额度快照、预警和预测按本地账号标记隔离。旧版未标记账号的快照在「额度监控」中逐条核对。点「确认属于当前账号」后才会计入，原采样时间和重置时间不变。已过期的读数不恢复，无法确认归属时请保留归档并采集新额度。

- 每 4 秒检查 AGY 的 app_storage.json 中的最近登录用户名和 Codex 的 .codex-global-state.json 中的当前内容所有者标记。只在本机用随机盐派生匿名代号，原始标记不写入用量存储。设置文件中的标记可能滞后，不能证明实时登录状态。标记缺失时暂停显示额度。
- AGY 可在「详情 → 额度监控」手动录入，或勾选「自动读取 AGY 额度」并主动申请 macOS 辅助功能权限。默认关闭且不弹窗。授权后将 AGY 置于前台，打开 Settings → Models，保持 Models & Usage 中两组 Remaining 可见至少 4 秒。挂件只读取页面已有的数字，不点击刷新按钮。要更新客户端数据请在 AGY 页面刷新。当前支持英文标签，界面变化或字段不完整时不覆盖旧快照。
- 切回原 AGY 账号时显示其仍有效的快照。重置时间由页面倒计时估算，未提供时按采样后最多 5 小时或 7 天失效。重复读数 15 分钟内去重。快照不代表实时余额。
- Codex 首次识别、换号或标记中断后，只接受识别之后写入的额度事件。日志未单独标注请求账号，多账号并行、标记延迟或后台任务可能导致归属不准确。
AGY 读取 ~/.gemini/antigravity/brain/<ID>/.system_generated/logs/transcript.jsonl 与只读 conversation_summaries.db。每个会话按步骤去重，子会话单列。非缓存输入、缓存读取、输出相加。Codex 从 ~/.codex/sessions 读取 token_count 累计值差分，缓存从输入拆出；不包含 archived_sessions。分支继承、缺失的历史和计数器变化都会影响统计。总量含缓存，不能直接当成扣费。
每 4 秒检查日志变化。小窗显示最近计量的会话，回看旧会话可在会话分析中锁定。近 30 分钟曲线覆盖本端全部会话。详情默认全部历史。
两端按时段单独判断有效性，缺失或过期显示 —，不推算为满额。
双采集进程与界面数据分开。解析日志时会读取含正文的记录，正文不传给界面，不复制原始日志。会话名和项目名仅用于本地展示。旧 preferences.json 留作首次读取，后续偏好和快照分别保存在 ~/Library/Application Support/Token Pulse 下的 AGY.json 和 Codex.json，位置由 UserDefaults 分端保存。
应用使用本机 Swift、WebKit 和系统 Python 3，采用本机 ad hoc 签名。无需部署服务、提供密钥或屏幕录制权限。仅 AGY 页面自动读取功能需要辅助功能权限。

## 本机验收与升级

在 macOS 图形桌面打开终端，进入本仓库根目录。需要系统 Swift、Python 3、Playwright 和 Google Chrome。离线验收不调用 AI 服务。自动读取默认关闭，验收不会申请权限或切换真实账号。

```sh
bash qa.sh
bash install-gate.sh
```

第一条命令应以 `PASS offline release checks` 和退出码 0 结束。第二条命令仅安装当前仓库的 pre-push 钩子，遇到已有的不同钩子会停止。每个新克隆需安装一次。常规推送时在临时目录检查待推送的提交，任一检查失败就停止。这是本机检查，其他设备或 GitHub 网页提交不受它约束。每次修复应补充重现该问题的测试。

验收包括敏感信息模式检查、Token 累计与去重、账号切换、旧快照迁移、额度过期、离线界面、原生窗口、WebKit 到本地存储的完整读写和签名检查。测试使用模拟数据，不代表已在真实账号上授权验证页面读取。辅助功能已开启的用户可在 AGY 的 Models & Usage 页面核对两组读数与时间。

升级现有应用时，将下列路径改为实际安装位置。升级器先运行验收，保留原应用标识并在本机 Application Support/Token Pulse/Backups 下保存上一版。两端采集与 WebKit 首次渲染均成功才通过，超时或启动失败时回退。备份要求与应用在同一卷。

```sh
python3 -B upgrade.py install "$HOME/Applications/Token Pulse.app"
```

如需手动回退，以下命令恢复最近备份的程序，保留本机历史和设置。

```sh
python3 -B upgrade.py rollback "$HOME/Applications/Token Pulse.app"
```

启动和运行时可在「额度监控」或「偏好设置」查看最近检查时间。采集停止、日志目录不可用、配置异常、账户识别失败、缺少授权或快照过期会单独提示。采集超时后挂件隐藏余额，恢复时重新校验。正常闲置不视为故障。

## 单项开发测试

在仓库根目录执行。采集与浏览器测试使用临时目录中的模拟数据。浏览器测试需要本机安装 Playwright 和 Google Chrome。原生窗口测试会短暂显示两个测试窗口。

```sh
python3 -B verify.py
python3 -B test.py
mkdir -p build
swiftc Dock.swift Quota.swift LayoutTests.swift -o build/LayoutTests
./build/LayoutTests
bash native-test.sh
```

不要提交本地会话、额度快照、截图、数据库或凭据。构建产物已排除。
