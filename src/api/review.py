import hashlib
import time
from fastapi import APIRouter, Depends
from src.schemas import ReviewCreate
from src.model import Review, Site, User, TravelogueComment, CommunityComment, CommunityLike, TravelogueLike, RestaurantReview
from src.deps import get_current_user

router = APIRouter(prefix="/review", tags=["社区评价与区块链防篡改"])


@router.get("/activity", summary="获取用户的全部活动记录（评价+评论+点赞）")
async def get_my_activity(current_user: User = Depends(get_current_user)):
    items = []

    # 1. 景点评价
    reviews = await Review.filter(user=current_user).prefetch_related("site").order_by("-created_at").all()
    for r in reviews:
        items.append({
            "type": "site_review", "id": r.id,
            "target_id": r.site.id if r.site else None,
            "target_name": r.site.name if r.site else "未知景点",
            "content": r.content, "rating": r.rating,
            "created_at": r.created_at.strftime("%Y-%m-%d %H:%M"),
        })

    # 2. 行程评论
    plan_comments = await CommunityComment.filter(user=current_user).prefetch_related("plan").order_by("-created_at").all()
    for c in plan_comments:
        items.append({
            "type": "plan_comment", "id": c.id,
            "target_id": c.plan.id if c.plan else None,
            "target_name": c.plan.title if c.plan else "未知行程",
            "content": c.content, "rating": None,
            "created_at": c.created_at.strftime("%Y-%m-%d %H:%M"),
        })

    # 3. 游记评论
    trav_comments = await TravelogueComment.filter(user=current_user).prefetch_related("travelogue").order_by("-created_at").all()
    for c in trav_comments:
        items.append({
            "type": "trav_comment", "id": c.id,
            "target_id": c.travelogue.id if c.travelogue else None,
            "target_name": c.travelogue.title if c.travelogue else "未知游记",
            "content": c.content, "rating": None,
            "created_at": c.created_at.strftime("%Y-%m-%d %H:%M"),
        })

    # 4. 行程点赞
    plan_likes = await CommunityLike.filter(user=current_user).prefetch_related("plan").order_by("-created_at").all()
    for l in plan_likes:
        items.append({
            "type": "plan_like", "id": l.id,
            "target_id": l.plan.id if l.plan else None,
            "target_name": l.plan.title if l.plan else "未知行程",
            "content": "赞了这个行程", "rating": None,
            "created_at": l.created_at.strftime("%Y-%m-%d %H:%M"),
        })

    # 5. 游记点赞
    trav_likes = await TravelogueLike.filter(user=current_user).prefetch_related("travelogue").order_by("-created_at").all()
    for l in trav_likes:
        items.append({
            "type": "trav_like", "id": l.id,
            "target_id": l.travelogue.id if l.travelogue else None,
            "target_name": l.travelogue.title if l.travelogue else "未知游记",
            "content": "赞了这篇游记", "rating": None,
            "created_at": l.created_at.strftime("%Y-%m-%d %H:%M"),
        })

    # 6. 餐厅评价
    restaurant_reviews = await RestaurantReview.filter(user=current_user).prefetch_related("restaurant").order_by("-created_at").all()
    for rv in restaurant_reviews:
        items.append({
            "type": "restaurant_review", "id": rv.id,
            "target_id": rv.restaurant.id if rv.restaurant else None,
            "target_name": rv.restaurant.name if rv.restaurant else "未知餐厅",
            "content": rv.content, "rating": rv.rating,
            "created_at": rv.created_at.strftime("%Y-%m-%d %H:%M"),
        })

    items.sort(key=lambda x: x["created_at"], reverse=True)
    return {"code": 200, "data": {"total": len(items), "items": items}}


@router.post("/create", summary="发布评价并生成区块链Hash (需登录)")
async def create_review(
        review_in: ReviewCreate,
        current_user: User = Depends(get_current_user)  # 👈 继续复用我们的全局安全锁
):
    # ⚠️ 踩坑预防：因为数据库有外键约束，如果景点不存在会报错。
    # 这里我们做一个智能容错：如果测试的景点ID不存在，系统自动帮你建一个“测试景点”
    site = await Site.get_or_none(id=review_in.site_id)
    if not site:
        site = await Site.create(id=review_in.site_id, name="自动测试景点", city="成都")

    # ================= 核心亮点：模拟区块链哈希计算 =================
    # 1. 采集数据指纹（用户名 + 内容 + 毫秒级时间戳）
    timestamp = str(int(time.time() * 1000))
    raw_data = f"{current_user.username}::{review_in.content}::{timestamp}"

    # 2. 使用 SHA-256 算法进行不可逆加密，生成上链 Hash
    block_hash = hashlib.sha256(raw_data.encode('utf-8')).hexdigest()
    # ==============================================================

    # 将评价内容和刚刚算出来的 Hash 一起存入数据库
    new_review = await Review.create(
        user=current_user,
        site=site,
        content=review_in.content,
        rating=review_in.rating,
        blockchain_hash=block_hash  # 存入防篡改凭证
    )

    return {
        "code": 200,
        "message": "评价发布成功，数据已上链！",
        "data": {
            "review_id": new_review.id,
            "content": new_review.content,
            "blockchain_hash": new_review.blockchain_hash  # 返回给前端展示
        }
    }


@router.get("/site/{site_id}", summary="获取某景点的所有公开评价")
async def get_site_reviews(site_id: int):
    """无需登录，任何人都可以看景点评价"""
    site = await Site.get_or_none(id=site_id)
    if not site:
        return {"code": 404, "message": "景点不存在", "data": []}

    reviews = await Review.filter(site=site) \
        .order_by("-created_at") \
        .prefetch_related("user") \
        .all()

    review_list = []
    for r in reviews:
        review_list.append({
            "review_id": r.id,
            "user_id": r.user.id if r.user else None,
            "author": r.user.username if r.user else "匿名",
            "content": r.content,
            "rating": r.rating,
            "blockchain_hash": r.blockchain_hash,
            "created_at": r.created_at.strftime("%Y-%m-%d %H:%M"),
        })

    # 统计
    avg_rating = None
    if review_list:
        avg_rating = round(sum(rr["rating"] for rr in review_list) / len(review_list), 1)

    return {
        "code": 200,
        "data": {
            "total": len(review_list),
            "avg_rating": avg_rating,
            "reviews": review_list,
        }
    }


@router.get("/my", summary="获取我的历史评价列表 (需登录)")
async def get_my_reviews(current_user: User = Depends(get_current_user)):
    reviews = await Review.filter(user=current_user) \
        .order_by("-created_at") \
        .prefetch_related("site") \
        .all()

    review_list = []
    for r in reviews:
        review_list.append({
            "review_id": r.id,
            "site_id": r.site.id if r.site else None,
            "site_name": r.site.name if r.site else "未知景点",
            "site_city": r.site.city if r.site else "未知城市",
            "content": r.content,
            "rating": r.rating,
            "blockchain_hash": r.blockchain_hash,
            "created_at": r.created_at.strftime("%Y-%m-%d %H:%M"),
        })

    return {
        "code": 200,
        "message": "获取成功",
        "data": {
            "total": len(review_list),
            "reviews": review_list,
        }
    }


@router.get("/my/sites", summary="获取我评价过的去重景点列表 (需登录，用于导入行程)")
async def get_my_reviewed_sites(current_user: User = Depends(get_current_user)):
    reviews = await Review.filter(user=current_user) \
        .prefetch_related("site") \
        .all()

    seen = set()
    sites = []
    for r in reviews:
        if r.site and r.site.id not in seen:
            seen.add(r.site.id)
            sites.append({
                "site_id": r.site.id,
                "site_name": r.site.name,
                "site_city": r.site.city,
            })

    return {
        "code": 200,
        "message": "获取成功",
        "data": {
            "total": len(sites),
            "sites": sites,
        }
    }