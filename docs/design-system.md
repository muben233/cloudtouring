# 景胜云游 Cloud Touring — UI/UX 设计规范

> PC 桌面端旅行规划应用 | Flutter Desktop | 现代简约风格 | 主色 Teal

---

## 一、色彩体系

### 1.1 语义色板

| Token | 色值 | 用途 |
|-------|------|------|
| `--color-primary` | `#0F766E` | 主按钮、导航栏、品牌标识 |
| `--color-on-primary` | `#FFFFFF` | 主色上的文字/图标 |
| `--color-secondary` | `#14B8A6` | 辅助色、标签、进度条 |
| `--color-accent` | `#EA580C` | 强调/CTA（收藏、点赞激活态） |
| `--color-background` | `#F0FDFA` | 页面底色 |
| `--color-surface` | `#FFFFFF` | 卡片/面板背景 |
| `--color-foreground` | `#134E4A` | 正文文字 |
| `--color-muted` | `#E8F0F3` | 弱化背景（输入框底色、禁用态） |
| `--color-muted-fg` | `#64748B` | 次要文字、提示 |
| `--color-border` | `#99F6E4` | 分割线、卡片边框 |
| `--color-destructive` | `#DC2626` | 删除/危险操作 |
| `--color-success` | `#16A34A` | 成功状态 |
| `--color-warning` | `#F59E0B` | 警告状态 |

### 1.2 功能色扩展

| 场景 | 色值 | 说明 |
|------|------|------|
| 地图路线 - 第1天 | `#2196F3` | 蓝 |
| 地图路线 - 第2天 | `#4CAF50` | 绿 |
| 地图路线 - 第3天+ | `#9C27B0` / `#F44336` / `#009688` | 紫/红/青循环 |
| 评分 4.5+ | `#DC2626` | 红（高分餐厅） |
| 评分 4.0-4.5 | `#F97316` | 橙 |
| 评分 3.5-4.0 | `#D97706` | 琥珀 |
| AI 生成内容标识 | `#8B5CF6` | 紫（AI 标签） |

### 1.3 Flutter 映射

```dart
class AppColors {
  static const primary = Color(0xFF0F766E);
  static const onPrimary = Color(0xFFFFFFFF);
  static const secondary = Color(0xFF14B8A6);
  static const accent = Color(0xFFEA580C);
  static const background = Color(0xFFF0FDFA);
  static const surface = Color(0xFFFFFFFF);
  static const foreground = Color(0xFF134E4A);
  static const muted = Color(0xFFE8F0F3);
  static const mutedFg = Color(0xFF64748B);
  static const border = Color(0xFF99F6E4);
  static const destructive = Color(0xFFDC2626);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFF59E0B);
}
```

---

## 二、字体排版

### 2.1 字体族

| 层级 | 中文 | 英文 | Flutter |
|------|------|------|---------|
| 标题 | 微软雅黑 Bold | Outfit | `Microsoft YaHei` |
| 正文 | 微软雅黑 Regular | Work Sans | `Microsoft YaHei` |
| 代码/数字 | Consolas | JetBrains Mono | `Consolas` |

> 注意：英文可引入 Google Fonts (Outfit + Work Sans)；中文优先系统字体微软雅黑，macOS 回退苹方。

### 2.2 字号阶梯

| Token | 大小 | 行高 | 用途 |
|-------|------|------|------|
| `text-hero` | 32pt | 1.2 | 首页大标题 |
| `text-h1` | 24pt | 1.3 | 页面标题、行程画布标题 |
| `text-h2` | 20pt | 1.3 | 区块标题（"猜你喜欢"） |
| `text-h3` | 17pt | 1.4 | 卡片标题、对话标题 |
| `text-body` | 14pt | 1.6 | 正文、景点描述 |
| `text-body-sm` | 13pt | 1.5 | 辅助文字、标签 |
| `text-caption` | 12pt | 1.4 | 次要信息、时间戳 |
| `text-xs` | 11pt | 1.3 | Badge、角标 |

### 2.3 字重语义

| 粗细 | 使用场景 |
|------|---------|
| Bold (700) | 页面标题、卡片标题、激活导航项 |
| SemiBold (600) | 区块标题、按钮文字 |
| Medium (500) | 标签、输入框 label |
| Regular (400) | 正文、描述、列表项 |

---

## 三、间距系统

基于 8dp 增量体系：

| Token | 值 | 用途 |
|-------|-----|------|
| `space-xs` | 4 | 图标与文字间距、紧凑内边距 |
| `space-sm` | 8 | 同行元素间距、Chip 间距 |
| `space-md` | 12 | 卡片内边距（小） |
| `space-lg` | 16 | 标准卡片内边距、列表项间距 |
| `space-xl` | 20 | 区块间距、页面 padding |
| `space-2xl` | 24 | 区块标题与内容间距 |
| `space-3xl` | 32 | 页面级大区块间距 |
| `space-4xl` | 40 | Hero 区域间距 |

### 布局尺寸

| 元素 | 尺寸 |
|------|------|
| 左侧导航栏宽度 | 80px (收缩) / 240px (展开) |
| 行程画布左侧面板 | flex=1 (约 380-480px) |
| 行程画布右侧地图 | flex=2 (约 600-800px) |
| 最大内容宽度 | 1440px |
| 卡片圆角 | 12px |
| 按钮圆角 | 12px（大）/ 10px（小） |
| 输入框圆角 | 10px |
| Chip/Tag 圆角 | 10px |
| 头像圆角 | 圆形 (50%) |

---

## 四、阴影与立体感

```dart
// 卡片 - 悬浮态
BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 8, offset: Offset(0, 2))

// 卡片 - 默认
BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 4, offset: Offset(0, 1))

// 导航栏/顶栏
BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 2, offset: Offset(0, 1))
```

原则：轻阴影，避免重投影，保持扁平现代感。

---

## 五、组件规范

### 5.1 按钮

| 变体 | 背景 | 文字 | 高度 | 圆角 |
|------|------|------|------|------|
| Primary | `primary` | `on-primary` | 46px | 12px |
| Secondary | `transparent` | `primary` | 46px | 12px (带 1.5px primary 描边) |
| Text | `transparent` | `primary` | 36px | — |
| Destructive | `destructive` | white | 36px | 10px |
| Icon | `transparent` | `primary` | 28-36px | 50% |

状态：Default → Hover(+10% 暗度) → Pressed(scale 0.97) → Disabled(opacity 0.38)

### 5.2 卡片

```dart
Card(
  margin: EdgeInsets.only(bottom: 12),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  elevation: 1,  // 0.04 opacity shadow
  child: Padding(padding: EdgeInsets.all(16), ...)
)
```

- 景点卡片（首页横向滚）：180×200px，图片区 + 信息区
- 路线卡片：240×120px，标题 + 作者 + 点赞 + 景点数
- 行程画布景点卡片：全宽，左序号 + 名称 + 删除/拖拽

### 5.3 输入框

```dart
TextField(
  decoration: InputDecoration(
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    filled: true,
    fillColor: muted,
  )
)
```

- 高度 ≥44px（满足可点击目标）
- Label 始终可见，不用 placeholder-only
- 错误状态：红色边框 + 下方错误文字

### 5.4 导航栏 (NavigationRail)

- 5 个入口：首页 / 行程 / 广场 / 好友 / AI伴游
- 当前选中：`primary` 色图标 + 文字，背景 `primary` 8% 透明度高亮
- 未选中：`muted-fg` 色图标 + 文字
- 每个项：图标 24px + 文字 12px
- 顶部留用户头像入口，底部留设置入口

### 5.5 地图面板

- 底图：高德矢量瓦片（风格 8，无标注简洁版）
- 路线 polyline：5px 宽，按天分色，半透明
- 景点 marker：白色圆形 + 彩色边框 + 序号，40×40px
- 点击 marker：弹出景点名 tooltip
- 缩放：3-18 级

### 5.6 对话气泡 (AI伴游)

- 用户消息：`primary` 色背景，白色文字，右对齐
- AI 消息：`muted` 色背景，`foreground` 色文字，左对齐
- 圆角：12px，发送者对应角为 4px
- AI 生成内容标注紫色 "AI" 标签

---

## 六、行程画布交互规范

### 6.1 拖拽排序

| 行为 | 规范 |
|------|------|xx
| 拖拽手柄 | 每个景点卡片右侧 `drag_handle` 图标（灰色） |
| 拖拽反馈 | 长按 200ms 激活 → 卡片 elevation 提升至 6 → 跟随手指移动 |
| 放置 | 松手后卡片归位，elevation 恢复 |
| 跨天移动 | 支持从"第1天"拖到"第2天"，自动更新分组 |
| 地图联动 | 每次拖拽结束后 300ms debounce，自动重绘路线 |
| 撤销 | 暂不支持（可后续用 SnackBar "撤销"实现） |

### 6.2 天数管理

- 天数列在画布标题下方：`- 3 +`
- 增减触发景点均分逻辑
- 每天独立标题（可点击编辑）、独立颜色路线

### 6.3 智能优化

- 触发条件：≥2 个景点
- 等待时显示 Modal：算法名称 + 进度动画
- 完成后 SnackBar 提示节省百分比

### 6.4 保存

- 按钮在优化按钮右侧
- 成功：SnackBar "行程已保存"
- 失败：SnackBar 红色 "保存失败，请重试"
- 发布到社区：勾选框 + 保存时生效

---

## 七、响应式断点

以 PC 桌面端为主（高宽比 16:9 ~ 21:9），同时兼容平板：

| 断点 | 宽度 | 布局策略 |
|------|------|---------|
| Compact | < 768px | 导航栏收缩为仅图标(56px)，画布改为上下布局（上地图下卡片） |
| Medium | 768–1024px | 导航栏展开文字(80px)，画布 flex=1:1 |
| Expanded | ≥ 1024px | 完整布局，导航栏 80px，画布 flex=1:2，内容 max-width=1440px |

### 当前实现策略

优先实现 Expanded 断点（目标用户使用桌面端 ≥1366×768 分辨率），Compact/Medium 断点为降级兼容。

---

## 八、动效规范

| 类型 | 时长 | 缓动 | 说明 |
|------|------|------|------|
| 页面切换 | 200ms | ease-out | 淡入 + 轻微位移(0→10px) |
| 按钮按下 | 150ms | — | scale 1→0.97 |
| 卡片悬浮 | 200ms | ease-out | elevation 提升 + 轻微上移(-2px) |
| 拖拽拾起 | 150ms | ease-out | elevation 1→6 |
| 列表重排 | 300ms | ease-in-out | 周围卡片让位动画 |
| SnackBar | 300ms | ease-out | 底部滑入，3s 后自动消失 |
| 加载 Skeleton | — | — | 浅色脉冲 (shimmer) |
| 路线重绘 | 0ms | — | 立即更新，不设过渡（地图性能优先） |

### 遵循原则

- 所有动画 ≤300ms（避免用户等待感）
- 使用 `Transform` 和 `Opacity`，不触发 layout
- 尊重 `prefers-reduced-motion`（检测系统设置）

---

## 九、图标规范

- 使用 `Icons`（Material Design Icons），统一 outline 风格
- 品牌/装饰图标使用 `Icons` filled 变体
- 禁用 emoji 作为功能图标
- 最小触摸区域 44×44dp（`IconButton` 默认满足）

### 常用图标映射

| 功能 | 图标 |
|------|------|
| 首页 | `home` / `home_outlined` |
| 行程画布 | `map` / `map_outlined` |
| 社区广场 | `forum` / `forum_outlined` |
| 好友 | `people` / `people_outlined` |
| AI伴游 | `smart_toy` / `smart_toy_outlined` |
| 搜索 | `search` |
| 智能优化 | `route` |
| 保存 | `save_outlined` |
| 导出 | `file_download_outlined` |
| 删除 | `delete_outline` |
| 收藏 | `bookmark` / `bookmark_border` |
| 添加 | `add` |
| 拖拽 | `drag_handle` |
| 刷新 | `refresh` |
| 餐厅 | `restaurant` |
| 景点 | `landscape` |

---

## 十、无障碍 (Accessibility)

| 规则 | 状态 |
|------|------|
| 正文文字对比度 ≥4.5:1 | ✅ `#134E4A` on `#FFFFFF` = 7.2:1 |
| 大标题对比度 ≥3:1 | ✅ |
| 触摸目标 ≥44×44dp | ✅ Material IconButton 默认 |
| 颜色不是唯一信息载体 | ⚠️ 需确保地图路线颜色有对应文字标签 |
| 键盘操作支持 | ⚠️ 拖拽需要键盘替代方案（上下箭头排序按钮） |
| 焦点环可见 | ⚠️ 需添加 |

---

## 十一、与现有代码的差异对照

| 现有代码 | 规范建议 |
|---------|---------|
| `Colors.teal` (Material Teal `#009688`) | → `#0F766E`（更沉稳的深青） |
| `Colors.teal.shade200` / `shade50` | → `secondary` / `background` |
| 无统一的间距系统 | → 引入 8dp 增量 |
| 字体随系统默认 | → 明确指定微软雅黑 |
| elevation 混用 | → 统一三档 elevation |

> 迁移策略：渐进式替换，新组件遵循规范，旧组件在修改时顺带对齐，避免一次性大重构。
