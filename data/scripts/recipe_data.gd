class_name RecipeData
extends Resource

## 菜谱配置（用于猫饭馆与烤鱼摊，数据驱动便于扩展动物专属食谱）
@export var recipe_id: String = "salmon_glossy_bowl"
@export var display_name: String = "美毛三文鱼碗"
@export var shop_id: String = "shop_cat_meal"
@export var required_ingredients: Array[String] = ["salmon", "egg_yolk"]
@export var nutrition_tags: Array[String] = ["glossy_coat", "fish"]
@export var base_reward_coins: int = 60
@export var fish_cost: int = 1
