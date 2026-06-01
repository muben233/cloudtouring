from fastapi import APIRouter, Depends
from src.model import Site, TravelPlan, Travelogue, Review, Favorite, FavoriteSite, User
from src.deps import get_current_user
from tortoise.functions import Count
from tortoise.expressions import Q

router = APIRouter(prefix="/home", tags=["首页推荐"])


@router.get("/recommend", summary="首页推荐 - 热门景点/优质路线/精选游记/猜你喜欢")
async def home_recommend(current_user: User = Depends(get_current_user)):
    popular_sites = await _get_popular_sites()
    quality_routes = await _get_quality_routes()
    featured_travelogues = await _get_featured_travelogues()
    for_you = await _get_for_you(current_user)

    return {
        "code": 200,
        "data": {
            "popular_sites": popular_sites,
            "quality_routes": quality_routes,
            "featured_travelogues": featured_travelogues,
            "for_you": for_you,
        }
    }


async def _get_popular_sites(limit: int = 15):
    # 综合排序：评分权重0.6 + 推荐度归一化权重0.4
    sites = await Site.filter(rating__not_isnull=True).limit(limit * 4).all()
    sites.sort(key=lambda s: (s.rating or 0) * 0.6 + min(s.recommend or 0, 500) / 500 * 5 * 0.4, reverse=True)
    return [_site_card(s) for s in sites[:limit]]


async def _get_quality_routes(limit: int = 4):
    plans = await TravelPlan.filter(is_public=True) \
        .prefetch_related("user") \
        .order_by("-created_at") \
        .limit(limit * 2)

    result = []
    for p in plans:
        like_count = await p.likes.all().count()
        result.append({
            "plan_id": p.id,
            "title": p.title,
            "author": p.user.username,
            "like_count": like_count,
            "site_count": _count_sites_in_plan(p),
            "created_at": p.created_at.strftime("%Y-%m-%d"),
        })

    result.sort(key=lambda x: x["like_count"], reverse=True)
    return result[:limit]


async def _get_featured_travelogues(limit: int = 4):
    travelogues = await Travelogue.all() \
        .prefetch_related("user") \
        .order_by("-created_at") \
        .limit(limit)

    return [{
        "id": t.id,
        "title": t.title,
        "author": t.user.username,
        "content": (t.content or "")[:120],
        "created_at": t.created_at.strftime("%Y-%m-%d"),
    } for t in travelogues]


async def _get_for_you(user: User, limit: int = 15):
    import random

    my_reviewed = await Review.filter(user=user).values_list("site_id", flat=True)
    my_favorited = await FavoriteSite.filter(user=user).values_list("site_id", flat=True)
    my_site_ids = set(my_reviewed) | set(my_favorited)

    if not my_site_ids:
        # 新用户无历史 → 从高分池随机打乱，确保和「当季热门」顺序不同
        pool = await Site.filter(rating__gte=4.0).limit(limit * 3).all()
        if not pool:
            pool = await Site.all().limit(limit * 3).all()
        random.shuffle(pool)
        return [_site_card(s) for s in pool[:limit]]

    similar_user_ids = set()
    similar_user_ids |= set(await Review.filter(site_id__in=my_site_ids)
                            .exclude(user=user).values_list("user_id", flat=True))
    similar_user_ids |= set(await FavoriteSite.filter(site_id__in=my_site_ids)
                            .exclude(user=user).values_list("user_id", flat=True))

    if not similar_user_ids:
        pool = await Site.filter(rating__gte=4.0).exclude(id__in=my_site_ids).limit(limit * 3).all()
        if not pool:
            pool = await Site.exclude(id__in=my_site_ids).limit(limit * 3).all()
        random.shuffle(pool)
        return [_site_card(s) for s in pool[:limit]]

    candidate_reviews = await Review.filter(
        user_id__in=similar_user_ids,
        rating__gte=4,
    ).exclude(site_id__in=my_site_ids).values("site_id").annotate(
        count=Count("id")
    ).order_by("-count").limit(limit)

    recommended_ids = [r["site_id"] for r in candidate_reviews]
    sites = await Site.filter(id__in=recommended_ids).all()
    site_map = {s.id: s for s in sites}
    return [_site_card(site_map[sid]) for sid in recommended_ids if sid in site_map]


def _site_card(s: Site) -> dict:
    return {
        "id": s.id,
        "name": s.name,
        "city": s.city,
        "description": (s.description or "")[:100],
        "image_url": s.image_url,
        "images": s.images,
        "rating": s.rating,
        "recommend": s.recommend,
        "open_time": s.open_time,
        "tel": s.tel,
        "cost": s.cost,
        "location": {"latitude": s.latitude, "longitude": s.longitude},
    }


def _count_sites_in_plan(plan) -> int:
    data = plan.canvas_data or {}
    if isinstance(data, dict):
        sites = data.get("ordered_sites", [])
        return len(sites) if isinstance(sites, list) else 0
    return 0
