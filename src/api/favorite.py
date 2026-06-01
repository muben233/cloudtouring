from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from src.model import Favorite, FavoriteSite, FavoriteTravelogue, TravelPlan, Travelogue, Site, User
from src.deps import get_current_user

router = APIRouter(prefix="/favorite", tags=["收藏夹"])


class ReorderItem(BaseModel):
    fav_id: int
    sort_order: int


class ReorderRequest(BaseModel):
    items: list[ReorderItem] = Field(..., min_length=1)


# ==================== 路线收藏 ====================

@router.post("/toggle/{plan_id}", summary="收藏/取消收藏行程")
async def toggle_favorite_plan(
    plan_id: int,
    current_user: User = Depends(get_current_user),
):
    plan = await TravelPlan.get_or_none(id=plan_id)
    if not plan:
        raise HTTPException(status_code=404, detail="行程不存在")

    existing = await Favorite.filter(user=current_user, plan=plan).first()
    if existing:
        await existing.delete()
        return {"code": 200, "message": "已取消收藏", "data": {"favorited": False}}
    else:
        await Favorite.create(user=current_user, plan=plan)
        return {"code": 200, "message": "收藏成功", "data": {"favorited": True}}


# ==================== 景点收藏 ====================

@router.post("/toggle/site/{site_id}", summary="收藏/取消收藏景点")
async def toggle_favorite_site(
    site_id: int,
    current_user: User = Depends(get_current_user),
):
    site = await Site.get_or_none(id=site_id)
    if not site:
        raise HTTPException(status_code=404, detail="景点不存在")

    existing = await FavoriteSite.filter(user=current_user, site=site).first()
    if existing:
        await existing.delete()
        return {"code": 200, "message": "已取消收藏", "data": {"favorited": False}}
    else:
        await FavoriteSite.create(user=current_user, site=site)
        return {"code": 200, "message": "收藏成功", "data": {"favorited": True}}


# ==================== 游记收藏 ====================

@router.post("/toggle/travelogue/{travelogue_id}", summary="收藏/取消收藏游记")
async def toggle_favorite_travelogue(
    travelogue_id: int,
    current_user: User = Depends(get_current_user),
):
    travelogue = await Travelogue.get_or_none(id=travelogue_id)
    if not travelogue:
        raise HTTPException(status_code=404, detail="游记不存在")

    existing = await FavoriteTravelogue.filter(user=current_user, travelogue=travelogue).first()
    if existing:
        await existing.delete()
        return {"code": 200, "message": "已取消收藏", "data": {"favorited": False}}
    else:
        await FavoriteTravelogue.create(user=current_user, travelogue=travelogue)
        return {"code": 200, "message": "收藏成功", "data": {"favorited": True}}


# ==================== 收藏列表（合并三张表）====================

@router.get("/list", summary="获取收藏列表")
async def get_favorites(current_user: User = Depends(get_current_user)):
    result = []

    # 路线收藏
    plan_favs = await Favorite.filter(user=current_user) \
        .order_by("sort_order", "-created_at") \
        .prefetch_related("plan__user") \
        .all()
    for f in plan_favs:
        plan = f.plan
        ordered_sites = []
        day_groups = []
        if plan.canvas_data:
            ordered_sites = plan.canvas_data.get("ordered_sites", [])
            day_groups = plan.canvas_data.get("day_groups", [])

        sites = await Site.filter(id__in=ordered_sites).all() if ordered_sites else []
        site_name_map = {s.id: s.name for s in sites}
        site_names = [site_name_map.get(sid, "?") for sid in ordered_sites]

        result.append({
            "fav_id": f.id,
            "fav_type": "plan",
            "plan_id": plan.id,
            "title": plan.title,
            "author": plan.user.username if plan.user else "未知",
            "site_names": site_names,
            "site_count": len(ordered_sites),
            "day_groups": day_groups,
            "day_count": len(day_groups) if day_groups else max(1, (len(ordered_sites) + 3) // 4),
            "sort_order": f.sort_order,
            "created_at": plan.created_at.strftime("%Y-%m-%d %H:%M"),
        })

    # 景点收藏
    site_favs = await FavoriteSite.filter(user=current_user) \
        .order_by("sort_order", "-created_at") \
        .prefetch_related("site") \
        .all()
    for f in site_favs:
        site = f.site
        result.append({
            "fav_id": f.id,
            "fav_type": "site",
            "site_id": site.id,
            "site_name": site.name,
            "site_city": site.city or "",
            "site_desc": site.description or "",
            "site_image": site.image_url,
            "site_images": site.images,
            "latitude": site.latitude,
            "longitude": site.longitude,
            "rating": site.rating,
            "recommend": site.recommend,
            "open_time": site.open_time,
            "tel": site.tel,
            "cost": site.cost,
            "sort_order": f.sort_order,
            "created_at": f.created_at.strftime("%Y-%m-%d %H:%M"),
        })

    # 游记收藏
    trav_favs = await FavoriteTravelogue.filter(user=current_user) \
        .order_by("sort_order", "-created_at") \
        .prefetch_related("travelogue__user", "travelogue__plan") \
        .all()
    for f in trav_favs:
        t = f.travelogue
        plan_title = t.plan.title if t.plan else None
        result.append({
            "fav_id": f.id,
            "fav_type": "travelogue",
            "travelogue_id": t.id,
            "title": t.title,
            "content": t.content[:200] + ("..." if len(t.content) > 200 else ""),
            "author": t.user.username if t.user else "未知",
            "plan_title": plan_title,
            "sort_order": f.sort_order,
            "created_at": t.created_at.strftime("%Y-%m-%d %H:%M"),
        })

    return {"code": 200, "data": result}


# ==================== 排序（同时更新三张表）====================

@router.put("/reorder", summary="拖拽排序后更新")
async def reorder_favorites(
    body: ReorderRequest,
    current_user: User = Depends(get_current_user),
):
    for item in body.items:
        fav = await Favorite.filter(id=item.fav_id, user=current_user).first()
        if fav:
            fav.sort_order = item.sort_order
            await fav.save()
            continue
        site_fav = await FavoriteSite.filter(id=item.fav_id, user=current_user).first()
        if site_fav:
            site_fav.sort_order = item.sort_order
            await site_fav.save()
            continue
        trav_fav = await FavoriteTravelogue.filter(id=item.fav_id, user=current_user).first()
        if trav_fav:
            trav_fav.sort_order = item.sort_order
            await trav_fav.save()
    return {"code": 200, "message": "排序已更新"}
