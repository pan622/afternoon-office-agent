# 内容配置

`defaults/` 是可提交的默认内容，`private/` 用于个人数据且已被 `.gitignore` 排除。

个人化步骤：

1. 复制 `content/templates/personal_content.example.json` 为 `game/personal_assets/personal_content.json`。
2. 将个人图片也放到 `game/personal_assets/`；整个目录默认不会提交。
3. 在个人配置中使用 `res://personal_assets/文件名.png` 指向图片。
4. `items` 可覆盖礼物、收藏品、CG、宝箱和成就；`ui_assets` 可覆盖面板底图、导航图标与小狗头像。
5. Godot 和后端共同读取这份个人配置；未提供个人字段时使用默认值，图片不存在时显示像素占位图。

V1 默认图像位于 `game/assets/generated/v1/`。稳定文件名可直接覆盖；推荐使用个人配置覆盖，方便保留 AI 占位图并随时回退。

API Key 不写入 JSON。复制 `backend/.env.example` 为 `backend/.env`，填写 `DEEPSEEK_API_KEY`。

完整的角色身份、素材路径、动画帧布局、提示词与界面文案修改说明见 [角色定制指南](../docs/character-customization.md)。人物画像使用 `ui_assets.owner_portrait`，角色名称与设定使用 `owner.display_name`、`owner.profile`。
