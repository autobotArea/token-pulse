# Token Pulse 2.0.4 · 双挂件本机版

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

仅在本机从 Antigravity 的 app_storage.json 解码 aux-pane-session 中的 isPaneOpen 布尔值及其会话索引，不上传或复制文件。启动时以最后序列化的会话为提示，之后根据标记变化更新。该设置不提供可靠的当前会话标识。如果切换会话后标记未更新，或客户端更改了本地文件格式，可点击系统菜单栏脉搏图标，选择「AGY · 收到工具栏」或「AGY · 恢复完整挂件」。手动覆盖持续到下一次标记变化或应用重启。

## 跟随方式
- 每个客户端跟随当前桌面最靠前的合格窗口。在标准宽屏布局下，AGY 为 220 × 380 pt，右距 18、底距 16，给右上角的 Overview 菜单留出空间。Codex 容器为 302 × 440 pt，右距 7、底距 16，Retina 屏幕卡片可见宽度 301 pt。旧布局顶距自动忽略。右下停靠按输入框底边对齐，不读取上方卡片内容或动态高度。若上方内容特别长，仍可能与挂件相交，可点减号收起。
- 两端独立保存相对位置和展开尺寸，拖动挂件标题或边缘可调整。两端在挂件上方不足 360 pt 时自动收起，默认窗口高度阈值分别为 AGY 756 pt、Codex 816 pt。窄窗口自动折叠，小于 940 pt 的分屏窗口使用 154 × 34 pt 小条。点击加号可展开。点击减号手动折叠后将保持折叠。
- 使用 macOS 普通层级的独立 NSPanel 和窗口几何信息。不注入客户端，不读取屏幕像素和窗口标题。较高的普通窗口与挂件相交时整块隐藏，遮挡消失后随系统窗口列表更新恢复。桌面切换动画中可能有短暂延迟。

## 统计与隐私
统计范围是本机各客户端现有的可读取日志，跨账号合计，不按账号重置。额度快照只代表采样时的登录账号。当前版本不识别切号，AGY 换号后需重录，Codex 需等本地日志写入新的额度数据。不同账号的快照不能用于同一额度预测。
AGY 读取 ~/.gemini/antigravity/brain/<ID>/.system_generated/logs/transcript.jsonl 与只读 conversation_summaries.db。每个会话按步骤去重，子会话单列。非缓存输入、缓存读取、输出相加。Codex 从 ~/.codex/sessions 读取 token_count 累计值差分，缓存从输入拆出；不包含 archived_sessions。分支继承、缺失的历史和计数器变化都会影响统计。总量含缓存，不能直接当成扣费。
每 4 秒检查日志变化。小窗显示最近计量的会话，回看旧会话可在会话分析中锁定。近 30 分钟曲线覆盖本端全部会话。详情默认全部历史。
AGY 额度从手动快照读取。在 Settings → Models & Usage 查看 Remaining，点击小窗快照更新。Codex 按日志返回的时长匹配周额度和 5 小时额度，缺失或过期显示 —。
双采集进程与界面数据分开。解析日志时会读取含正文的记录，正文不传给界面，不复制原始日志。会话名和项目名仅用于本地展示。旧 preferences.json 留作首次读取，后续偏好和快照分别保存在 ~/Library/Application Support/Token Pulse 下的 AGY.json 和 Codex.json，位置由 UserDefaults 分端保存。
应用使用本机 Swift、WebKit 和系统 Python 3，采用本机 ad hoc 签名。无需部署服务、提供密钥或申请辅助功能和屏幕录制权限。

## 开发测试

在仓库根目录执行。采集与浏览器测试使用临时目录中的模拟数据。浏览器测试需要本机安装 Playwright 和 Google Chrome。原生窗口测试会短暂显示两个测试窗口。

```sh
python3 -B verify.py
python3 -B test.py
mkdir -p build
swiftc Dock.swift LayoutTests.swift -o build/LayoutTests
./build/LayoutTests
bash native-test.sh
```

不要提交本地会话、额度快照、截图、数据库或凭据。构建产物已排除。
