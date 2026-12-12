class_name ExternalResources
extends RefCounted
## 地图包外置资源扫描与导入。积木保存相对「外置资源」的真实路径，
## 与内核 play_user_* 的通用路径解析一致，不依赖音效 id 或动画登记名。

const AUDIO_EXTENSIONS: Array[String] = ['wav', 'ogg', 'mp3']
const IMAGE_EXTENSIONS: Array[String] = ['png', 'jpg', 'jpeg', 'webp']
const KINDS: Array[String] = ['se', 'bgm', 'animations', 'shaders']
const SHADER_EXTENSIONS: Array[String] = ['gdshader']

static func scan(pack_path: String) -> Dictionary:
	var out: Dictionary = {'se': [], 'bgm': [], 'animations': [], 'shaders': []}
	if pack_path.is_empty() or not DirAccess.dir_exists_absolute(pack_path):
		return out
	_scan_file_dir(kind_root(pack_path, 'se'), '', 'sounds/se', AUDIO_EXTENSIONS, out['se'])
	_scan_file_dir(kind_root(pack_path, 'bgm'), '', 'sounds/bgm', AUDIO_EXTENSIONS, out['bgm'])
	_scan_file_dir(kind_root(pack_path, 'shaders'), '', 'shaders', SHADER_EXTENSIONS, out['shaders'])
	_scan_animation_dir(kind_root(pack_path, 'animations'), '', out['animations'])
	# 序列帧目录作为整体展示，不再把每一帧重复列成独立图片；自定义路径仍可引用单帧。
	var sequence_dirs := {}
	for entry in out['animations']:
		if str(entry.get('kind', '')) == 'sequence':
			sequence_dirs[str(entry.get('name', ''))] = true
	out['animations'] = (out['animations'] as Array).filter(func(entry):
		return str(entry.get('kind', '')) != 'image' or not sequence_dirs.has(str(entry.get('name', '')).get_base_dir())
	)
	for kind in KINDS:
		(out[kind] as Array).sort_custom(func(a, b):
			var left := str(a.get('name', ''))
			var right := str(b.get('name', ''))
			if left == right:
				return str(a.get('kind', '')) < str(b.get('kind', ''))
			return left.naturalnocasecmp_to(right) < 0
		)
	return out

static func kind_root(pack_path: String, kind: String) -> String:
	var root := pack_path.path_join('外置资源')
	match kind:
		'se': return root.path_join('sounds/se')
		'bgm': return root.path_join('sounds/bgm')
		'animations': return root.path_join('animations')
		'shaders': return root.path_join('shaders')
	return ''

static func _scan_file_dir(root: String, relative: String, prefix: String,
		extensions: Array[String], out: Array) -> void:
	var current := root if relative.is_empty() else root.path_join(relative)
	var dir := DirAccess.open(current)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while not name.is_empty():
		if name != '.' and name != '..' and not name.begins_with('.'):
			var child := name if relative.is_empty() else relative + '/' + name
			var absolute := current.path_join(name)
			if dir.current_is_dir():
				_scan_file_dir(root, child, prefix, extensions, out)
			elif name.get_extension().to_lower() in extensions:
				out.append({
					'name': child, 'path': prefix + '/' + child,
					'absolute_path': absolute.replace('\\', '/'), 'kind': 'file',
				})
		name = dir.get_next()
	dir.list_dir_end()

static func _scan_animation_dir(root: String, relative: String, out: Array) -> void:
	var current := root if relative.is_empty() else root.path_join(relative)
	var dir := DirAccess.open(current)
	if dir == null:
		return
	var directories: Array[String] = []
	var direct_frames := 0
	dir.list_dir_begin()
	var name := dir.get_next()
	while not name.is_empty():
		if name != '.' and name != '..' and not name.begins_with('.'):
			var child := name if relative.is_empty() else relative + '/' + name
			var absolute := current.path_join(name)
			if dir.current_is_dir():
				directories.append(child)
			elif name.get_extension().to_lower() in IMAGE_EXTENSIONS:
				direct_frames += 1
				out.append({
					'name': child, 'path': 'animations/' + child,
					'absolute_path': absolute.replace('\\', '/'), 'kind': 'image', 'frames': 1,
				})
		name = dir.get_next()
	dir.list_dir_end()
	# 内核播放目录时只读取直接子图片；没有直接帧图的父目录不作为可播放序列展示。
	if not relative.is_empty() and direct_frames > 0:
		out.append({
			'name': relative, 'path': 'animations/' + relative,
			'absolute_path': current.replace('\\', '/'), 'kind': 'sequence', 'frames': direct_frames,
		})
	for child in directories:
		_scan_animation_dir(root, child, out)

static func import_files(pack_path: String, kind: String, sources: PackedStringArray) -> Dictionary:
	var imported: Array[String] = []
	var errors: Array[String] = []
	var root := kind_root(pack_path, kind)
	if root.is_empty() or kind not in KINDS:
		return {'ok': false, 'imported': imported, 'errors': ['未知资源类型']}
	var made := _ensure_dir(root)
	if made != OK:
		return {'ok': false, 'imported': imported, 'errors': ['无法创建资源目录：' + error_string(made)]}
	var extensions: Array[String]
	match kind:
		'shaders': extensions = SHADER_EXTENSIONS
		'animations': extensions = IMAGE_EXTENSIONS
		_: extensions = AUDIO_EXTENSIONS
	for source in sources:
		if not FileAccess.file_exists(source):
			errors.append(source.get_file() + '：文件不存在')
			continue
		if source.get_extension().to_lower() not in extensions:
			errors.append(source.get_file() + '：格式不受支持')
			continue
		var destination := _unique_file_path(root.path_join(source.get_file()))
		var err := DirAccess.copy_absolute(source, destination)
		if err == OK:
			imported.append(destination.replace('\\', '/'))
		else:
			errors.append(source.get_file() + '：' + error_string(err))
	return {'ok': errors.is_empty(), 'imported': imported, 'errors': errors}

static func import_animation_folder(pack_path: String, source_dir: String) -> Dictionary:
	var imported: Array[String] = []
	var errors: Array[String] = []
	var source := DirAccess.open(source_dir)
	if source == null:
		return {'ok': false, 'imported': imported, 'errors': ['无法打开序列帧文件夹']}
	var frames: Array[String] = []
	source.list_dir_begin()
	var name := source.get_next()
	while not name.is_empty():
		if not source.current_is_dir() and name.get_extension().to_lower() in IMAGE_EXTENSIONS:
			frames.append(name)
		name = source.get_next()
	source.list_dir_end()
	frames.sort()
	if frames.is_empty():
		return {'ok': false, 'imported': imported, 'errors': ['所选文件夹的直接子级没有 png / jpg / jpeg / webp 帧图']}
	var root := kind_root(pack_path, 'animations')
	var made := _ensure_dir(root)
	if made != OK:
		return {'ok': false, 'imported': imported, 'errors': ['无法创建动画目录：' + error_string(made)]}
	var destination := _unique_dir_path(root.path_join(source_dir.get_file()))
	made = _ensure_dir(destination)
	if made != OK:
		return {'ok': false, 'imported': imported, 'errors': ['无法创建序列帧目录：' + error_string(made)]}
	for frame in frames:
		var target := destination.path_join(frame)
		var err := DirAccess.copy_absolute(source_dir.path_join(frame), target)
		if err == OK:
			imported.append(target.replace('\\', '/'))
		else:
			errors.append(frame + '：' + error_string(err))
	return {'ok': errors.is_empty(), 'imported': imported, 'errors': errors}

static func delete_entry(pack_path: String, kind: String, entry: Dictionary) -> Dictionary:
	var root := kind_root(pack_path, kind).replace('\\', '/').trim_suffix('/')
	var target := str(entry.get('absolute_path', '')).replace('\\', '/')
	if root.is_empty() or not target.begins_with(root + '/'):
		return {'ok': false, 'error': '目标不在当前资源目录内，未删除'}
	var err := OK
	if str(entry.get('kind', '')) == 'sequence':
		err = _remove_tree(target)
	elif FileAccess.file_exists(target):
		err = DirAccess.remove_absolute(target)
	else:
		return {'ok': false, 'error': '资源已经不存在'}
	return {'ok': err == OK, 'error': '' if err == OK else error_string(err)}

static func _ensure_dir(path: String) -> Error:
	if DirAccess.dir_exists_absolute(path):
		return OK
	return DirAccess.make_dir_recursive_absolute(path)

static func _unique_file_path(path: String) -> String:
	if not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path):
		return path
	var directory := path.get_base_dir()
	var base := path.get_file().get_basename()
	var extension := path.get_extension()
	var index := 2
	while true:
		var filename := '%s_%d%s' % [base, index, '' if extension.is_empty() else '.' + extension]
		var candidate := directory.path_join(filename)
		if not FileAccess.file_exists(candidate) and not DirAccess.dir_exists_absolute(candidate):
			return candidate
		index += 1
	return path

static func _unique_dir_path(path: String) -> String:
	if not DirAccess.dir_exists_absolute(path) and not FileAccess.file_exists(path):
		return path
	var index := 2
	while true:
		var candidate := '%s_%d' % [path, index]
		if not DirAccess.dir_exists_absolute(candidate) and not FileAccess.file_exists(candidate):
			return candidate
		index += 1
	return path

static func _remove_tree(path: String) -> Error:
	var dir := DirAccess.open(path)
	if dir == null:
		return ERR_CANT_OPEN
	var result := OK
	dir.list_dir_begin()
	var name := dir.get_next()
	while not name.is_empty():
		if name != '.' and name != '..':
			var child := path.path_join(name)
			if dir.current_is_dir():
				result = _remove_tree(child)
			else:
				result = DirAccess.remove_absolute(child)
			if result != OK:
				dir.list_dir_end()
				return result
		name = dir.get_next()
	dir.list_dir_end()
	return DirAccess.remove_absolute(path)
