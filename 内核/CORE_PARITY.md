# 原版内核 × 重做版内核 · 最终对比

对比对象：
- 原版：`C:\Users\a1807\Desktop\文字遊戲`（Godot 4，60fps 强制，视口 1920×1200）
- 重做版：`c:\Users\a1807\Documents\文字游戏 重做版`（Godot 4，tick = 3 物理帧，视口 1920×1080）

结论先说：**核心物件机制（拆/合/挤、融合、打字机、成句、解释器、事件、音效）大部分已对齐，但还不能称为"完全还原"**。共发现：
- **P0（会改变玩法结果）3 项**
- **P1（手感/机制差异）8 项**
- **P2（细节/兼容性）8 项**
- **原版外围系统未移植 10 类**
- **重做版新增机制 8 类**（其中"融合"原版并不存在）

> 判定标准：以"行为级完全还原"为口径。若某项是重做版有意的重新设计，报告里会标注"设计变更"，供你决定是否保留。

---

## 一、已对齐（有数值/代码证据）

| 机制 | 原版证据 | 重做版证据 | 说明 |
|---|---|---|---|
| 合字规则方向无关 | `Scripts/MainMap.gd:1013-1021` 双向 `has()` 匹配 | `component/script/base_map.gd:967-990` 正反组合查表 | 都支持 `$物件名`、单双引号、`#` 注释 |
| 合字结果落点 | `Scripts/Event.gd:1027-1079`，两源 `(-10,-10)` | `component/script/pack.gd:105-121`，落 next 原位、两源 `(-10,-10)` | 结果都落在 next 格 |
| 合字动画关键帧 | `Scenes/Animations/merge_front_event_animation.tscn:60-62` 等，黄闪 `Color(1,1,0,0.125/0.502)` | `component/script/pack.gd:29-40` `FFLASH_A=[0,0,0.125,0.502,0.502,0]` | 逐帧数值照抄，已对齐 |
| 拆字规则表 | `Scripts/MainMap.gd:961-990`，`'他': '人','也'`，`$` 复用 | `component/script/base_map.gd:706-763` | 支持 `$`、引号、注释 |
| 拆字落半字挤压 | `Scripts/Event.gd:1009-1025` 半字 `transport_add` | `component/script/unpack.gd:86-90` 先 `squeeze_shift` 再滑出 | 方向都由拆字方向决定 |
| 挤压尝试方向顺序 | `Scripts/BaseCharacter.gd:1043` `[下,上,右,左]` | `component/script/typewriter.gd:322-323` 同序 | 打字机落字挤压已对齐 |
| 打字机默认速度 | `Scripts/Typewriter.gd:178-182,206` 6 帧/字 | `component/script/typewriter.gd:29-30,455` 2 tick/字 = 6 帧 | 默认值一致 |
| `|` 停顿 | `Scripts/Typewriter.gd:204-206` 6 帧 | `typewriter.gd:30` 2 tick = 6 帧 | 一致 |
| 拆字输入锁 / 失败冷却 | `Scripts/Player.gd:617-622` 0.5s；`Scripts/Player.gd:657-660` 40 帧 | `me.gd:128` 10 tick=0.5s；`me.gd:144` 13 tick=39 帧 | 一致 |
| 推/拉音效与锁扣 | `Scripts/Player.gd:445-473,491-502` | `item.gd:835-908` | 锁扣/连接线/失败音已还原 |
| 成句 `＿` 空位 | `MainMap.gd:283-287` 空位以 `＿` 表示 | `base_map.gd:307-312` | 一致 |
| 成句动画确认后才激活 | `MainMap.gd:577-581` 等 `ui_accept` | `base_map.gd:420-433` 动画 `done` 后才允许确认 | 一致（含"提前按键无效"） |
| 繁简转换 | 原版 `Global` 繁→简逐字表 | `game_data.gd:86-139`，`datas/TSCharacters.txt` | 同表、同"渲染口转换"思路 |

---

## 二、P0 · 会改变玩法结果

### P0-1 成句只扫描"镜头内"，原版扫描整张地图

- 原版：`Scripts/MainMap.gd:277-319` 按 `bound` 全图拼字符表，与相机无关。
- 重做版：`component/script/base_map.gd:671-684` `get_screen_char_tabel()` 只收集 `camera_area` 内的格子；`_on_arrange_tick` 用它判定。
- 影响：地图大于一屏时，**屏幕外的成句永远不会成立**；依赖"离屏成句触发剧情/机关"的关卡直接失效。
- 建议：成句判定改用全地图字符表（相机范围只用于演出/性能裁剪）。

### P0-2 成句字符表按 `level` 排序，丢了图层权重

- 原版：`MainMap.gd:299` 用 `z_index` 比较，且 `layer` 会写入 `z_index`（`Scripts/Event.gd:518-524`：back=0 / mid=10 / front=20），所以**图层优先**。
- 重做版：`base_map.gd:673-675` 按 `a.level < b.level` 排序后覆盖写入。而 `Item.z_index = layer*2000 + level`（`item.gd:692,1532`）。排序键不含 `layer`，导致**后排高 level 会覆盖前排低 level 的字**。
- 影响：同一格前后层都有字时，成句读到错误字符。例如前排 `level=0`、后排 `level=5`，重做版取后排，原版取前排。
- 建议：排序键改为 `z_index`（或 `layer` 优先、`level` 次序）。

### P0-3 成句只能"同时一条"，原版可多条并行

- 原版：`MainMap.gd:533-551` 对每条规则独立判定 `sentence_rule_status[text]`，各自 `set_game_switch(switch,true/false)`，**可多条同时成立**。
- 重做版：`base_map.gd:343-351` 只要存在 `active` 状态就 `return`，阻断所有新成句；且只有 `active` 一条。
- 影响：需要"两句话同时成立"的谜题无法通过；一条句子未破坏会永久压制其他规则。
- 建议：状态改为每条规则独立，去掉全局阻断。

---

## 三、P1 · 手感 / 机制差异

### P1-1 每格移动总时长：重做版快约 26%

| | 原版 | 重做版 |
|---|---|---|
| 位移 | `pow(2, 1+4)/256 = 0.125` 格/帧 → **8 帧**（`BaseCharacter.gd:470-491`） | `move_ticknum=3` tick，动画 `3*0.05*0.95 = 0.1425s`（`item.gd:822,1168`） |
| 移动后冷却 | `(60-1*5)/13 ≈ 4.23` 帧（`BaseCharacter.gd:167-175`） | 无（`moveing` 到 3 tick 即解锁） |
| 每格合计 | **≈12.2 帧 ≈ 0.204s** | **3 tick = 9 帧 = 0.150s** |
| 快跑 | `+5` → 4 帧/格 ≈0.067s | `move_ticknum=1` → 3 帧/格 = 0.05s（`me.gd:70-73`） |

- 位移本身重做版略慢（0.1425 vs 0.1333），但**没有移动后停顿**，整体节奏明显更快。
- 建议：若要原版手感，每格总占时对齐 4 tick（12 帧），位移时长仍按 8 帧调。

### P1-2 拆字可用性被简化

- 原版：`Scripts/Event.gd:952-958` → `get_direction_been_squeezed_when_overlap()`（`BaseCharacter.gd:992-1026`），四邻都没空位时还会 `try_to_push_around` **推开周围字**再拆。
- 重做版：`item.gd:1853-1859` 只判断"四邻是否有空格"，**不会推开**。
- 但重做版拆字动画本身支持挤压：`unpack.gd:86-90` 会对目标格占用者 `squeeze_shift`。门槛与自己的动画能力不一致。
- 建议：`can_be_split()` 允许"目标方向可挤开"的情况。

### P1-3 推字可链式，原版只能推一格

- 原版：`Scripts/BaseCharacter.gd:267-276` `be_push` 只判断 `can_pass`，被挡住就失败，**不递归**。
- 重做版：`item.gd:952-997` `push()` 调 `t.move(d)`，被推物件自身又会 `push()` → **整条链一起动**。
- 影响：双字/多字堵路的谜题会比原版更容易解开。
- 建议：推击路径改为单格判定，或加"链长上限 1"的开关。

### P1-4 推 / 拉没有限制 `mid` 层

- 原版：`Scripts/Player.gd:304`、`496` 都要求 `e.layer == 1`（mid）。
- 重做版：`item.gd:835-868`（`pull`）、`952-997`（`push`）只检查 `can_push`，未判 `layer`。
- 影响：后排/前排 `can_push=true` 的字可以被推拉（原版不会）。
- 建议：目标需 `layer == mid`。

### P1-5 合字动画期间玩家未被锁定

- 原版：`Scripts/Player.gd:645` `lock_input_a_while(1.5)`，合字全程 1.5s 玩家不能动。
- 重做版：`start_pack` 锁的是**两个源物件** `moveing = tick+45`（`base_map.gd:1011-1012`）；玩家推击后只锁 3 tick（`item.gd:1140-1144`），**0.15s 后就能继续走**。
- 建议：合字开始时给玩家 `wait_to(30)`（1.5s）。

### P1-6 合字产物属性：新建默认 vs 继承 front

- 原版：`MainMap.gd:1039-1041` 用 `type()` 新建一个字，再显式 `can_push = true; can_split = true`；颜色/图层走新物件默认。
- 重做版：`pack.gd:151-159` 新字继承 `front` 的 `text_color / can_push / can_delete / can_split / layer / level`。
- 影响：合出来的字能否再推/拆、颜色、层级都与原版不同。
- 建议：产物按原版口径初始化（默认外观 + `can_push/can_split=true`）。

### P1-7 打字机 `type_speed` 语义相反

- 原版：`Typewriter.gd:178-182` 每帧减 `1*type_speed`，`wait_count=6` → **数值越大越快**（1=6帧，2=3帧，6=1帧）。
- 重做版：`typewriter.gd:471` `tick_count % typing_speed` → **数值越大越慢**（2=6帧，1=3帧）。
- 影响：老数据 `type_speed: 6`（原版滚字）在重做版会变成每字 18 帧。
- 建议：改为"每字 6/type_speed 帧"的映射，或明确这是新语义并统一改数据。

### P1-8 多行成句演出方式不同

- 原版：`MainMap.gd:498-508` 多行规则**逐行**各播一条横向成句动画（非末行 `level=0 / progress=-3`），末行才暂停等确认。
- 重做版：`base_map.gd:388-401` 把多行转置成**一条竖排动画**整体播放。
- 影响：多行成句的视觉演出完全不同。
- 建议：若要还原，按原版逐行播放。

---

## 四、P2 · 细节 / 兼容性

1. **成句默认 `level`**：原版 `MainMap.gd:411` 默认 `5`（complete 音），重做版 `base_map.gd:242` 默认 `0`（progress_1）。同一规则音效不同。
2. **成句规则字段能力**：原版 `memory`（`MainMap.gd:391-406`）可按偏移存"物件名"，重做版 `storedata` 只存"起点坐标 + 匹配文本"（`base_map.gd:114-117`）。少一种能力。
3. **通配符字符**：原版 `＊`（全角，`MainMap.gd:346-348`），重做版 `*`（半角，`base_map.gd:313`）。老规则文本直接不认。
4. **`has_hint` / hint-done 边框**：原版 `Scripts/EffectLayer.gd:13-33` 白/黄描边；重做版 `effect_layer.gd` 只是 SubViewport 贴图，**无此效果**。
5. **`progress` 字段**：原版多行动画进度参数，重做版无对应字段。
6. **`is_high_priority` 排序**：原版 `MainMap.gd:195-215` 在 `z_index` 上 `+1000`；重做版 `base_map.gd:611-641` 只按 `z_index`，无高优先概念。
7. **斩字停机时长**：原版 `Player.gd:437` `cooldown_count=90`（1.5s）；重做版 `base_map.gd:686-698` `pause_player` 1.0s。
8. **`z_index` 层权重撞车**：`item.gd:1531-1532` 把 `level` 夹到 `0..2000`，而层权重也是 2000 → 后排 `level=2000` 与中排 `level=0` 同 `z_index`。建议层权重改 10000 或 `level` 上限降到 1999。

其他小项：
- 打字机语法是重设计：原版 `[物件名]` / `[名{参数}]` / `Ｍ`（移动玩家）见 `Typewriter.gd:233-341`，重做版是 `{物件名}` / `{字典}`，**没有 `Ｍ`、没有 `[名{参数}]` 复制**（`typewriter.gd:144-191`）。
- 原版 `is_h`（竖排）与 `fixed`（TopLayer 打字）重做版未实现（`typewriter.gd:443` 注释"参数预留"）。
- 成句判定频率：原版在"移动/打字/删除结束"时 `check_rule()`（`BaseCharacter.gd:499-500` 等）；重做版每 tick 扫（`base_map.gd:162,335`）。功能可接受，性能与触发时机略不同。

---

## 五、原版有、重做版缺（面向"完整还原"）

| 系统 | 原版入口 | 重做版状态 |
|---|---|---|
| 玩家并入字（走到字里变成字） | `Scripts/PlayerPerson.gd:16-197`（`merge_list` / `is_in_word` / `merge_event`） | 未实现。重做版 `_try_pack_next` 明确跳过 `player`（`item.gd:1037`），`me.gd` 无合字逻辑 |
| 跟随者队列（ch7） | `PlayerPerson.gd:205-324` | 未实现 |
| 地图切换 / 跨图传送 | `command_map_transport`（`Interpreter.gd:447`）、`transport_event`（465） | 无指令；只有同图 `tp/goto` |
| 镜头指令（跟随/平移/震屏/常量震动） | `Interpreter.gd:595,879-885,1188,1317` | 无；只有固定 `Camera2D`（`base_map.gd:11`） |
| 环境音 env | `Interpreter.gd:572-593` | 无 |
| 存档 / 读档 | `Interpreter.gd:657-673`、`MainMap.gd:651-670` | 无 |
| 成就 / 章节 / 死亡演出 / 结局 / 回标题 | `Interpreter.gd:888-1036` | 无 |
| 截图 / 打开 URL / 平台 / 繁简查询 | `Interpreter.gd:618-637,1031-1046,1718-1726` | 无 |
| `highlight` 高亮 | `Interpreter.gd:908-919`、`MainMap.gd:607-621` | 无指令（只有成句动画自带的小灯） |
| 物件克隆 / 信号等待 / 条件等待 | `Interpreter.gd:1192,1268,1277` | 无 `clone_event / wait_signal / wait_condition` |
| 编辑器类指令（`editor_*`） | `Interpreter.gd:1446-1730` | 无（通常可不计入运行时内核） |

> 说明：上表前两项属于"文字游戏"本体玩法，若最终目标是完整复刻，优先级应高于 P2；其余多为一章/一图之外的系统层能力。

---

## 六、重做版新增（原版不存在）

1. **融合 `fusion`**：原版全工程搜不到 `融合|fusion`。最接近的是 `PlayerPerson` 的"玩家并入字"；重做版把它改造成"字叠字 + 私有 `fusion_table`"（`item.gd:733-818`、`base_map.gd:1021-1079`），并复用了合字动画的黄闪/金边。→ **新增机制**，不能作为"还原度"计入。
2. 新 DSL：`if_then/else/end/while/for`、表达式解析（`command_interpreter.gd:157-660`）。
3. `on_*` 事件注册表（`item.gd:220-252`）。
4. 5ms 时间片 + `call/execute/schedule` 调度（`command_interpreter.gd:57-155`）。
5. `create_item` 字典式声明（`command_interpreter.gd:1990-2084`）。
6. `tween` 队列 DSL（`command_interpreter.gd:2085-2293`）。
7. 标签系统 `add_tag/remove_tag/has_tag/get_tags`。
8. 繁简转换运行时层（`game_data.gd:86-139`）。
9. `squeeze_shift` 独立挤压指令（原版只有内部 `been_squeezed_when_overlap`）。

---

## 七、修复顺序建议

1. **P0-1 成句扫描范围**（`base_map.gd:671-684`）——一改就恢复一批关卡。
2. **P0-2 字符表排序键**（`base_map.gd:673-675`）→ 改 `z_index`。
3. **P0-3 成句串行**（`base_map.gd:343-351`）→ 去全局阻断。
4. **P1-5 合字锁玩家**（`base_map.gd:997-1019`）→ 打开 1.5s。
5. **P1-6 合字产物属性**（`pack.gd:151-159`）→ 按原版初始化。
6. **P1-1 移动节奏**（`item.gd:822` / `me.gd:70-73`）→ 每格约 4 tick。
7. **P1-3 推字链**（`item.gd:952-997`）→ 单格。
8. **P1-4 推拉层限制**、**P1-2 拆字可用性**、**P1-7 type_speed**、**P1-8 多行演出**。
9. 明确"玩家并入字 / 跟随者"是否在本项目范围内；不然后续 P2 与外围系统按需补。

---

## 八、验证清单（改完后逐条手测）

1. **离屏成句**：地图 40×30，规则文本只出现在镜头外 → 原版应成立，重做版应同样成立。
2. **跨层同格**：前排 `level=0` 的字与后排 `level=5` 的字重叠，成句取前排字。
3. **双成句并行**：两条规则同时成立 → 两条都触发（或按设计明确只允许一条）。
4. **移动计时**：按住方向键走 10 格，录屏数帧，应约 122 帧（原版口径）。
5. **被包围拆字**：目标四邻都有可推字 → 原版可推开后拆，重做版应可拆。
6. **推字链**：两个可推字前后相邻，玩家推第一个 → 原版只动第一个，重做版应只动第一个。
7. **合字期间输入**：合字动画 1.0s 内按方向键，玩家不应移动。
8. **合字产物**：合出的字应可推、可拆（`can_push/can_split=true`）。
9. **type_speed**：分别用 1 / 2 / 6，逐字间隔应为 6 / 3 / 1 帧（原版口径）。
10. **多行成句**：两行规则，应逐行横向演出，末行确认后才激活。

---

## 九、范围声明

本报告只比较**运行时内核**（脚本与动画/音效资源）。以下未纳入逐帧核对：
- 原版地图 JSON（`Datas/*.json`）与具体关卡内容；
- 原版 UI 场景的精确布局（Esc 菜单、标题界面）；
- 原版 `.tscn` 内嵌 AnimationPlayer 的逐通道曲线（合字/融合已抽查关键值，其余按"素材复用"判定）。

如需继续，我建议下一步先做 P0 三项的最小改动并跑第 1~3 条验证。
