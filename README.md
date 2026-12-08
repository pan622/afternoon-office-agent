# 小狗的午后办公室

Godot 4 像素风陪伴游戏，采用 FastAPI、LLM 工具调用和本地长期记忆。

## 游戏主界面

<img src="docs/screenshots/00-main-office.png" alt="小狗的午后办公室游戏主界面" width="1140">

## 核心功能

- 人物对话、短期上下文、SQLite 长期记忆、日期索引及日期工具调用。
- 可选 Qdrant / FastEmbed 中文向量检索，SQLite 关键词检索回退。
- 聊天文本 TXT / CSV / JSON / JSONL 自动识别与 Windows 本地截图 OCR；编辑、预览、确认导入及重复记录去重。
- 办公室探索、小狗与小鸟互动、送礼、好感度、宝箱、图鉴与成就。
- 人物画像、图鉴照片和文字的个人配置覆盖接口。

## 发布范围

保留核心代码及当前使用的办公室、人物、小鸟、宝箱和界面素材。
不含私人聊天、个人照片原文件、个人配置、密钥、数据库、存档、日志及开发缓存；展示图片仅包含用户明确授权公开的游戏截图。
打飞机小游戏保留逻辑，贴图不发布，运行时使用几何占位显示；旧版素材和生成中间文件不发布。
默认相框使用通用占位图，个人内容需自行放入被忽略的 game/personal_assets 目录。

## 启动

需要 Python 3.10+、Godot 4.3+，并将 Godot 加入 PATH。
复制 backend/.env.example 为 backend/.env，填写自己的模型服务配置。MEMORY_BACKEND=sqlite 可关闭向量模型下载。
Windows 下双击 start_game.cmd。仅启动后端可运行 start_backend.cmd。
游戏内靠近主人按 F，选择“微信记录导入”。OCR 后请核对文字并补全日期与发送者，再预览并确认。
本地识别不调用云端；导入内容可在后续对话中随相关记忆发送给配置的 LLM 服务。

## 测试

在 backend 中安装 requirements-dev.txt，然后运行 python -m pytest -q。
Godot 逻辑测试位于 game/tests；默认禁用测试存档写入。

## 个人配置

参考 content/README.md 和 content/templates/personal_content.example.json。
当前模型适配器位于 backend/app/chat.py，环境变量名称使用 DEEPSEEK_*。

## 游戏局部画面

![小鸟](docs/screenshots/01-bird.png)
![成就](docs/screenshots/03-achievements.png)

### 真实照片融入游戏图鉴

支持用个人照片和文字替换图鉴内容，让现实生活中的回忆成为游戏内可查看的展示。下图为用户授权公开的实际游戏截图，照片原文件与个人配置不随项目发布。

![真实照片融入图鉴](docs/screenshots/04-personal-photo-example.png)
