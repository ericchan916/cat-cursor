# Cat Cursor 亲密版

**把鼠标换成一只猫。点多了，还得哄它。**

[下载安装](#下载亲密版-151) · [抖音原片](#抖音原片) · [小脾气](#哼不理你了喵) · [怎么升级](#怎么涨亲密度)

![在 Codex 新聊天界面滚动滚轮，小猫绕着图标翻滚，累了就背过身去](docs/demo/codex.gif)

上面这段录自 Codex 的新聊天页。滚轮一转，小猫就跟着打滚。

[ericchan916](https://github.com/ericchan916) 在 [brocketdesign 的 Cat Cursor](https://github.com/brocketdesign/cat-cursor) 基础上做了二次开发，给每只小猫加了亲密度、升级庆祝、小脾气和日常提醒。Windows 和 macOS 都能用。

## 下载亲密版 1.5.1

| 系统 | 推荐 | 备选 |
| --- | --- | --- |
| Windows 10 / 11 | **[中文安装版（EXE）](https://github.com/ericchan916/cat-cursor/releases/download/v1.5.1/Cat-Cursor-Affinity-1.5.1-Windows-Setup.exe)** | [中文免安装版（ZIP）](https://github.com/ericchan916/cat-cursor/releases/download/v1.5.1/Cat-Cursor-Affinity-1.5.1-Windows-Portable.zip) |
| macOS 14 及以上 | **[通用安装包（DMG）](https://github.com/ericchan916/cat-cursor/releases/download/v1.5.1/Cat-Cursor-Affinity-1.5.1-macOS-universal.dmg)** | [应用压缩包（ZIP）](https://github.com/ericchan916/cat-cursor/releases/download/v1.5.1/Cat-Cursor-Affinity-1.5.1-macOS-universal.zip) |

<details>
<summary><strong>Windows 安装、启动与卸载</strong> · 含未签名提示和文件校验</summary>

如果正使用原版，请先关闭原版的「登录时自动打开」，再右键点击任务栏托盘里的小猫，选择「退出 Cat Cursor」。

- **安装版**　运行 `Cat-Cursor-Affinity-1.5.1-Windows-Setup.exe`，按中文提示完成安装。以后可从开始菜单打开 **Cat Cursor 亲密版**。
- **免安装版**　解压 ZIP 后，双击 `Cat Cursor 亲密版.exe`。

左键点击托盘里的小猫即可打开亲密度面板。点大猫摸摸头，点等级预览庆祝动作，点铃铛设置提醒。右键菜单也能看积分、摸头和扔球。按 `Ctrl + Alt + Shift + C` 可开关猫咪指针。

下载页用中文标注安装版和免安装版。GitHub 保存附件时会替换文件名中的汉字，下载后可用 `Setup.exe` 和 `Portable.zip` 区分两种包。安装向导为简体中文，新用户首次启动默认使用简体中文。若已导入原版设置，会保留原来的语言选择，可在窗口右上角切换。

需要 [.NET Framework 4.8 或更高版本](https://learn.microsoft.com/zh-cn/dotnet/framework/install/on-windows-and-server)。程序和安装包未做 Windows 代码签名，系统可能提示发布者未知。请从本仓库下载并核对 [Windows SHA-256 校验值](https://github.com/ericchan916/cat-cursor/releases/download/v1.5.1/SHA256SUMS-Windows.txt)。如果系统报告恶意软件，请停止安装。

安装版可从 Windows「设置」中的应用列表卸载。卸载会保留 `%APPDATA%\Cat Cursor Affinity` 里的亲密度和自定义角色。

</details>

<details>
<summary><strong>Mac 安装与首次打开</strong> · 含未公证提示和文件校验</summary>

Apple 芯片和 Intel Mac 共用一个安装包。

1. 打开 DMG，把左边的小猫拖到右边的「应用程序」。如果已安装亲密版，请先退出旧版再替换。
2. 从「应用程序」打开 **Cat Cursor 亲密版**，点菜单栏里的小猫查看亲密度。按 `⌃⌥⌘C` 可开关猫咪指针。

本版使用本地临时签名，未使用 Apple Developer ID 签名，未经过 Apple 公证。若提示无法验证开发者，请先核对下载来源和 [Mac SHA-256 校验值](https://github.com/ericchan916/cat-cursor/releases/download/v1.5.1/SHA256SUMS.txt)。确认信任后，可按 [Apple 官方说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac) 在「系统设置」→「隐私与安全性」中选择「仍要打开」。如系统提示应用已损坏或包含恶意软件，请停止安装。

</details>

[完整发布说明](https://github.com/ericchan916/cat-cursor/releases/tag/v1.5.1) · [Windows 对应源码](https://github.com/ericchan916/cat-cursor/tree/d172f0d28a341069d61479bade5f2db56b94f97a/windows)

## 抖音原片

点封面下载原片。两期都是 1080p、60 帧，带中文旁白和字幕。

**Chan 说科技** · 抖音号 `97451140208` · [放大抖音码](docs/demo/douyin-chan.jpg)

<p align="center">
  <a href="https://github.com/ericchan916/cat-cursor/releases/download/v1.5.1/Cat-Cursor-Demo-02-Affinity.mp4"><img width="33%" src="docs/demo/poster-02.png" alt="下载第二集《我的鼠标还得哄》，亲密版演示"></a>
  <a href="https://github.com/ericchan916/cat-cursor/releases/download/v1.5.1/Cat-Cursor-Demo-01-Original.mp4"><img width="33%" src="docs/demo/poster-01.jpg" alt="下载第一集《把鼠标换成一只猫》，原作演示"></a>
  <a href="docs/demo/douyin-chan.jpg"><img width="30%" src="docs/demo/douyin-chan.jpg" alt="点开查看 Chan 说科技的完整抖音码，抖音号 97451140208"></a>
</p>

- **[第二集 · 我的鼠标还得哄](https://github.com/ericchan916/cat-cursor/releases/download/v1.5.1/Cat-Cursor-Demo-02-Affinity.mp4)**　亲密版，约 56 秒。看它升到二级、闹脾气，最后提醒你早点睡。
- **[第一集 · 把鼠标换成一只猫](https://github.com/ericchan916/cat-cursor/releases/download/v1.5.1/Cat-Cursor-Demo-01-Original.mp4)**　原作演示，约 54 秒。拖小鱼、玩毛线球、换装扮。片尾二维码指向原作者的仓库。

## 第一次见面

在 Windows 上，左键点任务栏托盘里的小猫。在 Mac 上，点菜单栏里的小猫。打开面板就能看到它的等级、今天涨了多少分、离下一级还差几分。

<p align="center">
  <img width="66%" src="docs/demo/windows-pet.png" alt="Windows 中文面板，点预览区里的三花猫，它头顶冒出一颗爱心">
  <img width="30%" src="docs/demo/mac-level.png" alt="Mac 菜单里的小猫刚升到 Lv.2 熟悉，举起双爪庆祝">
</p>

### 还差三分，摸一下头

平时点击、滚动、拖文件都能涨亲密度。把指针移到面板里的大猫身上，它会转头看你。点一下，它会蹭过来，或者抬爪和你击掌。

<p align="center">
  <img width="49%" src="docs/demo/level-up.gif" alt="从 97 分摸到 100 分，进度条升到二级，小猫跳起来举爪">
  <img width="49%" src="docs/demo/celebrate.gif" alt="点等级预览庆祝，小猫连蹦两下，又转了个圈">
</p>

从 Lv.2 开始，每次升级会轮换举爪、连跳和转圈。想再看一遍，点等级或旁边的播放按钮就行。预览不加分。

### 哼，不理你了喵

3 秒内连点鼠标 10 次，或者在面板里连摸 5 次，它就会甩甩爪子，背过身去。别急，等它偷偷回头。

![猫咪说累了，转过去偷看你。等一会儿再摸头，它又说原谅你了](docs/demo/pout.gif)

让它歇一小会儿，8 秒内再摸一下头就能和好。两次自动触发至少间隔 90 秒。

### 它也会催你去休息

![小猫依次提醒你起来走走、喝口水、早点休息](docs/demo/care.gif)

白天连续使用电脑 45 分钟，它会催你起来走走，满 60 分钟会提醒喝水。23 点到次日 5 点，它只道一次晚安。

点铃铛打开「猫咪提醒」。点文字或播放图标能预览气泡，右边的开关可以单独关掉某一类提醒。

<p align="center">
  <img width="66%" src="docs/windows-affinity.png" alt="Windows 中文界面，右侧是喝水、歇一歇、早点睡和小脾气与问候的开关">
  <img width="30%" src="docs/demo/mac-care.png" alt="Mac 菜单点开铃铛后，可以逐条预览和开关猫咪提醒">
</p>

离开电脑满 3 分钟，久坐和喝水的计时会重新开始。离开至少 10 分钟再回来，等手头操作停下，它还有机会抬爪问好。两次问候至少间隔半小时。

气泡允许点击穿透，无需系统通知权限。提醒会避开拖动、持续输入和菜单操作，两次正式提醒至少相隔 12 分钟。每类台词轮换显示，一轮说完再打乱。

## 拖条小鱼，换顶帽子

原作的装扮、玩具和音效都保留了。左键拖文件，像是小猫在扒拉一条鱼。停下鼠标，它就自己找玩具玩。

<p align="center">
  <img width="49%" src="docs/demo/drag.gif" alt="小猫把小鱼文件拖进零食文件夹">
  <img width="49%" src="docs/demo/toys.gif" alt="四只小猫分别玩毛线球、发条老鼠、羽毛和玩具鱼">
</p>

换个花纹，给兔子也戴上圣诞帽。Mac 版还可以选六种跑动特效。

<p align="center">
  <img width="49%" src="docs/demo/outfits.gif" alt="自定义角色的毛色、花纹和装扮，展示草莓牛奶猫、薄荷布丁猫、午夜黑兔和圣诞白兔">
  <img width="49%" src="docs/demo/effects.gif" alt="Mac 版角色跑过时留下闪电、火焰、冰霜、沙尘、暗影或星光">
</p>

## 怎么涨亲密度

| 日常操作 | 每次加分 | 同类计分间隔 |
| --- | ---: | ---: |
| 左键、右键或中键点击 | 1 | 60 秒 |
| 滚动滚轮或触控板 | 1 | 60 秒 |
| 按住左键拖动 | 2 | 60 秒 |
| 轻轻左右晃动触发呼噜，或点面板里的小猫 | 3 | 15 秒 |
| 扔出毛线球，或抓住球再快速甩出 | 2 | 30 秒 |

同一手势只计一次。计分间隔内摸头和扔球仍有回应。切换造型、收球和挂机不加分，关闭猫咪指针会暂停计分。每天重置今日增量，保留累计分数。

| 阶段 | 累计分数 | 摸头和扔球的回应 |
| --- | ---: | --- |
| Lv.1 初见 | 0 | 一颗心 |
| Lv.2 熟悉 | 100 | 两颗心 |
| Lv.3 信任 | 300 | 增加星光 |
| Lv.4 亲近 | 700 | 增加爪印 |
| Lv.5 形影不离 | 1500 | 增加一圈彩色爱心 |

从 Lv.5 起每 1000 分再升一级，沿用第五阶段特效。在系统中减少或关闭动画效果会简化反馈。自定义图片沿用贴纸动作。

## 个人档案

每个角色单独计分。编辑内置角色时，新外观继承当前亲密度。直接复制或新建的角色从零开始。

首次运行会从原版导入常用设置及自定义外观，之后独立保存。Windows 版在 `%APPDATA%\Cat Cursor Affinity\` 独立保存数据。Mac 版的应用标识为 `local.catcursor.affinity`，数据位于 `~/Library/Application Support/Cat Cursor Affinity/`。其中 `affinity.json` 保存角色编号、累计和当天分数、日期与各类互动上次计分时间。Windows 版本还保存上次提醒时间和话术顺序，两端均不保存输入内容、点击位置或屏幕画面。仓库不含个人档案、自定义素材或用户设置。

## 开发与验证

### Windows 构建与测试

在已安装 .NET SDK 和 .NET Framework 4.8 目标包的 Windows 环境，打开仓库根目录，在 PowerShell 中运行以下命令。普通使用者可直接下载上面的安装包。

```powershell
cd windows
$env:CATCURSOR_DIR = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
dotnet build -c Release -o out
Start-Process ".\out\Cat Cursor 亲密版.exe" -ArgumentList '--icon','cat.ico','--wizard','out/setup.bmp' -Wait
dotnet build -c Release -o out
Start-Process ".\out\Cat Cursor 亲密版.exe" -ArgumentList '--bondtest','shots' -Wait
```

安装 NSIS 3.13 后可运行 `.\Package.ps1` 生成安装程序和免安装 ZIP。完整流程见 [Windows 构建与验收](.github/workflows/windows.yml)，包括菜单面板、动效、屏幕输入、档案、安装和卸载测试。

### macOS 自行编译

先安装 Xcode 命令行工具，再在终端执行以下命令。

```sh
git clone https://github.com/ericchan916/cat-cursor.git
cd cat-cursor
./build.sh
open "build/Cat Cursor 亲密版.app"
```

构建脚本只写入工程的 `build/` 目录。想长期使用，可以把生成的应用拖进「应用程序」。本地构建采用临时签名，未做 Apple 开发者公证。实机测试在 Apple 芯片上完成，Intel 仅验证了编译和签名。

### macOS 代码与测试

| 相关文件 | 功能 |
| --- | --- |
| `Sources/Affinity*.swift` | 积分、输入识别、菜单进度与升级特效 |
| `Sources/Joy*.swift`、`Sources/PortraitMotion.swift` | 姿势、动作衔接、头像跟随与互动记忆 |
| `Sources/Care*.swift` | 提醒调度、气泡与设置 |
| `Sources/LocalProfile.swift` | 导入原版配置、独立存档 |

构建后可在仓库根目录运行测试。使用空目录隔离测试存档。

```sh
python3 Languages/check.py
for test in Tests/*/test.sh Tests/joy/run.sh; do "$test" || exit 1; done
CATCURSOR_DIR="$(mktemp -d)" "./build/Cat Cursor 亲密版.app/Contents/MacOS/CatCursorAffinity" --logictest
```

调试构建支持菜单、特效和刷新节奏的实机检查。以下命令会短暂显示测试用的原生菜单、猫咪与特效。运行时请暂时避免操作菜单。

```sh
./build.sh --debug
APP="./build/Cat Cursor 亲密版.app/Contents/MacOS/CatCursorAffinity"
CATCURSOR_DIR="$(mktemp -d)" "$APP" --check-affinity
CATCURSOR_DIR="$(mktemp -d)" "$APP" --check-affinity-live
CATCURSOR_DIR="$(mktemp -d)" "$APP" --check-trails
CATCURSOR_DIR="$(mktemp -d)" "$APP" --check-cadence
```

## 署名与来源

本分支 1.5.1 基于 [brocketdesign/cat-cursor 的 1.4 源码](https://github.com/brocketdesign/cat-cursor/tree/320436985a25f86e9e4518ab54f4dce4d7f83117)。感谢原作者 brocketdesign 和各语言贡献者。沿用上游仓库的音效，图标从内置角色构建生成。Windows 亲密版沿用原版 C# 和 Direct3D 渲染器，源码位于 `windows/`。[原版说明](README.upstream.md)中的下载链接指向上游发行版。

该上游提交未附单独的许可证文件。本分支保留原有署名，未为上游代码与素材另行授予许可。

![第二集片尾，三花和黑白猫各添一根柴，围着篝火取暖](docs/demo/campfire.jpg)

> 开源让我们站在巨人的肩膀上。你添一根柴，我添一根柴，大家就能围在一起取暖。
