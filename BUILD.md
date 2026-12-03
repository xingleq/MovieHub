# MovieHub Windows 构建

## 构建程序

```powershell
.\build-release-public.ps1
```

Windows Release 产物位于 `build/windows/x64/runner/Release/`。随后用 Inno Setup 打开
`installer/MovieHub.iss`，编译生成安装包。程序和安装包使用 `pubspec.yaml` 中的版本。

## 导出个人卡包

```powershell
.\build-release-private.ps1
```

该脚本构建相同的 Windows 程序，再把已有卡图单独导出到
`build/card-packs/MovieHub-Digimon-v1.zip`。只导出卡包时，可以直接运行：

```powershell
dart run tool/export_gacha_pack.dart
```

更新原卡包时在命令末尾指定更高的版本号，例如 `dart run tool/export_gacha_pack.dart 2`。
在 MovieHub 的「设置 → 播放与家长控制 → 抽卡卡包」中导入 ZIP。
卡包格式见 [卡片资源说明](assets/cards/README.md)。
