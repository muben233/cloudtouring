from fastapi import APIRouter, Depends, HTTPException, Query
from src.model import TravelPlan, Travelogue, CommunityLike, CommunityComment, FavoriteTravelogue, TravelogueLike, TravelogueComment, User, Site
from src.deps import get_current_user
from pydantic import BaseModel, Field
from typing import Optional

router = APIRouter(prefix="/community", tags=["社区广场"])


class CommentCreate(BaseModel):
    content: str = Field(..., min_length=1, max_length=500)


class TravelogueCreate(BaseModel):
    title: str = Field(..., min_length=1, max_length=200)
    content: str = Field(..., min_length=5)
    plan_id: Optional[int] = None


@router.post("/publish", summary="发布游记 (需登录)")
async def publish_travelogue(
    body: TravelogueCreate,
    current_user: User = Depends(get_current_user),
):
    plan = None
    if body.plan_id:
        plan = await TravelPlan.get_or_none(id=body.plan_id, user=current_user)
        if not plan:
            raise HTTPException(status_code=404, detail="行程不存在")

    travelogue = await Travelogue.create(
        user=current_user,
        title=body.title,
        content=body.content,
        plan=plan,
    )
    return {
        "code": 200,
        "message": "发布成功",
        "data": {
            "id": travelogue.id,
            "title": travelogue.title,
            "created_at": travelogue.created_at.strftime("%Y-%m-%d %H:%M"),
        }
    }


@router.get("/feed", summary="社区广场游记流")
async def get_feed(
    page: int = Query(1, ge=1),
    size: int = Query(10, ge=1, le=50),
    current_user: User = Depends(get_current_user),
):
    offset = (page - 1) * size
    items = []

    # 路线类
    plans = await TravelPlan.filter(is_public=True) \
        .prefetch_related("user") \
        .all()
    for p in plans:
        like_count = await CommunityLike.filter(plan=p).count()
        liked = await CommunityLike.filter(user=current_user, plan=p).exists()
        comment_count = await CommunityComment.filter(plan=p).count()
        site_names = []
        if p.canvas_data and "ordered_sites" in p.canvas_data:
            site_ids = p.canvas_data["ordered_sites"]
            sites = await Site.filter(id__in=site_ids).all()
            site_names = [s.name for s in sites]
        day_groups = p.canvas_data.get("day_groups", []) if p.canvas_data else []
        day_count = len(day_groups) if day_groups else max(1, (len(site_names) + 3) // 4)
        items.append({
            "item_type": "plan",
            "plan_id": p.id,
            "title": p.title,
            "author": p.user.username if p.user else "未知",
            "author_id": p.user.id if p.user else 0,
            "site_names": site_names,
            "site_count": len(site_names),
            "day_count": day_count,
            "like_count": like_count,
            "liked": liked,
            "comment_count": comment_count,
            "created_at": p.created_at,
        })

    # 游记类
    travelogues = await Travelogue.all().prefetch_related("user", "plan")
    for t in travelogues:
        plan_title = t.plan.title if t.plan else None
        items.append({
            "item_type": "travelogue",
            "id": t.id,
            "title": t.title,
            "content": t.content[:200] + ("..." if len(t.content) > 200 else ""),
            "author": t.user.username if t.user else "未知",
            "author_id": t.user.id if t.user else 0,
            "plan_title": plan_title,
            "created_at": t.created_at,
        })

    # 按时间倒序、分页
    items.sort(key=lambda x: x["created_at"], reverse=True)
    total = len(items)
    items = items[offset:offset + size]

    # 格式化时间
    for it in items:
        it["created_at"] = it["created_at"].strftime("%Y-%m-%d %H:%M")

    return {"code": 200, "data": {"items": items, "total": total, "page": page, "size": size}}


@router.get("/{plan_id}", summary="游记详情")
async def get_plan_detail(
    plan_id: int,
    current_user: User = Depends(get_current_user),
):
    plan = await TravelPlan.get_or_none(id=plan_id).prefetch_related("user")
    if not plan:
        raise HTTPException(status_code=404, detail="游记不存在")
    # 公开行程、本人、或好友分享可查看
    if not plan.is_public and plan.user_id != current_user.id:
        # 检查是否有好友分享过此行程给当前用户
        from src.model import Message
        shared = await Message.filter(
            sender=plan.user, receiver=current_user,
            msg_type="plan_share", plan_id=plan_id,
        ).exists()
        if not shared:
            raise HTTPException(status_code=404, detail="游记不存在")

    like_count = await CommunityLike.filter(plan=plan).count()
    liked = await CommunityLike.filter(user=current_user, plan=plan).exists()

    site_details = []
    if plan.canvas_data and "ordered_sites" in plan.canvas_data:
        site_ids = plan.canvas_data["ordered_sites"]
        sites = await Site.filter(id__in=site_ids).all()
        site_map = {s.id: s.name for s in sites}
        site_details = [{"id": sid, "name": site_map.get(sid, f"景点{sid}")} for sid in site_ids]

    day_groups = plan.canvas_data.get("day_groups", []) if plan.canvas_data else []

    return {
        "code": 200,
        "data": {
            "plan_id": plan.id,
            "title": plan.title,
            "author": plan.user.username if plan.user else "未知",
            "author_id": plan.user.id if plan.user else 0,
            "canvas_data": plan.canvas_data,
            "day_groups": day_groups,
            "sites": site_details,
            "like_count": like_count,
            "liked": liked,
            "created_at": plan.created_at.strftime("%Y-%m-%d %H:%M"),
        }
    }


@router.get("/travelogue/{id}", summary="游记详情")
async def get_travelogue_detail(
    id: int,
    current_user: User = Depends(get_current_user),
):
    t = await Travelogue.get_or_none(id=id).prefetch_related("user", "plan")
    if not t:
        raise HTTPException(status_code=404, detail="游记不存在")

    fav_exists = await FavoriteTravelogue.filter(user=current_user, travelogue=t).exists()
    liked = await TravelogueLike.filter(user=current_user, travelogue=t).exists()
    like_count = await TravelogueLike.filter(travelogue=t).count()
    comment_count = await TravelogueComment.filter(travelogue=t).count()
    plan_data = None
    if t.plan:
        plan = t.plan
        ordered_sites = []
        day_groups = []
        restaurant_ids = []
        if plan.canvas_data:
            ordered_sites = plan.canvas_data.get("ordered_sites", [])
            day_groups = plan.canvas_data.get("day_groups", [])
            restaurant_ids = plan.canvas_data.get("restaurant_ids", [])
        sites = await Site.filter(id__in=ordered_sites).all() if ordered_sites else []
        site_name_map = {s.id: s.name for s in sites}
        site_details = [{"id": sid, "name": site_name_map.get(sid, "?")} for sid in ordered_sites]
        plan_data = {
            "plan_id": plan.id,
            "title": plan.title,
            "site_names": [s["name"] for s in site_details],
            "site_count": len(ordered_sites),
            "day_groups": day_groups,
            "day_count": len(day_groups) if day_groups else max(1, (len(ordered_sites) + 3) // 4),
            "sites": site_details,
            "restaurant_ids": restaurant_ids,
        }

    return {
        "code": 200,
        "data": {
            "id": t.id,
            "title": t.title,
            "content": t.content,
            "author": t.user.username if t.user else "未知",
            "author_id": t.user.id if t.user else 0,
            "plan": plan_data,
            "favorited": fav_exists,
            "liked": liked,
            "like_count": like_count,
            "comment_count": comment_count,
            "created_at": t.created_at.strftime("%Y-%m-%d %H:%M"),
        }
    }


# ============== 游记点赞与评论 ==============

@router.post("/travelogue/{id}/like", summary="点赞/取消点赞游记")
async def toggle_trav_like(id: int, current_user: User = Depends(get_current_user)):
    t = await Travelogue.get_or_none(id=id)
    if not t: raise HTTPException(status_code=404, detail="游记不存在")
    existing = await TravelogueLike.filter(user=current_user, travelogue=t).first()
    if existing:
        await existing.delete()
        cnt = await TravelogueLike.filter(travelogue=t).count()
        return {"code": 200, "data": {"liked": False, "like_count": cnt}}
    await TravelogueLike.create(user=current_user, travelogue=t)
    cnt = await TravelogueLike.filter(travelogue=t).count()
    return {"code": 200, "data": {"liked": True, "like_count": cnt}}


@router.post("/travelogue/{id}/comment", summary="评论游记")
async def add_trav_comment(id: int, comment: CommentCreate, current_user: User = Depends(get_current_user)):
    t = await Travelogue.get_or_none(id=id)
    if not t: raise HTTPException(status_code=404, detail="游记不存在")
    c = await TravelogueComment.create(user=current_user, travelogue=t, content=comment.content)
    return {"code": 200, "data": {"id": c.id, "author": current_user.username, "content": comment.content, "created_at": c.created_at.strftime("%Y-%m-%d %H:%M")}}


@router.get("/travelogue/{id}/comments", summary="获取游记评论列表")
async def get_trav_comments(id: int):
    comments = await TravelogueComment.filter(travelogue_id=id).order_by("-created_at").prefetch_related("user").all()
    return {"code": 200, "data": [{"id": c.id, "author": c.user.username if c.user else "?", "content": c.content, "created_at": c.created_at.strftime("%Y-%m-%d %H:%M")} for c in comments]}


@router.post("/{plan_id}/like", summary="点赞 / 取消点赞")
async def toggle_like(
    plan_id: int,
    current_user: User = Depends(get_current_user),
):
    plan = await TravelPlan.get_or_none(id=plan_id, is_public=True)
    if not plan:
        raise HTTPException(status_code=404, detail="游记不存在")

    existing = await CommunityLike.filter(user=current_user, plan=plan).first()
    if existing:
        await existing.delete()
        like_count = await CommunityLike.filter(plan=plan).count()
        return {"code": 200, "message": "已取消点赞", "data": {"liked": False, "like_count": like_count}}
    else:
        await CommunityLike.create(user=current_user, plan=plan)
        like_count = await CommunityLike.filter(plan=plan).count()
        return {"code": 200, "message": "点赞成功", "data": {"liked": True, "like_count": like_count}}


@router.post("/{plan_id}/comment", summary="发表评论")
async def add_comment(
    plan_id: int,
    comment: CommentCreate,
    current_user: User = Depends(get_current_user),
):
    plan = await TravelPlan.get_or_none(id=plan_id, is_public=True)
    if not plan:
        raise HTTPException(status_code=404, detail="游记不存在")

    new_comment = await CommunityComment.create(
        user=current_user,
        plan=plan,
        content=comment.content,
    )
    return {
        "code": 200,
        "message": "评论成功",
        "data": {
            "comment_id": new_comment.id,
            "author": current_user.username,
            "content": new_comment.content,
            "created_at": new_comment.created_at.strftime("%Y-%m-%d %H:%M"),
        }
    }


@router.get("/{plan_id}/comments", summary="获取游记评论")
async def get_comments(
    plan_id: int,
    current_user: User = Depends(get_current_user),
):
    comments = await CommunityComment.filter(plan_id=plan_id) \
        .order_by("created_at") \
        .prefetch_related("user")

    result = [
        {
            "comment_id": c.id,
            "author": c.user.username if c.user else "未知",
            "content": c.content,
            "created_at": c.created_at.strftime("%Y-%m-%d %H:%M"),
        }
        for c in comments
    ]
    return {"code": 200, "data": result}


@router.post("/{plan_id}/import", summary="将游记路线导入我的行程画布")
async def import_plan(
    plan_id: int,
    current_user: User = Depends(get_current_user),
):
    plan = await TravelPlan.get_or_none(id=plan_id)
    if not plan:
        raise HTTPException(status_code=404, detail="游记不存在")

    ordered_sites = []
    day_groups = []
    restaurant_ids = []
    if plan.canvas_data:
        ordered_sites = plan.canvas_data.get("ordered_sites", [])
        day_groups = plan.canvas_data.get("day_groups", [])
        restaurant_ids = plan.canvas_data.get("restaurant_ids", [])

    new_plan = await TravelPlan.create(
        user=current_user,
        title=f"【导入】{plan.title}",
        canvas_data=plan.canvas_data,
        is_public=False,
    )
    return {
        "code": 200,
        "message": "路线已导入到你的行程画布",
        "data": {
            "plan_id": new_plan.id,
            "title": new_plan.title,
            "ordered_sites": ordered_sites,
            "day_groups": day_groups,
            "restaurant_ids": restaurant_ids,
        }
    }
