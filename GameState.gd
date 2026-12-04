extends Node
## Полное глобальное состояние PC Builder Simulator.

signal state_changed

var settings := {
	"fps": 60,
	"show_fps": true,
	"res_scale": 1.0,
	"volume": 1.0,
	"sensitivity": 2.0
}

var room_config := {
	"name": "New Scene",
	"size": "Средняя", # Маленькая, Средняя, Большая двухэтажная
	"gravity": true,
	"hardcore": false
}

var money: float = 1000.0
var btc: float = 0.0
var day: int = 1
var btc_rate: float = 42000.0
var room_temp: int = 22
var lights_on: bool = true

var inventory: Array = []
var boxes: Array = []

var pc := {
	"has_case": false,
	"case_name": "",
	"max_gpu": 340,
	"cpu": null,
	"mobo": null,
	"ram": null,
	"gpu": null,
	"psu": null,
	"storage": null,
	"cooler": null,
	"has_paste": false,
	"has_glass": false,
	"connected_to_monitor": false,
	"monitor_name": "22\" 1920x1080",
	"monitor_w": 0.85,
	"powered_on": false,
	"bios_done": false,
	"logged_in": false,
	"username": "Admin",
	"password": "Admin",
	"cpu_boost": 0,
	"rgb_color": Color(1.0, 0.55, 0.0),
	"notes": "Список покупок: термопаста, RTX 3060"
}

const CATALOG := {
	"Процессор": [
		{"id": "c1", "name": "Celeron G3920", "price": 60, "cur": "USD", "socket": "LGA1151", "tdp": 51, "score": 15},
		{"id": "c2", "name": "i3-8300", "price": 140, "cur": "USD", "socket": "LGA1151", "tdp": 62, "score": 35},
		{"id": "c3", "name": "i5-8400", "price": 250, "cur": "USD", "socket": "LGA1151", "tdp": 65, "score": 50},
		{"id": "c4", "name": "i5-12400F", "price": 300, "cur": "USD", "socket": "LGA1700", "tdp": 65, "score": 68},
		{"id": "c5", "name": "i7-12700K", "price": 450, "cur": "USD", "socket": "LGA1700", "tdp": 125, "score": 85},
		{"id": "c6", "name": "i9-13900K", "price": 1000, "cur": "USD", "socket": "LGA1700", "tdp": 125, "score": 100},
		{"id": "c7", "name": "Ryzen 5 5600X", "price": 280, "cur": "USD", "socket": "AM4", "tdp": 65, "score": 70},
		{"id": "c8", "name": "Ryzen 7 5800X", "price": 400, "cur": "USD", "socket": "AM4", "tdp": 105, "score": 82},
		{"id": "c9", "name": "Ryzen 9 7950X", "price": 900, "cur": "USD", "socket": "AM5", "tdp": 170, "score": 105},
		{"id": "c10", "name": "Threadripper 3970X", "price": 5, "cur": "BTC", "socket": "sTRX4", "tdp": 280, "score": 140}
	],
	"Материнская плата": [
		{"id": "m1", "name": "H310 (LGA1151)", "price": 80, "cur": "USD", "socket": "LGA1151", "ram_type": "DDR4"},
		{"id": "m2", "name": "B450 (AM4)", "price": 120, "cur": "USD", "socket": "AM4", "ram_type": "DDR4"},
		{"id": "m3", "name": "B550 (AM4)", "price": 180, "cur": "USD", "socket": "AM4", "ram_type": "DDR4"},
		{"id": "m4", "name": "Z390 (LGA1151)", "price": 200, "cur": "USD", "socket": "LGA1151", "ram_type": "DDR4"},
		{"id": "m5", "name": "Z690 (LGA1700)", "price": 350, "cur": "USD", "socket": "LGA1700", "ram_type": "DDR5"},
		{"id": "m6", "name": "X670E (AM5)", "price": 500, "cur": "USD", "socket": "AM5", "ram_type": "DDR5"},
		{"id": "m7", "name": "TRX40 (sTRX4)", "price": 3, "cur": "BTC", "socket": "sTRX4", "ram_type": "DDR4"}
	],
	"Оперативная память": [
		{"id": "r1", "name": "4GB DDR4 2400MHz", "price": 30, "cur": "USD", "ram_type": "DDR4", "tdp": 4},
		{"id": "r2", "name": "8GB DDR4 2666MHz", "price": 50, "cur": "USD", "ram_type": "DDR4", "tdp": 5},
		{"id": "r3", "name": "16GB DDR4 3200MHz", "price": 80, "cur": "USD", "ram_type": "DDR4", "tdp": 6},
		{"id": "r4", "name": "16GB DDR5 4800MHz", "price": 120, "cur": "USD", "ram_type": "DDR5", "tdp": 7},
		{"id": "r5", "name": "32GB DDR5 5600MHz", "price": 200, "cur": "USD", "ram_type": "DDR5", "tdp": 9},
		{"id": "r6", "name": "64GB DDR5 6000MHz", "price": 400, "cur": "USD", "ram_type": "DDR5", "tdp": 12},
		{"id": "r7", "name": "128GB DDR5 6400MHz", "price": 2, "cur": "BTC", "ram_type": "DDR5", "tdp": 16}
	],
	"Видеокарта": [
		{"id": "g1", "name": "GT 710", "price": 50, "cur": "USD", "tdp": 19, "hash": 0.0002, "len": 145},
		{"id": "g2", "name": "GTX 1050 Ti", "price": 150, "cur": "USD", "tdp": 75, "hash": 0.0007, "len": 190},
		{"id": "g3", "name": "GTX 1660 Super", "price": 220, "cur": "USD", "tdp": 125, "hash": 0.0011, "len": 220},
		{"id": "g4", "name": "RTX 3060", "price": 400, "cur": "USD", "tdp": 170, "hash": 0.0022, "len": 242},
		{"id": "g5", "name": "RTX 4070", "price": 600, "cur": "USD", "tdp": 200, "hash": 0.0038, "len": 260},
		{"id": "g6", "name": "RTX 4090", "price": 1200, "cur": "USD", "tdp": 450, "hash": 0.0070, "len": 336},
		{"id": "g7", "name": "RX 7900 XTX", "price": 800, "cur": "USD", "tdp": 355, "hash": 0.0048, "len": 287},
		{"id": "g8", "name": "RTX 6000 Ada", "price": 5, "cur": "BTC", "tdp": 300, "hash": 0.0140, "len": 267}
	],
	"Блок питания": [
		{"id": "p1", "name": "300W", "price": 40, "cur": "USD", "watts": 300},
		{"id": "p2", "name": "500W", "price": 60, "cur": "USD", "watts": 500},
		{"id": "p3", "name": "650W 80+ Bronze", "price": 80, "cur": "USD", "watts": 650},
		{"id": "p4", "name": "750W 80+ Gold", "price": 120, "cur": "USD", "watts": 750},
		{"id": "p5", "name": "1000W 80+ Platinum", "price": 200, "cur": "USD", "watts": 1000},
		{"id": "p6", "name": "1600W 80+ Titanium", "price": 2, "cur": "BTC", "watts": 1600}
	],
	"Накопитель": [
		{"id": "s1", "name": "HDD 500GB", "price": 40, "cur": "USD", "tdp": 6},
		{"id": "s2", "name": "SATA SSD 256GB", "price": 50, "cur": "USD", "tdp": 3},
		{"id": "s3", "name": "NVMe SSD 1TB", "price": 130, "cur": "USD", "tdp": 5},
		{"id": "s4", "name": "NVMe SSD 4TB", "price": 400, "cur": "USD", "tdp": 7}
	],
	"Кулер": [
		{"id": "cl1", "name": "Стоковый кулер", "price": 0, "cur": "USD", "cooling": 15, "tdp": 3},
		{"id": "cl2", "name": "Башенный кулер RGB", "price": 50, "cur": "USD", "cooling": 35, "tdp": 5},
		{"id": "cl3", "name": "СЖО 240mm RGB", "price": 150, "cur": "USD", "cooling": 55, "tdp": 10},
		{"id": "cl4", "name": "СЖО 360mm RGB", "price": 220, "cur": "USD", "cooling": 70, "tdp": 12},
		{"id": "cl5", "name": "Кастомная СЖО", "price": 3, "cur": "BTC", "cooling": 95, "tdp": 18}
	],
	"Корпус": [
		{"id": "cs1", "name": "ATX бюджетный", "price": 60, "cur": "USD", "max_gpu": 270},
		{"id": "cs2", "name": "ATX с закалённым стеклом", "price": 150, "cur": "USD", "max_gpu": 340},
		{"id": "cs3", "name": "Mini-ITX", "price": 120, "cur": "USD", "max_gpu": 200},
		{"id": "cs4", "name": "Премиум корпус Lian Li", "price": 2, "cur": "BTC", "max_gpu": 420}
	],
	"Мониторы": [
		{"id": "mn1", "name": "22\" 1920x1080 60Hz", "price": 150, "cur": "USD", "w": 0.85},
		{"id": "mn2", "name": "27\" 2560x1440 165Hz", "price": 350, "cur": "USD", "w": 1.05},
		{"id": "mn3", "name": "49\" Super Ultrawide", "price": 3, "cur": "BTC", "w": 1.6}
	],
	"Дополнительно": [
		{"id": "ex1", "name": "Термопаста", "price": 5, "cur": "USD"},
		{"id": "ex2", "name": "Вентилятор 120mm RGB", "price": 20, "cur": "USD"},
		{"id": "ex3", "name": "Боковое стекло корпуса", "price": 45, "cur": "USD"}
	]
}

const CLIENT_ORDERS := [
	{"id": "o1", "title": "Офисный ПК", "req": "Любой рабочий ПК (CPU+Mobo+RAM+PSU+SSD)", "reward": 450, "min_score": 10, "need_gpu": false},
	{"id": "o2", "title": "Игровой ПК", "req": "CPU 60+ баллов и дискретная Видеокарта", "reward": 950, "min_score": 60, "need_gpu": true},
	{"id": "o3", "title": "Станция для 4K", "req": "CPU 85+ баллов и дискретная Видеокарта", "reward": 1650, "min_score": 85, "need_gpu": true}
]

func reset_new_game() -> void:
	money = 1000.0
	btc = 0.0
	day = 1
	btc_rate = 42000.0
	room_temp = 22
	lights_on = true
	inventory.clear()
	boxes.clear()
	pc = {
		"has_case": false, "case_name": "", "max_gpu": 340,
		"cpu": null, "mobo": null, "ram": null, "gpu": null,
		"psu": null, "storage": null, "cooler": null,
		"has_paste": false,
	"has_glass": false,
	"connected_to_monitor": false, "monitor_name": "22\" 1920x1080", "monitor_w": 0.85,
		"powered_on": false, "bios_done": false, "logged_in": false,
		"username": "Admin", "password": "Admin", "cpu_boost": 0,
		"rgb_color": Color(1.0, 0.55, 0.0), "notes": "Список покупок: термопаста, RTX 3060"
	}
	emit_signal("state_changed")

func setup_example_pc() -> void:
	reset_new_game()
	pc["has_case"] = true
	pc["case_name"] = "ATX с закалённым стеклом"
	pc["max_gpu"] = 340
	pc["cpu"] = CATALOG["Процессор"][3]
	pc["mobo"] = CATALOG["Материнская плата"][4]
	pc["ram"] = CATALOG["Оперативная память"][4]
	pc["gpu"] = CATALOG["Видеокарта"][3]
	pc["psu"] = CATALOG["Блок питания"][3]
	pc["storage"] = CATALOG["Накопитель"][2]
	pc["cooler"] = CATALOG["Кулер"][1]
	pc["has_paste"] = true
	emit_signal("state_changed")

func buy_item(cat: String, item: Dictionary) -> String:
	if item["cur"] == "USD":
		if money < item["price"]:
			return "Недостаточно долларов!"
		money -= item["price"]
	else:
		if btc < item["price"]:
			return "Недостаточно BTC!"
		btc -= item["price"]

	var box := item.duplicate(true)
	box["cat"] = cat
	boxes.append(box)
	emit_signal("state_changed")
	return "OK"



func install_mobo_bundle(mobo_item: Dictionary, sub_parts: Dictionary) -> String:
	pc["mobo"] = mobo_item
	if sub_parts.get("cpu") != null:
		pc["cpu"] = sub_parts["cpu"]
	if sub_parts.get("ram") != null:
		pc["ram"] = sub_parts["ram"]
	if sub_parts.get("cooler") != null:
		pc["cooler"] = sub_parts["cooler"]
	if sub_parts.get("gpu") != null:
		var gpu: Dictionary = sub_parts["gpu"]
		if gpu.get("len", 0) > pc["max_gpu"]:
			return "Видеокарта на плате (%dмм) не влезает в корпус (%dмм)!" % [gpu.get("len", 0), pc["max_gpu"]]
		pc["gpu"] = gpu
	emit_signal("state_changed")
	return "OK"

func install_part_data(item: Dictionary) -> String:
	var cat: String = item.get("cat", "")
	match cat:
		"Процессор":
			if pc["mobo"] == null:
				return "Сначала вставьте материнскую плату в корпус!"
			if pc["mobo"]["socket"] != item["socket"]:
				return "Несовместимость: сокет %s != %s" % [item["socket"], pc["mobo"]["socket"]]
			pc["cpu"] = item
		"Материнская плата":
			pc["mobo"] = item
		"Оперативная память":
			if pc["mobo"] == null:
				return "Сначала вставьте материнскую плату в корпус!"
			if pc["mobo"]["ram_type"] != item["ram_type"]:
				return "Несовместимость: нужна память %s" % pc["mobo"]["ram_type"]
			pc["ram"] = item
		"Видеокарта":
			if item.get("len", 0) > pc["max_gpu"]:
				return "Видеокарта (%dмм) не влезает в корпус (%dмм)!" % [item.get("len", 0), pc["max_gpu"]]
			pc["gpu"] = item
		"Блок питания":
			pc["psu"] = item
		"Накопитель":
			pc["storage"] = item
		"Кулер":
			pc["cooler"] = item
		"Дополнительно":
			if item["name"] == "Термопаста":
				pc["has_paste"] = true
			elif item["name"] == "Боковое стекло корпуса":
				pc["has_glass"] = true
	emit_signal("state_changed")
	return "OK"

func install_part(inv_index: int) -> String:
	if inv_index < 0 or inv_index >= inventory.size():
		return "Неверный предмет"
	var item: Dictionary = inventory[inv_index]
	var cat: String = item.get("cat", "")

	match cat:
		"Процессор":
			if pc["mobo"] == null:
				return "Сначала установите материнскую плату!"
			if pc["mobo"]["socket"] != item["socket"]:
				return "Несовместимость: сокет %s != %s" % [item["socket"], pc["mobo"]["socket"]]
			pc["cpu"] = item
		"Материнская плата":
			pc["mobo"] = item
		"Оперативная память":
			if pc["mobo"] == null:
				return "Сначала установите материнскую плату!"
			if pc["mobo"]["ram_type"] != item["ram_type"]:
				return "Несовместимость: нужна память %s" % pc["mobo"]["ram_type"]
			pc["ram"] = item
		"Видеокарта":
			if item.get("len", 0) > pc["max_gpu"]:
				return "Видеокарта (%dмм) не влезает в корпус (%dмм)!" % [item.get("len", 0), pc["max_gpu"]]
			pc["gpu"] = item
		"Блок питания":
			pc["psu"] = item
		"Накопитель":
			pc["storage"] = item
		"Кулер":
			pc["cooler"] = item
		"Дополнительно":
			if item["name"] == "Термопаста":
				pc["has_paste"] = true
			elif item["name"] == "Боковое стекло корпуса":
				pc["has_glass"] = true

	inventory.remove_at(inv_index)
	emit_signal("state_changed")
	return "OK"

func can_power_on() -> String:
	if not pc["has_case"]:
		return "Нет корпуса!"
	if pc["cpu"] == null or pc["mobo"] == null or pc["ram"] == null or pc["psu"] == null or pc["storage"] == null:
		return "Не хватает базовых деталей (CPU, Mobo, RAM, PSU, Накопитель)!"
	var total_tdp: int = int(pc["cpu"].get("tdp", 65)) + (int(pc["gpu"].get("tdp", 0)) if pc["gpu"] != null else 0) + 30
	if int(pc["psu"].get("watts", 0)) < total_tdp:
		return "Нехватка мощности БП (нужно %d Вт)!" % total_tdp
	return "OK"

func get_cpu_temp() -> int:
	var cooling: int = int(pc["cooler"].get("cooling", 5)) if pc["cooler"] != null else 5
	var paste_penalty: int = 0 if pc["has_paste"] else 22
	return int(round(room_temp + 38 + paste_penalty + int(pc["cpu_boost"]) * 2 - cooling * 0.4))

func save_game(slot: String = "slot_1") -> void:
	var data := {
		"money": money, "btc": btc, "day": day, "btc_rate": btc_rate,
		"room_config": room_config, "inventory": inventory, "pc": pc
	}
	var f := FileAccess.open("user://%s.json" % slot, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()

func load_game(slot: String = "slot_1") -> bool:
	var path := "user://%s.json" % slot
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if typeof(parsed) == TYPE_DICTIONARY:
			money = float(parsed.get("money", 1000.0))
			btc = float(parsed.get("btc", 0.0))
			day = int(parsed.get("day", 1))
			btc_rate = float(parsed.get("btc_rate", 42000.0))
			room_config = parsed.get("room_config", room_config)
			emit_signal("state_changed")
			return true
	return false
