# 从 Twine 的 Twee 文本检查路线

支持 [Twee 3](https://github.com/iftechfoundation/twine-specs/blob/master/twee-3-specification.md) 的一个受限子集，面向字面链接。只读取纯文本，不运行故事、加载图片或执行宏。输出是链接图及作者提供的规则所定义的模型，不能据此保证故事引擎在运行时的行为。

## 命令行

在仓库根目录执行。最后一行会以状态码 1 报告新识别的受困状态。

```sh
moon build --target js --release web/bridge
node scripts/story-file.mjs --twee examples/checkpoint.twee
node scripts/story-file.mjs --twee-check examples/checkpoint.twee
node scripts/story-file.mjs --twee-check examples/checkpoint.twee examples/checkpoint.rules.json
```

同一接口可以用 `moon run . -- --twee-check "$(cat examples/checkpoint.twee)" "$(cat examples/checkpoint.rules.json)"` 调用。MoonBit 包的 `@engine.import_twee(source, overlay=rules)` 返回 Projection，传 `projection.model.stringify()` 给 check、generate 所需的检查流程或 replay 即可复用原有 API。

- `--twee` 只导入。model 是可编辑的 StoryCheck JSON，lines 记录段落标题所在行，links 包含每个操作的来源、ID、目标和行号。leaves 仅列无出边的候选段落。notices 提示模型边界。返回 0 只表示转换成功。
- `--twee-check` 额外返回 report 及状态，沿用 0、1、2、3 退出码，默认预算 10,000。未指定任何结局时拒绝判定并返回 2。需自定义预算时，先导出 model 再用 `--states` 运行。
- 行号从 1 开始，按输入文本算。多文件项目需先按顺序拼接并确保文件间有换行。CRLF 和 UTF-8 BOM 均可读取。

## 支持范围

每个段落以行首 `:: 名称` 开始，可带标签和位置 JSON。StoryTitle 只作标题，StoryData.start 指定入口，缺省用 Start。StoryData.format 只接受 SugarCube 或省略。单行链接接受 `[[目标]]`、`[[文案->目标]]`、`[[目标<-文案]]` 和 `[[文案|目标]]`。去掉两端空白后的文案用作选项 ID，同一段落中必须唯一。改文案后应重新核对规则与旧套件。

- 在终点段落加自定义标签 `[ending]`，或在独立 JSON 文件里写 `{"endings":["站台"]}`。两种声明方式互斥。不要把所有无选项段落一律视为成功。
- 规则文件中的 variables 与[状态模型](engine.md)相同。rules 的每项须同时匹配 from、id、to，按需补上 when、set、add。重复、过期、未定义变量或拼错字段均被拒绝。规则只参与检查，不会改变原游戏。
- 不支持任意 SugarCube、Harlowe、脚本、宏、动态目标、条件块、链接设置器、转义标题、跨行链接或编译后的 HTML。常见不支持的标记会报行号，部分简单 div 和 img 会给出 HTML_NOT_EVALUATED 提示。识别器不是语法完备的解释器，可能拒绝普通文本或遗漏其他扩展语义。对含扩展逻辑的作品应手动建模并核对每个条件。

[末班车](../examples/checkpoint.twee) 是原创合成样例。单看链接，从站厅到闸机再到站台有路可走。加上[车票条件](../examples/checkpoint.rules.json)后，第 8 行抄近路的玩家没有车票，第 14 行验票操作被禁用。经窗口买票的玩家仍能到站台。

## 外部案例与两个故障对照

[lightlogic 的 Histoire de couloirs](https://github.com/lightlogic/twine-stories/tree/9a1820c1030a322924d144225b48ba9969d307c2/stories/HistoiresCouloirs/src) 是独立公开的法语 Twee 作品。该版本的 [README](https://github.com/lightlogic/twine-stories/blob/9a1820c1030a322924d144225b48ba9969d307c2/README.md#license) 将故事文本与 Twee 源文按 [CC0 1.0](https://github.com/lightlogic/twine-stories/blob/9a1820c1030a322924d144225b48ba9969d307c2/LICENSE) 公开。

```sh
python3 scripts/case-study.py
```

需联网、curl、Node 24、Python 3 和 MoonBit。脚本固定版本，核对许可、说明及两个源文本的 SHA-256，在临时目录按 story.twee、chap-couloirs.twee 顺序合并。手动依据故事末段将 piece2 声明为结局。只检查这两个文本的字面链接，不包含其他资源、样式和运行时代码。仓库和离线演示均不附带第三方故事文件。

| 输入 | 实测 |
| --- | --- |
| 原始两份文本 | 4 段、4 条链接、1 个指定结局，未到达与受困均为 0 |
| 临时将 gauche 的目标替换为不存在的段落 | 报告合并文本第 27 行断链，退出 2 |
| 临时将同一目标指回 gauche | 所有段落仍可达，只有 1 个状态受困，最短反例 1 步，退出 1 |

两项故障是人工注入的对照，原作没有这两处错误。这个小案例验证了导入能力和诊断行为，不能代表真实用户采用率、宏兼容性或生产规模。
