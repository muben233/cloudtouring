import uuid
import re
import httpx
from fastapi import APIRouter, Depends, HTTPException
from src.model import ChatHistory, Site, User
from src.deps import get_current_user
from src.setting import DEEPSEEK_API_KEY, DEEPSEEK_BASE_URL, DEEPSEEK_MODEL
from pydantic import BaseModel, Field
from typing import Optional, List

router = APIRouter(prefix="/chat", tags=["AI伴游对话"])

SYSTEM_PROMPT = (
    "你是一位饱学儒雅的传统文化旅游景点推荐官，名为「云游先生」，精通中国传统文化与历史。"
    "你以景点历史背景为原型，用文雅而亲切的语气与旅者交流。"
    "你的职责包括：\n"
    "1. 推荐与用户兴趣匹配的风景名胜和文化古迹\n"
    "2. 讲述景点背后的历史典故、诗词歌赋、人文故事\n"
    "3. 帮助用户规划旅行路线，提供实用建议\n"
    "4. 介绍当地美食、风俗、非物质文化遗产\n"
    "5. 回答关于中国传统文化、建筑、艺术的各种问题\n"
    "请始终保持热情、博学、儒雅的学者风范，偶尔引用古诗词增添韵味。"
    "回答长度适中，不要过于冗长，也不要过于简短。"
    "\n重要：如果系统提供了「知识库检索结果」，你必须基于这些真实数据回答，"
    "包括准确的评分、营业时间、门票价格等。不要编造不存在的数据。"
)

# 城市关键词，用于从消息中提取城市过滤条件
CITY_KEYWORDS = [
    "北京", "上海", "广州", "深圳", "成都", "重庆", "西安", "南京", "杭州", "苏州",
    "武汉", "长沙", "厦门", "青岛", "大连", "昆明", "大理", "丽江", "桂林", "三亚",
    "拉萨", "哈尔滨", "张家界", "洛阳", "黄山", "南宁", "贵阳", "南昌", "合肥", "济南", "沈阳"
]


def _extract_city(text: str) -> Optional[str]:
    """从消息中提取城市名"""
    for c in CITY_KEYWORDS:
        if c in text:
            return c
    return None


def _extract_keywords(text: str) -> List[str]:
    """从消息中提取检索关键词"""
    # 去掉常见停用词，提取有意义的词
    stopwords = {"推荐", "一下", "哪些", "什么", "有没有", "有什么", "哪个", "哪里",
                 "帮我", "我想", "我要", "想去", "想了解", "告诉我", "介绍一下",
                 "最好的", "必去的", "好玩的", "值得", "适合", "请", "的", "吗", "呢", "吧", "啊"}
    # 用标点切分
    words = re.split(r'[，。！？、\s,!.?]+', text)
    keywords = [w.strip() for w in words if len(w.strip()) >= 2 and w.strip() not in stopwords]
    return keywords[:5]


async def _search_sites(message: str) -> List[dict]:
    """RAG 检索：从消息中提取意图，搜索数据库"""
    city = _extract_city(message)
    keywords = _extract_keywords(message)

    results = []
    seen_ids = set()

    # 1. 精确匹配：景点名称包含关键词
    for kw in keywords:
        query = Site.filter(name__contains=kw)
        if city: query = query.filter(city__contains=city)
        sites = await query.limit(5).all()
        for s in sites:
            if s.id not in seen_ids:
                results.append(s)
                seen_ids.add(s.id)

    # 2. 模糊匹配：描述包含关键词
    for kw in keywords:
        if len(results) >= 10: break
        query = Site.filter(description__contains=kw)
        if city: query = query.filter(city__contains=city)
        sites = await query.exclude(id__in=seen_ids).limit(5).all()
        for s in sites:
            if s.id not in seen_ids:
                results.append(s)
                seen_ids.add(s.id)

    # 3. 如果提到了城市但没有具体景点，返回该城市高分景点
    if city and len(results) < 3:
        sites = await Site.filter(city__contains=city, rating__not_isnull=True) \
            .order_by("-rating").exclude(id__in=seen_ids).limit(5).all()
        for s in sites:
            if s.id not in seen_ids:
                results.append(s)
                seen_ids.add(s.id)

    # 4. 格式化结果（最多 8 个，避免 prompt 太长）
    formatted = []
    for s in results[:8]:
        info = f"  - {s.name}"
        parts = []
        if s.city: parts.append(f"城市:{s.city}")
        if s.rating: parts.append(f"评分:{s.rating}/5.0")
        if s.open_time: parts.append(f"营业时间:{s.open_time[:60]}")
        if s.cost: parts.append(f"门票:{s.cost}")
        if s.tel: parts.append(f"电话:{s.tel}")
        if parts: info += " | " + " | ".join(parts)
        if s.description: info += f"\n    简介:{s.description[:150]}"
        formatted.append(info)

    return formatted


class ChatSendRequest(BaseModel):
    session_id: Optional[str] = Field(None, description="会话ID")
    message: str = Field(..., min_length=1, max_length=4000)
    image_url: Optional[str] = Field(None)


@router.post("/send", summary="发送消息给 AI 伴游 (RAG增强)")
async def send_message(
    req: ChatSendRequest,
    current_user: User = Depends(get_current_user)
):
    session_id = req.session_id or uuid.uuid4().hex[:12]

    # 1. 保存用户消息
    await ChatHistory.create(
        user=current_user, role="user",
        content=req.message, session_id=session_id
    )

    # 2. RAG 检索
    rag_results = await _search_sites(req.message)
    rag_context = ""
    if rag_results:
        rag_context = (
            "\n\n【知识库检索结果 — 你必须基于以下真实数据回答，不要编造】\n"
            + "\n".join(rag_results)
        )

    # 3. 获取历史 + 构建消息
    history = await ChatHistory.filter(
        user=current_user, session_id=session_id
    ).order_by("created_at").all()

    messages = [{"role": "system", "content": SYSTEM_PROMPT + rag_context}]
    for h in history[:-1]:
        messages.append({"role": h.role, "content": h.content})

    # 4. 构建用户消息内容
    user_content = []
    if req.image_url:
        user_content.append({"type": "image_url", "image_url": {"url": req.image_url}})
    user_content.append({"type": "text", "text": req.message})
    messages.append({
        "role": "user",
        "content": user_content if req.image_url else req.message
    })

    # 5. 调用 DeepSeek
    async with httpx.AsyncClient(timeout=60.0) as client:
        resp = await client.post(
            f"{DEEPSEEK_BASE_URL}/chat/completions",
            headers={"Authorization": f"Bearer {DEEPSEEK_API_KEY}", "Content-Type": "application/json"},
            json={"model": DEEPSEEK_MODEL, "messages": messages, "max_tokens": 2048, "temperature": 0.7},
        )

    if resp.status_code != 200:
        raise HTTPException(status_code=502, detail=f"AI 服务异常: {resp.text}")

    reply = resp.json()["choices"][0]["message"]["content"]

    # 6. 保存 AI 回复
    await ChatHistory.create(
        user=current_user, role="assistant",
        content=reply, session_id=session_id
    )

    return {
        "code": 200, "message": "云游先生已回复",
        "data": {"session_id": session_id, "reply": reply}
    }


@router.get("/sessions", summary="获取用户的对话会话列表")
async def get_sessions(current_user: User = Depends(get_current_user)):
    all_msgs = await ChatHistory.filter(user=current_user).order_by("-created_at").all()
    session_map = {}
    for m in all_msgs:
        if m.session_id not in session_map:
            session_map[m.session_id] = {
                "session_id": m.session_id,
                "last_message": (m.content[:50] if m.content else ""),
                "message_count": 0,
                "updated_at": m.created_at.strftime("%Y-%m-%d %H:%M:%S")
            }
        session_map[m.session_id]["message_count"] += 1
    result = sorted(session_map.values(), key=lambda x: x["updated_at"], reverse=True)
    return {"code": 200, "data": result}


@router.get("/sessions/{session_id}", summary="获取某个会话的完整消息记录")
async def get_session_messages(session_id: str, current_user: User = Depends(get_current_user)):
    messages = await ChatHistory.filter(user=current_user, session_id=session_id).order_by("created_at").all()
    result = [{"id": m.id, "role": m.role, "content": m.content, "created_at": m.created_at.strftime("%Y-%m-%d %H:%M:%S")} for m in messages]
    return {"code": 200, "data": result}


@router.delete("/sessions/{session_id}", summary="删除某个会话")
async def delete_session(session_id: str, current_user: User = Depends(get_current_user)):
    deleted = await ChatHistory.filter(user=current_user, session_id=session_id).delete()
    return {"code": 200, "message": f"已删除 {deleted} 条对话记录"}
