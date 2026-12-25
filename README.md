# StoryCheck 0.3.0

[![Verify StoryCheck](https://github.com/jakelihua/storycheck-mbt/actions/workflows/verify.yml/badge.svg)](https://github.com/jakelihua/storycheck-mbt/actions/workflows/verify.yml)

**玩家走到潮门时，手里真的有钥匙吗？** 旧版沿剧情连线能找到灯塔。打开 [潮门样例](examples/harbor.json)，走近路的玩家没有钥匙，只能在潮门和礁石之间往返。绕道帮灯塔员的玩家到达同一扇门，却能正常通关。

StoryCheck 用 MoonBit 检查每个可达的「节点 + 变量值」能否到达某个结局，给出**最短受困路径**，生成能在修复后回放的测试。适合在互动叙事、任务流程和对话编辑器导出 JSON 后使用。核心只依赖 MoonBit 标准库，剧情在本地处理。

[Twine 导入与外部案例](docs/twee.md) · [格式与算法](docs/engine.md) · [验证记录与技术复盘](docs/evidence.md) · [旧版命令](docs/static.md) · [公开库接口](engine/pkg.generated.mbti)

## 两分钟演示

下载 [最近成功的 CI 运行](https://github.com/jakelihua/storycheck-mbt/actions/workflows/verify.yml) 中的 `storycheck-offline` 构件，解压后双击 `storycheck.html`。GitHub 下载构件通常需要登录。也可在仓库根目录用 MoonBit 和 Python 3 构建，无需 npm 或 Web 服务器。

```sh
sh scripts/build-web.sh
# 用浏览器打开 _build/storycheck.html
```

1. 默认样例「潮门的钥匙」会选中潮门的 #1 状态。开锁需要钥匙为 1，实际为 0。切换到 #4，比较同一节点的两份背包。
2. 点「回放测试」，7 个检查点有 2 个失败。点「应用样例修复」给近路加上钥匙，再回放，原 7 个检查点全部通过。修复后总状态数从 7 增至 8，页面同时检查新状态。
3. 换到「渡口之约」，修复方式是限制低信任时立约。死路消失，但旧测试会提示选项不再可用。确认这是预期设计后再点「重建测试集」。
4. 打开「编辑 JSON」，导入文件或直接修改。编辑保留首次测试集，导入开启新比较。将状态上限改成 2 重新检查，观察未知结果。所有内置剧情均为原创合成样例。

## 从 Twine 定位到原文

选择「Twee 合成样例 · 末班车」，点「来路 · 第 8 行」可看到抄近路的选项，点「出路 · 第 14 行」则选中验票链接。右侧的独立规则文件为这条边添加了车票条件。应用样例修复后回放，确认原来的路径还可执行。

导入自己的作品时，点「编辑 / 导入」→「导入剧情」，选择 .tw 或 .twee 纯文本。用 `[ending]` 标签标注结局，或导入含 endings 数组的 JSON 规则。可下载转换后的 StoryCheck JSON 供其他工具使用。只检查静态链接和附加规则，不执行宏和脚本。

```sh
moon run . -- --twee-check "$(cat examples/checkpoint.twee)"  # 只看连线可通关
moon run . -- --twee-check "$(cat examples/checkpoint.twee)" "$(cat examples/checkpoint.rules.json)"  # 退出 1
python3 scripts/case-study.py  # 另需 curl、Node 24、网络，下载固定版本的 CC0 文本
```

[外部作品验证](docs/twee.md#外部案例与两个故障对照)使用 Histoire de couloirs。原始文本的链接图在指定结局后检查通过。另在临时副本分别注入断链、自环，两处都能被定位。第三方原文未打包。

## 在终端复现

已验证 moon 0.1.20261218、moonc 1.0.0-rc3+59b6157b9。以下命令在 macOS 或 Linux 的仓库根目录执行。示例中前三次诊断的预期结果写在命令旁。

```sh
moon test
bad="$(cat examples/harbor.json)"
fixed="$(cat examples/harbor-fixed.json)"
moon run . -- --states "$bad"                    # 退出 1，witness 为 [0,1]
moon run . -- --generate "$bad" > _build/tests.json
moon run . -- --replay "$bad" "$(cat _build/tests.json)"    # 退出 1，#1、#3 失败
moon run . -- --replay "$fixed" "$(cat _build/tests.json)"  # 退出 0，checked 为 7
moon run . -- --states "$fixed"                  # 退出 0，8 个状态均可通关
moon run . -- --states "$bad" 2                  # 退出 3，STATE_LIMIT
```

`--states STORY [LIMIT]` 返回状态、反例和未到达节点。`--generate STORY [LIMIT]` 在探索完整时输出测试集，即使原故事有问题也能生成。`--replay STORY SUITE [LIMIT]` 只验证旧检查点。发布前同时跑 **states 与 replay**，防止新增分支漏检。

| 退出码 | 含义 |
| --- | --- |
| 0 | 检查通过，或测试集生成成功 |
| 1 | 找到受困状态、未到达节点或回放失败 |
| 2 | 参数、模型或测试集无效 |
| 3 | 超出预算，结果未知。生成模式此时输出诊断报告，请勿当成测试集 |

旧格式的目标字符串数组仍使用原来的默认模式、`--json`、`--stats`、`--paths`、`--cycles` 和 `--dot`。[静态样例和输出](docs/static.md) 保持原有接口。

### 大文件与编辑器

命令行传入长 JSON 可能超过系统参数长度。文件模式以 Node 24 为载体，调用同一个 MoonBit JS 导出函数，无 npm 运行依赖。

```sh
moon build --target js --release web/bridge
node scripts/story-file.mjs --generate examples/harbor.json > _build/suite.json
node scripts/story-file.mjs --replay examples/harbor-fixed.json _build/suite.json
node scripts/story-file.mjs --states examples/trust-fixed.json
```

### 从 Mooncakes 安装

[StoryCheck 0.3.0](https://mooncakes.io/docs/jakelihua/storycheck) 已按 MIT 发布。在使用方的 MoonBit 模块根目录执行以下命令。

```sh
MOON_REGISTRY_API=1 moon add jakelihua/storycheck@0.3.0
```

在调用方的 `moon.pkg` 导入 `"jakelihua/storycheck/engine"`，即可调用 `@engine.check`、`@engine.import_twee`、`@engine.generate` 和 `@engine.replay`。详见[接入说明](docs/engine.md#作为-moonbit-库使用)。

在本仓库运行 `python3 scripts/check-registry.py` 可复现[线上版本安装验证](docs/evidence.md#公开包安装验证)。离线开发可用 `moon.work` 引入本地源码，或解压 CI 的 `storycheck-module` 构件及内层模块包。

## 验证与授权

```sh
moon fmt --check && moon check && moon test && moon test --target js
sh check-cli.sh
# 完整验证还需要 Python 3、Node 24、npm、Google Chrome
npm install --no-save --no-package-lock --ignore-scripts @dagrejs/graphlib@2.2.4 playwright-core@1.56.1
sh scripts/verify.sh
```

[验证记录](docs/evidence.md) 包含旧版对照、独立算法、合成模型、性能、错误注入、已知限制和复现步骤。[GitHub Actions](.github/workflows/verify.yml) 在推送和 PR 时运行，还会执行独立的外部案例检查，保存离线演示和经验证的模块包。核心、前端与样例为本项目新增或延续的代码与数据，按 [MIT](LICENSE) 开源。OpenAI Codex 参与设计、实现、测试和文档。依赖来源及许可见验证记录。
