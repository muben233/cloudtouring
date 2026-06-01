from fastapi import APIRouter, Depends, HTTPException
from src.model import Friend, FriendMessage, User
from src.deps import get_current_user
from pydantic import BaseModel, Field
from typing import Optional
from datetime import datetime, timezone
from tortoise.expressions import Q

router = APIRouter(prefix="/friend", tags=["好友系统"])


class AddFriendRequest(BaseModel):
    username: str = Field(..., description="对方的用户名")
    remark: Optional[str] = Field(None, description="备注名")


@router.post("/add", summary="添加好友（发送请求）")
async def add_friend(
    req: AddFriendRequest,
    current_user: User = Depends(get_current_user),
):
    if req.username == current_user.username:
        raise HTTPException(status_code=400, detail="不能添加自己为好友")

    target = await User.filter(username=req.username).first()
    if not target:
        raise HTTPException(status_code=404, detail="用户不存在")

    # 检查是否已存在关系
    existing = await Friend.filter(
        user=current_user, target=target
    ).first()

    if existing:
        if existing.status == "blocked":
            raise HTTPException(status_code=400, detail="该用户已被你拉黑，无法添加")
        if existing.status == "accepted":
            raise HTTPException(status_code=400, detail="你们已经是好友了")
        if existing.status == "pending":
            raise HTTPException(status_code=400, detail="已发送过请求，等待对方通过")

    # 检查对方是否已经发送过请求
    reverse = await Friend.filter(user=target, target=current_user).first()
    if reverse and reverse.status == "pending":
        # 对方已发送请求，自动成为好友
        reverse.status = "accepted"
        await reverse.save()
        await Friend.create(
            user=current_user, target=target,
            status="accepted", remark=req.remark
        )
        return {"code": 200, "message": f"你们互为好友！已自动通过 {target.username} 的请求"}

    await Friend.create(
        user=current_user, target=target,
        status="pending", remark=req.remark
    )
    return {"code": 200, "message": f"好友请求已发送给 {target.username}"}


@router.get("/requests", summary="查看收到的好友请求")
async def get_requests(current_user: User = Depends(get_current_user)):
    requests = await Friend.filter(
        target=current_user, status="pending"
    ).prefetch_related("user")

    result = [
        {
            "id": r.id,
            "user_id": r.user.id,
            "username": r.user.username,
            "remark": r.remark,
            "created_at": r.created_at.strftime("%Y-%m-%d %H:%M"),
        }
        for r in requests
    ]
    return {"code": 200, "data": result}


@router.post("/accept/{request_id}", summary="接受好友请求")
async def accept_request(
    request_id: int,
    current_user: User = Depends(get_current_user),
):
    req = await Friend.filter(
        id=request_id, target=current_user, status="pending"
    ).prefetch_related("user").first()

    if not req:
        raise HTTPException(status_code=404, detail="请求不存在或已处理")

    req.status = "accepted"
    await req.save()

    # 确认双向关系存在
    reverse = await Friend.filter(
        user=current_user, target=req.user
    ).first()
    if not reverse:
        await Friend.create(
            user=current_user, target=req.user, status="accepted"
        )
    elif reverse.status == "pending":
        reverse.status = "accepted"
        await reverse.save()

    return {"code": 200, "message": f"你已和 {req.user.username} 成为好友！"}


@router.post("/reject/{request_id}", summary="拒绝好友请求")
async def reject_request(
    request_id: int,
    current_user: User = Depends(get_current_user),
):
    req = await Friend.filter(
        id=request_id, target=current_user, status="pending"
    ).first()
    if not req:
        raise HTTPException(status_code=404, detail="请求不存在或已处理")

    await req.delete()
    return {"code": 200, "message": "已拒绝该请求"}


@router.get("/list", summary="获取好友列表")
async def get_friends(current_user: User = Depends(get_current_user)):
    """返回所有已接受的好友关系"""
    friends = await Friend.filter(
        user=current_user, status="accepted"
    ).prefetch_related("target")

    result = [
        {
            "id": f.id,
            "user_id": f.target.id,
            "username": f.target.username,
            "remark": f.remark or f.target.username,
            "group_name": f.group_name or "",
            "avatar": f.target.avatar,
            "created_at": f.created_at.strftime("%Y-%m-%d %H:%M"),
        }
        for f in friends
    ]
    return {"code": 200, "data": result}


@router.put("/remark/{friend_id}", summary="修改好友备注")
async def update_remark(
    friend_id: int,
    remark: str,
    current_user: User = Depends(get_current_user),
):
    friend = await Friend.filter(
        id=friend_id, user=current_user, status="accepted"
    ).first()
    if not friend:
        raise HTTPException(status_code=404, detail="好友关系不存在")

    friend.remark = remark
    await friend.save()
    return {"code": 200, "message": "备注已更新"}


@router.put("/group/{friend_id}", summary="设置好友分组")
async def set_group(
    friend_id: int,
    group: str = "",
    current_user: User = Depends(get_current_user),
):
    friend = await Friend.filter(
        id=friend_id, user=current_user, status="accepted"
    ).first()
    if not friend:
        raise HTTPException(status_code=404, detail="好友关系不存在")

    friend.group_name = group or None
    await friend.save()
    return {"code": 200, "message": f"分组已更新" if group else "已移出分组"}


@router.delete("/remove/{friend_id}", summary="删除好友")
async def remove_friend(
    friend_id: int,
    current_user: User = Depends(get_current_user),
):
    rel = await Friend.filter(
        id=friend_id, user=current_user
    ).first()
    if not rel:
        raise HTTPException(status_code=404, detail="好友关系不存在")

    await Friend.filter(
        user=rel.target, target=current_user
    ).delete()

    await rel.delete()
    return {"code": 200, "message": "好友已删除"}


@router.get("/unread", summary="获取每个好友的未读消息数")
async def get_unread_counts(current_user: User = Depends(get_current_user)):
    """返回 key=friend_id, value=unread_count 的未读消息数"""
    friendships = await Friend.filter(
        user=current_user, status="accepted"
    ).prefetch_related("target").all()

    result = []
    for f in friendships:
        # 统计该好友发给我的消息中，在我 last_read_at 之后的数量
        query = FriendMessage.filter(
            sender_id=f.target.id, receiver_id=current_user.id
        )
        if f.last_read_at:
            query = query.filter(created_at__gt=f.last_read_at)
        count = await query.count()
        result.append({
            "friend_id": f.target.id,
            "unread": count,
        })

    return {"code": 200, "data": result}


@router.post("/read/{friend_id}", summary="标记与某好友的消息为已读")
async def mark_read(
    friend_id: int,
    current_user: User = Depends(get_current_user),
):
    rel = await Friend.filter(
        user=current_user, target_id=friend_id, status="accepted"
    ).first()
    if not rel:
        raise HTTPException(status_code=404, detail="好友关系不存在")

    rel.last_read_at = datetime.now(timezone.utc)
    await rel.save()
    return {"code": 200, "message": "已标记为已读"}
