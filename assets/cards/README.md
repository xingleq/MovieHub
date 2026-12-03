# MovieHub 卡片资源

卡图通过独立 ZIP 导入。导入入口为「设置 → 播放与家长控制 → 抽卡卡包」。
还未导入卡图时，可以用默认卡面继续抽卡和查看已有收藏。

## 卡包格式

ZIP 根目录放置 UTF-8 的 `cardpack.json`，图片放在 `images/` 下。

```json
{
  "schemaVersion": 1,
  "packId": "pokemon",
  "packVersion": 1,
  "name": "宝可梦",
  "cards": [
    {
      "id": "pokemon.pikachu",
      "name": "皮卡丘",
      "rarity": "A",
      "attack": 550,
      "defense": 400,
      "skillName": "电击",
      "skillDescription": "对目标释放电流。",
      "image": "images/pikachu.webp"
    }
  ]
}
```

- `packId` 是固定的卡包标识。另一个系列使用另一标识。
- 修改原卡包时，沿用 `packId`、提高整数 `packVersion`，并提交当前卡池的完整清单。
- 保留已有卡片的 `id` 以沿用收藏记录。新卡可用 `pikachu` 或 `pokemon.pikachu`，导入后这两个写法对应同一张卡。数码宝贝内置卡沿用原 ID。
- 稀有度可填 `C`、`B`、`A`、`S`、`SSR`。攻防为非负整数。
- 图片支持 PNG、JPEG 和 WebP。省略 `image` 时使用默认卡面。填写了路径时，ZIP 中需要有对应文件。
- ZIP 最大 512 MiB，单张卡图最大 32 MiB，解压后的卡图总计最大 1 GiB。
- 多个卡包共用抽卡次数和保底，卡册可按系列筛选。新版清单移出的卡片仍可在已有卡册里查看。

## 导出已有数码宝贝卡图

原始素材继续保存在下列目录。素材文件由 `.gitignore` 忽略。
运行 `dart run tool/export_gacha_pack.dart`，在 `build/card-packs/` 取得 ZIP。

```text
assets/cards/images/c/      C
assets/cards/images/b/      B
assets/cards/images/a/      A
assets/cards/images/s/      S
assets/cards/images/ssr/    SSR
```

## 命名建议

```text
assets/cards/images/c/c-gqs.png
assets/cards/images/b/b-ygs.png
assets/cards/images/a/a-bls.png
assets/cards/images/s/s-jxbls.png
assets/cards/images/ssr/ssr-zdbls.png
```

## 图片建议

- 竖版卡面：建议 768x1075 或 1024x1434。
- 新卡包可使用 PNG、JPEG 或 WebP；现有数码宝贝导出清单沿用原 PNG 文件名。
- 图片里可以只放角色立绘和背景；稀有度、攻击力、防御力、技能名会由应用 UI 绘制，避免 AI 写错字。

## AI 制图提示词模板

```text
请根据下面的角色设定生成一张竖版抽卡卡面插画。
不要在图片里写任何文字、数字、等级、攻击力、防御力或技能名。
只画角色、动作、背景、光效和稀有度氛围。

角色名称：蓝星守护者
作品/世界观：MovieHub 原创儿童向冒险世界
角色性格：勇敢、可靠、保护同伴
年龄气质：小朋友喜欢的可爱少年英雄，不要成人化
外观要点：蓝白色护目镜、星星徽章、短披风、圆润机甲手套
服装颜色：天空蓝、白色、少量金色
动作：举起护盾保护身后的伙伴
背景：柔和云朵、星光、浅蓝色天空
稀有度：SSR，金色和蓝色光效，闪亮但不要刺眼
画风：明亮、干净、儿童友好、动画电影质感
构图：角色完整居中，留出顶部和底部安全边距，适合竖版卡牌裁切
负面要求：不要文字，不要水印，不要恐怖元素，不要真实照片风格，不要过度复杂背景
```
