# 角色定制指南

忆伴将角色设定、记忆与视觉素材结合起来。当前展示以“主人与小狗”为例；更换主题时，按“人物设定 → 图片与动画 → 提示词与界面称呼”的顺序调整即可。

## 1. 创建人物配置

复制 `content/templates/personal_content.example.json` 为 `game/personal_assets/personal_content.json`。素材可以按下面的目录组织：

```text
game/personal_assets/
├── personal_content.json
├── characters/
│   ├── companion_portrait.png
│   ├── player_walk.png
│   ├── player_avatar.png
│   ├── companion_walk.png
│   ├── companion_seated.png
│   ├── companion_cabinet.png
│   └── companion_window.png
└── photos/
    └── memory_01.jpg
```

`res://` 对应 `game/` 目录。例如 `res://personal_assets/photos/memory_01.jpg` 对应本地的 `game/personal_assets/photos/memory_01.jpg`。

一个朋友主题的配置示例：

```json
{
  "owner": {
    "display_name": "林间",
    "profile": "你是林间，是玩家认识多年的朋友。性格温和，喜欢摄影与散步。称呼玩家为你，像朋友一样自然交流，结合共同经历延续话题。回复简洁，偶尔带一点幽默。",
    "hard_rules": [
      {"contains": "早上好", "reply": "早上好，今天也一起积攒一点新回忆吧。"}
    ]
  },
  "ui_assets": {
    "owner_portrait": "res://personal_assets/characters/companion_portrait.png",
    "dog_player": "res://personal_assets/characters/player_walk.png",
    "dog_avatar": "res://personal_assets/characters/player_avatar.png",
    "owner_walk_right_8": "res://personal_assets/characters/companion_walk.png",
    "owner_seated_right": "res://personal_assets/characters/companion_seated.png",
    "owner_cabinet_12": "res://personal_assets/characters/companion_cabinet.png",
    "owner_window_12": "res://personal_assets/characters/companion_window.png"
  },
  "items": {
    "photo_1": {
      "name": "一起散步的下午",
      "description": "那次约好的公园散步。",
      "image": "res://personal_assets/photos/memory_01.jpg"
    }
  }
}
```

按实际要替换的内容保留配置项，素材文件准备好后填写对应路径。`owner`、`dog_player` 等是现有代码使用的配置键，保留这些键名即可为它们配置不同的角色与形象。

## 2. 素材替换位置与动画布局

以下路径均相对仓库根目录。个人配置会覆盖 `game/data/content.json` 中同名的 `ui_assets` 项。

| 素材 | 个人配置键 | 当前默认文件 | 动画要求 |
| --- | --- | --- | --- |
| 陪伴角色画像 | `ui_assets.owner_portrait` | `game/assets/generated/v6/characters/owner_office_portrait.png` | 静态图片，界面按容器比例显示 |
| 玩家行走形象 | `ui_assets.dog_player` | `game/assets/generated/v2/dog/dog_walk_atlas.png` | 4 列 × 2 行，每格 256 × 256，共 1024 × 512；保持原图的方向与帧顺序 |
| 玩家对话头像 | `ui_assets.dog_avatar` | `game/assets/generated/v1/ui/dog_avatar.png` | 静态头像；对话头像也会优先从玩家行走图集取帧 |
| 陪伴角色行走 | `ui_assets.owner_walk_right_8` | `game/assets/generated/v6/characters/owner_walk_right_8_normalized.png` | 单行 8 帧，左向由代码镜像 |
| 陪伴角色坐姿 | `ui_assets.owner_seated_right` | `game/assets/generated/v6/characters/owner_seated_right.png` | 单行 4 帧 |
| 陪伴角色柜前动作 | `ui_assets.owner_cabinet_12` | `game/assets/generated/v9/characters/owner_cabinet_12.png` | 4 列 × 3 行，共 12 帧 |
| 陪伴角色窗前动作 | `ui_assets.owner_window_12` | `game/assets/generated/v9/characters/owner_window_12.png` | 4 列 × 3 行，共 12 帧 |
| 图鉴照片 | `items.photo_1.image` 等 | `game/data/content.json` 的 `collections` | 同时可改 `name` 和 `description` |
| 回忆画面 | `items.cg_20.image` 等 | `game/data/content.json` 的 `cgs` | 配置不同好感度阶段的图片与描述 |
| 场景背景 | `ui_assets.office_background` | `game/assets/generated/v8/office_monitor_corrected_lamp_off.png` | 背景替换后，可在 `main.gd` 中调整交互位置与碰撞范围 |

人物画像使用 `ui_assets.owner_portrait`；该字段由前端实际读取。角色图片缩放、视觉偏移与碰撞体位于 `game/scripts/dog_player.gd` 和 `game/scripts/owner_npc.gd`。替换动画时先沿用原有帧布局，再根据新形象调整这些参数。

素材合并与加载逻辑位于 `game/scripts/content_db.gd` 的 `_apply_personal()`，默认资源映射位于 `game/data/content.json`。

## 3. 修改角色提示词

### 人物身份、称呼和表达风格

主要入口是 `game/personal_assets/personal_content.json`：

- `owner.display_name`：LLM 使用的角色名称及角色回复的记忆发送者名称。
- `owner.profile`：身份背景、与玩家的关系、玩家身份、称呼、性格、兴趣和表达风格。
- `owner.hard_rules`：指定触发词对应的固定回复。

例如，将关系写成“长期合作的同事”，并在 `profile` 中写明玩家也是同事，即可让角色以这个背景组织回复。通过 `backend/.env` 的 `CHARACTER_NAME`、`CHARACTER_PROFILE`、`HARD_RULE_TRIGGER`、`HARD_RULE_REPLY` 也可设置默认值；个人 JSON 中提供的角色字段优先于这些默认值。

### 系统提示词与关系成长

`backend/app/chat.py` 是 Agent 对话流程的主要入口：

| 位置 | 作用 | 更换主题时可调整的内容 |
| --- | --- | --- |
| `ChatService._call_deepseek()` 内的 `system` | 组合角色名称、人物设定、关系阶段、长期记忆与回复要求 | 角色口吻、对玩家的称呼、表达方式、回复长度 |
| `affinity_stage()` | 根据好感度生成关系阶段描述 | 将“初识、熟悉、友好、亲密、挚友”等阶段改为适合主题的成长阶段 |
| `recent_messages` 与 `memory_text` | 将近期对话和长期经历整理为上下文 | 对话角色映射、记忆展示格式和日期标签 |
| 日期工具及其调用流程 | 为日期相关对话提供时间依据 | 按主题拓展新的工具与交互 |

后端配置加载位于 `backend/app/config.py` 的 `get_settings()`。更改个人配置、环境变量或提示词代码后，重新启动后端；更改前端配置和素材后，重新启动游戏。

## 4. 同步界面文案与游戏内容

角色主题由提示词和界面文案共同呈现。当前示例中的称呼分别位于下面几处：

| 文件 | 需要关注的位置 |
| --- | --- |
| `game/scripts/main.gd` | `show_owner_menu()` 的菜单称呼，`show_chat()` 的对话标题与玩家标签，发送状态、送礼说明、回礼提示，以及 `_store_owner_gift_memory()` 的发送者名称和事件文字 |
| `game/scripts/owner_npc.gd` | `display_name`，`dialogue_opening()` 的开场白和 `menu_description()` 的动作描述 |
| `game/data/content.json` | 书籍、礼物、图鉴和回忆画面的名称、描述、回礼台词；个人配置的 `items` 可覆盖这些条目 |
| `backend/app/config.py` 与 `backend/.env` | 默认角色名称、人物设定和固定回复 |
| `game/project.godot` | `application` 下的 `config/name`，用于修改游戏窗口标题 |

人物配置控制 AI 的名称与设定，前端脚本中的对话标签和场景文案按上表同步修改。更换主题时保留 `owner`、`player`、`photo_1` 等内部 ID，调整对外显示的名称、描述、素材与提示词即可。

## 5. 换角色后的体验检查

启动游戏，依次查看玩家移动、陪伴角色动作、人物画像与对话标签；再测试角色自我介绍、连续追问、昨天的记忆检索及回礼事件。这样可以同时确认视觉、提示词和记忆中的角色名称已统一到新主题。
