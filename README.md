# Google Antigravity 一键汉化工具（适配版本更新）

适用于 Windows 的快捷汉化脚本，基于开源社区项目 [yiheng8023/antigravity-chinese](https://github.com/yiheng8023/antigravity-chinese)。

每次 **Google Antigravity** 自动更新导致界面变回英文后，只需双击一次脚本即可自动检测最新汉化包并重新完成汉化。

---

## 功能特点

- **自动追踪新版**：自动查询 `yiheng8023/antigravity-chinese` 最新发行版，有新版自动下载解压，已是最新则直接复用本地目录。
- **断网自动降级**：若无法连接 GitHub，自动使用同目录下版本最高的本地汉化包继续汉化。
- **安全防冲突**：检测到 Antigravity 正在运行时会先提示确认再关闭，并等待 `app.asar` 文件锁释放后再写入补丁。
- **零策略弹窗**：内置 `-ExecutionPolicy Bypass`，绕过 Windows PowerShell 默认脚本执行限制。
- **一键重启**：汉化完成后按 `Enter` 即可直接启动客户端。

---

## 环境要求

- **操作系统**：Windows 10 / 11
- **运行环境**：已安装 [Node.js](https://nodejs.org/)（版本 `>= 18`）
- **网络条件**：首次运行需能正常访问 GitHub（下载最新汉化包）与 npm（安装依赖）

---

## 使用步骤

1. **下载本项目文件**  
   点击本仓库右上角绿色按钮 **`Code` → `Download ZIP`** 下载压缩包（或仅下载 `一键汉化Antigravity.bat` 与 `update-and-patch.ps1` 两个文件）。

2. **解压到本地目录**  
   将压缩包**完整解压**到一个固定且无需管理员权限的文件夹中（例如 `D:\Antigravity`）。  
   > ⚠️ 请勿直接在压缩软件预览界面双击运行，也不要放在 `C:\Program Files` 目录下。

3. **双击运行汉化**  
   - 保存正在进行的工作，退出 Google Antigravity（或直接双击后按提示输入 `y` 由脚本安全关闭）。
   - 双击运行 **`一键汉化Antigravity.bat`**。
   - 等待脚本自动完成最新版本检查、依赖安装与汉化注入。
   - 提示 **“汉化已完成！”** 后，按 `Enter` 启动客户端即可生效。

---

## 以后客户端更新怎么办？

每次 Google Antigravity 官方更新变回英文后，直接再次双击 **`一键汉化Antigravity.bat`** 即可自动适配并重新汉化，无需手动重新下载本工具。

---

## 进阶用法

如果只想检查本机客户端版本、当前汉化状态与云端最新汉化包版本（不关闭客户端、不修改文件），可在命令行执行：

```bat
一键汉化Antigravity.bat -CheckOnly
```

---

## 致谢与声明

- 核心汉化词库、运行时注入与备份还原能力来自开源项目 **[yiheng8023/antigravity-chinese](https://github.com/yiheng8023/antigravity-chinese)**。
- 本仓库仅提供 Windows 端的自动更新与一键调用封装脚本，按 [MIT License](LICENSE) 开源分享。
