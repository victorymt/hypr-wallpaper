# Hypr Wallpaper 项目状态

更新时间：2026-09-15（Asia/Shanghai）

## 总体结论

项目已从 HTML 交互原型推进到独立的 Quickshell 原生壁纸选择器，具备浏览、搜索、收藏、预览、外观设置和配置持久化等主要 UI 功能。当前仍处于 **UI 实现阶段**：原生端的“应用”通过 850 毫秒定时器模拟异步完成，没有真正更换桌面壁纸，也没有调用 Matugen。

这一判断基于当前 README、代码及本次静态检查；不代表已完成全部运行时验收。

## 已实现内容

### Quickshell 原生选择器

- 通过 `./launch.sh` 启动或切换窗口，支持 `start`、`open`、`close`、`toggle`、`status`；通过 `wallpaper` IPC 接口控制窗口。
- 无边框、保持原图比例的异步预览，以及底部横向缩略图列表；透明空白区域按设计允许鼠标输入穿透。
- 搜索、收藏筛选、随机选择、前后导航、图片信息、设置面板与完成提示。
- 键盘操作包括 Esc、Ctrl+F 和方向键，并区分搜索、设置与预览状态。
- 外观设置包括动画开关、缩略图高度、动画时长及 mint／ice／rose 强调色。
- 收藏、最后选择及外观设置保存到 `~/.config/hypr-wallpaper/ui.json`；支持 `XDG_CONFIG_HOME` 和 `HYPR_WALLPAPER_CONFIG` 覆盖路径，采用原子写入。
- 配置恢复具备类型校验和数值范围限制；旧配置的 `dim` 字段被忽略。
- 关闭窗口时卸载窗口与图片对象，保留进程和 IPC；模拟应用服务独立于窗口存活，并拒绝重复并发请求。

### HTML 原型与素材

- `index.html` 可直接在浏览器打开，无需构建或服务器。
- 原型包含预览、搜索、收藏、随机选择及外观设置，使用浏览器本地存储保存状态；应用操作只改变页面内背景。
- 本地包含 16 张 WebP 壁纸、16 张缩略图及 Lucide 图标资源，使用时无需联网。
- 素材源自 `/data/Wallpapers` 的缩放副本；提供 Python 图片准备脚本和 Node.js 原生端数据／图标生成脚本。

## 代码结构与状态归属

| 路径 | 职责 |
| --- | --- |
| `quickshell/shell.qml` | 原生入口、IPC、按需加载窗口；当前窗口绑定首个屏幕 |
| `quickshell/services/Picker.qml` | 显隐、窗口生命周期和状态输出 |
| `quickshell/services/Gallery.qml` | 图片列表、筛选和选择 |
| `quickshell/services/Preferences.qml` | 外观、收藏、选择记录及配置读写 |
| `quickshell/services/ApplyService.qml` | 单次异步应用模拟 |
| `quickshell/ui/` | 预览、缩略图、窗口和设置面板 |
| `quickshell/components/` | 按钮、图标和滑块等复用组件 |
| `quickshell/data/`、`assets/` | 图片元数据、图标与本地图片 |
| `index.html`、`app.js`、`style.css`、`wallpapers.js` | HTML 原型及数据 |
| `scripts/` | QML 检查与原生素材生成 |
| `tests/` | 原生交互测试、输入辅助工具与探针窗口 |

## 验证状态

### 本次实际执行并通过

- `bash scripts/check-qml.sh`：QML 静态检查通过。脚本依赖已生成的 Quickshell 类型元数据，并禁用已知的 `uncreatable-type` 静态告警；窗口创建仍需运行时验证。
- `bash -n launch.sh scripts/check-qml.sh`：Shell 语法检查通过。
- 对 `app.js`、`wallpapers.js`、素材生成脚本，以及 `native-smoke.cjs`、`native-passthrough.cjs`、`native-input.cjs` 执行 `node --check`：语法检查通过。

### 已有测试，但本次未运行

- `tests/native-smoke.cjs`：包含搜索、收藏、快速切换、并发应用、设置、持久化、窗口卸载及 awww 状态不变等断言；另提供 `--missing-image` 模式。
- `tests/native-passthrough.cjs`：包含透明区域点击穿透、底层窗口键盘输入、预览区域焦点恢复等断言。
- 原生交互测试需要 Hyprland 会话、隔离配置的 Quickshell 实例及 Wayland 输入辅助依赖，会短暂操作桌面焦点。本次仅总结状态，未启动这些交互测试，也未做新的截图或视觉验收。

测试脚本存在不等于本次测试通过；本次没有验证 Python 素材重新生成流程。

## 当前边界与后续建议

以下是依据实现现状提出的后续工作建议，并非已经确定的开发计划：

1. **接入真实壁纸应用流程**：确定壁纸后端，处理成功、失败、超时和状态同步；按需要加入 Matugen 配色生成。
2. **扩展图片库**：当前使用固定的 16 张样例数据，配置中的有效 ID 范围也写死为 0–15。支持动态目录扫描或更多图片时，需要一起调整配置校验和测试。
3. **明确多显示器行为**：当前选择器只加载在 `Quickshell.screens[0]`，尚未提供目标显示器选择流程。
4. **补充运行时验收记录**：按 README 的隔离实例流程执行烟雾、穿透及缺图恢复测试，并记录环境版本与结果。
5. **完善日常使用入口**：README 提供可选的 Hyprland Lua 快捷键示例；项目不自动修改 Hyprland 或 star-panel 配置。

## 启动与维护

原生实现的文档目标环境为 Hyprland + Quickshell 0.3.1；运行原生 UI 无需 Node.js 或 Python。

```sh
./launch.sh          # 启动并切换窗口
./launch.sh open
./launch.sh close
./launch.sh status
bash scripts/check-qml.sh
```

更新素材时：

```sh
uv run prepare_assets.py
node scripts/prepare-quickshell-assets.cjs
```

详细测试步骤、依赖和环境变量参见 [README.md](README.md)。

## 版本信息限制

当前环境中存在 `.git` 目录，但执行 `git status --short` 返回 `not a git repository`。因此无法确认分支、提交历史、未提交变更或远程同步状态；本文只描述当前可见文件，不推断版本控制状态。
