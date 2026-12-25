# StoryCheck

用 MoonBit 检查互动剧情的分支结构。剧情编辑器或 AI 写作工具导出 JSON 后，运行一次即可定位失效选项、不可达结局和走不出去的分支。无需模型、网络服务或第三方包。

## 一分钟复现

使用 MoonBit 工具链（已测试 moon 0.1.20261218），在仓库根目录执行以下命令。适用于 macOS 或 Linux。

```sh
moon test
moon run . -- "$(cat examples/trap.json)"
```

玩家从码头走进山洞，只能在石门和山洞之间来回。工具会打印最短复现路径，并以状态码 1 退出。

```text
NO_EXIT 码头 -> 山洞
NO_EXIT 码头 -> 山洞 -> 石门
UNREACHABLE_END 灯塔
```

给石门增加通往灯塔的选项，重跑修复样例。

```sh
moon run . -- "$(cat examples/fixed.json)"
# OK
```

## 输入约定

```json
{
  "start": "序章",
  "nodes": {"序章": ["回想", "回家"], "回想": ["序章"], "回家": []},
  "endings": ["回家"]
}
```

start 是入口。nodes 将唯一节点名映射到可选目标列表。endings 显式声明合法结局，结局必须没有出边。重复的 JSON 键会被拒绝。每次运行接收一个 JSON 字符串参数，大文件受系统命令行长度限制。

| 诊断 | 含义 |
| --- | --- |
| DUPLICATE_END / DUPLICATE_CHOICE | 结局重复声明或同一节点重复指向相同目标 |
| BAD_START | 入口未定义，仍检查选项和结局声明，跳过可达性分析 |
| BROKEN_LINK | 选项指向不存在的节点 |
| MISSING_END / END_HAS_CHOICES | 结局未定义或仍有选项 |
| UNREACHABLE / UNREACHABLE_END | 从入口无法访问的节点或结局 |
| DEAD_END | 可访问的空节点未声明为结局 |
| NO_EXIT | 可访问且有选项，但不存在通往合法结局的路径 |

返回码为 0 表示检查通过，1 表示发现剧情问题，2 表示参数或 JSON 不合法。可在构建流程中据此拦截有问题的剧情。

## 原理与边界

从合法结局反向遍历，标记至少能到达一个结局的节点。再从入口广度优先遍历，记录最短路径的前驱。NO_EXIT 会覆盖封闭循环及其无法脱离的上游路径。允许有出口的回环。检查只考虑静态选项，不执行道具、好感度或存档条件，也不保证所有玩法都会结束。

## 开发说明

本项目使用 OpenAI Codex 辅助实现与测试。示例为原创合成剧情。代码按 MIT 许可发布，见 LICENSE。

## 编辑器集成

`moon run . -- --json "$(cat examples/trap.json)"` 输出 JSON 字符串数组，成功时为 `[]`。退出码保持不变。

`--paths` 为每个可达的合法结局打印一条最短通关路线，便于设计人工回归测试。路线不会影响退出码。

`--stats` 统计可达节点占比、可达合法结局数，以及可达但无法通关的节点数。入口无效时不计算。

`moon run . -- --dot "$(cat examples/fixed.json)" > story.dot` 导出通过检查的剧情图。入口为蓝色，结局为双圈。可选用 Graphviz 的 `dot -Tsvg story.dot -o story.svg` 渲染。检查失败时输出诊断，请先检查退出码。

`--cycles` 在无法通关的可达分支上执行非递归深度优先遍历，遇到回边时打印实际循环路径。不会将上游节点列入循环，也不枚举所有简单环。
