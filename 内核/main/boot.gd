extends Node

## 游戏化启动场景（对照《正式游戏化文档》启动流程）：
## 读 文档/Word Game Redo/run_level.json → 得到地图包路径（文件夹或 .zip）→
## load_pack 解析+注册外置资源 → 用 元数据.main（或存档）确定初始关卡 →
## 切 game 场景建图。地图包路径由外部启动器进程写入（启动器暂不做）。

func _ready() -> void:
	var pack_path := MapLoader.read_run_level()
	if pack_path == '':
		printerr('Boot: 未找到或未设置 %s，进入兜底图' % MapLoader.run_level_path())
		MapLoader.pending_level_id = ''
	else:
		if MapLoader.load_pack(pack_path):
			# 初始关卡：run_level.main_map（测试直进）> data.json 的 level_id
			# （有存档续玩）> 元数据.main。debug 模式跳过 data.json——
			# 地图创作者每次启动都从入口图开新局，不被上一局的退出快照劫走
			if MapLoader.main_map != '':
				MapLoader.pending_level_id = MapLoader.main_map
				print('Boot: main_map 选项生效，直接进入 "%s"' % MapLoader.main_map)
			elif MapLoader.debug_mode:
				MapLoader.pending_level_id = str(MapLoader.metadata.get('main', 'home_0'))
				print('Boot: debug 模式忽略 data.json 续档，进入入口图 "%s"' % MapLoader.pending_level_id)
			else:
				var data = MapLoader.read_json(MapLoader.data_json_path())
				if data is Dictionary and data.has('level_id'):
					MapLoader.pending_level_id = str(data['level_id'])
				else:
					MapLoader.pending_level_id = str(MapLoader.metadata.get('main', 'home_0'))
			if MapLoader.debug_mode:
				print('Boot: debug 模式开启——本次运行的所有保存只进内存，退出即清')
		else:
			# 包加载失败：进兜底图，别卡死在黑屏
			printerr('Boot: 地图包加载失败 "%s"，进入兜底图' % pack_path)
			MapLoader.pending_level_id = ''
	get_tree().change_scene_to_file.call_deferred('res://main/game.tscn')
