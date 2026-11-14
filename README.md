# 右手 · RightHand

简体中文 | [English](README.en.md)

右手是一个 macOS 原生的访达右键菜单增强工具。它把复制路径、在终端或编辑器里打开、新建文件、移动和复制到常用文件夹这些操作放进访达的右键菜单，菜单里放什么、怎么排由你决定。

右手不联网，不收集任何数据。所有设置保存在本机。

<p align="center">
  <img src="screenshots/settings.png" width="820" alt="设置窗口的「菜单」窗格">
</p>
<p align="center">
  <img src="screenshots/finder-menu.png" width="250" alt="访达右键菜单里的右手菜单项">
</p>

## 功能

- **复制路径**：完整路径、以 `~` 开头的路径、名称、不含扩展名的名称、所在文件夹的路径、终端里可用的路径（带引号）、文件 URL、相对路径（从 Git 仓库根目录或指定文件夹算起）。还可以用模板自定义格式，比如 Markdown 链接。
- **打开**：在终端打开、用编辑器打开。终端和编辑器可以换成你装的其它 App。
- **新建**：文件夹、Markdown 文件、Word 文档。
- **移动到、复制到**：把选中的项目移动或复制到常用文件夹和最近用过的文件夹。移动之后可以撤销。
- **自定义菜单**：调整顺序、开关单个菜单项、建分组、换图标；文件、文件夹、多选、空白处四种场景可以各用一份菜单。设置里有实时预览。
- **快捷键**：在访达里按 `⌃⌥R`，在鼠标位置弹出右手菜单；每种复制格式也可以单独设快捷键。
- **界面语言**：简体中文和英文，可以跟随系统，也可以固定一种。

## 系统要求

- macOS 27 或更高版本
- 从源码构建需要 Xcode 27 和一个 Apple ID（免费账号即可，用来签名）

## 构建和安装

目前没有预先编译好的安装包，需要自己构建。

1. 填写签名用的 Team ID：

   ```sh
   cp Config/Local.xcconfig.example Config/Local.xcconfig
   ```

   打开 `Config/Local.xcconfig`，把 `DEVELOPMENT_TEAM` 改成你的 Team ID。文件里写了怎么查。

2. 构建并安装到 `~/Applications`：

   ```sh
   scripts/build.sh
   scripts/install.sh
   ```

3. 打开 `~/Applications/RightHand.app`。第一次打开会停在「高级」窗格，按那里的提示做两件事：
   - 在系统设置里启用访达扩展。
   - 启用后台服务。

4. 想用快捷键的话，还要给右手两个权限：辅助功能（用来监听快捷键）和自动化里的访达（用来读取选中的项目）。「高级」窗格里有入口。

请用脚本构建，不要直接在 Xcode 里运行。系统里同时登记两份扩展时，访达可能加载旧的那一份，菜单会重复或者不更新。

卸载：

```sh
scripts/uninstall.sh
```

## 工程结构

| 目录 | 内容 |
|---|---|
| `App/` | 设置 App |
| `FinderExtension/` | 访达扩展，只负责生成菜单和转发点击 |
| `Agent/` | 后台服务，执行所有操作，提供菜单栏图标和快捷键 |
| `Packages/RightHandKit/` | 三者共用的代码和单元测试 |
| `Config/` | 构建设置：Bundle ID、App Group、版本号 |
| `scripts/` | 构建、安装、卸载、看日志的脚本 |

访达扩展运行在沙盒里，不能写文件，所以每个操作都通过 XPC 交给后台服务执行。

## 开发

```sh
swift test --package-path Packages/RightHandKit   # 单元测试
scripts/build.sh                                  # 构建
swift scripts/check-localization.swift            # 构建之后，核对每条界面文字都有英文
scripts/logs.sh                                   # 实时查看三个进程的日志
```

界面文字在源码里用中文书写，中文原文同时是本地化的键，英文译文在各个 target 的 `Localizable.xcstrings` 里。

fork 这个项目时，请在 `Config/Local.xcconfig` 里把 `RH_BUNDLE_ID_PREFIX` 改成你自己的前缀，避免和原版的 Bundle ID 冲突。

## 许可

[MIT](LICENSE)
