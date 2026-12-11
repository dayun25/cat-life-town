class_name SpeciesData
extends Resource

## 动物物种数据配置（猫及未来狗狗/水豚/仓鼠扩展包均通过此配置驱动）
@export var species_id: String = "cat_orange"
@export var animal_group: String = "cat" # "cat" | "dog" | "capybara" | "hamster"
@export var display_name: String = "大橘"
@export var primary_color: Color = Color("#F2A65A")
@export var secondary_color: Color = Color("#FFF4E0")
@export var accent_color: Color = Color("#D97A36")
@export var favorite_tags: Array[String] = ["fish", "chicken"]
@export var disliked_tags: Array[String] = []
@export var patience_multiplier: float = 1.0
@export var dislike_reaction: String = "bury_poop"
@export var talent_shop_id: String = "grilled_fish_stall"
@export var talent_bonus: float = 0.15
@export var personality: String = ""
