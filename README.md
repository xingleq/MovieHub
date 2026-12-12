# MovieHub

MovieHub 是一款面向 Windows 的本地影视库和游戏启动器。它整理电影、动画、电视剧和本地 EXE 游戏，并在同一个首页展示最近观看和游玩的内容。

> 当前版本：以 [`pubspec.yaml`](pubspec.yaml) 的 `version` 字段为准
> 目标平台：Windows 10/11 桌面端，支持电脑屏幕和 HDMI 外接电视

## 功能截图

### 首页

![MovieHub 首页](assets/images/screenshot/home.png)

### 动画

![MovieHub 首页](assets/images/screenshot/tab.png)

### 设置

![MovieHub 设置页](assets/images/screenshot/settings.png)

## 主要功能

- 本地媒体库
  - 添加一个或多个本地影视目录。
  - 扫描 `mp4`、`mkv`、`avi`、`mov`、`flv`、`ts`、`m2ts` 等常见视频文件。
  - 使用 SQLite 将媒体索引、刮削结果、收藏状态和观看进度保存到本机。
  - 重新扫描时尽量保留已有资料和播放记录。
  - 可开启目录实时监控，新增或移动影片后自动更新媒体库（播放期间会推迟到播放结束）。

- 电影、动画与电视剧整理
  - 根据文件名识别电影和剧集。
  - 支持 `S01E01`、`1x01` 等常见剧集命名格式。
  - 自动将电视剧按剧集归组，并在详情页按季、集浏览。
  - 首页提供继续观看、最近加入、动画、电影、电视剧和收藏入口。

- TMDB 资料刮削
  - 使用 TMDB 获取片名、海报、背景图、简介、评分、类型、导演、演员和片长。
  - 支持单项匹配、剧集整组匹配、批量匹配和手动搜索匹配。
  - 海报和背景图会缓存在本机，后续浏览无需重复下载。
  - 支持配置 TMDB 访问代理，适合需要本机代理访问 TMDB 的网络环境。

- 内置本地播放器
  - 基于 `media_kit` 播放本地视频。
  - 支持暂停、进度拖动、音量、倍速、截图、全屏、字幕/音轨切换和自动下一集。
  - 自动保存播放进度，未看完的内容会出现在首页“继续观看”中。
  - 支持默认字幕偏好设置。

- 个性化与系统集成
  - 支持深色、浅色和跟随系统主题。
  - 支持自定义本地背景图片。
  - 支持 Windows 登录后自动启动。
  - 设置页可管理媒体目录、刮削配置、播放偏好、外观和关于信息。

## 首次使用

连接 Xbox 手柄后，可用方向键或左摇杆移动焦点，按 A 确认、B 返回、X 查看卡片详情。
LB 和 RB 在可见栏目之间切换。菜单键可打开全局菜单。可在「设置 → 外观 → 顶部导航」选择显示哪些栏目。

| 场景 | 手柄操作 |
|---|---|
| 播放影片 | A 播放或暂停，左右快退或快进 10 秒，上下调整音量，LB / RB 切换上一集或下一集，Y 选集，X 切换全屏，B 退出当前层 |
| 播放菜单 | 菜单键可打开倍速、字幕、音轨、截图和关闭视频等操作 |
| 输入文字 | 聚焦输入框后按 A 打开屏幕键盘。支持英文、数字、符号和按拼音音节选字。LB / RB 移动光标，Y 完成，B 取消 |
| 选择文件 | 方向键浏览磁盘、目录和文件，A 打开或选择，B 返回上一级，Y 确认当前目录 |

1. 启动应用后进入左侧导航的“设置”。
2. 打开「本地库 → 内容目录 → 影视目录」，选择「添加影视目录」。
3. 点击“重新扫描”，等待视频出现在首页或对应分类中。
4. 如需补全海报和影片资料，在「设置 → 资料匹配 → 影视资料 · TMDB」填写 TMDB Read Access Token。
5. 点击“匹配未刮削条目”，或在单个条目详情页手动匹配。
6. 点击海报进入详情页；电影可直接播放，电视剧可选择具体集数播放。

## 本地游戏库

在「设置 → 本地库 → 内容目录 → 游戏目录」可以添加多个游戏目录。Steam 请选择库中的 `steamapps\common`，Epic 和自备游戏请选择包含各游戏安装文件夹的上一级目录。MovieHub 将它们汇总到同一个游戏库，每个安装分别保存启动 EXE、收藏和家庭游玩权限。

扫描后在「管理游戏」中确认每款游戏的启动 EXE，再开启「允许家庭游玩」。新增游戏后可以在同一页重新扫描。如果整套游戏目录换盘，选择该目录的「更改位置」可沿用原有游戏记录。

- **家庭游戏时限**默认每轮 30 分钟、每天 1 轮。换游戏会继续累计本轮时间。到点后有 60 秒保存进度，归零会结束 MovieHub 启动的游戏进程组。「设置 → 播放与时长 → 游戏时长限制」可选「不限时间」，持续生效，直到切回按轮计时。
- **游戏页**可按最近玩或收藏筛选。在「系统与关于」中可以开启「启动时打开游戏页」。
- **封面和资料**可以使用游戏目录里的 `cover.png`（或 `poster`）和 `background.jpg`（或 `backdrop`）。在「设置 → 资料匹配 → 游戏资料 · RAWG」配置 [RAWG](https://rawg.io/apidocs) API Key。「测试连接」可在空游戏库查询示例。本地作品可在「本地库 → 管理游戏」手动匹配。匹配结果和图片缓存在本机，显示 RAWG 资料的页面提供来源链接。
- **HDMI 和手柄**可以在电视上操作首页和游戏页。游戏启动后由游戏接收手柄输入。存档提示尝试定位到游戏当前所在的显示器，建议使用窗口化或无边框全屏。游戏能否用手柄存档取决于游戏本身。

家庭时限管理的是从 MovieHub 启动的游戏。要同时约束直接从 Windows 桌面打开的程序，需要 Windows 账户层面的限制。强制退出可能丢失未存档的进度。

## TMDB 配置

MovieHub 不内置 TMDB 凭据。请自行在 [TMDB API 设置](https://www.themoviedb.org/settings/api) 创建并使用 **API Read Access Token**。

在应用内打开「设置 → 资料匹配 → 影视资料 · TMDB」，填写令牌并保存即可。令牌仅保存于当前 Windows 用户的本地应用数据目录，不会写入源代码或 Git 仓库。

如果 TMDB 请求超时，而浏览器已通过代理正常访问 TMDB，可在「设置 → 资料匹配 → 资料匹配代理」填写 TMDB 和 RAWG 共用的本机代理，例如：

```text
127.0.0.1:7890
```

请确认代理软件开启了本地 HTTP 代理端口；仅能在浏览器中访问并不一定代表桌面应用会自动使用该代理。

## 本地数据与隐私

Windows 下，应用数据默认保存在：

```text
%APPDATA%\MovieHub
```

其中包含媒体库 SQLite 数据库、TMDB 设置和图片缓存。播放器截图默认保存到：

```text
%USERPROFILE%\Pictures\MovieHub
```

MovieHub 的媒体索引、观看记录、收藏、TMDB 令牌和图片缓存均保存在本机。仅在你主动使用 TMDB 刮削或下载海报/背景图时，应用才会与 TMDB 通信。

删除应用程序不会自动删除这些个人数据；需要重置资料时可手动删除上述 `MovieHub` 数据目录。

## 安装与发布

如果你只是使用 MovieHub，请下载 Release 页面中的 Windows 安装包并运行。

如果系统提示未知发布者，是因为当前版本暂未进行代码签名；确认安装包来源可信后可选择继续运行。

## 开发环境

- Flutter stable，需包含 Dart `3.12.2` 或兼容版本
- Windows 10/11
- Visual Studio Community / Build Tools，并安装“使用 C++ 的桌面开发”工作负载
  - MSVC C++ x64/x86 生成工具
  - Windows SDK
  - CMake Tools for Windows

检查环境：

```powershell
flutter doctor
```

安装依赖并以 Windows 桌面端启动：

```powershell
flutter pub get
flutter run -d windows
```

常用质量检查：

```powershell
dart format lib test
dart analyze
flutter test
```

## 打包发布

构建 Windows Release：

```powershell
flutter build windows --release
```

生成文件位于：

```text
build\windows\x64\runner\Release
```

分发时请复制整个 `Release` 文件夹，不能只复制 `moviehub.exe`，因为播放器和 Flutter 运行时依赖其中的 DLL 文件。

项目提供 Inno Setup 安装脚本：

```text
installer\MovieHub.iss
```

应用版本统一在 `pubspec.yaml` 的 `version` 字段维护。Windows 构建版本、应用内“关于”信息及 Windows 安装包版本都会从这里读取，无需在其他文件中重复修改。

构建 Release 后，可使用 Inno Setup 打开该脚本并编译安装包。默认输出文件名为：

```text
installer\MovieHub-<version>-setup.exe
```

## 当前限制与后续方向

- 目前只支持 Windows，本地媒体库不提供局域网或云端同步。
- 目录实时监控仅覆盖本地目录；网络位置能否收到变化通知取决于文件系统。
- 已支持的本地视频格式以扫描器列表为准，暂不支持 ISO。
- AI 推荐、自动下载字幕、Trakt/豆瓣同步、Jellyfin/Plex 导入和移动端同步仍属于后续规划。

## 技术栈

- Flutter / Dart
- SQLite
- media_kit（基于 libmpv）
- TMDB API
- Inno Setup

## 致谢

- 屏幕键盘的离线拼音字表由 [pinyin-data v0.16.0](https://github.com/mozillazg/pinyin-data/tree/v0.16.0) 整理，项目随附 MIT 许可。

- 感谢 [TMDB](https://www.themoviedb.org/) 提供影视资料数据服务。
- 感谢 [Linux.do](https://linux.do/) 社区提供交流、反馈和推广支持。

### 字体致谢

本项目使用以下开源字体为像素风格界面提供支持：

- 感谢 TakWolf 开源的 [Ark Pixel Font](https://github.com/TakWolf/ark-pixel-font)，为应用提供中文像素字体（Apache License 2.0）。
- 感谢 Cody "CodeMan38" Boisclair 创作的 [Press Start 2P](https://fonts.google.com/specimen/Press+Start+2P)，为应用提供英文字母与数字像素字体（SIL Open Font License 1.1）。
- 感谢 SolidZORO 开源的 [Zpix](https://github.com/SolidZORO/zpix-pixel-font)，为应用提供像素标签字体（Free for commercial and personal use）。

本项目与 TMDB 官方无隶属关系，TMDB 相关数据和图片版权归其原始权利方所有。
