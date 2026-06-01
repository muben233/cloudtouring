from fastapi import APIRouter, Depends, HTTPException
from tortoise.expressions import Q
from src.model import FriendMessage, Friend, TravelPlan, Site, User
from src.deps import get_current_user
from pydantic import BaseModel, Field
from typing import Optional

router = APIRouter(prefix="/message", tags=["好友消息"])


class SendMessage(BaseModel):
    receiver_id: int
    content: str = Field(..., min_length=1, max_length=2000)
    msg_type: str = Field(default="text")  # text / plan_share
    plan_id: Optional[int] = Field(None)


@router.post("/send", summary="发送消息给好友")
async def send_message(
    msg: SendMessage,
    current_user: User = Depends(get_current_user),
):
    if msg.receiver_id == current_user.id:
        raise HTTPException(status_code=400, detail="不能给自己发消息")

    # 确认是好友关系
    is_friend = await Friend.filter(
        user=current_user, target_id=msg.receiver_id, status="accepted"
    ).exists()
    if not is_friend:
        raise HTTPException(status_code=403, detail="你们不是好友")

    new_msg = await FriendMessage.create(
        sender=current_user,
        receiver_id=msg.receiver_id,
        content=msg.content,
        msg_type=msg.msg_type,
        plan_id=msg.plan_id,
    )
    return {
        "code": 200,
        "message": "发送成功",
        "data": {
            "id": new_msg.id,
            "content": new_msg.content,
            "msg_type": new_msg.msg_type,
            "plan_id": new_msg.plan_id,
            "created_at": new_msg.created_at.strftime("%m-%d %H:%M"),
        }
    }


@router.get("/chat/{friend_id}", summary="获取与某好友的聊天记录")
async def get_chat(
    friend_id: int,
    current_user: User = Depends(get_current_user),
):
    # 获取双向消息
    messages = await FriendMessage.filter(
        Q(sender_id=current_user.id, receiver_id=friend_id) |
        Q(sender_id=friend_id, receiver_id=current_user.id)
    ).order_by("created_at").limit(200).all()

    # 缓存用户名和行程信息避免重复查询
    user_cache = {current_user.id: current_user.username}
    if friend_id not in user_cache:
        friend = await User.get_or_none(id=friend_id)
        if friend:
            user_cache[friend_id] = friend.username

    result = []
    for m in messages:
        sender_name = user_cache.get(m.sender_id, str(m.sender_id))
        item = {
            "id": m.id,
            "content": m.content,
            "msg_type": m.msg_type,
            "sender_id": m.sender_id,
            "sender_name": sender_name,
            "is_me": m.sender_id == current_user.id,
            "created_at": m.created_at.strftime("%m-%d %H:%M"),
        }
        if m.msg_type == "plan_share" and m.plan_id:
            plan = await TravelPlan.get_or_none(id=m.plan_id)
            if plan:
                site_ids = []
                site_names = []
                day_groups = []
                restaurant_ids = []
                if plan.canvas_data:
                    site_ids = plan.canvas_data.get("ordered_sites", [])
                    day_groups = plan.canvas_data.get("day_groups", [])
                    restaurant_ids = plan.canvas_data.get("restaurant_ids", [])
                    sites = await Site.filter(id__in=site_ids).all()
                    site_names = [s.name for s in sites]
                item["plan"] = {
                    "plan_id": plan.id,
                    "title": plan.title,
                    "site_ids": site_ids,
                    "day_groups": day_groups,
                    "sites": site_names,
                    "restaurant_ids": restaurant_ids,
                }
        result.append(item)

    return {"code": 200, "data": result}


@router.get("/recent", summary="获取最近联系人 & 未读摘要")
async def get_recent(current_user: User = Depends(get_current_user)):
    """返回每个好友的最后一条消息"""
    # 获取所有我发过或收到的消息的去重 friend_id
    all_friends = await Friend.filter(user=current_user, status="accepted") \
        .prefetch_related("target").all()

    result = []
    for f in all_friends:
        last_msg = await FriendMessage.filter(
            Q(sender_id=current_user.id, receiver_id=f.target.id) |
            Q(sender_id=f.target.id, receiver_id=current_user.id)
        ).order_by("-created_at").first()

        result.append({
            "friend_id": f.target.id,
            "username": f.target.username,
            "remark": f.remark or f.target.username,
            "avatar": f.target.avatar,
            "last_message": last_msg.content[:30] if last_msg else "",
            "last_time": last_msg.created_at.strftime("%m-%d %H:%M") if last_msg else "",
        })

    result.sort(key=lambda x: x["last_time"], reverse=True)
    return {"code": 200, "data": result}
