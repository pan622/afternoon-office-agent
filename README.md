# 忆伴｜记忆型 Agent 像素陪伴游戏

**把共同经历，变成下一次对话的起点。**

这是一款由记忆型 Agent 驱动、支持自定义角色设定的 **2D 像素风互动陪伴与轻度养成游戏**。玩家在洒满午后阳光的办公室里探索，与陪伴角色聊天、交换礼物，与场景中的小鸟互动，通过图鉴、成就和休闲射击小游戏积累共同经历。

项目围绕“有记忆的陪伴”展开：将现实聊天记录（微信、QQ等）、游戏对话和角色回礼事件汇入长期记忆，让角色在后续交流中回忆约定、延续话题，并结合好感度阶段表达关心。角色名称、性格、表达风格与关系背景可通过人物配置定义，人物画像、图鉴照片与文字也可替换，让角色设定与生活记忆共同塑造个性化的互动体验。

当前展示以“主人与小狗”为角色示例，呈现场景互动、记忆对话和关系成长的完整体验。通过替换人物设定、提示词、角色素材与界面称呼，可以延展为朋友、同事或自定义虚拟伙伴等主题。

## 游戏主界面

<img src="docs/screenshots/00-main-office.png" alt="忆伴游戏主界面" width="1140">

## 角色身份与关系背景可定义

通过人物设定，可以将陪伴角色塑造成朋友、同事或自定义虚拟伙伴，并配置名称、性格、表达风格与互动背景。角色设定、历史记忆和关系成长共同参与对话，让同一套 Agent 与场景承载不同的陪伴主题。

## 核心亮点：让角色拥有持续的共同记忆

记忆模块连接现实交流与游戏经历，围绕“说过什么、发生在什么时候、与谁有关”组织上下文。一次聊天、一份回礼、一段现实中的约定，都能成为角色后续回应的线索。

### 短期对话衔接，长期经历沉淀

近期对话保留在短期上下文中，支撑连续追问与话题延续；历史交流持久化到 SQLite，跨会话保存。重新进入游戏后，角色仍可从长期记忆中检索共同经历，让关系随着交流逐步积累。

### 日期与语义共同检索

日期索引直接定位今天、昨天、前天的交流，中文语义检索寻找与当前话题相关的经历。Agent 通过 Function Calling 调用日期工具，获取时间依据，再结合历史内容组织回复，让“昨天聊过什么”和“之前约定过什么”都有对应的记忆入口。

### 现实聊天与游戏事件汇入同一记忆库

文本导出、聊天截图、游戏内对话及角色回礼记录采用统一的数据结构，保存日期、发送者、来源与会话标识。本地对话和导入记录可一同参与回忆检索，把现实生活中的交流自然延续到虚拟角色互动中。

### 从聊天记录到可用记忆的完整流程

支持 TXT、CSV、JSON、JSONL 自动解析及 Windows 本地截图 OCR，依次完成识别、文字校正、结构化预览和确认导入。日期与发送者可以补全，重复记录自动去重，让历史交流逐步沉淀为角色可检索的记忆。

### 可扩展的中文检索能力

SQLite 提供持久化、日期索引与关键词检索，Qdrant 和 FastEmbed 提供可选的中文向量检索。检索结果与人物设定、关系阶段及近期上下文共同进入 LLM 对话流程，形成“记忆检索 → 日期工具调用 → 角色回复 → 新记忆写入”的交互闭环。

### 记忆对话示例

角色回忆昨天、前天的交流内容，并继续讨论之前提过的出行约定，让历史经历成为当前对话的一部分。

<img src="docs/screenshots/05-memory-dialogue.png" alt="角色结合历史记忆延续对话" width="1140">

## 游戏玩法

- **场景探索与互动**：在办公室中自由探索，阅读书籍、查看摆件与照片，与拥有日常动作的陪伴角色及小鸟互动。
- **角色对话与关系成长**：聊天和送礼推动好感度成长，解锁不同关系阶段的表达、回忆画面与角色回礼。
- **收集与成就**：开启宝箱获取礼物，丰富图鉴，完成好感度、收集和小游戏相关成就。
- **休闲射击小游戏**：通过移动、自动射击、道具和 Boss 挑战获得金币，连接礼物收集与养成循环。
- **可定制角色与回忆展示**：配置角色身份、性格与关系背景，用自己的照片与文字替换人物画像、图鉴图片和描述，在像素场景中保存生活片段。

## 技术架构

Godot 4 负责像素场景、角色动作、界面与游戏状态；FastAPI 提供对话、记忆检索和记录导入接口；LLM 负责角色回复与工具调用；SQLite 保存长期记忆，Qdrant / FastEmbed 提供中文语义检索。游戏状态与关系阶段共同参与角色表达，将 Agent 的记忆能力融入探索、互动与养成玩法。

## 更多游戏画面

### 小鸟互动

<img src="docs/screenshots/01-bird.png" alt="小鸟互动" width="640">

### 成就系统

<img src="docs/screenshots/03-achievements.png" alt="成就系统" width="640">

### 真实照片融入游戏图鉴

个人照片与文字可以成为游戏内的图鉴内容，让现实生活中的回忆融入虚拟场景。

<img src="docs/screenshots/04-personal-photo-example.png" alt="真实照片融入游戏图鉴" width="640">

## 如何替换角色与提示词

将 `content/templates/personal_content.example.json` 复制为 `game/personal_assets/personal_content.json`，把自己的素材放入 `game/personal_assets/`，在配置中用 `res://personal_assets/...` 指向它们。

| 要替换的内容 | 配置或代码路径 | 修改位置 |
| --- | --- | --- |
| AI 角色名称、性格、身份与关系背景 | `game/personal_assets/personal_content.json` | `owner.display_name`、`owner.profile` |
| 人物画像、玩家形象与对话头像 | 同一份个人配置 | `ui_assets.owner_portrait`、`ui_assets.dog_player`、`ui_assets.dog_avatar` |
| 行走、坐姿、柜前与窗前动作 | 同一份个人配置 | `ui_assets.owner_walk_right_8`、`owner_seated_right`、`owner_cabinet_12`、`owner_window_12` |
| 图鉴照片、回忆画面和文字 | 同一份个人配置 | `items.photo_1`、`items.cg_20` 等条目的 `image`、`name`、`description` |
| 角色提示词、记忆注入与关系阶段表达 | `backend/app/chat.py` | `ChatService._call_deepseek()` 中的 `system`，以及 `affinity_stage()` |
| 默认角色设定与固定回复 | `backend/.env`、`backend/app/config.py` | `CHARACTER_NAME`、`CHARACTER_PROFILE`、`HARD_RULE_TRIGGER`、`HARD_RULE_REPLY`；个人配置中的 `owner.hard_rules` |
| 游戏界面里的示例称呼、开场白与回礼文案 | `game/scripts/main.gd`、`game/scripts/owner_npc.gd`、`game/data/content.json` | 对话标签、菜单、动作描述及内容条目 |

素材原路径、动画帧布局、提示词示例和修改顺序见 [角色定制指南](docs/character-customization.md)。

## 本地运行

需要 Python 3.10+、Godot 4.3+，并将 Godot 加入 PATH。

1. 复制 backend/.env.example 为 backend/.env，填写自己的模型服务配置。设置 MEMORY_BACKEND=sqlite 可使用 SQLite 检索。
2. Windows 下双击 start_game.cmd 启动游戏；start_backend.cmd 可单独启动后端。
3. 靠近场景中的陪伴角色按 F，选择“微信记录导入”，校正识别结果并补全日期与发送者后，预览并确认导入。

个人画像与图鉴配置参考 content/README.md 和 content/templates/personal_content.example.json。

## 测试

在 backend 中安装 requirements-dev.txt，然后运行 python -m pytest -q。Godot 逻辑测试位于 game/tests。
