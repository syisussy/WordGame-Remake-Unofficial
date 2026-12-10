extends Node

## 游戏化启动场景（对照《正式游戏化文档》启动流程）：
## 读 文档/Word Game Redo/run_level.json → 得到地图包路径（文件夹或 .zip）→
## load_pack 解析+注册外置资源 → 进入口图（元数据.main / main_map）建图。
## 启动绝不读 save_data.json 续档——是否读档由地图作者的开始菜单脚本
## 显式调用 load 决定（回退点流程）。地图包路径由外部启动器进程写入。

func _ready() -> void:
	var pack_path := MapLoader.read_run_level()
	if pack_path == '':
		printerr('Boot: 未找到或未设置 %s，进入兜底图' % MapLoader.run_level_path())
		MapLoader.pending_level_id = ''
	else:
		if MapLoader.load_pack(pack_path):
			# 启动只认入口图：main_map（run_level 直进选项）> 元数据.main。
			# 存档回退由脚本的 load 指令负责，不在这里劫持开局
			MapLoader.pending_level_id = MapLoader.entry_level_id()
			if MapLoader.main_map != '':
				print('Boot: main_map 选项生效，直接进入 "%s"' % MapLoader.main_map)
			else:
				print('Boot: 进入入口图 "%s"（存档由开始菜单脚本自行决定是否 load）'
						% MapLoader.pending_level_id)
			if MapLoader.debug_mode:
				print('Boot: debug 模式开启——本次运行的所有保存只进内存，退出即清')
		else:
			# 包加载失败：进兜底图，别卡死在黑屏
			printerr('Boot: 地图包加载失败 "%s"，进入兜底图' % pack_path)
			MapLoader.pending_level_id = ''
	get_tree().change_scene_to_file.call_deferred('res://main/game.tscn')
