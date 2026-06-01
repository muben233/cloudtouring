from tortoise.models import Model
from tortoise import fields

class User(Model):
    id = fields.IntField(pk=True)
    username = fields.CharField(max_length=50, unique=True)
    password = fields.CharField(max_length=128)
    avatar = fields.CharField(max_length=255, null=True) # 用户头像
    download_folder = fields.CharField(max_length=500, null=True) # 自定义下载路径
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "user"

class Site(Model):
    id = fields.IntField(pk=True)
    name = fields.CharField(max_length=100)
    city = fields.CharField(max_length=50)
    description = fields.TextField(null=True)
    latitude = fields.FloatField(null=True)
    longitude = fields.FloatField(null=True)
    image_url = fields.CharField(max_length=255, null=True)  # 景点主图（兼容旧数据）
    images = fields.TextField(null=True)  # 多图 JSON: ["url1","url2","url3"]
    rating = fields.FloatField(null=True)  # 高德评分
    recommend = fields.IntField(null=True)  # 高德推荐度
    open_time = fields.TextField(null=True)  # 营业时间
    tel = fields.CharField(max_length=50, null=True)  # 电话
    cost = fields.CharField(max_length=50, null=True)  # 门票价格

    class Meta:
        table = "site"

class TravelPlan(Model):
    id = fields.IntField(pk=True)
    user = fields.ForeignKeyField('models.User', related_name='plans')
    title = fields.CharField(max_length=100)
    # 【新增】画布数据：存储 PC 端拖拽画布的 JSON 坐标和层级关系
    canvas_data = fields.JSONField(null=True)
    is_public = fields.BooleanField(default=False)
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "travel_plan"

class Review(Model):
    id = fields.IntField(pk=True)
    user = fields.ForeignKeyField('models.User', related_name='reviews')
    site = fields.ForeignKeyField('models.Site', related_name='reviews')
    content = fields.TextField()
    rating = fields.IntField(default=5)
    # 【新增】区块链哈希：用于桌面端强调的防篡改特性
    blockchain_hash = fields.CharField(max_length=64, null=True, index=True)
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "review"

class ChatHistory(Model):
    id = fields.IntField(pk=True)
    user = fields.ForeignKeyField('models.User', related_name='chats')
    role = fields.CharField(max_length=20) # 'user' 或 'assistant'
    content = fields.TextField()
    # 关联 AI 对话组 ID，方便 PC 端侧边栏展示历史对话列表
    session_id = fields.CharField(max_length=50, index=True)
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "chat_history"

class CommunityLike(Model):
    id = fields.IntField(pk=True)
    user = fields.ForeignKeyField('models.User', related_name='likes')
    plan = fields.ForeignKeyField('models.TravelPlan', related_name='likes')
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "community_like"
        unique_together = (("user", "plan"),)


class CommunityComment(Model):
    id = fields.IntField(pk=True)
    user = fields.ForeignKeyField('models.User', related_name='community_comments')
    plan = fields.ForeignKeyField('models.TravelPlan', related_name='comments')
    content = fields.TextField()
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "community_comment"


class TravelogueLike(Model):
    id = fields.IntField(pk=True)
    user = fields.ForeignKeyField('models.User', related_name='trav_likes')
    travelogue = fields.ForeignKeyField('models.Travelogue', related_name='likes')
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "trav_like"
        unique_together = (("user", "travelogue"),)


class TravelogueComment(Model):
    id = fields.IntField(pk=True)
    user = fields.ForeignKeyField('models.User', related_name='trav_comments')
    travelogue = fields.ForeignKeyField('models.Travelogue', related_name='comments')
    content = fields.TextField()
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "trav_comment"


class Friend(Model):
    id = fields.IntField(pk=True)
    user = fields.ForeignKeyField('models.User', related_name='friends')
    target = fields.ForeignKeyField('models.User', related_name='friend_of')
    status = fields.CharField(max_length=20, default="pending")  # pending / accepted / blocked
    remark = fields.CharField(max_length=50, null=True)
    group_name = fields.CharField(max_length=30, null=True)  # 好友分组
    last_read_at = fields.DatetimeField(null=True)
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "friend"
        unique_together = (("user", "target"),)


class Favorite(Model):
    id = fields.IntField(pk=True)
    user = fields.ForeignKeyField('models.User', related_name='favorites')
    plan = fields.ForeignKeyField('models.TravelPlan', related_name='favorited_by')
    sort_order = fields.IntField(default=0)
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "favorite"
        unique_together = (("user", "plan"),)


class FavoriteSite(Model):
    id = fields.IntField(pk=True)
    user = fields.ForeignKeyField('models.User', related_name='site_favorites')
    site = fields.ForeignKeyField('models.Site', related_name='favorited_by')
    sort_order = fields.IntField(default=0)
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "favorite_site"
        unique_together = (("user", "site"),)


class FriendMessage(Model):
    id = fields.IntField(pk=True)
    sender = fields.ForeignKeyField('models.User', related_name='sent_messages')
    receiver = fields.ForeignKeyField('models.User', related_name='received_messages')
    content = fields.TextField()
    msg_type = fields.CharField(max_length=20, default="text")  # text / plan_share
    plan = fields.ForeignKeyField('models.TravelPlan', null=True)
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "friend_message"


class Travelogue(Model):
    id = fields.IntField(pk=True)
    user = fields.ForeignKeyField('models.User', related_name='travelogues')
    title = fields.CharField(max_length=200)
    content = fields.TextField()
    plan = fields.ForeignKeyField('models.TravelPlan', related_name='travelogues', null=True)
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "travelogue"


class FavoriteTravelogue(Model):
    id = fields.IntField(pk=True)
    user = fields.ForeignKeyField('models.User', related_name='travelogue_favorites')
    travelogue = fields.ForeignKeyField('models.Travelogue', related_name='favorited_by')
    sort_order = fields.IntField(default=0)
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "favorite_travelogue"
        unique_together = (("user", "travelogue"),)


class Restaurant(Model):
    id = fields.IntField(pk=True)
    site = fields.ForeignKeyField('models.Site', related_name='restaurants', null=True)
    name = fields.CharField(max_length=100)
    address = fields.CharField(max_length=255)
    city = fields.CharField(max_length=50, null=True)
    rating = fields.FloatField(default=0.0)
    latitude = fields.FloatField(null=True)
    longitude = fields.FloatField(null=True)
    cost = fields.CharField(max_length=50, null=True)  # 人均消费
    tag = fields.CharField(max_length=500, null=True)  # 特色标签（如"川菜""老字号"）
    open_time = fields.TextField(null=True)  # 营业时间
    tel = fields.CharField(max_length=50, null=True)  # 电话
    photos = fields.TextField(null=True)  # 照片 JSON: ["url1","url2"]
    business_area = fields.CharField(max_length=100, null=True)  # 所属商圈

    class Meta:
        table = "restaurant"


class RestaurantReview(Model):
    id = fields.IntField(pk=True)
    user = fields.ForeignKeyField('models.User', related_name='restaurant_reviews')
    restaurant = fields.ForeignKeyField('models.Restaurant', related_name='reviews')
    content = fields.TextField()
    rating = fields.IntField(default=5)
    created_at = fields.DatetimeField(auto_now_add=True)

    class Meta:
        table = "restaurant_review"