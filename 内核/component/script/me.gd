extends Item

var key_sticky_duration: int = 0

func _input(event) -> void:
	if event.is_action_pressed('确认|交互'):
		if GameData.base_map.wait:
			GameData.base_map.confirm_arrange()

var t = false
var t2 = true
var t3 = false
var t4 = false

func _tick(count:int) -> void:
	super(count)
	if name != 'player':
		name = 'player'
	if wait_timer >= GameData._tick_:
		return
	if wait or GameData.base_map.pause_player:
		return
	if system.single_process_item:
		return
	var up = Input.is_action_pressed("上")
	var down = Input.is_action_pressed("下")
	var left = Input.is_action_pressed("左")
	var right = Input.is_action_pressed("右")
	var shift = Input.is_action_pressed("快跑")
	var interaction = Input.is_action_pressed('确认|交互')
	var del = Input.is_action_pressed('删字')
	var pullb = Input.is_action_pressed('拉拽')
	var bol1 = false
	var bol2 = false
	if up != down:
		if key_sticky_duration > 1:
			if up:
				move(GameData.direction.up)
			if down:
				move(GameData.direction.down)
		else:
			if up:
				show_direction(GameData.direction.up)
				face = GameData.direction.up
				key_sticky_duration += 1
			if down:
				show_direction(GameData.direction.down)
				face = GameData.direction.down
				key_sticky_duration += 1
	else:
		bol1 = true
	if left != right:
		if key_sticky_duration > 1:
			if left:
				if up == down:
					move(GameData.direction.left)
			if right:
				if up == down:
					move(GameData.direction.right)
		else:
			if left:
				show_direction(GameData.direction.left)
				face = GameData.direction.left
				key_sticky_duration += 1
			if right:
				show_direction(GameData.direction.right)
				face = GameData.direction.right
				key_sticky_duration += 1
	else:
		bol2 = true
	if bol1 and bol2:
		key_sticky_duration = 0
	if shift:
		move_ticknum = 1
	else:
		move_ticknum = 3
	if interaction:
		if not t:
			if moveing < GameData._tick_:
				var tar = GameData.base_map.get_neighbor_item(self, face)
				if tar and tar != self and not GameData.interpreter.include_schedule(tar):
					tar.execute("on_check")
		t = true
	else:
		t = false
	if del:
		if moveing < GameData._tick_:
			var tar = GameData.base_map.get_neighbor_item(self, face)
			if tar:
				if tar.can_delete:
					GameData.base_map.sword_cut_item(tar)
				else:
					Sound.play_random("sword/fail/")
					var cut = GameData.animation_object['cut'].instantiate()
					cut.play(&'nop')
					cut.position = GameData.base_map.get_direction_vec2i(face)*block_w+Vector2i(30, 30)
					add_child(cut)
					var tween = create_tween()
					tween.tween_callback(cut.queue_free).set_delay(0.8)
					wait_to(12)
	if pullb:
		if pull_s == null:
			var pull_e = pull(face)
			if not pull_e and t2 and allow_push_ability:
				Sound.play("dulr/pull/lock/pull_grab_fail")
				t2 = false
	else:
		unpull()
		t2 = true
	var unpack = Input.is_action_pressed('拆字')
	if unpack and not t3 and allow_split_ability and moveing < GameData._tick_:
		split_front_event()
	t3 = unpack
	# 读档快捷键（Ctrl+Z，输入映射"读档"，专为玩家准备）：按下直接调解释器的
	# load（漩涡转场+原地重建），不经过物件事件段。与拆字同款 pressed+边沿检测——
	# tick 间隔期间按键用 is_action_just_pressed 会漏帧。
	# off_load 指令可整体禁止（只拦玩家快捷键，脚本 load / death 继续 不受影响）
	var loadb = Input.is_action_pressed('读档')
	if loadb and not t4 and MapLoader.player_load_enabled:
		GameData.interpreter.command_load()
	t4 = loadb


## 拆面前物件（原版 split_front_event）：on_split 自定义事件优先（脚本完全
## 接管，规则表失效），其次规则表拆字，都不行播失败
func split_front_event() -> void:
	var tar = GameData.base_map.get_neighbor_item(self, face)
	if tar == null:
		return
	if tar.commands_data['on_split_pos'] >= 0 and not GameData.interpreter.include_schedule(tar):
		tar.execute('on_split')
		return
	if GameData.base_map.can_event_split(tar) and tar.can_split and tar.can_be_split(face):
		# 玩家成功拆字：广播 on_unpack（拆分目标去向由 unpack.gd 决定：无名释放/有名保留 -10,-10，均不回调它）
		for node: Item in GameData.interpreter.on_unpack_item_list.duplicate():
			if is_instance_valid(node) and node != tar:
				node.execute('on_unpack')
		tar.been_split(face, GameData.base_map.get_split_data(tar))
		wait_to(10)   # 原版锁输入 0.5s
		return
	split_fail()

## 拆字失败（原版 split_fail_animation）：音效复用拉拽失败音（原版同音），
## 失败特效场景 unpack_fail 待补（has() 守卫），冷却对齐原版 40 帧
func split_fail() -> void:
	Sound.play("SE_S_19.3_pull_fail")
	if GameData.animation_object.has('unpack_fail'):
		var fx = GameData.animation_object['unpack_fail'].instantiate()
		fx.position = GameData.base_map.get_direction_vec2i(face) * block_w + Vector2i(30, 30)
		add_child(fx)
		if fx.has_method('play'):
			fx.play(&'fail')
		var tween = create_tween()
		tween.tween_callback(fx.queue_free).set_delay(0.8)
	wait_to(13)   # 原版 cooldown 40 帧 ≈ 13 tick


var wait_timer: int = -1

func wait_to(tick: int):
	if tick < 0:
		wait_timer = -1
		return
	wait_timer = GameData._tick_ + tick


func _moveing(d:GameData.direction) -> void:
	super(d)
	if moveing >= GameData._tick_:
		# 遍历 on_player_move 注册表而非全图物件（compile 时登记，_exit_tree 清理），
		# 激活时忽略玩家自身
		for node: Item in GameData.interpreter.on_player_move_item_list:
			if node != self:
				node.execute("on_player_move")
