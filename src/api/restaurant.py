import json
import math
from fastapi import APIRouter, Depends, HTTPException
from src.model import Restaurant, Site, RestaurantReview, User
from src.deps import get_current_user
from pydantic import BaseModel, Field
from typing import List

router = APIRouter(prefix="/restaurant", tags=["周边美食"])


def haversine(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    """计算两点间距离（公里）"""
    R = 6371
    dlat = math.radians(lat2 - lat1)
    dlng = math.radians(lng2 - lng1)
    a = math.sin(dlat / 2) ** 2 + math.cos(math.radians(lat1)) * math.cos(math.radians(lat2)) * math.sin(dlng / 2) ** 2
    return R * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


class SiteIdsRequest(BaseModel):
    site_ids: List[int] = Field(..., min_length=1)
    radius: float = Field(5.0, ge=1, le=20, description="搜索半径（公里）")


def _restaurant_to_dict(r: Restaurant, near_site: str = "", distance: float = -1.0) -> dict:
    """将 Restaurant 模型转为前端需要的字典"""
    photos = []
    if r.photos:
        try:
            photos = json.loads(r.photos)
        except (json.JSONDecodeError, TypeError):
            pass
    return {
        "id": r.id,
        "name": r.name,
        "rating": r.rating or 0.0,
        "address": r.address or "",
        "distance": round(distance, 1) if distance > 0 else distance,
        "near_site": near_site,
        "cost": r.cost or "",
        "tag": r.tag or "",
        "open_time": r.open_time or "",
        "tel": r.tel or "",
        "photos": photos,
        "business_area": r.business_area or "",
        "latitude": r.latitude,
        "longitude": r.longitude,
    }


@router.post("/nearby_route", summary="获取路线周边餐厅（按行程顺序排列）")
async def get_nearby_restaurants(req: SiteIdsRequest):
    """根据行程中的景点 ID 列表，按路线查询周边餐厅，结果按行程顺序排列"""
    sites = await Site.filter(id__in=req.site_ids).all()
    if not sites:
        return {"code": 404, "message": "景点不存在"}

    # 保持与输入一致的景点顺序
    id_to_site = {s.id: s for s in sites}
    ordered_sites = []
    for sid in req.site_ids:
        s = id_to_site.get(sid)
        if s and s.latitude and s.longitude:
            ordered_sites.append(s)

    if not ordered_sites:
        return {"code": 400, "message": "景点缺少经纬度数据"}

    # 收集城市
    cities = set(s.city for s in ordered_sites if s.city)

    # 查询餐厅
    all_restaurants = []
    for city in cities:
        city_restaurants = await Restaurant.filter(city__contains=city).all()
        all_restaurants.extend(city_restaurants)

    # 去重
    seen = set()
    unique_restaurants = []
    for r in all_restaurants:
        if r.id not in seen:
            seen.add(r.id)
            unique_restaurants.append(r)

    # 为每对有坐标的 (餐厅, 景点) 计算距离，找最近的景点
    site_groups = {s.name: [] for s in ordered_sites}  # near_site -> [restaurant_dicts]
    site_order = {s.name: i for i, s in enumerate(ordered_sites)}  # near_site -> itinerary index

    for r in unique_restaurants:
        closest_site = ""
        closest_dist = float("inf")

        if r.latitude is not None and r.longitude is not None:
            for s in ordered_sites:
                dist = haversine(r.latitude, r.longitude, s.latitude, s.longitude)
                if dist < closest_dist:
                    closest_dist = dist
                    closest_site = s.name

            if closest_dist <= req.radius and closest_site in site_groups:
                site_groups[closest_site].append(
                    _restaurant_to_dict(r, near_site=closest_site, distance=closest_dist))
        else:
            # 无坐标的餐厅用城市粗略匹配
            if not r.city:
                continue
            for s in ordered_sites:
                if r.city in (s.city or ""):
                    closest_site = s.name
                    break
            if closest_site and closest_site in site_groups:
                site_groups[closest_site].append(
                    _restaurant_to_dict(r, near_site=closest_site, distance=-1.0))

    # 按行程顺序排列：先按 near_site 在行程中的顺序，同景点按距离升序，再按评分降序
    result = []
    for site_name in site_groups:
        group = site_groups[site_name]
        group.sort(key=lambda x: (
            x["distance"] if x["distance"] > 0 else 999,  # 有距离的优先
            -(x["rating"] or 0),
        ))
        result.extend(group)

    return {
        "code": 200,
        "data": {
            "total": len(result),
            "restaurants": result[:30],
            "cities": list(cities),
        }
    }


@router.get("/{restaurant_id}", summary="获取餐厅详情")
async def get_restaurant_detail(restaurant_id: int):
    r = await Restaurant.get_or_none(id=restaurant_id)
    if not r:
        return {"code": 404, "message": "餐厅不存在"}
    return {"code": 200, "data": _restaurant_to_dict(r)}


class BatchRestaurantRequest(BaseModel):
    ids: List[int] = Field(..., min_length=1)


@router.post("/batch", summary="批量查询餐厅")
async def batch_restaurants(req: BatchRestaurantRequest):
    restaurants = await Restaurant.filter(id__in=req.ids).all()
    restaurant_map = {r.id: _restaurant_to_dict(r) for r in restaurants}
    # 保持请求顺序
    result = [restaurant_map.get(rid) for rid in req.ids if restaurant_map.get(rid)]
    return {"code": 200, "data": result}


# ============== 餐厅评价 ==============

class ReviewCreate(BaseModel):
    content: str = Field(..., min_length=1, max_length=500)
    rating: int = Field(default=5, ge=1, le=5)


@router.get("/{restaurant_id}/reviews", summary="获取餐厅评价列表")
async def get_restaurant_reviews(restaurant_id: int):
    r = await Restaurant.get_or_none(id=restaurant_id)
    if not r:
        raise HTTPException(status_code=404, detail="餐厅不存在")
    reviews = await RestaurantReview.filter(restaurant=r) \
        .order_by("-created_at") \
        .prefetch_related("user") \
        .all()
    return {
        "code": 200,
        "data": [
            {
                "id": rv.id,
                "author": rv.user.username if rv.user else "?",
                "author_id": rv.user.id if rv.user else 0,
                "content": rv.content,
                "rating": rv.rating,
                "created_at": rv.created_at.strftime("%Y-%m-%d %H:%M"),
            }
            for rv in reviews
        ]
    }


@router.post("/{restaurant_id}/review", summary="发表餐厅评价")
async def add_restaurant_review(
    restaurant_id: int,
    body: ReviewCreate,
    current_user: User = Depends(get_current_user),
):
    r = await Restaurant.get_or_none(id=restaurant_id)
    if not r:
        raise HTTPException(status_code=404, detail="餐厅不存在")
    rv = await RestaurantReview.create(
        user=current_user,
        restaurant=r,
        content=body.content,
        rating=body.rating,
    )
    return {
        "code": 200,
        "message": "评价发布成功",
        "data": {
            "id": rv.id,
            "author": current_user.username,
            "content": rv.content,
            "rating": rv.rating,
            "created_at": rv.created_at.strftime("%Y-%m-%d %H:%M"),
        }
    }
